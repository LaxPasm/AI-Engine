--[[
	HybridClientController.luau  (Standalone — no Knit required)
	====================================================================
	Drop into StarterPlayerScripts alongside your game's client init.
	Require this module and call :Start() from your bootstrap, or hook
	it up to whatever framework you use.

	USAGE (standalone, no Knit):
	    local HybridClientController = require(path.to.HybridClientController)
	    HybridClientController:Start()

	HOOK POINT:
	    Game-specific rig appearance scripts should listen to:
	    HybridClientController.OnRigMounting.Event:Connect(function(VisualRig, GhostPart, StagingFolder) ... end)

	ATTRIBUTES READ FROM GHOST PARTS:
	    IsHybrid       (boolean)  — required; marks the part as a hybrid NPC
	    Type           (string)   — matches a folder in ReplicatedStorage.Characters
	    ModelName      (string?)  — optional specific model variant within the Type folder
	    RigScale       (number?)  — scale to apply to the visual rig (default 1)
	    CullDistance   (number?)  — override per-NPC cull distance (default 200)
	    Culled         (boolean?) — set true to hide rig without destroying it (server-driven)
	    WalkSpeed      (number?)  — used to drive walk/run animation speed
	    MovementState  (string?)  — "Idle" | "Moving" — drives animation selection
	    NoCulling      (boolean?) — true = always visible, no distance check
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Workspace         = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local TweenService      = game:GetService("TweenService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Knit = require(Packages:WaitForChild("Knit"))
local Trove = require(Packages:WaitForChild("Trove"))

local AIConfig = require(ReplicatedStorage:WaitForChild("AIConfig"))

-- ============================================================
-- ENGINE CONSTANTS
-- ============================================================
local HYBRID_SMOOTHNESS = AIConfig:Get("HybridSmoothness") -- Lower = snappier, Higher = smoother lerp

-- ============================================================
-- CULLING SETTINGS
-- ============================================================
local DEFAULT_CULL_DISTANCE    = AIConfig:Get("CullDistanceDefault")
local DEFAULT_CULL_DISTANCE_SQ = DEFAULT_CULL_DISTANCE * DEFAULT_CULL_DISTANCE

-- BATCH SETTINGS (ungrouped NPCs)
local BATCH_TARGET_SIZE  = AIConfig:Get("CullBatchTargetSize")
local BATCH_MIN_INTERVAL = AIConfig:Get("CullBatchMinInterval")

-- SPATIAL GROUP SETTINGS
local GROUP_SAMPLE_SIZE    = AIConfig:Get("CullGroupSampleSize")
local GROUP_CHECK_INTERVAL = AIConfig:Get("CullGroupCheckInterval")
local GROUP_MARGIN         = AIConfig:Get("CullGroupMargin")
local GROUP_EMA_ALPHA      = AIConfig:Get("CullGroupEmaAlpha")
local GROUP_CULL_COOLDOWN  = AIConfig:Get("CullGroupCooldown")
local GROUP_UNSTAGE_RATE   = AIConfig:Get("CullGroupUnstageRate")

-- BACK-FACE SKIP SETTINGS
local BACKFACE_DOT_THRESHOLD = AIConfig:Get("CullBackfaceDotThreshold")
local BACKFACE_MIN_DIST_SQ   = AIConfig:Get("CullBackfaceMinDistSq")

-- ============================================================
-- GRAPHICS SETTINGS
-- ============================================================
local GRAPHICS_BASE_MULTIPLIER   = AIConfig:Get("GraphicsBaseMultiplier") or 1.0
local CULL_RANGE_MULTIPLIER      = AIConfig:Get("CullRangeMultiplier") or 1.0
local FRAME_SKIP_RANGE_MULT      = AIConfig:Get("FrameSkipRangeMultiplier") or 1.0
local FRAME_SKIP_BASE_DIST       = AIConfig:Get("FrameSkipBaseDistance") or 50
local FRAME_SKIP_MIN_FPS         = AIConfig:Get("FrameSkipMinFPS") or 5
local FRAME_SKIP_MAX_FPS         = AIConfig:Get("FrameSkipMaxFPS") or 60

local THROTTLE_BACKFACE_INTERVAL = AIConfig:Get("ThrottleBackfaceInterval")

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

-- ============================================================
-- ANIMATION IDS
-- Override via the AnimationIDs table after requiring this module,
-- or pass custom IDs per rig using the RigAnimations attribute.
-- ============================================================
local AnimationIDs = {
	Idle = "rbxassetid://73075695707720",
	Walk = "rbxassetid://81055692722800",
	Run  = "rbxassetid://507767714",
	Death = "rbxassetid://913376220", -- death animation
}

-- ============================================================
-- MODULE
-- ============================================================
local HybridClientController = Knit.CreateController({
	Name = "HybridClientController",
})

-- HOOK: Fired AFTER a rig is cloned and staged, BEFORE it is scaled
-- and moved to Workspace. Use this for custom appearances.
-- Signature: (VisualRig: Model, GhostPart: BasePart, StagingFolder: Folder)
HybridClientController.OnRigMounting = Instance.new("BindableEvent")

-- Optional override: return squared distance for a group.
-- Signature: (groupId: string, groupData: table, camPos: Vector3) -> number?
HybridClientController.GroupDistanceOverride = nil

-- ============================================================
-- STATE
-- ============================================================
local ActiveRigs           = {}
local CurrentCamera        = Workspace.CurrentCamera
local FrameCounter         = 0
local DebugEnabled         = false
local DebugFolder          = nil
local PerformanceStats     = {
	BatchChecks = 0, GroupChecks = 0, BatchTime = 0,
	GroupTime = 0, VisibleUpdateChecks = 0, VisibleUpdateTime = 0, BackfaceSkips = 0,
}

-- Registry check for debug enabled
local function isDebugEnabled()
	return Workspace:GetAttribute("NPC_Cull_Debug") == true
end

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

local StagingFolder = Instance.new("Folder")
StagingFolder.Name   = "_RigStaging"
StagingFolder.Parent = ReplicatedStorage

local function getClientFolder()
	local folder = Workspace:FindFirstChild("Client_Rigs")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name   = "Client_Rigs"
		folder.Parent = Workspace
	end
	return folder
end

-- ============================================================
-- VISIBILITY HELPERS
-- ============================================================
local function addToVisible(ghost)
	local data = ActiveRigs[ghost]
	if not data then return end

	-- Visibility Gate: If RenderNPC is explicitly false, stay staged (hidden)
	-- in ReplicatedStorage even if unculled by distance/strategy.
	if data.RenderNPC == false then
		return
	end

	local current = VisibleRegistryIndex[ghost]
	if current then return end

	table.insert(VisibleRigs, ghost)
	VisibleRegistryIndex[ghost] = #VisibleRigs

	if data.Rig then
		data.Rig.Parent = getClientFolder()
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
	if data and data.Rig then
		data.Rig.Parent = StagingFolder
		if data.CurrentTrack then
			data.CurrentTrack:Stop(0.1)
			data.CurrentTrack = nil
		end
		data.CurrentAnimName = nil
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
-- DEBUG HELPERS
-- ============================================================
function HybridClientController:_ToggleDebug(enabled)
	DebugEnabled = enabled
	if enabled then
		DebugFolder = Workspace:FindFirstChild("_CullingDebug")
		if not DebugFolder then
			DebugFolder = Instance.new("Folder")
			DebugFolder.Name   = "_CullingDebug"
			DebugFolder.Parent = Workspace
		end
	else
		if DebugFolder then
			DebugFolder:Destroy()
			DebugFolder = nil
		end
		for _, data in pairs(ActiveRigs) do
			if data.DebugHighlight then
				data.DebugHighlight:Destroy()
				data.DebugHighlight = nil
			end
		end
		for _, group in pairs(CullGroups) do
			if group.DebugRadius then
				group.DebugRadius:Destroy()
				group.DebugRadius = nil
			end
		end
	end
end

function HybridClientController:_UpdateDebugVisuals()
	if not DebugEnabled then return end
	for ghost, data in pairs(ActiveRigs) do
		if not ghost.Parent then continue end
		local highlight = data.DebugHighlight
		if not highlight then
			highlight = Instance.new("SelectionBox")
			highlight.Name          = "CullDebug"
			highlight.Adornee       = ghost
			highlight.LineThickness = 0.05
			highlight.Transparency  = 0.5
			highlight.Parent        = DebugFolder
			data.DebugHighlight     = highlight
		end
		if data.IsCulled then
			highlight.Color3        = Color3.fromRGB(241,71,71)
			highlight.SurfaceColor3 = Color3.fromRGB(241,71,71)
		else
			highlight.Color3        = Color3.fromRGB(71,241,102)
			highlight.SurfaceColor3 = Color3.fromRGB(71,241,102)
		end
	end

	if FrameCounter % 100 == 0 then
		local totalRigs = 0
		for _ in pairs(ActiveRigs) do totalRigs += 1 end
		print(string.format(
			"[CULL DEBUG] Rigs: %d | Groups: %d | Batch: %.3fms (%d checked) | Group: %.3fms | VisibleUpdate: %.3fms (%d updated, %d face-skip)",
			totalRigs, #GroupOrder,
			PerformanceStats.BatchTime * 1000,  PerformanceStats.BatchChecks,
			PerformanceStats.GroupTime * 1000,
			PerformanceStats.VisibleUpdateTime * 1000, PerformanceStats.VisibleUpdateChecks,
			PerformanceStats.BackfaceSkips
		))
	end
end

function HybridClientController:_UpdateFrameDataVisuals(ghost, data, targetFPS, actualDist)
	local gui = ghost:FindFirstChild("FrameDataGui")
	if ghost:GetAttribute("ShowFrameData") == true then
		if not gui then
			gui = Instance.new("BillboardGui")
			gui.Name = "FrameDataGui"
			gui.Size = UDim2.fromOffset(200, 100)
			gui.StudsOffset = Vector3.new(0, 5, 0)
			gui.AlwaysOnTop = true
			gui.MaxDistance = 150

			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			text.BackgroundTransparency = 1
			text.TextColor3 = Color3.fromRGB(0, 255, 255)
			text.TextStrokeTransparency = 0
			text.TextSize = 12
			text.Font = Enum.Font.RobotoMono
			text.Parent = gui

			gui.Parent = ghost
		end
		
		gui.TextLabel.Text = string.format("Dist: %.1f\nTarget FPS: %.1f\nNext Upd: %.3fs", 
			actualDist, targetFPS, math.max(0, (1/targetFPS) - (data.TimeSinceLastUpdate or 0)))
	elseif gui then
		gui:Destroy()
	end
end

-- ============================================================
-- CULLING PHASES
-- ============================================================
function HybridClientController:_UpdateGroupCulling(camPos)
	local start      = os.clock()
	local numGroups  = #GroupOrder
	if numGroups == 0 then return end

	GroupCursor = (GroupCursor % numGroups) + 1
	local sgcId = GroupOrder[GroupCursor]
	local group = CullGroups[sgcId]
	if not group or group.MemberCount == 0 then return end

	if (FrameCounter - group.LastCheckFrame) < GROUP_CHECK_INTERVAL then return end
	group.LastCheckFrame = FrameCounter

	local sqDist
	if self.GroupDistanceOverride then
		sqDist = self.GroupDistanceOverride(sgcId, group, camPos)
	end

	if not sqDist then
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
	PerformanceStats.GroupTime = os.clock() - start
end

function HybridClientController:_UpdateBatchCulling(camPos)
	local start = os.clock()
	local count = #BatchedRigs
	if count == 0 then return end

	local checksThisFrame = math.min(BATCH_TARGET_SIZE, count)
	PerformanceStats.BatchChecks = checksThisFrame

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
	PerformanceStats.BatchTime = os.clock() - start
end

-- ============================================================
-- PUBLIC API
-- ============================================================
function HybridClientController:GetPerformanceStats()
	local totalRigs = 0
	for _ in pairs(ActiveRigs) do totalRigs += 1 end
	return {
		TotalRigs           = totalRigs,
		ActiveGroups        = #GroupOrder,
		BatchTime           = PerformanceStats.BatchTime,
		BatchChecks         = PerformanceStats.BatchChecks,
		GroupTime           = PerformanceStats.GroupTime,
		VisibleUpdateTime   = PerformanceStats.VisibleUpdateTime,
		VisibleUpdateChecks = PerformanceStats.VisibleUpdateChecks,
		BackfaceSkips       = PerformanceStats.BackfaceSkips,
		PendingUncullCount  = PendingCount,
	}
end

-- ============================================================
-- MOUNT RIG
-- ============================================================
function HybridClientController:MountRig(GhostPart: BasePart)
	if ActiveRigs[GhostPart] or GhostPart:GetAttribute("PreparingRig") then return end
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
			if #models > 0 then
				SourceRig = models[math.random(1, #models)]
			end
		end
	end

	if isDebugEnabled() then
		print(string.format("[Hybrid Debug] MountRig START for %s (Type: %s, ModelName: %s)", GhostPart.Name, RigType, tostring(ModelName)))
	end

	if not SourceRig or not SourceRig:IsA("Model") then
		warn("[Hybrid Debug] No source rig found for Type:", RigType, "ModelName:", ModelName, "in folder:", RigFolder and RigFolder:GetFullName() or "N/A")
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

			-- HOOK: game-specific appearance scripts (fire synchronously)
			HybridClientController.OnRigMounting:Fire(VisualRig, GhostPart, StagingFolder)

			if isDebugEnabled() then
				print(string.format("[Hybrid Debug] Rig cloned and staged for %s", GhostPart.Name))
			end

			-- Scale rig (game hooks can set RigScale attribute on GhostPart)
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
					if ok and track then
						LoadedTracks[animName] = track
					else
						warn(string.format("[Hybrid Debug] Failed to load anim %s (%s) for %s", animName, animId, GhostPart.Name))
					end
				end
			else
				warn(string.format("[Hybrid Debug] No Humanoid in rig for %s", GhostPart.Name))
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
			}
			ActiveRigs[GhostPart] = data

			if data.RenderNPC == false then
				-- Stay staged (hidden)
			elseif GhostPart:GetAttribute("NoCulling") == true then
				data.IsCulled = false
				addToVisible(GhostPart)
			elseif sgcId then
				registerToGroup(sgcId, GhostPart, data)
			else
				addToBatch(GhostPart)
			end

			-- Watch the generic "Culled" attribute (set by server culling systems)
			rigTrove:Connect(GhostPart:GetAttributeChangedSignal("Culled"), function()
				local d = ActiveRigs[GhostPart]
				if not d then return end
				local isCulled = GhostPart:GetAttribute("Culled") == true
				d.HiddenByCulled = isCulled
				if isCulled then
					removeFromVisible(GhostPart)
				elseif not d.IsCulled then
					addToVisible(GhostPart)
				end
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
					-- If it's time to show it, check culling and show if applicable
					if not d.IsCulled and not d.HiddenByCulled then
						addToVisible(GhostPart)
					end
				else
					-- Explicitly hide
					removeFromVisible(GhostPart)
				end
			end)
		end)

		if not success then
			warn(string.format("[Hybrid Debug] MountRig CRASHED for %s: %s", GhostPart.Name, tostring(err)))
		end
		GhostPart:SetAttribute("PreparingRig", nil)
	end)
end

-- ============================================================
-- DEATH HANDLING
-- ============================================================
function HybridClientController:HandleDeath(GhostPart, Data)
	if Data.IsDead then return end
	Data.IsDead = true

	-- Stop any playing animation
	if Data.CurrentTrack then
		Data.CurrentTrack:Stop(0.1) -- Smooth stop
		Data.CurrentTrack = nil
	end

	-- Implementation of Fade-out
	if Data.Rig then
		local fadeTime = 1.8
		local tweenInfo = TweenInfo.new(fadeTime, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
		
		for _, desc in ipairs(Data.Rig:GetDescendants()) do
			if desc:IsA("BasePart") then
				TweenService:Create(desc, tweenInfo, {Transparency = 1}):Play()
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				TweenService:Create(desc, tweenInfo, {Transparency = 1}):Play()
			end
		end
		
		-- Explicitly handle any UI (nametags)
		local nametag = Data.Rig:FindFirstChild("Name")
		if nametag then
			local label = nametag:FindFirstChildOfClass("TextLabel")
			if label then
				TweenService:Create(label, tweenInfo, {TextTransparency = 1, TextStrokeTransparency = 1}):Play()
			end
		end

		task.delay(fadeTime + 0.1, function()
			-- Immediately hide the rig from the visible registry after fade.
			removeFromVisible(GhostPart)
			
			-- Safety: The ghost might have been removed from the server already, 
			-- which triggers the Trove to destroy our Rig instance.
			if Data.Rig and Data.Rig.Parent then
				pcall(function()
					Data.Rig.Parent = StagingFolder
				end)
			end
		end)
	else
		-- Fallback if no rig, just remove from visible
		removeFromVisible(GhostPart)
	end
end

-- ============================================================
-- ANIMATION UPDATE
-- ============================================================
function HybridClientController:UpdateAnimations(GhostPart, Data, Velocity, ClientFolder)
	if Data.IsCulled or Data.HiddenByCulled then return end
	if Data.Rig.Parent ~= ClientFolder then return end

	local Speed        = Data.WalkSpeed
	local MovementState = Data.MovementState
	local VelocityMag  = Velocity.Magnitude
	local TargetAnimName = "Idle"

	if MovementState == "Moving" or VelocityMag > 0.5 then
		TargetAnimName = (Speed > 16) and "Run" or "Walk"
	end

	if Data.CurrentAnimName ~= TargetAnimName then
		if Data.CurrentTrack then Data.CurrentTrack:Stop(0.2) end
		local NewTrack = Data.Tracks[TargetAnimName]
		if NewTrack then
			local animSpeed = (TargetAnimName == "Walk" or TargetAnimName == "Run") and (Speed / 16) or 1
			NewTrack:Play(0.2, 1, animSpeed)
			Data.CurrentTrack    = NewTrack
			Data.CurrentAnimName = TargetAnimName
			Data.LastAnimSpeed   = animSpeed
		end
	elseif (TargetAnimName == "Walk" or TargetAnimName == "Run") and Data.CurrentTrack then
		local targetSpeed = Speed / 16
		local lastSpeed   = Data.LastAnimSpeed or 0
		if math.abs(targetSpeed - lastSpeed) > (lastSpeed * 0.05) then
			Data.CurrentTrack:AdjustSpeed(targetSpeed)
			Data.LastAnimSpeed = targetSpeed
		end
	end
end

-- ============================================================
-- START
-- ============================================================
function HybridClientController:KnitStart()
	local AI_Workspace = Workspace:WaitForChild("AI_Workspace")

	-- Listen for new Ghost Parts
	AI_Workspace.ChildAdded:Connect(function(child)
		if child:GetAttribute("IsHybrid") then
			self:MountRig(child)
		end
	end)

	-- Catch Ghost Parts that existed before the script ran
	for _, child in ipairs(AI_Workspace:GetChildren()) do
		if child:GetAttribute("IsHybrid") then
			self:MountRig(child)
		end
	end

	-- Toggle Listener
	Workspace:GetAttributeChangedSignal("NPC_Cull_Debug"):Connect(function()
		self:_ToggleDebug(Workspace:GetAttribute("NPC_Cull_Debug") == true)
	end)
	
	-- Centralized Death / CleanUp Handling
	CollectionService:GetInstanceAddedSignal("CleanUp"):Connect(function(ghost)
		local data = ActiveRigs[ghost]
		if data then
			self:HandleDeath(ghost, data)
		end
	end)
	
	-- Check for already dead ones (if any)
	for ghost, data in pairs(ActiveRigs) do
		if ghost:HasTag("CleanUp") then
			self:HandleDeath(ghost, data)
		end
	end

	self:_ToggleDebug(Workspace:GetAttribute("NPC_Cull_Debug") == true)

	-- Clean up visual rig when Ghost is removed from server
	AI_Workspace.ChildRemoved:Connect(function(child)
		if ActiveRigs[child] then
			local data = ActiveRigs[child]
			-- Unregister from the appropriate culling strategy
			if data.SGC_ID then
				unregisterFromGroup(child)
			else
				removeFromBatch(child)
			end
			if data.Trove then data.Trove:Destroy() end
			ActiveRigs[child] = nil
		end
	end)

	-- Main render loop: 3-phase culling + visible updates
	RunService.RenderStepped:Connect(function(dt)
		debug.profilebegin("HybridClient_RenderLoop")
		FrameCounter += 1
		if not CurrentCamera then CurrentCamera = Workspace.CurrentCamera end
		local camPos = CurrentCamera and CurrentCamera.CFrame.Position or Vector3.zero
		local camLookVector = CurrentCamera and CurrentCamera.CFrame.LookVector or Vector3.zAxisUnit

		-- Phase 1: Spatial group culling
		debug.profilebegin("Phase1_GroupCull")
		self:_UpdateGroupCulling(camPos)
		debug.profileend()

		-- Phase 2: Batched distance checking (ungrouped NPCs)
		debug.profilebegin("Phase2_BatchCull")
		self:_UpdateBatchCulling(camPos)
		debug.profileend()

		-- Phase 2.5: Staggered Unstaging
		debug.profilebegin("Phase2.5_StaggeredUnstage")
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
		debug.profileend()

		-- Phase 3: Update all rigs (visibility + lerp + animation)
		debug.profilebegin("Phase3_VisibleUpdate")
		
		local ClientFolder = getClientFolder()
		-- lerpAlpha is now computed per-NPC inside the throttle block using passedTime
		local updatedCount = 0
		local skippedCount = 0

		local bucketsToUpdate = {VisibleRigs}

		for _, currentBucket in ipairs(bucketsToUpdate) do
			for i, GhostPart in ipairs(currentBucket) do
				local Data = ActiveRigs[GhostPart]
				if not GhostPart or not GhostPart.Parent or not Data or not Data.Rig then continue end
				if Data.IsDead then continue end

				local velocity = GhostPart.AssemblyLinearVelocity
				local toGhost  = GhostPart.Position - camPos
				local distSq   = toGhost:Dot(toGhost)
				local backfaceMinSq = BACKFACE_MIN_DIST_SQ * CurrentQualityMultiplier * CurrentQualityMultiplier
				if toGhost:Dot(camLookVector) < BACKFACE_DOT_THRESHOLD and distSq > backfaceMinSq then
					if (FrameCounter + i) % THROTTLE_BACKFACE_INTERVAL ~= 0 then
						skippedCount += 1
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

				-- Performance Budget (First-Come-First-Serve) scaled by Graphics Quality
				local budget60 = AIConfig:Get("BudgetMax60FPS") * CurrentQualityMultiplier
				local budget30 = AIConfig:Get("BudgetMax30FPS") * CurrentQualityMultiplier
				local budget15 = AIConfig:Get("BudgetMax15FPS") * CurrentQualityMultiplier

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

				-- Update debug visuals if enabled
				if FrameCounter % 2 == 0 then
					self:_UpdateFrameDataVisuals(GhostPart, Data, targetFPS, actualDist)
				end

				local targetInterval = 1 / targetFPS
				Data.TimeSinceLastUpdate = (Data.TimeSinceLastUpdate or 0) + dt
				
				if Data.TimeSinceLastUpdate >= targetInterval then
					local passedTime = Data.TimeSinceLastUpdate
					Data.TimeSinceLastUpdate = 0
					updatedCount += 1

					-- Compute lerpAlpha from passedTime (elapsed since last update), not single-frame dt.
					-- This ensures the rig snaps the correct proportion toward the ghost regardless
					-- of how many frames were skipped by the frame-skip throttle.
					local lerpAlpha = math.clamp(passedTime / HYBRID_SMOOTHNESS, 0, 1)

					self:UpdateAnimations(GhostPart, Data, velocity, ClientFolder)

					if Data.Rig.Parent == StagingFolder then continue end

					local currentPivot  = Data.Rig:GetPivot()
					local predictedCFrame = currentPivot + (velocity * passedTime)
					local targetCFrame
					if Data.Initialized then
						targetCFrame   = GhostPart.CFrame
						Data.Initialized = nil
					else
						targetCFrame = predictedCFrame:Lerp(GhostPart.CFrame, lerpAlpha)
					end
					Data.Rig:PivotTo(targetCFrame)
				end
			end
		end
		PerformanceStats.VisibleUpdateTime = os.clock() - (os.clock() - 0) -- approximation
		PerformanceStats.VisibleUpdateChecks = updatedCount
		PerformanceStats.BackfaceSkips = skippedCount
		debug.profileend()

		-- Phase 4: Debug Visuals
		debug.profilebegin("Phase4_DebugVisuals")
		self:_UpdateDebugVisuals()
		debug.profileend()

		debug.profileend()
	end)
end

-- Export AnimationIDs table so callers can replace entries before Start()
HybridClientController.AnimationIDs = AnimationIDs

return HybridClientController
