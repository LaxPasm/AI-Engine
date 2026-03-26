# Client NPC Rendering Pipeline — Complete Flowchart

> Full architecture of the V3 multithreaded AI Engine client rendering system.
> Source files analyzed:
> - [ClientWorker.client.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/StarterPlayer/StarterPlayerScripts/Controllers/AIController/ClientWorker.client.luau)
> - [ClientWorkerManager.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/StarterPlayer/StarterPlayerScripts/Controllers/AIController/ClientWorkerManager.luau)
> - [HybridClientController.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/StarterPlayer/StarterPlayerScripts/Controllers/AIController/HybridClientController.luau)
> - [AIController.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/StarterPlayer/StarterPlayerScripts/Controllers/AIController/AIController.luau)
> - [CivilianRigHooksController.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/StarterPlayer/StarterPlayerScripts/Controllers/AIController/CivilianRigHooksController.luau)
> - [AIConfig.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/ReplicatedStorage/AIConfig.luau)

---

## 1. Bootstrap & Worker Spawning

```mermaid
flowchart TD
    A["🚀 HybridClientController:KnitStart()"] --> B["Create infrastructure folders"]
    B --> B1["ReplicatedStorage/_RigStaging"]
    B --> B2["Workspace/Client_Rigs"]
    B --> B3["ReplicatedStorage/HybridRigMountingEvent"]
    B --> C["ClientWorkerManager:Start()"]
    C --> D["Create PlayerScripts/AI_RenderingWorkers folder"]
    D --> E["Initialize SharedTable 'AI_ClientStats'"]
    E --> F{"For i = 1..MaxClientWorkers (4)"}
    F --> G["Create Actor 'RenderingWorkerN'"]
    G --> H["Clone ClientWorker script into Actor"]
    H --> I["Enable script → Worker boots in parallel thread"]
    I --> F

    A --> J["AI_Workspace.ChildAdded listener"]
    J --> K{"child has IsHybrid attr?"}
    K -- Yes --> L["ClientWorkerManager:AssignWorker()"]
    K -- No --> M["Ignored"]

    A --> N["Process existing AI_Workspace children"]
    N --> O{"Has any RenderingWorker tag?"}
    O -- No --> L
    O -- Yes --> P["Skip — already assigned"]

    A --> Q["Watchdog: tag removal listeners for Worker1..8"]
    Q --> R{"Tag stripped but ghost still exists?"}
    R -- Yes --> S["task.defer → re-assign via AssignWorker"]
    R -- No --> T["Ignore — NPC destroyed"]
```

---

## 2. Worker Assignment (Load Balancing)

```mermaid
flowchart TD
    A["ClientWorkerManager:AssignWorker(npc)"] --> B{"npc has IsHybrid?"}
    B -- No --> Z["Return — not a hybrid NPC"]
    B -- Yes --> C{"Workers running?"}
    C -- No --> Y["Warn: no workers"]
    C -- Yes --> D["Iterate all Actors"]
    D --> E["Count CollectionService tags per worker"]
    E --> F["Pick worker with LEAST load"]
    F --> G{"Already assigned to valid worker?"}
    G -- Yes --> H["Return — idempotent skip"]
    G -- No --> I["CollectionService:AddTag(npc, workerName)"]
    I --> J["npc:SetAttribute('RenderingWorker', workerName)"]
```

---

## 3. ClientWorker Lifecycle — MountRig

