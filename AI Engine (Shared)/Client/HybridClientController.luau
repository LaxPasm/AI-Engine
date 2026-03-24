--[[
	HybridClientController.luau  (V3 Multithreaded Engine)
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
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace         = game:GetService("Workspace")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Knit = require(Packages:WaitForChild("Knit"))

-- Provide a globally accessible BindableEvent for ClientWorkers to fire across Actor boundaries
local RigMountingEvent = ReplicatedStorage:FindFirstChild("HybridRigMountingEvent")
if not RigMountingEvent then
	RigMountingEvent = Instance.new("BindableEvent")
	RigMountingEvent.Name = "HybridRigMountingEvent"
	RigMountingEvent.Parent = ReplicatedStorage
end

local HybridClientController = Knit.CreateController({
	Name = "HybridClientController",
})

HybridClientController.OnRigMounting = RigMountingEvent

-- Export AnimationIDs table so callers can optionally modify it. 
-- Wait: Since ClientWorkers are spawned inside Actors, they will NOT see this table modification
-- unless they require this module and Knit allows it. Due to Actor sandboxing, 
-- custom animations should ideally be passed via Attributes or modified directly in ClientWorker.client.luau.
HybridClientController.AnimationIDs = {
	Idle = "rbxassetid://73075695707720",
	Walk = "rbxassetid://81055692722800",
	Run  = "rbxassetid://507767714",
	Death = "rbxassetid://913376220",
}

-- ============================================================
-- START
-- ============================================================
function HybridClientController:KnitStart()
	local ClientWorkerManager = require(script.Parent:WaitForChild("ClientWorkerManager"))
	ClientWorkerManager:Start()

	local AI_Workspace = Workspace:WaitForChild("AI_Workspace")

	-- Listen for new Ghost Parts
	AI_Workspace.ChildAdded:Connect(function(child)
		if child:GetAttribute("IsHybrid") then
			ClientWorkerManager:AssignWorker(child)
		end
	end)

	-- Catch Ghost Parts that existed before the script ran
	for _, child in ipairs(AI_Workspace:GetChildren()) do
		if child:GetAttribute("IsHybrid") then
			ClientWorkerManager:AssignWorker(child)
		end
	end
end

return HybridClientController
