local t = require("testlib")
local ns = t.load("TinkerForever", "Values.lua", "Route.lua")
local Route = ns.Route

-- Item and recipe IDs below are made up; the numbers are what the logic needs, not game data.
local ORE, BAR, STONE, THREAD = 1, 2, 3, 4

local function sk(o, y, g, gr) return { orange = o, yellow = y, green = g, grey = gr } end

-- Chance mirrors SkillUp's Model.Chance.
t.eq(Route.chance(sk(10, 20, 30, 40), 5, 0), nil, "below orange")
t.eq(Route.chance(sk(10, 20, 30, 40), 15, 0), 1, "orange")
t.eq(Route.chance(sk(10, 20, 30, 40), 30, 0), 0.5, "halfway yellow to grey")
t.eq(Route.chance(sk(10, 20, 30, 40), 30, 0.1), 0.6, "bonus adds")
t.eq(Route.chance(sk(10, 20, 30, 40), 39, 0.95), 1, "bonus capped at 1")
t.eq(Route.chance(sk(10, 20, 30, 40), 40, 0.5), 0, "grey is zero even with bonus")

local prices = { [ORE] = 100, [BAR] = 300, [STONE] = 50, [THREAD] = 10 }
local function sell(id) return prices[id] or 0 end
local function buy(id) return prices[id] end

-- A: 1 bar, orange until 10, yellow 10..25, green 25..30, grey from 30.  B: 2 stone, always orange in range.
local A = { id = 10, skill = sk(1, 10, 25, 30), reagents = { { itemID = BAR, quantity = 1 } }, known = true }
local B = { id = 11, skill = sk(1, 50, 60, 70), reagents = { { itemID = STONE, quantity = 2 } }, known = true }

-- Cheapest per point: B costs 100, A costs 300, so B wins throughout.
local r = Route.demand({ rank = 1, lookahead = 4, recipes = { A, B }, pool = {}, sell = sell, buy = buy })
t.eq(r.need, { [STONE] = 8 }, "cheapest recipe wins")
t.eq(r.to, 5, "route end")
t.eq(#r.steps, 1, "one merged step")

-- Owned items cost their sell value (0 here) only while the pool lasts, then the buy price.
local pool = { [BAR] = 2 }
r = Route.demand({ rank = 1, lookahead = 4, recipes = { A, B }, pool = pool,
	sell = function() return 0 end, buy = buy })
t.eq(r.need, { [BAR] = 2, [STONE] = 4 }, "owned items win the route until the pool runs dry")
t.eq(pool[BAR], 0, "pool drawn down")

-- Shared pool: a second run can't plan on what the first took.
pool = { [STONE] = 4 }
Route.demand({ rank = 1, lookahead = 2, recipes = { B }, pool = pool, sell = sell, buy = buy })
t.eq(pool[STONE], 0, "first run took the stone")

-- Yellow chance: at skill 20, (30 - 20) / (30 - 10) = 0.5, so two crafts per point.
r = Route.demand({ rank = 20, lookahead = 1, recipes = { A }, pool = {}, sell = sell, buy = buy })
t.eq(r.need, { [BAR] = 2 }, "two crafts per point at 50 %")
t.eq(r.steps[1].crafts, 2, "crafts rounded up")
-- Fractions add up before rounding: 20->22 is 1/0.5 + 1/0.45 = 4.22 crafts, rounded up to 5.
r = Route.demand({ rank = 20, lookahead = 2, recipes = { A }, pool = {}, sell = sell, buy = buy })
t.eq(r.need, { [BAR] = 5 }, "fractional crafts summed then rounded")

-- Stuck when no recipe is orange or yellow.
r = Route.demand({ rank = 25, lookahead = 5, recipes = { A }, pool = {}, sell = sell, buy = buy })
t.eq(r.stuck, 25, "stuck at green")
t.eq(r.to, 25, "route ends where it got stuck")

-- Trainer recipes count once the skill reaches their train level; unknown ones don't.
local C = { id = 12, skill = sk(1, 50, 60, 70), reagents = { { itemID = THREAD, quantity = 1 } },
	known = false, trainAt = 3, trainFee = 0 }
local D = { id = 13, skill = sk(1, 50, 60, 70), reagents = { { itemID = THREAD, quantity = 1 } }, known = false }
r = Route.demand({ rank = 1, lookahead = 4, recipes = { B, C, D }, pool = {}, sell = sell, buy = buy })
t.eq(r.need, { [STONE] = 4, [THREAD] = 2 }, "trainer recipe from its level; vendor recipe never")

-- Racial bonus: rank is effective skill, trainers ask base skill. Base 1 + 2 racial = 3: C (train
-- at 3) is only usable once base skill reaches 3, i.e. effective 5.
r = Route.demand({ rank = 3, racial = 2, lookahead = 2, recipes = { C }, pool = {}, sell = sell, buy = buy })
t.eq(r.stuck, 3, "trainer level is base skill")
r = Route.demand({ rank = 5, racial = 2, lookahead = 1, recipes = { C }, pool = {}, sell = sell, buy = buy })
t.eq(r.need, { [THREAD] = 1 }, "usable at effective 5")

-- One intermediate step: bars made from ore when that's cheaper than buying bars.
local makes = { [BAR] = { reagents = { { itemID = ORE, quantity = 2 } }, quantity = 1 } }
r = Route.demand({ rank = 1, lookahead = 2, recipes = { A }, makes = makes, pool = { [BAR] = 1 },
	sell = function() return 0 end, buy = buy })
t.eq(r.need, { [BAR] = 1, [ORE] = 2 }, "owned bar first, then ore for the rest")

-- Max lookahead stops at the cap.
r = Route.demand({ rank = 295, lookahead = 75, recipes = {}, pool = {}, sell = sell, buy = buy })
t.eq(r.to, 295, "no recipes: stuck at start")
r = Route.demand({ rank = 299, lookahead = 75, recipes = { B }, pool = {}, sell = sell, buy = buy, cap = 300 })
t.eq(r.to, 299, "B is grey up there: stuck")

t.done()
