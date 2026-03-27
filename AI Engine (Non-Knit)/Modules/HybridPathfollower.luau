local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")

local AI_Workspace = Workspace:FindFirstChild("AI_Workspace")

local CachedRaycastParams = RaycastParams.new()
CachedRaycastParams.FilterType = Enum.RaycastFilterType.Exclude

if AI_Workspace then
	CachedRaycastParams.FilterDescendantsInstances = {AI_Workspace}
else
	warn("[HybridPathfollower] AI_Workspace folder not found in Workspace. Collision filtering may be degraded.")
end

local Packages = ReplicatedStorage:WaitForChild("Packages")

local ShortUUID   = require(Packages.ShortUUID)
local Promise     = require(Packages.Promise)
local TaskQueue   = require(Packages.TaskQueue)
local TweenPlus   = require(Packages["Tween+"])

local ModulesFolder = script.Parent
local AIConfig    = require(ModulesFolder:WaitForChild("AIConfig"))
local AIEventBus  = require(ModulesFolder:WaitForChild("AIEventBus"))

-- Tween+ options shared by every waypoint segment.
-- Replicate = false  → zero client traffic for ghost-part tweens.
-- FPS = 30           → server ticks at 30 Hz (was manual 22 Hz before).
local TWEEN_OPTIONS_BASE = {
	EasingStyle    = "Linear",
	EasingDirection = "In",
	Replicate      = false,
	FPS            = AIConfig:Get("TweenBaseFPS"),
}

local PathcheckingQueue = TaskQueue.new(function(queueBatch)
	local i = 1
	while i <= #queueBatch do
		local request = queueBatch[i]

		if not request.IsCancelled() and request.Follower.Ghost and request.Follower.Ghost.Parent then
			local Success, Error = pcall(function()
				request.Follower.Path:ComputeAsync(request.StartPos, request.TargetPosition)
			end)

			if not request.IsCancelled() then
				if Success and request.Follower.Path.Status == Enum.PathStatus.Success then
					request.Resolve(request.Follower.Path:GetWaypoints())
				else
					request.Reject(Error or "Path computation failed")
				end
			end
			task.wait()
		end
		i += 1
	end
end)

local HybridPathfollower = {}
HybridPathfollower.__index = HybridPathfollower

-- Tuning from AIConfig
local WAYPOINT_REACHED_THRESHOLD = AIConfig:Get("WaypointReachedThreshold")
local GROUNDCAST_INTERVAL        = AIConfig:Get("GroundcastInterval")

-- Store active paths so they can be cleaned up
local ActiveFollowers = {}

function HybridPathfollower.new(GhostPart: BasePart, WalkSpeedOffset: number?)
	local self = setmetatable({}, HybridPathfollower)

	self.Ghost      = GhostPart
	self.UUID       = GhostPart:GetAttribute("UUID") or ShortUUID.GetUUID(self)
	self.WalkSpeed  = GhostPart:GetAttribute("WalkSpeed") or 16
	if WalkSpeedOffset then
		self.WalkSpeed += WalkSpeedOffset
	end

	self.Path = PathfindingService:CreatePath({
		AgentRadius    = AIConfig:Get("PathAgentRadius"),
		AgentHeight    = AIConfig:Get("PathAgentHeight"),
		AgentCanJump   = true,
		AgentCanClimb  = false,
		WaypointSpacing = AIConfig:Get("PathWaypointSpacing"),
	})

	self.Waypoints       = {}
	self.CurrentIndex    = 1
	self.IsMoving        = false
	self.IsComputing     = false
	self._lastTargetPos  = nil
	self._lastRaycast    = 0
	self._activeTween    = nil  -- Currently running Tween+ tween
	self._tweenConn      = nil  -- Updated-signal connection for Y correction
	self._segmentThread  = nil  -- task.delay thread for segment completion

	-- Clean up any existing follower for this Ghost
	if ActiveFollowers[self.Ghost] then
		ActiveFollowers[self.Ghost]:Destroy()
	end
	ActiveFollowers[self.Ghost] = self

	return self
end

-- ─── Internal helpers ─────────────────────────────────────────────────────────

