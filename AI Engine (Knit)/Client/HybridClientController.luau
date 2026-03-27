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
local Players           = game:GetService("Players")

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
			ClientWorkerManager:ReconcileWorkerCount()
			ClientWorkerManager:AssignWorker(child)
		end
	end)

	AI_Workspace.ChildRemoved:Connect(function(child)
		if child:GetAttribute("IsHybrid") then
			ClientWorkerManager:ReconcileWorkerCount()
		end
	end)

	-- Catch Ghost Parts that existed before the script ran
	local existing = AI_Workspace:GetChildren()
	for _, child in ipairs(existing) do
		if child:GetAttribute("IsHybrid") then
			local currentWorker = child:GetAttribute("RenderingWorker")
			local hasWorker = currentWorker and CollectionService:HasTag(child, currentWorker)
			if not hasWorker then
				ClientWorkerManager:AssignWorker(child)
			end
		end
	end

	-- Watchdog: periodically re-assign untagged ghosts and cleanup drained workers.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if not AI_Workspace.Parent then
				break
			end

			ClientWorkerManager:ReconcileWorkerCount()
			for _, ghost in ipairs(AI_Workspace:GetChildren()) do
				if ghost:GetAttribute("IsHybrid") then
					local currentWorker = ghost:GetAttribute("RenderingWorker")
					local hasWorker = currentWorker and CollectionService:HasTag(ghost, currentWorker)
					if not hasWorker then
						ClientWorkerManager:AssignWorker(ghost)
					end
				end
			end
		end
	end)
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

function HybridClientController:GetRenderingWorkerStats()
	local player = Players.LocalPlayer
	local playerScripts = player and player:FindFirstChild("PlayerScripts")
	local actorFolder = playerScripts and playerScripts:FindFirstChild("AI_RenderingWorkers")
	local workers = if actorFolder then actorFolder:GetChildren() else {}

	local workerRows = {}
	local totalAssigned = 0
	local minLoad = math.huge
	local maxLoad = 0
	local stepTimeTotal = 0
	local stepTimeCount = 0
	local hzTotal = 0
	local hzCount = 0
	local throughputTotal = 0
	local throughputCount = 0
	local batchTimeTotalMs = 0
	local batchTimeCount = 0
	local groupTimeTotalMs = 0
	local groupTimeCount = 0
	local visibleTimeTotalMs = 0
	local visibleTimeCount = 0

	local ST_Registry = game:GetService("SharedTableRegistry")
	local statsTable = ST_Registry:GetSharedTable("AI_ClientStats")

	for _, worker in ipairs(workers) do
		local load = #CollectionService:GetTagged(worker.Name)
		totalAssigned += load
		if load < minLoad then minLoad = load end
		if load > maxLoad then maxLoad = load end

		local sharedStats = statsTable and statsTable[worker.Name]
		local stepTimeMs = sharedStats and sharedStats.StepTimeMs or nil
		local hz = sharedStats and sharedStats.Hz or nil
		local throughput = sharedStats and sharedStats.Throughput or nil
		local batchTimeMs = (sharedStats and type(sharedStats.BatchTime) == "number") and (sharedStats.BatchTime * 1000) or nil
		local groupTimeMs = (sharedStats and type(sharedStats.GroupTime) == "number") and (sharedStats.GroupTime * 1000) or nil
		local visibleUpdateTimeMs = (sharedStats and type(sharedStats.VisibleUpdateTime) == "number") and (sharedStats.VisibleUpdateTime * 1000) or nil

		if type(stepTimeMs) == "number" then
			stepTimeTotal += stepTimeMs
			stepTimeCount += 1
		end
		if type(hz) == "number" then
			hzTotal += hz
			hzCount += 1
		end
		if type(throughput) == "number" then
			throughputTotal += throughput
			throughputCount += 1
		end
		if type(batchTimeMs) == "number" then
			batchTimeTotalMs += batchTimeMs
			batchTimeCount += 1
		end
		if type(groupTimeMs) == "number" then
			groupTimeTotalMs += groupTimeMs
			groupTimeCount += 1
		end
		if type(visibleUpdateTimeMs) == "number" then
			visibleTimeTotalMs += visibleUpdateTimeMs
			visibleTimeCount += 1
		end

		table.insert(workerRows, {
			Name = worker.Name,
			Load = load,
			Alive = worker.Parent == actorFolder,
			StepTimeMs = stepTimeMs,
			Hz = hz,
			Throughput = throughput,
			BatchTimeMs = batchTimeMs,
			GroupTimeMs = groupTimeMs,
			VisibleUpdateTimeMs = visibleUpdateTimeMs,
		})
	end

	if #workers == 0 then
		minLoad = 0
	end

	table.sort(workerRows, function(a, b)
		return a.Name < b.Name
	end)

	return {
		WorkerCount = #workers,
		TotalAssigned = totalAssigned,
		MinLoad = minLoad,
		MaxLoad = maxLoad,
		AvgLoad = if #workers > 0 then totalAssigned / #workers else 0,
		ImbalanceDelta = if #workers > 0 then maxLoad - minLoad else 0,
		AvgStepTimeMs = if stepTimeCount > 0 then stepTimeTotal / stepTimeCount else nil,
		AvgHz = if hzCount > 0 then hzTotal / hzCount else nil,
		AvgThroughput = if throughputCount > 0 then throughputTotal / throughputCount else nil,
		AvgBatchTimeMs = if batchTimeCount > 0 then batchTimeTotalMs / batchTimeCount else nil,
		AvgGroupTimeMs = if groupTimeCount > 0 then groupTimeTotalMs / groupTimeCount else nil,
		AvgVisibleUpdateTimeMs = if visibleTimeCount > 0 then visibleTimeTotalMs / visibleTimeCount else nil,
		Workers = workerRows,
	}
end

return HybridClientController
