local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Workspace         = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local TweenService      = game:GetService("TweenService")
local Players           = game:GetService("Players")
local ST_Registry       = game:GetService("SharedTableRegistry")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Trove = require(Packages:WaitForChild("Trove"))

local AIConfig = require(ReplicatedStorage:WaitForChild("AIConfig"))

-- ============================================================
-- ENGINE CONSTANTS
-- ============================================================
local HYBRID_SMOOTHNESS = AIConfig:Get("HybridSmoothness")

local DEFAULT_CULL_DISTANCE    = AIConfig:Get("CullDistanceDefault")
local DEFAULT_CULL_DISTANCE_SQ = DEFAULT_CULL_DISTANCE * DEFAULT_CULL_DISTANCE

local BATCH_TARGET_SIZE  = AIConfig:Get("CullBatchTargetSize")
local BATCH_MIN_INTERVAL = AIConfig:Get("CullBatchMinInterval")

local GROUP_SAMPLE_SIZE    = AIConfig:Get("CullGroupSampleSize")
local GROUP_CHECK_INTERVAL = AIConfig:Get("CullGroupCheckInterval")
local GROUP_MARGIN         = AIConfig:Get("CullGroupMargin")
local GROUP_EMA_ALPHA      = AIConfig:Get("CullGroupEmaAlpha")
local GROUP_CULL_COOLDOWN  = AIConfig:Get("CullGroupCooldown")
local GROUP_UNSTAGE_RATE   = AIConfig:Get("CullGroupUnstageRate")

local BACKFACE_DOT_THRESHOLD = AIConfig:Get("CullBackfaceDotThreshold")
local BACKFACE_MIN_DIST_SQ   = AIConfig:Get("CullBackfaceMinDistSq")

local GRAPHICS_BASE_MULTIPLIER   = AIConfig:Get("GraphicsBaseMultiplier") or 1.0
local CULL_RANGE_MULTIPLIER      = AIConfig:Get("CullRangeMultiplier") or 1.0
local FRAME_SKIP_RANGE_MULT      = AIConfig:Get("FrameSkipRangeMultiplier") or 1.0
local FRAME_SKIP_BASE_DIST       = AIConfig:Get("FrameSkipBaseDistance") or 50
local FRAME_SKIP_MIN_FPS         = AIConfig:Get("FrameSkipMinFPS") or 5
local FRAME_SKIP_MAX_FPS         = AIConfig:Get("FrameSkipMaxFPS") or 60

local THROTTLE_BACKFACE_INTERVAL = AIConfig:Get("ThrottleBackfaceInterval")
local DISPLACEMENT_THRESHOLD    = AIConfig:Get("DisplacementThreshold") or 0.05
local BULK_MOVE_ENABLED         = AIConfig:Get("BulkMoveEnabled")

local UserGameSettings = UserSettings():GetService("UserGameSettings")
local CurrentQualityMultiplier  = 1

local function UpdateQualityMultiplier()
	local quality = UserGameSettings.SavedQualityLevel.Value
	local baseMult = 1
	if quality ~= 0 then
		baseMult = 0.3 + (0.7 * (quality - 1) / 9)
	end
	CurrentQualityMultiplier = baseMult * GRAPHICS_BASE_MULTIPLIER
end
UpdateQualityMultiplier()
UserGameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(UpdateQualityMultiplier)

local AnimationIDs = {
	Idle = "rbxassetid://73075695707720",
	Walk = "rbxassetid://81055692722800",
	Run  = "rbxassetid://507767714",
	Death = "rbxassetid://913376220",
}

-- ============================================================
-- STATS REPORTING
-- ============================================================
local WorkerStats = SharedTable.new({
	TotalRigs = 0,
	ActiveGroups = 0,
	BatchTime = 0,
	BatchChecks = 0,
	GroupTime = 0,
	VisibleUpdateTime = 0,
	VisibleUpdateChecks = 0,
	BackfaceSkips = 0,
	PendingUncullCount = 0,
})

