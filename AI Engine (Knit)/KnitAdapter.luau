--!strict
-- KnitAdapter.luau
-- Primary entry point for Knit-based games using AI Engine (Knit).
-- Wraps the internal AIService as a Knit service so Knit.GetService("AIService")
-- works seamlessly for the rest of the game.
--
-- Usage in KnitServicing.server.luau:
--   require(ServerScriptService["AI Engine (Knit)"].KnitAdapter)
--
-- Do NOT use this in non-Knit projects — use AI Engine (Non-Knit)/AIEngineBootstrap.server.luau instead.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Knit = require(Packages:WaitForChild("Knit"))

local AI_Directory = ServerScriptService:WaitForChild("AI Engine (Knit)")
local Modules = AI_Directory:WaitForChild("Modules")

-- The internal, framework-agnostic AIService module
local InternalAIService = require(Modules:WaitForChild("AIService", 5) or Modules:WaitForChild("AIService.luau", 5) or error("[KnitAdapter] Could not find AIService module in AI Engine/Modules"))
-- Knit service shell — delegates everything to the internal module.
local AIService = Knit.CreateService({
	Name = "AIService",
	Client = {
		Spawned = Knit.CreateSignal(),
	},
})

-- Bridge the spawn RemoteEvent to Knit clients.
-- AI_Spawned is created by InternalAIService:Init, so this is safe after KnitInit runs.
local _spawnedRemote: RemoteEvent?

function AIService:KnitInit()
	-- Run the internal Init without a registry
	InternalAIService:Init(nil, "AIService")

	-- Grab the RemoteEvent created by Init
	_spawnedRemote = ReplicatedStorage:WaitForChild("AI_Spawned", 10)
	if _spawnedRemote then
		_spawnedRemote.OnServerEvent:Connect(function(_player, ...)
			-- This should not happen since it's a server-to-client event, 
			-- but just in case of future changes.
		end)

		-- We actually want to fire the Knit signal whenever the INTERNAL service fires its event.
		-- But InternalAIService.NotifySpawn already fires the RemoteEvent.
		-- To bridge it to Knit, we just need to fire the Knit signal in our own NotifySpawn override.
	end
end

function AIService:KnitStart()
	InternalAIService:Start()
end

-- Public API — proxy to internal

function AIService:SpawnAI(Character: Model, Position: Vector3, TruePosition: boolean, Args: {})
	return InternalAIService:SpawnAI(Character, Position, TruePosition, Args)
end

function AIService:DespawnAI(Character: Model)
	InternalAIService:DespawnAI(Character)
end

function AIService:StasisAI(Character: Model, StasisActive: boolean, HardStasis: boolean)
	InternalAIService:StasisAI(Character, StasisActive, HardStasis)
end

function AIService:NotifySpawn(Character: Model)
	InternalAIService:NotifySpawn(Character)
	self.Client.Spawned:FireAll(Character)
end

return AIService
