# Changelog
All notable changes to the AI Engine (Standalone) will be documented in this file.

## [3.0.0] - 2026-03-24
### Added
- **V3 Client Multithreading:** Completely refactored the client-side rendering pipeline to use Parallel Luau Actors.
- **ClientWorkerManager:** New orchestration layer for distributing NPC workloads across multiple CPU threads.
- **Parallel Animation & Math:** NPC movement prediction, animation state selection, and distance-based culling calculation now run in background threads.
- **Load Balancing:** NPCs are automatically assigned to the least-loaded ClientWorker Actor to ensure optimal core utilization.
- Added `MaxClientWorkers` configuration setting to `AIConfig`.

## [1.1.0] - 2026-03-24
### Added
- Implemented **First-Come-First-Serve (FCFS)** FPS budgeting for NPCs.
- Dynamic Scaling based on Roblox graphics quality.
- Refactored `AIConfig` to use `ProxyTable`.

## [1.0.0] - 2026-03-23
### Added
- Initial standalone extraction of the AI Engine.
- Clean-slate organization for game-agnostic integration.
- Spatial Query System (Grid/Octree) with radius and box query support.
- Parallel Actor context for distributed update loops.
- Hybrid pathfollower for mixed rigid/humanoid rigs.
- KnitAdapter and Bootstrap server scripts included for multiple entry points.
- Optimized target selection and visibility culling.