task.spawn(function()
	local statsTable = ST_Registry:GetSharedTable("AI_ClientStats")
	while not statsTable do
		task.wait(0.1)
		statsTable = ST_Registry:GetSharedTable("AI_ClientStats")
	end
	statsTable[script.Name] = WorkerStats
end)

-- ============================================================
-- STATE
-- ============================================================
local ActiveRigs           = {}
local CurrentCamera        = Workspace.CurrentCamera
local FrameCounter         = 0

local BatchedRigs          = {}
local BatchedRigIndex      = {}
local BatchCursor          = 0

local CullGroups           = {}
local GroupOrder           = {}
local GroupCursor          = 0
local PendingUncull        = {}
local PendingCount         = 0

local VisibleRigs          = {}
local VisibleRegistryIndex = {}

local StagingFolder = ReplicatedStorage:WaitForChild("_RigStaging")
local ClientFolder  = Workspace:WaitForChild("Client_Rigs")

local SyncQueue           = {}
local SyncRegistryIndex   = {}

-- ============================================================
-- VISIBILITY HELPERS
-- ============================================================
local function addToVisible(ghost)
	local data = ActiveRigs[ghost]
	if not data then return end

	if data.RenderNPC == false then
		return
	end

	local current = VisibleRegistryIndex[ghost]
	if current then return end

	table.insert(VisibleRigs, ghost)
	VisibleRegistryIndex[ghost] = #VisibleRigs

	data.TargetParent = ClientFolder
	
	if not SyncRegistryIndex[ghost] then
		table.insert(SyncQueue, ghost)
		SyncRegistryIndex[ghost] = #SyncQueue
	end
end

local function removeFromVisible(ghost)
	local current = VisibleRegistryIndex[ghost]
	if not current then return end

	local last = #VisibleRigs
	if current ~= last then
		VisibleRigs[current] = VisibleRigs[last]
		VisibleRegistryIndex[VisibleRigs[current]] = current
	end
	VisibleRigs[last] = nil
	VisibleRegistryIndex[ghost] = nil

	local data = ActiveRigs[ghost]
	if data then
		data.TargetParent = StagingFolder
		data.PendingAnimStop = true
		
		if not SyncRegistryIndex[ghost] then
			table.insert(SyncQueue, ghost)
			SyncRegistryIndex[ghost] = #SyncQueue
		end
	end
end

-- ============================================================
-- BATCH HELPERS
-- ============================================================
local function addToBatch(ghost)
	table.insert(BatchedRigs, ghost)
	BatchedRigIndex[ghost] = #BatchedRigs
	local data = ActiveRigs[ghost]
	if data and not data.IsCulled and not data.HiddenByCulled then
		addToVisible(ghost)
	end
end

local function removeFromBatch(ghost)
	local idx = BatchedRigIndex[ghost]
	if not idx then return end
	local last = #BatchedRigs
	if idx ~= last then
		BatchedRigs[idx] = BatchedRigs[last]
		BatchedRigIndex[BatchedRigs[idx]] = idx
	end
	BatchedRigs[last] = nil
	BatchedRigIndex[ghost] = nil
	if BatchCursor >= last then BatchCursor = 0 end
	if PendingUncull[ghost] then
		PendingUncull[ghost] = nil
		PendingCount -= 1
	end
	removeFromVisible(ghost)
end

-- ============================================================
-- GROUP HELPERS
-- ============================================================
local function rebuildGroupOrder()
	table.clear(GroupOrder)
	for sgcId in pairs(CullGroups) do
		table.insert(GroupOrder, sgcId)
	end
end

