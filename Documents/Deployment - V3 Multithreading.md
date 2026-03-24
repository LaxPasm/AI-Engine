# AI Engine v3.0.0 Deployment Guide: Client Multithreading

This major update (V3) introduces **Client-Side Parallel Luau** to the AI Engine. npc math, culling, and animation state management are now distributed across multiple CPU threads using a worker-actor model, identical to the server-side architecture.

## Update Contents
The ready-to-deploy bundle is updated to include the new multithreading components.

### Core Changes:
- **ClientWorkerManager.luau**: New module in `Client/` that manages the spawning and load-balancing of client Actors.
- **ClientWorker.client.luau**: New script in `Data/` (used as a template) that runs the `RenderStepped:ConnectParallel` loop.
- **HybridClientController.luau**: Refactored as a lightweight orchestrator that delegates tasks to `ClientWorkerManager`.
- **AIConfig.luau**: Added `MaxClientWorkers` setting.

## Deployment Steps

1. **Backup Target Repository**: Ensure your project is in a clean state.
2. **Apply the Bundle**:
   - Copy `AI Engine (Shared)/Client/ClientWorkerManager.luau` to your project's `Client` directory.
   - Copy `AI Engine (Shared)/Data/ClientWorker.client.luau` to your project's `Data` directory.
   - Overwrite `HybridClientController.luau` and `AIConfig.luau` with the latest versions.
3. **Initialize Workers**:
   - The `HybridClientController` now automatically calls `ClientWorkerManager:Start()` during initialization.
   - Ensure the `_RigStaging` folder and `Client_Rigs` folder are correctly handled (the engine creates them automatically if missing).

## New Configuration Settings
In `AIConfig.luau`, you can now control the thread count:

| Setting | Default | Description |
| :--- | :--- | :--- |
| `MaxClientWorkers` | 4 | Number of parallel Actor threads to spawn for client-side processing. Increase for complex games with many NPCs. |

## 🌟 Parallel Orchestration logic
The engine now uses two distinct phases in every frame:
1. **Async Phase (Parallel)**: Heavy distance math, spatial group culling, and CFrame prediction run concurrently across all `MaxClientWorkers`.
2. **Sync Phase (Serial)**: The engine synchronizes with the main thread to apply physics (`PivotTo`), parenting, and animation playback.

## Post-Deployment Verification
1. Open your game in Studio.
2. Open the **MicroProfiler** (`Ctrl+F6`).
3. Pause the profiler and look for concurrent bars labeled `ClientWorker_Async` underneath the `RenderStepped` frame.
4. Verify that NPCs are properly assigned to workers by checking the `ClientWorker` attribute on active `GhostParts` in `AI_Workspace`.
5. Check the output for any `PreparingRig` or `MountRig` errors.

## Internal Hooks
If you use custom appearance scripts, ensure they listen to the `HybridRigMountingEvent` in `ReplicatedStorage`. The `HybridClientController.OnRigMounting` BindableEvent now automatically bridges across Actor boundaries.
