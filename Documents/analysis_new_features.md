# AI Engine — Possible New Features

> **Scope:** Analysis of the AI Engine (Knit variant) as a representative sample.
> All three variants share near-identical architecture.

---

## 1. Behavior Tree / State Machine Framework

**Currently:** NPC behavior is hand-coded in `UpdateAsync`/`UpdateSync` using raw `if/elseif` state checks on attributes. There is no reusable abstraction for authoring complex AI logic.

**Feature:** A lightweight **Behavior Tree** (BT) or **Hierarchical State Machine** (HSM) framework embedded in the engine, with composite nodes (Sequence, Selector, Parallel) and leaf nodes (Conditions, Actions).

| Benefit | Detail |
|---|---|
| **Reusability** | Authors write small, testable nodes; complex behaviors emerge from composition. |
| **Readability** | Tree visualizations replace sprawling `if` chains. |
| **Extensibility** | New NPC types only need to define a tree config, not rewrite update loops. |
| **Debugging** | Each node can expose its status, making it trivial to see *why* an NPC chose a particular action. |

**Affected files:** New `Modules/BehaviorTree/` package + changes to [ExampleNPC/init.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Packages/Behavior/ExampleNPC/init.luau) to consume it.
**Complexity:** ★★★☆☆

---

## 2. Event / Signal Bus for NPC Lifecycle

**Currently:** Spawn/despawn notifications go through a single `AI_Spawned` RemoteEvent. There is no internal event system for lifecycle events like *stasis entered*, *worker reassigned*, *path failed*, or *faction changed* that other modules can subscribe to.

**Feature:** A centralized `AIEventBus` (using the already-available Signal library) that fires typed events:

```
AIEventBus.NPCSpawned(npc, faction)
AIEventBus.NPCDespawned(npc, reason)
AIEventBus.StasisChanged(npc, active)
AIEventBus.PathFailed(npc, targetPos, errorCode)
AIEventBus.WorkerReassigned(npc, oldWorker, newWorker)
```

| Benefit | Detail |
|---|---|
| **Decoupling** | Game systems (quests, scoring, analytics) react to AI events without touching core modules. |
| **Debugging** | A single listener can log every engine event for replay diagnostics. |
| **Extensibility** | Plugins/game hooks become trivial — just connect to the bus. |

**Affected files:** New `Modules/AIEventBus.luau` + minor hooks in [AIService.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/AIService.luau), [WorkerManager.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/WorkerManager.luau), [HybridPathfollower.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/HybridPathfollower.luau).
**Complexity:** ★★☆☆☆

---

## 3. Damage & Health System (Built-In)

**Currently:** [Templates.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Packages/Behavior/Rig/Templates.luau) defines `MaxHealth` and `ExampleNPC` sets a `Health` attribute, but there is **no built-in damage/heal/death pipeline**. Games must implement this entirely themselves.

**Feature:** A small `HealthModule` that:
- Manages HP, shields, invincibility frames, and death
- Integrates with `FactionModule` for friendly-fire prevention
- Fires events (`Damaged`, `Healed`, `Died`) via the event bus
- Automatically tags NPCs with `CleanUp` on death so client controllers already handle fade-out

| Benefit | Detail |
|---|---|
| **Drop-in combat** | Games get a working damage loop without writing boilerplate. |
| **Consistency** | Health logic stays inside the engine rather than scattered across behavior scripts. |
| **Faction-aware** | Friendly-fire rules come "for free." |

**Affected files:** New `Modules/HealthModule.luau`, minor touches in [ExampleNPC/init.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Packages/Behavior/ExampleNPC/init.luau) and [GlobalBehavior.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Packages/GlobalBehavior.luau).
**Complexity:** ★★☆☆☆

---

## 4. Spatial Query System (Grid / Octree)

**Currently:** `GlobalBehavior:AlertRegion` and `ReturnTargetsInRange` iterate **every tagged entity** with O(n) distance checks, hard-capped at 50 entities.

