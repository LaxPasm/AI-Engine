local AI_Directory = script.Parent.Parent
local Packages = AI_Directory:WaitForChild("Packages")
local Signal = require(Packages:WaitForChild("Signal"))

local AIEventBus = {}

-- Lifecycle
AIEventBus.NPCSpawned       = Signal.new() -- (npc: Instance, faction: string?)
AIEventBus.NPCDespawned     = Signal.new() -- (npc: Instance, reason: string)
AIEventBus.StasisChanged    = Signal.new() -- (npc: Instance, active: boolean)

-- Pathing
AIEventBus.PathFailed       = Signal.new() -- (npc: Instance, targetPos: Vector3, err: string)
AIEventBus.PathStarted      = Signal.new() -- (npc: Instance, targetPos: Vector3)

-- Workers
AIEventBus.WorkerReassigned = Signal.new() -- (npc: Instance, oldWorker: string, newWorker: string)

-- Factions
AIEventBus.FactionChanged   = Signal.new() -- (entity: Instance, newFaction: string, old: string?)

-- Health (Feature 3)
AIEventBus.NPCDamaged       = Signal.new() -- (npc: Instance, amount: number, source: Instance?, newHP: number)
AIEventBus.NPCHealed        = Signal.new() -- (npc: Instance, amount: number, source: Instance?, newHP: number)
AIEventBus.NPCDied          = Signal.new() -- (npc: Instance, reason: string?, killer: Instance?)

return AIEventBus
