local t = require("testlib")
local ns = t.load("BlessingsUponYou_Self", "Logic.lua")

local order = ns.DEFAULT_ORDER
local all = { MIGHT = true, KINGS = true, WISDOM = true, LIGHT = true }
local now = 1000

t.eq(ns.KeyOf("Greater Blessing of Kings"), "KINGS", "greater counts")
t.eq(ns.KeyOf("Salvation"), nil, "salvation ignored")

t.eq(ns.SelfPick({}, order, all, now), "MIGHT", "nothing on: first in order")
t.eq(ns.SelfPick({}, order, { KINGS = true }, now), "KINGS", "skips unknown")
t.eq(ns.SelfPick({}, order, {}, now), nil, "knows none")

local fresh = { fromMe = true, expirationTime = now + 3000, duration = 3600 }
local fading = { fromMe = true, expirationTime = now + 200, duration = 3600 }
t.eq(ns.SelfPick({ KINGS = fresh }, order, all, now), nil, "mine on, fresh: nothing")
t.eq(ns.SelfPick({ KINGS = fading }, order, all, now), "KINGS", "mine fading: refresh it")
t.eq(ns.SelfPick({ MIGHT = { fromMe = false, expirationTime = now + 3000, duration = 3600 } }, order, all, now),
	"KINGS", "another paladin's Might: next one")
t.eq(ns.SelfPick({ MIGHT = { fromMe = true } }, order, all, now), nil, "mine, no expiry info: nothing")

t.eq(ns.IsFading({ expirationTime = now + 59, duration = 300 }, now), true, "under a minute")
t.eq(ns.IsFading({ expirationTime = now + 61, duration = 300 }, now), false, "short buff, over a minute")

t.eq(ns.ParseOrder("kings might kings"), { "KINGS", "MIGHT" }, "parse, dedupe")
t.eq({ ns.ParseOrder("kings salvation") }, { nil, "salvation" }, "parse, bad word")
t.eq({ ns.ParseOrder("") }, { nil, "" }, "parse, empty")

-- The client refuses a whole snippet holding braces or the word "function".
t.eq(ns.SNIPPET:find("[{}]"), nil, "snippet: no braces")
t.eq(ns.SNIPPET:find("function"), nil, "snippet: no function")

t.done()
