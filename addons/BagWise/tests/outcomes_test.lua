local t = require("testlib")
local ns = t.load("BagWise", "Outcomes.lua")
local O = ns.Outcomes

-- Made-up auction and item IDs; character keys are placeholders.
local HERB, POTION = 10, 20
local A = { faction = "Alliance", ruleset = "PvE" }
local H = 3600

local function outcomes(st)
	local out = {}
	for i, r in ipairs(st.log) do out[i] = { r.id, r.outcome, r.sold, r.expired, r.unknown, r.cancelled } end
	return out
end

-- Posted, then vanished well before its end: sold.
local st = O.init()
O.snapshot(st, "Main-1", A, { { id = 1, item = HERB, qty = 20, status = "active", timeLeft = 24 * H, unit = 100 } }, 0)
t.eq(st.pending["Main-1"][1].left, 20, "new auction is pending")
O.snapshot(st, "Main-1", A, {}, 5 * H)
t.eq(outcomes(st), { { 1, "sold", 20, 0, 0, 0 } }, "vanished early: sold")
t.eq(st.log[1].via, "vanished early", "how it was decided")
t.eq({ st.log[1].posted, st.log[1].ended, st.log[1].unit, st.log[1].faction }, { 0, 5 * H, 100, "Alliance" }, "record fields")

-- Vanished after its end: unknown, unless a sold notification came.
st = O.init()
O.snapshot(st, "Main-1", A, { { id = 2, item = HERB, qty = 5, status = "active", timeLeft = 12 * H, unit = 100 } }, 0)
O.snapshot(st, "Main-1", A, {}, 30 * H)
t.eq(outcomes(st), { { 2, "unknown", 0, 0, 5, 0 } }, "vanished late: unknown")
O.snapshot(st, "Main-1", A, { { id = 3, item = HERB, qty = 5, status = "active", timeLeft = 12 * H, unit = 100 } }, 30 * H)
O.event(st, "Main-1", 3, "soldNote", 31 * H)
O.snapshot(st, "Main-1", A, {}, 60 * H)
t.eq(outcomes(st)[2], { 3, "sold", 5, 0, 0, 0 }, "vanished late after a sold notification: sold")