```mermaid
flowchart TD
    A["CollectionService tag added → GhostPart"] --> B{"Has 'IsHybrid' attr?"}
    B -- No --> Z["Ignore"]
    B -- Yes --> C["MountRig(GhostPart)"]
    C --> D{"Already in ActiveRigs OR PreparingRig?"}
    D -- Yes --> Z2["Return — prevent double-mount"]
    D -- No --> E["Set PreparingRig = true"]
    E --> F["Read Type, ModelName attrs"]
    F --> G["Find SourceRig in ReplicatedStorage/Characters/{Type}"]
    G --> H{"SourceRig found?"}
    H -- No --> I["Warn + clear PreparingRig"]
    H -- Yes --> J["task.spawn clone + setup"]

    J --> K["Clone SourceRig → VisualRig"]
    K --> L["For all BaseParts: CanCollide=false, Massless=true, CastShadow=false, Anchor root only"]
    L --> M["Parent VisualRig → _RigStaging"]
    M --> N["Fire HybridRigMountingEvent (game hooks)"]
    N --> O["ScaleTo(RigScale attr or 1)"]
    O --> P{"GhostPart still exists?"}
    P -- No --> Q["Destroy VisualRig"]
    P -- Yes --> R["Load Humanoid + Animator"]
    R --> S["Load animation tracks: Idle, Walk, Run, Death"]
    S --> T["PivotTo(GhostPart.CFrame) — initial placement"]
    T --> U["Create data record in ActiveRigs"]

    U --> V{"RenderNPC == false?"}
    V -- Yes --> W["Stay staged — no culling registration"]
    V -- No --> X{"NoCulling == true?"}
    X -- Yes --> X1["addToVisible() immediately"]
    X -- No --> Y{"Has SGC_ID?"}
    Y -- Yes --> Y1["registerToGroup(sgcId)"]
    Y -- No --> Y2["addToBatch()"]

    U --> AA["Connect attribute watchers via Trove"]
    AA --> AB["Culled attr → HiddenByCulled toggle"]
    AA --> AC["SGC_ID attr → migrateCullingStrategy"]
    AA --> AD["WalkSpeed attr → update data"]
    AA --> AE["MovementState attr → update data"]
    AA --> AF["RenderNPC attr → show/hide toggle"]
```

---

## 4. Main Render Loop (RenderStepped — Parallel)

This is the core loop running in each ClientWorker Actor every frame.

```mermaid
flowchart TD
    RS["⚡ RenderStepped:ConnectParallel(dt)"] --> A["FrameCounter++"]
    A --> B["Get camPos, camLookVector"]

    B --> C["═══ PHASE 1: GROUP CULLING ═══"]
    C --> GC["_UpdateGroupCulling(camPos)"]

    GC --> D["═══ PHASE 2: BATCH CULLING ═══"]
    D --> BC["_UpdateBatchCulling(camPos)"]

    BC --> E["═══ PHASE 3: PENDING UNCULL DRIP ═══"]
    E --> PU{"PendingCount > 0?"}
    PU -- No --> F
    PU -- Yes --> PU1["Process up to GROUP_UNSTAGE_RATE (3) rigs"]
    PU1 --> PU2["Set IsCulled = false"]
    PU2 --> PU3{"RenderNPC != false?"}
    PU3 -- Yes --> PU4["addToVisible()"]
    PU3 -- No --> PU5["Skip"]
    PU4 --> F
    PU5 --> F

    F["═══ PHASE 4: VISIBLE NPC UPDATE ═══"] --> VL["For each rig in VisibleRigs"]
    VL --> VP["Per-NPC update pipeline (see §5)"]

    VP --> G["═══ PHASE 5: STATS REPORTING ═══"]
    G --> G1["Write to WorkerStats SharedTable"]

    G1 --> H["═══ PHASE 6: SYNC (task.synchronize) ═══"]
    H --> SQ["Process SyncQueue serially (see §7)"]
    SQ --> I["table.clear(SyncQueue + SyncRegistryIndex)"]
```

---

## 5. Per-Visible-NPC Update Pipeline (Parallel Phase)

Every NPC in `VisibleRigs` goes through this decision tree each frame:

