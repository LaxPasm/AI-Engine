local H = require(script.Parent:WaitForChild("TestHelpers"))
local AI_Directory = H.getAIEngineDirectory(script)
local Packages = AI_Directory:WaitForChild("Packages")
local CombatFolder = Packages:WaitForChild("Combat")
local CombatConfig = require(CombatFolder:WaitForChild("CombatConfig"))
local MeleeTrait = require(CombatFolder:WaitForChild("Traits"):WaitForChild("MeleeTrait"))
local RangedTrait = require(CombatFolder:WaitForChild("Traits"):WaitForChild("RangedTrait"))

local Characters = AI_Directory:WaitForChild("Characters")
local EXAMPLE_CLASS = "ExampleNPC"

local function assertExampleRigExists()
	local rig = Characters:FindFirstChild("ExampleNPC")
	H.assertTrue(rig ~= nil, "Characters/ExampleNPC rig missing (add template for full coverage)")
end

return {
	GetCombatUnknownClass = function()
		H.assertNil(CombatConfig.GetCombat("NonExistentClass_XYZ"))
	end,

	GetCombatRegisteredClass = function()
		assertExampleRigExists()
		local cfg = {
			trait = "Melee",
			damage = 5,
			attackRange = 6,
			cooldown = 0.5,
			variant = "Test",
			detectionRange = 40,
			disengageRange = 80,
		}
		CombatConfig._TestRegisterClass(EXAMPLE_CLASS, cfg)
		local got = CombatConfig.GetCombat(EXAMPLE_CLASS)
		H.assertTrue(got ~= nil, "expected config")
		H.assertEqual(got.trait, "Melee")
		H.assertEqual(got.attackRange, 6)
		CombatConfig._TestUnregisterClass(EXAMPLE_CLASS)
		H.assertNil(CombatConfig.GetCombat(EXAMPLE_CLASS))
	end,

	MeleeEvaluateQueuesAction = function()
		local cfg = {
			trait = "Melee",
			damage = 10,
			attackRange = 8,
			cooldown = 0,
			variant = "Slash",
			detectionRange = 60,
			disengageRange = 80,
		}
		local npcUuid = "_TestMeleeNpc"
		local tgtUuid = "_TestMeleeTgt"
		local npc = H.createTestPart(Vector3.new(6000, 0, 6000), nil, npcUuid)
		local tgt = H.createTestPart(Vector3.new(6004, 0, 6000), { Health = 100 }, tgtUuid)
		local currentValue: any = {
			Timers = { CombatTimer = 0 },
			Targetting = {},
		}
		MeleeTrait.EvaluateInCombat(currentValue, npc, tgtUuid, cfg)
		local pending = currentValue.Targetting.PendingCombatAction
		H.assertTrue(pending ~= nil, "pending action")
		H.assertEqual(pending.Kind, "Melee")
		H.assertEqual(pending.TargetUUID, tgtUuid)
		H.cleanupInstances({ npc, tgt })
	end,

	MeleeCooldownRespected = function()
		local cfg = {
			trait = "Melee",
			damage = 10,
			attackRange = 8,
			cooldown = 999,
			variant = "Slash",
			detectionRange = 60,
			disengageRange = 80,
		}
		local npcUuid = "_TestMeleeCdNpc"
		local tgtUuid = "_TestMeleeCdTgt"
		local npc = H.createTestPart(Vector3.new(6100, 0, 6100), nil, npcUuid)
		local tgt = H.createTestPart(Vector3.new(6102, 0, 6100), { Health = 100 }, tgtUuid)
		local currentValue: any = {
			Timers = { CombatTimer = time() - 2000 },
			Targetting = {},
		}
		MeleeTrait.EvaluateInCombat(currentValue, npc, tgtUuid, cfg)
		local first = currentValue.Targetting.PendingCombatAction
		H.assertTrue(first ~= nil, "first swing should queue")
		MeleeTrait.EvaluateInCombat(currentValue, npc, tgtUuid, cfg)
		local second = currentValue.Targetting.PendingCombatAction
		H.assertTrue(second == first, "cooldown should not overwrite pending action")
		H.cleanupInstances({ npc, tgt })
	end,

	RangedGoalPositionKites = function()
		local cfg = {
			trait = "Ranged",
			damage = 5,
			attackRange = 50,
			cooldown = 1,
			variant = "Shot",
			detectionRange = 80,
			preferredRange = 30,
			disengageRange = 100,
		}
		local targetPos = Vector3.new(6200, 0, 6200)
		local npcPos = targetPos + Vector3.new(5, 0, 0) -- too close
		local g = RangedTrait.ComputeGoalPosition(npcPos, targetPos, cfg)
		H.assertTrue(g ~= nil, "expected kite goal")
		H.assertTrue((g - targetPos).Magnitude > 5.5, "should move outward from target")
		H.cleanupInstances({})
	end,

	RangedGoalPositionNilInBand = function()
		local cfg = {
			trait = "Ranged",
			damage = 5,
			attackRange = 50,
			cooldown = 1,
			variant = "Shot",
			detectionRange = 80,
			preferredRange = 20,
			disengageRange = 100,
		}
		local targetPos = Vector3.new(6300, 0, 6300)
		local npcPos = targetPos + Vector3.new(35, 0, 0) -- between preferred and attackRange
		local g = RangedTrait.ComputeGoalPosition(npcPos, targetPos, cfg)
		H.assertNil(g, "expected nil in comfortable band")
	end,
}
