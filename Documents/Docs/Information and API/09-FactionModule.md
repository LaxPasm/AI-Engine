# FactionModule — Relationship System

> **Source**: `ServerScriptService/AI Engine/Modules/FactionModule.luau`

---

## Purpose

FactionModule manages a symmetric relationship system between entity factions. It determines whether NPCs are hostile, neutral, or friendly to each other, and is used across targeting, damage, and behavior systems.

---

## API

```lua
-- Faction Management
FactionModule:CreateFaction(factionID: string, data: table?)
FactionModule:RemoveFaction(factionID: string)

-- Relationships
FactionModule:SetRelationship(factionA: string, factionB: string, level: number)
FactionModule:GetRelationship(factionA: string, factionB: string) -> number

-- Entity Operations
FactionModule:SetEntityFaction(entityOrUUID: Instance | string, factionID: string)
FactionModule:GetEntityFaction(entityOrUUID: Instance | string) -> string?
FactionModule:GetEntityRelationship(entityA, entityB) -> number
FactionModule:IsHostile(entityA, entityB) -> boolean
FactionModule:IsFriendly(entityA, entityB) -> boolean
FactionModule:GetAllFactionNPCs(factionID: string) -> {Instance}
```

---

## Relationship Levels

| Constant | Value | Meaning |
|----------|-------|---------|
| `Hostile` | `-1` | Entities will target and attack each other |
| `Neutral` | `0` | No automatic interaction (default for unknown factions) |
| `Friendly` | `1` | Same team — cannot damage each other (unless `AllowFriendlyFire` is on) |

Relationships are **symmetric**: setting A→B automatically sets B→A.

By default, every faction is **friendly to itself**.

---

## Entity Resolution

FactionModule accepts either Instance references or UUID strings. If a string is passed, it first checks `ShortUUID.ReturnItem()`, then falls back to `CollectionService:GetTagged()`.

---

## Signals

| Signal | Parameters | Fired When |
|--------|-----------|------------|
| `EntityFactionChanged` | `(entity, newFaction, oldFaction?)` | Entity's faction is set or changed |
| `RelationshipChanged` | `(factionA, factionB, level)` | Relationship between two factions is updated |

Both signals also fire into the `AIEventBus` for centralized subscription.

---

## Usage Example

```lua
-- Setup
FactionModule:CreateFaction("Civilians", {})
FactionModule:CreateFaction("Zombies", {})
FactionModule:SetRelationship("Civilians", "Zombies", FactionModule.Relationships.Hostile)

-- Assignment
FactionModule:SetEntityFaction(npc, "Civilians")

-- Queries
FactionModule:IsHostile(zombie, civilian)  -- true
FactionModule:IsFriendly(civ1, civ2)       -- true (same faction)
```

---

## Cleanup

Entity removal is handled automatically via `game.DescendantRemoving` — when an NPC is destroyed, its membership in the faction's weak-key table is collected.
