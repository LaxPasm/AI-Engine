local ServerScriptService = game:GetService("ServerScriptService")
local CollectionService = game:GetService("CollectionService")

-- Standalone version: AI Engine directory is the parent of Modules
local Modules = script.Parent
local AI_Directory = Modules.Parent
local ActorFolder = AI_Directory:WaitForChild("Actors")
local DataFolder = AI_Directory:WaitForChild("Data")

local function GetWorkerScriptTemplate()
	return DataFolder:FindFirstChild("Worker") or DataFolder:FindFirstChild("Worker.legacy")
end

local AIConfig = require(Modules:WaitForChild("AIConfig"))
local AIEventBus = require(Modules:WaitForChild("AIEventBus"))

local WorkerModule = {
	ActorData = {},
	-- Keep for backwards compatibility
	Settings = {
		MaxWorkers = AIConfig:Get("MaxWorkers"),
		MaxAI      = AIConfig:Get("MaxAI"),
	}
}

local nextWorkerSlotId = 1
local freeWorkerSlots = {}

function WorkerModule:StartActor(distributeLoad: boolean)
	if #ActorFolder:GetChildren() >= self.Settings.MaxWorkers then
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

	if distributeLoad then
		self:DistributeLoad()
	end

	return clone
end

function WorkerModule:DistributeLoad()
	local AI_Pool = CollectionService:GetTagged("AI")
	local Workers = ActorFolder:GetChildren()
	if #Workers == 0 then
		return
	end

	local workerLoad = {}
	for _, worker in ipairs(Workers) do
		workerLoad[worker.Name] = {}
	end

	for _, npc: Model in ipairs(AI_Pool) do
		local assigned = false
		for _, worker in ipairs(Workers) do
			if CollectionService:HasTag(npc, worker.Name) then
				table.insert(workerLoad[worker.Name], npc)
				assigned = true
				break
			end
		end

		if not assigned then
			local leastLoaded = Workers[1]
			for i = 2, #Workers do
				local w = Workers[i]
				if #workerLoad[w.Name] < #workerLoad[leastLoaded.Name] then
					leastLoaded = w
				end
			end
			table.insert(workerLoad[leastLoaded.Name], npc)
		end
	end

	local currentWorkerIndex = 1
	for workerName, npcs in pairs(workerLoad) do
		for _, npc: Model in ipairs(npcs) do
			local targetWorker = Workers[currentWorkerIndex]
			if not CollectionService:HasTag(npc, targetWorker.Name) then
				local oldWorkerName = npc:GetAttribute("Worker")
				local oldWorker: Actor = oldWorkerName and ActorFolder:FindFirstChild(oldWorkerName)
				if oldWorker then
					oldWorker:SendMessage("WipePathing", npc:GetAttribute("UUID"))
				end

				if oldWorkerName then
					CollectionService:RemoveTag(npc, oldWorkerName)
				end
				CollectionService:AddTag(npc, targetWorker.Name)
				npc:SetAttribute("Worker", targetWorker.Name)
				if oldWorkerName ~= targetWorker.Name then
					AIEventBus.WorkerReassigned:Fire(npc, oldWorkerName, targetWorker.Name)
				end

			end

			currentWorkerIndex += 1
			if currentWorkerIndex > #Workers then
				currentWorkerIndex = 1
			end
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
		local loadCount = #CollectionService:GetTagged(worker.Name)
		if loadCount < leastLoad then
			leastLoad = loadCount
			targetWorker = worker
		end
	end

	if targetWorker then
		local oldWorkerName = npc:GetAttribute("Worker")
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

	self.ActorData[actor] = nil

	local slotIndex = tonumber(string.match(actor.Name, "^Worker(%d+)$"))
	if slotIndex then
		table.insert(freeWorkerSlots, slotIndex)
		table.sort(freeWorkerSlots)
	end

	actor:Destroy()
	self:DistributeLoad()
end

return WorkerModule
