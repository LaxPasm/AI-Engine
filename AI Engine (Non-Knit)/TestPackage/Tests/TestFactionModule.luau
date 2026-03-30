local H = require(script.Parent:WaitForChild("TestHelpers"))
local AI_Directory = H.getAIEngineDirectory(script)
local Modules = AI_Directory:WaitForChild("Modules")
local FactionModule = require(Modules:WaitForChild("FactionModule"))

local FA = "_TestFactionA"
local FB = "_TestFactionB"
local FC = "_TestFactionC"

return {
	CreateFactionSelfFriendly = function()
		FactionModule:CreateFaction(FA, {})
		H.assertEqual(
			FactionModule:GetRelationship(FA, FA),
			FactionModule.Relationships.Friendly,
			"self should be friendly"
		)
		FactionModule:RemoveFaction(FA)
	end,

	SetRelationshipSymmetric = function()
		FactionModule:CreateFaction(FA, {})
		FactionModule:CreateFaction(FB, {})
		FactionModule:SetRelationship(FA, FB, FactionModule.Relationships.Hostile)
		H.assertEqual(FactionModule:GetRelationship(FA, FB), FactionModule.Relationships.Hostile)
		H.assertEqual(FactionModule:GetRelationship(FB, FA), FactionModule.Relationships.Hostile)
		FactionModule:RemoveFaction(FA)
		FactionModule:RemoveFaction(FB)
	end,

	IsHostile = function()
		FactionModule:CreateFaction(FA, {})
		FactionModule:CreateFaction(FB, {})
		FactionModule:SetRelationship(FA, FB, FactionModule.Relationships.Hostile)
		local a = H.createTestModel(Vector3.new(7000, 0, 7000), { Faction = FA }, "_TestFacA1")
		local b = H.createTestModel(Vector3.new(7001, 0, 7000), { Faction = FB }, "_TestFacB1")
		H.assertTrue(FactionModule:IsHostile(a, b))
		H.cleanupInstances({ a, b })
		FactionModule:RemoveFaction(FA)
		FactionModule:RemoveFaction(FB)
	end,

	IsFriendly = function()
		FactionModule:CreateFaction(FC, {})
		local a = H.createTestModel(Vector3.new(7100, 0, 7100), { Faction = FC }, "_TestFacC1")
		local b = H.createTestModel(Vector3.new(7101, 0, 7100), { Faction = FC }, "_TestFacC2")
		H.assertTrue(FactionModule:IsFriendly(a, b))
		H.cleanupInstances({ a, b })
		FactionModule:RemoveFaction(FC)
	end,

	SetEntityFaction = function()
		FactionModule:CreateFaction(FA, {})
		local m = H.createTestModel(Vector3.new(7200, 0, 7200), {}, "_TestFacSet")
		FactionModule:SetEntityFaction(m, FA)
		H.assertEqual(FactionModule:GetEntityFaction(m), FA)
		H.cleanupInstances({ m })
		FactionModule:RemoveFaction(FA)
	end,

	RemoveFaction = function()
		FactionModule:CreateFaction(FA, {})
		FactionModule:CreateFaction(FB, {})
		FactionModule:SetRelationship(FA, FB, FactionModule.Relationships.Hostile)
		FactionModule:RemoveFaction(FA)
		H.assertEqual(FactionModule:GetRelationship(FB, FA), FactionModule.Relationships.Neutral)
		FactionModule:RemoveFaction(FB)
	end,
}
