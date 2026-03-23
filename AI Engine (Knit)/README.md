# AI Engine (Knit)

A highly optimized, multi-threaded AI Engine for Roblox. Knit-native — `KnitAdapter.luau` is the sole entry point.

## Installation / Setup

1. **Drop this folder** into `ServerScriptService`.
2. **ReplicatedStorage Packages:** You MUST use a package manager (like Wally) or place the following required libraries in `ReplicatedStorage.Packages`:
   - `Knit`
   - `Trove`
   - `ShortUUID`
   - `Timer`
   - `Promise`
   - `TaskQueue`
   - `Tween+` (or `TweenPlus`)
3. **Workspace Setup:**
   - Create a Folder named `AI_Workspace` in `Workspace`. This is where all AI parts/models will spawn, and it is dynamically excluded from raycasts for pathing.
4. **Characters Setup:**
   - Create a Folder named `Characters` inside the `AI Engine (Knit)` folder.
   - Place your AI Model (e.g., rigid models or just parts for Hybrid rigs) inside `Characters`. The name of the model must match your Behavior class name (e.g., `ExampleNPC`).

## Booting the Engine

Require `KnitAdapter.luau` in your Knit services initialization step (e.g., `KnitServicing.server.luau`):

```lua
require(ServerScriptService["AI Engine (Knit)"].KnitAdapter)
-- Later, anywhere in your game:
local AIService = Knit.GetService("AIService")
AIService:SpawnAI(...)
```

> **Note:** If you are NOT using Knit, use `AI Engine (Non-Knit)` instead.

## Creating a new NPC Behavior

1. Duplicate the `Packages/Behavior/ExampleNPC` folder (and rename it to your new NPC type, e.g., `Bandit`).
2. Inside `Bandit/init.luau`, you must implement the 6 core methods:
   - `Spawn(Character, Position, TruePosition, Args, npcTrove)`
   - `Despawn(Character)`
   - `StasisAI(NPC, Active, HardStasis)`
   - `WipePathfindingData(NPC)`
   - `UpdateAsync(NPC, dt)` - Runs in a parallel Actor context. Do raycasts and logic here using `SharedTableRegistry`.
   - `UpdateSync(NPC, dt)` - Runs in serial physics context. Drive HybridPathfollower and handle events here.
3. Ensure the `Bandit` Model or Part exists in `AI Engine (Knit)/Characters/Bandit`.
4. Spawn it: `AIService:SpawnAI(CharactersFolder.Bandit, Vector3.new(0,10,0), false, { Hybrid = true })`
