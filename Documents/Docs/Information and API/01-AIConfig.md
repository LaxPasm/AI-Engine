# AIConfig — Centralized Configuration

> **Source**: `ReplicatedStorage/AIConfig.luau`  
> **Shared between**: Server and Client

---

## Purpose

AIConfig is the single source of truth for every tunable constant in the AI Engine. It wraps a `ProxyTable` so that settings can be observed reactively — any listener can respond to changes at runtime without polling.

---

## API

```lua
AIConfig:Get(key: string) -> any       -- Read a setting (warns if key missing)
AIConfig:Set(key: string, value: any)  -- Update a setting (warns if key missing)
AIConfig:GetAll() -> {[string]: any}   -- Return full settings table
```

---

## Settings Reference

### Server — Worker Management

| Key | Default | Description |
|-----|---------|-------------|
| `MaxWorkers` | `6` | Maximum server-side Actor threads for AI behavior processing |
| `MaxAI` | `45` | Hard cap on total NPCs across all server workers |
| `RebalanceInterval` | `5` | Seconds between checking worker load imbalance |
| `RebalanceThreshold` | `5` | Minimum NPC difference between heaviest/lightest worker to trigger rebalance |

### Server — Pathfinding (HybridPathfollower)

| Key | Default | Description |
|-----|---------|-------------|
| `WaypointReachedThreshold` | `0.75` | Studs from a waypoint to consider it "reached" |
| `GroundcastInterval` | `0.1` | Seconds between Y-correction raycasts |
| `PathAgentRadius` | `0.6` | Navigation mesh agent radius |
| `PathAgentHeight` | `1.5` | Navigation mesh agent height |
| `PathWaypointSpacing` | `1.2` | Distance between generated waypoints |
| `TweenBaseFPS` | `30` | Tween+ tick rate for visible NPCs |
| `TweenCulledFPS` | `2` | Tween+ tick rate for invisible/culled NPCs |

### Server — Lifecycle

| Key | Default | Description |
|-----|---------|-------------|
| `MainInterval` | `0.5` | High-priority update loop frequency |
| `SecondaryInterval` | `1.5` | Low-priority update loop (InUse timer cleanup) |
| `InUseMinTime` | `15` | Minimum seconds an "InUse"-tagged object stays locked |
| `InUseMaxTime` | `30` | Maximum seconds before forced InUse unlock |
| `WorkerHz` | `19.5` | Target heartbeat frequency for server workers |

### Client — Culling Distances

| Key | Default | Description |
|-----|---------|-------------|
| `MaxClientWorkers` | `4` | Client-side rendering Actor count |
| `CullDistanceDefault` | `500` | Maximum render distance at quality level 10 |
| `CullBatchTargetSize` | `15` | NPCs checked per frame in batch culling |
| `CullBatchMinInterval` | `8` | Minimum frames between batch re-checks |

### Client — Group Culling

| Key | Default | Description |
|-----|---------|-------------|
| `CullGroupSampleSize` | `3` | Members sampled per group for distance estimation |
| `CullGroupCheckInterval` | `25` | Frames between group distance re-evaluations |
| `CullGroupMargin` | `75` | Studs of hysteresis to prevent flickering at boundaries |
| `CullGroupEmaAlpha` | `0.25` | Exponential Moving Average smoothing factor |
| `CullGroupCooldown` | `100` | Minimum frames between state transitions |
| `CullGroupUnstageRate` | `3` | Maximum rigs moved to workspace per frame when uncullling |

### Client — Backface Culling

| Key | Default | Description |
|-----|---------|-------------|
| `CullBackfaceDotThreshold` | `-0.2` | Dot product cutoff (negative = behind camera) |
| `CullBackfaceMinDistSq` | `400` | Minimum distance² to apply backface skipping |

### Client — Frame Skip + FPS Budget

| Key | Default | Description |
|-----|---------|-------------|
| `GraphicsBaseMultiplier` | `1.0` | Global multiplier applied to all quality-scaled distances |
| `CullRangeMultiplier` | `1.0` | Multiplier specifically for cull distance calculations |
| `FrameSkipRangeMultiplier` | `1.0` | Multiplier for frame-skip distance scaling |
| `FrameSkipBaseDistance` | `50` | Distance (studs) at which NPCs run at max FPS |
| `FrameSkipMaxFPS` | `60` | FPS cap for closest NPCs |
| `FrameSkipMinFPS` | `5` | FPS floor for farthest NPCs |
| `ThrottleBackfaceInterval` | `3` | Update interval (frames) for backface-throttled NPCs |
| `HybridSmoothness` | `0.14` | Lerp alpha for CFrame interpolation |
| `DisplacementThreshold` | `0.05` | Minimum movement to trigger CFrame update |
| `BulkMoveEnabled` | `true` | Reserved for future BulkMoveTo batching |

### Client — FPS Budget Tiers

| Key | Default | Description |
|-----|---------|-------------|
| `BudgetMax60FPS` | `20` | First N NPCs rendered at 60 FPS |
| `BudgetMax30FPS` | `50` | Next N NPCs rendered at 30 FPS |
| `BudgetMax15FPS` | `100` | Next N NPCs rendered at 15 FPS |
| _(overflow)_ | — | Remaining NPCs drop to `FrameSkipMinFPS` (5) |

### Legacy Animation System

| Key | Default | Description |
|-----|---------|-------------|
| `AnimCullDistance` | `1000` | Legacy: Max distance for animation updates |
| `AnimUpdateInterval` | `0.04` | Legacy: Seconds between animation ticks (~25 FPS) |
| `AnimLoadScanInterval` | `1.5` | Legacy: Seconds between workspace scans for new models |

### Health System

| Key | Default | Description |
|-----|---------|-------------|
| `AllowFriendlyFire` | `false` | If true, same-faction entities can damage each other |

---

## Quality Multiplier

The client dynamically scales all distances based on the user's graphics quality level:

```lua
quality = UserGameSettings.SavedQualityLevel.Value  -- 0 to 10

if quality == 0 then   -- Auto
    baseMult = 1.0
else
    baseMult = 0.3 + (0.7 × (quality - 1) / 9)
end

CurrentQualityMultiplier = baseMult × GraphicsBaseMultiplier
```

At **quality 1** (lowest), the multiplier is `0.3` — culling distances shrink to 30% of their configured values, and FPS budgets tighten proportionally.  
At **quality 10** (highest), the multiplier approaches `1.0` — full visual fidelity.
