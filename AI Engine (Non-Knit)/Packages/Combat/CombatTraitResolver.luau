--[[
	Central combat-trait dispatcher (v3.3.1).
	Called from Rig's UpdateAsync / UpdateSync to drive trait-based combat.
]]

local CollectionService = game:GetService("CollectionService")

local AI_Directory = script.Parent.Parent.Parent
local Modules = AI_Directory:WaitForChild("Modules")

local CombatConfig = require(script.Parent:WaitForChild("CombatConfig"))
local CombatRuntime = require(script.Parent:WaitForChild("CombatRuntime"))
local GlobalBehavior = require(script.Parent.Parent:WaitForChild("GlobalBehavior"))
local TargetPolicy = require(script.Parent:WaitForChild("TargetPolicy"))
local FactionModule = require(Modules:WaitForChild("FactionModule"))

local CombatTraitResolver = {}
local LoadedTraits: { [string]: any } = {}

local function getTraitModule(traitName: string)
	if not LoadedTraits[traitName] then
		local traitsFolder = script.Parent:WaitForChild("Traits")
		local mod = traitsFolder:FindFirstChild(traitName .. "Trait")
		if mod then
			LoadedTraits[traitName] = require(mod)
		end
	end
	return LoadedTraits[traitName]
end

local function resolveTarget(uuid: string): Instance?
	local tagged = CollectionService:GetTagged(uuid)
	return tagged[1]
end

-- Tag must uniquely identify the instance so CombatTargetUUID + GetTagged round-trips.
local function resolveCombatTargetId(target: Instance): string?
	local fromAttr = target:GetAttribute("UUID") :: string?
	if fromAttr and fromAttr ~= "" then
		return fromAttr
	end
	local fromShort = target:GetAttribute("_ShortUUID") :: string?
	if fromShort and fromShort ~= "" then
		return fromShort
	end
	for _, tag in CollectionService:GetTags(target) do
		if tag == "" then
			continue
		end
		local tagged = CollectionService:GetTagged(tag)
		if #tagged == 1 and tagged[1] == target then
			return tag
		end
	end
	return nil
end

local function _scanForTarget(npc: Instance, currentValue: any, cfg: any)
	local limit = cfg.targetCandidateLimit or 3
	local targets = GlobalBehavior:ReturnTargetsInRange(npc, cfg.detectionRange, {}, { "AI" }, limit)
	if not targets or #targets == 0 then
		return
	end

	local traitModule = getTraitModule(cfg.trait)
	local target: Instance? = nil
	if traitModule and traitModule.PickTarget then
		target = traitModule.PickTarget(npc, targets, cfg)
	end
	if not target then
		target = TargetPolicy.Select(npc, targets, cfg.targetPolicy, cfg)
	end

	if not target or not target.Parent then
		return
	end

	if not FactionModule:IsHostile(npc, target) then
		return
	end

	local health = target:GetAttribute("Health") :: number?
	if health and health <= 0 then
		return
	end

	local targetUUID = resolveCombatTargetId(target)
	if not targetUUID then
		return
	end

	if not currentValue.Targetting then
		currentValue.Targetting = {}
	end
	currentValue.Targetting.PendingCombatTarget = targetUUID
end

function CombatTraitResolver.EvaluateAsync(npc: Instance, currentValue: any, className: string)
	debug.profilebegin("CombatTraitResolver")

	local cfg = CombatConfig.GetCombat(className)
	if not cfg then
		debug.profileend()
		return
	end

	local combatTargetUUID: string? = npc:GetAttribute("CombatTargetUUID")

	if not combatTargetUUID or combatTargetUUID == "" then
		_scanForTarget(npc, currentValue, cfg)
		debug.profileend()
		return
	end

	local target = resolveTarget(combatTargetUUID)
	if not target or not target.Parent or (target:GetAttribute("Health") or 0) <= 0 then
		if not currentValue.Targetting then
			currentValue.Targetting = {}
		end
		currentValue.Targetting.ShouldDisengage = true
		debug.profileend()
		return
	end

	local traitModule = getTraitModule(cfg.trait)
	if not traitModule then
		debug.profileend()
		return
	end

	-- Pass attackRange as range for trait modules that expect the legacy field
	traitModule.EvaluateInCombat(currentValue, npc, combatTargetUUID, cfg)

	if traitModule.ComputeGoalPosition then
		local npcPos = CombatRuntime.GetWorldPosition(npc)
		local targetPos = CombatRuntime.GetWorldPosition(target)
		local goalPos = traitModule.ComputeGoalPosition(npcPos, targetPos, cfg)
		if goalPos then
			if not currentValue.Targetting then
				currentValue.Targetting = {}
			end
			currentValue.Targetting.GoalPosition = goalPos
		end
	end

	if cfg.disengageRange then
		local npcPos = CombatRuntime.GetWorldPosition(npc)
		local targetPos = CombatRuntime.GetWorldPosition(target)
		local dist = (npcPos - targetPos).Magnitude
		if dist > cfg.disengageRange then
			if not currentValue.Targetting then
				currentValue.Targetting = {}
			end
			currentValue.Targetting.ShouldDisengage = true
		end
	end

	debug.profileend()
end

function CombatTraitResolver.ResolveSync(
	npc: Instance,
	npcData: any,
	dataKey: string,
	dataTable: SharedTable,
	className: string
)
	debug.profilebegin("CombatTraitResolver")

	local targeting = npcData.Targetting

	if targeting and targeting.PendingCombatTarget then
		local pendingTarget = targeting.PendingCombatTarget
		npc:SetAttribute("CombatTargetUUID", pendingTarget)
		SharedTable.update(dataTable, dataKey, function(cv: any)
			if cv.Targetting then
				cv.Targetting.PendingCombatTarget = nil
			end
			return cv
		end)
	end

	if targeting and targeting.ShouldDisengage then
		npc:SetAttribute("CombatTargetUUID", nil)
		SharedTable.update(dataTable, dataKey, function(cv: any)
			if cv.Targetting then
				cv.Targetting.ShouldDisengage = nil
			end
			return cv
		end)
		debug.profileend()
		return
	end

	local cfg = CombatConfig.GetCombat(className)
	if not cfg then
		debug.profileend()
		return
	end

	local traitModule = getTraitModule(cfg.trait)
	if traitModule and traitModule.ResolvePending then
		traitModule.ResolvePending(npc, npcData, dataKey, dataTable, className)
	end

	debug.profileend()
end

return CombatTraitResolver
