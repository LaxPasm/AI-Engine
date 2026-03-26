# 12 - AIEventBus

> **Source**: `ServerScriptService/AI Engine/Modules/AIEventBus.luau`

AIEventBus is the central signal hub on the server. Most AI systems, such as `AIService`, `Registry`, `FactionModule`, and `HealthModule`, communicate through this module rather than requiring each other directly.

### Signals

| Signal | Parameters | Purpose |
| :--- | :--- | :--- |
| `NPCSpawned` | `npc: Instance, faction: string?` | Fired when a new NPC is spawned. |
| `NPCDespawned` | `npc: Instance, reason: string` | Fired when an NPC is removed from the world. |
| `StasisChanged` | `npc: Instance, active: boolean` | Fired when an NPC's stasis state changes. |
| `PathFailed` | `npc: Instance, targetPos: Vector3, err: string` | Fired when an NPC fails to compute a path. |
| `PathStarted` | `npc: Instance, targetPos: Vector3` | Fired when an NPC begins following a path. |
| `WorkerReassigned` | `npc: Instance, oldWorker: string, newWorker: string` | Fired during load rebalancing between worker actors. |
| `FactionChanged` | `entity: Instance, newFaction: string, old: string?` | Fired when an entity's faction is updated. |
| `NPCDamaged` | `npc: Instance, amount: number, source: Instance?, newHP: number` | Fired when an NPC takes damage. |
| `NPCHealed` | `npc: Instance, amount: number, source: Instance?, newHP: number` | Fired when an NPC is healed. |
| `NPCDied` | `npc: Instance, reason: string?, killer: Instance?` | Fired when an NPC's health reaches zero. |

### Usage Example

```lua
local AIEventBus = require(AI_Engine.Modules.AIEventBus)

AIEventBus.NPCDied:Connect(function(npc, reason)
	print(npc.Name .. " has died because of: " .. reason)
end)
```