```mermaid
flowchart TD
    START["For NPC #i in VisibleRigs"] --> A{"GhostPart + Data + Rig valid?"}
    A -- No --> SKIP["continue — orphaned entry"]
    A -- Yes --> B{"IsDead?"}
    B -- Yes --> SKIP
    B -- No --> C["Calculate velocity, toGhost, distSq"]

    C --> D["═══ BACKFACE SKIP ═══"]
    D --> E{"toGhost·camLookVector < DOT_THRESHOLD (-0.2)\nAND distSq > BackfaceMinDistSq × QualityMult²?"}
    E -- Yes --> F{"(FrameCounter + i) % ThrottleBackfaceInterval ≠ 0?"}
    F -- Yes --> BACKFACE["⏭️ backfaceSkips++ → continue (SKIP THIS FRAME)"]
    F -- No --> G["Allowed through on throttle frame"]
    E -- No --> G

    G --> H["═══ DISTANCE-BASED FRAME SKIP ═══"]
    H --> I["actualDist = √distSq"]
    I --> J["scaledBaseDist = FrameSkipBaseDistance × RangeMult × QualityMult"]
    J --> K{"actualDist > scaledBaseDist?"}
    K -- Yes --> L["targetFPS = MaxFPS × (scaledBaseDist / actualDist)"]
    K -- No --> M["targetFPS = FrameSkipMaxFPS (60)"]
    L --> N["Clamp: targetFPS = max(FrameSkipMinFPS (5), targetFPS)"]
    M --> N

    N --> O["═══ FPS BUDGET CAP ═══"]
    O --> P{"NPC index i ≤ BudgetMax60FPS (20)?"}
    P -- Yes --> Q["budgetCap = 60"]
    P -- No --> R{"i ≤ Budget60 + Budget30 (70)?"}
    R -- Yes --> S["budgetCap = 30"]
    R -- No --> T{"i ≤ Budget60 + Budget30 + Budget15 (170)?"}
    T -- Yes --> U["budgetCap = 15"]
    T -- No --> V["budgetCap = FrameSkipMinFPS (5)"]
    Q --> W["targetFPS = min(targetFPS, budgetCap)"]
    S --> W
    U --> W
    V --> W

    W --> X["═══ TIME ACCUMULATOR ═══"]
    X --> Y["targetInterval = 1 / targetFPS"]
    Y --> Z["TimeSinceLastUpdate += dt"]
    Z --> AA{"TimeSinceLastUpdate ≥ targetInterval?"}
    AA -- No --> DONE["Skip update this frame"]
    AA -- Yes --> BB["passedTime = TimeSinceLastUpdate; reset to 0"]

    BB --> CC["═══ ANIMATION PREDICTION ═══"]
    CC --> DD["lerpAlpha = clamp(passedTime / HybridSmoothness, 0, 1)"]
    DD --> EE{"MovementState == 'Moving' OR velocity > 0.5?"}
    EE -- Yes --> FF{"WalkSpeed > 16?"}
    FF -- Yes --> GG["TargetAnim = 'Run'"]
    FF -- No --> HH["TargetAnim = 'Walk'"]
    EE -- No --> II["TargetAnim = 'Idle'"]
    GG --> JJ["PendingAnimSpeed = WalkSpeed / 16"]
    HH --> JJ
    II --> KK["PendingAnimSpeed = 1"]

    JJ --> LL["═══ CFRAME PREDICTION ═══"]
    KK --> LL
    LL --> MM["predictedCFrame = currentPivot + (velocity × passedTime)"]
    MM --> NN{"First frame (Initialized flag)?"}
    NN -- Yes --> OO{"displacement < DisplacementThreshold (0.05)?"}
    OO -- Yes --> PP["skipMovement = true"]
    OO -- No --> QQ["PredictedCFrame = GhostPart.CFrame (snap)"]
    NN -- No --> RR["PredictedCFrame = predictedCFrame:Lerp(GhostPart.CFrame, lerpAlpha)"]

    PP --> SS{"Not skipMovement OR Initialized?"}
    QQ --> TT["Clear Initialized flag"]
    RR --> TT
    SS -- Yes --> TT
    SS -- No --> UU["Skip CFrame write"]

    TT --> VV["Add to SyncQueue if not already queued"]
    UU --> VV
```

---

## 6. Culling Systems Detail

### 6a. Group Culling (`_UpdateGroupCulling`)

