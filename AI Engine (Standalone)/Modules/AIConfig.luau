--!strict
local AIConfig = {}

local Settings = {
	-- WorkerManager
	MaxWorkers             = 15,
	MaxAI                  = 100,
	RebalanceInterval      = 5,
	RebalanceThreshold     = 5,

	-- HybridPathfollower
	WaypointReachedThreshold = 0.75,
	GroundcastInterval       = 0.1,
	PathAgentRadius          = 0.6,
	PathAgentHeight          = 1.5,
	PathWaypointSpacing      = 1.2,
	TweenBaseFPS             = 30,
	TweenCulledFPS           = 10,

	-- AIService intervals
	MainInterval             = 0.5,
	SecondaryInterval        = 1.5,
	InUseMinTime             = 15,
	InUseMaxTime             = 30,

	-- Worker
	WorkerHz                 = 19.5,

	-- Client (HybridClientController)
	DefaultCullDistance      = 200,
	BatchTargetSize          = 15,
	BatchMinInterval         = 8,
	GroupSampleSize          = 3,
	GroupCheckInterval       = 25,
	GroupMargin              = 25,
	GroupEmaAlpha            = 0.25,
	GroupCullCooldown        = 75,
	GroupUnstageRate         = 5,
	BackfaceDotThreshold     = -0.2,
	BackfaceMinDistSq        = 400,
	ThrottleDistNear         = 40,
	ThrottleDistMid          = 65,
	ThrottleBackfaceInterval = 15,
	HybridSmoothness         = 0.14,
	AnimationCullDistance    = 425,
	AnimationUpdateInterval  = 0.01,
	LoadScanInterval         = 1.5,

	-- Health System
	AllowFriendlyFire        = false,
}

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
