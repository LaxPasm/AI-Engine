# 17 - Client Rendering Pipeline

This document provides a visual and technical breakdown of the AI Engine V3 client-side rendering pipeline.

---

### 1. Main Render Loop (RenderStepped)
Each client worker actor runs this loop every frame. It is split into **Parallel (Async)** and **Serial (Sync)** phases to maximize performance.

```mermaid
flowchart TD
    RS["RenderStepped:ConnectParallel(dt)"] --> A["FrameCounter++"]
    A --> B["Get Camera State"]

    B --> C["PHASE 1: GROUP CULLING"]
    C --> GC["_UpdateGroupCulling()"]

    GC --> D["PHASE 2: BATCH CULLING"]
    D --> BC["_UpdateBatchCulling()"]

    BC --> E["PHASE 3: PENDING UNCULL DRIP"]
    E --> PU["Process Pending Uncull Queue"]

    PU --> F["PHASE 4: VISIBLE NPC UPDATE"]
    F --> VL["Update Visible NPCs (Backface, FPS Skip, Lerp)"]

    VL --> G["PHASE 5: STATS REPORTING"]
    G --> G1["Write to SharedTable"]

    G1 --> H["PHASE 6: SYNC (task.synchronize)"]
    H --> SQ["Apply Parenting, CFrame, and Animations"]
```

---

### 2. Per-NPC Update Pipeline (Parallel)
Every visible NPC goes through this logic tree to determine its rendering state and target CFrame.

```mermaid
flowchart TD
    START["Visible NPC Loop"] --> A["BACKFACE SKIP"]
    A --> E{"Behind Camera FOV?"}
    E -- Yes --> BACKFACE["Skip Update (Throttled)"]
    E -- No --> G["DISTANCE FRAME SKIP"]

    G --> H["Calculate Target FPS based on Distance"]
    H --> P["FPS BUDGET CAP"]
    P --> W["Apply Global FPS Budget Caps (60/30/15)"]

    W --> AA{"Time since last update reached?"}
    AA -- No --> DONE["Skip this frame"]
    AA -- Yes --> BB["ANIMATION PREDICTION"]

    BB --> LL["CFRAME PREDICTION & LERP"]
    LL --> VV["Add to SyncQueue"]
```

---

### 3. Sync Phase (Serial)
The final stage where the calculations are committed to the Roblox data model.

```mermaid
flowchart TD
    SQ["SyncQueue Queue"] --> B["APPLY PARENTING"]
    B --> C{"Parent changed?"}
    C -- Yes --> D["Move Rig (Client_Rigs / Staging)"]
    D --> G["APPLY CFRAME"]
    G --> L["Rig:PivotTo(PredictedCFrame)"]
    L --> O["APPLY ANIMATIONS"]
    O --> T["Play/Stop/Adjust Tracks"]
```
