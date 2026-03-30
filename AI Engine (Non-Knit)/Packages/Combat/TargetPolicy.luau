--[[
	Target selection policies for combat acquisition (v3.3.1).
	Policy ids: Default, EngineDefault, Nearest (first engine-sorted candidate);
	LowestCurrentHealth, HighestCurrentHealth (Health attribute); Furthest (stud distance).
	Parallel-safe: read-only instance queries only.
]]

local CombatRuntime = require(script.Parent:WaitForChild("CombatRuntime"))

local TargetPolicy = {}

local function distSq(npc: Instance, inst: Instance): number
	local a = CombatRuntime.GetWorldPosition(npc)
	local b = CombatRuntime.GetWorldPosition(inst)
	local d = a - b
	return d.X * d.X + d.Y * d.Y + d.Z * d.Z
end

local function currentHealth(inst: Instance): number
	local h = inst:GetAttribute("Health")
	if typeof(h) == "number" then
		return h
	end
	return 0
end

function TargetPolicy.Select(npc: Instance, candidates: { Instance }, policyId: string?, _cfg: any): Instance?
	if not candidates or #candidates == 0 then
		return nil
	end

	local id = if policyId then string.gsub(policyId, "^%s*(.-)%s*$", "%1") else ""
	if id == "" or id == "Default" or id == "EngineDefault" or id == "Nearest" then
		return candidates[1]
	end

	if id == "HighestCurrentHealth" then
		local best: Instance? = nil
		local bestH = -math.huge
		local bestDsq = math.huge
		for _, inst in ipairs(candidates) do
			if inst and inst.Parent then
				local h = currentHealth(inst)
				if h > 0 then
					local dsq = distSq(npc, inst)
					if h > bestH or (h == bestH and dsq < bestDsq) then
						bestH = h
						bestDsq = dsq
						best = inst
					end
				end
			end
		end
		if best then
			return best
		end
		return candidates[1]
	end

	if id == "LowestCurrentHealth" then
		local best: Instance? = nil
		local bestH = math.huge
		local bestDsq = math.huge
		for _, inst in ipairs(candidates) do
			if inst and inst.Parent then
				local h = currentHealth(inst)
				local dsq = distSq(npc, inst)
				if h > 0 and (h < bestH or (h == bestH and dsq < bestDsq)) then
					bestH = h
					bestDsq = dsq
					best = inst
				end
			end
		end
		if best then
			return best
		end
		-- Fallback: all zero/missing — use first candidate
		return candidates[1]
	end

	if id == "Furthest" then
		local best: Instance? = nil
		local bestDsq = -1.0
		for _, inst in ipairs(candidates) do
			if inst and inst.Parent then
				local dsq = distSq(npc, inst)
				if dsq > bestDsq then
					bestDsq = dsq
					best = inst
				end
			end
		end
		if best then
			return best
		end
		return candidates[1]
	end

	-- Unknown id: preserve engine order
	return candidates[1]
end

return TargetPolicy
