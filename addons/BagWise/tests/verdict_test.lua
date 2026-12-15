local t = require("testlib")
local ns = t.load("BagWise", "Values.lua", "Outcomes.lua", "Verdict.lua")
local V = ns.Verdict

-- Made-up IDs and prices; character keys are placeholders.
local SILK, BOLT, GLOVES, ORE, SOULBOUND = 1, 2, 3, 4, 5

local settings = {
	ahCut = 0.05, craftMinPct = 20, craftMinProfit = 5000, learnPaybackCrafts = 10, sellMinTotal = 0,
	historyMinAuctions = 3, craftMinSoldPct = 50, craftTrialCrafts = 2, sellMinSoldPct = 25,
	auctionatorMaxAgeDays = 3,
}
local market = { [SILK] = 1000, [BOLT] = 4000, [GLOVES] = 40000, [ORE] = 200 }
local vendor = { [SILK] = 100, [ORE] = 300, [SOULBOUND] = 50 }
-- Our own auctions (Outcomes.stats shape). Silk has none.
local function hist(sold, expired, auctions, recentSold, listed)
	return { sold = sold, expired = expired, unknown = 0, auctions = auctions, recentSold = recentSold, listed = listed or 0 }
end
local own = { [GLOVES] = hist(6, 0, 6, 6), [ORE] = hist(1, 9, 5, 0) }
local median, age = {}, {}
local price = {
	value = function(id) return market[id] end,
	craftValue = function(id)
		if market[id] and median[id] then return math.min(market[id], median[id]) end
		return market[id]
	end,
	age = function(id) return age[id] end,
	outcomes = function(id) return own[id] end,
	vendor = function(id) return vendor[id] or 0 end,
	sellable = function(id) if id == SOULBOUND then return false, "soulbound" end return true end,
}

local function ctx(o)
	local c = {
		me = "Main-1",
		chars = o.chars,
		demand = o.demand or {},
		settings = settings,
		price = price,
		values = ns.Values.new(price, settings),
		craftOptions = o.craftOptions or function() return {} end,
	}
	return c
end

-- Level allocation: own need first, then the alts' residual need, largest first.
local c = ctx({
	chars = {
		["Main-1"] = { name = "Main", holdings = { [SILK] = 100 } },
		["Alt-1"] = { name = "Alt", holdings = { [SILK] = 10 } },
		["Bee-1"] = { name = "Bee", holdings = {} },
	},
	demand = {
		["Main-1"] = { [197] = { need = { [SILK] = 20 }, from = 1, to = 76, name = "Tailoring" } },
		["Alt-1"] = { [197] = { need = { [SILK] = 40 }, from = 50, to = 125, name = "Tailoring" } },
		["Bee-1"] = { [197] = { need = { [SILK] = 50 }, from = 80, to = 155, name = "Tailoring" } },
	},
})
local alloc = V.allocate(SILK, c)
t.eq(alloc["Main-1"], { own = 20, total = 100, give = { { key = "Bee-1", count = 50 }, { key = "Alt-1", count = 30 } } },
	"main covers itself, then Bee (residual 50), then Alt (residual 30)")
t.eq(alloc["Alt-1"], { own = 10, total = 10, give = {} }, "alt covers its own need")

-- Two holders don't both fill the same need.
c = ctx({
	chars = {
		["Main-1"] = { name = "Main", holdings = { [SILK] = 30 } },
		["Alt-1"] = { name = "Alt", holdings = { [SILK] = 30 } },
		["Bee-1"] = { name = "Bee", holdings = {} },
	},
	demand = { ["Bee-1"] = { [197] = { need = { [SILK] = 40 }, from = 1, to = 76, name = "Tailoring" } } },
})
alloc = V.allocate(SILK, c)
t.eq(alloc["Main-1"].give, { { key = "Bee-1", count = 30 } }, "main first")
t.eq(alloc["Alt-1"].give, { { key = "Bee-1", count = 10 } }, "alt only fills the rest")

