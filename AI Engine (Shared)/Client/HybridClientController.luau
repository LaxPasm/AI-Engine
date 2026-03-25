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
local CollectionService = game:GetService("CollectionService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Knit = require(Packages:WaitForChild("Knit"))

-- Provide a globally accessible BindableEvent for ClientWorkers to fire across Actor boundaries
local RigMountingEvent = ReplicatedStorage:FindFirstChild("HybridRigMountingEvent")
if not RigMountingEvent then
	RigMountingEvent = Instance.new("BindableEvent")
	RigMountingEvent.Name = "HybridRigMountingEvent"
	RigMountingEvent.Parent = ReplicatedStorage
end

-- Create the _RigStaging folder if it doesn't exist
local StagingFolder = ReplicatedStorage:FindFirstChild("_RigStaging")
if not StagingFolder then
	StagingFolder = Instance.new("Folder")
	StagingFolder.Name = "_RigStaging"
	StagingFolder.Parent = ReplicatedStorage
end

-- Create the Client_Rigs folder if it doesn't exist
local ClientFolder = Workspace:FindFirstChild("Client_Rigs")
if not ClientFolder then
	ClientFolder = Instance.new("Folder")
	ClientFolder.Name = "Client_Rigs"
	ClientFolder.Parent = Workspace
end

local HybridClientController = Knit.CreateController({
	Name = "HybridClientController",
})

HybridClientController.OnRigMounting = RigMountingEvent

-- Export AnimationIDs table so callers can optionally modify it. 
-- Note: Since ClientWorkers are spawned inside Actors, they will NOT see this table modification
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
	local existing = AI_Workspace:GetChildren()
	for _, child in ipairs(existing) do
		if child:GetAttribute("IsHybrid") then
			local hasWorker = false
			for i=1, 8 do -- check up to 8 workers
				if CollectionService:HasTag(child, "RenderingWorker"..i) then hasWorker = true; break end
			end
			if not hasWorker then
				ClientWorkerManager:AssignWorker(child)
			end
		end
	end

	-- Watchdog: Re-assign if RenderingWorker tags are stripped but ghost remains
	for i=1, 8 do
		local tagName = "RenderingWorker"..i
		CollectionService:GetInstanceRemovedSignal(tagName):Connect(function(ghost)
			if not ghost.Parent then return end -- NPC was destroyed, ignore
			if not ghost:GetAttribute("IsHybrid") then return end
			
			-- Tag removed, check if it was a re-assignment or a stripping
			task.defer(function()
				if not ghost.Parent then return end
				local stillHasTag = false
				for j=1, 8 do
					if CollectionService:HasTag(ghost, "RenderingWorker"..j) then stillHasTag = true; break end
				end
				if not stillHasTag then
					ClientWorkerManager:AssignWorker(ghost)
				end
			end)
		end)
	end
end

function HybridClientController:GetPerformanceStats()
	local stats = {
		TotalRigs = #CollectionService:GetTagged("AI"),
		ActiveGroups = 0,
		BatchTime = 0,
		BatchChecks = 0,
		GroupTime = 0,
		VisibleUpdateTime = 0,
		VisibleUpdateChecks = 0,
		BackfaceSkips = 0,
		PendingUncullCount = 0,
	}

	local ST_Registry = game:GetService("SharedTableRegistry")
	local statsTable = ST_Registry:GetSharedTable("AI_ClientStats")

	if statsTable then
		for _, workerStats in statsTable do
			if typeof(workerStats) == "SharedTable" then
				stats.ActiveGroups       += (workerStats.ActiveGroups or 0)
				stats.BatchTime          += (workerStats.BatchTime or 0)
				stats.BatchChecks        += (workerStats.BatchChecks or 0)
				stats.GroupTime          += (workerStats.GroupTime or 0)
				stats.VisibleUpdateTime  += (workerStats.VisibleUpdateTime or 0)
				stats.VisibleUpdateChecks += (workerStats.VisibleUpdateChecks or 0)
				stats.BackfaceSkips      += (workerStats.BackfaceSkips or 0)
				stats.PendingUncullCount += (workerStats.PendingUncullCount or 0)
			end
		end
	end

	return stats
end

return HybridClientController
