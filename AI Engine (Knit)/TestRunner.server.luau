--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Knit = require(Packages:WaitForChild("Knit"))

-- Reference the Knit AI Engine
local AI_Directory = ServerScriptService:WaitForChild("AI Engine (Knit)")

-- Require the KnitAdapter to load the AI Service
require(AI_Directory.KnitAdapter)

print("[Knit Test] Starting Knit...")

-- Start Knit (in a real game, this is done by your main server script)
Knit.Start():andThen(function()
    print("[Knit Test] Knit started. Running Engine test...")
    
    local AIService = Knit.GetService("AIService")
    
    -- Assume there is a Rig model in the Characters folder
    local rigModel = AI_Directory.Characters:FindFirstChild("Rig")
    if rigModel then
        print("[Knit Test] Rig found, spawning...")
        local npc = AIService:SpawnAI(rigModel, Vector3.new(0, 10, 0), false, { Hybrid = true })
        if npc then
            print("[Knit Test] Successfully spawned Rig NPC!")
        else
            warn("[Knit Test] Failed to spawn Rig NPC.")
        end
    else
        warn("[Knit Test] 'Rig' model not found in the Characters folder. Cannot test spawn.")
    end
end):catch(warn)