```mermaid
flowchart TD
    A["Round-robin: advance GroupCursor"] --> B["Select next CullGroup by sgcId"]
    B --> C{"Group exists + has members?"}
    C -- No --> Z["Return"]
    C -- Yes --> D{"Frames since last check ≥ GROUP_CHECK_INTERVAL (25)?"}
    D -- No --> Z
    D -- Yes --> E["Sample up to GROUP_SAMPLE_SIZE (3) members"]
    E --> F["Strided sampling with random offset"]
    F --> G["Find minimum squared distance to camera"]
    G --> H["EMA smooth: SmoothedSqDist += α × (new - old)"]
    H --> I["Propagate LastSqDist to ALL group members"]

    I --> J["Calculate cullDist with multipliers"]
    J --> K["farSq = (cullDist + GROUP_MARGIN)²"]
    J --> L["nearSq = (cullDist - GROUP_MARGIN)²"]

    K --> M{"Cooldown expired? (frames since last change ≥ GROUP_CULL_COOLDOWN (100))"}
    L --> M
    M -- No --> Z2["No state change allowed"]
    M -- Yes --> N{"Current state?"}

    N -- "Visible + sqDist > farSq" --> O["🔴 CULL GROUP"]
    O --> O1["Set CullState = true"]
    O1 --> O2["For all members: IsCulled = true"]
    O2 --> O3["removeFromVisible() each member"]
    O3 --> O4["Clear any PendingUncull entries"]

    N -- "Culled + sqDist < nearSq" --> P["🟢 UNCULL GROUP (queued)"]
    P --> P1["Set CullState = false"]
    P1 --> P2["For all members: add to PendingUncull"]
    P2 --> P3["Drip-fed at GROUP_UNSTAGE_RATE (3) per frame"]

    N -- "No threshold crossed" --> Q["Maintain current state"]
```

### 6b. Batch Culling (`_UpdateBatchCulling`)

```mermaid
flowchart TD
    A["Check up to BATCH_TARGET_SIZE (15) NPCs per frame"] --> B["Advance BatchCursor (round-robin)"]
    B --> C["Select ghost = BatchedRigs[cursor]"]
    C --> D{"Ghost + Parent valid?"}
    D -- No --> E["removeFromBatch() → re-adjust cursor"]
    D -- Yes --> F{"Data + Rig valid?"}
    F -- No --> G["continue"]
    F -- Yes --> H["Calculate cullDistSq × CullRangeMultiplier² × QualityMult²"]
    H --> I["offset = ghost.Position - camPos"]
    I --> J["sqDist = offset·offset"]
    J --> K{"sqDist > adjusted cullDistSq?"}

    K -- "Yes → CULLED" --> L{"Was previously visible?"}
    L -- Yes --> M["removeFromVisible()"]
    L -- No --> N["Already culled — no-op"]

    K -- "No → VISIBLE" --> O["addToVisible()"]
```

### 6c. Visibility Registry

```mermaid
flowchart TD
    subgraph "addToVisible(ghost)"
        AV1{"Data exists?"}
        AV1 -- No --> AVX["Return"]
        AV1 -- Yes --> AV2{"RenderNPC == false?"}
        AV2 -- Yes --> AVX
        AV2 -- No --> AV3{"Already in VisibleRegistryIndex?"}
        AV3 -- Yes --> AVX
        AV3 -- No --> AV4["Insert into VisibleRigs array"]
        AV4 --> AV5["Set TargetParent = Client_Rigs"]
        AV5 --> AV6["Add to SyncQueue"]
    end

    subgraph "removeFromVisible(ghost)"
        RV1{"In VisibleRegistryIndex?"}
        RV1 -- No --> RVX["Return"]
        RV1 -- Yes --> RV2["Swap-remove from VisibleRigs"]
        RV2 --> RV3["Set TargetParent = _RigStaging"]
        RV3 --> RV4["Set PendingAnimStop = true"]
        RV4 --> RV5["Add to SyncQueue"]
    end
```

---

## 7. Sync Phase (Serial — `task.synchronize()`)

