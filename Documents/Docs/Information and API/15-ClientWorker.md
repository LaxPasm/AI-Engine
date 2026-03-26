# 15 - ClientWorker

> **Source**: `StarterPlayer/StarterPlayerScripts/Controllers/AIController/ClientWorker.client.luau`

ClientWorker is the core rendering script that runs in parallel inside an actor. It manages the entire visual lifecycle of hybrid NPCs assigned to it, including culling, backface skipping, animation prediction, and position interpolation.

### High-Level Loop (ConnectParallel)
The script uses `RunService.RenderStepped:ConnectParallel` to execute its logic. This allows multiple client-side workers to calculate NPC states simultaneously without blocking the main rendering thread.

### Culling Systems
1. **Group Culling**: For NPCs with a spatial group ID (`SGC_ID`), use a randomized, strided EMA (Exponential Moving Average) distance check to toggle whole groups at once.
2. **Batch Culling**: For ungrouped NPCs, check a targeted subset of NPCs per frame (`CullBatchTargetSize`).
3. **Pending Uncull Drip-feed**: To prevent framerate spikes, NPCs are "un-culled" (moved into the workspace) at a controlled rate (`CullGroupUnstageRate`).

### Update Pipeline
For each visible NPC, we apply the following optimizations:
- **Backface Skips**: Skips updates if an NPC is behind the camera's FOV (with a throttle interval).
- **Distance Frame Skip**: Throttles the update frequency linearly based on distance from the player.
- **FPS Budgeting**: Enforces absolute caps on the number of NPCs at high-FPS (60, 30, 15), ensuring stable performance as NPC counts grow.

### Movement & Animation
- **CFrame Prediction**: Calculates where an NPC *should* be based on its server-side velocity and the elapsed time.
- **CFrame Interpolation**: Uses `Lerp` with a configurable smoothness value to transition to the actual server-side position, hiding replication jitter.
- **Animation Math**: Predicts the correct target animation (Idle, Walk, Run) based on velocity and internal movement states.

### Sync Phase
Once calculations are complete, the worker calls `task.synchronize()` to safely modify the data model:
- Updates visual rig parenting (moving to/from `_RigStaging`).
- Applies predicted CFrame via `PivotTo`.
- Starts/Stops/Adjusts speed of animation tracks.

```lua
-- Apply CFrame (Sync Phase)
if Data.PredictedCFrame then
	Data.Rig:PivotTo(Data.PredictedCFrame)
	Data.PredictedCFrame = nil
end
```