-- Sell: AH net beats vendor and it sells often enough.
c = ctx({ chars = { ["Main-1"] = { name = "Main", holdings = { [SILK] = 12, [ORE] = 5, [SOULBOUND] = 1 } } } })
local v = V.compute(SILK, "Main-1", c)
t.eq({ v.icon, v.sell.count, v.level.total, v.craft.count }, { "sell", 12, 0, 0 }, "sell all")
v = V.compute(ORE, "Main-1", c)
t.eq({ v.icon, v.sell.count, v.sell.action, v.sell.reason }, { nil, 0, "vendor", "vendor pays more" }, "vendor beats AH")
v = V.compute(SOULBOUND, "Main-1", c)
t.eq({ v.sell.action, v.sell.reason }, { "vendor", "soulbound" }, "bound items aren't sold on the AH")
market[ORE] = 1000
v = V.compute(ORE, "Main-1", c)
t.eq({ v.icon, v.sell.reason }, { nil, "sold 1 of 10" }, "our auctions of it mostly expired")
own[ORE] = hist(1, 9, 2, 0)
v = V.compute(ORE, "Main-1", c)
t.eq({ v.icon, v.sell.count }, { "sell", 5 }, "two auctions are too few to go by")
own[ORE] = hist(1, 9, 5, 0)
market[ORE] = 200
-- Sell: a lot worth less than the minimum (3 x 950 net = 2850 < 5000) goes to the vendor.
settings.sellMinTotal = 5000
c = ctx({ chars = { ["Main-1"] = { name = "Main", holdings = { [SILK] = 3 } } } })
v = V.compute(SILK, "Main-1", c)
t.eq({ v.icon, v.sell.count, v.sell.action, v.sell.reason }, { nil, 0, "vendor", "only 2850c in total" }, "too little to post")
c = ctx({ chars = { ["Main-1"] = { name = "Main", holdings = { [SILK] = 6 } } } })
v = V.compute(SILK, "Main-1", c)
t.eq({ v.icon, v.sell.count }, { "sell", 6 }, "enough to post (6 x 950 = 5700)")
settings.sellMinTotal = 0

-- Craft: gloves from silk via bolts. Per craft: 6 silk (flattened), output 1 gloves.
-- Income 40000 * 0.95 = 38000; cost 6 silk at sell value 950 = 5700 -> profit 32300.
local opt = {
	recipeID = 900, name = "Azure Silk Gloves", output = { itemID = GLOVES, quantity = 1 }, perCraft = 6,
	reagents = { { itemID = SILK, quantity = 6 } },
	crafters = { ["Alt-1"] = { known = false, learnCost = 60000, learnSource = "vendor" } },
}
c = ctx({
	chars = {
		["Main-1"] = { name = "Main", holdings = { [SILK] = 50 } },
		["Alt-1"] = { name = "Alt", holdings = {} },
	},
	craftOptions = function(id) return id == SILK and { opt } or {} end,
})
v = V.compute(SILK, "Main-1", c)
-- Learn 60000 / 10 = 6000 per craft -> profit 26300. Cap: 6 gloves sold recently = 6 crafts = 36 silk.
t.eq(v.craft.best.crafter, "Alt-1", "alt crafts when main can't")
t.eq(math.floor(v.craft.best.profit), 26300, "profit after learn cost")
t.eq({ v.icon, v.craft.count, v.craft.crafts, v.sell.count }, { "craft", 36, 6, 14 }, "craft capped by sales, rest sold")

-- Below the percentage threshold: shown, but doesn't take the stack.
market[GLOVES] = 7000 -- income 6650, cost 5700, profit 950 - 6000 learn < 0
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.count, v.craft.best.ok, v.icon }, { 0, false, "sell" }, "unprofitable craft falls through to sell")
market[GLOVES] = 40000

-- Main crafts when it can, even if an alt could too.
opt.crafters["Main-1"] = { known = true }
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.best.crafter, math.floor(v.craft.best.profit) }, { "Main-1", 32300 }, "main preferred, known: no learn cost")

