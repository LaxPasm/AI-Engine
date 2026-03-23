----------------------------------------------------------------------
--  WorkerActor.lua  •  Optimised 19‑Jul‑2025
----------------------------------------------------------------------

local RunService         = game:GetService("RunService")
local CollectionService  = game:GetService("CollectionService")
local ServerScriptService= game:GetService("ServerScriptService")

local HasTag   = CollectionService.HasTag
local GetTagged= CollectionService.GetTagged

--// Folders ----------------------------------------------------------
local AI_Workspace  = workspace:WaitForChild("AI_Workspace")
local AI_Directory  = script.Parent.Parent.Parent
local Behaviors     = AI_Directory
	:WaitForChild("Packages")
	:WaitForChild("Behavior")

--// Behaviour cache --------------------------------------------------
local LoadedBehaviors = {}
for _,mod:ModuleScript in ipairs(Behaviors:GetChildren()) do
	LoadedBehaviors[mod.Name] = require(mod)
end

--// Constants --------------------------------------------------------
local AIConfig = require(AI_Directory:WaitForChild("Modules"):WaitForChild("AIConfig"))
local targetHz = AIConfig:Get("WorkerHz")
local INTERVAL = 1 / (targetHz + math.random(-0.5, 0.5)) -- add slight jitter so workers don't perfectly sync
local SKIP_TAGS = {Stasis=true, CleanUp=true, Despawning=true}

----------------------------------------------------------------------
--  helpers
----------------------------------------------------------------------
local function hasSkipTag(npc)
	for tag in pairs(SKIP_TAGS) do
		if HasTag(CollectionService, npc, tag) then
			return true
		end
	end
	return npc:GetAttribute("Status") ~= nil
end

local function updateAsync(npc, dt)
	local class = npc:GetAttribute("Class")
	local bhv   = class and LoadedBehaviors[class]
	if bhv then bhv:UpdateAsync(npc, dt) end
end

local function updateSync(npc, dt)
	local class = npc:GetAttribute("Class")
	local bhv   = class and LoadedBehaviors[class]
	if bhv then bhv:UpdateSync(npc, dt) end
end

----------------------------------------------------------------------
--  Bindable message: wipe path data
----------------------------------------------------------------------
script:GetActor():BindToMessage("WipePathing", function(uuid:string)
	if not uuid then return end
	
	local npc = GetTagged(CollectionService, uuid)[1]
	
	if not npc then
		return
	end
	
	local class = npc:GetAttribute("Class")
	local bhv   = class and LoadedBehaviors[class]
	
	if bhv then
		bhv:WipePathfindingData(npc)
	end
end)

----------------------------------------------------------------------
--  Heartbeat loop (parallel context)
----------------------------------------------------------------------
local lastTick = os.clock()

RunService.Heartbeat:ConnectParallel(function()
	local now = os.clock()
	local dt = now - lastTick
	lastTick = now
		

	------------------------------------------------------------------
	-- 1) async phase (senses, heavy logic)  -------------------------
	debug.profilebegin("AI_Worker_Async")
	local pool = GetTagged(CollectionService, script.Name)
	for i = 1, #pool do
		local npc = pool[i]
		if not hasSkipTag(npc) then
			updateAsync(npc, dt)
		end
	end
	debug.profileend()

	------------------------------------------------------------------
	-- 2) sync phase (movement, animation) ---------------------------
	task.synchronize()   -- merge jobs back onto physics thread
	
	debug.profilebegin("AI_Worker_Sync")
	for i = 1, #pool do
		local npc = pool[i]

		-- fast despawn path
		if HasTag(CollectionService, npc, "Despawning") then
			npc:Destroy()
			continue
		end

		if not hasSkipTag(npc) then
			updateSync(npc, dt)
		end
	end
	debug.profileend()
end)
