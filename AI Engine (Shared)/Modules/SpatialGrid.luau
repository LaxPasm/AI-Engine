local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local CELL_SIZE = 50

local SpatialGrid = {}

local sharedGrid = SharedTable.new()
local entityCells = {}
local connections = {}
local isInitialized = false

local function GetCellKey(position: Vector3)
	local cx = math.floor(position.X / CELL_SIZE)
	local cy = math.floor(position.Y / CELL_SIZE)
	local cz = math.floor(position.Z / CELL_SIZE)
	return string.format("%d,%d,%d", cx, cy, cz)
end

local function GetEntityPosition(entity: Instance): Vector3?
	if entity:IsA("Model") then
		return entity.PrimaryPart and entity.PrimaryPart.Position
	elseif entity:IsA("BasePart") then
		return entity.Position
	end
	return nil
end

function SpatialGrid:Initialize()
	if isInitialized then return end
	if not RunService:IsServer() then return end
	isInitialized = true

	for _, npc in ipairs(CollectionService:GetTagged("AI")) do
		self:AddEntity(npc)
	end
	
	connections.added = CollectionService:GetInstanceAddedSignal("AI"):Connect(function(npc)
		self:AddEntity(npc)
	end)
	
	connections.removed = CollectionService:GetInstanceRemovedSignal("AI"):Connect(function(npc)
		self:RemoveEntity(npc)
	end)
	
	connections.heartbeat = RunService.Heartbeat:Connect(function()
		self:UpdateEntities()
	end)
end

function SpatialGrid:AddEntity(npc: Instance)
	local position = GetEntityPosition(npc)
	if not position then return end
	
	local cellKey = GetCellKey(position)
	entityCells[npc] = cellKey
	
	local npcId = npc:GetAttribute("UUID") or npc.Name
	if not npcId then return end

	if not sharedGrid[cellKey] then
		sharedGrid[cellKey] = SharedTable.new()
	end
	sharedGrid[cellKey][npcId] = true
end

function SpatialGrid:RemoveEntity(npc: Instance)
	local cellKey = entityCells[npc]
	if cellKey and sharedGrid[cellKey] then
		local npcId = npc:GetAttribute("UUID") or npc.Name
		if npcId then
			sharedGrid[cellKey][npcId] = nil
		end
	end
	entityCells[npc] = nil
end

function SpatialGrid:UpdateEntities()
	for npc, oldCellKey in pairs(entityCells) do
		if npc.Parent then
			local position = GetEntityPosition(npc)
			if position then
				local newCellKey = GetCellKey(position)
				if newCellKey ~= oldCellKey then
					local npcId = npc:GetAttribute("UUID") or npc.Name
					if npcId then
						if sharedGrid[oldCellKey] then
							sharedGrid[oldCellKey][npcId] = nil
						end
						if not sharedGrid[newCellKey] then
							sharedGrid[newCellKey] = SharedTable.new()
						end
						sharedGrid[newCellKey][npcId] = true
					end
					entityCells[npc] = newCellKey
				end
			else
				self:RemoveEntity(npc)
			end
		else
			self:RemoveEntity(npc)
		end
	end
end

function SpatialGrid:QueryRadius(position: Vector3, radius: number)
	local results = {}
	
	local minX = math.floor((position.X - radius) / CELL_SIZE)
	local maxX = math.floor((position.X + radius) / CELL_SIZE)
	local minY = math.floor((position.Y - radius) / CELL_SIZE)
	local maxY = math.floor((position.Y + radius) / CELL_SIZE)
	local minZ = math.floor((position.Z - radius) / CELL_SIZE)
	local maxZ = math.floor((position.Z + radius) / CELL_SIZE)
	
	local radiusSq = radius * radius
	
	for cx = minX, maxX do
		for cy = minY, maxY do
			for cz = minZ, maxZ do
				local cellKey = string.format("%d,%d,%d", cx, cy, cz)
				local cell = sharedGrid[cellKey]
				
				if cell then
					for entityId, _ in pairs(cell) do
						local entity = CollectionService:GetTagged(entityId)[1]
						if entity then
							local entityPos = GetEntityPosition(entity)
							
							if entityPos then
								local distSq = (entityPos - position).Magnitude ^ 2
								if distSq <= radiusSq then
									table.insert(results, entity)
								end
							end
						end
					end
				end
			end
		end
	end
	
	return results
end

return SpatialGrid