**Feature:** A spatial partition structure (flat grid for ground-based games, or an octree) that:
- Inserts/removes NPCs on spawn/despawn
- Provides `QueryRadius(pos, r)` and `QueryBox(min, max)` in O(log n) or amortised O(1)
- Works inside parallel Actor contexts (read-only queries on a SharedTable-backed structure)

| Benefit | Detail |
|---|---|
| **Performance** | Large NPC counts (200+) no longer cause O(n²) alert/targeting scans. |
| **Scalability** | Range-based queries become cheap enough to run every frame if needed. |
| **Reuse** | Any system (combat, quests, area triggers) can query nearby NPCs efficiently. |

**Affected files:** New `Modules/SpatialGrid.luau`, refactor `GlobalBehavior:AlertRegion` and `ReturnTargetsInRange`.
**Complexity:** ★★★☆☆

---

## 5. NavMesh / Navigation Region Support

**Currently:** Pathfinding relies entirely on Roblox's built-in `PathfindingService`, with no way to define custom navigation regions, link meshes, or set per-area costs.

**Feature:** An abstraction layer over `PathfindingService` that supports:
- **Navigation Regions** — tagged areas with custom costs (e.g., water = 3×, road = 0.5×)
- **Off-mesh Links** — teleporters, ladders, ziplines that `PathfindingService` doesn't know about
- **Path modifiers** per behavior — some NPCs avoid roads, others stick to them

| Benefit | Detail |
|---|---|
| **Smarter pathing** | NPCs route realistically instead of always taking the shortest geometric path. |
| **Game-specific navigation** | Supports doors, elevators, portals without hacks. |
| **Per-NPC customization** | Different NPC types can have different movement semantics. |

**Affected files:** New `Modules/NavigationModule.luau`, changes to `HybridPathfollower.luau:MoveTo()`, integration with `ExampleNPC` templates.
**Complexity:** ★★★★☆

---

## 6. LOD / Quality Tiers for Server-Side Updates

**Currently:** All NPCs run at the same server tick rate (~19–20 Hz). The [Worker.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Data/Worker.luau) INTERVAL is per-actor, not per-NPC.

**Feature:** NPC-level LOD tiers on the **server**:
- **Tier 0 (nearby):** Full-rate updates (20 Hz)
- **Tier 1 (mid-range):** Half-rate (10 Hz)
- **Tier 2 (far / culled):** Minimal (2–5 Hz) — only wander timer, no senses

Tier classification would reuse existing `Culled` / distance data that the client already calculates and writes back as attributes.

| Benefit | Detail |
|---|---|
| **Server CPU savings** | Far-away NPCs consume a fraction of the budget. |
| **Linear scaling** | Supports 200–500+ NPCs without proportional CPU cost. |
| **No visual impact** | Players never see far-away NPCs running at reduced fidelity. |

**Affected files:** [Worker.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Data/Worker.luau) (per-NPC skip logic), [AIService.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/AIService.luau) (tier classification), optional attribute feedback from [HybridClientController.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Client/HybridClientController.luau).
**Complexity:** ★★★☆☆

---

## 7. Debug / Inspector Toolkit

**Currently:** Debug support is limited to `debug.profilebegin/end` tags and a basic culling-debug overlay on the client. There is no way to inspect an NPC's state, current path, faction, or behavior tree node at runtime.

**Feature:** A comprehensive debug toolkit:
- **Server:** `/ai inspect <serial>` chat command showing all SharedTable data, faction, worker, and path state
- **Client:** An Iris/ImGui debug panel (Iris is already in Packages) with tabs for:
  - NPC list with filters (faction, state, type)
  - Selected NPC detail view (stats, path waypoints, current BT node)
  - Performance dashboard (worker load, culling stats)

| Benefit | Detail |
|---|---|
| **Faster iteration** | Developers see NPC state instantly instead of sprinkling `print()` calls. |
| **Production-safe** | Hidden behind a debug flag; zero cost when disabled. |
| **Built-in** | Ships with the engine rather than requiring each game to build its own tooling. |

