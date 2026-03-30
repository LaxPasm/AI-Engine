local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HTTPService = game:GetService("HttpService")

-- Standalone version: AI Engine directory is the parent of Modules
local Modules = script.Parent
local AI_Directory = Modules.Parent
local CharacterFolder = AI_Directory:WaitForChild("Characters")
local Actors = AI_Directory:WaitForChild("Actors")
local SharedPackages = ReplicatedStorage:WaitForChild("Packages")
local Packages = AI_Directory:WaitForChild("Packages")
local Behaviors = Packages:WaitForChild("Behavior")

local WorkerManager = require(Modules:WaitForChild("WorkerManager"))
local PathingAPI = require(Modules:WaitForChild("SimplePath"))
local Trove = require(SharedPackages:WaitForChild("Trove"))

local Registry = {}
local LoadedBehaviors = {}
Registry.Troves = {}

function Registry:SpawnAI(Character:Model, Position:Vector3, TruePosition:boolean,Args:{})
	if Character and Position then
		local CharacterType = Character.Parent.Name
		local BehaviorModule = LoadedBehaviors[CharacterType]
				 			
		if not BehaviorModule then
			error("Could not find character type OR could not find type behavior.")
			return
		end
		
		local npcTrove = Trove.new()
		
		local NPC:Model = BehaviorModule:Spawn(Character,Position,TruePosition,Args, npcTrove)
		local Humanoid:Humanoid = NPC:FindFirstChildOfClass("Humanoid")
		local IsHybrid = NPC:GetAttribute("IsHybrid")
		
		-- Ensure Health is initialized
		if IsHybrid then
			if NPC:GetAttribute("Health") == nil then
				NPC:SetAttribute("Health", 100)
			end
		end
		
		Registry.Troves[NPC] = npcTrove
		npcTrove:Add(NPC)
		
		if IsHybrid then
			NPC:AddTag("AutoShoot")
			
			npcTrove:Add(NPC:GetAttributeChangedSignal("Health"):Connect(function()
				if NPC:GetAttribute("Health") <= 0 and not NPC:HasTag("Despawning") then
					NPC:AddTag("CleanUp")
					
					local WorkerName = NPC:GetAttribute("Worker")
					local Worker:Actor = WorkerName and Actors:FindFirstChild(WorkerName)
					
					if Worker then
						Worker:SendMessage("WipePathing", NPC:GetAttribute("UUID"))
					end
					
					task.defer(function()
						local AIEventBus = require(Modules:WaitForChild("AIEventBus"))
						AIEventBus.NPCDespawned:Fire(NPC, "Despawned")
						Registry:DespawnAI(NPC)
					end)
				end
			end))
		else
			for _, Item in ipairs(NPC:GetChildren()) do
				if Item:IsA("BasePart") then
					Item:AddTag("AutoShoot")
				end
			end
							
			if Humanoid then -- Humanoid Connections
				npcTrove:Add(Humanoid.HealthChanged:Connect(function(Health:number)
					if Health <= 0 and not NPC:HasTag("Despawning") then -- Dead
						NPC:AddTag("CleanUp")
						
						local WorkerName = NPC:GetAttribute("Worker")
						local Worker:Actor = WorkerName and Actors:FindFirstChild(WorkerName)
						
						if Worker then
							Worker:SendMessage("WipePathing", NPC:GetAttribute("UUID"))
						end
						
						task.defer(function()
							local AIEventBus = require(Modules:WaitForChild("AIEventBus"))
							AIEventBus.NPCDespawned:Fire(NPC, "Despawned")
							Registry:DespawnAI(NPC)
						end)
					end
				end))
			end
		end
		
		return NPC
	end
end

function Registry:TakeDamage(NPC: Model, Amount: number)
	if not NPC or not Amount or Amount <= 0 then return end
	if NPC:HasTag("CleanUp") or NPC:HasTag("Despawning") then return end

	local IsHybrid = NPC:GetAttribute("IsHybrid")
	if IsHybrid then
		local CurrentHealth = NPC:GetAttribute("Health") or 100
		local NewHealth = math.max(0, CurrentHealth - Amount)
		NPC:SetAttribute("Health", NewHealth)
		
		if NewHealth <= 0 and not NPC:HasTag("CleanUp") then
			NPC:AddTag("CleanUp")
		end
	else
		local Humanoid = NPC:FindFirstChildOfClass("Humanoid")
		if Humanoid then
			Humanoid:TakeDamage(Amount)
		end
	end
end

function Registry:Heal(NPC: Model, Amount: number)
	if not NPC or not Amount or Amount <= 0 then return end
	if NPC:HasTag("CleanUp") or NPC:HasTag("Despawning") then return end

	local IsHybrid = NPC:GetAttribute("IsHybrid")
	if IsHybrid then
		local CurrentHealth = NPC:GetAttribute("Health") or 100
		-- We could potentially have a MaxHealth attribute too, but for now 100 is used
		local MaxHealth = NPC:GetAttribute("MaxHealth") or 100
		NPC:SetAttribute("Health", math.min(MaxHealth, CurrentHealth + Amount))
	else
		local Humanoid = NPC:FindFirstChildOfClass("Humanoid")
		if Humanoid then
			Humanoid.Health = math.min(Humanoid.MaxHealth, Humanoid.Health + Amount)
		end
	end
end

function Registry:DespawnAI(Character:Model)
	if Character and Character:HasTag("AI") and Character:GetAttribute("Class") then
		local npcUUID = Character:GetAttribute("UUID") :: string?
		if npcUUID and npcUUID ~= "" then
			local BoidLib = require(Modules:WaitForChild("BoidLib"))
			BoidLib:Unregister(npcUUID)
		end
		if LoadedBehaviors[Character:GetAttribute("Class")] then 
			LoadedBehaviors[Character:GetAttribute("Class")]:Despawn(Character)
		end
		
		if Registry.Troves[Character] then
			Registry.Troves[Character]:Clean()
			Registry.Troves[Character] = nil
		end
	end
end

function Registry:StasisAI(Character:Model,StasisActive:boolean, HardStasis:boolean)
	if Character and StasisActive ~= nil and Character:GetAttribute("Class") then
		local Class = Character:GetAttribute("Class")
		
		if Character:HasTag("Persistent") or Character:HasTag("Stasis") and StasisActive or not Character:HasTag("Stasis") and not StasisActive then
			return
		end 
				
		if LoadedBehaviors[Character:GetAttribute("Class")] then
			LoadedBehaviors[Character:GetAttribute("Class")]:StasisAI(Character,StasisActive, HardStasis)
		end
	end
end

for i,v in ipairs(Behaviors:GetChildren()) do
	if v:IsA("ModuleScript") then
		LoadedBehaviors[v.Name] = require(v)
	end
end

return Registry
