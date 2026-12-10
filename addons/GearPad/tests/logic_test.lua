local t = require("testlib")
local ns = t.load("GearPad", "Logic.lua")
local L = ns.Logic

t.eq(#L.SLOTS, 19, "19 slots")
local seen = {}
for _, s in ipairs(L.SLOTS) do seen[s.id] = (seen[s.id] or 0) + 1 end
for id = 1, 19 do t.eq(seen[id], 1, "slot " .. id .. " listed once") end

t.eq(L.suggestNames({ "tank" }, 2), { "Healing", "Damage" }, "used names are skipped")
t.eq(#L.suggestNames(L.NAMES, 6), 0, "no names left")

t.eq({ L.checkName("  My set ", {}) }, { "My set" }, "trims")
t.eq(L.checkName("   ", {}), nil, "empty name")
t.eq(L.checkName(nil, {}), nil, "no name")
t.eq(L.checkName("TANK", { "Tank" }), nil, "taken, whatever the capitals")
t.eq(L.checkName("TANK", { "Tank" }, "Tank"), "TANK", "a set may recapitalise itself")
t.eq(L.checkName("Raid", { "Tank", "Raid" }, "Tank"), nil, "rename onto another set")
t.eq(L.checkName(("x"):rep(17), {}), nil, "too long")

local ignored = L.defaultIgnored({ [1] = 1, [4] = 1, [5] = 1, [19] = 1 })
t.eq(ignored[1], nil, "worn head is saved")
t.eq(ignored[4], true, "shirt is left alone")
t.eq(ignored[19], true, "tabard is left alone")
t.eq(ignored[2], true, "empty neck is left alone")
t.eq(L.countSaved(ignored), 2, "head and chest")

t.eq(L.pickIcon({ [5] = 50, [16] = 160 }), 160, "weapon icon first")
t.eq(L.pickIcon({ [5] = 50, [1] = 10 }), 50, "then chest")
t.eq(L.pickIcon({ [8] = 80 }), 80, "then anything")
t.eq(L.pickIcon({}), nil, "naked")

t.eq({ L.describe({ equipped = true, lost = 0, numEquipped = 3, numItems = 3 }) }, { "Wearing", "worn" }, "worn")
t.eq({ L.describe({ lost = 2, numEquipped = 1, numItems = 3 }) }, { "2 missing", "missing" }, "missing")
t.eq({ L.describe({ lost = 0, numEquipped = 1, numItems = 3 }) }, { "1 of 3 worn", "ready" }, "ready")

t.done()