-- Cancel the active tween (if any), its Updated signal connection, and the
-- completion delay thread.
function HybridPathfollower:_cancelActiveTween()
	-- Cancel the segment completion timer first so onComplete never fires.
	if self._segmentThread then
		task.cancel(self._segmentThread)
		self._segmentThread = nil
	end
	if self._tweenConn then
		self._tweenConn:Disconnect()
		self._tweenConn = nil
	end
	if self._activeTween then
		self._activeTween:Destroy()
		self._activeTween = nil
	end
end

-- Apply a Y correction so the ghost hugs the ground.
function HybridPathfollower:_groundcast()
	if not self.Ghost or not self.Ghost.Parent then return end
	local now = os.clock()
	if now - self._lastRaycast < GROUNDCAST_INTERVAL then return end
	self._lastRaycast = now

	local CurrentPos = self.Ghost.CFrame.Position
	local RayOrigin  = CurrentPos + Vector3.new(0, 0.6, 0)
	local RayResult  = Workspace:Raycast(RayOrigin, Vector3.new(0, -5, 0), CachedRaycastParams)

	if RayResult then
		-- Snap the ghost's Y to the ground surface without interrupting XZ motion.
		local cf = self.Ghost.CFrame
		self.Ghost.CFrame = CFrame.new(cf.X, RayResult.Position.Y, cf.Z) * (cf - cf.Position)
	end
end

-- Start a Tween+ tween for one waypoint segment (fromCF → toCF).
-- `onComplete` is called via task.delay after tweenTime seconds, ensuring
-- completion is independent of the Tween+ Signal library being available.
function HybridPathfollower:_tweenSegment(fromCF: CFrame, toCF: CFrame, walkSpeed: number, onComplete: () -> ())
	if not self.Ghost or not self.Ghost.Parent then return end

	local distance = (toCF.Position - fromCF.Position).Magnitude
	if distance < WAYPOINT_REACHED_THRESHOLD then
		-- Already close enough; skip straight to completion.
		onComplete()
		return
	end

	local tweenTime = distance / math.max(walkSpeed, 0.1)

	-- Snap ghost to the exact start CFrame to avoid drift from a previous segment.
	self.Ghost.CFrame = fromCF

	-- Dynamic FPS Throttling:
	-- If Culled is true, we are in ghost mode (no one sees the rig).
	-- We can drop to 10 FPS to save server resources.
	local isCulled = self.Ghost:GetAttribute("Culled") == true
	local targetFPS = if isCulled then AIConfig:Get("TweenCulledFPS") else (TWEEN_OPTIONS_BASE.FPS or 30)

	local tween = TweenPlus(self.Ghost, { CFrame = toCF }, {
		Time            = tweenTime,
		EasingStyle     = TWEEN_OPTIONS_BASE.EasingStyle,
		EasingDirection = TWEEN_OPTIONS_BASE.EasingDirection,
		Replicate       = TWEEN_OPTIONS_BASE.Replicate,
		FPS             = targetFPS,
	})

	self._activeTween = tween

	if self._tweenConn then self._tweenConn:Disconnect() end
	self._tweenConn = nil

	tween:Start()

	-- Cancel any previous completion timer, then schedule a new one.
	-- We do NOT rely on tween.Completed because Tween+ only fires it when the
	-- Signal library is tagged — if it isn't, the whole waypoint chain silently
	-- stalls. task.delay is unconditional and always fires after tweenTime.
	if self._segmentThread then
		task.cancel(self._segmentThread)
	end
	local capturedTween = tween
	self._segmentThread = task.delay(tweenTime, function()
		self._segmentThread = nil
		-- Snap to exact end position to prevent drift accumulation.
		if self.Ghost and self.Ghost.Parent then
			self.Ghost.CFrame = toCF
		end
		-- Clean up tween resources.
		if self._tweenConn then
			self._tweenConn:Disconnect()
			self._tweenConn = nil
		end
		if self._activeTween == capturedTween then
			self._activeTween = nil
		end
		pcall(function() capturedTween:Destroy() end)
		-- Advance to next waypoint.
		onComplete()
	end)
end

