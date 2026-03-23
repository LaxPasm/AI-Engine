# Deployment Guide: Graphics & Frame Skipping Update

This document outlines the changes introduced in the March 2026 Graphics Rework and how to properly migrate an existing, outdated version of the AI Engine to use the new decoupled culling and continuous frame skipping system.

## 📌 Change Overview

1.  **Decoupled Multipliers**: Culling range and Frame Skip range now have their own independent multipliers (`CullRangeMultiplier` and `FrameSkipRangeMultiplier`).
2.  **Continuous Frame Skipping**: Removed the "Staged/Bucket" (Near, Mid, Far) update system. Frame skipping now scales linearly with distance.
3.  **Graphics Base Multiplier**: Introduced `GraphicsBaseMultiplier` to scale the internal quality calculations globally.
4.  **Consolidated Registries**: Rigs are no longer split into multiple "throttle buckets," simplifying visibility management.

## 🚀 Migration Steps

### 1. Update `AIConfig.luau`
Compare your existing `AIConfig.luau` with the new version. You **must** remove the following legacy settings:
*   `ThrottleDistNear`
*   `ThrottleDistMid`

And add these new configuration parameters:
```lua
-- Client Update Throttling & Graphics
GraphicsBaseMultiplier   = 1.0,  -- Base multiplier applied to all graphics distance calculations
CullRangeMultiplier      = 1.0,  -- Multiplier specifically for culling distances
FrameSkipRangeMultiplier = 1.0,  -- Multiplier specifically for frame skip distances
FrameSkipBaseDistance    = 50,   -- Distance in studs at which max FPS (30) is maintained
FrameSkipMinFPS          = 5,    -- The minimum FPS cap at maximum distance
```

### 2. Update `HybridClientController.luau`
The `HybridClientController` has undergone significant logic changes in the `RenderStepped` loop. 

**Manual Checkpoints if Copy-Pasting:**
*   **Registries**: Ensure `local Registries = { Near = {}, Mid = {}, Far = {} }` is replaced with `local VisibleRigs = {}`.
*   **Update animations**: Ensure `UpdateAnimations` is called inside the `TimeSinceLastUpdate` check to prevent animation updates from running faster than the movement throttle.
*   **Throttling Logic**: Verify the `actualDist` and `targetFPS` calculation is present in the visible update phase.

### 3. Verification
After replacing the files:
1.  Open the Studio **Output** and **MicroProfiler**.
2.  Set the `NPC_Cull_Debug` attribute on `Workspace` to `true`.
3.  Observe the printed performance stats. You should see "VisibleUpdate" timings and "BackfaceSkips" counts.
4.  Move away from a group of NPCs and observe the `MicroProfiler`. Rigs further away should show fewer script update spikes per second than those nearby.

## ⚠️ Potential Issues
*   **Missing `TimeSinceLastUpdate`**: If your NPC data table doesn't initialize `TimeSinceLastUpdate`, the first update might slightly jitter. The controller now handles this automatically.
*   **Low FPS caps**: If `FrameSkipMinFPS` is set too low (e.g. < 2), NPCs at long distances might appear to "teleport" rather than move, though the `lerpAlpha` helps smooth this.

---
*Date: 2026-03-23*
*Version: 2.1.0 (Graphics Rework)*
