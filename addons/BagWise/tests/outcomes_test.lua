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

-- Auction mail. One pending auction of 20, posted at 0, ending after 8 hours, character offline.
local function posted(id, qty, ends)
	return { id = id, item = HERB, qty = qty, status = "active", timeLeft = ends or 8 * H, unit = 50 }
end
local function mail(kind, qty, at) return { kind = kind, item = HERB, qty = qty, at = at } end

st = O.init()
O.snapshot(st, "Alt-1", A, { posted(20, 20) }, 0)
local m = mail("expired", 20, 8 * H + 5)
t.eq(O.mail(st, "Alt-1", A, { m }, 24 * H), 1, "expired mail is new")
t.eq({ outcomes(st), m.matched, next(st.pending["Alt-1"]), st.log[1].ended, st.log[1].via },
	{ { { 20, "expired", 0, 20, 0, 0 } }, true, nil, 8 * H + 5, "mail" }, "expired mail closes a pending auction")
t.eq({ O.mail(st, "Alt-1", A, { mail("expired", 20, 8 * H + 60) }, 25 * H), #st.log }, { 0, 1 }, "same mail read again")

-- The AH was opened first, so it was already logged as unknown; also a record from before `ends` was kept.
for _, old in ipairs({ false, true }) do
	st = O.init()
	O.snapshot(st, "Alt-1", A, { posted(21, 20) }, 0)
	O.snapshot(st, "Alt-1", A, {}, 24 * H)
	if old then st.log[1].ends, st.log[1].owedSold, st.log[1].owedExpired = nil, nil, nil end
	O.mail(st, "Alt-1", A, { mail("expired", 20, 8 * H) }, 25 * H)
	t.eq(outcomes(st), { { 21, "expired", 0, 20, 0, 0 } }, "mail settles an unknown record, old = " .. tostring(old))
end

-- Sold while offline.
st = O.init()
O.snapshot(st, "Alt-1", A, { posted(22, 20) }, 0)
O.mail(st, "Alt-1", A, { mail("sold", 20, 5 * H) }, 24 * H)
O.snapshot(st, "Alt-1", A, { { id = 22, item = HERB, qty = 20, status = "sold", unit = 50 } }, 24 * H)
t.eq(outcomes(st), { { 22, "sold", 20, 0, 0, 0 } }, "sale mail; its Sold entry isn't counted again")
t.eq(O.mailItems(st, "Alt-1", A), { [HERB] = true }, "a used mail keeps its item known")

-- Part sold, the rest expired, in either order.
for _, order in ipairs({ { "sold", "expired" }, { "expired", "sold" } }) do
	st = O.init()
	O.snapshot(st, "Alt-1", A, { posted(23, 40) }, 0)
	local parts = { sold = mail("sold", 15, 6 * H), expired = mail("expired", 25, 8 * H) }
	O.mail(st, "Alt-1", A, { parts[order[1]], parts[order[2]] }, 24 * H)
	t.eq(outcomes(st), { { 23, "partial", 15, 25, 0, 0 } }, order[1] .. " mail first: partial")
end

-- A sale the list already showed uses up its own mail.
st = O.init()
O.snapshot(st, "Alt-1", A, { posted(24, 40) }, 0)
O.snapshot(st, "Alt-1", A, { posted(24, 25, 4 * H) }, 4 * H)
O.mail(st, "Alt-1", A, { mail("sold", 15, 5 * H) }, 5 * H)
O.snapshot(st, "Alt-1", A, {}, 24 * H)
t.eq(outcomes(st), { { 24, "partial", 15, 0, 25, 0 } }, "seen in the list and in the mail: counted once")

-- An auction whose expiry we saw online uses up its mail, so a twin that vanished stays unknown.
st = O.init()
O.snapshot(st, "Alt-1", A, { posted(25, 20), posted(26, 20) }, 0)
O.event(st, "Alt-1", 25, "expired", 8 * H)
O.snapshot(st, "Alt-1", A, {}, 24 * H)
O.mail(st, "Alt-1", A, { mail("expired", 20, 8 * H) }, 24 * H)
t.eq(outcomes(st), { { 25, "expired", 0, 20, 0, 0 }, { 26, "unknown", 0, 0, 20, 0 } }, "mail goes to the known expiry")
-- Two identical mails settle both.
O.mail(st, "Alt-1", A, { mail("expired", 20, 8 * H), mail("expired", 20, 8 * H + 1) }, 25 * H)
t.eq(outcomes(st)[2], { 26, "expired", 0, 20, 0, 0 }, "the second identical mail settles the twin")

-- Part sold unseen, then the rest expired while online: the event says all 40 expired, the mails correct it.
for _, order in ipairs({ { "sold", "expired" }, { "expired", "sold" } }) do
	st = O.init()
	O.snapshot(st, "Alt-1", A, { posted(28, 40) }, 0)
	O.event(st, "Alt-1", 28, "expired", 8 * H)
	local parts = { sold = mail("sold", 15, 7 * H), expired = mail("expired", 25, 8 * H) }
	O.mail(st, "Alt-1", A, { parts[order[1]] }, 9 * H)
	O.mail(st, "Alt-1", A, { parts[order[1]], parts[order[2]] }, 9 * H)
	t.eq(outcomes(st), { { 28, "partial", 15, 25, 0, 0 } }, order[1] .. " mail first: expiry corrected")
	t.eq(O.mail(st, "Alt-1", A, { mail("sold", 15, 7 * H + 1200) }, 9 * H), 0, "expired units with a mail stay expired")
end

-- Mails that belong to nothing we know: an auction still running, too many units, another faction.
st = O.init()
O.snapshot(st, "Alt-1", A, { posted(27, 20, 48 * H) }, 10 * H)
t.eq(O.mail(st, "Alt-1", A, { mail("expired", 20, 9 * H), mail("expired", 20, 20 * H), mail("sold", 30, 12 * H) }, 21 * H), 0,
	"unrelated mails are ignored")
O.snapshot(st, "Alt-1", A, {}, 90 * H)
t.eq(O.mail(st, "Main-1", { faction = "Horde", ruleset = "PvE" }, { mail("expired", 20, 58 * H) }, 90 * H), 0, "other faction")
t.eq(O.mailItems(st, "Alt-1", A), { [HERB] = true }, "items a sale could be about")
O.prune(st, 100 * 86400, 200)

-- Used mails are forgotten once the mail itself is gone.
st = O.init()
st.mailSeen["Alt-1"] = { mail("sold", 1, 0), mail("sold", 1, 39 * 86400) }
O.prune(st, 40 * 86400, 90)
t.eq(#st.mailSeen["Alt-1"], 1, "old mails pruned")

t.done()
