-- The Alchemy leveling route and its reagents. Pure data: no game API, loaded by the tests.
--
-- Based on Wowhead's calculated WoW Forever route (wowhead.com/forever/profession-leveling-guides/alchemy,
-- updated 2026-11-03), with its Murloc Eye steps swapped for herb recipes where one works (the
-- player's choice): 62-90 Elixir of Minor Fortitude (as Wowhead's tested route and Method use),
-- Wisdom from 90 (its learn skill), Catseye Draught kept to 232. 272-300 keeps Major Discolored
-- Healing Potion by default; HERBS_ONLY_END below is the herbs-only option.
--
-- Fact check 2026-12-18: reagents and yellow/green/grey agree across forever.warcraftdb.com spell
-- pages, Method's Forever recipe list, Wowhead's Forever planner and the client DB2 data in SkillUp
-- Forever (build 1.60.1.71427). The 2026-12-11 hotfix changed reagents on 29 high-level recipes;
-- none of these. learn = required skill on warcraftdb's "Trained By" tab.
-- t = { learn, yellow, green, grey } in effective skill.

local _, ns = ...

local Route = {}
ns.Route = Route

Route.MAX = 300

-- kind: "herb" (gather with Herbalism), "vendor" (buy), "drop" (farm from mobs).
-- herbalism: skill the node needs (likely: classic-db node locks via the client's Lock DB2, as in
-- SkillUp Forever's Data/Sources.lua; not on warcraftdb).
Route.ITEMS = {
	[2447] = { name = "Peacebloom", kind = "herb", herbalism = 1 },
	[765] = { name = "Silverleaf", kind = "herb", herbalism = 1 },
	[2449] = { name = "Earthroot", kind = "herb", herbalism = 15 },
	[785] = { name = "Mageroyal", kind = "herb", herbalism = 50 },
	[2450] = { name = "Briarthorn", kind = "herb", herbalism = 70 },
	[3820] = { name = "Stranglekelp", kind = "herb", herbalism = 85 },
	[3355] = { name = "Wild Steelbloom", kind = "herb", herbalism = 115 },
	[3356] = { name = "Kingsblood", kind = "herb", herbalism = 125 },
	[3821] = { name = "Goldthorn", kind = "herb", herbalism = 170 },
	[3818] = { name = "Fadeleaf", kind = "herb", herbalism = 160 },
	[8836] = { name = "Arthas' Tears", kind = "herb", herbalism = 220 },
	[8846] = { name = "Gromsblood", kind = "herb", herbalism = 250 },
	[13466] = { name = "Plaguebloom", kind = "herb", herbalism = 285 },
	[3371] = { name = "Empty Vial", kind = "vendor" },
	[3372] = { name = "Leaded Vial", kind = "vendor" },
	[8925] = { name = "Crystal Vial", kind = "vendor" },
	[730] = { name = "Murloc Eye", kind = "drop", note = "murlocs" },
}

-- Steps are contiguous: a step from a to b covers the skill-ups made at skill a .. b-1.
Route.STEPS = {
	{ from = 1, to = 12, spell = 1245246, name = "Minor Arcane Elixir", t = { 1, 10, 12, 15 },
		reagents = { { 2447, 1 }, { 3371, 1 } }, where = "known from the start" },
	{ from = 12, to = 62, spell = 7183, name = "Elixir of Minor Defense", t = { 1, 55, 75, 95 },
		reagents = { { 765, 1 }, { 2447, 1 }, { 3371, 1 } }, where = "known from the start" },
	{ from = 62, to = 90, spell = 2334, name = "Elixir of Minor Fortitude", t = { 50, 80, 100, 120 },
		reagents = { { 2449, 2 }, { 2447, 1 }, { 3371, 1 } }, where = "trainer: Stormwind, Darnassus" },
	{ from = 90, to = 122, spell = 3171, name = "Elixir of Wisdom", t = { 90, 120, 140, 160 },
		reagents = { { 785, 1 }, { 2450, 2 }, { 3371, 1 } }, where = "trainer: Stormwind, Darnassus" },
	{ from = 122, to = 152, spell = 3173, name = "Lesser Mana Potion", t = { 120, 145, 165, 185 },
		reagents = { { 785, 1 }, { 3820, 1 }, { 3371, 1 } }, where = "trainer: Stormwind, Darnassus" },
	{ from = 152, to = 162, spell = 3177, name = "Elixir of Lesser Defense", t = { 130, 155, 175, 195 },
		reagents = { { 3355, 1 }, { 3820, 1 }, { 3372, 1 } }, where = "trainer: Stormwind, Darnassus" },
	{ from = 162, to = 187, spell = 3452, name = "Mana Potion", t = { 160, 180, 200, 220 },
		reagents = { { 3820, 1 }, { 3356, 1 }, { 3372, 1 } }, where = "trainer: Darnassus, Feralas, Felwood" },
	{ from = 187, to = 212, spell = 11449, name = "Elixir of Agility", t = { 185, 205, 225, 245 },
		reagents = { { 3820, 1 }, { 3821, 1 }, { 3372, 1 } }, where = "trainer: Darnassus, Feralas, Felwood" },
	{ from = 212, to = 232, spell = 12609, name = "Catseye Draught", t = { 200, 220, 240, 260 },
		reagents = { { 3821, 1 }, { 3818, 1 }, { 3372, 1 } }, where = "trainer: Darnassus, Feralas, Felwood" },
	{ from = 232, to = 257, spell = 11460, name = "Draught of Detect Undead", t = { 230, 245, 265, 285 },
		reagents = { { 8836, 1 }, { 8925, 1 } }, where = "trainer: Feralas, Felwood" },
	{ from = 257, to = 272, spell = 11478, name = "Draught of Detect Demon", t = { 250, 265, 285, 305 },
		reagents = { { 8846, 2 }, { 8925, 1 } }, where = "trainer: Feralas, Felwood" },
	{ from = 272, to = 300, spell = 1231583, name = "Major Discolored Healing Potion", t = { 270, 290, 310, 330 },
		reagents = { { 13466, 1 }, { 730, 1 }, { 8925, 1 } }, where = "trainer: Odd Child, Westfall" },
}

-- Herbs-only ending (an option): Draught of Detect Demon is not grey until 305, so it can run to
-- 300 without Murloc Eyes, at about 72 crafts (144 Gromsblood) instead of 29 Major Discolored.
Route.HERBS_ONLY_END = {
	from = 257, to = 300, spell = 11478, name = "Draught of Detect Demon", t = { 250, 265, 285, 305 },
	reagents = { { 8846, 2 }, { 8925, 1 } }, where = "trainer: Feralas, Felwood",
}

-- The steps to follow: the herbs-only ending replaces the last two steps.
function Route.steps(herbsOnly)
	if not herbsOnly then return Route.STEPS end
	local out = {}
	for i = 1, #Route.STEPS - 2 do out[i] = Route.STEPS[i] end
	out[#out + 1] = Route.HERBS_ONLY_END
	return out
end

-- Rank training: the skill cap each rank lifts you to, and what training it needs
-- (Method's Forever guide; Wowhead's planner agrees on skill and level).
Route.RANKS = {
	{ name = "Apprentice", cap = 75, skill = 0, level = 5 },
	{ name = "Journeyman", cap = 150, skill = 50, level = 10 },
	{ name = "Expert", cap = 225, skill = 125, level = 20 },
	{ name = "Artisan", cap = 300, skill = 200, level = 35 },
}
