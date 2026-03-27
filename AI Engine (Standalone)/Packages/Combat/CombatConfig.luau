--[[
	Data-first tuning for modular combat traits. Keys must match the NPC's Class attribute
	(the behavior module name under Packages/Behavior).

	Games should edit this file (or replace it) to register their own classes.
]]

export type MeleeConfig = {
	damage: number,
	range: number,
	cooldown: number,
	variant: string?,
}

export type RangedConfig = {
	damage: number,
	range: number,
	cooldown: number,
	variant: string?,
}

local MeleeByClass: { [string]: MeleeConfig } = {
	-- ExampleNPC = { damage = 10, range = 8, cooldown = 1, variant = "Slash" },
}

local RangedByClass: { [string]: RangedConfig } = {
	-- ExampleArcher = { damage = 12, range = 70, cooldown = 0.9, variant = "Shot" },
}

local CombatConfig = {}

function CombatConfig.GetMelee(className: string): MeleeConfig?
	return MeleeByClass[className]
end

function CombatConfig.GetRanged(className: string): RangedConfig?
	return RangedByClass[className]
end

return CombatConfig
