# HealthModule — Damage & Healing System

> **Source**: `ServerScriptService/AI Engine/Modules/HealthModule.luau`

---

## Purpose

HealthModule provides a unified damage and healing API that works with both Hybrid NPCs (attribute-based health) and Legacy NPCs (Humanoid-based health). It integrates with FactionModule for friendly fire checks and fires all events through AIEventBus.

---

## API

```lua
HealthModule:ApplyDamage(npc: Model, amount: number, source: Instance?)
HealthModule:ApplyHeal(npc: Model, amount: number, source: Instance?)
HealthModule:GetHP(npc: Model) -> number
HealthModule:GetMaxHP(npc: Model) -> number
HealthModule:Kill(npc: Model, reason: string?, killer: Instance?)
HealthModule:SetInvincible(npc: Model, invincible: boolean)
```

---

## Damage Flow

```mermaid
flowchart TD
    A["ApplyDamage(npc, amount, source)"] --> B{"NPC in workspace?"}
    B -- No --> Z["Return"]
    B -- Yes --> C{"Invincible attr set?"}
    C -- Yes --> Z
    C -- No --> D{"Source provided?"}
    D -- Yes --> E{"AllowFriendlyFire disabled AND IsFriendly(npc, source)?"}
    E -- Yes --> Z
    E -- No --> F["Proceed"]
    D -- No --> F
    F --> G["currentHP = GetHP(npc)"]
    G --> H{"currentHP ≤ 0?"}
    H -- Yes --> Z2["Already dead"]
    H -- No --> I["newHP = max(0, currentHP - amount)"]
    I --> J["SetAttribute('Health', newHP)"]
    J --> K["Fire AIEventBus.NPCDamaged"]
    K --> L{"newHP == 0?"}
    L -- Yes --> M["Kill(npc, 'Damage', source)"]
    L -- No --> N["Done"]
```

## Kill Flow

```lua
HealthModule:Kill(npc, reason, killer)
    → SetAttribute("Health", 0)
    → SetAttribute("Dead", true)
    → Fire AIEventBus.NPCDied(npc, reason, killer)
    → CollectionService:AddTag(npc, "CleanUp")
```

The `CleanUp` tag triggers:
- **Server**: Registry death flow → WipePathing → Despawn
- **Client**: ClientWorker HandleDeath → fade animation → unstage

---

## Events Fired

| Event | Parameters | Trigger |
|-------|-----------|---------|
| `AIEventBus.NPCDamaged` | `(npc, amount, source, newHP)` | Every damage application |
| `AIEventBus.NPCHealed` | `(npc, amount, source, newHP)` | Every heal application |
| `AIEventBus.NPCDied` | `(npc, reason, killer)` | HP reaches 0 |

---

## Health Storage

| NPC Type | Read HP | Write HP | Max HP |
|----------|---------|----------|--------|
| Hybrid | `GetAttribute("Health")` | `SetAttribute("Health", n)` | `GetAttribute("MaxHealth")` or `100` |
| Legacy | `Humanoid.Health` | `Humanoid:TakeDamage()` | `Humanoid.MaxHealth` |
