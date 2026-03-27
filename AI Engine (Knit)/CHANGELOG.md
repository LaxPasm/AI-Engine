# Changelog
All notable changes to the AI Engine (Knit) will be documented in this file.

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