-- Logging in on an alt doesn't touch the main's pending auctions.
st = O.init()
O.snapshot(st, "Main-1", A, { { id = 4, item = HERB, qty = 1, status = "active", timeLeft = 24 * H, unit = 100 } }, 0)
O.snapshot(st, "Alt-1", A, {}, H)
t.eq({ #st.log, st.pending["Main-1"][4] ~= nil }, { 0, true }, "alt snapshot leaves main's auction alone")

-- Commodity sells in parts: units, not auctions.
st = O.init()
O.snapshot(st, "Main-1", A, { { id = 5, item = POTION, qty = 10, status = "active", timeLeft = 24 * H, unit = 500 } }, 0)
O.snapshot(st, "Main-1", A, {
	{ id = 5, item = POTION, qty = 6, status = "active", timeLeft = 20 * H, unit = 500 },
	{ id = 99, item = POTION, qty = 4, status = "sold", unit = 500 },
}, 4 * H)
t.eq({ st.pending["Main-1"][5].left, st.pending["Main-1"][5].sold, #st.log }, { 6, 4, 0 },
	"part sold; its sold entry with another ID isn't counted twice")
O.snapshot(st, "Main-1", A, {
	{ id = 5, item = POTION, qty = 6, status = "active", timeLeft = 19 * H, unit = 500 },
	{ id = 99, item = POTION, qty = 4, status = "sold", unit = 500 },
}, 5 * H)
t.eq({ st.pending["Main-1"][5].sold, #st.log }, { 4, 0 }, "the sold entry still listed later isn't counted either")
-- The sold entry shows up only one look after the drop.
local st2 = O.init()
O.snapshot(st2, "Main-1", A, { { id = 5, item = POTION, qty = 10, status = "active", timeLeft = 24 * H, unit = 500 } }, 0)
O.snapshot(st2, "Main-1", A, { { id = 5, item = POTION, qty = 7, status = "active", timeLeft = 20 * H, unit = 500 } }, 4 * H)
O.snapshot(st2, "Main-1", A, {
	{ id = 5, item = POTION, qty = 7, status = "active", timeLeft = 19 * H, unit = 500 },
	{ id = 98, item = POTION, qty = 3, status = "sold", unit = 500 },
}, 5 * H)
t.eq({ st2.pending["Main-1"][5].sold, #st2.log }, { 3, 0 }, "a late sold entry uses the credit")
O.event(st, "Main-1", 5, "expired", 24 * H)
t.eq(outcomes(st), { { 5, "partial", 4, 6, 0, 0 } }, "rest expired: partial")

-- "Sold" status for a pending auction; the entry stays listed for a while and isn't counted again.
st = O.init()
O.snapshot(st, "Main-1", A, { { id = 6, item = HERB, qty = 1, status = "active", timeLeft = 24 * H, unit = 100 } }, 0)
O.snapshot(st, "Main-1", A, { { id = 6, item = HERB, qty = 1, status = "sold", unit = 100 } }, H)
O.snapshot(st, "Main-1", A, { { id = 6, item = HERB, qty = 1, status = "sold", unit = 100 } }, 2 * H)
t.eq(outcomes(st), { { 6, "sold", 1, 0, 0, 0 } }, "sold status counted once")

-- Posted and sold between two looks.
st = O.init()
O.snapshot(st, "Main-1", A, { { id = 7, item = HERB, qty = 2, status = "sold", unit = 100 } }, 0)
O.snapshot(st, "Main-1", A, { { id = 7, item = HERB, qty = 2, status = "sold", unit = 100 } }, H)
t.eq(outcomes(st), { { 7, "sold", 2, 0, 0, 0 } }, "never pending, sold once")

-- Cancel and expire events; unknown IDs are ignored.
st = O.init()
O.snapshot(st, "Main-1", A, {
	{ id = 8, item = HERB, qty = 3, status = "active", timeLeft = 24 * H, unit = 100 },
	{ id = 9, item = HERB, qty = 3, status = "active", timeLeft = 24 * H, unit = 100 },
}, 0)
O.event(st, "Main-1", 8, "cancelled", H)
O.event(st, "Main-1", 9, "expired", 24 * H)
t.eq(O.event(st, "Main-1", 1234, "expired", 24 * H), nil, "unknown auction ignored")
table.sort(st.log, function(a, b) return a.id < b.id end)
t.eq(outcomes(st), { { 8, "cancelled", 0, 0, 0, 3 }, { 9, "expired", 0, 3, 0, 0 } }, "events close auctions")

-- No time left known: vanishing is unknown.
st = O.init()
O.snapshot(st, "Main-1", A, { { id = 10, item = HERB, qty = 1, status = "active", unit = 100 } }, 0)
O.snapshot(st, "Main-1", A, {}, H)
t.eq(outcomes(st), { { 10, "unknown", 0, 0, 1, 0 } }, "no end time: unknown")

-- Stats: rate over units with a known result, recent sales, listed, group filter.
st = O.init()
st.log = {
	{ id = 1, item = HERB, sold = 4, expired = 0, unknown = 0, ended = 0, faction = "Alliance", ruleset = "PvE" },
	{ id = 2, item = HERB, sold = 0, expired = 4, unknown = 0, ended = 10 * 86400, faction = "Alliance", ruleset = "PvE" },
	{ id = 3, item = HERB, sold = 2, expired = 0, unknown = 0, ended = 13 * 86400, faction = "Alliance", ruleset = "PvE" },
	{ id = 4, item = HERB, sold = 0, expired = 0, unknown = 5, ended = 13 * 86400, faction = "Alliance", ruleset = "PvE" },
	{ id = 5, item = HERB, sold = 9, expired = 0, unknown = 0, ended = 13 * 86400, faction = "Horde", ruleset = "PvE" },
	{ id = 6, item = HERB, sold = 9, expired = 0, unknown = 0, ended = 0, faction = "Alliance", ruleset = "PvE", old = true },
}
st.log[6].ended = -100 * 86400
st.pending["Alt-1"] = { [50] = { item = HERB, left = 7, faction = "Alliance", ruleset = "PvE" } }
local s = O.stats(st, HERB, A, 14 * 86400, 30, 7)
t.eq(s, { sold = 6, expired = 4, unknown = 5, auctions = 3, recentSold = 2, listed = 7 }, "stats")
t.eq({ O.rate(s), O.text(s) }, { 0.6, "sold 6 of 10" }, "rate and text")
t.eq(O.stats(st, POTION, A, 14 * 86400, 30, 7), nil, "no history: nil")
t.eq({ O.summary(s), O.summary(nil), O.summary({ sold = 0, expired = 0, listed = 2 }) },
	{ "sold 6 of 10 · 7 listed", "no sales yet", "no sales yet · 2 listed" }, "summary")

-- Prune: old records go; pending long past its end closes as unknown.
st = O.init()
st.log = { { id = 1, item = HERB, sold = 1, expired = 0, unknown = 0, ended = 0 } }
st.pending["Main-1"] = { [2] = { item = HERB, qty = 1, left = 1, sold = 0, seen = 0, last = 0, ends = 86400 } }
st.soldSeen[3] = 0
O.prune(st, 90 * 86400, 60)
t.eq({ #st.log, st.log[1].id, st.log[1].outcome, next(st.pending["Main-1"]), next(st.soldSeen) },
	{ 1, 2, "unknown", nil, nil }, "pruned")

t.done()
