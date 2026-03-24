# AI Engine v1.1.0 Deployment Guide: FPS Budgeting & Throttling

This update introduces **First-Come-First-Serve (FCFS) FPS Budgeting** for NPC rendering. This optimizes performance in dense areas (e.g., SGCs) by limiting the number of NPCs that can update at high frame rates simultaneously.

## Update Contents
The ready-to-deploy bundle is located at:
`Deployable\AI Engine (Knit Bundle)`

### Core Changes:
- **HybridClientController.luau**: Implements the automatic FPS throttling buckets based on registry index.
- **AIConfig.luau**: Refactored with `ProxyTable` and new Budget constants for reactive configuration.
- **Packages/ProxyTable.luau**: Added to the core package library to support reactive settings.

## Deployment Steps

1. **Backup Target Repository**: Ensure your project is in a clean state (e.g., commit existing changes).
2. **Apply the Bundle**:
   - Copy all folders from `Deployable\AI Engine (Knit Bundle)\` into your target repository's AI Engine root.
   - **Overwrite all files** when prompted. 
3. **Verify ProxyTable**:
   - Confirm that `ProxyTable.luau` is located in your `ReplicatedStorage.Packages` folder (or your project's equivalent package directory).

## New Configuration Settings
In `AIConfig.luau`, you can now fine-tune the high-density FPS buckets:

| Setting | Default | Description |
| :--- | :--- | :--- |
| `BudgetMax60FPS` | 20 | Maximum NPCs allowed to render at 60 FPS (highest priority slots 1-20). |
| `BudgetMax30FPS` | 50 | Next 50 NPCs allowed at 30 FPS (slots 21-70). |
| `BudgetMax15FPS` | 100 | Next 100 NPCs allowed at 15 FPS (slots 71-170). |

## 🌟 Intelligent Scaling (Roblox Graphics Quality)
To ensure the best experience on low-end devices while leveraging the power of high-end PCs, the FPS budgets now **automatically scale** based on the user's Roblox Saved Quality Level:
- **Graphics Level 1:** Budgets are scaled down to ~30% (e.g., 6 NPCs at 60 FPS).
- **Graphics Level 10:** Budgets are at their full 100% capacity.

This behavior is baked directly into the `HybridClientController` and requires no additional configuration.

## Post-Deployment Verification
1. Open your game in Studio.
2. Enable the `NPC_Cull_Debug` attribute in **Workspace**.
3. Select an NPC and toggle its `ShowFrameData` attribute to **true**.
4. Observe the **Target FPS** in the Billboard GUI while standing near a large group:
   - Close NPCs in the first 20 slots should reach **60 FPS**.
   - Close NPCs beyond the first 20 slots should be capped at **30 FPS**.
   - NPCs beyond the 70th slot should be capped at **15 FPS**.
5. Verify that killing an NPC "promotes" the next NPC in line to a higher FPS bucket.
