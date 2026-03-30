--[[
	BoidLib — melee flock / spacing (computational module).

	Threading:
	- ASYNC SAFE: may run inside RunService.Heartbeat:ConnectParallel (parallel Luau).
	  Uses read-only Instance queries + SharedTable I/O only.
	- SYNC ONLY: must run on the main/serial thread (after task.synchronize() or outside parallel).

	Flow: AI workers write AI_BoidRegistry; a dedicated BoidWorker calls :Compute;
	consumers read goals from AI_BoidResults.
]]

local CollectionService = game:GetService("CollectionService")
local ST_Registry = game:GetService("SharedTableRegistry")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AIConfig = require(ReplicatedStorage:WaitForChild("AIConfig"))

export type BoidConfig = {
	ApproachRadius: number?,
	MinSeparation: number?,
	SeparationWeight: number?,
	SpreadWeight: number?,
}

local REGISTRY_NAME = "AI_BoidRegistry"
local RESULTS_NAME = "AI_BoidResults"

local BoidLib = {}

local _initialized = false
local _defaults: {
	ApproachRadius: number,
	MinSeparation: number,
	SeparationWeight: number,
	SpreadWeight: number,
} = {
	ApproachRadius = 7,
	MinSeparation = 5,
	SeparationWeight = 1.5,
	SpreadWeight = 1.0,
}

local function getRegistry(): SharedTable
	local st = ST_Registry:GetSharedTable(REGISTRY_NAME)
	assert(st, "BoidLib:Initialize() must be called before use")
	return st
end

local function getResults(): SharedTable
	local st = ST_Registry:GetSharedTable(RESULTS_NAME)
	assert(st, "BoidLib:Initialize() must be called before use")
	return st
end

local function getEntityPosition(entity: Instance): Vector3?
	if entity:IsA("Model") then
		return entity.PrimaryPart and entity.PrimaryPart.Position
	elseif entity:IsA("BasePart") then
		return entity.Position
	end
	return nil
end

local function resolveNpcByUUID(npcUUID: string): Instance?
	local tagged = CollectionService:GetTagged(npcUUID)
	return tagged[1]
end

local function pickNumber(override: number?, fallback: number): number
	if override ~= nil then
		return override
	end
	return fallback
end

local function mergeConfig(override: BoidConfig?): (number, number, number, number)
	local d = _defaults
	if not override then
		return d.ApproachRadius, d.MinSeparation, d.SeparationWeight, d.SpreadWeight
	end
	return pickNumber(override.ApproachRadius, d.ApproachRadius),
		pickNumber(override.MinSeparation, d.MinSeparation),
		pickNumber(override.SeparationWeight, d.SeparationWeight),
		pickNumber(override.SpreadWeight, d.SpreadWeight)
end

----------------------------------------------------------------------
-- SYNC ONLY: register SharedTables and seed defaults from AIConfig
----------------------------------------------------------------------
function BoidLib:Initialize()
	if _initialized then
		return
	end
	_initialized = true

	if not ST_Registry:GetSharedTable(REGISTRY_NAME) then
		ST_Registry:SetSharedTable(REGISTRY_NAME, SharedTable.new())
	end
	if not ST_Registry:GetSharedTable(RESULTS_NAME) then
		ST_Registry:SetSharedTable(RESULTS_NAME, SharedTable.new())
	end

	-- Pull tunables from AIConfig when keys exist
	local function num(key: string, fallback: number): number
		local v = AIConfig:Get(key)
		if typeof(v) == "number" then
			return v
		end
		return fallback
	end

	_defaults.ApproachRadius = num("BoidDefaultApproachRadius", _defaults.ApproachRadius)
	_defaults.MinSeparation = num("BoidDefaultMinSeparation", _defaults.MinSeparation)
	_defaults.SeparationWeight = num("BoidDefaultSeparationWeight", _defaults.SeparationWeight)
	_defaults.SpreadWeight = num("BoidDefaultSpreadWeight", _defaults.SpreadWeight)
end

----------------------------------------------------------------------
-- SYNC ONLY: override module defaults for Register(nil config)
----------------------------------------------------------------------
function BoidLib:SetDefaultConfig(config: BoidConfig)
	if config.ApproachRadius ~= nil then
		_defaults.ApproachRadius = config.ApproachRadius
	end
	if config.MinSeparation ~= nil then
		_defaults.MinSeparation = config.MinSeparation
	end
	if config.SeparationWeight ~= nil then
		_defaults.SeparationWeight = config.SeparationWeight
	end
	if config.SpreadWeight ~= nil then
		_defaults.SpreadWeight = config.SpreadWeight
	end
