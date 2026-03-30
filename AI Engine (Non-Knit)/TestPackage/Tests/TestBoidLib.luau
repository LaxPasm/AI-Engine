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
}
