--[[
	FriendslistAppearance
	====================================================================
	Reusable utility for applying the local player's friend appearances
	to Humanoid rigs.

	API
	----
	FriendslistAppearance:Init()
		Must be called once before using any other method.
		Eagerly fetches the local player's friend list and caches their
		HumanoidDescriptions in the background.

	FriendslistAppearance:GetFriendUserId(index: number?): number?
		Returns a friend's UserId by index (1-based). If index is nil,
		returns the next friend in a round-robin sequence.
		Returns nil if the friends list is empty.

	FriendslistAppearance:GetDescription(userId: number): HumanoidDescription?
		Returns the cached HumanoidDescription for a given UserId.
		Fetches and caches it if not already present.
		Yields until the description is available.

	FriendslistAppearance:ApplyToRig(rig: Model, userId: number, scale: number?)
		Applies the HumanoidDescription for `userId` to the rig's Humanoid.
		NOTE: `rig` must already be parented to the DataModel before calling
		this — ApplyDescriptionAsync cannot load assets otherwise.
		Scales the rig to `scale` (default 1) after applying.
		Safe to call even if description fetch fails.
	====================================================================
--]]

local Players = game:GetService("Players")

local FriendslistAppearance = {}

-- Internal state
local _friendIds: {number} = {}
local _friendNames: {[number]: string} = {}
local _descriptionCache: {[number]: HumanoidDescription} = {}
local _roundRobinIndex = 0
local _initialized = false

-- ============================================================
-- PRIVATE HELPERS
-- ============================================================

local function fetchDescription(userId: number): HumanoidDescription?
	if _descriptionCache[userId] then
		return _descriptionCache[userId]
	end

	local success, result = pcall(function()
		return Players:GetHumanoidDescriptionFromUserIdAsync(userId)
	end)

	if success and result then
		_descriptionCache[userId] = result
		return result
	else
		warn(string.format("[FriendslistAppearance] Failed to fetch description for UserId %d: %s", userId, tostring(result)))
		return nil
	end
end

local function fetchFriendIds()
	local localPlayer = Players.LocalPlayer
	if not localPlayer then return end

	local success, pages = pcall(function()
		return Players:GetFriendsAsync(localPlayer.UserId)
	end)

	if not success then
		warn("[FriendslistAppearance] Failed to fetch friends list:", pages)
		return
	end

	while true do
		local items = pages:GetCurrentPage()
		for _, entry in ipairs(items) do
			table.insert(_friendIds, entry.Id)
			_friendNames[entry.Id] = entry.DisplayName or entry.Username
		end
		
		if pages.IsFinished then
			break
		end

		local ok, err = pcall(function() pages:AdvanceToNextPageAsync() end)
		if not ok then
			warn("[FriendslistAppearance] Failed to advance friends pages:", err)
			break
		end
	end

	-- Eagerly cache descriptions in the background so first-use is instant
	task.spawn(function()
		for _, userId in ipairs(_friendIds) do
			fetchDescription(userId)
			task.wait() -- Spread load across frames
		end
	end)
end

-- ============================================================
-- PUBLIC API
-- ============================================================

--- Must be called once before using any other method.
function FriendslistAppearance:Init()
	if _initialized then return end
	_initialized = true
	
	-- Run async so init doesn't block the caller
	task.spawn(fetchFriendIds)
end

--- Returns a friend UserId. If index is nil, uses round-robin.
function FriendslistAppearance:GetFriendUserId(index: number?): number?
	if #_friendIds == 0 then return nil end

	if index then
		return _friendIds[math.clamp(index, 1, #_friendIds)]
	else
		_roundRobinIndex = (_roundRobinIndex % #_friendIds) + 1
		return _friendIds[_roundRobinIndex]
	end
end

--- Returns the cached name for a given UserId.
function FriendslistAppearance:GetName(userId: number): string?
	return _friendNames[userId]
end

--- Returns the number of friends loaded so far.
function FriendslistAppearance:FriendCount(): number
	return #_friendIds
end

--- Fetches (or returns cached) HumanoidDescription for the given UserId. Yields.
function FriendslistAppearance:GetDescription(userId: number): HumanoidDescription?
	return fetchDescription(userId)
end

--- Applies a friend's appearance to a rig, then scales it.
--- `rig` must already be parented to the DataModel before calling.
--- `scale` defaults to 1 if not provided.
function FriendslistAppearance:ApplyToRig(rig: Model, userId: number, scale: number?)
	local Humanoid = rig:FindFirstChildOfClass("Humanoid")
	local targetScale = scale or 1

	if not Humanoid then
		warn("[FriendslistAppearance] No Humanoid found on rig:", rig.Name)
		rig:ScaleTo(targetScale)
		return
	end

	-- 1. Fetch description. This may yield, during which the rig might be unparented or destroyed.
	local description = self:GetDescription(userId)
	if not description then
		warn(string.format("[FriendslistAppearance] Could not get description for UserId %d", userId))
		rig:ScaleTo(targetScale)
		return
	end

	-- 2. Verify rig is still valid and in the DataModel.
	-- If it's not in game, it might be about to be, or it was just removed.
	if not rig:IsDescendantOf(game) then
		local start = os.clock()
		while not rig:IsDescendantOf(game) do
			task.wait()
			if os.clock() - start > 2 then
				warn(string.format("[FriendslistAppearance] Timeout waiting for rig to enter DataModel for UserId %d. Parent: %s", userId, tostring(rig.Parent)))
				break
			end
		end
	end

	if not rig:IsDescendantOf(game) then
		warn(string.format("[FriendslistAppearance] Aborting ApplyDescriptionAsync for UserId %d: Rig not in DataModel", userId))
		rig:ScaleTo(targetScale)
		return
	end

	-- 3. Apply the description with a retry loop
	-- Normalize scales in the description to 1.0 so they don't fight our ScaleTo
	description.HeightScale = 1
	description.WidthScale = 1
	description.DepthScale = 1
	description.HeadScale = 1

	-- Disable automatic scaling so Roblox doesn't fight our manual ScaleTo
	Humanoid.AutomaticScalingEnabled = false

	local maxAttempts = 3
	local attempt = 0
	local success = false
	local err

	while attempt < maxAttempts and not success do
		attempt += 1
		success, err = pcall(function()
			Humanoid:ApplyDescriptionAsync(description, Enum.AssetTypeVerification.Default)
		end)

		if not success then
			if attempt < maxAttempts then
				warn(string.format("[FriendslistAppearance] ApplyDescriptionAsync attempt %d failed for UserId %d: %s. Retrying...", attempt, userId, tostring(err)))
				task.wait(0.5)
			else
				warn(string.format("[FriendslistAppearance] ApplyDescriptionAsync FAILED after %d attempts for UserId %d: %s", maxAttempts, userId, tostring(err)))
			end
		end
		
		-- If rig was unparented during the call, success might be false but we should check if we should stop
		if not rig:IsDescendantOf(game) then
			warn(string.format("[FriendslistAppearance] Rig left DataModel during ApplyDescriptionAsync for UserId %d", userId))
			break
		end
	end

	if success then
		-- Wait for all accessories to be added to the rig
		task.wait(0.5)
	end

	rig:ScaleTo(targetScale)
end

return FriendslistAppearance