end

----------------------------------------------------------------------
-- ASYNC SAFE
----------------------------------------------------------------------
function BoidLib:Register(npcUUID: string, targetUUID: string, config: BoidConfig?)
	local registry = getRegistry()
	local ar, ms, sw, spw = mergeConfig(config)
	SharedTable.update(registry, npcUUID, function(_)
		return {
			TargetUUID = targetUUID,
			ApproachRadius = ar,
			MinSeparation = ms,
			SeparationWeight = sw,
			SpreadWeight = spw,
		}
	end)
end

function BoidLib:Unregister(npcUUID: string)
	local registry = getRegistry()
	local results = getResults()
	-- Atomic removal (ASYNC SAFE)
	registry[npcUUID] = nil
	results[npcUUID] = nil
end

function BoidLib:UpdateTarget(npcUUID: string, newTargetUUID: string)
	local registry = getRegistry()
	SharedTable.update(registry, npcUUID, function(cur: any)
		if not cur then
			local ar, ms, sw, spw = mergeConfig(nil)
			return {
				TargetUUID = newTargetUUID,
				ApproachRadius = ar,
				MinSeparation = ms,
				SeparationWeight = sw,
				SpreadWeight = spw,
			}
		end
		return {
			TargetUUID = newTargetUUID,
			ApproachRadius = cur.ApproachRadius,
			MinSeparation = cur.MinSeparation,
			SeparationWeight = cur.SeparationWeight,
			SpreadWeight = cur.SpreadWeight,
		}
	end)
end

function BoidLib:GetGoalPosition(npcUUID: string): Vector3?
	local results = getResults()
	local row = results[npcUUID]
	if not row then
		return nil
	end
	local gp = row.GoalPosition
	if typeof(gp) == "Vector3" then
		return gp
	end
	return nil
end

function BoidLib:IsRegistered(npcUUID: string): boolean
	local registry = getRegistry()
	return registry[npcUUID] ~= nil
end

function BoidLib:GetGroupSize(targetUUID: string): number
	local registry = getRegistry()
	local n = 0
	for npcUUID, row in registry do
		if typeof(npcUUID) == "string" and row ~= nil then
			local t = (row :: any).TargetUUID
			if t == targetUUID then
				n += 1
			end
		end
	end
	return n
end

