local t = require("testlib")
local ns = t.load("TinkerForever", "Group.lua")
local G = ns.Group

-- Character keys are placeholders. Skill lines: 171 Alchemy, 182 Herbalism, 185 Cooking,
-- 129 First Aid, 356 Fishing, 40 Poisons.
local function chars()
	return {
		["Main-1"] = { name = "Main", professions = { [171] = { rank = 100 }, [185] = { rank = 50 }, [129] = { rank = 75 } } },
		["Alt-1"] = { name = "Alt", professions = { [182] = { rank = 30 }, [356] = { rank = 10 }, [40] = { rank = 5 } } },
	}
end

local function keysOf(t_)
	local out = {}
	for k in pairs(t_) do out[#out + 1] = k end
	table.sort(out)
	return out
end

local function linesOf(c)
	return keysOf(c.professions)
end

-- Defaults (and old saves without the keys): everyone, every profession, the saved records.
local all = chars()
local g = G.filter(all, "Main-1", { useAlts = true, useSecondary = true })
t.eq(keysOf(g), { "Alt-1", "Main-1" }, "defaults: whole group")
t.eq(g["Main-1"] == all["Main-1"], true, "defaults: the saved record, not a copy")
g = G.filter(all, "Main-1", {})
t.eq(keysOf(g), { "Alt-1", "Main-1" }, "missing keys count as on")
t.eq(linesOf(g["Main-1"]), { 129, 171, 185 }, "missing keys: secondary professions stay")

-- Alts off: the current character only.
g = G.filter(chars(), "Main-1", { useAlts = false, useSecondary = true })
t.eq(keysOf(g), { "Main-1" }, "alts off: me only")

-- Secondary off: Cooking, First Aid and Fishing gone from the copy; Poisons stays.
all = chars()
g = G.filter(all, "Main-1", { useAlts = true, useSecondary = false })
t.eq(linesOf(g["Main-1"]), { 171 }, "secondary off: main keeps Alchemy only")
t.eq(linesOf(g["Alt-1"]), { 40, 182 }, "secondary off: alt keeps Poisons and Herbalism")
t.eq(g["Main-1"].name, "Main", "secondary off: copy keeps the other fields")
t.eq(linesOf(all["Main-1"]), { 129, 171, 185 }, "secondary off: saved record untouched")

-- Both off.
g = G.filter(chars(), "Main-1", { useAlts = false, useSecondary = false })
t.eq(keysOf(g), { "Main-1" }, "both off: me only")
t.eq(linesOf(g["Main-1"]), { 171 }, "both off: no secondary professions")

t.done()
