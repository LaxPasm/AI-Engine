# Server Worker — Parallel Behavior Processor

> **Source**: `ServerScriptService/AI Engine/Data/Worker.server.luau`

---

## Purpose

The Server Worker is a script that runs inside each server-side Actor. It processes AI behavior logic for all NPCs tagged with its name (e.g., `Worker1`, `Worker2`, etc.) using Roblox's parallel execution model.

---

## Threading Model

```
RunService.Heartbeat:ConnectParallel
    │
    ├── ASYNC PHASE (parallel-safe)
    │   └── For each tagged NPC: BehaviorModule:UpdateAsync(npc, dt)
    │       • Target selection, wander timers, SharedTable updates
    │       • No Instance property writes allowed
    │
    └── task.synchronize()
        └── SYNC PHASE (serial)
            └── For each tagged NPC: BehaviorModule:UpdateSync(npc, dt)
                • Pathfinding drive (HybridPathfollower:Update)
                • Movement state changes
                • Instance property writes
```

---

## Tick Rate

The worker runs at `WorkerHz` (default `19.5` Hz), with slight random jitter (±0.5 Hz) per worker to prevent synchronization between actors:

```lua
local INTERVAL = 1 / (targetHz + math.random(-0.5, 0.5))
```

> **Note**: As of V3, the worker uses `Heartbeat:ConnectParallel` without an explicit sleep — it runs every Heartbeat frame. The `INTERVAL` constant is defined but the current implementation fires every frame.

---

## Skip Tags

NPCs with any of these tags are skipped entirely:

| Tag | Meaning |
|-----|---------|
| `Stasis` | NPC is suspended (gameplay mechanic) |
| `CleanUp` | NPC is dying / being cleaned up |
| `Despawning` | NPC is actively being destroyed |

Additionally, NPCs with a non-nil `Status` attribute are skipped.

NPCs tagged `Despawning` are immediately destroyed during the sync phase — this is the "fast despawn path."

---

## BindToMessage: WipePathing

Each Actor listens for the `WipePathing` message (sent by WorkerManager or Registry during reassignment or death):

```lua
script:GetActor():BindToMessage("WipePathing", function(uuid: string)
    -- Find NPC by UUID tag
    -- Call BehaviorModule:WipePathfindingData(npc)
end)
```

This ensures pathfinding state is cleaned up before an NPC migrates to a new worker.

---

## Behavior Dispatch

The worker loads all behavior modules at startup:

```lua
for _, mod in Behaviors:GetChildren() do
    LoadedBehaviors[mod.Name] = require(mod)
end
```

Each NPC has a `Class` attribute (e.g., `"Civilian"`, `"BasicZombie"`) that maps to a behavior module. The worker calls:

```lua
LoadedBehaviors[class]:UpdateAsync(npc, dt)  -- in parallel
LoadedBehaviors[class]:UpdateSync(npc, dt)   -- after synchronize
```
