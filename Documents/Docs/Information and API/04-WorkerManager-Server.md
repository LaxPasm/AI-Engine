# WorkerManager (Server) — Actor Pool

> **Source**: `ServerScriptService/AI Engine/Modules/WorkerManager.luau`

---

## Purpose

The WorkerManager maintains a pool of parallel Actor threads for processing NPC AI behavior on the server. It handles spawning, destroying, and load-rebalancing workers dynamically based on the current NPC population.

---

## API

```lua
WorkerManager:StartActor(distributeLoad: boolean) -> Actor?
WorkerManager:RemoveActor(actor: Actor)
WorkerManager:AssignWorker(npc: Model)
WorkerManager:DistributeLoad()
```

---

## Worker Lifecycle

### Starting an Actor
1. Check if at capacity (`MaxWorkers` = 6)
2. Reclaim a free slot ID (from `freeWorkerSlots`) or allocate next sequential ID
3. Create a new `Actor` instance named `WorkerN`
4. Clone the `Worker.server.luau` template into the Actor
5. Enable the script → worker boots in a parallel thread
6. Optionally trigger `DistributeLoad()` to spread NPCs to the new worker

### Removing an Actor
1. Verify no orphaning (at least one other worker must exist if NPCs are assigned)
2. Clear tracking data
3. Reclaim the slot ID for reuse
4. Destroy the Actor instance
5. Trigger `DistributeLoad()` to reassign orphaned NPCs

---

## Assignment Strategy

```mermaid
flowchart TD
    A["AssignWorker(npc)"] --> B{"NPC has 'AI' tag?"}
    B -- No --> Z["Return"]
    B -- Yes --> C{"Any workers running?"}
    C -- No --> D["StartActor(false) — create first worker"]
    C -- Yes --> E["Iterate all Actors"]
    E --> F["Count CollectionService tags per worker"]
    F --> G["Pick worker with LEAST load"]
    G --> H{"Already validly assigned?"}
    H -- Yes --> I["Return — idempotent"]
    H -- No --> J["Send 'WipePathing' to old worker"]
    J --> K["Remove old worker tags"]
    K --> L["Add new worker tag + set 'Worker' attribute"]
    L --> M["Fire AIEventBus.WorkerReassigned"]
```

## Load Distribution

`DistributeLoad()` redistributes all NPCs evenly:

1. Survey all `AI`-tagged NPCs
2. Separate into "correctly assigned" vs "unassigned" 
3. For each unassigned NPC, find the least-loaded worker
4. Clear old tags, apply new tag
5. Update `Worker` attribute

This runs:
- When a new Actor starts (if `distributeLoad` = true)
- When an Actor is removed (orphan recovery)
- When AIService detects imbalanced loads (every 5s)
