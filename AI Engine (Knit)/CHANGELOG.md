# Changelog
All notable changes to the AI Engine (Knit) will be documented in this file.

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
