# 13 - HybridClientController

> **Source**: `StarterPlayer/StarterPlayerScripts/Controllers/AIController/HybridClientController.luau`

HybridClientController is the client-side entry point for the V3 AI Engine. It initializes actor workers, infrastructure folders, and acts as a central hub for logic that doesn't belong within an actor.

### Responsibilities
- **Infrastructure Creation**: Ensures that `ReplicatedStorage/_RigStaging` and `Workspace/Client_Rigs` collections exist.
- **Worker Initialization**: Spawns rendering actors via `ClientWorkerManager`.
- **Assignment Watchdog**: Monitors for tag removals and reassigns NPCs to workers if needed.
- **Performance Gathering**: Aggregates statistics from all parallel workers for debugging and telemetry.

### Watchdog Mechanism
HybridClientController maintains an 8-slot watcher that listens for tag removals. This is a critical safety measure to recover visual rendering for NPCs if they are re-parented or their worker tags are stripped.

```lua
-- Watchdog: Re-assign if RenderingWorker tags are stripped but ghost remains
for i=1, 8 do
	local tagName = "RenderingWorker"..i
	CollectionService:GetInstanceRemovedSignal(tagName):Connect(function(ghost)
		if not ghost.Parent then return end -- NPC was destroyed, ignore
		if not ghost:GetAttribute("IsHybrid") then return end
		-- Re-assign via ClientWorkerManager
	end)
end
```
