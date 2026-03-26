# Behavior System — Per-Type NPC Logic

> **Source**: `ServerScriptService/AI Engine/Packages/Behavior/`

---

## Purpose

Each NPC type (Civilian, BasicZombie, Baseballer, etc.) has its own Behavior module that defines how it spawns, thinks, moves, and dies. Behaviors are loaded by the Registry at startup and dispatched by the Server Worker every heartbeat frame.

---

## Required Interface

Every Behavior module must implement:

```lua
Behavior:Spawn(Character: Model, Position: Vector3, TruePosition: boolean, Args: {}, npcTrove: Trove) -> Model|Part
Behavior:Despawn(Character: Model)
Behavior:StasisAI(NPC: Model, Active: boolean, HardStasis: boolean)
Behavior:UpdateAsync(NPC: Model, dt: number)   -- parallel-safe phase
Behavior:UpdateSync(NPC: Model, dt: number)     -- serial phase
Behavior:WipePathfindingData(NPC: Model)
```

---

## Available Types

| Type | Class Name | Description |
|------|-----------|-------------|
| Civilian | `Civilian` | Peaceful tycoon city wanderers |
| BasicZombie | `BasicZombie` | Hostile enemies that pathfind toward targets |
| Baseballer | `Baseballer` | Variant NPC type |
| ExampleNPC | `ExampleNPC` | Template for new NPC types |

---

## Civilian Behavior (Reference Implementation)

### Spawn
```mermaid
flowchart TD
    A{"IsHybrid in Args?"}
    A -- Yes --> B["Create invisible Part (ghost)"]
    B --> C["Set attributes: IsHybrid, Health, WalkSpeed, SGC_ID, CullDistance, etc."]
    A -- No --> D["Clone character Model (legacy)"]
    D --> E["Verify Humanoid exists"]
    
    B --> F["Generate unique serial (5-digit)"]
    D --> F
    F --> G["Generate UUID via ShortUUID"]
    G --> H["Create stat template in SharedTable 'AI'"]
    H --> I["Add 'AI' tag, set Type/Class/UUID attrs"]
    I --> J["Position in AI_Workspace"]
    J --> K["WorkerManager:AssignWorker(NPC)"]
```

### UpdateAsync (Parallel)
- Reads SharedTable data for the NPC
- Checks wander timer (randomly 6–12s between wanders)
- If timer expired and state is "Jobless":
  - Reads the NPC's assigned `CivilianPlate` (tycoon plot area)
  - Picks a random position within the plate bounds
  - Writes target position to SharedTable

### UpdateSync (Serial)
- Drives `HybridPathfollower:Update(dt)` for ground correction
- If a target position exists and the NPC isn't already moving:
  - Calls `follower:MoveTo(targetPos)`
  - Clears the target from SharedTable
- Handles `RenderNPC` toggling based on proximity to job buildings

### WipePathfindingData
- Saves last target position as an attribute
- Destroys the HybridPathfollower instance
- Clears the PathLibrary entry

---

## Adding a New NPC Type

1. Create a new folder under `AI Engine/Packages/Behavior/YourType/`
2. Create `init.luau` implementing the full interface
3. Create `Templates.luau` for default stat generation
4. Add character rigs under `AI Engine/Characters/YourType/`
5. The Registry will auto-discover and load your behavior at startup

Example minimal behavior:
```lua
local Behavior = {}

function Behavior:Spawn(Character, Position, TruePosition, Args, npcTrove)
    -- Create ghost part or clone model
    -- Set attributes, tags
    -- Parent to AI_Workspace
    -- Assign to worker
    return NPC
end

function Behavior:UpdateAsync(NPC, dt) end  -- AI decisions (parallel-safe)
function Behavior:UpdateSync(NPC, dt) end   -- Movement + state writes
function Behavior:Despawn(NPC) end
function Behavior:StasisAI(NPC, active, hard) end
function Behavior:WipePathfindingData(NPC) end

return Behavior
```
