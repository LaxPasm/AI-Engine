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

## 3. NavMesh / Navigation Region Support

**Currently:** Pathfinding relies entirely on Roblox's built-in `PathfindingService`, with no way to define custom navigation regions, link meshes, or set per-area costs.

**Proposal:** An abstraction layer over `PathfindingService` that supports:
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

## 4. LOD / Quality Tiers for Server-Side Updates

**Currently:** All NPCs run at the same server tick rate (~19–20 Hz). The `Worker.luau` INTERVAL is per-actor, not per-NPC.

**Proposal:** NPC-level LOD tiers on the **server**:
- **Tier 0 (nearby):** Full-rate updates (20 Hz)
- **Tier 1 (mid-range):** Half-rate (10 Hz)
- **Tier 2 (far / culled):** Minimal (2–5 Hz) — only wander timer, no senses

Tier classification would reuse existing `Culled` / distance data that the client already calculates and writes back as attributes.

| Benefit | Detail |
|---|---|
| **Server CPU savings** | Far-away NPCs consume a fraction of the budget. |
| **Linear scaling** | Supports 200–500+ NPCs without proportional CPU cost. |
| **No visual impact** | Players never see far-away NPCs running at reduced fidelity. |

**Affected files:** `Worker.luau` (per-NPC skip logic), `AIService.luau` (tier classification), optional attribute feedback from `HybridClientController.luau`.
**Complexity:** ★★★☆☆

---

## 5. Debug / Inspector Toolkit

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

## 6. Hot-Reload / Live-Edit of Behavior Modules

**Currently:** `Worker.luau` loads all behavior modules once at startup via `require()`. Changing behavior code requires a full server restart.

**Proposal:** A `BehaviorReloader` that:
- Watches for a `ReloadBehaviors` BindableEvent
- Clears cached modules and re-requires behavior folders
- Messages all actors to refresh their `LoadedBehaviors` table

| Benefit | Detail |
|---|---|
| **Iteration speed** | Designers can tweak NPC behavior without restarting the server. |
| **Studio workflow** | Works with Roblox Studio's script hot-reloading. |

**Affected files:** `Worker.luau`, new `Modules/BehaviorReloader.luau`, small hook in `AIService.luau`.
**Complexity:** ★★☆☆☆

---

## 7. Formation / Group Movement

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
