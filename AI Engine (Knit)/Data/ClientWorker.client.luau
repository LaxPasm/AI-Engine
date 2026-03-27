local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local LocalPlayer = Players.LocalPlayer
local PlayerScripts = LocalPlayer:WaitForChild("PlayerScripts")

local AIConfig = require(ReplicatedStorage:WaitForChild("AIConfig"))

local ClientWorkerManager = {
	Settings = {
		MaxWorkers = AIConfig:Get("MaxClientWorkers") or 4,
		NPCsPerWorker = AIConfig:Get("NPCsPerClientWorker") or 8,
	},
	ActorFolder = nil,
	StatsTable = nil,
	DrainingActors = {},
}

local ST_Registry = game:GetService("SharedTableRegistry")

local nextWorkerSlotId = 1
local freeWorkerSlots = {}

local function ReleaseWorkerSlot(actorName: string)
	local slotIndex = tonumber(string.match(actorName, "^RenderingWorker(%d+)$"))
	if slotIndex then
		table.insert(freeWorkerSlots, slotIndex)
		table.sort(freeWorkerSlots)
	end
end

local function CountNonDrainingWorkers(manager)
	if not manager.ActorFolder then
		return 0
	end
	local n = 0
	for _, worker in ipairs(manager.ActorFolder:GetChildren()) do
		if not manager.DrainingActors[worker] then
			n += 1
		end
	end
	return n
end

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
	self:StartActor(WorkerScriptTemplate)
end

function ClientWorkerManager:StartActor(WorkerScriptTemplate)
	if CountNonDrainingWorkers(self) >= self.Settings.MaxWorkers then
		return
	end

	local slotId
	if #freeWorkerSlots > 0 then
		slotId = table.remove(freeWorkerSlots, 1)
	else
		slotId = nextWorkerSlotId
		nextWorkerSlotId += 1
	end

	local workerName = "RenderingWorker" .. tostring(slotId)
	
	local clone = Instance.new("Actor")
	clone.Name = workerName
	clone.Parent = self.ActorFolder

	local workerScript = WorkerScriptTemplate:Clone()
	workerScript.Name = workerName
	workerScript.Parent = clone
	workerScript.Enabled = true
	self.DrainingActors[clone] = nil

	return clone
end

function ClientWorkerManager:DrainActor(actor: Actor)
	if not actor or not self.ActorFolder or not self.ActorFolder:FindFirstChild(actor.Name) then
		return
	end

	self.DrainingActors[actor] = true
end

function ClientWorkerManager:RemoveActor(actor: Actor)
	if not actor or not self.ActorFolder or not self.ActorFolder:FindFirstChild(actor.Name) then
		return
	end

	for _, ghost in ipairs(CollectionService:GetTagged(actor.Name)) do
		CollectionService:RemoveTag(ghost, actor.Name)
		if ghost:GetAttribute("RenderingWorker") == actor.Name then
			ghost:SetAttribute("RenderingWorker", nil)
		end
	end

	self.DrainingActors[actor] = nil
	ReleaseWorkerSlot(actor.Name)
	actor:Destroy()
end

function ClientWorkerManager:CleanupDrainedActors()
	if not self.ActorFolder then
		return
	end

	for actor in pairs(self.DrainingActors) do
		if not self.ActorFolder:FindFirstChild(actor.Name) then
			self.DrainingActors[actor] = nil
		elseif #CollectionService:GetTagged(actor.Name) <= 0 then
			self:RemoveActor(actor)
		end
	end
end

function ClientWorkerManager:ReconcileWorkerCount()
	if not self.ActorFolder then
		return
	end

	local AI_Workspace = workspace:FindFirstChild("AI_Workspace")
	local hybridCount = 0
	if AI_Workspace then
		for _, child in ipairs(AI_Workspace:GetChildren()) do
			if child:GetAttribute("IsHybrid") then
				hybridCount += 1
			end
		end
	end

	local npcPerWorker = math.max(1, self.Settings.NPCsPerWorker)
	local requiredWorkers = 0
	if hybridCount > 0 then
		requiredWorkers = math.clamp(math.ceil(hybridCount / npcPerWorker), 1, self.Settings.MaxWorkers)
	end

	local workers = self.ActorFolder:GetChildren()
	local activeWorkers = 0
	for _, worker in ipairs(workers) do
		if not self.DrainingActors[worker] then
			activeWorkers += 1
		end
	end

	local template = script.Parent:FindFirstChild("ClientWorker")
	if activeWorkers < requiredWorkers and template then
		for _i = 1, requiredWorkers - activeWorkers do
			self:StartActor(template)
		end
	elseif activeWorkers > requiredWorkers then
		local toDrain = activeWorkers - requiredWorkers
		local marked = {}
		for _i = 1, toDrain do
			local drainCandidate: Actor? = nil
			local drainCandidateLoad = math.huge
			for _, worker in ipairs(self.ActorFolder:GetChildren()) do
				if not self.DrainingActors[worker] and not marked[worker] then
					local workerLoad = #CollectionService:GetTagged(worker.Name)
					if workerLoad < drainCandidateLoad then
						drainCandidate = worker
						drainCandidateLoad = workerLoad
					end
				end
			end
			if not drainCandidate then
				break
			end
			marked[drainCandidate] = true
			self:DrainActor(drainCandidate)
		end
	end

	self:CleanupDrainedActors()
end

function ClientWorkerManager:AssignWorker(npc: BasePart)
	if not npc or not npc:GetAttribute("IsHybrid") then
		return
	end
	
	if not self.ActorFolder then
		warn("[ClientWorkerManager] No RenderingWorkers running!")
		return
	end

	if #self.ActorFolder:GetChildren() == 0 then
		local template = script.Parent:FindFirstChild("ClientWorker")
		if template then
			self:StartActor(template)
		end
	end

	if #self.ActorFolder:GetChildren() == 0 then
		warn("[ClientWorkerManager] No RenderingWorkers running!")
		return
	end

	self:ReconcileWorkerCount()

	local Workers = self.ActorFolder:GetChildren()
	local targetWorker
	local leastLoad = math.huge

	-- Find actor with the least load
	for _, worker in ipairs(Workers) do
		if not self.DrainingActors[worker] then
			local loadCount = #CollectionService:GetTagged(worker.Name)
			if loadCount < leastLoad then
				leastLoad = loadCount
				targetWorker = worker
			end
		end
	end

	if not targetWorker then
		targetWorker = self:StartActor(script.Parent:WaitForChild("ClientWorker"))
	end

	if targetWorker then
		-- Check if already assigned to A valid worker
		local currentWorker = npc:GetAttribute("RenderingWorker")
		if currentWorker and self.ActorFolder:FindFirstChild(currentWorker) and CollectionService:HasTag(npc, currentWorker) then
			-- Already correctly assigned, do nothing
			return
		end

		for _, worker in ipairs(self.ActorFolder:GetChildren()) do
			if CollectionService:HasTag(npc, worker.Name) then
				CollectionService:RemoveTag(npc, worker.Name)
			end
		end

		-- Final assignment
		CollectionService:AddTag(npc, targetWorker.Name)
		npc:SetAttribute("RenderingWorker", targetWorker.Name)
	else
		warn("[ClientWorkerManager] Failed to find target worker for", npc.Name)
	end
end

return ClientWorkerManager
