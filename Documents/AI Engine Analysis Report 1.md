# AI Engine — Feature Recommendations (Report 1)

> These features have been identified through codebase analysis as valuable improvements to the AI Engine.
> The following items were NOT prioritized for immediate implementation in the current sprint.
> See the Implementation Plan document for the 3 features that ARE being implemented.

---

## 1. Behavior Tree / State Machine Framework

**Currently:** NPC behavior is hand-coded in `UpdateAsync`/`UpdateSync` using raw `if/elseif` state checks on attributes. There is no reusable abstraction for authoring complex AI logic.

**Proposal:** A lightweight **Behavior Tree** (BT) or **Hierarchical State Machine** (HSM) framework embedded in the engine, with composite nodes (Sequence, Selector, Parallel) and leaf nodes (Conditions, Actions).

| Benefit | Detail |
|---|---|
| **Reusability** | Authors write small, testable nodes; complex behaviors emerge from composition. |
| **Readability** | Tree visualizations replace sprawling `if` chains. |
| **Extensibility** | New NPC types only need to define a tree config, not rewrite update loops. |
| **Debugging** | Each node can expose its status, making it trivial to see *why* an NPC chose a particular action. |

**Affected files:** New `Modules/BehaviorTree/` package + changes to `ExampleNPC/init.luau` to consume it.
**Complexity:** ★★★☆☆

---

## 2. Spatial Query System (Grid / Octree)

**Currently:** `GlobalBehavior:AlertRegion` and `ReturnTargetsInRange` iterate **every tagged entity** with O(n) distance checks, hard-capped at 50 entities.

**Proposal:** A spatial partition structure (flat grid for ground-based games, or an octree) that:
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

## . Debug / Inspector Toolkit

**Currently:** Debug support is limited to `debug.profilebegin/end` tags and a basic culling-debug overlay on the client. There is no way to inspect an NPC's state, current path, faction, or behavior tree node at runtime.

**Proposal:** A comprehensive debug toolkit:
- **Server:** `/ai inspect <serial>` chat command showing all SharedTable data, faction, worker, and path state
- **Client:** An Iris/ImGui debug panel (Iris is already in Packages) with tabs for:
  - NPC list with filters (faction, state, type)
  - Selected NPC detail view (stats, path waypoints, current behavior state)
  - Performance dashboard (worker load, culling stats)

| Benefit | Detail |
|---|---|
| **Faster iteration** | Developers see NPC state instantly instead of sprinkling `print()` calls. |
| **Production-safe** | Hidden behind a debug flag; zero cost when disabled. |
| **Built-in** | Ships with the engine rather than requiring each game to build its own tooling. |

**Affected files:** New `Client/DebugPanel/` folder, minor hooks into `AIService.luau`, `WorkerManager.luau`, `FactionModule.luau`.
**Complexity:** ★★★☆☆

---

## 4. Formation / Group Movement

**Currently:** NPCs move independently. There is no concept of coordinated movement or formations.

**Proposal:** A `FormationModule` that:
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

*Analysis performed: March 2026*
*For the 3 features being implemented immediately (Configuration Layer, Event Bus, Health System), see the Implementation Plan.*
