local BehaviorTemplates = {}

function BehaviorTemplates:NewStatTemplate()
	local FinalStructure = {
		Stats = {
			WalkSpeed = 16,
			MaxHealth = 150,
		},
		Timers = {
			WanderTimer = 0,
			CombatTimer = 0,
		},
		Targetting = {
			GoalPosition = nil,
			PendingDamage = nil
		},
		Flags = {}
	}
	return FinalStructure
end

return BehaviorTemplates
