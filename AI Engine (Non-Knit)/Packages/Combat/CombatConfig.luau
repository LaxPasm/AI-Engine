--[[
	Data-first tuning for modular combat traits (v3.3.1).
	Keys must match the NPC's Class attribute (the behavior module name under Packages/Behavior).

	New classes should use CombatByClass with the unified CombatTraitConfig type.
	Games should edit this file (or replace it) to register their own classes.
]]

-- DEPRECATED: use CombatTraitConfig instead
export type MeleeConfig = {
	damage: number,
	range: number,
	cooldown: number,
	variant: string?,
}

-- DEPRECATED: use CombatTraitConfig instead
export type RangedConfig = {
	damage: number,
	range: number,
	cooldown: number,
	variant: string?,
}

export type CombatTraitConfig = {
	trait: string,
	damage: number,
	attackRange: number,
	cooldown: number,
	variant: string?,

	detectionRange: number,
	preferredRange: number?,
	minimumRange: number?,
	disengageRange: number?,

	-- Target acquisition (v3.3.1): see TargetPolicy.luau and Documents/Deployment - TargetPolicies v3.3.1.md
	targetPolicy: string?,
	targetCandidateLimit: number?,

	-- Optional boid spacing overrides (melee only; nil = use AIConfig / derived defaults)
	boidApproachRadius: number?,
	boidMinSeparation: number?,
	boidSeparationWeight: number?,
}

-- DEPRECATED: kept for backward compatibility, prefer CombatByClass
local MeleeByClass: { [string]: MeleeConfig } = {
	-- ExampleNPC = { damage = 10, range = 8, cooldown = 1, variant = "Slash" },
}

-- DEPRECATED: kept for backward compatibility, prefer CombatByClass
local RangedByClass: { [string]: RangedConfig } = {
	-- ExampleArcher = { damage = 12, range = 70, cooldown = 0.9, variant = "Shot" },
}

local CombatByClass: { [string]: CombatTraitConfig } = {
	-- ExampleMelee = { trait = "Melee", damage = 10, attackRange = 8, cooldown = 1, variant = "Slash", detectionRange = 60, disengageRange = 80 },
	-- ExampleRanged = { trait = "Ranged", damage = 12, attackRange = 70, cooldown = 0.9, variant = "Shot", detectionRange = 80, preferredRange = 50, disengageRange = 100 },
	-- ExampleSpearman = { trait = "Spearman", damage = 14, attackRange = 14, cooldown = 1.2, variant = "Thrust", detectionRange = 60, preferredRange = 12, minimumRange = 6, disengageRange = 80 },
	-- ExampleSniper = { trait = "Ranged", damage = 20, attackRange = 120, cooldown = 1.5, variant = "SniperShot", detectionRange = 140, preferredRange = 110, disengageRange = 160, targetPolicy = "HighestCurrentHealth", targetCandidateLimit = 24 },
}

local CombatConfig = {}

function CombatConfig.GetCombat(className: string): CombatTraitConfig?
	return CombatByClass[className]
end

function CombatConfig.GetTraitModuleName(className: string): string?
	local cfg = CombatByClass[className]
	return cfg and cfg.trait
end

-- DEPRECATED: use GetCombat instead
function CombatConfig.GetMelee(className: string): MeleeConfig?
	local cfg = CombatByClass[className]
	if cfg and cfg.trait == "Melee" then
		return {
			damage = cfg.damage,
			range = cfg.attackRange,
			cooldown = cfg.cooldown,
			variant = cfg.variant,
		}
	end
	return MeleeByClass[className]
end

-- DEPRECATED: use GetCombat instead
function CombatConfig.GetRanged(className: string): RangedConfig?
	local cfg = CombatByClass[className]
	if cfg and cfg.trait == "Ranged" then
		return {
			damage = cfg.damage,
			range = cfg.attackRange,
			cooldown = cfg.cooldown,
			variant = cfg.variant,
		}
	end
	return RangedByClass[className]
end

--[[
	[TestPackage] DELETE THIS ENTIRE BLOCK when removing the TestPackage/ folder.
]]
function CombatConfig._TestRegisterClass(className: string, cfg: CombatTraitConfig)
	CombatByClass[className] = cfg
end

function CombatConfig._TestUnregisterClass(className: string)
	CombatByClass[className] = nil
end

return CombatConfig
