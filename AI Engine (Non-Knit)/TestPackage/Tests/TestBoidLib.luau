local SharedTableRegistry = game:GetService("SharedTableRegistry")

local H = require(script.Parent:WaitForChild("TestHelpers"))
local AI_Directory = H.getAIEngineDirectory(script)
local Modules = AI_Directory:WaitForChild("Modules")
local BoidLib = require(Modules:WaitForChild("BoidLib"))

local REGISTRY_NAME = "AI_BoidRegistry"
local RESULTS_NAME = "AI_BoidResults"

local function restoreBoidDefaults()
	BoidLib:SetDefaultConfig({
		ApproachRadius = 7,
		MinSeparation = 5,
		SeparationWeight = 1.5,
		SpreadWeight = 1.0,
	})
end

return {
	Initialize = function()
		BoidLib:Initialize()
		local stReg = SharedTableRegistry
		H.assertTrue(stReg:GetSharedTable(REGISTRY_NAME) ~= nil, "AI_BoidRegistry missing")
		H.assertTrue(stReg:GetSharedTable(RESULTS_NAME) ~= nil, "AI_BoidResults missing")
	end,

	RegisterAndIsRegistered = function()
		BoidLib:Initialize()
		local uuid = "_TestBoidNpc1"
		local target = "_TestBoidTarget1"
		local p = H.createTestPart(Vector3.new(5000, 0, 5000), nil, uuid)
		local t = H.createTestPart(Vector3.new(5010, 0, 5000), nil, target)
		BoidLib:Register(uuid, target, nil)
		H.assertTrue(BoidLib:IsRegistered(uuid), "expected registered")
		H.assertTrue(not BoidLib:IsRegistered("_TestNonexistent"), "expected not registered")
		BoidLib:Unregister(uuid)
		H.cleanupInstances({ p, t })
	end,

	Unregister = function()
		BoidLib:Initialize()
		local uuid = "_TestBoidNpc2"
		local target = "_TestBoidTarget2"
		local p = H.createTestPart(Vector3.new(5100, 0, 5100), nil, uuid)
		local t = H.createTestPart(Vector3.new(5110, 0, 5100), nil, target)
		BoidLib:Register(uuid, target, nil)
		BoidLib:Unregister(uuid)
		H.assertTrue(not BoidLib:IsRegistered(uuid), "expected unregistered")
		H.cleanupInstances({ p, t })
	end,

	GetGroupSize = function()
		BoidLib:Initialize()
		local target = "_TestBoidTarget3"
		local t = H.createTestPart(Vector3.new(5200, 0, 5200), nil, target)
		local parts = {}
		for i = 1, 3 do
			local u = "_TestBoidNpcG" .. tostring(i)
			local p = H.createTestPart(Vector3.new(5200 + i, 0, 5200), nil, u)
			BoidLib:Register(u, target, nil)
			table.insert(parts, p)
		end
		H.assertEqual(BoidLib:GetGroupSize(target), 3, "group size")
		for i = 1, 3 do
			BoidLib:Unregister("_TestBoidNpcG" .. tostring(i))
		end
		H.cleanupInstances(parts)
		H.cleanupInstances({ t })
	end,

	SetDefaultConfig = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		BoidLib:SetDefaultConfig({ ApproachRadius = 12 })
		local uuid = "_TestBoidDef"
		local target = "_TestBoidTargetDef"
		local p = H.createTestPart(Vector3.new(5300, 0, 5300), nil, uuid)
		local tp = H.createTestPart(Vector3.new(5310, 0, 5300), nil, target)
		BoidLib:Register(uuid, target, nil)
		local st = SharedTableRegistry:GetSharedTable(REGISTRY_NAME)
		local row = st[uuid]
		H.assertTrue(row ~= nil, "row")
		H.assertEqual((row :: any).ApproachRadius, 12, "ApproachRadius from default")
		BoidLib:Unregister(uuid)
		restoreBoidDefaults()
		H.cleanupInstances({ p, tp })
	end,

	ComputeSingleNPC = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local approach = 7
		local uuid = "_TestBoidCompute1"
		local target = "_TestBoidTargetC1"
		local targetPos = Vector3.new(5400, 2, 5400)
		local npcPos = Vector3.new(5400 + approach, 2, 5400)
		local p = H.createTestPart(npcPos, nil, uuid)
		local t = H.createTestPart(targetPos, nil, target)
		BoidLib:Register(uuid, target, { ApproachRadius = approach })
		BoidLib:Compute(0.1)
		local g = BoidLib:GetGoalPosition(uuid)
		H.assertTrue(g ~= nil, "goal")
		local flat = Vector3.new(g.X - targetPos.X, 0, g.Z - targetPos.Z)
		H.assertApprox(flat.Magnitude, approach, 0.75, "ring distance")
		BoidLib:Unregister(uuid)
		H.cleanupInstances({ p, t })
	end,

	ComputeMultipleNPCs = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local target = "_TestBoidTargetC3"
		local targetPos = Vector3.new(5500, 0, 5500)
		local t = H.createTestPart(targetPos, nil, target)
		local uuids = { "_TestBoidM1", "_TestBoidM2", "_TestBoidM3" }
		local parts = {}
		for i, u in ipairs(uuids) do
			local ang = (i - 1) * (2 * math.pi / 3)
			local pos = targetPos + Vector3.new(math.cos(ang) * 4, 0, math.sin(ang) * 4)
			table.insert(parts, H.createTestPart(pos, nil, u))
			BoidLib:Register(u, target, { ApproachRadius = 7, MinSeparation = 2 })
		end
		BoidLib:Compute(0.1)
		local goals: { Vector3 } = {}
		for _, u in ipairs(uuids) do
			local g = BoidLib:GetGoalPosition(u)
			H.assertTrue(g ~= nil, "goal " .. u)
			table.insert(goals, g :: Vector3)
		end
		for i = 1, #goals do
			for j = i + 1, #goals do
				local d = (goals[i] - goals[j]).Magnitude
				H.assertTrue(d > 0.25, "goals should differ")
			end
		end
		for _, u in ipairs(uuids) do
			BoidLib:Unregister(u)
		end
		H.cleanupInstances(parts)
		H.cleanupInstances({ t })
	end,

	UpdateTarget_changesGroupAndPreservesConfig = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local npc = "_TestBoidUpdNpc"
		local targetA = "_TestBoidUpdA"
		local targetB = "_TestBoidUpdB"
		local p = H.createTestPart(Vector3.new(5600, 0, 5600), nil, npc)
		local ta = H.createTestPart(Vector3.new(5610, 0, 5600), nil, targetA)
		local tb = H.createTestPart(Vector3.new(5600, 0, 5620), nil, targetB)
		BoidLib:Register(npc, targetA, { MinSeparation = 3 })
		BoidLib:UpdateTarget(npc, targetB)
		H.assertEqual(BoidLib:GetGroupSize(targetA), 0, "old target group")
		H.assertEqual(BoidLib:GetGroupSize(targetB), 1, "new target group")
		local st = SharedTableRegistry:GetSharedTable(REGISTRY_NAME)
		local row = st[npc] :: any
		H.assertTrue(row ~= nil, "registry row")
		H.assertEqual(row.TargetUUID, targetB, "TargetUUID")
		H.assertEqual(row.MinSeparation, 3, "MinSeparation preserved")
		BoidLib:Unregister(npc)
		H.cleanupInstances({ p, ta, tb })
	end,

	UpdateTarget_registersWhenMissing = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local orphan = "_TestBoidOrphan"
		local target = "_TestBoidOrphanT"
		local p = H.createTestPart(Vector3.new(5650, 0, 5650), nil, orphan)
		local t = H.createTestPart(Vector3.new(5660, 0, 5650), nil, target)
		BoidLib:UpdateTarget(orphan, target)
		H.assertTrue(BoidLib:IsRegistered(orphan), "UpdateTarget should create registry row")
		BoidLib:Compute(0.1)
		local g = BoidLib:GetGoalPosition(orphan)
		H.assertTrue(g ~= nil, "goal after Compute")
		BoidLib:Unregister(orphan)
		H.cleanupInstances({ p, t })
	end,

	Compute_usesModelPrimaryPart = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local approach = 7
		local uuid = "_TestBoidModelNpc"
		local target = "_TestBoidModelTgt"
		local targetPos = Vector3.new(5670, 2, 5670)
		local npcPos = Vector3.new(5670 + approach, 2, 5670)
		local mNpc = H.createTestModel(npcPos, nil, uuid)
		local mTgt = H.createTestModel(targetPos, nil, target)
		BoidLib:Register(uuid, target, { ApproachRadius = approach })
		BoidLib:Compute(0.1)
		local g = BoidLib:GetGoalPosition(uuid)
		H.assertTrue(g ~= nil, "goal")
		local flat = Vector3.new(g.X - targetPos.X, 0, g.Z - targetPos.Z)
		H.assertApprox(flat.Magnitude, approach, 0.75, "ring distance (model)")
		BoidLib:Unregister(uuid)
		H.cleanupInstances({ mNpc, mTgt })
	end,

	Compute_noResultsWhenTargetMissing = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local npc = "_TestBoidMissNpc"
		local ghostTarget = "_TestBoidGhostTarget"
		local p = H.createTestPart(Vector3.new(5680, 0, 5680), nil, npc)
		BoidLib:Register(npc, ghostTarget, nil)
		BoidLib:Compute(0.1)
		H.assertNil(BoidLib:GetGoalPosition(npc), "no goal when target tag missing")
		BoidLib:Unregister(npc)
		H.cleanupInstances({ p })
	end,

	Compute_separationIncreasesGoalDistance = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local target = "_TestBoidSepT"
		local targetPos = Vector3.new(5700, 0, 5700)
		local overlap = Vector3.new(5705, 0, 5705)
		local t = H.createTestPart(targetPos, nil, target)
		local u1 = "_TestBoidSep1"
		local u2 = "_TestBoidSep2"
		local p1 = H.createTestPart(overlap, nil, u1)
		local p2 = H.createTestPart(overlap + Vector3.new(0.05, 0, 0), nil, u2)
		BoidLib:Register(u1, target, { ApproachRadius = 8, MinSeparation = 6 })
		BoidLib:Register(u2, target, { ApproachRadius = 8, MinSeparation = 6 })
		BoidLib:Compute(0.1)
		local g1 = BoidLib:GetGoalPosition(u1)
		local g2 = BoidLib:GetGoalPosition(u2)
		H.assertTrue(g1 ~= nil and g2 ~= nil, "goals")
		local horiz = Vector3.new((g1 :: Vector3).X - (g2 :: Vector3).X, 0, (g1 :: Vector3).Z - (g2 :: Vector3).Z)
		H.assertTrue(horiz.Magnitude > 0.75, "separation should spread goals on XZ")
		BoidLib:Unregister(u1)
		BoidLib:Unregister(u2)
		H.cleanupInstances({ p1, p2, t })
	end,

	Compute_spreadWeightChangesGoal = function()
		BoidLib:Initialize()
		restoreBoidDefaults()
		local approach = 7
		local targetPos = Vector3.new(5750, 1, 5750)
		local npcPos = Vector3.new(5750 + approach, 1, 5750)
		local targetTag = "_TestBoidSprT"
		local t = H.createTestPart(targetPos, nil, targetTag)

		local uuid0 = "_TestBoidSpr0"
		local p0 = H.createTestPart(npcPos, nil, uuid0)
		BoidLib:Register(uuid0, targetTag, {
			ApproachRadius = approach,
			MinSeparation = 4,
			SpreadWeight = 0,
		})
		BoidLib:Compute(0.1)
		local g0 = BoidLib:GetGoalPosition(uuid0)
		H.assertTrue(g0 ~= nil, "goal spread 0")
		BoidLib:Unregister(uuid0)
		H.cleanupInstances({ p0 })

		local uuid1 = "_TestBoidSpr1"
		local p1 = H.createTestPart(npcPos, nil, uuid1)
		BoidLib:Register(uuid1, targetTag, {
			ApproachRadius = approach,
			MinSeparation = 4,
			SpreadWeight = 4,
		})
		BoidLib:Compute(0.1)
		local g1 = BoidLib:GetGoalPosition(uuid1)
		H.assertTrue(g1 ~= nil, "goal spread 4")
		BoidLib:Unregister(uuid1)
		H.cleanupInstances({ p1 })

		local delta = Vector3.new(g0.X - g1.X, 0, g0.Z - g1.Z)
		H.assertTrue(delta.Magnitude > 0.15, "SpreadWeight should change XZ goal")
		H.cleanupInstances({ t })
		restoreBoidDefaults()
	end,
}
