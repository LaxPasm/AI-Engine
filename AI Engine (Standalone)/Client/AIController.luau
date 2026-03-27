--[[
	AIController.luau  (Standalone — no Knit required)
	====================================================================
	Handles animations for LEGACY (non-Hybrid) rigid NPC models.
	These are standard Humanoid R6/R15 models with a Humanoid inside,
	placed in Workspace.AI_Workspace by the server.

	USAGE (no Knit):
	    local AIController = require(path.to.AIController)
	    AIController:Start()

	HOW TO ADD AN NPC TYPE:
	    Add a function to AIController.LoadFunctions keyed by the
	    NPC's "Type" attribute. That function receives the NPC Model
	    and should load animations into AnimationCache:
	        AIController.LoadFunctions["MyType"] = function(npc: Model)
	            -- load animations, store in AnimationCache[npc]
	        end

	ATTRIBUTES READ FROM NPC MODELS:
	    Type          (string)   — which LoadFunction to use ("Default" fallback)
	    IsHybrid      (boolean)  — if true, this controller ignores it (Hybrid NPCs
	                               are handled by HybridClientController)
	    State         (string?)  — "Idle" | "Moving" — written back by this controller
	    MovementType  (string?)  — "Walk" | "Run" — which walk anim to play
]]

local Workspace         = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Players           = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Knit = require(Packages:WaitForChild("Knit"))

local AIConfig = require(ReplicatedStorage:WaitForChild("AIConfig"))

-- ============================================================
-- CONSTANTS
-- ============================================================
local ANIMATION_UPDATE_INTERVAL = AIConfig:Get("AnimUpdateInterval")  -- seconds between animation updates
local LOAD_SCAN_INTERVAL        = AIConfig:Get("AnimLoadScanInterval")   -- seconds between workspace scans for new NPCs
local ANIMATION_CULL_DISTANCE   = AIConfig:Get("AnimCullDistance")   -- studs; skip animation updates beyond this

local UserGameSettings = UserSettings():GetService("UserGameSettings")
local CurrentQualityMultiplier  = 1

local function UpdateQualityMultiplier()
	local quality = UserGameSettings.SavedQualityLevel.Value
	if quality == 0 then
		CurrentQualityMultiplier = 1
	else
		CurrentQualityMultiplier = 0.5 + (0.7 * (quality - 1) / 9)
	end
end
UpdateQualityMultiplier()
UserGameSettings:GetPropertyChangedSignal("SavedQualityLevel"):Connect(UpdateQualityMultiplier)

-- ============================================================
-- MODULE
-- ============================================================
local AIController = Knit.CreateController({
	Name = "AIController",
})

-- AnimationCache[npcModel] = {
--   Core   = { Idle = track, Walk = track, Run = track, ... },
--   Idles  = { track, track, ... }  (random idle variants)
--   Timers = { NextRandomIdle = number }
-- }
local AnimationCache = {}

local RandomSeed = Random.new(tick())

-- ============================================================
-- LOAD FUNCTIONS
-- Keyed by NPC "Type" attribute.  Add your own below.
-- Each function receives the NPC Model and should populate
-- AnimationCache[npc] with the structure above.
-- ============================================================

AIController.LoadFunctions = {
	-- Default: fallback for any NPC type with no specific load function.
	-- Replace the animation IDs with your own.
	Default = function(npc: Model)
		local Humanoid = npc:FindFirstChildOfClass("Humanoid")
		if not Humanoid then return end
		local Animator = Humanoid:FindFirstChildOfClass("Animator")
			or Instance.new("Animator", Humanoid)

		local function loadAnim(id: string)
			local anim = Instance.new("Animation")
			anim.AnimationId = id
			local ok, track = pcall(function() return Animator:LoadAnimation(anim) end)
			return ok and track or nil
		end

		-- TODO: Replace these IDs with your NPC's animations
		AnimationCache[npc] = {
			Core = {
				Walk    = loadAnim("rbxassetid://507767714"),
				Run     = loadAnim("rbxassetid://507767714"),
				IdleMain = loadAnim("rbxassetid://507766388"),
			},
			Idles  = {},   -- optional random idle variants
			Timers = { NextRandomIdle = time() + RandomSeed:NextNumber(5, 15) },
		}
	end,

	-- Add more NPC types here:
	-- MyNpcType = function(npc: Model) ... end,
}

