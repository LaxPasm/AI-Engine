# AI Engine — Deployment Guide

This document describes how to deploy the AI Engine into a Roblox game project, including prerequisites, layout, and **Combat Traits** configuration. Use it alongside feature-specific notes such as [Deployment - V3 Multithreading.md](Deployment%20-%20V3%20Multithreading.md), [Deployment - SpatialGrid.md](Deployment%20-%20SpatialGrid.md), [Deployment - FPS Budgeting.md](Deployment%20-%20FPS%20Budgeting.md), [Deployment - Combat Traits v3.3.md](Deployment%20-%20Combat%20Traits%20v3.3.md) for legacy upgrades, [Deployment - TargetPolicies v3.3.1.md](Deployment%20-%20TargetPolicies%20v3.3.1.md) for target selection, and [Deployment - Boid Combat v3.3.2.md](Deployment%20-%20Boid%20Combat%20v3.3.2.md) for melee spacing.

**Current engine version:** see `VERSION` inside `AI Engine (Knit)` or `AI Engine (Non-Knit)`.

---

## 1. Choose a variant

| Variant | When to use |
| :--- | :--- |
| **AI Engine (Non-Knit)** | Standalone server stack; no Knit. Typical for custom game bootstrap. |
| **AI Engine (Knit)** | Game already uses [Knit](https://sleitnick.github.io/Knit/); integrates via the Knit adapter documented under `Documents/Docs`. |

Only one server engine folder should own `AIService`, `WorkerManager`, and `Registry` in `ServerScriptService`. Do not duplicate both full trees as siblings without resolving conflicts.

---

## 2. Install into Roblox Studio

### 2.1 Server placement

1. Copy the entire chosen folder (`AI Engine (Knit)` or `AI Engine (Non-Knit)`) under **ServerScriptService**.
2. Ensure the bootstrap script runs:
   - **Non-Knit:** `AIEngineBootstrap.server.luau` should live next to the engine folder (as in this repo) or be merged into your own server initializer that requires `Modules/AIService` and starts workers as your project expects.
3. **Do not** publish or redistribute a `Characters` folder from this repository as part of a generic bundle. Games must supply their own character models under `Characters/<BehaviorName>/` matching [Registry](Docs/Information%20and%20API/03-Registry.md) / behavior naming rules.

### 2.2 ReplicatedStorage packages

Place required third-party modules under **ReplicatedStorage.Packages** (names must match what the engine `require`s):

- `ShortUUID`
- `ProxyTable`
- `Signal`
- `Trove`
- `Timer`
- `Promise`
- `TaskQueue`
- `Tween+` or `TweenPlus` (per your HybridPathfollower wiring)

The Non-Knit README lists the minimum set; the Knit variant adds Knit itself per your game’s setup.

### 2.3 Workspace

- Create **Workspace.AI_Workspace**. Spawned NPCs parent here; the engine uses this folder in raycast exclusions for pathing and combat LOS where applicable.
- Optional: **Workspace.InvisibleWalls** for LOS / pathing filter behavior (see `CombatLOS`, `GlobalBehavior`).

### 2.4 Client (hybrid rigs)

If you use hybrid ghost rigs and client-side rendering, deploy the **Client** subtree and **StarterPlayer** scripts as described in [Deployment - V3 Multithreading.md](Deployment%20-%20V3%20Multithreading.md) and the rendering docs under `Documents/Docs/Information and API/`.

---

## 3. Internal layout (what must stay consistent)

Within the engine folder:

- **Modules/** — `AIService`, `WorkerManager`, `Registry`, `HybridPathfollower`, `FactionModule`, `HealthModule`, `SpatialGrid`, `AIConfig`, etc.
- **Packages/** — `Behavior`, `Combat`, `GlobalBehavior`, and shared packages consumed by behaviors.
- **Data/** — Worker actor templates (`Worker`, etc.) cloned into runtime Actors.

Server **Actors** run `Data/Worker` scripts in parallel; behaviors implement `UpdateAsync` / `UpdateSync`. Do not strip `Packages/Combat` if you rely on combat traits.

---

## 4. Deploying Combat Traits (v3.3.0+)

**Upgrading from an older engine (3.2.x or earlier)?** Use the step-by-step merge guide: [Deployment - Combat Traits v3.3.md](Deployment%20-%20Combat%20Traits%20v3.3.md). For **v3.3.1** target-selection options, see [Deployment - TargetPolicies v3.3.1.md](Deployment%20-%20TargetPolicies%20v3.3.1.md). For **v3.3.2** melee boid spacing deployment and tuning, see [Deployment - Boid Combat v3.3.2.md](Deployment%20-%20Boid%20Combat%20v3.3.2.md).

Combat is **data-driven** and **optional per class**. If `CombatConfig.CombatByClass` has no entry for an NPC’s `Class` attribute, `CombatTraitResolver` no-ops and the NPC behaves as before (wander only, unless you set `CombatTargetUUID` yourself).

### 4.1 Register a class

Edit **`Packages/Combat/CombatConfig.luau`** in the deployed tree:

```lua
local CombatByClass = {
    Rig = {
        trait = "Melee",
        damage = 10,
        attackRange = 8,
        cooldown = 1,
        variant = "Slash",
        detectionRange = 60,
        disengageRange = 80,
        -- preferredRange / minimumRange: used by Ranged / Spearman
    },
}
```

Keys must match **`NPC:GetAttribute("Class")`** (behavior module name), not the `Type` attribute.

### 4.2 Trait modules

Built-in trait names map to **`Packages/Combat/Traits/<Name>Trait`** (e.g. `Melee` → `MeleeTrait`):

- **Melee** — closes to target; attacks within `attackRange`.
- **Ranged** — hitscan with LOS; uses `preferredRange` and `attackRange` for positioning.
- **Spearman** — standoff melee; uses `minimumRange`, `preferredRange`, and `attackRange`.

### 4.3 Target identity (`CombatTargetUUID`)

The resolver stores a string that **`CollectionService:GetTagged(id)[1]`** must resolve to the target. Rig spawn sets `UUID` attribute and adds that value as a tag. **Prefer consistent `UUID` / ShortUUID tags** on custom NPCs; shared gameplay tags (`Elite`, `Boss`, etc.) must not be used alone as the combat id.

### 4.4 Factions and health

- **FactionModule** — Hostility drives `GlobalBehavior:ReturnTargetsInRange`. Ensure factions exist and relationships are set before combat scanning matters.
- **Health** — Traits read `Health` attribute; `HealthModule` applies damage on the server. Wire your game’s health rules to match.

### 4.5 Replicated combat cues (client FX)

Attack resolution sets attacker attributes such as `CombatActionType`, `CombatActionTargetUUID`, `CombatActionToken`, etc. (see `CombatRuntime.EmitCombatCue`). Optional: client scripts listen for attribute changes to play animations or VFX.

---

## 5. Configuration after deploy

Primary tuning lives in **`Modules/AIConfig.luau`**:

- Worker counts, `NPCsPerWorker`, Heartbeat rate.
- Pathfinding agent size, tween FPS, cull distances.
- Client worker caps if using V3 client multithreading.

Change values through the documented API (`Get` / `Set`) if your project wraps `AIConfig` in reactive proxies.

---

## 6. Bundling for another repository (Deployable workflow)

To produce a **copy-paste bundle** without maintaining duplicate edits in-game:

1. Keep a single canonical engine tree in this repo.
2. When releasing, assemble the desired variant under **`Deployable/`** (or your internal pipeline) with the same internal structure.
3. **Never** copy a **`Characters`** folder from this repository into that bundle; games add their own models.

---

## 7. Post-deployment verification

1. **Playtest in Studio** — Spawn at least one NPC; confirm it appears under `AI_Workspace` and receives a worker tag (`Worker1`, etc.).
2. **MicroProfiler** — Server: look for `AI_Worker_Async` / `AI_Worker_Sync` and behavior labels such as `Rig_UpdateAsync`.
3. **Combat (if configured)** — With two hostile factions in range, confirm `CombatTargetUUID` is set, damage applies, and disengage clears the attribute when the target dies or exceeds `disengageRange`.
4. **Output** — Resolve any missing-package or `WaitForChild` failures from mis-placed `ReplicatedStorage.Packages` modules.

---

## 8. Rollback and versioning

- Tag releases in source control to match `VERSION` and [CHANGELOG.md](../AI%20Engine%20(Non-Knit)/CHANGELOG.md) (Knit and Non-Knit changelogs are maintained in parallel).
- To roll back combat-only changes, remove or comment entries in `CombatByClass`; you do not need to remove `CombatTraitResolver` from Rig unless you are reverting the entire v3.3 behavior package.

---

## 9. Reference documentation

| Topic | Location |
| :--- | :--- |
| Legacy → v3.3 combat merge | [Deployment - Combat Traits v3.3.md](Deployment%20-%20Combat%20Traits%20v3.3.md) |
| Target policies (v3.3.1) | [Deployment - TargetPolicies v3.3.1.md](Deployment%20-%20TargetPolicies%20v3.3.1.md) |
| Architecture overview | `Documents/Docs/Information and API/00-Overview.md` |
| Behaviors API | `08-Behaviors.md` |
| Registry / spawn | `03-Registry.md` |
| Workers | `04-WorkerManager-Server.md`, `05-Worker-Server.md` |
| GlobalBehavior / targeting | `07-GlobalBehavior.md` |
| Factions | `09-FactionModule.md` |
| Health | `10-HealthModule.md` |

---

*Last updated: 2026-03-28 — includes Combat Traits deployment and target identity notes.*
