--[[
	Server-authoritative melee: async queues PendingCombatAction, sync resolves damage + combat cue attributes.
]]

local CollectionService = game:GetService("CollectionService")

local AI_Directory = script.Parent.Parent.Parent.Parent
local Modules = AI_Directory:WaitForChild("Modules")
local CombatRuntime = require(script.Parent.Parent:WaitForChild("CombatRuntime"))
local CombatConfig = require(script.Parent.Parent:WaitForChild("CombatConfig"))

local HealthModule
local BoidLibModule: any
local function getBoidLib(): any
	if not BoidLibModule then
		BoidLibModule = require(Modules:WaitForChild("BoidLib"))
	end
	return BoidLibModule
end

local MeleeTrait = {}

function MeleeTrait.EvaluateInCombat(currentValue: any, npc: Instance, combatTargetUUID: string, cfg: any)
	local combatTarget = CollectionService:GetTagged(combatTargetUUID)[1]
	if not combatTarget or not combatTarget.Parent or (combatTarget:GetAttribute("Health") or 0) <= 0 then
		return
	end

	local myPos = CombatRuntime.GetWorldPosition(npc)
	local targetPos = CombatRuntime.GetWorldPosition(combatTarget)
	local dist = (myPos - targetPos).Magnitude

	if time() - (currentValue.Timers.CombatTimer or 0) > cfg.cooldown then
		if dist < cfg.attackRange then
			if not currentValue.Targetting then
				currentValue.Targetting = {}
			end
			currentValue.Targetting.PendingCombatAction = {
				Kind = "Melee",
				BaseDamage = cfg.damage,
				TargetUUID = combatTargetUUID,
			}
			currentValue.Timers.CombatTimer = time()
		end
	end
end

function MeleeTrait.ResolvePending(
	npc: Instance,
	npcData: any,
	dataKey: string,
	dataTable: SharedTable,
	className: string,
	opts: { applyDamageMultiplier: ((npc: Instance, damage: number) -> number)? }?
)
	local targeting = npcData.Targetting
	local pending = targeting and targeting.PendingCombatAction
	if not pending or pending.Kind ~= "Melee" then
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
	if cfg then
		local myPos = CombatRuntime.GetWorldPosition(npc)
		local targetPos = CombatRuntime.GetWorldPosition(target)
		if (myPos - targetPos).Magnitude >= cfg.attackRange then
			SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
				if CurrentValue.Targetting then
					CurrentValue.Targetting.PendingCombatAction = nil
				end
				return CurrentValue
			end)
			return
		end
	end

	local damage: number = pending.BaseDamage
	if opts and opts.applyDamageMultiplier then
		damage = opts.applyDamageMultiplier(npc, damage)
	end

	if not HealthModule then
		HealthModule = require(Modules:WaitForChild("HealthModule"))
	end
	HealthModule:ApplyDamage(target, damage, npc)

	local variant = cfg and cfg.variant
	CombatRuntime.EmitCombatCue(npc, "Melee", combatTargetUUID, variant)

	SharedTable.update(dataTable, dataKey, function(CurrentValue: any)
		if CurrentValue.Targetting then
			CurrentValue.Targetting.PendingCombatAction = nil
			-- legacy cleanup
			CurrentValue.Targetting.PendingDamage = nil
		end
		return CurrentValue
	end)
end

function MeleeTrait.ComputeGoalPosition(
	npcPos: Vector3,
	targetPos: Vector3,
	cfg: any,
	npcUUID: string?
): Vector3?
	if npcUUID and npcUUID ~= "" then
		local boidGoal = getBoidLib():GetGoalPosition(npcUUID)
		if boidGoal then
			return boidGoal
		end
	end
	return targetPos
end

return MeleeTrait
