local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ST_Registry = game:GetService("SharedTableRegistry")

local Modules = script.Parent
local AI_Directory = Modules.Parent
local ActorFolder = AI_Directory:WaitForChild("Actors")
local CharacterFolder = AI_Directory:WaitForChild("Characters")

local WorkerManager = require(Modules:WaitForChild("WorkerManager"))
local AIRegistry = require(Modules:WaitForChild("Registry"))
local FactionModule = require(Modules:WaitForChild("FactionModule"))
local AIConfig = require(Modules:WaitForChild("AIConfig"))
local AIEventBus = require(Modules:WaitForChild("AIEventBus"))
local SpatialGrid = require(Modules:WaitForChild("SpatialGrid"))
local BoidLib = require(Modules:WaitForChild("BoidLib"))

-- Framework-agnostic service module. Works with Registry lifecycle (Init/Start).
-- For Knit-based games, use AIEngine/KnitAdapter.luau instead of requiring this directly.
local AIService = {}

local _spawnedRemote: RemoteEvent

local CharacterTypes = {}

function AIService:SpawnAI(Character: Model, Position: Vector3, TruePosition: boolean, Args: {})
	local npc = AIRegistry:SpawnAI(Character, Position, TruePosition, Args)
	local faction = Args and Args.Faction
	if npc and faction then
		FactionModule:SetEntityFaction(npc, faction)
	end
	if npc then
		AIEventBus.NPCSpawned:Fire(npc, faction)
		self:NotifySpawn(npc)
	end
	return npc
end

function AIService:NotifySpawn(Character: Model)
	if _spawnedRemote then
		_spawnedRemote:FireAllClients(Character)
	end
end

function AIService:DespawnAI(Character: Model)
	AIEventBus.NPCDespawned:Fire(Character, "Despawned")
	AIRegistry:DespawnAI(Character)
end

function AIService:StasisAI(Character: Model, StasisActive: boolean, HardStasis: boolean)
	AIRegistry:StasisAI(Character, StasisActive, HardStasis)
	AIEventBus.StasisChanged:Fire(Character, StasisActive)
end



function AIService:Init(registry, _name)

	-- Create the spawn notification RemoteEvent
	local existing = ReplicatedStorage:FindFirstChild("AI_Spawned")
	_spawnedRemote = existing or Instance.new("RemoteEvent")
	if not existing then
		_spawnedRemote.Name = "AI_Spawned"
		_spawnedRemote.Parent = ReplicatedStorage
	end

	for _, child in ipairs(CharacterFolder:GetChildren()) do
		CharacterTypes[child.Name] = child
	end

	-- Expose Character Rigs to the Client for Hybrid Rendering
	local RepStorageChars = ReplicatedStorage:FindFirstChild("Characters")
	if not RepStorageChars then
		RepStorageChars = Instance.new("Folder")
		RepStorageChars.Name = "Characters"
		RepStorageChars.Parent = ReplicatedStorage
	end

	for _, child in ipairs(CharacterFolder:GetChildren()) do
		if not RepStorageChars:FindFirstChild(child.Name) then
			child:Clone().Parent = RepStorageChars
		end
	end

	for TypeName, _ in pairs(CharacterTypes) do
		ST_Registry:SetSharedTable(TypeName, SharedTable.new())
	end

	if not ST_Registry:GetSharedTable("AI") then
		ST_Registry:SetSharedTable("AI", SharedTable.new())
	end

	BoidLib:Initialize()
	SpatialGrid:Initialize()
end

-- Registry lifecycle: Start is called after all modules have been Init'd.
function AIService:Start()
	local UseTimers = {}

	local Intervals = {
		Main = {
			Timer = time(),
			Interval = AIConfig:Get("MainInterval")
		},

		Secondary = {
			Timer = time(),
			Interval = AIConfig:Get("SecondaryInterval")
		},

		Rebalance = {
			Timer = time(),
			Interval = AIConfig:Get("RebalanceInterval")
		},
	}

	local RandomSeed = Random.new()

	local function isNpcWorkerActor(actor: Instance): boolean
		return actor:IsA("Actor") and string.match(actor.Name, "^Worker%d+$") ~= nil
	end

	local function getNpcWorkerActors(): { Instance }
		local list = {}
		for _, child in ipairs(ActorFolder:GetChildren()) do
			if isNpcWorkerActor(child) then
				table.insert(list, child)
			end
		end
		return list
	end

	-- Single BoidWorker Actor (not managed by WorkerManager; not counted in NPC worker rebalance)
	do
		if not ActorFolder:FindFirstChild("BoidWorker") then
			local DataFolder = AI_Directory:WaitForChild("Data")
			local boidTemplate = DataFolder:FindFirstChild("BoidWorker")
			if boidTemplate then
				local boidActor = Instance.new("Actor")
				boidActor.Name = "BoidWorker"
				boidActor.Parent = ActorFolder

				local boidScript = boidTemplate:Clone()
				boidScript.Name = "BoidWorker"
				boidScript.Parent = boidActor
				boidScript.Enabled = true
			end
		end
	end

	CollectionService:GetInstanceAddedSignal("InUse"):Connect(function(Object: Instance)
		if not UseTimers[Object] then
			UseTimers[Object] = time() + RandomSeed:NextNumber(AIConfig:Get("InUseMinTime"), AIConfig:Get("InUseMaxTime"))
		end
	end)

	RunService.Heartbeat:Connect(function(_dT)
		if time() - Intervals.Secondary.Timer > Intervals.Secondary.Interval then
			Intervals.Secondary.Timer = time()

			for Object: Attachment, ReactivateTime: number in pairs(UseTimers) do
				if time() > ReactivateTime then
					Object:RemoveTag("InUse")
					UseTimers[Object] = nil
				end
			end
		end

		if time() - Intervals.Rebalance.Timer > Intervals.Rebalance.Interval then
			Intervals.Rebalance.Timer = time()

			local AI_Pool = CollectionService:GetTagged("AI")
			local MaxActors = WorkerManager.Settings.MaxWorkers
			local NPCsPerWorker = math.max(1, AIConfig:Get("NPCsPerWorker") or 8)
			local RequiredWorkers = math.clamp(math.ceil(#AI_Pool / NPCsPerWorker), 0, MaxActors)
			local Workers = getNpcWorkerActors()

			if #AI_Pool <= 0 and #Workers > 0 then
				for _, worker: Actor in ipairs(Workers) do
					WorkerManager:RemoveActor(worker)
				end
			else
				local ActiveWorkers = 0
				for _, worker in ipairs(Workers) do
					if not WorkerManager.DrainingActors[worker] then
						ActiveWorkers += 1
					end
				end

				if ActiveWorkers < RequiredWorkers then
					for _i = 1, RequiredWorkers - ActiveWorkers do
						WorkerManager:StartActor(false)
					end
				elseif ActiveWorkers > RequiredWorkers then
					local toDrain = ActiveWorkers - RequiredWorkers
					local marked = {}
					for _i = 1, toDrain do
						local drainCandidate: Actor? = nil
						local drainCandidateLoad = math.huge
						for _, worker in ipairs(ActorFolder:GetChildren()) do
							if
								isNpcWorkerActor(worker)
								and not WorkerManager.DrainingActors[worker]
								and not marked[worker]
							then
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
						WorkerManager:DrainActor(drainCandidate)
					end
				end
			end

			WorkerManager:CleanupDrainedActors()
		end
	end)
end

return AIService
