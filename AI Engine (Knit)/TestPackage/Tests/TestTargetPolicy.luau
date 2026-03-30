local H = require(script.Parent:WaitForChild("TestHelpers"))
local AI_Directory = H.getAIEngineDirectory(script)
local CombatFolder = AI_Directory:WaitForChild("Packages"):WaitForChild("Combat")
local TargetPolicy = require(CombatFolder:WaitForChild("TargetPolicy"))

local ORIGIN = Vector3.new(10000, 0, 10000)

return {
	DefaultReturnsFirst = function()
		local npc = H.createTestPart(ORIGIN, nil, "_TestTPNpcDef")
		local c1 = H.createTestPart(ORIGIN + Vector3.new(5, 0, 0), { Health = 50 }, "_TestTPC1")
		local c2 = H.createTestPart(ORIGIN + Vector3.new(10, 0, 0), { Health = 80 }, "_TestTPC2")
		local pick = TargetPolicy.Select(npc, { c1, c2 }, "Default", nil)
		H.assertTrue(pick == c1)
		H.cleanupInstances({ npc, c1, c2 })
	end,

	NearestReturnsFirst = function()
		local npc = H.createTestPart(ORIGIN + Vector3.new(0, 0, 20), nil, "_TestTPNpcNear")
		local c1 = H.createTestPart(ORIGIN + Vector3.new(1, 0, 20), { Health = 50 }, "_TestTPN1")
		local c2 = H.createTestPart(ORIGIN + Vector3.new(50, 0, 20), { Health = 80 }, "_TestTPN2")
		local pick = TargetPolicy.Select(npc, { c1, c2 }, "Nearest", nil)
		H.assertTrue(pick == c1)
		H.cleanupInstances({ npc, c1, c2 })
	end,

	LowestHealthPicks = function()
		local npc = H.createTestPart(ORIGIN + Vector3.new(0, 0, 40), nil, "_TestTPNpcLow")
		local hi = H.createTestPart(ORIGIN + Vector3.new(5, 0, 40), { Health = 90 }, "_TestTPLHi")
		local lo = H.createTestPart(ORIGIN + Vector3.new(6, 0, 40), { Health = 10 }, "_TestTPLLo")
		local pick = TargetPolicy.Select(npc, { hi, lo }, "LowestCurrentHealth", nil)
		H.assertTrue(pick == lo)
		H.cleanupInstances({ npc, hi, lo })
	end,

	HighestHealthPicks = function()
		local npc = H.createTestPart(ORIGIN + Vector3.new(0, 0, 60), nil, "_TestTPNpcHigh")
		local hi = H.createTestPart(ORIGIN + Vector3.new(5, 0, 60), { Health = 99 }, "_TestTPHHi")
		local lo = H.createTestPart(ORIGIN + Vector3.new(6, 0, 60), { Health = 20 }, "_TestTPHLo")
		local pick = TargetPolicy.Select(npc, { hi, lo }, "HighestCurrentHealth", nil)
		H.assertTrue(pick == hi)
		H.cleanupInstances({ npc, hi, lo })
	end,

	FurthestPicks = function()
		local npc = H.createTestPart(ORIGIN + Vector3.new(0, 0, 80), nil, "_TestTPNpcFur")
		local near = H.createTestPart(ORIGIN + Vector3.new(5, 0, 80), { Health = 50 }, "_TestTPFNear")
		local far = H.createTestPart(ORIGIN + Vector3.new(200, 0, 80), { Health = 50 }, "_TestTPFFar")
		local pick = TargetPolicy.Select(npc, { near, far }, "Furthest", nil)
		H.assertTrue(pick == far)
		H.cleanupInstances({ npc, near, far })
	end,

	EmptyCandidatesNil = function()
		local npc = H.createTestPart(ORIGIN + Vector3.new(0, 0, 100), nil, "_TestTPNpcEmp")
		local pick = TargetPolicy.Select(npc, {}, "Default", nil)
		H.assertNil(pick)
		H.cleanupInstances({ npc })
	end,
}
