--[[
	Hitscan line-of-sight (server). Mirrors GlobalBehavior.InLOS filtering but does not require
	target:GetAttribute("Class") so player characters / parts remain valid.
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local CombatLOS = {}

local function getEntityPosition(entity: Instance): Vector3?
	if entity:IsA("Model") then
		return entity:GetPivot().Position
	elseif entity:IsA("BasePart") then
		return entity.Position
	end
	return nil
end

function CombatLOS.HasLineOfSight(sender: Instance, startPosition: Vector3, target: Instance, range: number): boolean
	if not sender or not startPosition or not target or not range then
		return false
	end

	local targetPos = getEntityPosition(target)
	if not targetPos then
		return false
	end

	local offset = startPosition - targetPos
	local magnitude = offset.Magnitude
	if magnitude > range or sender == target or target:HasTag("Stasis") then
		return false
	end

	local unit = offset.Unit
	local Params = RaycastParams.new()
	Params.FilterType = Enum.RaycastFilterType.Exclude

	local Ignores: { Instance } = { sender }
	local invisibleWalls = Workspace:FindFirstChild("InvisibleWalls")
	if invisibleWalls then
		table.insert(Ignores, invisibleWalls)
	end

	if target:HasTag("AI") and Workspace:FindFirstChild("AI_Workspace") then
		for _, v in ipairs(Workspace.AI_Workspace:GetChildren()) do
			if v ~= sender and v ~= target then
				table.insert(Ignores, v)
			end
		end
	else
		local aiWs = Workspace:FindFirstChild("AI_Workspace")
		if aiWs then
			table.insert(Ignores, aiWs)
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character and player.Character ~= target then
			table.insert(Ignores, player.Character)
		end
	end

	for _, debugPart in ipairs(CollectionService:GetTagged("Debug")) do
		if debugPart:IsA("PVInstance") then
			table.insert(Ignores, debugPart)
		end
	end

	Params.FilterDescendantsInstances = Ignores

	local rayDir = unit * -range
	local Raycast = Workspace:Raycast(startPosition, rayDir, Params)
	if Raycast and Raycast.Instance then
		return Raycast.Instance:IsDescendantOf(target)
	end
	return false
end

return CombatLOS
