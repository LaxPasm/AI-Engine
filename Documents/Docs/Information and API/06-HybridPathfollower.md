# HybridPathfollower — Ghost Movement System

> **Source**: `ServerScriptService/AI Engine/Modules/HybridPathfollower.luau`

---

## Purpose

HybridPathfollower is the server-side movement engine for hybrid NPCs. It computes paths via `PathfindingService`, then smoothly moves the invisible ghost part along those paths using **Tween+** (a custom tweening library). The client sees only the replicated CFrame changes and produces visual smoothing independently.

---

## API

```lua
local follower = HybridPathfollower.new(GhostPart: BasePart, WalkSpeedOffset: number?)
follower:MoveTo(TargetPosition: Vector3) -> boolean
follower:Update(deltaTime: number)
follower:Stop()
follower:Destroy()
```

---

## Architecture

```mermaid
flowchart TD
    A["Behavior calls follower:MoveTo(targetPos)"] --> B{"Target basically same as last?"}
    B -- "< 2 studs" --> C["Return false — throttled"]
    B -- No --> D["Cancel any active tween"]
    D --> E["Submit to PathcheckingQueue"]
    E --> F["TaskQueue processes asynchronously"]
    F --> G["PathfindingService:CreatePath + ComputeAsync"]
    G --> H{"Path succeeded?"}
    H -- No --> I["Reject → Stop()"]
    H -- Yes --> J["Set MovementState = 'Moving'"]
    J --> K["Fire AIEventBus.PathStarted"]
    K --> L["Start waypoint chain from index 2"]
    L --> M["_advanceWaypoints(currentIndex)"]
```

---

## Waypoint Chain

Each waypoint is traversed using Tween+:

```mermaid
flowchart TD
    A["_advanceWaypoints(idx)"] --> B{"idx > total waypoints?"}
    B -- Yes --> C["Stop() — path complete"]
    B -- No --> D["Build segment: fromCF → toCF"]
    D --> E["Calculate tween duration = distance / walkSpeed"]
    E --> F{"Distance < WaypointReachedThreshold?"}
    F -- Yes --> G["Skip directly to onComplete"]
    F -- No --> H["_tweenSegment(fromCF, toCF, speed, onComplete)"]
    H --> I["Snap ghost to fromCF"]
    I --> J{"Ghost is culled?"}
    J -- Yes --> K["FPS = TweenCulledFPS (2)"]
    J -- No --> L["FPS = TweenBaseFPS (30)"]
    K --> M["Create Tween+, Start()"]
    L --> M
    M --> N["task.delay(tweenTime) → onComplete"]
    N --> O["Snap to exact toCF"]
    O --> P["Advance: _advanceWaypoints(idx + 1)"]
```

### Dynamic FPS Throttling
When the ghost's `Culled` attribute is `true` (set by server-side culling or game logic), the tween tick rate drops from **30 FPS** to **2 FPS**, significantly reducing server compute for invisible movement.

---

## Ground Snapping

During movement, `follower:Update(dt)` is called every sync frame to perform Y-correction:

1. Raycast downward from 0.6 studs above the ghost
2. If ground is hit, snap the ghost's Y to the surface
3. Rate-limited by `GroundcastInterval` (0.1s)

This ensures the ghost adheres to terrain elevation changes without needing to encode Y data into every waypoint.

---

## Path Computation Queue

Path computations are batched through a `TaskQueue` to avoid flooding PathfindingService:

```lua
PathcheckingQueue = TaskQueue.new(function(batch)
    for each request in batch:
        if not cancelled and ghost still exists:
            Path:ComputeAsync(start, target)
            if success → Resolve(waypoints)
            else → Reject(error)
end)
```

Each `MoveTo()` call creates a **Promise** that can be cancelled if a new `MoveTo()` arrives before computation completes.

---

## Lifecycle Management

- Only **one** HybridPathfollower instance exists per ghost. If a second `.new()` is called for the same ghost, the previous one is destroyed.
- `Destroy()` stops all movement, cancels promises, and clears the ActiveFollowers entry.
- The `_segmentThread` (task.delay) is always cancelled before starting a new tween to prevent ghost stacking.
