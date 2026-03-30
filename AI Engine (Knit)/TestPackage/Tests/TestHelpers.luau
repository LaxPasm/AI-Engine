--[[
	Shared helpers for TestPackage. Delete with the whole TestPackage/ folder.
]]

local CollectionService = game:GetService("CollectionService")

local TestHelpers = {}

function TestHelpers.assertTrue(cond: any, msg: string?)
	assert(cond, msg or "assertTrue failed")
end

function TestHelpers.assertNil(v: any, msg: string?)
	assert(v == nil, msg or "expected nil")
end

function TestHelpers.assertEqual(a: any, b: any, msg: string?)
	if a ~= b then
		error((msg or "assertEqual failed") .. string.format(" (%s ~= %s)", tostring(a), tostring(b)))
	end
end

function TestHelpers.assertApprox(n: number, expected: number, epsilon: number?, msg: string?)
	local e = epsilon or 1e-3
	if math.abs(n - expected) > e then
		error((msg or "assertApprox failed") .. string.format(" (%g vs %g)", n, expected))
	end
end

function TestHelpers.createTestPart(
	position: Vector3,
	attrs: { [string]: any }?,
	uuidTag: string?
): BasePart
	local p = Instance.new("Part")
	p.Name = "_TestPart"
	p.Anchored = true
	p.CanCollide = false
	p.Size = Vector3.new(1, 1, 1)
	p.Position = position
	p.Parent = workspace
	if attrs then
		for k, v in pairs(attrs) do
			p:SetAttribute(k, v)
		end
	end
	if uuidTag and uuidTag ~= "" then
		p:SetAttribute("UUID", uuidTag)
		CollectionService:AddTag(p, uuidTag)
	end
	return p
end

function TestHelpers.createTestModel(position: Vector3, attrs: { [string]: any }?, uuidTag: string?): Model
	local m = Instance.new("Model")
	m.Name = "_TestModel"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Size = Vector3.new(1, 1, 1)
	root.Position = position
	root.Parent = m
	m.PrimaryPart = root
	m.Parent = workspace
	if attrs then
		for k, v in pairs(attrs) do
			m:SetAttribute(k, v)
		end
	end
	if uuidTag and uuidTag ~= "" then
		m:SetAttribute("UUID", uuidTag)
		CollectionService:AddTag(m, uuidTag)
	end
	return m
end

function TestHelpers.cleanupInstances(instances: { Instance })
	for _, inst in ipairs(instances) do
		if inst and inst.Parent then
			local u = inst:GetAttribute("UUID")
			if typeof(u) == "string" and u ~= "" then
				pcall(function()
					CollectionService:RemoveTag(inst, u)
				end)
			end
			inst:Destroy()
		end
	end
end

function TestHelpers.getAIEngineDirectory(scriptRef: Instance): Instance
	-- ModuleScript lives at AI Engine/TestPackage/Tests/X → parent chain to AI Engine root
	return scriptRef.Parent.Parent.Parent
end

return TestHelpers