local function registerToGroup(sgcId, ghost, data)
	local group = CullGroups[sgcId]
	if not group then
		local cullDist = ghost:GetAttribute("CullDistance") or DEFAULT_CULL_DISTANCE
		group = {
			Members              = {},
			MemberCount          = 0,
			CullState            = false,
			CullDistance         = cullDist,
			CullDistanceSq       = cullDist * cullDist,
			LastCheckFrame       = 0,
			SmoothedSqDist       = nil,
			LastStateChangeFrame = 0,
		}
		CullGroups[sgcId] = group
		rebuildGroupOrder()
	end
	group.Members[ghost] = true
	group.MemberCount += 1
	if group.CullState and data then
		data.IsCulled = true
	elseif not group.CullState and data and not data.HiddenByCulled then
		addToVisible(ghost)
	end
end

local function unregisterFromGroup(ghost)
	local data = ActiveRigs[ghost]
	local sgcId = data and data.SGC_ID
	if not sgcId then return end
	local group = CullGroups[sgcId]
	if not group then return end
	group.Members[ghost] = nil
	group.MemberCount -= 1
	if group.MemberCount <= 0 then
		if group.DebugRadius then group.DebugRadius:Destroy() end
		CullGroups[sgcId] = nil
		rebuildGroupOrder()
		if GroupCursor > #GroupOrder then GroupCursor = 0 end
	end
	if PendingUncull[ghost] then
		PendingUncull[ghost] = nil
		PendingCount -= 1
	end
	removeFromVisible(ghost)
end

local function migrateCullingStrategy(ghost, data, newSGC_ID)
	if data.SGC_ID then
		unregisterFromGroup(ghost)
	else
		removeFromBatch(ghost)
	end
	data.SGC_ID = newSGC_ID
	if newSGC_ID then
		registerToGroup(newSGC_ID, ghost, data)
	else
		addToBatch(ghost)
	end
end

-- ============================================================
-- CULLING PHASES
-- ============================================================
local function _UpdateGroupCulling(camPos)
	local numGroups  = #GroupOrder
	if numGroups == 0 then return end

	GroupCursor = (GroupCursor % numGroups) + 1
	local sgcId = GroupOrder[GroupCursor]
	local group = CullGroups[sgcId]
	if not group or group.MemberCount == 0 then return end

	if (FrameCounter - group.LastCheckFrame) < GROUP_CHECK_INTERVAL then return end
	group.LastCheckFrame = FrameCounter

	local sqDist
	local sampleTarget = math.min(GROUP_SAMPLE_SIZE, group.MemberCount)
	local stride  = math.max(1, math.floor(group.MemberCount / sampleTarget))
	local offset  = math.random(0, stride - 1)
	local minSqDist = math.huge
	local sampled = 0
	local counter = 0
	for member in pairs(group.Members) do
		counter += 1
		if (counter + offset) % stride == 0 and member.Parent then
			local d = member.Position - camPos
			local currDistSq = d:Dot(d)
			if currDistSq < minSqDist then minSqDist = currDistSq end
			sampled += 1
			if sampled >= sampleTarget then break end
		end
	end
	if sampled == 0 then return end
	group.SmoothedSqDist = group.SmoothedSqDist == nil and minSqDist
		or group.SmoothedSqDist + GROUP_EMA_ALPHA * (minSqDist - group.SmoothedSqDist)
	sqDist = group.SmoothedSqDist
	for member in pairs(group.Members) do
		local d = ActiveRigs[member]
		if d then d.LastSqDist = sqDist end
	end

	local cullDist = group.CullDistance * CULL_RANGE_MULTIPLIER * CurrentQualityMultiplier
	local farSq    = (cullDist + GROUP_MARGIN) * (cullDist + GROUP_MARGIN)
	local nearSq   = math.max(0, (cullDist - GROUP_MARGIN) * (cullDist - GROUP_MARGIN))
	local cooldownExpired = (FrameCounter - group.LastStateChangeFrame) >= GROUP_CULL_COOLDOWN

	if not group.CullState and sqDist > farSq and cooldownExpired then
		group.CullState            = true
		group.LastStateChangeFrame = FrameCounter
		for ghost in pairs(group.Members) do
			local d = ActiveRigs[ghost]
			if d then d.IsCulled = true; removeFromVisible(ghost) end
			if PendingUncull[ghost] then
				PendingUncull[ghost] = nil; PendingCount -= 1
			end
		end
	elseif group.CullState and sqDist < nearSq and cooldownExpired then
		group.CullState            = false
		group.LastStateChangeFrame = FrameCounter
		for ghost in pairs(group.Members) do
			if not PendingUncull[ghost] then
				PendingUncull[ghost] = true; PendingCount += 1
			end
		end
	else
		if group.MemberCount > 0 and not group.CullState then
			for ghost in pairs(group.Members) do
				if VisibleRegistryIndex[ghost] then addToVisible(ghost) end
			end
		end
	end
