--[[
	Shared helpers for combat traits: positions, pending-action schema, replicated FX tokens.
]]

local CombatRuntime = {}

function CombatRuntime.GetWorldPosition(entity: Instance): Vector3
	if entity:IsA("Model") then
		return entity:GetPivot().Position
	elseif entity:IsA("BasePart") then
		return entity.Position
	end
	return Vector3.zero
end

function CombatRuntime.EmitCombatCue(attacker: Instance, actionType: string, targetUUID: string?, variant: string?)
	if not attacker or not attacker.Parent then
		return
	end
	local nextToken = (attacker:GetAttribute("CombatActionToken") :: number?) or 0
	nextToken += 1
	attacker:SetAttribute("CombatActionType", actionType)
	if targetUUID then
		attacker:SetAttribute("CombatActionTargetUUID", targetUUID)
	else
		attacker:SetAttribute("CombatActionTargetUUID", nil)
	end
	attacker:SetAttribute("CombatActionTimestamp", os.clock())
	if variant and variant ~= "" then
		attacker:SetAttribute("CombatActionVariant", variant)
	else
		attacker:SetAttribute("CombatActionVariant", nil)
	end
	attacker:SetAttribute("CombatActionToken", nextToken)
end

return CombatRuntime
