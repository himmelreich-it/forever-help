local t = require("testlib")
local ns = t.load("PallyAssist", "Logic.lua")

t.eq(ns.GroupUnits(false, 1), { "player" }, "solo")
t.eq(ns.GroupUnits(false, 3), { "player", "party1", "party2" }, "party of 3")
t.eq(ns.GroupUnits(true, 3), { "raid1", "raid2", "raid3" }, "raid")

local roles = { player = "DAMAGER", party1 = "HEALER", party2 = "TANK" }
local names = { player = "Me", party1 = "Heals", party2 = "Shield" }
local function roleOf(u) return roles[u] end
local function nameOf(u) return names[u] end
local units = { "player", "party1", "party2" }
t.eq(ns.PickUnit(units, "TANK", nil, roleOf, nameOf), "party2", "tank by role")
t.eq(ns.PickUnit(units, "HEALER", nil, roleOf, nameOf), "party1", "healer by role")
t.eq(ns.PickUnit(units, "TANK", "Me", roleOf, nameOf), "player", "override wins")
t.eq(ns.PickUnit(units, "TANK", "Gone", roleOf, nameOf), "party2", "stale override falls back")
t.eq(ns.PickUnit(units, "TANK", nil, function() return nil end, nameOf), nil, "no roles")

local function reader(list)
	return function(i) return list[i] end
end
t.eq(ns.ScanRoots(reader({})), false, "no debuffs")
t.eq(ns.ScanRoots(reader({ "Curse of Weakness", "Frost Nova" })), true, "rooted")
t.eq(ns.ScanRoots(reader({ "Curse of Weakness" })), false, "not rooted")
t.eq(ns.ScanRoots(reader({ "secret", "Curse of Weakness" })), nil, "can't tell")
t.eq(ns.ScanRoots(reader({ "secret", "Net" })), true, "readable root beats hidden slot")

t.done()
