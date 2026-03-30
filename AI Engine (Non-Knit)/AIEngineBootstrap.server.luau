--!strict
-- AIEngineBootstrap.server.luau
-- Bootstrap for non-Knit projects.
-- Drop this script (and the AI Engine (Non-Knit) folder) into ServerScriptService.
-- Do NOT use this in Knit-based games — use AI Engine (Knit)/KnitAdapter.luau instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AI_Directory = script.Parent
local Modules = AI_Directory:WaitForChild("Modules")

-- Dependency check — fails fast with a clear message if anything is missing
local function assertDep(parent: Instance, name: string): Instance
	local dep = parent:FindFirstChild(name, true)
	assert(dep, ("[AI Engine] Missing required dependency: '%s' — ensure it exists in %s"):format(name, parent:GetFullName()))
	return dep
end

local SharedPackages = ReplicatedStorage:WaitForChild("Packages", 10)
assert(SharedPackages, "[AI Engine] ReplicatedStorage.Packages not found — cannot boot AI Engine.")

assertDep(SharedPackages, "Trove")
assertDep(SharedPackages, "ShortUUID")
assertDep(SharedPackages, "Timer")
assertDep(SharedPackages, "Promise")
assertDep(SharedPackages, "TaskQueue")
assertDep(SharedPackages, "Tween+")

print("[AI Engine] Dependencies OK — starting standalone boot...")

-- Registry loads behaviors at require-time (Rig → HybridPathfollower), which expects this folder for raycast filtering.
if not workspace:FindFirstChild("AI_Workspace") then
	local folder = Instance.new("Folder")
	folder.Name = "AI_Workspace"
	folder.Parent = workspace
	print("[AI Engine] Created Workspace.AI_Workspace (see README if you prefer adding it in the place file).")
end

-- Create a minimal registry for the AI Engine's modules
local EngineRegistry = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("Registry"))
local AIService = require(Modules:WaitForChild("AIService"))

local reg = EngineRegistry.new("Server")

-- Register AIService (and any other services your project needs here)
reg:Register("AIService", AIService)

-- Boot
reg:InitAll()
reg:StartAll()

print("[AI Engine] Standalone boot complete.")

-- Expose AIService for other scripts to use without Knit:
--   local AIService = require(ServerScriptService["AI Engine (Non-Knit)"].Modules.AIService)
--   AIService:SpawnAI(...)
