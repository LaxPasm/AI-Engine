# Deployment Guide: SpatialGrid Integration

The `SpatialGrid` module replaces standard O(n) distance checks with an efficient cell-based spatial partitioning system. This document explains how to migrate existing targeting and area-of-effect systems to use the new grid.

## 📌 Change Overview

1.  **SharedTable Support**: The grid uses `SharedTable` to store entity positions, making it accessible from both the main thread and parallel Actors (Workers).
2.  **O(1) Cell Lookups**: Instead of checking every NPC in the game, the system only checks NPCs within the grid cells overlapping a query radius.
3.  **Automatic Lifecycle**: NPCs tagged with `"AI"` are automatically added/removed from the grid on spawn/despawn.

## 🚀 Migration Steps

### 1. Initialize the Grid
The `SpatialGrid` must be initialized on the server once during startup.

**In `AIService.luau` or your server bootstrap:**
```lua
local SpatialGrid = require(path.to.SpatialGrid)
SpatialGrid:Initialize()
```

### 2. Refactor Targeting Logic
Replace loops that iterate through every NPC with `SpatialGrid:QueryRadius`.

**Before (Old O(n) Logic):**
```lua
local function GetTargetsInRange(pos, radius)
    local targets = {}
    for _, npc in ipairs(CollectionService:GetTagged("AI")) do
        if (npc.PrimaryPart.Position - pos).Magnitude <= radius then
            table.insert(targets, npc)
        end
    end
    return targets
end
```

**After (New SpatialGrid Logic):**
```lua
local function GetTargetsInRange(pos, radius)
    return SpatialGrid:QueryRadius(pos, radius)
end
```

### 3. Actor (Parallel) Usage
Because the grid uses `SharedTable`, you can pass a reference to the `sharedGrid` into parallel Workers to allow them to perform targeting checks without dropping out of parallel execution.

> [!IMPORTANT]
> Ensure that Workers only perform **read** operations on the grid. Writing to the grid should strictly happen on the main thread via the `Heartbeat` connection managed in `SpatialGrid:Initialize()`.

## ⚙️ Configuration
You can adjust the `CELL_SIZE` constant at the top of `SpatialGrid.luau`.
*   **Smaller Cells (e.g., 25)**: More precise initial filtering, but more cells must be checked for large radius queries.
*   **Larger Cells (e.g., 100)**: Fewer cell lookups, but more individual distance checks per cell.
*   **Default**: `50` (Recommended for most maps).

---
*Date: 2026-03-23*
*Version: 1.0.0 (Spatial Partitioning)*
