local t = require("testlib")
local ns = t.load("HealKit_Hover", "Parse.lua")

local A = { kind = "spell", name = "Holy Light" }
local B = { kind = "macro", name = "Heal Tank" }
local C = { kind = "spell", id = 639, name = "Holy Light", sub = "Rank 3" }

t.eq(ns.ROW, 6, "six per bar")
t.eq(ns.MAX_SLOTS, 12, "two bars")

t.eq(ns.Compact({}), {}, "empty")
t.eq(ns.Compact(nil), {}, "nil slots")
t.eq(ns.Compact({ [2] = A, [5] = B, [10] = C }), { A, B, C }, "gaps closed, order kept")
t.eq(ns.Compact({ [13] = A }), {}, "past the last slot ignored")

local s = { A, nil, B }
t.eq(ns.Move(s, 1, 1), true, "move right")
t.eq(s[1], nil, "old place empty")
t.eq(s[2], A, "moved into the gap")
t.eq(ns.Move(s, 2, 1), true, "swap with a filled slot")
t.eq({ s[2], s[3] }, { B, A }, "swapped")
t.eq(ns.Move(s, 1, -1), false, "no slot left of 1")
local full = { [12] = A }
t.eq(ns.Move(full, 12, 1), false, "no slot past 12")
t.eq(full[12], A, "unchanged")

local bars = { [2] = A, [8] = B }
t.eq(ns.Move(bars, 2, ns.ROW), true, "down to the bottom bar")
t.eq({ bars[2], bars[8] }, { B, A }, "swapped across bars, same column")
t.eq(ns.Move(bars, 9, ns.ROW), false, "no bar below the bottom one")

t.eq(ns.MacroSpells("/cast Flash of Light"), { "Flash of Light" }, "plain cast")
t.eq(ns.MacroSpells("#showtooltip Lay on Hands\n/stopcasting\n/cast Holy Light"), { "Lay on Hands", "Holy Light" }, "showtooltip first")
t.eq(ns.MacroSpells("#showtooltip\n/cast [@focus,help] !Holy Light(Rank 3); Flash of Light"), { "Holy Light" }, "conditions, ! and rank")
t.eq(ns.MacroSpells("/stopcasting\r\n/CAST Purify"), { "Purify" }, "second line, CRLF, any case")
t.eq(ns.MacroSpells("#showtooltip 13\n/use 13\n/cast Divine Favor"), { "Divine Favor" }, "gear slots skipped")
t.eq(ns.MacroSpells("/cast [nomod] ; Flash of Light"), { "Flash of Light" }, "empty first option")
t.eq(ns.MacroSpells("/use Major Healing Potion\n/cast Holy Light"), { "Major Healing Potion", "Holy Light" }, "/use counts")
t.eq(ns.MacroSpells("/cast [@focus] !Holy Light (Rank 3)", true), { "Holy Light(Rank 3)" }, "rank kept")
t.eq(ns.MacroSpells("#showtooltip\n/cast Flash of Light", true), { "Flash of Light" }, "no rank, kept as is")
t.eq(ns.MacroSpells("/say hi"), {}, "no cast")
t.eq(ns.MacroSpells(nil), {}, "no body")

t.eq({ ns.ParseSize("auto") }, { 0, 0 }, "auto")
t.eq({ ns.ParseSize(" AUTO ") }, { 0, 0 }, "auto any case")
t.eq({ ns.ParseSize("30") }, { 30, 30 }, "square")
t.eq({ ns.ParseSize("30 24") }, { 30, 24 }, "width height")
t.eq({ ns.ParseSize("22.5 18") }, { 22.5, 18 }, "decimals")
t.eq({ ns.ParseSize("0 10") }, { nil }, "zero width")
t.eq({ ns.ParseSize("big") }, { nil }, "words")
t.eq({ ns.ParseSize("") }, { nil }, "empty size")

t.eq(ns.ParseNumber("-3"), -3, "negative")
t.eq(ns.ParseNumber(" 2 "), 2, "spaces")
t.eq(ns.ParseNumber("up"), nil, "not a number")

t.done()