```mermaid
flowchart TD
    SQ["For each GhostPart in SyncQueue"] --> A{"Data + Rig valid?"}
    A -- No --> SKIP["continue"]
    A -- Yes --> B["═══ PARENTING ═══"]

    B --> C{"TargetParent set AND Rig.Parent ≠ TargetParent?"}
    C -- Yes --> D["Rig.Parent = TargetParent"]
    D --> E{"Moved to _RigStaging?"}
    E -- Yes --> F["Stop current track, clear anim state"]
    E -- No --> G["Rig is now in Client_Rigs (visible)"]
    C -- No --> G

    G --> H{"Rig.Parent ≠ Client_Rigs?"}
    H -- Yes --> SKIP2["continue — not visible"]
    H -- No --> I{"IsDead?"}
    I -- Yes --> SKIP2
    I -- No --> J["═══ APPLY CFRAME ═══"]

    J --> K{"PredictedCFrame set?"}
    K -- Yes --> L["Rig:PivotTo(PredictedCFrame)"]
    L --> M["Clear PredictedCFrame"]
    K -- No --> N["No CFrame update"]

    M --> O["═══ APPLY ANIMATIONS ═══"]
    N --> O

    O --> P{"PendingAnimStop?"}
    P -- Yes --> Q["Stop current track, clear state"]
    P -- No --> R["Check PendingAnimName"]

    Q --> R
    R --> S{"PendingAnimName set?"}
    S -- No --> END["Done for this NPC"]
    S -- Yes --> T{"AnimName changed from current?"}

    T -- Yes --> U["Stop old track (0.2s fade)"]
    U --> V["Play new track (0.2s fade-in)"]
    V --> W["Record as CurrentTrack + CurrentAnimName"]

    T -- No --> X{"Walk/Run and speed changed > 5%?"}
    X -- Yes --> Y["AdjustSpeed(newSpeed)"]
    X -- No --> END
    Y --> END
    W --> END
```

---

## 8. Death Handling

```mermaid
flowchart TD
    A["CollectionService 'CleanUp' tag added"] --> B["HandleDeath(GhostPart, Data)"]
    B --> C{"Already dead?"}
    C -- Yes --> Z["Return"]
    C -- No --> D["Set IsDead = true"]
    D --> E["Stop current animation track"]
    E --> F{"Rig exists?"}
    F -- No --> G["removeFromVisible()"]
    F -- Yes --> H["Fade all BaseParts/Decals/Textures → Transparency=1"]
    H --> I["Fade nametag TextLabel"]
    I --> J["task.delay(fadeTime + 0.1)"]
    J --> K["removeFromVisible()"]
    K --> L["Parent Rig → _RigStaging"]
```

---

## 9. Cleanup & Teardown

```mermaid
flowchart TD
    A["CollectionService tag removed for worker"] --> B{"Ghost in ActiveRigs?"}
    B -- No --> Z["Ignore"]
    B -- Yes --> C["cleanupRigForGhost(ghost)"]
    C --> D{"Has SGC_ID?"}
    D -- Yes --> E["unregisterFromGroup()"]
    D -- No --> F["removeFromBatch()"]
    E --> G["Trove:Destroy() — cleanup VisualRig + connections"]
    F --> G
    G --> H["ActiveRigs[ghost] = nil"]
```

---

## 10. Attribute Watchers (Runtime Reactivity)

| Attribute | Handler | Effect |
|-----------|---------|--------|
| `Culled` | Toggle `HiddenByCulled` | If true → `removeFromVisible()`; if false + not IsCulled → `addToVisible()` |
| `SGC_ID` | `migrateCullingStrategy()` | Unregister from old group/batch → register to new group or batch |
| `WalkSpeed` | Direct update | `data.WalkSpeed = newValue` |
| `MovementState` | Direct update | `data.MovementState = newValue` |
| `RenderNPC` | Show/hide toggle | If `false` → `removeFromVisible()`; if truthy + visible conditions met → `addToVisible()` |

---

## 11. Game-Specific Hook: CivilianRigHooks

```mermaid
flowchart TD
    A["HybridRigMountingEvent fires"] --> B["CivilianRigHooks receives (VisualRig, GhostPart)"]
    B --> C{"Type == Civilian/Baseballer/BasicZombie?"}
    C -- No --> Z["Return — not mini-city type"]
    C -- Yes --> D["Set RenderNPC = false (suppress rendering)"]
    D --> E["Set RigScale = 1 (base size)"]
    E --> F["Wait for rig to be descendant of game"]
    F --> G["Disable Humanoid.AutomaticScalingEnabled"]
    G --> H["Connect ChildAdded for late accessories"]
    H --> I{"FriendUserId set + Civilian type?"}
    I -- Yes --> J["Apply FriendslistAppearance"]
    I -- No --> K["Wait 1.0s for accessory settling"]
    J --> L["ScaleTo(MINI_CITY_SCALE = 0.291)"]
    K --> L
    L --> M["Set RigScale attr = 0.291"]
    M --> N["Set RenderNPC = nil (re-enable rendering)"]
    N --> O["Configure nametag"]
```

---

## 12. Legacy Pipeline (Non-Hybrid NPCs)

