local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ST_Registry = game:GetService("SharedTableRegistry")
local CollectionService = game:GetService("CollectionService")

local AI_Directory = script.Parent.Parent.Parent
local Modules = AI_Directory:WaitForChild("Modules")
local Packages = ReplicatedStorage:WaitForChild("Packages")

local GlobalBehavior = require(script.Parent.Parent:WaitForChild("GlobalBehavior"))
local WorkerManager = require(Modules:WaitForChild("WorkerManager"))
local TemplateModule = require(script:WaitForChild("Templates"))
local HybridPathfollower = require(Modules:WaitForChild("HybridPathfollower"))
local PathingLibrary = require(script:WaitForChild("PathLibrary"))

local CombatTraitResolver = require(script.Parent.Parent:WaitForChild("Combat"):WaitForChild("CombatTraitResolver"))

local ShortUUID = require(Packages:WaitForChild("ShortUUID"))

local Behavior = {}
local Registry -- Forward declaration (loaded lazy to avoid cyclic deps)

function Behavior:Spawn(Character:Model, Position:Vector3, TruePosition:boolean, Args:{}, npcTrove:any)
	if not Character or not Position then return end
	
	local IsHybrid = Args and Args.Hybrid or false
	local Clone

	if IsHybrid then
		-- Spawn Hybrid Ghost Part (No Humanoid, no visuals, just a RootPart)
		local rigScale = Args and Args.RigScale or 1
		Clone = Instance.new("Part")
		Clone.Size = Character:GetExtentsSize() * rigScale
		Clone.Transparency = 1
		Clone.CanCollide = false
		Clone.Anchored = true
		Clone.Massless = true
		Clone:SetAttribute("IsHybrid", true)
		Clone:SetAttribute("Health", 150)
		Clone:SetAttribute("WalkSpeed", 16)
		Clone:SetAttribute("State", "Wandering")
		Clone:SetAttribute("RigScale", rigScale)
		Clone:SetAttribute("Culled", Args and Args.Culled)
		
		-- TODO: Add any custom attributes needed for your game
	else
		-- Spawn Legacy Rigid Model
		Clone = Character:Clone()
		local Humanoid = Clone:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Clone:Destroy()
			return
		end
	end

	local Serial = GlobalBehavior:GenerateSerial()
	local UUID = ShortUUID.GetUUID(Clone)
	local NewTemplate = TemplateModule:NewStatTemplate()

	-- Registry setup
	ST_Registry:GetSharedTable("AI")[Serial] = NewTemplate

	Clone:AddTag("AI")
	Clone:SetAttribute("Type", "Rig")
	Clone:SetAttribute("Class", "Rig")
	Clone:SetAttribute("UUID", UUID)
	Clone:AddTag(UUID)

	-- Apply traits/stats to attributes
	Clone:SetAttribute("WalkSpeed", NewTemplate.Stats.WalkSpeed)
	
	Clone.Name = Serial
	Clone.Parent = workspace:WaitForChild("AI_Workspace")

	if Clone:IsA("Model") then
		Clone:MoveTo(Position)
		if Clone.PrimaryPart and not Clone.PrimaryPart.Anchored then
			Clone.PrimaryPart:SetNetworkOwner(nil)
		end
	elseif Clone:IsA("BasePart") then
		Clone.Position = Position
	end

	WorkerManager:AssignWorker(Clone)

	return Clone
end

function Behavior:Despawn(Character:Model)
	if Character and not Character:HasTag("Despawning") then
		Character:AddTag("Despawning")
		Character:Destroy()
	end
end

function Behavior:StasisAI(NPC:Model, Active:boolean, HardStasis:boolean)
	if not NPC then return end
	
	if Active then
		NPC:AddTag("Stasis")
		local root = if NPC:IsA("Model") then NPC.PrimaryPart else (NPC:IsA("BasePart") and NPC)
		if root then
			root.Anchored = true
		end
	else
		NPC:RemoveTag("Stasis")
		local root = if NPC:IsA("Model") then NPC.PrimaryPart else (NPC:IsA("BasePart") and NPC)
		if root then
			root.Anchored = false
		end
	end
