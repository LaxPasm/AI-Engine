# Changelog
All notable changes to the AI Engine (Non-Knit) will be documented in this file.

## [3.3.2] - 2026-03-30
### Added
- **Global boid melee spacing system:** Added `Modules/BoidLib.luau` and dedicated `Data/BoidWorker.luau` Actor compute loop for shared melee formation goals.
- **Boid combat config extensions:** Added optional boid tuning fields on `CombatTraitConfig` (`boidApproachRadius`, `boidMinSeparation`, `boidSeparationWeight`).

### Changed
- **Combat integration:** `CombatTraitResolver` now registers melee NPCs with boid state during combat evaluation, unregisters on disengage paths, and refreshes boid spacing config when targets change.
- **Melee positioning:** `MeleeTrait.ComputeGoalPosition` now consumes boid goal output when present and falls back to target position otherwise.
- **Lifecycle cleanup:** `Registry:DespawnAI` now unregisters boid state by NPC UUID to prevent stale registry entries.
- **Worker orchestration:** `AIService` now spawns one `BoidWorker` Actor and excludes it from regular NPC worker rebalance/drain logic.

### Documentation
- Added `Documents/Deployment - Boid Combat v3.3.2.md` and linked it from `Documents/Deployment - AI Engine.md`.

## [3.3.1] - 2026-03-28
### Added
- **TargetPolicies:** Optional `CombatTraitConfig.targetPolicy` and `targetCandidateLimit` for combat target acquisition.
- **`TargetPolicy` module** (`Packages/Combat/TargetPolicy.luau`) with built-in policy ids: `Default`, `EngineDefault`, `Nearest`, `HighestCurrentHealth`, `LowestCurrentHealth`, `Furthest`.
- Optional **`PickTarget(npc, candidates, cfg)`** on combat trait modules; resolver uses it before `TargetPolicy.Select` when non-nil.

### Changed
- **`GlobalBehavior:ReturnTargetsInRange`:** Fifth parameter is now optional **`maxCandidates`** (default **3**), capping how many sorted hostiles are returned. Replaces the previous unused placeholder argument.
- **`CombatTraitResolver`:** Builds candidate pool with `targetCandidateLimit`, applies `PickTarget` / `TargetPolicy.Select`, and re-validates **`FactionModule:IsHostile`** on the chosen target.

### Documentation
- New **`Documents/Deployment - TargetPolicies v3.3.1.md`**; cross-links from Combat Traits and AI Engine deployment guides; **`07-GlobalBehavior.md`** API updated.

## [3.3.0] - 2026-03-28
### Added
- **Combat Traits System:** Traits now drive NPC combat behavior including target acquisition, positioning strategy, and attack execution via the new `CombatTraitResolver` dispatcher.
- **Unified CombatTraitConfig:** Replaced separate `MeleeConfig`/`RangedConfig` types with a single `CombatTraitConfig` that includes engagement parameters (`detectionRange`, `preferredRange`, `minimumRange`, `disengageRange`).
- **Trait Positioning (ComputeGoalPosition):** Each combat trait now computes where the NPC should stand relative to its target, enabling distinct movement behaviors per archetype.
- **SpearmanTrait:** New standoff melee trait that maintains preferred distance and retreats from close quarters combat.
- **Automatic Target Acquisition:** NPCs with registered combat configs now scan for hostile targets via `SpatialGrid` and `FactionModule` during the async phase.
- **Disengage Logic:** NPCs automatically drop targets that move beyond `disengageRange` or die.

### Changed
- `MeleeTrait` and `RangedTrait` updated to use unified `CombatTraitConfig` (`attackRange` replaces `range`).
- `GetMelee`/`GetRanged` in `CombatConfig` are now deprecated wrappers forwarding to the new `GetCombat` API.
- Rig behavior `UpdateAsync`/`UpdateSync` now call `CombatTraitResolver` for combat evaluation and resolution.
- Rig `Templates.luau` expanded with `PendingCombatTarget`, `PendingCombatAction`, and `ShouldDisengage` fields.

## [3.2.0] - 2026-03-27
### Changed
- Added a worker draining state on server workers so draining actors stop accepting new NPC assignments and only process remaining NPCs.
- Server scale-down now drains excess workers and removes each actor only after its assigned NPC count reaches zero.
- Disabled automatic server-side NPC rebalance transfers during regular operation; redistribution is now emergency-only.
- Added `NPCsPerWorker = 8` to `AIConfig` and switched worker target calculations to this explicit value.
- Applied mirrored draining/no-transfer behavior to rendering workers with `NPCsPerClientWorker = 8`.
- Reworked rendering-worker watchdog assignment to avoid hardcoded worker tags and reduce reassignment churn during drains.

## [3.1.0] - 2026-03-26
### Added
- **Registry System:** Implemented a centralized `Registry.luau` module for managing NPC spawning, damage, and death logic, providing a more robust entity lifecycle.
- **Improved Hybrid Pathfollowing:** Enhanced the `HybridPathfollower.luau` with better waypoint transition logic and server-side tween optimizations for smoother movement.
- **Performance Metrics Tracking:** Integrated `SharedTable`-based performance stats reporting into both server and client workers for real-time monitoring of AI simulation and rendering loads.
- **Rendering Worker Stability:** Applied transition grace period logic and backface culling interval refinements to `ClientWorker.client.luau` to eliminate visual flickering in high-density scenes.

## [3.0.0] - 2026-03-24
### Added
- **V3 Client Multithreading:** Completely refactored the client-side rendering pipeline to use Parallel Luau Actors.
- **ClientWorkerManager:** New orchestration layer for distributing NPC workloads across multiple CPU threads.
- **Parallel Animation & Math:** NPC movement prediction, animation state selection, and distance-based culling calculation now run in background threads.
- **Load Balancing:** NPCs are automatically assigned to the least-loaded ClientWorker Actor to ensure optimal core utilization.
- Added `MaxClientWorkers` configuration setting to `AIConfig`.

## [1.1.0] - 2026-03-24
### Added
- Implemented **First-Come-First-Serve (FCFS)** FPS budgeting for NPCs to prevent high-density performance spikes.
- **Dynamic Scaling:** Budget thresholds now automatically scale based on the user's Roblox graphics quality settings to optimize low-end devices.
- Refactored `AIConfig` to use `ProxyTable` for reactive configuration management.
- Added O(1) "swap-on-death" priority promotion in the visible NPC registry.
- Performance: Significantly reduced CPU usage for NPCs near the camera in large groups.

## [1.0.0] - 2026-03-23
### Added
- Initial release of the AI Engine Knit variant.
- Spatial Query System (Grid/Octree) for efficient entity targeting and alerting.
- Dynamic FPS throttling for NPC movement and animations.
- Hybrid pathfinding and rigid model support.
- Parallel Actor context support for multi-threaded performance.
- Knit Adapter for seamless integration with the Knit framework.
