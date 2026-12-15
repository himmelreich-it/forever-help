local t = require("testlib")
local ns = t.load("BagWise", "Values.lua")
local V = ns.Values

t.eq({ V.median({ 3, 1, 2 }), V.median({ 4, 1, 3, 2 }), V.median({}) }, { 2, 2.5, nil }, "median")

-- Auctionator history rows (GetPriceHistory shape, newest first); made-up values.
local history = {
	{ rawDay = 110, minSeen = 900, available = 40 },
	{ rawDay = 108, minSeen = 100, available = 3 },
	{ rawDay = 105, minSeen = 1000, available = 12 },
	{ rawDay = 103, minSeen = 1100, available = 9 },
	{ rawDay = 90, minSeen = 5, available = 1 },
}
t.eq(V.market(history, 7), { median = 900, listed = 40, days = 3 }, "days 104-110 only (103 is 8 days back), listed on the newest")
t.eq(V.market({}, 7), nil, "no history")

t.done()