```mermaid
flowchart TD
    A["AIController:KnitStart()"] --> B["AIService.Spawned listener"]
    B --> C{"IsHybrid?"}
    C -- Yes --> Z["Ignore — handled by Hybrid pipeline"]
    C -- No --> D["loadNPC(npc)"]
    D --> E["Load animations into AnimationCache"]

    A --> F["Heartbeat loop"]
    F --> G{"AnimUpdateInterval elapsed?"}
    G -- Yes --> H["Scan AI_Workspace children"]
    H --> I{"IsHybrid?"}
    I -- Yes --> J["Skip"]
    I -- No --> K["updateNPCAnimation(npc, playerPos)"]
    K --> L{"Distance > AnimCullDistance × QualityMult?"}
    L -- Yes --> M["Skip — too far"]
    L -- No --> N{"Velocity > 0?"}
    N -- Yes --> O["Play Walk or Run anim"]
    N -- No --> P["Play Idle + random idles"]

    F --> Q{"LoadScanInterval elapsed?"}
    Q -- Yes --> R["Scan for new non-Hybrid NPCs → loadNPC()"]
```

---

## 13. Quality Multiplier System

All distance-based calculations scale with the user's graphics quality level:

```
quality = UserGameSettings.SavedQualityLevel.Value  (0–10)

if quality == 0:            # Auto
    baseMult = 1.0
else:
    baseMult = 0.3 + (0.7 × (quality - 1) / 9)

CurrentQualityMultiplier = baseMult × GraphicsBaseMultiplier
```

| Setting | Multiplied By | Effect |
|---------|---------------|--------|
| Cull distance (group) | `CullRangeMultiplier × QualityMult` | Closer cull at low quality |
| Cull distance (batch) | `CullRangeMultiplier² × QualityMult²` | Squared for sqDist comparison |
| Backface min dist | `QualityMult²` | More aggressive backface at low quality |
| Frame skip base dist | `FrameSkipRangeMultiplier × QualityMult` | Less smooth at low quality |
| FPS budget caps | `BudgetMaxNFPS × QualityMult` | Fewer high-FPS NPCs at low quality |

---

## 14. Config Reference ([AIConfig.luau](file:///c:/Users/Ethan/OneDrive/Documents/Github/Zombie-City-Tycoon/ReplicatedStorage/AIConfig.luau))

| Key | Default | Used In |
|-----|---------|---------|
| `MaxClientWorkers` | 4 | WorkerManager — Actor count |
| `CullDistanceDefault` | 500 | Batch culling fallback |
| `CullBatchTargetSize` | 15 | Max NPCs checked per frame (batch) |
| `CullBatchMinInterval` | 8 | Min frames between re-checks (unused in current code) |
| `CullGroupSampleSize` | 3 | Members sampled per group |
| `CullGroupCheckInterval` | 25 | Frames between group checks |
| `CullGroupMargin` | 75 | Hysteresis buffer studs |
| `CullGroupEmaAlpha` | 0.25 | EMA smoothing factor |
| `CullGroupCooldown` | 100 | Min frames between state flips |
| `CullGroupUnstageRate` | 3 | Max rigs unstaged per frame |
| `CullBackfaceDotThreshold` | -0.2 | Dot product cutoff |
| `CullBackfaceMinDistSq` | 400 | Min dist² to apply backface |
| `GraphicsBaseMultiplier` | 1.0 | Global quality scale |
| `CullRangeMultiplier` | 1.0 | Cull distance scale |
| `FrameSkipRangeMultiplier` | 1.0 | Frame skip distance scale |
| `FrameSkipBaseDistance` | 50 | Max-FPS distance |
| `FrameSkipMaxFPS` | 60 | Closest NPC FPS |
| `FrameSkipMinFPS` | 5 | Farthest NPC FPS |
| `ThrottleBackfaceInterval` | 3 | Backface throttle period |
| `HybridSmoothness` | 0.14 | Lerp alpha |
| `DisplacementThreshold` | 0.05 | Min movement to update CFrame |
| `BudgetMax60FPS` | 20 | NPCs at 60 FPS |
| `BudgetMax30FPS` | 50 | NPCs at 30 FPS |
| `BudgetMax15FPS` | 100 | NPCs at 15 FPS |
