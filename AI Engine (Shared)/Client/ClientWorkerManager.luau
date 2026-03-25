local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer
local PlayerScripts = LocalPlayer:WaitForChild("PlayerScripts")

local AIConfig = require(ReplicatedStorage:WaitForChild("AIConfig"))

local ClientWorkerManager = {
	Settings = {
		MaxWorkers = AIConfig:Get("MaxClientWorkers") or 4,
	},
	ActorFolder = nil,
	StatsTable = nil,
}

local ST_Registry = game:GetService("SharedTableRegistry")

local nextWorkerSlotId = 1

function ClientWorkerManager:Start()
	-- Create a folder in PlayerScripts to hold the RenderingWorker Actors
	local actorFolder = PlayerScripts:FindFirstChild("AI_RenderingWorkers")
	if not actorFolder then
		actorFolder = Instance.new("Folder")
		actorFolder.Name = "AI_RenderingWorkers"
		actorFolder.Parent = PlayerScripts
	end
	self.ActorFolder = actorFolder
	
	-- Initialize SharedTable for performance stats
	self.StatsTable = SharedTable.new()
	ST_Registry:SetSharedTable("AI_ClientStats", self.StatsTable)

	local WorkerScriptTemplate = script.Parent:WaitForChild("ClientWorker")

	for i = 1, self.Settings.MaxWorkers do
		self:StartActor(WorkerScriptTemplate)
	end
end

function ClientWorkerManager:StartActor(WorkerScriptTemplate)
	if #self.ActorFolder:GetChildren() >= self.Settings.MaxWorkers then
		return
	end

	local slotId = nextWorkerSlotId
	nextWorkerSlotId += 1

	local workerName = "RenderingWorker" .. tostring(slotId)
	
	local clone = Instance.new("Actor")
	clone.Name = workerName
	clone.Parent = self.ActorFolder

	local workerScript = WorkerScriptTemplate:Clone()
	workerScript.Name = workerName
	workerScript.Parent = clone
	workerScript.Enabled = true

	return clone
end

function ClientWorkerManager:AssignWorker(npc: BasePart)
	if not npc or not npc:GetAttribute("IsHybrid") then
		return
	end
	
	if not self.ActorFolder or #self.ActorFolder:GetChildren() == 0 then
		warn("[ClientWorkerManager] No RenderingWorkers running!")
		return
	end

	local Workers = self.ActorFolder:GetChildren()
	local targetWorker = Workers[1]
	local leastLoad = math.huge

	-- Find actor with the least load
	for _, worker in ipairs(Workers) do
		local loadCount = #CollectionService:GetTagged(worker.Name)
		if loadCount < leastLoad then
			leastLoad = loadCount
			targetWorker = worker
		end
	end

	if targetWorker then
		-- Check if already assigned to A valid worker
		local currentWorker = npc:GetAttribute("RenderingWorker")
		if currentWorker and self.ActorFolder:FindFirstChild(currentWorker) and CollectionService:HasTag(npc, currentWorker) then
			-- Already correctly assigned, do nothing
			return
		end

		-- Remove existing RenderingWorker tags if reassigning (only if absolutely necessary)
		for _, w in ipairs(Workers) do
			if CollectionService:HasTag(npc, w.Name) then
				CollectionService:RemoveTag(npc, w.Name)
			end
		end

		CollectionService:AddTag(npc, targetWorker.Name)
		npc:SetAttribute("RenderingWorker", targetWorker.Name)
	else
		warn("[ClientWorkerManager] Failed to find target worker for", npc.Name)
	end
end

return ClientWorkerManager