----------------------------------------------------------------------
-- ASYNC SAFE: slot-ring + separation (per group)
----------------------------------------------------------------------
function BoidLib:Compute(_dt: number)
	local registry = getRegistry()
	local results = getResults()

	-- Bucket npc UUIDs by target
	local groups: { [string]: { string } } = {}
	local rowByNpc: { [string]: any } = {}

	for npcUUID, row in registry do
		if typeof(npcUUID) == "string" and row ~= nil then
			local tid = (row :: any).TargetUUID
			if typeof(tid) == "string" and tid ~= "" then
				rowByNpc[npcUUID] = row
				if not groups[tid] then
					groups[tid] = {}
				end
				table.insert(groups[tid], npcUUID)
			end
		end
	end

	local now = os.clock()

	for targetUUID, memberUUIDs in pairs(groups) do
		local targetInst = resolveNpcByUUID(targetUUID)
		if not targetInst or not targetInst.Parent then
			continue
		end

		local targetPos = getEntityPosition(targetInst)
		if not targetPos then
			continue
		end

		if #memberUUIDs == 0 then
			continue
		end

		-- Per-NPC state: position, row config, slot index
		local positions: { [string]: Vector3 } = {}
		local validMembers: { string } = {}

		for _, uuid in ipairs(memberUUIDs) do
			local inst = resolveNpcByUUID(uuid)
			if inst and inst.Parent then
				local p = getEntityPosition(inst)
				if p then
					positions[uuid] = p
					table.insert(validMembers, uuid)
				end
			end
		end

		local m = #validMembers
		if m == 0 then
			continue
		end

		-- Group tuning: use max per-NPC values so the ring fits everyone
		local approachR = _defaults.ApproachRadius
		local minSep = _defaults.MinSeparation
		local sepW = _defaults.SeparationWeight
		local spreadW = _defaults.SpreadWeight
		for _, uuid in ipairs(validMembers) do
			local row = rowByNpc[uuid]
			if row then
				if typeof(row.ApproachRadius) == "number" then
					approachR = math.max(approachR, row.ApproachRadius)
				end
				if typeof(row.MinSeparation) == "number" then
					minSep = math.max(minSep, row.MinSeparation)
				end
				if typeof(row.SeparationWeight) == "number" then
					sepW = math.max(sepW, row.SeparationWeight)
				end
				if typeof(row.SpreadWeight) == "number" then
					spreadW = math.max(spreadW, row.SpreadWeight)
				end
			end
		end

		-- Ring slots on XZ around target
		local slots: { Vector3 } = {}
		if m == 1 then
			local flat = positions[validMembers[1]] - targetPos
			flat = Vector3.new(flat.X, 0, flat.Z)
			local dir = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(1, 0, 0)
			local s = targetPos + dir * approachR
			table.insert(slots, Vector3.new(s.X, targetPos.Y, s.Z))
		else
			for i = 0, m - 1 do
				local ang = (2 * math.pi * i) / m
				local ox = math.cos(ang) * approachR
				local oz = math.sin(ang) * approachR
				table.insert(slots, Vector3.new(targetPos.X + ox, targetPos.Y, targetPos.Z + oz))
			end
		end

		-- Greedy assignment: pairs (npc, slot) by ascending distance
		local pairs: { { npc: string, si: number, d: number } } = {}
		for _, uuid in ipairs(validMembers) do
			local pos = positions[uuid]
			for si = 1, m do
				local d = (pos - slots[si]).Magnitude
				table.insert(pairs, { npc = uuid, si = si, d = d })
			end
		end
		table.sort(pairs, function(a, b)
			return a.d < b.d
		end)

		local assignedSlot: { [number]: boolean } = {}
		local npcToSlot: { [string]: number } = {}

		for _, pr in ipairs(pairs) do
			if not npcToSlot[pr.npc] and not assignedSlot[pr.si] then
				assignedSlot[pr.si] = true
				npcToSlot[pr.npc] = pr.si
			end
		end

		-- Fallback: assign any unassigned to first free slot
		for _, uuid in ipairs(validMembers) do
			if not npcToSlot[uuid] then
				for si = 1, m do
					if not assignedSlot[si] then
						npcToSlot[uuid] = si
						assignedSlot[si] = true
						break
					end
				end
			end
		end

		local goals: { [string]: Vector3 } = {}
		for _, uuid in ipairs(validMembers) do
			local si = npcToSlot[uuid] or 1
			goals[uuid] = slots[si]
		end

		-- Separation + optional tangential spread
		local maxPush = approachR + minSep * 2
		for _, uuid in ipairs(validMembers) do
			local base = goals[uuid]
			local offset = Vector3.zero

			for _, other in ipairs(validMembers) do
				if other ~= uuid then
					local pa = positions[uuid]
					local pb = positions[other]
					local delta = pa - pb
					local horiz = Vector3.new(delta.X, 0, delta.Z)
					local dist = horiz.Magnitude
					if dist > 1e-4 and dist < minSep then
						local push = horiz.Unit * ((minSep - dist) / minSep)
						offset += push
					end
				end
			end

			offset *= sepW

			-- Tangential spread along ring (perpendicular to radial from target)
			local radial = base - targetPos
			local radialFlat = Vector3.new(radial.X, 0, radial.Z)
			if radialFlat.Magnitude > 0.05 then
				local tangent = Vector3.new(-radialFlat.Z, 0, radialFlat.X).Unit
				offset += tangent * (0.25 * spreadW * minSep)
			end

			local combined = base + offset
			local fromTarget = combined - targetPos
			local fromFlat = Vector3.new(fromTarget.X, 0, fromTarget.Z)
			if fromFlat.Magnitude > maxPush then
				combined = targetPos + fromFlat.Unit * maxPush + Vector3.new(0, fromTarget.Y, 0)
			end
			combined = Vector3.new(combined.X, targetPos.Y, combined.Z)

			SharedTable.update(results, uuid, function(_)
				return {
					GoalPosition = combined,
					Tick = now,
				}
			end)
		end
	end
end

return BoidLib
