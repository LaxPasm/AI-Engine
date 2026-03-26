# AI Engine V3 — Architecture Overview

> **Version**: 3.0 — Multithreaded Hybrid Rendering  
> **Last Updated**: March 2026

---

## What is the AI Engine?

The AI Engine is a full-stack NPC management framework for Roblox. It handles the complete lifecycle of AI-driven non-player characters — from spawning and pathfinding on the server, to efficient multithreaded rendering and animation on the client.

The engine is designed around two core principles:

1. **Hybrid Rendering** — NPCs exist on the server as lightweight invisible "ghost parts" that handle logic and pathfinding, while fully-detailed visual rigs are rendered exclusively on each client.
2. **Parallel Execution** — Both server behavior logic and client rendering are distributed across multiple Actor threads, preventing any single thread from becoming a bottleneck.

---

## High-Level Architecture

```mermaid
flowchart TB
    subgraph Server ["🖥️ Server"]
        AIService["AIService\n(Lifecycle Manager)"]
        Registry["Registry\n(Spawn/Despawn)"]
        WM["WorkerManager\n(Actor Pool)"]
        SW["Server Workers ×6\n(Behavior + Pathing)"]
        HP["HybridPathfollower\n(Tween+ Movement)"]
        SG["SpatialGrid\n(Proximity Queries)"]
        FM["FactionModule\n(Relationships)"]
        HM["HealthModule\n(Damage System)"]
        EB["AIEventBus\n(Signal Hub)"]
        
        AIService --> Registry
        AIService --> WM
        WM --> SW
        SW --> HP
        SW --> SG
        SW --> FM
        SW --> HM
        SW --> EB
    end
    
    subgraph Client ["💻 Client"]
        HCC["HybridClientController\n(Bootstrap)"]
        CWM["ClientWorkerManager\n(Actor Pool)"]
        CW["ClientWorkers ×4\n(Render + Cull + Animate)"]
        AIC["AIController\n(Legacy Animations)"]
        CRH["CivilianRigHooks\n(Game-Specific)"]
        
        HCC --> CWM
        CWM --> CW
        HCC --> AIC
        HCC --> CRH
    end
    
    subgraph Shared ["📦 Shared"]
        CFG["AIConfig\n(ProxyTable Settings)"]
    end
    
    Server --> |"Ghost Parts in AI_Workspace"| Client
    Shared --> Server
    Shared --> Client
```

---

## Module Index

| # | Document | Covers |
|---|----------|--------|
| 01 | [AIConfig](01-AIConfig.md) | Centralized configuration system with ProxyTable reactive settings |
| 02 | [AIService](02-AIService.md) | Top-level lifecycle API — spawn, despawn, stasis, worker scaling |
| 03 | [Registry](03-Registry.md) | NPC creation factory, health delegation, behavior loading |
| 04 | [Server WorkerManager](04-WorkerManager-Server.md) | Server-side Actor pool, load balancing, auto-scaling |
| 05 | [Server Worker](05-Worker-Server.md) | Parallel heartbeat loop, async/sync phases, behavior dispatch |
| 06 | [HybridPathfollower](06-HybridPathfollower.md) | Tween+-based ghost movement, pathfinding queue, ground snapping |
| 07 | [GlobalBehavior](07-GlobalBehavior.md) | Shared NPC utilities — targeting, FOV, LOS, faction-aware damage |
| 08 | [Behavior System](08-Behaviors.md) | Per-type NPC logic (Civilian, Zombie, etc.) — spawn, update, despawn |
| 09 | [FactionModule](09-FactionModule.md) | Faction registration, symmetric relationships, hostility checks |
| 10 | [HealthModule](10-HealthModule.md) | Damage, healing, kill, invincibility — attribute-based HP system |
| 11 | [SpatialGrid](11-SpatialGrid.md) | Spatial hashing for O(1) proximity queries |
| 12 | [AIEventBus](12-AIEventBus.md) | Centralized signal hub for cross-module communication |
| 13 | [HybridClientController](13-HybridClientController.md) | Client bootstrap, folder creation, watchdog, stats aggregation |
| 14 | [ClientWorkerManager](14-ClientWorkerManager.md) | Client-side Actor pool, load-balanced NPC assignment |
| 15 | [ClientWorker](15-ClientWorker.md) | The core rendering loop — culling, backface, frame skip, sync phase |
| 16 | [KnitAdapter](16-KnitAdapter.md) | Knit framework integration bridge |
| 17 | [Client Rendering Pipeline](17-Rendering-Pipeline.md) | End-to-end visual flowchart with all optimization stages |

---

## Key Concepts

### Ghost Part Pattern
Every hybrid NPC is represented on the server as a single invisible `Part` (the "ghost"). This ghost handles:
- Server-side pathfinding and AI logic
- Attribute storage (Health, WalkSpeed, Faction, etc.)
- Position synchronization via Roblox replication

The client independently clones a visual rig from `ReplicatedStorage/Characters/`, attaches animations, and parents it to `Workspace/Client_Rigs` only when the ghost is visible.

### Dual Worker Architecture
```
Server Workers (×6)  →  AI Behavior + Pathfinding  →  Heartbeat:ConnectParallel
Client Workers (×4)  →  Culling + Animation + CFrame →  RenderStepped:ConnectParallel
```

Both pools use **CollectionService tags** as their assignment mechanism. An NPC tagged with `Worker3` will be processed by the Actor named `Worker3`.

### Threading Model
```
RenderStepped → ConnectParallel
    ├─ ASYNC PHASE (parallel-safe reads)
    │   ├─ Group Culling
    │   ├─ Batch Culling
    │   ├─ Pending Uncull Drip
    │   ├─ Backface Skip
    │   ├─ Frame Skip + FPS Budget
    │   └─ CFrame Prediction (math-only)
    │
    └─ task.synchronize() → SYNC PHASE (serial writes)
        ├─ Rig Parenting (staging ↔ workspace)
        ├─ PivotTo (CFrame application)
        └─ Animation Track play/stop/adjust
```

---

## File System Layout

```
ServerScriptService/
└── AI Engine/
    ├── KnitAdapter.luau          (Knit bridge)
    ├── Actors/                   (runtime — populated by WorkerManager)
    ├── Characters/               (rig models: Civilian, BasicZombie, Baseballer)
    ├── Data/
    │   └── Worker.server.luau    (server worker template)
    ├── Modules/
    │   ├── AIService.luau
    │   ├── AIEventBus.luau
    │   ├── FactionModule.luau
    │   ├── HealthModule.luau
    │   ├── HybridPathfollower.luau
    │   ├── Registry.luau
    │   ├── SimplePath.luau
    │   ├── SpatialGrid.luau
    │   └── WorkerManager.luau
    └── Packages/
        ├── GlobalBehavior.luau
        └── Behavior/
            ├── Civilian/
            ├── BasicZombie/
            ├── Baseballer/
            └── ExampleNPC/

StarterPlayer/StarterPlayerScripts/Controllers/AIController/
    ├── AIController.luau              (legacy non-hybrid animations)
    ├── BuildingController.luau        (building interactions)
    ├── CivilianRigHooksController.luau(game-specific hooks)
    ├── ClientWorker.client.luau       (rendering worker template)
    ├── ClientWorkerManager.luau       (client Actor pool)
    └── HybridClientController.luau    (client bootstrap)

ReplicatedStorage/
    └── AIConfig.luau                  (shared configuration)
```
