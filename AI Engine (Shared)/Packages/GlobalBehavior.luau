local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")

local AI_Directory = ServerScriptService:WaitForChild("AI Engine")
local Modules = AI_Directory:WaitForChild("Modules")

local PathingAPI = require(Modules:WaitForChild("SimplePath"))
local FactionModule = require(Modules:WaitForChild("FactionModule"))
local HealthModule = require(Modules:WaitForChild("HealthModule"))

local BehaviorModule = {}

local function GetEntityPosition(entity: Instance): Vector3?
	if entity:IsA("Model") then
		return entity.PrimaryPart and entity.PrimaryPart.Position
	elseif entity:IsA("BasePart") then
		return entity.Position
	end
	return nil
end

local RandomSeed = Random.new()

function BehaviorModule:ComprehendTarget(NPC:Model,Target:Model,Data:{})
	if NPC and Target and Data then
		local Flags = Data.ComprehensionFlags
		local Level = Data.ComprehensionLevel

		local MaxLevel = 100
		local BasePoint = 2 + Flags.Sensitivity

		if Flags.Moving then
			BasePoint += 2
		end 

		if Flags and Level then
			Level += BasePoint
			Level = math.clamp(Level,0,MaxLevel)
		end

		return Level
	else
		return nil
	end
end

function BehaviorModule:AlertRegion(NPC:Instance, Enemy:Instance, Radius:number, Ignores:{}, TagName:string?)
	debug.setmemorycategory("SwarmMemory1")
	local NPCPos = GetEntityPosition(NPC)
	if NPCPos and Radius and workspace:FindFirstChild("AI_Workspace") then
		if not Ignores then
			Ignores = {}
		end
		
		local tag = TagName or "AI"
		local Targets = nil
		
		local ActiveEntities = CollectionService:GetTagged(tag)
		
		if #ActiveEntities < 50 then
			Targets = {}
			
			for _,Target:Model in ipairs(ActiveEntities) do
				local Continue = true
				
				if Target == NPC then
					continue
				end
				
				for i,v in ipairs(Ignores) do
					if Target:HasTag(v) then
						Continue = false
						break
					end
				end
				
				if Continue then
					if Target.PrimaryPart then
						-- Faction Hostility Check
						if not FactionModule:IsHostile(NPC, Target) then
							continue
						end

						local TargetPos = GetEntityPosition(Target)
						
						if TargetPos then
							local Magnitude = (TargetPos - NPCPos).Magnitude
							
							if Magnitude <= Radius then
								table.insert(Targets,Target)
							end
						end
					end
				else
					continue
				end
			end
		end
		
		return Targets
	end
end

function BehaviorModule:GenerateSerial()
	local NewSerial = tostring(RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9))

	if workspace:WaitForChild("AI_Workspace"):FindFirstChild(NewSerial) then
		repeat task.wait(1)
			NewSerial = tostring(RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9) .. RandomSeed:NextInteger(0, 9))
		until not workspace:WaitForChild("AI_Workspace"):FindFirstChild(NewSerial)
	end

	RandomSeed = Random.new()
	return NewSerial
end

function BehaviorModule:ReturnTargetsInRange(NPC:Instance, Range:number, Ignores:{}, TargetTags:{}, Ordered:boolean)
	if NPC and Range and TargetTags then
		local Targets = {}
		local Ordered = {}
		local Final = {}

		for _,v:PVInstance in ipairs(TargetTags) do
			for _, Item in ipairs(CollectionService:GetTagged(v)) do
				local Insert = true

				for _, Ignore in ipairs(Ignores) do
					if Item:HasTag(Ignore) then
						Insert = false
					end
				end

				if Insert and Item:IsDescendantOf(workspace) and (Item:IsA("Model") or Item:IsA("BasePart")) then
					-- Faction Hostility Check
					if FactionModule:IsHostile(NPC, Item) then
						table.insert(Targets,Item)
					end
				end
			end
		end

		if #Targets > 0 then
			for _, PossibleTarget:Instance in ipairs(Targets) do
				local TargetPos = GetEntityPosition(PossibleTarget)
				local NPCPos = GetEntityPosition(NPC)

				if TargetPos and NPCPos then
					local Magnitude = (NPCPos - TargetPos).Magnitude

					if Magnitude <= Range then
						local Relationship = FactionModule:GetEntityRelationship(NPC, PossibleTarget)
						table.insert(Ordered,{PossibleTarget,Magnitude,Relationship})
					end
				end
			end

			table.sort(Ordered, function(a, b)
				-- Priority Score = Distance / Absolute Relationship
				-- Lower score = higher priority
				-- math.abs is used because hostility is negative. 
				-- We add a tiny epsilon to avoid division by zero, though IsHostile already ensures it's < 0.
				local scoreA = a[2] / math.max(0.001, math.abs(a[3]))
				local scoreB = b[2] / math.max(0.001, math.abs(b[3]))
				
				return scoreA < scoreB
			end)

			for i,v in ipairs(Ordered) do
				if i <= 3 then
					table.insert(Final,v[1])
				end
			end

			return Final
		else
			return {}
		end
	end
end

function BehaviorModule:ReturnNormalTable(SharedTable:SharedTable)
	local NormalTable = {}

	if SharedTable then
		for key, value in SharedTable do
			NormalTable[key] = value
		end
	end

	return NormalTable
end

