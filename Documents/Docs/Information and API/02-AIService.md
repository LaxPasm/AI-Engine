# AIService — Lifecycle Manager

> **Source**: `ServerScriptService/AI Engine/Modules/AIService.luau`  
> **Accessed via**: `KnitAdapter.luau` (wraps as Knit service)

---

## Purpose

AIService is the top-level server-side API for managing NPC lifecycles. It is the single entry point that game systems (CivilianService, ZombieService, etc.) use to spawn, despawn, and control NPCs.

---

## API

```lua
AIService:SpawnAI(Character: Model, Position: Vector3, TruePosition: boolean, Args: {}) -> Model?
AIService:DespawnAI(Character: Model)
AIService:StasisAI(Character: Model, StasisActive: boolean, HardStasis: boolean)
AIService:NotifySpawn(Character: Model)  -- Internal: fires RemoteEvent to all clients
```

---

## Init Phase

When `AIService:Init()` is called (via KnitAdapter):

1. **Creates `AI_Spawned` RemoteEvent** in ReplicatedStorage — used to notify clients about new NPC spawns
2. **Replicates character rig models** from `ServerScriptService/AI Engine/Characters/` → `ReplicatedStorage/Characters/` so client workers can clone them
3. **Initializes SharedTables** per character type for inter-worker state sharing
4. **Initializes SpatialGrid** for server-side proximity queries

---

## Start Phase — The Heartbeat Loop

AIService's heartbeat runs three periodic systems:

### 1. InUse Timer Cleanup (Secondary Interval — 1.5s)
Objects tagged `InUse` are tracked with randomized expiry timers (15–30s). When expired, the tag is removed, freeing the resource for re-use.

### 2. Worker Auto-Scaling (Rebalance Interval — 5s)
```mermaid
flowchart TD
    A["Count total AI Pool size"] --> B{"Any NPCs alive?"}
    B -- No --> C["Remove ALL workers"]
    B -- Yes --> D["RequiredWorkers = ceil(totalNPCs / AIPerActor)"]
    D --> E{"Active < Required and Required ≤ MaxWorkers?"}
    E -- Yes --> F["Spawn additional workers"]
    E -- No --> G{"Active > Required?"}
    G -- Yes --> H["Remove excess workers"]
    G -- No --> I["Check load balance"]
    I --> J{"MaxLoad - MinLoad > Threshold (5)?"}
    J -- Yes --> K["WorkerManager:DistributeLoad()"]
```

### 3. Load Rebalancing
Compares the max and min NPC counts across active workers. If the imbalance exceeds `RebalanceThreshold` (default: 5), triggers full redistribution.

---

## Spawn Flow

```mermaid
sequenceDiagram
    GameService->>AIService: SpawnAI(Character, Position, TruePosition, Args)
    AIService->>Registry: SpawnAI(Character, Position, TruePosition, Args)
    Registry->>Behavior: :Spawn(Character, Position, TruePosition, Args)
    Behavior-->>Registry: NPC instance (Model or Part)
    Registry-->>AIService: NPC instance
    AIService->>FactionModule: SetEntityFaction(npc, faction)
    AIService->>AIEventBus: NPCSpawned:Fire(npc, faction)
    AIService->>Clients: RemoteEvent("AI_Spawned"):FireAllClients(npc)
```
