----------------------------------------------------------------------
--  BoidWorker — dedicated parallel tick for BoidLib:Compute()
--  Parent at runtime: AI_Directory / Actors / BoidWorker (Actor) / this Script
----------------------------------------------------------------------

local RunService = game:GetService("RunService")

local actorsFolder = script.Parent.Parent
local AI_Directory = actorsFolder.Parent
local Modules = AI_Directory:WaitForChild("Modules")

local AIConfig = require(Modules:WaitForChild("AIConfig"))
local BoidLib = require(Modules:WaitForChild("BoidLib"))

local targetHz = AIConfig:Get("BoidComputeHz") or 10
local INTERVAL = 1 / math.max(targetHz, 0.001)
local lastTick = os.clock()
local accumulator = 0

RunService.Heartbeat:ConnectParallel(function()
	local now = os.clock()
	local dt = now - lastTick
	lastTick = now
	accumulator += dt

	if accumulator < INTERVAL then
		return
	end
	accumulator -= INTERVAL

	debug.profilebegin("BoidWorker_Compute")
	BoidLib:Compute(dt)
	debug.profileend()
end)
