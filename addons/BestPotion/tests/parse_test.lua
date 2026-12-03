local t = require("testlib")
local ns = t.load("BestPotion", "Parse.lua")
local parse = ns.ParseRestores

-- Tooltip text below is Classic-style wording (verify against Forever tooltips).

t.eq(parse({ "Minor Healing Potion", "Use: Restores 70 to 90 health." }), { health = 80 }, "range heal")
t.eq(parse({ "Use: Restores 140 to 180 mana." }), { mana = 160 }, "range mana")
t.eq(parse({ "Use: Restores 500 health." }), { health = 500 }, "single value")
t.eq(parse({ "Use: Restores 375 to 625 health and 375 to 625 mana." }), { health = 500, mana = 500 }, "health and mana")
t.eq(parse({ "Use: Restores 61 health over 18 sec. Must remain seated while eating." }), nil, "food")
t.eq(parse({ "Use: Restores 151 mana over 21 sec. Must remain seated while drinking." }), nil, "drink")
t.eq(parse({ "Equip: Restores 3 health every 5 sec." }), nil, "equip line")
t.eq(parse({}), nil, "no lines")

t.done()
