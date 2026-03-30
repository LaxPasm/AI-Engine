local H = require(script.Parent:WaitForChild("TestHelpers"))
local AI_Directory = H.getAIEngineDirectory(script)
local Modules = AI_Directory:WaitForChild("Modules")
local SpatialGrid = require(Modules:WaitForChild("SpatialGrid"))

local BASE = Vector3.new(9000, 0, 9000)

return {
	AddAndQuery = function()
		local u = "_TestGrid1"
		local p = H.createTestPart(BASE, nil, u)
		SpatialGrid:AddEntity(p)
		local found = SpatialGrid:QueryRadius(BASE, 10)
		local ok = false
		for _, e in ipairs(found) do
			if e == p then
				ok = true
				break
			end
		end
		H.assertTrue(ok, "entity should be in query")
		SpatialGrid:RemoveEntity(p)
		H.cleanupInstances({ p })
	end,

	RemoveAndQuery = function()
		local u = "_TestGrid2"
		local p = H.createTestPart(BASE + Vector3.new(50, 0, 0), nil, u)
		SpatialGrid:AddEntity(p)
		SpatialGrid:RemoveEntity(p)
		local found = SpatialGrid:QueryRadius(BASE + Vector3.new(50, 0, 0), 10)
		for _, e in ipairs(found) do
			if e == p then
				error("removed entity should not appear")
			end
		end
		H.cleanupInstances({ p })
	end,

	OutOfRangeNotReturned = function()
		local uNear = "_TestGridNear"
		local uFar = "_TestGridFar"
		local near = H.createTestPart(BASE + Vector3.new(100, 0, 0), nil, uNear)
		local far = H.createTestPart(BASE + Vector3.new(100 + 250, 0, 0), nil, uFar)
		SpatialGrid:AddEntity(near)
		SpatialGrid:AddEntity(far)
		local found = SpatialGrid:QueryRadius(BASE + Vector3.new(100, 0, 0), 50)
		local hasFar = false
		for _, e in ipairs(found) do
			if e == far then
				hasFar = true
			end
		end
		H.assertTrue(not hasFar, "far entity out of radius")
		SpatialGrid:RemoveEntity(near)
		SpatialGrid:RemoveEntity(far)
		H.cleanupInstances({ near, far })
	end,

	UpdateMovesCell = function()
		local u = "_TestGridMove"
		local posA = BASE + Vector3.new(200, 0, 0)
		local posB = BASE + Vector3.new(500, 0, 0)
		local p = H.createTestPart(posA, nil, u)
		SpatialGrid:AddEntity(p)
		p.Position = posB
		SpatialGrid:UpdateEntities()
		local foundOld = SpatialGrid:QueryRadius(posA, 15)
		for _, e in ipairs(foundOld) do
			if e == p then
				error("entity should not stay in old cell query")
			end
		end
		local foundNew = SpatialGrid:QueryRadius(posB, 15)
		local ok = false
		for _, e in ipairs(foundNew) do
			if e == p then
				ok = true
				break
			end
		end
		H.assertTrue(ok, "entity should appear at new position")
		SpatialGrid:RemoveEntity(p)
		H.cleanupInstances({ p })
	end,
}
