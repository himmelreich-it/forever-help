local t = require("testlib")
local ns = t.load("AlchemyHerbs", "Route.lua", "Logic.lua")
local R, L = ns.Route, ns.Logic

-- Route data: contiguous from 1 to 300, every step learnable at its start and never grey
-- inside it, every reagent known.
t.eq(R.STEPS[1].from, 1, "route starts at 1")
t.eq(R.STEPS[#R.STEPS].to, R.MAX, "route ends at the max")
for i, s in ipairs(R.STEPS) do
	if i > 1 then t.eq(s.from, R.STEPS[i - 1].to, s.name .. " starts where the last step ended") end
	t.eq(s.from < s.to, true, s.name .. " has a range")
	t.eq(s.t[1] <= s.from, true, s.name .. " is learnable at its start")
	t.eq(s.t[2] <= s.t[3] and s.t[3] <= s.t[4], true, s.name .. " thresholds in order")
	t.eq(L.chance(s.to - 1, s.t) > 0, true, s.name .. " still gives skill-ups at its last point")
	for _, r in ipairs(s.reagents) do
		t.eq(R.ITEMS[r[1]] ~= nil, true, s.name .. " reagent " .. r[1] .. " is listed")
		t.eq(r[2] >= 1, true, s.name .. " reagent quantity")
	end
end

-- The rank caps cover the whole route.
t.eq(R.RANKS[#R.RANKS].cap, R.MAX, "Artisan reaches the max")

-- Chance model.
t.eq(L.chance(54, { 1, 55, 75, 95 }), 1, "orange")
t.eq(L.chance(55, { 1, 55, 75, 95 }), 1, "first yellow point")
t.eq(L.chance(75, { 1, 55, 75, 95 }), 0.5, "green halfway")
t.eq(L.chance(95, { 1, 55, 75, 95 }), 0, "grey")

-- Matches Wowhead's planner, which shows floored means: 1->12 "11" (mean 11.25), 12->62 "50"
-- (mean 50.59), 62->95 Lesser Discolored "34" (mean 34.34). We round up.
local function crafts(rank, target, safe)
	local plan = assert(L.plan(R, { rank = rank, target = target, safe = safe }))
	local out = {}
	for _, s in ipairs(plan.steps) do out[#out + 1] = { s.step.name, s.from, s.to, s.crafts } end
	return out, plan
end
t.eq(crafts(1, 12), { { "Minor Arcane Elixir", 1, 12, 12 } }, "1-12 mean 11.25 rounds up")
t.eq(crafts(1, 12, true), { { "Minor Arcane Elixir", 1, 12, 12 } }, "1-12 safe, Wowhead says 12")
t.eq(crafts(12, 62), { { "Elixir of Minor Defense", 12, 62, 51 } }, "12-62 mean 50.59")

-- A mid-level alchemist: 83 -> 150. Expected crafts (exact model): Minor Fortitude 83-89 (yellow from 80)
-- 40/37 + ... + 40/31 = 8.26; Wisdom 90-121 = 32.03; Lesser Mana 122-149 = 28.27. An independent
-- reviewer computed the same means and these per-item totals, each rounded up once.
local steps, plan = crafts(83, 150)
t.eq(steps, {
	{ "Elixir of Minor Fortitude", 83, 90, 9 },
	{ "Elixir of Wisdom", 90, 122, 33 },
	{ "Lesser Mana Potion", 122, 150, 29 },
}, "83-150 steps")
t.eq(plan.need, {
	[2449] = 17, [2447] = 9, [3371] = 69, -- Earthroot 16.53, Peacebloom 8.26, Empty Vial 68.56
	[785] = 61, [2450] = 65, [3820] = 29, -- Mageroyal 60.30, Briarthorn 64.05, Stranglekelp 28.27
}, "83-150 reagents")

-- 83 -> 225, reviewer's "ceil of total" column.
local _, plan225 = crafts(83, 225)
t.eq(plan225.need, {
	[2449] = 17, [2447] = 9, [785] = 63, [2450] = 65, [3820] = 93, [3355] = 11, [3356] = 26,
	[3821] = 39, [3818] = 14, [3371] = 71, [3372] = 76,
}, "83-225 reagents")

-- The herbs-only route passes the same data checks as the default one.
for i, s in ipairs(R.steps(true)) do
	if i > 1 then t.eq(s.from, R.steps(true)[i - 1].to, s.name .. " (herbs-only) contiguous") end
	t.eq(s.t[1] <= s.from, true, s.name .. " (herbs-only) learnable at its start")
	t.eq(L.chance(s.to - 1, s.t) > 0, true, s.name .. " (herbs-only) not grey at its last point")
end

-- Herbs-only ending: Detect Demon 272-299 is 72.2 crafts, so 144.4 Gromsblood -> 145, no eyes.
local herbSteps = R.steps(true)
t.eq(herbSteps[#herbSteps].to, R.MAX, "herbs-only route ends at the max")
t.eq(herbSteps[#herbSteps - 1].to, herbSteps[#herbSteps].from, "herbs-only route is contiguous")
local ho = assert(L.plan(R, { rank = 272, target = 300, steps = herbSteps }))
t.eq(ho.need, { [8846] = 145, [8925] = 73 }, "herbs-only 272-300")
t.eq(L.chance(299, R.HERBS_ONLY_END.t) > 0, true, "Detect Demon not grey at 299")

-- Rows: herbs first in order of use, then vendor items; holdings subtracted, never below 0.
local rows = L.rows(R, plan, { [2449] = 20, [785] = 10, [3371] = 5 })
local got = {}
for _, r in ipairs(rows) do got[#got + 1] = { r.name, r.kind, r.need, r.have, r.missing } end
t.eq(got, {
	{ "Earthroot", "herb", 17, 20, 0 },
	{ "Peacebloom", "herb", 9, 0, 9 },
	{ "Mageroyal", "herb", 61, 10, 51 },
	{ "Briarthorn", "herb", 65, 0, 65 },
	{ "Stranglekelp", "herb", 29, 0, 29 },
	{ "Empty Vial", "vendor", 69, 5, 64 },
}, "rows")

-- Tooltip text: none held, short, exact, spare.
local function keep(need, have)
	return L.keepText({ need = need, have = have, missing = math.max(0, need - have) }, 150)
end
t.eq(keep(17, 0), "need 17 for Alchemy 150", "none held")
t.eq(keep(17, 5), "keep all 5 for Alchemy 150, 12 short", "short")
t.eq(keep(17, 17), "keep all 17 for Alchemy 150", "exact")
t.eq(keep(17, 20), "keep 17 for Alchemy 150, 3 spare", "spare")

-- Skill at or past target: nothing to do. Target above the max is capped.
local p0 = assert(L.plan(R, { rank = 150, target = 150 }))
t.eq(#p0.steps, 0, "nothing at target")
local p300 = assert(L.plan(R, { rank = 299, target = 400 }))
t.eq(p300.to, 300, "target capped at 300")
t.eq(#p300.steps, 1, "one point left")

-- Safe never plans fewer crafts than average.
local avg = crafts(1, 300)
local safe = crafts(1, 300, true)
for i = 1, #avg do t.eq(safe[i][4] >= avg[i][4], true, avg[i][1] .. " safe >= average") end

-- The last step needs Murloc Eyes: a drop, listed after herbs.
local _, endPlan = crafts(272, 300)
local endRows = L.rows(R, endPlan, {})
t.eq({ endRows[1].kind, endRows[2].kind, endRows[3].kind }, { "herb", "drop", "vendor" }, "kind order")

-- Racial bonus: steps follow base skill (what the trainer checks), colours effective skill.
-- Base 75 + 15 = 90 for Minor Fortitude (yellow 80, grey 120): chance 30/40, 1.33 crafts -> 2.
local pb = assert(L.plan(R, { rank = 75, bonus = 15, target = 76 }))
t.eq({ pb.steps[1].step.name, pb.steps[1].crafts }, { "Elixir of Minor Fortitude", 2 }, "bonus changes colour, not step")
-- A bonus near 300 still plans (the reviewer found it failing): base 290-299 + 15.
local pn = assert(L.plan(R, { rank = 290, bonus = 15, target = 300 }))
t.eq(pn.to, 300, "bonus near 300 plans")
-- Herbs-only with +15: Detect Demon is grey from effective 305, so it must refuse, not guess.
local nope, why = L.plan(R, { rank = 290, bonus = 15, target = 300, steps = R.steps(true) })
t.eq({ nope, why }, { nil, "Draught of Detect Demon is grey at skill 305" }, "herbs-only grey with bonus")

-- Bad input.
t.eq(L.plan(R, { target = 100 }), nil, "no rank")

-- Training: from Journeyman (150) to 250 needs Expert and Artisan; within the cap none.
local function names(list)
	local out = {}
	for _, r in ipairs(list) do out[#out + 1] = r.name end
	return out
end
t.eq(names(L.training(R, 150, 250)), { "Expert", "Artisan" }, "two ranks")
t.eq(names(L.training(R, 150, 200)), { "Expert" }, "one rank")
t.eq(names(L.training(R, 150, 150)), {}, "none")

t.done()
