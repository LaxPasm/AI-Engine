# Deployment Guide: Combat Traits Upgrade (Legacy → v3.3.0+)

This document is for **updating an existing game** that already runs an older AI Engine (typically **3.2.x or earlier**) so it matches the **Combat Traits** changes introduced in **v3.3.0**. Use it when you are **merging** new engine code into a customized or forked tree, not when doing a full greenfield copy of the whole engine folder.

For first-time engine setup, see [Deployment - AI Engine.md](Deployment%20-%20AI%20Engine.md).

**v3.3.1+:** Target selection policies (`targetPolicy`, `targetCandidateLimit`, `TargetPolicy` module, `ReturnTargetsInRange` pool size) are documented in [Deployment - TargetPolicies v3.3.1.md](Deployment%20-%20TargetPolicies%20v3.3.1.md).

---

## 1. What changed in v3.3.0 (combat-related)

| Area | Legacy behavior | v3.3.0 behavior |
| :--- | :--- | :--- |
| **Rig / behaviors** | `MeleeTrait` / `RangedTrait` were optional libraries; **nothing in stock Rig called them**. | **Rig** calls **`CombatTraitResolver`** from `UpdateAsync` and `UpdateSync`. |
| **Config** | Separate `MeleeByClass` / `RangedByClass` with `range` field. | Unified **`CombatByClass`** with **`CombatTraitConfig`** (`attackRange`, `detectionRange`, optional `preferredRange` / `minimumRange` / `disengageRange`). |
| **Targeting** | Games set `CombatTargetUUID` manually if they wanted combat state. | Resolver can **scan** for hostiles (via `GlobalBehavior` + `SpatialGrid` + factions) and set `CombatTargetUUID` through **`PendingCombatTarget`**. |
| **SharedTable template** | `Targetting` had `GoalPosition`, `PendingDamage`. | Adds **`PendingCombatTarget`**, **`PendingCombatAction`**, **`ShouldDisengage`**. |
| **New module** | — | **`Packages/Combat/CombatTraitResolver.luau`** dispatches async evaluation and sync resolution. |
| **Spearman archetype** | — | Optional **`SpearmanTrait`** module under `Packages/Combat/Traits/` if your bundle includes it; `CombatConfig` examples reference `trait = "Spearman"`. |

Legacy **`GetMelee` / `GetRanged`** remain as **deprecated wrappers** that read **`CombatByClass`** when the entry’s `trait` matches, so old call sites can keep working during a transition.

---

## 2. Preconditions (any legacy project)

1. **SpatialGrid** initialized and **NPCs tagged `AI`** participate in the grid (required for efficient targeting in `ReturnTargetsInRange`).
2. **FactionModule** configured so `FactionModule:IsHostile(attacker, target)` is meaningful for PvE/PvP you expect.
3. **Health** attribute and **HealthModule** behavior aligned with how traits apply damage.
4. Targets you expect to be acquired automatically must be **identifiable** by `CombatTargetUUID`: that string must satisfy **`CollectionService:GetTagged(id)[1]`** resolving to the correct instance. Prefer **`UUID`** (and the matching tag) as on stock **Rig** spawn.

---

## 3. File checklist (merge into legacy tree)

Apply the same edits under **`AI Engine (Knit)`** or **`AI Engine (Non-Knit)`**, whichever you ship.

### 3.1 Add (new files)

| Path | Purpose |
| :--- | :--- |
| `Packages/Combat/CombatTraitResolver.luau` | Async target scan, trait dispatch, sync attribute + `ResolvePending`. |

If your upstream bundle includes it, also add:

| Path | Purpose |
| :--- | :--- |
| `Packages/Combat/Traits/SpearmanTrait.luau` | Standoff melee; required only if any `CombatByClass` entry uses `trait = "Spearman"`. |

### 3.2 Replace or three-way merge (modified files)

| Path | Notes |
| :--- | :--- |
| `Packages/Combat/CombatConfig.luau` | Add types **`CombatTraitConfig`**, table **`CombatByClass`**, **`GetCombat`**, **`GetTraitModuleName`**. Extend **`GetMelee` / `GetRanged`** as wrappers (see current repo file). **Port** your old `MeleeByClass` / `RangedByClass` rows into **`CombatByClass`** (see §4). |
| `Packages/Combat/Traits/MeleeTrait.luau` | Uses **`cfg.attackRange`**; **`ResolvePending`** uses **`GetCombat`**; add **`ComputeGoalPosition`**. |
| `Packages/Combat/Traits/RangedTrait.luau` | Same pattern as melee; add **`ComputeGoalPosition`**. |
| `Packages/Behavior/Rig/Templates.luau` | Extend **`Targetting`** with the three new keys (§1). |
| `Packages/Behavior/Rig/init.luau` | **`require`** `CombatTraitResolver`; call **`EvaluateAsync`** inside existing **`SharedTable.update`** in **`UpdateAsync`**; call **`ResolveSync`** at start of **`UpdateSync`** and re-read **`NPC_Data`**; set combat **`state`** from **`CombatTargetUUID`**; rename profile labels if you want parity (`Rig_UpdateAsync` / `Rig_UpdateSync`). |

