local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer
local PlayerScripts = LocalPlayer:WaitForChild("PlayerScripts")

-- Paths
local Shared = script.Parent.Parent
local Modules = Shared:WaitForChild("Modules")
local Data = Shared:WaitForChild("Data")

local AIConfig = require(Modules:WaitForChild("AIConfig"))

local ClientWorkerManager = {
	Settings = {
		MaxWorkers = AIConfig:Get("MaxClientWorkers") or 4,
	},
	ActorFolder = nil,
}

local nextWorkerSlotId = 1

function ClientWorkerManager:Start()
	-- Create a folder in PlayerScripts to hold the ClientWorker Actors
	local actorFolder = PlayerScripts:FindFirstChild("AI_ClientWorkers")
	if not actorFolder then
		actorFolder = Instance.new("Folder")
		actorFolder.Name = "AI_ClientWorkers"
		actorFolder.Parent = PlayerScripts
	end
	self.ActorFolder = actorFolder

	local WorkerScriptTemplate = Data:WaitForChild("ClientWorker")

	for i = 1, self.Settings.MaxWorkers do
		self:StartActor(WorkerScriptTemplate)
	end
	
	-- Distribute any already-existing GhostParts? HybridClientController will handle sending them
end

function ClientWorkerManager:StartActor(WorkerScriptTemplate)
	if #self.ActorFolder:GetChildren() >= self.Settings.MaxWorkers then
		return
	end

	local slotId = nextWorkerSlotId
	nextWorkerSlotId += 1

	local workerName = "ClientWorker" .. tostring(slotId)
	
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
		warn("[ClientWorkerManager] No ClientWorkers running!")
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
		-- Remove existing ClientWorker tags if reassigning
		for _, w in ipairs(Workers) do
			if CollectionService:HasTag(npc, w.Name) then
				CollectionService:RemoveTag(npc, w.Name)
			end
		end

		CollectionService:AddTag(npc, targetWorker.Name)
		-- Optional: Keep track of worker name on the part
		npc:SetAttribute("ClientWorker", targetWorker.Name)
	end
end

return ClientWorkerManager