-- Walk through all remaining waypoints starting at `startIndex`.
function HybridPathfollower:_advanceWaypoints(startIndex: number)
	if not self.IsMoving or not self.Ghost or not self.Ghost.Parent then return end

	local idx = startIndex
	if idx > #self.Waypoints then
		self:Stop()
		return
	end

	local currentWalkSpeed = self.Ghost:GetAttribute("WalkSpeed") or self.WalkSpeed

	-- Build the segment: from current ghost CFrame to this waypoint.
	local fromCF  = self.Ghost.CFrame
	local fromPos = fromCF.Position
	local wp      = self.Waypoints[idx]
	-- Use the waypoint's actual Y so ramps/stairs reach the right elevation;
	-- the Updated groundcast corrects it during travel.
	local toPos   = wp.Position

	-- Build toCF: face towards the waypoint, positioned at the waypoint.
	local direction = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
	local toCF
	if direction.Magnitude > 0.01 then
		toCF = CFrame.lookAt(toPos, toPos + direction)
	else
		-- No horizontal movement (pure vertical or same XZ); preserve current facing.
		toCF = CFrame.new(toPos) * (fromCF - fromCF.Position)
	end

	-- Handle jump action that accompanies this waypoint.
	local function applyJump()
		if wp.Action == Enum.PathWaypointAction.Jump then
			if self.Ghost:IsA("Model") and self.Ghost.PrimaryPart then
				self.Ghost.PrimaryPart:ApplyImpulse(Vector3.new(0, self.Ghost.PrimaryPart.AssemblyMass * 15, 0))
			elseif self.Ghost:IsA("BasePart") then
				self.Ghost:ApplyImpulse(Vector3.new(0, self.Ghost.AssemblyMass * 15, 0))
			end
		end
	end

	self:_tweenSegment(fromCF, toCF, currentWalkSpeed, function()
		if not self.IsMoving then return end
		applyJump()
		self.CurrentIndex = idx + 1
		self:_advanceWaypoints(self.CurrentIndex)
	end)
end

-- ─── Public API ───────────────────────────────────────────────────────────────

function HybridPathfollower:MoveTo(TargetPosition: Vector3)
	local StartPos = self.Ghost:IsA("Model") and self.Ghost:GetPivot().Position or self.Ghost.Position

	-- Throttling: Ignore if target is basically the same as last computed
	if self._lastTargetPos and (TargetPosition - self._lastTargetPos).Magnitude < 2 then
		return false
	end

	-- Don't restart computation if already computing unless target moved significantly
	if self.IsComputing and self._lastTargetPos and (TargetPosition - self._lastTargetPos).Magnitude < 5 then
		return false
	end

	self._lastTargetPos = TargetPosition
	local Follower = self

	if self._currentPathPromise then
		self._currentPathPromise:cancel()
	end

	-- Cancel any in-flight motion immediately so position is current when the
	-- new path arrives.
	self:_cancelActiveTween()
	self.IsMoving    = false
	self.IsComputing = true

	self._currentPathPromise = Promise.new(function(resolve, reject, onCancel)
		local isCancelled = false
		onCancel(function() isCancelled = true end)

		PathcheckingQueue:Add({
			Follower        = Follower,
			StartPos        = StartPos,
			TargetPosition  = TargetPosition,
			Resolve         = resolve,
			Reject          = reject,
			IsCancelled     = function() return isCancelled end,
		})
	end)

	self._currentPathPromise:andThen(function(Waypoints)
		self.IsComputing = false
		self.Waypoints   = Waypoints
		self.CurrentIndex = 2 -- Index 1 is always the start position
		self.IsMoving    = true
		self.Ghost:SetAttribute("MovementState", "Moving")
		AIEventBus.PathStarted:Fire(self.Ghost, self._lastTargetPos)
		-- Kick off the tween chain.
		self:_advanceWaypoints(self.CurrentIndex)
	end):catch(function(_err)
		self.IsComputing = false
		AIEventBus.PathFailed:Fire(self.Ghost, self._lastTargetPos, tostring(_err))
		self:Stop()
	end)

	return true
end

-- The logic for Y-correction (ground adherence) is called here.
function HybridPathfollower:Update(_deltaTime: number)
	if self.IsMoving then
		self:_groundcast()
	end
end

function HybridPathfollower:Stop()
	self:_cancelActiveTween()

	if self._currentPathPromise then
		self._currentPathPromise:cancel()
		self._currentPathPromise = nil
	end

	self.IsMoving    = false
	self.IsComputing = false
	self.Waypoints   = {}
	self.CurrentIndex = 1

	if self.Ghost and self.Ghost.Parent then
		self.Ghost:SetAttribute("MovementState", "Idle")
	end
end

function HybridPathfollower:Destroy()
	self:Stop()
	ActiveFollowers[self.Ghost] = nil
	self.Ghost = nil
end

return HybridPathfollower