### 3.3 Usually unchanged (verify paths only)

- `Packages/Combat/CombatRuntime.luau`
- `Packages/Combat/CombatLOS.luau`

If your legacy project moved `GlobalBehavior`, fix the **`require`** in `CombatTraitResolver` so it still resolves **`Packages/GlobalBehavior`**.

---

## 4. Migrating combat data (`CombatConfig`)

### 4.1 From `MeleeByClass` / `RangedByClass` only

Legacy:

```lua
MeleeByClass = {
    MyBrute = { damage = 10, range = 8, cooldown = 1, variant = "Slash" },
}
```

v3.3.0 equivalent in **`CombatByClass`**:

```lua
CombatByClass = {
    MyBrute = {
        trait = "Melee",
        damage = 10,
        attackRange = 8,   -- was: range
        cooldown = 1,
        variant = "Slash",
        detectionRange = 60,   -- required: scan radius for acquiring targets
        disengageRange = 80,  -- optional but recommended: drop target beyond this distance
    },
}
```

Ranged example:

```lua
CombatByClass = {
    MyArcher = {
        trait = "Ranged",
        damage = 12,
        attackRange = 70,
        cooldown = 0.9,
        variant = "Shot",
        detectionRange = 80,
        preferredRange = 50,
        disengageRange = 100,
    },
}
```

### 4.2 Class key must match `NPC:GetAttribute("Class")`

Stock Rig sets **`Class = "Rig"`**. If your spawn code sets a different class name, **`CombatByClass`** keys must use that same string.

### 4.3 Optional: keep legacy tables temporarily

You may leave **`MeleeByClass` / `RangedByClass`** populated for **other** game code that still reads them. The v3.3.0 **`GetMelee` / `GetRanged`** can resolve from **`CombatByClass`** when traits are `"Melee"` / `"Ranged"`. Prefer consolidating on **`GetCombat`** in new code.

---

## 5. Forked or heavily customized Rig

If you **do not** use stock `Packages/Behavior/Rig/init.luau`:

1. **`require`** `CombatTraitResolver` from `Packages/Combat/CombatTraitResolver`.
2. In **`UpdateAsync`**, inside the **`SharedTable.update`** callback that mutates the NPC row, after your logic, call:

   `CombatTraitResolver.EvaluateAsync(npc, currentValue, npc:GetAttribute("Class"))`

3. In **`UpdateSync`**, **before** reading **`GoalPosition`** / **`MoveTo`**, call:

   `CombatTraitResolver.ResolveSync(npc, npcData, npc.Name, aiSharedTable, npc:GetAttribute("Class"))`

   then **refresh** `npcData` from the shared table if you rely on it for the rest of the frame.
4. Ensure your stat template includes the **Targetting** fields from §1 so you do not get nil access in the resolver or traits.

---

## 6. Custom callers of `MeleeTrait` / `RangedTrait`

If legacy game code called **`EvaluateInCombat`** / **`ResolvePending`** directly:

- Pass a **`cfg`** built from **`CombatConfig.GetCombat(className)`** (or an equivalent table) using **`attackRange`**, not **`range`**.
- Prefer routing through **`CombatTraitResolver`** for one code path unless you have a reason to bypass scanning / disengage.

---

## 7. Client and replicated attributes

No **ReplicatedStorage** package changes are required solely for combat traits. If you add UI or VFX, listen to attacker attributes set by **`CombatRuntime.EmitCombatCue`** (`CombatActionType`, `CombatActionTargetUUID`, `CombatActionToken`, etc.).

---

## 8. Verification after upgrade

1. **No combat config:** NPCs with **no** `CombatByClass` entry for their class should behave as before (no automatic targeting from the resolver).
2. **With combat config:** At least two factions hostile to each other, in **`detectionRange`**, should eventually get **`CombatTargetUUID`** set and movement toward **`GoalPosition`** from **`ComputeGoalPosition`**.
3. **Damage:** Confirm **`HealthModule`** runs on the server and **`Health`** updates on the defender.
4. **Disengage:** Kill the target or move it beyond **`disengageRange`**; **`CombatTargetUUID`** should clear when **`ShouldDisengage`** is processed.
5. **Profiler:** Server frames show **`CombatTraitResolver`** and behavior profiles without sustained errors in output.

---

## 9. Rollback

- Remove **`CombatTraitResolver`** calls from **`Rig`** (or your behavior).
- Remove or empty **`CombatByClass`** entries for classes that should not use the new pipeline.
- Revert **`Templates`** if nothing else depends on the new **Targetting** keys.

You can roll back **behavior wiring** without deleting trait modules.

---

## 10. Version and changelog

After merging, set your shipped **`VERSION`** to **3.3.0** (or your fork’s version) and append a short note to your **`CHANGELOG`** pointing integrators at this document.

---

*Companion: [Deployment - AI Engine.md](Deployment%20-%20AI%20Engine.md) · Engine changelog: `AI Engine (Knit)/CHANGELOG.md` / `AI Engine (Non-Knit)/CHANGELOG.md`*