function BehaviorModule:InLOS(Sender:Model,StartPosition:Vector3,Target:Model,Range:number)
	if Sender and StartPosition and Target and Target:GetAttribute("Class") and Target.PrimaryPart then
		local Class = Target:GetAttribute("Class")
		local Root = Target.PrimaryPart

		local Vector = (StartPosition-Root.Position)
		local Unit = Vector.Unit
		local Magnitude = math.abs(Vector.Magnitude)

		if not Range then
			Range = 500
		end

		if Magnitude > Range or Sender == Target or Target:HasTag("Stasis") then -- Guardian Clause
			return false
		end

		local Params = RaycastParams.new()
		Params.FilterType = Enum.RaycastFilterType.Exclude

		local Ignores = {Sender,workspace:FindFirstChild("InvisibleWalls")}

		if workspace:FindFirstChild("InvisibleWalls") then
			table.insert(Ignores,workspace.InvisibleWalls)
		end

		if Target:HasTag("AI") and workspace:FindFirstChild("AI_Workspace") then
			for _,v in ipairs(workspace.AI_Workspace:GetChildren()) do
				if v ~= Sender and v ~= Target then
					table.insert(Ignores,v)
				end
			end
		else
			if workspace:FindFirstChild("AI_Workspace") then
				table.insert(Ignores,workspace.AI_Workspace)
			end
		end

		for _, Player:Player in ipairs(Players:GetPlayers()) do
			if Player.Character and Player.Character ~= Target then
				table.insert(Ignores,Player.Character)
			end
		end

		for _, DebugPart:PVInstance in ipairs(CollectionService:GetTagged("Debug")) do
			if DebugPart:IsA("BasePart") then
				table.insert(Ignores,DebugPart)
			end
		end

		Params:AddToFilter(Ignores)

		local Raycast = workspace:Raycast(StartPosition,Unit*-Range,Params)
		
		if Raycast and Raycast.Instance then
			if Raycast.Instance:IsDescendantOf(Target) then
				return true
			else
				return false
			end
		else
			return false
		end
	else
		return false
	end
end

function BehaviorModule:IsInFOV(Sender:Instance, FOV:number, Target:Instance, Debug:boolean)
	if Sender and FOV and Target then
		local SenderPos = GetEntityPosition(Sender)
		local TargetPos = GetEntityPosition(Target)

		if not SenderPos or not TargetPos or typeof(FOV) ~= "number" then
			return false
		end
		
		-- LookVector requires a CFrame, which we can get from Model:GetPivot() or Part.CFrame
		local SenderCF = if Sender:IsA("Model") then Sender:GetPivot() else (Sender:IsA("BasePart") and Sender.CFrame)
		if not SenderCF then return false end

		if FOV >= 360 then
			return true
		end

		local Unit = (TargetPos - SenderPos).Unit
		local LookVector = SenderCF.LookVector
		local DotProduct = Unit:Dot(LookVector)

		if DotProduct then
			-- Calculate the cosine of half the FOV angle
			local CosHalfFOV = math.cos(math.rad(FOV) / 2)

			-- Debugging: Visualize the FOV
			if Debug then
				local inFOV = DotProduct >= CosHalfFOV
				BehaviorModule:DebugFOV(SenderRoot, FOV, inFOV)
			end

			-- Check if the dot product falls within the FOV
			return DotProduct >= CosHalfFOV
		else
			return false
		end
	else
		return false
	end
end

function BehaviorModule:DebugFOV(SenderRoot, FOV, inFOV)
	-- Create or get existing FOV parts
	if not SenderRoot:FindFirstChild("FOVPartLeft") then
		local PartLeft = Instance.new("Part")
		PartLeft.Name = "FOVPartLeft"
		PartLeft.Size = Vector3.new(0.1, 0.1, FOV * 1.5)
		PartLeft.Anchored = true
		PartLeft.CanCollide = false
		PartLeft.Material = Enum.Material.Neon
		PartLeft.Parent = SenderRoot
	end

	if not SenderRoot:FindFirstChild("FOVPartRight") then
		local PartRight = Instance.new("Part")
		PartRight.Name = "FOVPartRight"
		PartRight.Size = Vector3.new(0.1, 0.1, FOV * 1.5)
		PartRight.Anchored = true
		PartRight.CanCollide = false
		PartRight.Material = Enum.Material.Neon
		PartRight.Parent = SenderRoot
	end

	local PartLeft = SenderRoot:FindFirstChild("FOVPartLeft")
	local PartRight = SenderRoot:FindFirstChild("FOVPartRight")

	-- Set color based on whether the target is in FOV
	local color = inFOV and BrickColor.new("Bright green") or BrickColor.new("Bright red")
	PartLeft.BrickColor = color
	PartRight.BrickColor = color

	-- Calculate the angle for the parts
	local HalfFOV = math.rad(FOV) / 2
	local LeftAngle = CFrame.Angles(0, -HalfFOV, 0)
	local RightAngle = CFrame.Angles(0, HalfFOV, 0)

	-- Position and orient the parts
	local distance = FOV * 1.5 / 2
	local SenderCF = if SenderRoot:IsA("Model") then SenderRoot:GetPivot() else SenderRoot.CFrame
	PartLeft.CFrame = SenderCF * LeftAngle * CFrame.new(0, 0, -distance)
	PartRight.CFrame = SenderCF * RightAngle * CFrame.new(0, 0, -distance)
end

function BehaviorModule:DealDamage(attacker: Instance, target: Model, amount: number)
	if not target then return end
	HealthModule:ApplyDamage(target, amount, attacker)
end

return BehaviorModule
