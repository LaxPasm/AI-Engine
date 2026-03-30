# GlobalBehavior — Shared NPC Utilities

> **Source**: `ServerScriptService/AI Engine/Packages/GlobalBehavior.luau`

---

## Purpose

GlobalBehavior provides common utility functions used by all per-type Behavior modules. It centralizes target detection, line-of-sight checks, FOV calculations, and damage dealing — all of which are faction-aware.

---

## API

```lua
BehaviorModule:ComprehendTarget(NPC, Target, Data) -> number?
BehaviorModule:AlertRegion(NPC, Enemy, Radius, Ignores, TagName?) -> {Instance}
BehaviorModule:ReturnTargetsInRange(NPC, Range, Ignores, TargetTags, maxCandidates?) -> {Instance}
BehaviorModule:InLOS(Sender, StartPosition, Target, Range) -> boolean
BehaviorModule:IsInFOV(Sender, FOV, Target, Debug?) -> boolean
BehaviorModule:GenerateSerial() -> string
BehaviorModule:ReturnNormalTable(SharedTable) -> table
BehaviorModule:DealDamage(attacker, target, amount)
BehaviorModule:DebugFOV(SenderRoot, FOV, inFOV)
```

---

## Target Detection

### AlertRegion
Finds all hostile entities within a radius using **SpatialGrid** queries:

```lua
local enemies = BehaviorModule:AlertRegion(NPC, Enemy, 50, {"Stasis"}, "AI")
```

Filter chain:
1. SpatialGrid:QueryRadius (O(1) cell lookup)
2. Must have the specified tag (default: `"AI"`)
3. Must not be self
4. Must not have any ignore tags
5. **Must be hostile** (via FactionModule:IsHostile)

### ReturnTargetsInRange
Similar to AlertRegion but returns **prioritized, faction-scored** results:

```lua
local targets = BehaviorModule:ReturnTargetsInRange(NPC, 100, {"Stasis", "CleanUp"}, {"AI", "AutoShoot"}, 16)
```

Optional fifth argument **`maxCandidates`** (number, default **3**): how many instances to return after sorting.

Scoring: `Priority = Distance / |RelationshipLevel|`
Lower scores = higher priority.

---

## Line of Sight

`InLOS(Sender, StartPosition, Target, Range)`:

1. Early exit if distance > Range, sender == target, or target in Stasis
2. Create RaycastParams excluding: Sender, InvisibleWalls, all other AI, all Player characters, all Debug parts
3. Fire ray from StartPosition toward target
4. Returns `true` only if the first hit is a descendant of the Target

---

## Field of View

`IsInFOV(Sender, FOV, Target, Debug)`:

1. Calculate dot product between sender's LookVector and direction to target
2. Compare against `cos(FOV / 2)` threshold
3. Full 360° FOV always returns true
4. Optional debug mode creates visible cone parts attached to the sender

---

## Damage

`DealDamage(attacker, target, amount)` delegates to `HealthModule:ApplyDamage`, which handles:
- Invincibility checks
- Friendly fire via FactionModule
- Attribute-based HP for Hybrid NPCs
- Humanoid-based HP for Legacy NPCs

---

## Serial Generation

`GenerateSerial()` creates unique 5-digit NPC names by:
1. Generate random 5-digit string
2. Check for collision in `AI_Workspace`
3. Retry until unique
