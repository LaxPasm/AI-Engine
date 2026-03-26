# SpatialGrid — Proximity Query System

> **Source**: `ServerScriptService/AI Engine/Modules/SpatialGrid.luau`

---

## Purpose

SpatialGrid implements a spatial hash grid for efficient proximity queries on the server. Instead of iterating all `AI`-tagged entities to find nearby NPCs (O(n)), it divides the world into cells and only checks entities in relevant cells (O(1) average per query).

---

## Configuration

| Constant | Value | Description |
|----------|-------|-------------|
| `CELL_SIZE` | `50` studs | Side length of each 3D grid cell |

---

## API

```lua
SpatialGrid:Initialize()
SpatialGrid:AddEntity(npc: Instance)
SpatialGrid:RemoveEntity(npc: Instance)
SpatialGrid:UpdateEntities()
SpatialGrid:QueryRadius(position: Vector3, radius: number) -> {Instance}
```

---

## How It Works

### Cell Key Calculation
```lua
cellKey = floor(X / 50), floor(Y / 50), floor(Z / 50)
-- Stored as string: "cx,cy,cz"
```

### Data Structures
- **`sharedGrid`** — `SharedTable` mapping cell keys → entity IDs
- **`entityCells`** — Normal table mapping entity Instance → current cell key

### Lifecycle
1. `Initialize()` — One-time setup:
   - Registers all existing `AI`-tagged entities
   - Connects `CollectionService` listeners for adds/removes
   - Connects `Heartbeat` for continuous position updates

2. `UpdateEntities()` — Called every Heartbeat:
   - For each tracked entity, recalculate cell key
   - If cell changed: remove from old cell, add to new cell
   - Remove entities whose parent is nil (destroyed)

---

## Query

`QueryRadius(position, radius)`:

```mermaid
flowchart TD
    A["Calculate cell range covering bounding box"] --> B["For each cell cx,cy,cz in range"]
    B --> C["Look up SharedTable cell"]
    C --> D["For each entityId in cell"]
    D --> E["Resolve Instance via CollectionService tag"]
    E --> F["Calculate actual distance²"]
    F --> G{"Within radius²?"}
    G -- Yes --> H["Add to results"]
    G -- No --> I["Skip"]
```

The bounding box is `[position ± radius]` in all three axes, divided by CELL_SIZE to get the cell range.

---

## Performance Characteristics

| Operation | Complexity | Notes |
|-----------|-----------|-------|
| AddEntity | O(1) | Single SharedTable write |
| RemoveEntity | O(1) | Single SharedTable delete |
| UpdateEntities | O(n) | Runs every Heartbeat, but only cell-change NPCs do writes |
| QueryRadius | O(k) | k = entities in relevant cells, not total entities |

For a 50-stud cell, a 50-stud radius query checks at most 27 cells (3×3×3).
