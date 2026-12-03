-- Helpers for offline tests (addons/test). Not loaded by the game.
--   local t = require("testlib")
--   local ns = t.load("BestPotion", "Parse.lua")   -- runs files with (ADDON, ns)
--   t.eq(actual, expected, "label")
--   t.done()

local M = {}
local failures = 0

-- Load addon files the way the client does: each chunk gets (addonName, ns).
function M.load(addon, ...)
	local ns = {}
	for _, file in ipairs({ ... }) do
		local chunk = assert(loadfile(addon .. "/" .. file))
		chunk(addon, ns)
	end
	return ns
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function show(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(x, y) return tostring(x) < tostring(y) end)
	local parts = {}
	for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k]) end
	return "{" .. table.concat(parts, ", ") .. "}"
end

function M.eq(actual, expected, label)
	if not same(actual, expected) then
		failures = failures + 1
		print(("  FAIL %s: got %s, want %s"):format(label, show(actual), show(expected)))
	end
end

function M.done()
	if failures > 0 then os.exit(1) end
end

return M
