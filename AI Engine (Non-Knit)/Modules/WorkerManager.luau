local CollectionService = game:GetService("CollectionService")

-- Standalone version: AI Engine directory is the parent of Modules
local Modules = script.Parent
local AI_Directory = Modules.Parent
local ActorFolder = AI_Directory:WaitForChild("Actors")
local DataFolder = AI_Directory:WaitForChild("Data")

local function GetWorkerScriptTemplate()
	return DataFolder:FindFirstChild("Worker") or DataFolder:FindFirstChild("Worker.legacy")
end

local AIConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("AIConfig"))
local AIEventBus = require(Modules:WaitForChild("AIEventBus"))

local WorkerModule = {
	ActorData = {},
	DrainingActors = {},
	-- Keep for backwards compatibility
	Settings = {
		MaxWorkers = AIConfig:Get("MaxWorkers"),
	}
}

local nextWorkerSlotId = 1
local freeWorkerSlots = {}

local function ReleaseWorkerSlot(actorName: string)
	local slotIndex = tonumber(string.match(actorName, "^Worker(%d+)$"))
	if slotIndex then
		table.insert(freeWorkerSlots, slotIndex)
		table.sort(freeWorkerSlots)
	end
end

local function CountNonDrainingWorkers(module)
	local n = 0
	for _, worker in ipairs(ActorFolder:GetChildren()) do
		if not module.DrainingActors[worker] then
			n += 1
		end
	end
	return n
end

function WorkerModule:StartActor(distributeLoad: boolean)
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

	local WorkerScriptTemplate = GetWorkerScriptTemplate()
	if not WorkerScriptTemplate then
		warn("[WorkerManager] No Worker script found in DataFolder!")
		return
	end

	local workerName = "Worker" .. tostring(slotId)
	local clone = Instance.new("Actor")
	clone.Name = workerName
	clone.Parent = ActorFolder

	local workerScript = WorkerScriptTemplate:Clone()
	workerScript.Name = workerName
	workerScript.Parent = clone
	workerScript.Enabled = true

	self.ActorData[clone] = { StartTime = time() }
	self.DrainingActors[clone] = nil

	return clone
end

function WorkerModule:DistributeLoad()
	local AI_Pool = CollectionService:GetTagged("AI")
	local Workers = ActorFolder:GetChildren()
	if #Workers == 0 then
		return
	end

	local workerLoadCounts = {}
	local workerByName = {}
	for _, worker in ipairs(Workers) do
		if not self.DrainingActors[worker] then
			workerLoadCounts[worker.Name] = 0
			workerByName[worker.Name] = worker
		end
	end

	local unassigned = {}

	for _, npc: Model in ipairs(AI_Pool) do
		local assignedWorkerName = npc:GetAttribute("Worker")
		local validAssignedWorker = assignedWorkerName and workerByName[assignedWorkerName]

		if validAssignedWorker and CollectionService:HasTag(npc, assignedWorkerName) then
			workerLoadCounts[assignedWorkerName] += 1
		else
			table.insert(unassigned, npc)
		end
	end

	for _, npc: Model in ipairs(unassigned) do
		local leastLoadedName = nil
		local leastLoad = math.huge
		for workerName, load in pairs(workerLoadCounts) do
			if load < leastLoad then
				leastLoad = load
				leastLoadedName = workerName
			end
		end

		if leastLoadedName then
			for _, worker in ipairs(Workers) do
				if CollectionService:HasTag(npc, worker.Name) and worker.Name ~= leastLoadedName then
					CollectionService:RemoveTag(npc, worker.Name)
				end
			end
			CollectionService:AddTag(npc, leastLoadedName)
			npc:SetAttribute("Worker", leastLoadedName)
			workerLoadCounts[leastLoadedName] += 1
		end
	end
end

function WorkerModule:AssignWorker(npc: Model)
	if not npc or not npc:HasTag("AI") then
		return
	end

	if #ActorFolder:GetChildren() == 0 then
		self:StartActor(false)
	end

	local targetWorker
	local leastLoad = math.huge

	for _, worker in ipairs(ActorFolder:GetChildren()) do
		if not self.DrainingActors[worker] then
			local loadCount = #CollectionService:GetTagged(worker.Name)
			if loadCount < leastLoad then
				leastLoad = loadCount
				targetWorker = worker
			end
		end
	end

	if not targetWorker then
		targetWorker = self:StartActor(false)
	end

	if targetWorker then
		local oldWorkerName = npc:GetAttribute("Worker")
		if oldWorkerName and ActorFolder:FindFirstChild(oldWorkerName) and CollectionService:HasTag(npc, oldWorkerName) then
			return
		end
		local oldWorker: Actor = oldWorkerName and ActorFolder:FindFirstChild(oldWorkerName)
		if oldWorker then
			oldWorker:SendMessage("WipePathing", npc:GetAttribute("UUID"))
		end

		for _, w in ipairs(ActorFolder:GetChildren()) do
			if CollectionService:HasTag(npc, w.Name) then
				CollectionService:RemoveTag(npc, w.Name)
			end
		end

		CollectionService:AddTag(npc, targetWorker.Name)
		npc:SetAttribute("Worker", targetWorker.Name)
		if oldWorkerName ~= targetWorker.Name then
			AIEventBus.WorkerReassigned:Fire(npc, oldWorkerName, targetWorker.Name)
		end
	end
end

function WorkerModule:DrainActor(actor: Actor)
	if not actor or not ActorFolder:FindFirstChild(actor.Name) then
		return
	end

	self.DrainingActors[actor] = true
end

function WorkerModule:CleanupDrainedActors()
	for actor in pairs(self.DrainingActors) do
		if not ActorFolder:FindFirstChild(actor.Name) then
			self.DrainingActors[actor] = nil
			self.ActorData[actor] = nil
		elseif #CollectionService:GetTagged(actor.Name) <= 0 then
			self:RemoveActor(actor)
		end
	end
end

function WorkerModule:RemoveActor(actor: Actor)
	if not actor or not ActorFolder:FindFirstChild(actor.Name) then
		error("[WorkerModule] Invalid removal of Worker")
	end

	local workerDependants = CollectionService:GetTagged(actor.Name)
	local workers = ActorFolder:GetChildren()

	if #workerDependants > 0 and (#workers - 1) <= 0 then
		warn("[WorkerModule] Could not remove ".. actor.Name ..": no other workers available.")
		return
	end

	for _, npc in ipairs(workerDependants) do
		CollectionService:RemoveTag(npc, actor.Name)
		if npc:GetAttribute("Worker") == actor.Name then
			npc:SetAttribute("Worker", nil)
		end
	end

	self.ActorData[actor] = nil
	self.DrainingActors[actor] = nil
	ReleaseWorkerSlot(actor.Name)

	actor:Destroy()
end

return WorkerModule
