# Deployment Guide: Target Policies (v3.3.1)

This document describes **TargetPolicies** — configurable hostile selection when the combat resolver acquires a target — for games on **AI Engine v3.3.1+**. It supplements [Deployment - Combat Traits v3.3.md](Deployment%20-%20Combat%20Traits%20v3.3.md) and [Deployment - AI Engine.md](Deployment%20-%20AI%20Engine.md).

---

## What changed in v3.3.1

| Area | Change |
| :--- | :--- |
| **`CombatTraitConfig`** | Optional **`targetPolicy`** (string id) and **`targetCandidateLimit`** (number, default 3). |
| **`GlobalBehavior:ReturnTargetsInRange`** | Fifth argument is now **`maxCandidates: number?`** (default **3**). The previous fifth parameter was an unused `Ordered` placeholder; callers should pass **`nil`** or omit for default behavior. |
| **`TargetPolicy` module** | New file **`Packages/Combat/TargetPolicy.luau`** — implements built-in selection policies. |
| **`CombatTraitResolver`** | After building the candidate list, optionally calls **`traitModule.PickTarget`**, then **`TargetPolicy.Select`**. Re-validates **`FactionModule:IsHostile`** on the chosen instance. |

Default behavior when **`targetPolicy`** and **`targetCandidateLimit`** are omitted matches **v3.3.0** (top three engine-sorted hostiles, first selected).

---

## Configuration

In **`Packages/Combat/CombatConfig.luau`**, inside each **`CombatByClass`** entry:

```lua
targetPolicy = "HighestCurrentHealth",  -- optional; see table below
targetCandidateLimit = 24,              -- optional; default 3
```

- **`targetCandidateLimit`** — How many hostiles **`ReturnTargetsInRange`** returns after sorting. Raise this for policies that must consider more than three entities (e.g. picking the tank in a crowd).
- **`targetPolicy`** — Selects one instance from that list. Unknown strings fall back to engine order (**`candidates[1]`**).

---

## Built-in policy IDs (v1)

| Policy id | Behavior |
| :--- | :--- |
| **`nil`**, **`""`**, **`Default`**, **`EngineDefault`**, **`Nearest`** | Use **`candidates[1]`** (engine priority: distance / relationship score). **`Nearest`** is an alias in v1, not a separate geometric sort. |
| **`HighestCurrentHealth`** | Among hostiles with **`Health` > 0**, picks the largest current HP (missing **`Health`** is **0**, so excluded). If none qualify, falls back to **`candidates[1]`**. Tie-break: closer to the scanner. |
| **`LowestCurrentHealth`** | Picks among hostiles with **`Health` > 0** the smallest current health (focus fire). If none have **`Health` > 0**, falls back to **`candidates[1]`**. Tie-break: closer. |
| **`Furthest`** | Picks the hostile **farthest** from the scanner (stud distance), using the same world positions as combat. |

Future policies (e.g. **`HighestMaxHealth`**) or bespoke rules can be added via **`PickTarget`** (below) without expanding the central switch immediately.

---

## Optional: `PickTarget` on trait modules

A combat trait module (**`MeleeTrait`**, **`RangedTrait`**, or a custom **`FooTrait`**) may export:

```lua
function FooTrait.PickTarget(npc: Instance, candidates: { Instance }, cfg): Instance?
```

If it returns an **`Instance`**, that target is used (subject to resolver validation: parent, hostile, **`Health` > 0**, resolvable combat id). If it returns **`nil`**, **`TargetPolicy.Select`** runs with **`cfg.targetPolicy`**.

---

## Migration from v3.3.0

1. No config changes required — behavior is unchanged if new fields are omitted.
2. If you previously called **`ReturnTargetsInRange(..., true)`** or **`false`** as a fifth argument, replace with **`nil`** or a numeric **`maxCandidates`**.
3. Add **`Documents/Docs`** note: see **`07-GlobalBehavior.md`** for the updated signature.

---

## Verification

1. With **`targetPolicy = "LowestCurrentHealth"`** and multiple damaged enemies in range, confirm focus shifts to the lowest current **`Health`** among candidates.
2. With **`HighestCurrentHealth`** and **`targetCandidateLimit = 24`**, confirm a high-HP target outside the old top-three window can be selected when in **`detectionRange`**.
3. Confirm **`PickTarget`** overrides when implemented on a trait module.

---

*Version: 3.3.1 · See also [CHANGELOG.md](../AI%20Engine%20(Non-Knit)/CHANGELOG.md) (Knit and Non-Knit variants).*