end

local function _UpdateBatchCulling(camPos)
	local count = #BatchedRigs
	if count == 0 then return end

	local checksThisFrame = math.min(BATCH_TARGET_SIZE, count)

	for _ = 1, checksThisFrame do
		BatchCursor = (BatchCursor % count) + 1
		local ghost = BatchedRigs[BatchCursor]
		if not ghost or not ghost.Parent then
			removeFromBatch(ghost)
			count = #BatchedRigs
			if count == 0 then break end
			BatchCursor = math.min(BatchCursor, count)
			continue
		end
		local data = ActiveRigs[ghost]
		if not data or not data.Rig then continue end

		local cullDistSq = data.CullDistanceSq or DEFAULT_CULL_DISTANCE_SQ
		local mult = CULL_RANGE_MULTIPLIER * CurrentQualityMultiplier
		cullDistSq = cullDistSq * mult * mult
		local offset  = ghost.Position - camPos
		local sqDist  = offset:Dot(offset)
		local wasCulled = data.IsCulled
		local isCulled  = (sqDist > cullDistSq)
		data.IsCulled   = isCulled
		data.LastSqDist = sqDist

		if isCulled then
			if not wasCulled then removeFromVisible(ghost) end
		else
			addToVisible(ghost)
		end
	end
end

-- ============================================================
-- DEATH HANDLING
-- ============================================================
local function HandleDeath(GhostPart, Data)
	if Data.IsDead then return end
	Data.IsDead = true

	if Data.CurrentTrack then
		Data.CurrentTrack:Stop(0.1)
		Data.CurrentTrack = nil
	end

	if Data.Rig then
		local fadeTime = 1.8
		local tweenInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)

		for _, desc in ipairs(Data.Rig:GetDescendants()) do
			if desc:IsA("BasePart") or desc:IsA("Decal") or desc:IsA("Texture") then
				TweenService:Create(desc, tweenInfo, {Transparency = 1}):Play()
			end
		end

		for _, childName in ipairs({ "NameTag", "Name" }) do
			local gui = Data.Rig:FindFirstChild(childName, true)
			if gui then
				local label = gui:FindFirstChildWhichIsA("TextLabel", true)
				if label then
					TweenService:Create(label, tweenInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
				end
			end
		end

		task.delay(fadeTime + 0.1, function()
			removeFromVisible(GhostPart)
			if Data.Rig and Data.Rig.Parent then
				pcall(function() Data.Rig.Parent = StagingFolder end)
			end
		end)
	else
		removeFromVisible(GhostPart)
	end
end

-- ============================================================
-- MAIN LOOP
-- ============================================================
RunService.RenderStepped:ConnectParallel(function(dt)
	debug.profilebegin("ClientWorker_Async")
	FrameCounter += 1
	if not CurrentCamera then CurrentCamera = Workspace.CurrentCamera end
	local camPos = CurrentCamera and CurrentCamera.CFrame.Position or Vector3.zero
	local camLookVector = CurrentCamera and CurrentCamera.CFrame.LookVector or Vector3.zAxisUnit

	local groupStart = os.clock()
	_UpdateGroupCulling(camPos)
	local groupTime = os.clock() - groupStart

	local batchStart = os.clock()
	_UpdateBatchCulling(camPos)
	local batchTime = os.clock() - batchStart
	local batchChecks = math.min(BATCH_TARGET_SIZE, #BatchedRigs)

	if PendingCount > 0 then
		local processed = 0
		for ghost in pairs(PendingUncull) do
			PendingUncull[ghost] = nil
			PendingCount -= 1
			local data = ActiveRigs[ghost]
			if data then
				data.IsCulled = false
				if data.RenderNPC ~= false then
					addToVisible(ghost)
				end
			end
			processed += 1
			if processed >= GROUP_UNSTAGE_RATE then break end
		end
	end

	local budget60 = AIConfig:Get("BudgetMax60FPS") * CurrentQualityMultiplier
	local budget30 = AIConfig:Get("BudgetMax30FPS") * CurrentQualityMultiplier
	local budget15 = AIConfig:Get("BudgetMax15FPS") * CurrentQualityMultiplier

	local visibleUpdateStart = os.clock()
	local backfaceSkips = 0
	for i = 1, #VisibleRigs do
		local GhostPart = VisibleRigs[i]
		local Data = ActiveRigs[GhostPart]
		if not GhostPart or not GhostPart.Parent or not Data or not Data.Rig then continue end
		if Data.IsDead then continue end

		local velocity = GhostPart.AssemblyLinearVelocity
		local toGhost  = GhostPart.Position - camPos
		local distSq   = toGhost:Dot(toGhost)
		local backfaceMinSq = BACKFACE_MIN_DIST_SQ * CurrentQualityMultiplier * CurrentQualityMultiplier

		-- Skip update if backface
		if toGhost:Dot(camLookVector) < BACKFACE_DOT_THRESHOLD and distSq > backfaceMinSq then
			if (FrameCounter + i) % THROTTLE_BACKFACE_INTERVAL ~= 0 then
				backfaceSkips += 1
				continue
			end
		end

		local actualDist = math.sqrt(distSq)
		local scaledBaseDist = FRAME_SKIP_BASE_DIST * FRAME_SKIP_RANGE_MULT * CurrentQualityMultiplier
		local targetFPS = FRAME_SKIP_MAX_FPS
		if actualDist > scaledBaseDist then
			targetFPS = targetFPS * (scaledBaseDist / actualDist)
		end
		targetFPS = math.max(FRAME_SKIP_MIN_FPS, targetFPS)

		-- Budget cap
		local budgetCap = FRAME_SKIP_MAX_FPS
		if i > budget60 then
			budgetCap = 30
			if i > (budget60 + budget30) then
				budgetCap = 15
				if i > (budget60 + budget30 + budget15) then
					budgetCap = FRAME_SKIP_MIN_FPS
				end
			end
		end
		targetFPS = math.min(targetFPS, budgetCap)

		local targetInterval = 1 / targetFPS
		Data.TimeSinceLastUpdate = (Data.TimeSinceLastUpdate or 0) + dt

		if Data.TimeSinceLastUpdate >= targetInterval then
			local passedTime = Data.TimeSinceLastUpdate
			Data.TimeSinceLastUpdate = 0

			local lerpAlpha = math.clamp(passedTime / HYBRID_SMOOTHNESS, 0, 1)

			-- Predict Animation Math
			local Speed        = Data.WalkSpeed
			local MovementState = Data.MovementState
			local VelocityMag  = velocity.Magnitude
			local TargetAnimName = "Idle"

			if MovementState == "Moving" or VelocityMag > 0.5 then
				TargetAnimName = (Speed > 16) and "Run" or "Walk"
			end
			Data.PendingAnimName = TargetAnimName
			Data.PendingAnimSpeed = (TargetAnimName == "Walk" or TargetAnimName == "Run") and (Speed / 16) or 1

			local currentPivot  = Data.Rig:GetPivot()
			local predictedCFrame = currentPivot + (velocity * passedTime)
			
			local skipMovement = false
			if not Data.Initialized then
				-- Displacement should be calculated against the target (GhostPart), not just predicted velocity
				local displacement = (GhostPart.Position - currentPivot.Position).Magnitude
				if displacement < DISPLACEMENT_THRESHOLD then
					skipMovement = true
				end
			end

			if not skipMovement or Data.Initialized then
				if Data.Initialized then
					Data.PredictedCFrame = GhostPart.CFrame
					Data.Initialized = nil
				else
					Data.PredictedCFrame = predictedCFrame:Lerp(GhostPart.CFrame, lerpAlpha)
				end
				
				if not SyncRegistryIndex[GhostPart] then
					table.insert(SyncQueue, GhostPart)
					SyncRegistryIndex[GhostPart] = #SyncQueue
				end
			end
			
			if Data.PendingAnimName and not SyncRegistryIndex[GhostPart] then
				table.insert(SyncQueue, GhostPart)
				SyncRegistryIndex[GhostPart] = #SyncQueue
			end
		end
	end
	local visibleUpdateTime = os.clock() - visibleUpdateStart
	debug.profileend()

	-- Update WorkerStats SharedTable
	WorkerStats.TotalRigs = 0
	for _ in pairs(ActiveRigs) do WorkerStats.TotalRigs += 1 end

	WorkerStats.ActiveGroups = #GroupOrder
	WorkerStats.BatchTime = batchTime
	WorkerStats.BatchChecks = batchChecks
	WorkerStats.GroupTime = groupTime
	WorkerStats.VisibleUpdateTime = visibleUpdateTime
	WorkerStats.VisibleUpdateChecks = #VisibleRigs
	WorkerStats.BackfaceSkips = backfaceSkips
	WorkerStats.PendingUncullCount = PendingCount

	-- ============================================================
	-- SYNC PHASE
	-- ============================================================
	task.synchronize()
	debug.profilebegin("ClientWorker_Sync")

	for i = 1, #SyncQueue do
		local GhostPart = SyncQueue[i]
		local Data = ActiveRigs[GhostPart]
		if not Data or not Data.Rig then continue end

		-- Apply Parenting
		if Data.TargetParent and Data.Rig.Parent ~= Data.TargetParent then
			Data.Rig.Parent = Data.TargetParent
			if Data.TargetParent == StagingFolder then
				if Data.CurrentTrack then Data.CurrentTrack:Stop(0.1) end
				Data.CurrentTrack = nil
				Data.CurrentAnimName = nil
			end
		end

		if Data.Rig.Parent ~= ClientFolder then continue end
		if Data.IsDead then continue end

		-- Apply CFrame
		if Data.PredictedCFrame then
			Data.Rig:PivotTo(Data.PredictedCFrame)
			Data.PredictedCFrame = nil
		end

		-- Apply Animation Actions
		if Data.PendingAnimStop then
			if Data.CurrentTrack then Data.CurrentTrack:Stop(0.1) end
			Data.CurrentTrack = nil
			Data.CurrentAnimName = nil
			Data.PendingAnimStop = false
		end

		if Data.PendingAnimName then
			local TargetAnimName = Data.PendingAnimName
			local TargetAnimSpeed = Data.PendingAnimSpeed

			if Data.CurrentAnimName ~= TargetAnimName then
				if Data.CurrentTrack then Data.CurrentTrack:Stop(0.2) end
				local NewTrack = Data.Tracks[TargetAnimName]
				if NewTrack then
					NewTrack:Play(0.2, 1, TargetAnimSpeed)
					Data.CurrentTrack    = NewTrack
					Data.CurrentAnimName = TargetAnimName
					Data.LastAnimSpeed   = TargetAnimSpeed
				end
			elseif (TargetAnimName == "Walk" or TargetAnimName == "Run") and Data.CurrentTrack then
				local lastSpeed = Data.LastAnimSpeed or 0
				if math.abs(TargetAnimSpeed - lastSpeed) > (lastSpeed * 0.05) then
					Data.CurrentTrack:AdjustSpeed(TargetAnimSpeed)
					Data.LastAnimSpeed = TargetAnimSpeed
				end
			end
			Data.PendingAnimName = nil
		end
	end
	
	table.clear(SyncQueue)
	table.clear(SyncRegistryIndex)
	debug.profileend()
end)

-- ============================================================
-- MOUNT RIG
-- ============================================================
local function MountRig(GhostPart: BasePart)
	if ActiveRigs[GhostPart] or GhostPart:GetAttribute("PreparingRig") then 
		return 
	end
	GhostPart:SetAttribute("PreparingRig", true)

	local RigType   = GhostPart:GetAttribute("Type") or "Default"
	local ModelName = GhostPart:GetAttribute("ModelName")
	local RepStorageChars = ReplicatedStorage:FindFirstChild("Characters")
	local RigFolder = RepStorageChars and RepStorageChars:FindFirstChild(RigType)

	local SourceRig
	if RigFolder then
		if ModelName then
			SourceRig = RigFolder:FindFirstChild(ModelName)
		else
			local models = RigFolder:GetChildren()
			if #models > 0 then SourceRig = models[math.random(1, #models)] end
		end
	end

	if not SourceRig or not SourceRig:IsA("Model") then
		warn("[ClientWorker] No source rig found for Type:", RigType, "ModelName:", ModelName)
		GhostPart:SetAttribute("PreparingRig", nil)
		return
	end

	task.spawn(function()
		local success, err = pcall(function()
			local VisualRig = SourceRig:Clone()

			local root = VisualRig.PrimaryPart or VisualRig:FindFirstChild("HumanoidRootPart")
			for _, desc in ipairs(VisualRig:GetDescendants()) do
				if desc:IsA("BasePart") then
					desc.CanCollide = false
					desc.Massless   = true
					desc.CastShadow = false
					desc.Anchored   = (desc == root)
				end
			end

			VisualRig.Parent = StagingFolder

			-- HOOK: game-specific appearance scripts
			local RigMountingEvent = ReplicatedStorage:FindFirstChild("HybridRigMountingEvent")
			if RigMountingEvent then
				RigMountingEvent:Fire(VisualRig, GhostPart, StagingFolder)
			end

			-- Scale rig
			local scale = GhostPart:GetAttribute("RigScale") or 1
			VisualRig:ScaleTo(scale)

			if not GhostPart.Parent then
				VisualRig:Destroy()
				return
			end

			local Humanoid    = VisualRig:FindFirstChildOfClass("Humanoid")
			local Animator    = nil
			local LoadedTracks = {}

			if Humanoid then
				Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				Animator = Humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", Humanoid)
				for animName, animId in pairs(AnimationIDs) do
					local anim = Instance.new("Animation")
					anim.AnimationId = animId
					local ok, track = pcall(function() return Animator:LoadAnimation(anim) end)
					if ok and track then LoadedTracks[animName] = track end
				end
			end

			VisualRig:PivotTo(GhostPart.CFrame)

			local sgcId    = GhostPart:GetAttribute("SGC_ID")
			local cullDist = GhostPart:GetAttribute("CullDistance") or DEFAULT_CULL_DISTANCE

			local rigTrove = Trove.new()
			rigTrove:Add(VisualRig)

			local data = {
				Rig             = VisualRig,
				Animator        = Animator,
				Tracks          = LoadedTracks,
				CurrentAnimName = "Idle",
				CurrentTrack    = nil,
				Initialized     = true,
				SGC_ID         = sgcId,
				IsCulled        = false,
				HiddenByCulled  = false,
				CullDistanceSq  = cullDist * cullDist,
				Trove           = rigTrove,
				WalkSpeed       = GhostPart:GetAttribute("WalkSpeed") or 16,
				MovementState   = GhostPart:GetAttribute("MovementState") or "Idle",
				LastSqDist      = 0,
				RenderNPC       = GhostPart:GetAttribute("RenderNPC"),
				TargetParent    = nil, -- Safely assigned during Async
				PendingAnimName = nil, -- Animation choice defer
			}
			ActiveRigs[GhostPart] = data

			if data.RenderNPC == false then
				-- Stay staged
			elseif GhostPart:GetAttribute("NoCulling") == true then
				data.IsCulled = false
				addToVisible(GhostPart)
			elseif sgcId then
				registerToGroup(sgcId, GhostPart, data)
			else
				addToBatch(GhostPart)
			end

			-- Watched Attributes
			rigTrove:Connect(GhostPart:GetAttributeChangedSignal("Culled"), function()
				local d = ActiveRigs[GhostPart]
				if not d then return end
				local isCulled = GhostPart:GetAttribute("Culled") == true
				d.HiddenByCulled = isCulled
				if isCulled then removeFromVisible(GhostPart) elseif not d.IsCulled then addToVisible(GhostPart) end
			end)
			rigTrove:Connect(GhostPart:GetAttributeChangedSignal("SGC_ID"), function()
				local newSGC_ID = GhostPart:GetAttribute("SGC_ID")
				local d = ActiveRigs[GhostPart]
				if d then migrateCullingStrategy(GhostPart, d, newSGC_ID) end
			end)
			rigTrove:Connect(GhostPart:GetAttributeChangedSignal("WalkSpeed"), function()
				local d = ActiveRigs[GhostPart]
				if d then d.WalkSpeed = GhostPart:GetAttribute("WalkSpeed") or 16 end
			end)
			rigTrove:Connect(GhostPart:GetAttributeChangedSignal("MovementState"), function()
				local d = ActiveRigs[GhostPart]
				if d then d.MovementState = GhostPart:GetAttribute("MovementState") or "Idle" end
			end)
			rigTrove:Connect(GhostPart:GetAttributeChangedSignal("RenderNPC"), function()
				local d = ActiveRigs[GhostPart]
				if not d then return end
				local render = GhostPart:GetAttribute("RenderNPC")
				d.RenderNPC = render
				if render ~= false then
					if not d.IsCulled and not d.HiddenByCulled then addToVisible(GhostPart) end
				else
					removeFromVisible(GhostPart)
				end
			end)
		end)
		GhostPart:SetAttribute("PreparingRig", nil)
	end)
end

local function cleanupRigForGhost(ghost)
	local data = ActiveRigs[ghost]
	if not data then
		return
	end

	if data.SGC_ID then
		unregisterFromGroup(ghost)
	else
		removeFromBatch(ghost)
	end

	if data.Trove then
		data.Trove:Destroy()
	end
	ActiveRigs[ghost] = nil
end

-- ============================================================
-- LIFECYCLE HOOKS
-- ============================================================
CollectionService:GetInstanceAddedSignal(script.Name):Connect(function(ghost)
	if ghost:GetAttribute("IsHybrid") then
		MountRig(ghost)
	end
end)

CollectionService:GetInstanceRemovedSignal(script.Name):Connect(function(ghost)
	if not ActiveRigs[ghost] then
		return
	end

	cleanupRigForGhost(ghost)
end)

CollectionService:GetInstanceAddedSignal("CleanUp"):Connect(function(ghost)
	local data = ActiveRigs[ghost]
	if data then HandleDeath(ghost, data) end
end)

-- Process any already existing (Edge cases)
local existing = CollectionService:GetTagged(script.Name)
for _, ghost in ipairs(existing) do
	if ghost:GetAttribute("IsHybrid") then MountRig(ghost) end
end
