local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local AI_Directory = script.Parent.Parent
local Modules = AI_Directory:WaitForChild("Modules")

local AIEventBus = require(Modules:WaitForChild("AIEventBus"))
local FactionModule = require(Modules:WaitForChild("FactionModule"))
local AIConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("AIConfig"))

local HealthModule = {}

function HealthModule:ApplyDamage(npc: Model, amount: number, source: Instance?)
	if not npc or not npc:IsDescendantOf(workspace) then return end
	if npc:GetAttribute("Invincible") then return end

	-- Friendly fire check
	if source and (source:IsA("Model") or source:IsA("Player")) then
		local allowFF = AIConfig:Get("AllowFriendlyFire")
		if not allowFF and FactionModule:IsFriendly(npc, source) then
			return
		end
	end

	local currentHP = self:GetHP(npc)
	if currentHP <= 0 then return end -- Already dead

	local newHP = math.max(0, currentHP - amount)
	npc:SetAttribute("Health", newHP)
	AIEventBus.NPCDamaged:Fire(npc, amount, source, newHP)

	if newHP == 0 then
		self:Kill(npc, "Damage", source)
	end
end

function HealthModule:ApplyHeal(npc: Model, amount: number, source: Instance?)
	if not npc or not npc:IsDescendantOf(workspace) then return end

	local currentHP = self:GetHP(npc)
	if currentHP <= 0 then return end

	local maxHP = self:GetMaxHP(npc)
	local newHP = math.min(maxHP, currentHP + amount)
	npc:SetAttribute("Health", newHP)
	AIEventBus.NPCHealed:Fire(npc, amount, source, newHP)
end

function HealthModule:GetHP(npc: Model): number
	return npc:GetAttribute("Health") or self:GetMaxHP(npc)
end

function HealthModule:GetMaxHP(npc: Model): number
	-- Assuming Templates sets MaxHealth as an attribute. If not, fallback to 100.
	return npc:GetAttribute("MaxHealth") or 100
end

function HealthModule:Kill(npc: Model, reason: string?, killer: Instance?)
	if not npc or not npc:IsDescendantOf(workspace) then return end
	if npc:GetAttribute("Dead") then return end

	npc:SetAttribute("Health", 0)
	npc:SetAttribute("Dead", true)
	
	-- We fire NPCDied FIRST so listeners can react to the state change before the tag
	-- possibly blocks further processing in some systems.
	AIEventBus.NPCDied:Fire(npc, reason or "Unknown", killer)
	
	CollectionService:AddTag(npc, "CleanUp")
end

function HealthModule:SetInvincible(npc: Model, invincible: boolean)
	if not npc then return end
	npc:SetAttribute("Invincible", invincible)
end

return HealthModule
