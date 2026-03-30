--[[
	============================================================================
	TestPackage — optional AI Engine tests (Roblox Studio only). SAFE TO DELETE.
	============================================================================
	To remove all test code and shrink your copy of the engine:
	  1. Delete this entire TestPackage folder from this engine variant.
	  2. Delete TestPackage under the other variant too if you use both Knit and Non-Knit.
	  3. Remove the "[TestPackage]" block from Packages/Combat/CombatConfig.luau
	     in BOTH engine variants (Knit + Non-Knit): _TestRegisterClass and
	     _TestUnregisterClass plus the surrounding comment.
	See TestPackage/README.txt for the same steps.
	============================================================================

	Each ModuleScript under Tests/ returns { [testName] = function() end }.
	Toggle suites via ENABLED_TESTS below.
]]

local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local ENABLED_TESTS: { [string]: boolean } = {
	BoidLib = true,
	CombatTraits = true,
	FactionModule = true,
	HealthModule = true,
	SpatialGrid = true,
	TargetPolicy = true,
}

local AI_Directory = script.Parent.Parent
local testsFolder = script:WaitForChild("Tests")

task.wait(1)

local function suiteIdFromModuleName(name: string): string?
	return name:match("^Test(.+)$")
end

local function sortedKeys(t: { [string]: any }): { string }
	local keys = {}
	for k in pairs(t) do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

print("")
print("========== TestPackage (AI Engine) ==========")

local grandPassed = 0
local grandFailed = 0
local grandSkipped = 0

for _, child in ipairs(testsFolder:GetChildren()) do
	if not child:IsA("ModuleScript") then
		continue
	end
	if child.Name == "TestHelpers" then
		continue
	end

	local suiteId = suiteIdFromModuleName(child.Name)
	if not suiteId then
		warn("[TestPackage] Skip unknown module: " .. child.Name)
		continue
	end

	if ENABLED_TESTS[suiteId] ~= true then
		local reason = ENABLED_TESTS[suiteId] == false and "disabled in ENABLED_TESTS" or "not in ENABLED_TESTS"
		print(string.format("[SKIP] suite %s (%s)", suiteId, reason))
		local okSkipLoad, suiteOrSkipErr = pcall(function()
			return require(child)
		end)
		if okSkipLoad then
			for _ in pairs(suiteOrSkipErr :: any) do
				grandSkipped += 1
			end
		else
			print(string.format("[SKIP] suite %s (could not load to count tests: %s)", suiteId, tostring(suiteOrSkipErr)))
			grandSkipped += 1
		end
		continue
	end

	local okLoad, suiteOrErr = pcall(function()
		return require(child)
	end)
	if not okLoad then
		print(string.format("[FAIL] suite %s load error: %s", suiteId, tostring(suiteOrErr)))
		grandFailed += 1
		continue
	end

	local suite = suiteOrErr :: { [string]: () -> () }
	print(string.format("--- %s ---", suiteId))

	for _, testName in ipairs(sortedKeys(suite)) do
		local fn = suite[testName]
		if typeof(fn) ~= "function" then
			continue
		end
		local ok, err = pcall(fn)
		if ok then
			print(string.format("  [PASS] %s", testName))
			grandPassed += 1
		else
			print(string.format("  [FAIL] %s: %s", testName, tostring(err)))
			grandFailed += 1
		end
	end
end

print("")
print(string.format("========== Summary: %d passed, %d failed, %d skipped ==========", grandPassed, grandFailed, grandSkipped))
print("")