end

function Behavior:WipePathfindingData(NPC:Model)
	if NPC and PathingLibrary[NPC] then
		NPC:SetAttribute("LastPathTarget",PathingLibrary[NPC]._target)

		PathingLibrary[NPC]:Destroy()
		PathingLibrary[NPC] = nil
	end
end

function Behavior:UpdateAsync(NPC:Model, dt: number)
	if not NPC then return end
	debug.profilebegin("Rig_UpdateAsync")
	local Data = ST_Registry:GetSharedTable("AI")
	if not Data then 
		debug.profileend()
		return 
	end
	
	local NPC_Data = Data[NPC.Name]
	if not NPC_Data then 
		debug.profileend()
		return 
	end
	
	if NPC:HasTag("Stasis") or NPC:HasTag("CleanUp") or NPC:HasTag("Despawning") then 
		debug.profileend()
		return 
	end
	
	local state = NPC:GetAttribute("State")
	local combatTargetUUID = NPC:GetAttribute("CombatTargetUUID")
	
	if combatTargetUUID then
		state = "Combat"
	elseif not state or state == "Idle" then
		state = "Wandering"
	end
	
	SharedTable.update(Data, NPC.Name, function(CurrentValue)
		if time() - (CurrentValue.Timers.WanderTimer or 0) > math.random(6, 12) then
			CurrentValue.Timers.WanderTimer = time()
			
			if state == "Wandering" then
				local startPos = NPC:IsA("Model") and NPC:GetPivot().Position or NPC.Position
				local randomOffset = Vector3.new(math.random(-15, 15), 0, math.random(-15, 15))
				CurrentValue.Targetting.GoalPosition = startPos + randomOffset
			end
		end

		local className = NPC:GetAttribute("Class")
		if className then
			CombatTraitResolver.EvaluateAsync(NPC, CurrentValue, className)
		end

		return CurrentValue
	end)
	debug.profileend()
end

function Behavior:UpdateSync(NPC:Model, DeltaTime: number)
	if not NPC then return end
	debug.profilebegin("Rig_UpdateSync")
	local Data = ST_Registry:GetSharedTable("AI")
	if not Data then 
		debug.profileend()
		return 
	end
	
	local NPC_Data = Data[NPC.Name]
	if not NPC_Data then 
		debug.profileend()
		return 
	end
	
	if NPC:HasTag("Stasis") or NPC:HasTag("CleanUp") or NPC:HasTag("Despawning") then 
		debug.profileend()
		return 
	end

	local className = NPC:GetAttribute("Class")
	if className then
		CombatTraitResolver.ResolveSync(NPC, NPC_Data, NPC.Name, Data, className)
		NPC_Data = Data[NPC.Name]
	end

	local state = NPC:GetAttribute("State")
	local combatTargetUUID = NPC:GetAttribute("CombatTargetUUID")
	if combatTargetUUID then
		state = "Combat"
	end

	local targetPos = NPC_Data.Targetting and NPC_Data.Targetting.GoalPosition

	if PathingLibrary[NPC] then
		PathingLibrary[NPC]:Update(DeltaTime or 0.05)
	end

	if not PathingLibrary[NPC] and not NPC:HasTag("Stasis") and not NPC:HasTag("CleanUp") and not NPC:HasTag("Despawning") then
		PathingLibrary[NPC] = HybridPathfollower.new(NPC)
	end

	if targetPos then
		if PathingLibrary[NPC] then
			if state == "Wandering" or state == "Combat" then
				if NPC:GetAttribute("Culled") == true then
					NPC:SetAttribute("Culled", nil)
				end
				PathingLibrary[NPC]:MoveTo(targetPos)
				SharedTable.update(Data, NPC.Name, function(CurrentValue)
					CurrentValue.Targetting.GoalPosition = nil
					return CurrentValue
				end)
			end
		end
	end
	debug.profileend()
end

return Behavior