-- ============================================================
-- INTERNAL HELPERS
-- ============================================================
local function loadNPC(npc: Model)
	if AnimationCache[npc] then return end
	if npc:HasTag("CleanUp") then return end

	local npcType = npc:GetAttribute("Type") or "Default"
	local fn = AIController.LoadFunctions[npcType]
		or AIController.LoadFunctions["Default"]

	if fn then pcall(fn, npc) end
end

local function updateNPCAnimation(npc: Model, playerPos: Vector3)
	if not AnimationCache[npc] then return end
	if not npc:IsDescendantOf(Workspace) then return end
	if not npc.PrimaryPart then return end
	if npc:HasTag("CleanUp") then return end

	local Humanoid = npc:FindFirstChildOfClass("Humanoid")
	local Animator = Humanoid and Humanoid:FindFirstChildOfClass("Animator")
	if not Animator then return end

	local Root = npc.PrimaryPart
	local dist = (playerPos - Root.Position).Magnitude
	if dist > ANIMATION_CULL_DISTANCE * CurrentQualityMultiplier then return end

	local isMoving = math.floor(Root.AssemblyLinearVelocity.Magnitude) > 0
	local cache    = AnimationCache[npc]
	local state    = npc:GetAttribute("State")

	if isMoving then
		if not state or state == "Idle" then
			for _, track in pairs(cache.Idles) do track:Stop() end
			if cache.Core.IdleMain then cache.Core.IdleMain:Stop(0.1) end

			local movementType = npc:GetAttribute("MovementType")
			if movementType == "Run" and cache.Core.Run then
				cache.Core.Run:Play()
			elseif cache.Core.Walk then
				cache.Core.Walk:Play()
			end

			cache.Timers.NextRandomIdle = time() + RandomSeed:NextNumber(5, 15)
			npc:SetAttribute("State", "Moving")
		end
	else
		if not state or state == "Moving" then
			if cache.Core.Walk then cache.Core.Walk:Stop() end
			if cache.Core.Run  then cache.Core.Run:Stop()  end
			if cache.Core.IdleMain then cache.Core.IdleMain:Play() end
			npc:SetAttribute("State", "Idle")
			cache.Timers.NextRandomIdle = time() + RandomSeed:NextNumber(5, 15)
		else
			-- Random idle variants
			if cache.Timers and time() > cache.Timers.NextRandomIdle then
				cache.Timers.NextRandomIdle = time() + RandomSeed:NextNumber(5, 15)
				local idles = {}
				for _, t in pairs(cache.Idles) do table.insert(idles, t) end
				if #idles > 0 then
					idles[Random.new():NextInteger(1, #idles)]:Play()
				end
			end
		end
	end
end

-- ============================================================
-- START
-- ============================================================
function AIController:KnitStart()
	local Client = Players.LocalPlayer
	local AIService = Knit.GetService("AIService")

	-- Handle NPCs that are already in the workspace
	local function onSpawn(npc)
		if npc:GetAttribute("IsHybrid") then return end
		loadNPC(npc)
	end

	AIService.Spawned:Connect(onSpawn)

	local animInterval = { Time = time(), Interval = ANIMATION_UPDATE_INTERVAL }
	local loadInterval = { Time = time(), Interval = LOAD_SCAN_INTERVAL }

	RunService.Heartbeat:Connect(function()
		local Character = Client.Character
		if not Character or not Character.PrimaryPart then return end

		local playerPos = Character.PrimaryPart.Position

		if time() - animInterval.Time > animInterval.Interval then
			animInterval.Time = time()
			local AI_Workspace = Workspace:FindFirstChild("AI_Workspace")
			if AI_Workspace then
				for _, npc in ipairs(AI_Workspace:GetChildren()) do
					if npc:GetAttribute("IsHybrid") then continue end
					updateNPCAnimation(npc, playerPos)
				end
			end
		end

		if time() - loadInterval.Time > loadInterval.Interval then
			loadInterval.Time = time()
			local AI_Workspace = Workspace:FindFirstChild("AI_Workspace")
			if AI_Workspace then
				for _, npc in ipairs(AI_Workspace:GetChildren()) do
					if npc:GetAttribute("IsHybrid") then continue end
					loadNPC(npc)
				end
			end
		end
	end)
end

return AIController
