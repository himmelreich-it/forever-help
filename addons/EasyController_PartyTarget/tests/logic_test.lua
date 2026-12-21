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

-- The release snippet's line, as in Easy Controller 1.29.1
local line = '    local n = party and 5 or (owner:GetAttribute("ck-" .. wid .. "-n") or 0)\n'
t.eq(ns.PatchLetGo("x\n" .. line .. "y", 6),
	'x\n    local n = party and 6 or (owner:GetAttribute("ck-" .. wid .. "-n") or 0)\ny', "let go: six places")
t.eq(ns.PatchLetGo("local n = party and 6 or 0", 6), nil, "let go: text changed")
t.eq(ns.PatchLetGo(line .. line, 6), nil, "let go: twice is ambiguous")
t.eq(ns.PatchLetGo(nil, 6), nil, "let go: no snippet")
-- (the client refuses secure snippets holding braces or the word function)
local patched = ns.PatchLetGo(line, 6)
t.eq(patched:find("[{}]") or patched:find("function"), nil, "let go: snippet stays allowed")

-- Why it went to you: toward the target, places 1 and 5 tie and 1 wins
local dirs, best, bestDot = ns.Dirs(6), nil, -2
for i = 1, 5 do
	local dot = dirs[6][1] * dirs[i][1] + dirs[6][2] * dirs[i][2]
	if dot > bestDot then best, bestDot = i, dot end
end
t.eq(best, 1, "five places: a flick at the target picks you")

t.done()
