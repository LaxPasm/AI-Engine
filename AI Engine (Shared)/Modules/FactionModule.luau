--[[
	FactionModule.luau
	Handles registration and relationship management between different AI/Player factions.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Packages = ReplicatedStorage:WaitForChild("Packages")

local ShortUUID = require(Packages:WaitForChild("ShortUUID"))
local Signal = require(Packages:WaitForChild("Signal"))
local AIEventBus = require(script.Parent:WaitForChild("AIEventBus"))

local FactionModule = {}

-- Relationship Constants
FactionModule.Relationships = {
	Hostile = -1,
	Neutral = 0,
	Friendly = 1,
}

-- Events
FactionModule.EntityFactionChanged = Signal.new() -- (entity: Instance, newFaction: string, oldFaction: string?)
FactionModule.RelationshipChanged = Signal.new() -- (factionA: string, factionB: string, level: number)

local factions = {}
local factionMembers = {} -- factionID -> { [Instance]: boolean } (weak keys)
local relationships = {}

--[[
	Resolves an input (Instance or UUID string) to an Instance.
	Uses ShortUUID to find the item if a string is provided.
]]
local function resolveEntity(entityOrUUID: Instance | string): Instance?
	if typeof(entityOrUUID) == "string" then
		local item = ShortUUID.ReturnItem(entityOrUUID)
		if typeof(item) == "Instance" then
			return item
		end
		-- Fallback to Tag if it's not in the registry
		return CollectionService:GetTagged(entityOrUUID)[1]
	end
	return entityOrUUID
end

--[[
	Registers a new faction.
	@param factionID The unique identifier for the faction.
	@param data Optional configuration for the faction.
]]
function FactionModule:CreateFaction(factionID: string, data: table?)
	if factions[factionID] then
		warn("[FactionModule] Faction already exists: " .. factionID)
		return
	end
	
	factions[factionID] = data or {}
	relationships[factionID] = {}
	
	-- Initialize member tracking for this faction with weak keys to avoid memory leaks
	factionMembers[factionID] = setmetatable({}, { __mode = "k" })
	
	-- By default, a faction is friendly to itself
	self:SetRelationship(factionID, factionID, self.Relationships.Friendly)
end

--[[
	Sets the relationship level between two factions.
	Relationships are symmetrical by default in this implementation.
]]
function FactionModule:SetRelationship(factionA: string, factionB: string, level: number)
	if not relationships[factionA] or not relationships[factionB] then
		warn("[FactionModule] One or both factions do not exist for relationship set: " .. factionA .. ", " .. factionB)
		return
	end
	
	relationships[factionA][factionB] = level
	relationships[factionB][factionA] = level
	
	self.RelationshipChanged:Fire(factionA, factionB, level)
end

--[[
	Gets the relationship level between two factions.
	Defaults to Neutral (0) if no relationship is defined.
]]
function FactionModule:GetRelationship(factionA: string, factionB: string): number
	if not relationships[factionA] or not relationships[factionA][factionB] then
		return self.Relationships.Neutral
	end
	
	return relationships[factionA][factionB]
end

--[[
	Helper to get the faction of an entity.
	Checks for the "Faction" attribute.
	@param entityOrUUID Instance or UUID string.
]]
function FactionModule:GetEntityFaction(entityOrUUID: Instance | string): string?
	local entity = resolveEntity(entityOrUUID)
	return entity and entity:GetAttribute("Faction")
end

--[[
	Checks if two entities are hostile towards each other based on their factions.
	@param entityA Instance or UUID string.
	@param entityB Instance or UUID string.
]]
function FactionModule:IsHostile(entityA: Instance | string, entityB: Instance | string): boolean
	local factionA = self:GetEntityFaction(entityA)
	local factionB = self:GetEntityFaction(entityB)
	
	if not factionA or not factionB then
		return false
	end
	
	return self:GetRelationship(factionA, factionB) < 0
end

--[[
	Returns the relationship level between two entities.
	@param entityA Instance or UUID string.
	@param entityB Instance or UUID string.
]]
function FactionModule:GetEntityRelationship(entityA: Instance | string, entityB: Instance | string): number
	local factionA = self:GetEntityFaction(entityA)
	local factionB = self:GetEntityFaction(entityB)
	
	if not factionA or not factionB then
		return self.Relationships.Neutral
	end
	
	return self:GetRelationship(factionA, factionB)
end

--[[
	Checks if two entities are friendly towards each other based on their factions.
	@param entityA Instance or UUID string.
	@param entityB Instance or UUID string.
]]
function FactionModule:IsFriendly(entityOrUUIDA: Instance | string, entityOrUUIDB: Instance | string): boolean
	local factionA = self:GetEntityFaction(entityOrUUIDA)
	local factionB = self:GetEntityFaction(entityOrUUIDB)
	
	if not factionA or not factionB then
		return false
	end
	
	return self:GetRelationship(factionA, factionB) == self.Relationships.Friendly
end

--[[
	Assigns a faction to an entity via attribute and manages member tracking.
	@param entityOrUUID Instance or UUID string.
]]
function FactionModule:SetEntityFaction(entityOrUUID: Instance | string, factionID: string)
	local entity = resolveEntity(entityOrUUID)
	if not entity then return end

	local oldFaction = entity:GetAttribute("Faction")
	if oldFaction == factionID then return end

	-- Remove from old faction members if it exists
	if oldFaction and factionMembers[oldFaction] then
		factionMembers[oldFaction][entity] = nil
	end

	-- Update attribute
	entity:SetAttribute("Faction", factionID)

	-- Add to new faction members if it exists
	if factionMembers[factionID] then
		factionMembers[factionID][entity] = true
	else
		warn("[FactionModule] Setting entity to non-existent faction: " .. factionID)
	end

	self.EntityFactionChanged:Fire(entity, factionID, oldFaction)
	AIEventBus.FactionChanged:Fire(entity, factionID, oldFaction)
end

-- Listener for entity removal to clean up faction membership
game.DescendantRemoving:Connect(function(descendant)
	local currentFaction = descendant:GetAttribute("Faction")
	if currentFaction and factionMembers[currentFaction] then
		factionMembers[currentFaction][descendant] = nil
	end
end)

--[[
	Returns all NPCs belonging to a specific faction.
	Returns an array of Instances.
]]
function FactionModule:GetAllFactionNPCs(factionID: string): {Instance}
	local members = factionMembers[factionID]
	if not members then return {} end

	local result = {}
	for entity, _ in pairs(members) do
		table.insert(result, entity)
	end
	return result
end

--[[
	Removes a faction and its relationships.
	@param factionID The unique identifier for the faction.
]]
function FactionModule:RemoveFaction(factionID: string)
	if not factions[factionID] then
		return
	end
	
	factions[factionID] = nil
	factionMembers[factionID] = nil
	
	-- Cleanup relationships referencing this faction
	relationships[factionID] = nil
	for _, factionRels in pairs(relationships) do
		factionRels[factionID] = nil
	end
end

return FactionModule
