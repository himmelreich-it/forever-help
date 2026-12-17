-- Pure logic for Pally Assist: no game API, loaded by the offline tests.

local _, ns = ...

-- Debuffs that root (Classic names; Forever may rename or add some: verify).
-- Blessing of Freedom also clears slows, but only roots are flagged here.
ns.ROOT_NAMES = {
	["Entangling Roots"] = true,
	["Frost Nova"] = true,
	["Frostbite"] = true,
	["Net"] = true,
	["Web"] = true,
	["Web Spray"] = true,
	["Improved Hamstring"] = true,
	["Improved Wing Clip"] = true,
	["Entrapment"] = true,
	["Ground Tremor"] = true,
	["Root"] = true,
	["Rooted"] = true,
}

-- Unit tokens of the group: player + party1..4, or raid1..N.
function ns.GroupUnits(inRaid, count)
	local units = {}
	if inRaid then
		for i = 1, count do units[#units + 1] = "raid" .. i end
	else
		units[1] = "player"
		for i = 1, math.min(count - 1, 4) do units[#units + 1] = "party" .. i end
	end
	return units
end

-- First unit whose name matches the manual override, else the first unit with
-- the wanted role. roleOf / nameOf return nil when the client won't tell.
function ns.PickUnit(units, wantedRole, override, roleOf, nameOf)
	if override then
		for _, u in ipairs(units) do
			if nameOf(u) == override then return u end
		end
	end
	for _, u in ipairs(units) do
		if roleOf(u) == wantedRole then return u end
	end
	return nil
end

-- readAura(i) returns a debuff name, "secret" when that slot can't be read,
-- or nil past the last debuff. Returns true (rooted), false (not rooted) or
-- nil (can't tell: some debuff was hidden and none of the readable ones root).
function ns.ScanRoots(readAura, limit)
	local hidden = false
	for i = 1, limit or 40 do
		local name = readAura(i)
		if name == nil then break end
		if name == "secret" then
			hidden = true
		elseif ns.ROOT_NAMES[name] then
			return true
		end
	end
	if hidden then return nil end
	return false
end
