# 14 - ClientWorkerManager

> **Source**: `StarterPlayer/StarterPlayerScripts/Controllers/AIController/ClientWorkerManager.luau`

ClientWorkerManager controls the lifecycle of parallel rendering actors on the client. It is responsible for spawning actors, assigning NPCs to them based on current load, and managing performance statistics.

### Key Functionality
- **Actor Spawning**: Spawns up to `MaxClientWorkers` (from `AIConfig`) as actors in a dedicated folder.
- **Load Balancing**: When an NPC is assigned, it counts the current tags per worker and picks the least loaded one.
- **Idempotent Assignment**: Before assigning, it checks if an NPC is already correctly tagged/attributed to a valid worker to prevent redundant updates.
- **Statistics Initialization**: Creates and registers the `AI_ClientStats` SharedTable, which actors use to communicate performance metrics to the main thread.

### Assignment Flow
When `AssignWorker(npc)` is called:
1. Verify the NPC is a valid `IsHybrid` type.
2. Iterate all available `RenderingWorker` instances.
3. Calculate current load (# of tagged NPCs) for each.
4. Select the worker with the minimum load.
5. Apply the `RenderingWorkerN` tag and `RenderingWorker` attribute to the ghost NPC.

```lua
-- Find actor with the least load
for _, worker in ipairs(Workers) do
	local loadCount = #CollectionService:GetTagged(worker.Name)
	if loadCount < leastLoad then
		leastLoad = loadCount
		targetWorker = worker
	end
end
```
