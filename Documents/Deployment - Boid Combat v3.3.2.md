# Deployment Guide: Boid Melee Spacing (v3.3.2)

This document describes how to deploy and tune the **global boid spacing system** for melee NPC combat in **AI Engine v3.3.2+**. It supplements [Deployment - AI Engine.md](Deployment%20-%20AI%20Engine.md) and [Deployment - Combat Traits v3.3.md](Deployment%20-%20Combat%20Traits%20v3.3.md).

---

## What changed in v3.3.2

| Area | Change |
| :--- | :--- |
| **`Modules/BoidLib.luau`** | New global boid/spacing library backed by SharedTables (`AI_BoidRegistry`, `AI_BoidResults`). |
| **`Data/BoidWorker.luau`** | New dedicated parallel worker that computes boid goals on a fixed tick (`AIConfig.BoidComputeHz`). |
| **`Modules/AIService.luau`** | Spawns a single `BoidWorker` Actor and excludes it from normal NPC worker rebalance logic. |
| **Combat pipeline** | `CombatTraitResolver` now registers/unregisters melee NPCs with boid state and refreshes boid config during combat. |
| **`MeleeTrait.ComputeGoalPosition`** | Uses boid result positions when available, fallback stays target position. |
| **`Modules/Registry.luau`** | Unregisters boid state on NPC despawn. |
| **`CombatConfig` typing** | `CombatTraitConfig` adds optional boid overrides (`boidApproachRadius`, `boidMinSeparation`, `boidSeparationWeight`). |

---

## Configuration

Global defaults live in `Modules/AIConfig.luau`:

```lua
BoidDefaultApproachRadius   = 7,
BoidDefaultMinSeparation    = 5,
BoidDefaultSeparationWeight = 1.5,
BoidDefaultSpreadWeight     = 1.0,
BoidComputeHz               = 10,
```

Per-class overrides live in `Packages/Combat/CombatConfig.luau` inside `CombatByClass` entries:

```lua
Rig = {
    trait = "Melee",
    damage = 10,
    attackRange = 8,
    cooldown = 1,
    detectionRange = 60,
    disengageRange = 80,
    boidApproachRadius = 7,     -- optional
    boidMinSeparation = 5,      -- optional
    boidSeparationWeight = 1.5, -- optional
}
```

If boid fields are omitted, the engine falls back to defaults (`AIConfig`) and derived behavior (`attackRange - 1` for approach radius in resolver flow).

---

## Deployment checklist

Apply the same checklist to whichever variant you ship: `AI Engine (Knit)` or `AI Engine (Non-Knit)`.

1. Ensure these files exist in your deployed tree:
   - `Modules/BoidLib.luau`
   - `Data/BoidWorker.luau`
2. Confirm `AIService` creates a single Actor named `BoidWorker` at runtime.
3. Confirm boid worker isolation:
   - NPC worker rebalance should only manage `Worker%d+` actors.
   - `BoidWorker` should not be drained or destroyed by NPC worker scaling.
4. Confirm melee resolver integration:
   - On valid melee combat target, resolver registers boid state every evaluation tick.
   - On disengage/death/invalid target paths, resolver unregisters boid state.
5. Confirm despawn cleanup:
   - `Registry:DespawnAI` unregisters by NPC UUID.

---

## Verification

1. Spawn multiple melee NPCs targeting one hostile and verify they distribute around the target instead of stacking.
2. Switch a melee NPC between different targets and confirm spacing updates remain correct (no stale per-target boid config).
3. Despawn active melee NPCs and confirm no stale boid entries remain for their UUIDs.
4. Stress test at expected NPC counts and tune:
   - `BoidComputeHz` for update cadence.
   - `boidMinSeparation` and `boidSeparationWeight` for crowd spacing.
   - `boidApproachRadius` relative to `attackRange`.

---

## Migration notes

- Existing ranged or non-combat classes require no boid changes.
- Melee classes can adopt boid behavior gradually by adding combat config entries and tuning overrides.
- If your game has custom combat traits, keep `ComputeGoalPosition` behavior aligned with resolver boid registration flow.

---

*Version: 3.3.2 · See also `AI Engine (Knit)/CHANGELOG.md` and `AI Engine (Non-Knit)/CHANGELOG.md`.*
