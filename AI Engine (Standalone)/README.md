# AI Engine (Standalone)

A highly optimized, multi-threaded AI Engine for Roblox, extracted as a clean slate for any project.

## Installation / Setup

1. **Drop this folder** into `ServerScriptService`.
2. **ReplicatedStorage Packages:** You MUST use a package manager (like Wally) or place the following required libraries in `ReplicatedStorage.Packages`:
   - `Trove`
   - `ShortUUID`
   - `Timer`
   - `Promise`
   - `TaskQueue`
   - `Tween+` (or `TweenPlus`)
3. **Workspace Setup:**
   - Create a Folder named `AI_Workspace` in `Workspace`. This is where all AI parts/models will spawn, and it is dynamically excluded from raycasts for pathing.
4. **Characters Setup:**
   - Create a Folder named `Characters` inside the `AI Engine (Standalone)` folder.
   - Place your AI Model (e.g., rigid models or just parts for Hybrid rigs) inside `Characters`. The name of the model must match your Behavior class name (e.g., `ExampleNPC`).

## Booting the Engine

### Standalone (No Knit)
From your game's server init script (or directly via the included script):
```lua
-- Simply require AIEngineBootstrap.server.luau or mirror its contents in your boot sequence.
local AIService = require(ServerScriptService["AI Engine (Standalone)"].Modules.AIService)
-- Call AIService:SpawnAI(...)
```

### With Knit
Require `KnitAdapter.luau` in your Knit services initialization step. It wraps the internal `AIService` into a proper Knit service.
```lua
require(ServerScriptService["AI Engine (Standalone)"].KnitAdapter)
-- Later: local AIService = Knit.GetService("AIService")
```

## Creating a new NPC Behavior

1. Duplicate the `Packages/Behavior/ExampleNPC` folder (and rename it to your new NPC type, e.g., `Bandit`).
2. Inside `Bandit/init.luau`, you must implement the 6 core methods:
   - `Spawn(Character, Position, TruePosition, Args, npcTrove)`
   - `Despawn(Character)`
   - `StasisAI(NPC, Active, HardStasis)`
   - `WipePathfindingData(NPC)`
   - `UpdateAsync(NPC, dt)` - Runs in a parallel Actor context. Do raycasts and logic here using `SharedTableRegistry`.
   - `UpdateSync(NPC, dt)` - Runs in serial physics context. Drive HybridPathfollower and handle events here.
3. Ensure the `Bandit` Model or Part exists in `AI Engine (Standalone)/Characters/Bandit`.
4. Spawn it: `AIService:SpawnAI(CharactersFolder.Bandit, Vector3.new(0,10,0), false, { Hybrid = true })`
