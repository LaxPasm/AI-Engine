# Registry — NPC Factory

> **Source**: `ServerScriptService/AI Engine/Modules/Registry.luau`

---

## Purpose

The Registry is the NPC creation and destruction factory. It delegates to per-type Behavior modules for type-specific logic while managing shared lifecycle concerns like health tracking, Trove cleanup, and worker assignment.

---

## API

```lua
Registry:SpawnAI(Character: Model, Position: Vector3, TruePosition: boolean, Args: {}) -> Model?
Registry:DespawnAI(Character: Model)
Registry:StasisAI(Character: Model, StasisActive: boolean, HardStasis: boolean)
Registry:TakeDamage(NPC: Model, Amount: number)
Registry:Heal(NPC: Model, Amount: number)
```

---

## Spawn Pipeline

```mermaid
flowchart TD
    A["Registry:SpawnAI(Character, Position)"] --> B["Resolve CharacterType from parent folder name"]
    B --> C["Find matching LoadedBehavior module"]
    C --> D["Create Trove for NPC lifecycle"]
    D --> E["BehaviorModule:Spawn(Character, Position, Args, Trove)"]
    E --> F["NPC returned by behavior"]
    
    F --> G{"IsHybrid?"}
    G -- Yes --> H["Set Health attribute = 100"]
    G -- Yes --> I["Add 'AutoShoot' tag"]
    G -- Yes --> J["Connect Health attribute changed → CleanUp on death"]
    
    G -- No --> K["Add 'AutoShoot' tag to each BasePart"]
    G -- No --> L["Connect Humanoid.HealthChanged → CleanUp on death"]
    
    J --> M["Store Trove in Registry.Troves[NPC]"]
    L --> M
    M --> N["Return NPC"]
```

## Death Flow

When health reaches 0 (for either Hybrid or Legacy NPCs):

1. Add `CleanUp` tag to the NPC
2. Send `WipePathing` message to the assigned server Worker Actor
3. Fire `AIEventBus.NPCDespawned`
4. Call `Registry:DespawnAI()` via `task.defer`

## Despawn

```lua
Registry:DespawnAI(Character)
    → LoadedBehaviors[Class]:Despawn(Character)  -- behavior-specific cleanup
    → Registry.Troves[Character]:Clean()          -- destroys NPC + severs all connections
```

## Damage System

The Registry handles both NPC architectures transparently:

| Operation | Hybrid NPC | Legacy NPC |
|-----------|-----------|------------|
| TakeDamage | `SetAttribute("Health", max(0, current - amount))` | `Humanoid:TakeDamage(amount)` |
| Heal | `SetAttribute("Health", min(max, current + amount))` | `Humanoid.Health += amount` |
| Death trigger | Health attribute → 0 → `CleanUp` tag | `Humanoid.Died` → `CleanUp` tag |

## Behavior Loading

At module load time, all behavior modules under `AI Engine/Packages/Behavior/` are required and cached:

```lua
for _, mod in Behaviors:GetChildren() do
    if mod:IsA("ModuleScript") then
        LoadedBehaviors[mod.Name] = require(mod)
    end
end
```

Each behavior must implement: `:Spawn()`, `:Despawn()`, `:StasisAI()`, `:UpdateAsync()`, `:UpdateSync()`, `:WipePathfindingData()`
