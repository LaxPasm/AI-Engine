--[[
	Server-authoritative ranged hitscan (no projectiles): async queues when in range; sync validates LOS and applies damage.
]]

local CollectionService = game:GetService("CollectionService")

local AI_Directory = script.Parent.Parent.Parent.Parent
local Modules = AI_Directory:WaitForChild("Modules")
local CombatRuntime = require(script.Parent.Parent:WaitForChild("CombatRuntime"))
local CombatLOS = require(script.Parent.Parent:WaitForChild("CombatLOS"))
local CombatConfig = require(script.Parent.Parent:WaitForChild("CombatConfig"))

local HealthModule
local RangedTrait = {}

function RangedTrait.EvaluateInCombat(currentValue: any, npc: Instance, combatTargetUUID: string, cfg: any)
	local combatTarget = CollectionService:GetTagged(combatTargetUUID)[1]
	if not combatTarget or not combatTarget.Parent or (combatTarget:GetAttribute("Health") or 0) <= 0 then
		return
	end

	local myPos = CombatRuntime.GetWorldPosition(npc)
	local targetPos = CombatRuntime.GetWorldPosition(combatTarget)
	local dist = (myPos - targetPos).Magnitude

	if time() - (currentValue.Timers.CombatTimer or 0) > cfg.cooldown then
		if dist <= cfg.attackRange then
			if not currentValue.Targetting then
				currentValue.Targetting = {}
			end
			currentValue.Targetting.PendingCombatAction = {
				Kind = "Ranged",
				BaseDamage = cfg.damage,
				TargetUUID = combatTargetUUID,
			}
			currentValue.Timers.CombatTimer = time()
		end
	end
end

function RangedTrait.ResolvePending(
	npc: Instance,
	npcData: any,
	dataKey: string,
	dataTable: SharedTable,
	className: string,
	opts: { applyDamageMultiplier: ((npc: Instance, damage: number) -> number)? }?
)
	local targeting = npcData.Targetting
	local pending = targeting and targeting.PendingCombatAction
	if not pending or pending.Kind ~= "Ranged" then
		return
	end

	local combatTargetUUID = npc:GetAttribute("CombatTargetUUID")
	if not combatTargetUUID or combatTargetUUID ~= pending.TargetUUID then
		SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
			if CurrentValue.Targetting then
				CurrentValue.Targetting.PendingCombatAction = nil
			end
			return CurrentValue
		end)
		return
	end

	local target = CollectionService:GetTagged(combatTargetUUID)[1]
	if not target then
		SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
			if CurrentValue.Targetting then
				CurrentValue.Targetting.PendingCombatAction = nil
			end
			return CurrentValue
		end)
		return
	end

	local cfg = CombatConfig.GetCombat(className)
	if not cfg then
		SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
			if CurrentValue.Targetting then
				CurrentValue.Targetting.PendingCombatAction = nil
			end
			return CurrentValue
		end)
		return
	end

	local origin = CombatRuntime.GetWorldPosition(npc)
	if not CombatLOS.HasLineOfSight(npc, origin, target, cfg.attackRange) then
		-- LOS failed: consume action without damage (cooldown already spent)
		CombatRuntime.EmitCombatCue(npc, "RangedMiss", combatTargetUUID, cfg.variant)
		SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
			if CurrentValue.Targetting then
				CurrentValue.Targetting.PendingCombatAction = nil
			end
			return CurrentValue
		end)
		return
	end

	local damage: number = pending.BaseDamage
	if opts and opts.applyDamageMultiplier then
		damage = opts.applyDamageMultiplier(npc, damage)
	end

	if not HealthModule then
		HealthModule = require(Modules:WaitForChild("HealthModule"))
	end
	HealthModule:ApplyDamage(target, damage, npc)

	CombatRuntime.EmitCombatCue(npc, "Ranged", combatTargetUUID, cfg.variant)

	SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
		if CurrentValue.Targetting then
			CurrentValue.Targetting.PendingCombatAction = nil
			CurrentValue.Targetting.PendingDamage = nil
		end
		return CurrentValue
	end)
end

function RangedTrait.ComputeGoalPosition(npcPos: Vector3, targetPos: Vector3, cfg: any): Vector3?
	local preferred = cfg.preferredRange or (cfg.attackRange * 0.7)
	local offset = npcPos - targetPos
	local dist = offset.Magnitude

	if dist < 1 then
		return npcPos + Vector3.new(preferred, 0, 0)
	end

	local dir = offset.Unit

	if dist < preferred then
		return targetPos + dir * preferred
	end

	if dist > cfg.attackRange then
		return targetPos + dir * preferred
	end

	return nil
end

return RangedTrait
