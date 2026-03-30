local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProxyTable = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("ProxyTable"))

local AIConfig = {}

local Settings = ProxyTable({
	-- WorkerManager
	-- WorkerManager Config
	MaxWorkers             = 6,    -- Max number of parallel Actors to spawn for AI processing
	NPCsPerWorker          = 8,    -- Target NPC load before adding another server worker
	RebalanceInterval      = 5,     -- Seconds between worker load checks

	-- HybridPathfollower Config (Pathing & Tweens)
	WaypointReachedThreshold = 0.75, -- Distance in studs to consider a waypoint "reached"
	GroundcastInterval       = 0.1,  -- Raycast frequency for ground-snapping
	PathAgentRadius          = 0.6,  -- NPC hit-box radius for path computation (NavigationMesh)
	PathAgentHeight          = 1.5,  -- NPC hit-box height
	PathWaypointSpacing      = 1.2,  -- Distance between generated waypoints
	TweenBaseFPS             = 30,   -- Baseline FPS for smooth path transitions
	TweenCulledFPS           = 2,    -- Heavily reduced FPS for culled/distant NPCs (Higher = smoother but costlier)

	-- AIService Lifeycle/In-Use Config
	MainInterval             = 0.5,  -- High-priority update loop frequency
	SecondaryInterval        = 1.5,  -- Low-priority update loop frequency (e.g., culling checks)
	InUseMinTime             = 15,   -- Min seconds an NPC must stay "active" before cleanup
	InUseMaxTime             = 30,   -- Max seconds before forced cleanup if unused

	-- Worker Internal Heartbeat
	WorkerHz                 = 19.5, -- Target frequency for the parallel worker loop (Heartbeat)

	-- Client Culling (HybridClientController)
	MaxClientWorkers         = 4,    -- Max number of parallel Actors to spawn for AI Client processing
	NPCsPerClientWorker      = 8,    -- Target ghost-part load before adding another rendering worker
	CullDistanceDefault      = 500, -- Maximum distance at Graphics Level 10 to see NPC rigs (scaled down by graphics level)
	CullBatchTargetSize      = 15,   -- Max number of NPCs to check for culling per frame
	CullBatchMinInterval     = 8,    -- Minimum frames between culling checks for the same NPC
	CullGroupSampleSize      = 3,    -- Number of NPCs to sample per spatial group for group-culling logic
	CullGroupCheckInterval   = 25,   -- Frames between group-wide distance checks
	CullGroupMargin          = 75,   -- Buffer studs to prevent flickering at the cull boundary
	CullGroupEmaAlpha        = 0.25, -- Smoothing factor for group distance (higher = faster response)
	CullGroupCooldown        = 100,   -- Minimum frames between culling state changes for a group
	CullGroupUnstageRate     = 3,    -- Max rigs per frame to "unstage" (move to workspace) to prevent spikes
	CullBackfaceDotThreshold = -0.2, -- Dot product limit for back-face culling (hides NPCs behind camera)
	CullBackfaceMinDistSq    = 400,  -- Minimum distance squared to SKIP back-face culling (don't cull very close units)
	
	-- Client Update Throttling & Graphics
	GraphicsBaseMultiplier   = 1.0,  -- Base multiplier applied to all graphics distance calculations
	CullRangeMultiplier      = 1.0,  -- Multiplier specifically for culling distances
	FrameSkipRangeMultiplier = 1.0,  -- Multiplier specifically for frame skip distances
	FrameSkipBaseDistance    = 50,   -- Distance at which max FPS (30) is maintained
	FrameSkipMaxFPS         = 60,   -- Maximum FPS cap when extremely close (standard: 60)
	FrameSkipMinFPS          = 5,    -- The minimum FPS cap at maximum distance
	ThrottleBackfaceInterval = 3,   -- Update interval (frames) for NPCs strictly behind camera
	HybridSmoothness         = 0.14, -- Lerp alpha for hybrid movement (lower = smoother, higher = snappier)
	DisplacementThreshold    = 0.05, -- Studs of movement required to trigger a CFrame update (optimizes stationary NPCs)
	BulkMoveEnabled          = true, -- Use workspace:BulkMoveTo for batching CFrame updates
	
	-- Performance FPS Budget (First-Come-First-Serve)
	BudgetMax60FPS           = 20,   -- Max number of NPCs allowed at 60 FPS
	BudgetMax30FPS           = 50,   -- Max number of NPCs allowed at 30 FPS (after BudgetMax60FPS)
	BudgetMax15FPS           = 100,  -- Max number of NPCs allowed at 15 FPS (after BudgetMax30FPS)
	
	-- Legacy Client / Animation Config (AIController)
	AnimCullDistance         = 1000, -- Distance beyond which non-Hybrid animations stop updating
	AnimUpdateInterval       = 0.04, -- Seconds between animation state updates (Throttle: 0.04s ≈ 25 FPS)
	AnimLoadScanInterval     = 1.5,  -- Seconds between workspace searches for new rigid models

	-- Health System
	AllowFriendlyFire        = false, -- If true, FactionModule:IsFriendly checks return false for damage

	-- BoidLib (melee flock / spacing defaults; see Modules/BoidLib.luau)
	BoidDefaultApproachRadius   = 7,    -- Ideal ring distance from combat target (studs)
	BoidDefaultMinSeparation    = 5,    -- Minimum horizontal spacing between allies (studs)
	BoidDefaultSeparationWeight = 1.5,  -- Repulsion strength multiplier
	BoidDefaultSpreadWeight     = 1.0,  -- Tangential spread along ring
	BoidComputeHz               = 10,   -- Intended tick rate for dedicated BoidWorker
})

function AIConfig:Get(key: string): any
	local val = Settings[key]
	if val == nil then
		warn("[AIConfig] Attempt to read non-existent setting: " .. tostring(key))
	end
	return val
end

function AIConfig:Set(key: string, value: any)
	if Settings[key] ~= nil then
		Settings[key] = value
	else
		warn("[AIConfig] Attempt to set non-existent setting: " .. tostring(key))
	end
end

-- Return the entire table for replication or inspection
function AIConfig:GetAll(): {[string]: any}
	return Settings
end

return AIConfig

