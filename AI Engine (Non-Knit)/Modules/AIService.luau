local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ST_Registry = game:GetService("SharedTableRegistry")

local AI_Directory = ServerScriptService:WaitForChild("AI Engine (Non-Knit)")
local Modules = AI_Directory:WaitForChild("Modules")
local ActorFolder = AI_Directory:WaitForChild("Actors")
local CharacterFolder = AI_Directory:WaitForChild("Characters")

local WorkerManager = require(Modules:WaitForChild("WorkerManager"))
local AIRegistry = require(Modules:WaitForChild("Registry"))
local FactionModule = require(Modules:WaitForChild("FactionModule"))
local AIConfig = require(Modules:WaitForChild("AIConfig"))
local AIEventBus = require(Modules:WaitForChild("AIEventBus"))
local SpatialGrid = require(Modules:WaitForChild("SpatialGrid"))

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

	-- Replicate AIConfig to Client
	if not ReplicatedStorage:FindFirstChild("AIConfig") then
		local configClone = Modules:WaitForChild("AIConfig"):Clone()
		configClone.Parent = ReplicatedStorage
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
			Interval = AIConfig:Get("RebalanceInterval"),
			Threshold = AIConfig:Get("RebalanceThreshold")
		},
	}

	local RandomSeed = Random.new()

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

			local Workers = ActorFolder:GetChildren()

			if #Workers > 1 then
				local MaxLoad = -math.huge
				local MinLoad = math.huge

				for _, Worker in ipairs(Workers) do
					local WorkerLoad = #CollectionService:GetTagged(Worker.Name)
					if WorkerLoad > MaxLoad then MaxLoad = WorkerLoad end
					if WorkerLoad < MinLoad then MinLoad = WorkerLoad end
				end

				if MaxLoad - MinLoad > Intervals.Rebalance.Threshold then
					WorkerManager:DistributeLoad()
				end
			end

			local AI_Pool = CollectionService:GetTagged("AI")
			local MaxActors = WorkerManager.Settings.MaxWorkers
			local MaxAI = WorkerManager.Settings.MaxAI
			local AIPerActor = MaxAI / MaxActors

			if #AI_Pool <= 0 and #ActorFolder:GetChildren() > 0 then
				for _, Worker: Actor in ipairs(ActorFolder:GetChildren()) do
					WorkerManager:RemoveActor(Worker)
				end
			else
				local RequiredWorkers = math.ceil(#AI_Pool / AIPerActor)
				local ActiveWorkers = #ActorFolder:GetChildren()

				if ActiveWorkers < RequiredWorkers and RequiredWorkers <= MaxActors then
					for _i = 1, RequiredWorkers - ActiveWorkers do
						WorkerManager:StartActor(true)
					end
				elseif ActiveWorkers > RequiredWorkers then
					for _i = 1, ActiveWorkers - RequiredWorkers do
						local Worker = ActorFolder:GetChildren()[1]
						WorkerManager:RemoveActor(Worker)
					end
				end
			end
		end
	end)
end

return AIService