-- Level beats craft.
c.demand = { ["Main-1"] = { [197] = { need = { [SILK] = 10 }, from = 1, to = 76, name = "Tailoring" } } }
v = V.compute(SILK, "Main-1", c)
t.eq({ v.icon, v.level.total, v.craft.count, v.sell.count }, { "level", 10, 36, 4 }, "level first, then craft, then sell")

-- Not enough for one craft.
c.chars["Main-1"].holdings[SILK] = 4
c.demand = {}
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.count, v.craft.reason, v.sell.count }, { 0, "need 6 per craft", 4 }, "too few for a craft")

-- Only the main reagent (largest cost share) drives a craft: thread doesn't claim the gloves.
local THREAD = 6
market[THREAD] = 50
local opt2 = {
	recipeID = 901, name = "Gloves", output = { itemID = GLOVES, quantity = 1 }, perCraft = 1,
	reagents = { { itemID = SILK, quantity = 6 }, { itemID = THREAD, quantity = 1 } },
	crafters = { ["Main-1"] = { known = true } },
}
c = ctx({
	chars = { ["Main-1"] = { name = "Main", holdings = { [SILK] = 12, [THREAD] = 10 } } },
	craftOptions = function() return { opt2 } end,
})
v = V.compute(THREAD, "Main-1", c)
t.eq({ v.craft.count, v.craft.best }, { 0, nil }, "thread is not the main reagent")
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.count, v.craft.crafts }, { 6, 6 }, "silk is (capped at the 6 sold recently)")

-- Demand from our own auctions.
own[GLOVES] = nil
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.crafts, v.craft.best.trial, v.craft.best.capCrafts }, { 2, true, 2 }, "no history: trial batch of 2")
own[GLOVES] = hist(0, 0, 0, 0, 1)
v = V.compute(SILK, "Main-1", c)
t.eq(v.craft.crafts, 1, "one already listed counts against the trial")
own[GLOVES] = hist(0, 0, 0, 0, 2)
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.count, v.craft.best.reason }, { 0, "2 listed already" }, "trial already listed")
own[GLOVES] = hist(1, 5, 4, 1)
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.count, v.craft.best.reason }, { 0, "sold 1 of 6" }, "mostly expires: no craft")
own[GLOVES] = hist(9, 1, 5, 1)
v = V.compute(SILK, "Main-1", c)
t.eq(v.craft.crafts, 2, "sells, but only 1 recently: at least the trial batch")
own[GLOVES] = hist(6, 0, 6, 6)

-- Output price: a stale price doesn't drive a craft; the week's median low caps a spike.
age[GLOVES] = 5
v = V.compute(SILK, "Main-1", c)
t.eq({ v.craft.count, v.craft.best.reason }, { 0, "output price 5 d old" }, "stale output price")
age[GLOVES] = nil
median[GLOVES] = 6000
v = V.compute(SILK, "Main-1", c)
t.eq(v.craft.count, 0, "median low of 6000 makes the craft unprofitable")
median[GLOVES] = nil

-- A learn spread of 0 is treated as 1, not 0/0.
settings.learnPaybackCrafts = 0
opt2.crafters["Main-1"] = { known = false, learnCost = 0, learnSource = "trainer" }
v = V.compute(SILK, "Main-1", c)
t.eq(v.craft.best.profit == v.craft.best.profit, true, "profit is a number")
settings.learnPaybackCrafts = 10

-- A held gem still drives the craft when the pricier bars must be bought.
local GEM, BAR = 7, 8
market[GEM], market[BAR] = 100, 5000
local opt3 = {
	recipeID = 902, name = "Ring", output = { itemID = GLOVES, quantity = 1 }, perCraft = 1,
	reagents = { { itemID = GEM, quantity = 1 }, { itemID = BAR, quantity = 2 } },
	crafters = { ["Main-1"] = { known = true } },
}
c = ctx({
	chars = { ["Main-1"] = { name = "Main", holdings = { [GEM] = 3 } } },
	craftOptions = function() return { opt3 } end,
})
v = V.compute(GEM, "Main-1", c)
t.eq({ v.icon, v.craft.count }, { "craft", 3 }, "held reagent is the main one")

t.done()