**Affected files:** New `Client/DebugPanel/` folder, minor hooks into [AIService.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/AIService.luau), [WorkerManager.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/WorkerManager.luau), [FactionModule.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/FactionModule.luau).
**Complexity:** ★★★☆☆

---

## 8. Hot-Reload / Live-Edit of Behavior Modules

**Currently:** [Worker.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Data/Worker.luau) loads all behavior modules once at startup via `require()`. Changing behavior code requires a full server restart.

**Feature:** A `BehaviorReloader` that:
- Watches for a `ReloadBehaviors` BindableEvent
- Clears cached modules and re-requires behavior folders
- Messages all actors to refresh their `LoadedBehaviors` table

| Benefit | Detail |
|---|---|
| **Iteration speed** | Designers can tweak NPC behavior without restarting the server. |
| **Studio workflow** | Works with Roblox Studio's script hot-reloading. |

**Affected files:** [Worker.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Data/Worker.luau), new `Modules/BehaviorReloader.luau`, small hook in [AIService.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Modules/AIService.luau).
**Complexity:** ★★☆☆☆

---

## 9. Formation / Group Movement

**Currently:** NPCs move independently. There is no concept of coordinated movement or formations.

**Feature:** A `FormationModule` that:
- Defines formation templates (line, wedge, circle, custom)
- Assigns slots to NPCs within a group
- Computes per-NPC target offsets relative to a group leader
- Integrates with `HybridPathfollower` — only the leader pathfinds; followers offset

| Benefit | Detail |
|---|---|
| **Realistic groups** | Patrols, squads, and crowds move cohesively. |
| **Path savings** | N-1 followers skip expensive `ComputeAsync` calls. |
| **Emergent visuals** | Coordinated movement looks dramatically more polished. |

**Affected files:** New `Modules/FormationModule.luau`, integration point in behavior `UpdateSync`.
**Complexity:** ★★★★☆

---

## 10. Configuration Layer (Settings Module)

**Currently:** Tuning constants are scattered across files as hard-coded locals:
- `WorkerManager.Settings` (MaxWorkers, MaxAI)
- `HybridPathfollower` (WAYPOINT_REACHED_THRESHOLD, GROUNDCAST_INTERVAL, agent params)
- `HybridClientController` (CULL_DISTANCE, BATCH sizes, THROTTLE values)
- [Worker.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/AI%20Engine/AI%20Engine%20%28Knit%29/Data/Worker.luau) (INTERVAL, SKIP_TAGS)

**Feature:** A single `AIConfig` module that:
- Centralizes all engine constants in one table
- Allows games to override defaults at boot via `AIConfig:Set("MaxWorkers", 20)`
- Supports per-NPC-type overrides (e.g., boss NPCs use different agent radius)

| Benefit | Detail |
|---|---|
| **Discoverability** | All tuning knobs in one place; no hunting through multiple files. |
| **Game-level control** | Games customize the engine without forking source files. |
| **Experimentation** | Changing a constant is a one-liner, not a multi-file edit. |

**Affected files:** New `Modules/AIConfig.luau`, refactor constant references in all existing modules.
**Complexity:** ★★☆☆☆

---

## Feature Priority Matrix

| Priority | Feature | Impact | Effort |
|:---:|---|:---:|:---:|
| 🔴 | Configuration Layer | High | Low |
| 🔴 | Event / Signal Bus | High | Low |
| 🔴 | Damage & Health System | High | Low |
| 🟡 | Spatial Query System | High | Medium |
| 🟡 | LOD Server Tiers | High | Medium |
| 🟡 | Behavior Tree Framework | Medium | Medium |
| 🟡 | Debug / Inspector Toolkit | Medium | Medium |
| 🟢 | Hot-Reload Behaviors | Medium | Low |
| 🟢 | Formation / Group Movement | Medium | High |
| 🟢 | NavMesh Support | Medium | High |

> 🔴 = Quick wins with high ROI — do these first.
> 🟡 = Strategic investments — schedule for next sprint.
> 🟢 = Nice-to-have — implement when gameplay demands it.
