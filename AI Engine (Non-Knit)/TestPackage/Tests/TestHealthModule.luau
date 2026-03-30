local H = require(script.Parent:WaitForChild("TestHelpers"))
local AI_Directory = H.getAIEngineDirectory(script)
local Modules = AI_Directory:WaitForChild("Modules")
local HealthModule = require(Modules:WaitForChild("HealthModule"))
local AIConfig = require(Modules:WaitForChild("AIConfig"))
local FactionModule = require(Modules:WaitForChild("FactionModule"))

local FF = "_TestHealthFF"

return {
	ApplyDamageReducesHP = function()
		local p = H.createTestPart(Vector3.new(8000, 0, 8000), { Health = 100, MaxHealth = 100 }, "_TestHp1")
		HealthModule:ApplyDamage(p, 25, nil)
		H.assertEqual(HealthModule:GetHP(p), 75)
		H.cleanupInstances({ p })
	end,

	ApplyDamageRespectsInvincible = function()
		local p = H.createTestPart(Vector3.new(8010, 0, 8010), { Health = 100, MaxHealth = 100, Invincible = true }, "_TestHp2")
		HealthModule:ApplyDamage(p, 25, nil)
		H.assertEqual(HealthModule:GetHP(p), 100)
		H.cleanupInstances({ p })
	end,

	ApplyDamageKillsAtZero = function()
		local p = H.createTestPart(Vector3.new(8020, 0, 8020), { Health = 10, MaxHealth = 100 }, "_TestHp3")
		HealthModule:ApplyDamage(p, 50, nil)
		H.assertEqual(p:GetAttribute("Health"), 0)
		H.assertTrue(p:GetAttribute("Dead") == true)
		H.assertTrue(p:HasTag("CleanUp"))
		H.cleanupInstances({ p })
	end,

	ApplyHealCapsAtMax = function()
		local p = H.createTestPart(Vector3.new(8030, 0, 8030), { Health = 90, MaxHealth = 100 }, "_TestHp4")
		HealthModule:ApplyHeal(p, 50, nil)
		H.assertEqual(HealthModule:GetHP(p), 100)
		H.cleanupInstances({ p })
	end,

	FriendlyFireBlocked = function()
		local prev = AIConfig:Get("AllowFriendlyFire")
		AIConfig:Set("AllowFriendlyFire", false)
		FactionModule:CreateFaction(FF, {})
		local victim = H.createTestModel(Vector3.new(8040, 0, 8040), { Health = 100, MaxHealth = 100, Faction = FF }, "_TestHpVic")
		local attacker = H.createTestModel(Vector3.new(8041, 0, 8040), { Faction = FF }, "_TestHpAtk")
		HealthModule:ApplyDamage(victim, 20, attacker)
		H.assertEqual(HealthModule:GetHP(victim), 100)
		AIConfig:Set("AllowFriendlyFire", prev)
		H.cleanupInstances({ victim, attacker })
		FactionModule:RemoveFaction(FF)
	end,
}
