# Changelog
All notable changes to the AI Engine (Non-Knit) will be documented in this file.

## [1.1.0] - 2026-03-24
### Added
- Implemented **First-Come-First-Serve (FCFS)** FPS budgeting for NPCs to prevent high-density performance spikes.
- Refactored `AIConfig` to use `ProxyTable` for reactive configuration management.
- Added O(1) "swap-on-death" priority promotion in the visible NPC registry.
- Performance: Significantly reduced CPU usage for NPCs near the camera in large groups.

## [1.0.0] - 2026-03-23
### Added
- Initial release of the AI Engine Non-Knit variant.
- Spatial Query System (Grid/Octree) for efficient entity targeting and alerting.
- Dynamic FPS throttling for NPC movement and animations.
- Hybrid pathfinding and rigid model support.
- Parallel Actor context support for multi-threaded performance.
- Standalone bootstrap script for easy integration without framework dependencies.
