local t = require("testlib")
local ns = t.load("EasyController_MaxDps", "Logic.lua")

local function macroSpell(id)
	return ({ [3] = 1752 })[id]
end

local function pack(...) return { ... } end
local function resolve(actionType, id)
	return pack(ns.SpellForAction(actionType, id, macroSpell))
end

t.eq(resolve("spell", 1752), { "spell", 1752 }, "spell")
t.eq(resolve("macro", 3), { "spell", 1752 }, "macro with a spell")
t.eq(resolve("macro", 4), {}, "macro without a spell")
t.eq(resolve("item", 118), { "item" }, "item")
t.eq(resolve("flyout", 1), {}, "flyout")
t.eq(resolve("spell", nil), {}, "no id")

t.eq(#ns.BUTTON_KEYS, 8, "eight buttons per bar")
t.eq(ns.BUTTON_KEYS[5], { group = "Right", button = "ActionButton1" }, "right group starts at 5")

t.eq(pack(ns.ParseCommand("  test Sinister Strike ")), { "test", "Sinister Strike" }, "test with name")
t.eq(pack(ns.ParseCommand("TEST 1752")), { "test", "1752" }, "case")
t.eq(pack(ns.ParseCommand("clear")), { "clear", "" }, "no arg")
t.eq(pack(ns.ParseCommand("")), { "", "" }, "empty")

t.done()
