local t = require("testlib")
local ns = t.load("EasyController_PartyTarget", "Logic.lua")

local function round(v) return math.floor(v * 1000 + 0.5) / 1000 end
local function rounded(dirs)
	local out = {}
	for i, d in ipairs(dirs) do out[i] = { round(d[1]), round(d[2]) } end
	return out
end

-- Six places: you at the bottom, clockwise every sixth; the target (6th) lower right
t.eq(rounded(ns.Dirs(6)), {
	{ 0, -1 }, { -0.866, -0.5 }, { -0.866, 0.5 }, { 0, 1 }, { 0.866, 0.5 }, { 0.866, -0.5 },
}, "hexagon")
-- Same formula as Easy Controller's five
t.eq(rounded(ns.Dirs(5))[1], { 0, -1 }, "five: you at the bottom")

t.eq(ns.MacroText("Holy Light(Rank 3)"), "/cast [@target,help] Holy Light(Rank 3)", "macro")
t.eq(ns.MacroText(635), nil, "no name yet")
t.eq(ns.MacroText(""), nil, "empty name")

t.eq(ns.SlotKey(635, 6), "ck-p635-1-6", "slot key")
t.eq(ns.CountKey(635), "ck-p635-1-n", "count key")

t.done()
