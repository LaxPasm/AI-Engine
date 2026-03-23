--!strict
local ServerScriptService = game:GetService("ServerScriptService")

-- Reference the Non-Knit AI Engine
local AI_Directory = ServerScriptService:WaitForChild("AI Engine (Non-Knit)")
local AIService = require(AI_Directory.Modules.AIService)

-- Give the engine time to bootstrap
task.wait(3)

print("[Non-Knit Test] Running Engine test...")

-- Assume there is a Rig model in the Characters folder
local rigModel = AI_Directory.Characters:FindFirstChild("Rig")
if rigModel then
    print("[Non-Knit Test] Rig found, spawning...")
    local npc = AIService:SpawnAI(rigModel, Vector3.new(0, 10, 0), false, { Hybrid = true })
    if npc then
        print("[Non-Knit Test] Successfully spawned Rig NPC!")
    else
        warn("[Non-Knit Test] Failed to spawn Rig NPC.")
    end
else
    warn("[Non-Knit Test] 'Rig' model not found in the Characters folder. Cannot test spawn.")
end
