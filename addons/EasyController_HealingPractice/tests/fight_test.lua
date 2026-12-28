local t = require("testlib")
local ns = t.load("EasyController_HealingPractice", "Heals.lua", "Fight.lua")

-- Descriptions: Classic wording, Forever's own (verify: the addon's log has them)
t.eq(ns.ParseHeal("Heals a friendly target for 42 to 51."), { min = 42, max = 51 }, "range")
t.eq(ns.ParseHeal("Heals a friendly target for 1,042 to 1,151."), { min = 1042, max = 1151 }, "thousands")
t.eq(ns.ParseHeal("Heals a friendly target for 160."), { min = 160, max = 160 }, "one number")
t.eq(ns.ParseHeal("Heals the target for 32 over 12 sec."), { min = 0, max = 0, hot = { total = 32, secs = 12 } }, "over time")
t.eq(ns.ParseHeal("Heals the target of 45 damage over 15 sec."), { min = 0, max = 0, hot = { total = 45, secs = 15 } }, "Renew")
t.eq(ns.ParseHeal("Heals a friendly target for 93 to 107 and another 98 over 21 sec."),
	{ min = 93, max = 107, hot = { total = 98, secs = 21 } }, "both")
t.eq(ns.ParseHeal("Blasts the target with Holy energy, causing 204 to 220 Holy damage to an enemy, or 304 to 320 healing to an ally."),
	{ min = 304, max = 320 }, "Holy Shock")
t.eq(ns.ParseHeal("A powerful prayer heals party members within 30 yards for 301 to 321."),
	{ min = 301, max = 321, group = true }, "group") -- the 30 yards are not the heal
t.eq(ns.ParseHeal("Heals a friendly target for an amount equal to the Paladin's maximum health."), nil, "Lay on Hands")
t.eq(ns.ParseHeal("A targeted party member is protected from all physical attacks for 8 sec."), nil, "Protection")
t.eq(ns.ParseHeal(""), nil, "empty")
t.eq(ns.ParseHeal(nil), nil, "nothing")

local function fixed(v) return function(n) return n and 1 or v end end
t.eq({ ns.RollHeal({ min = 100, max = 200 }, 0, fixed(0.5)) }, { 150, false }, "roll")
t.eq({ ns.RollHeal({ min = 100, max = 200 }, 60, fixed(0.5)) }, { 225, true }, "crit")

-- A mid-level paladin: a big slow heal and a small cheap one (made-up numbers)
local BIG = { heal = { min = 480, max = 540 }, cast = 2.5, cost = 365 }
local SMALL = { heal = { min = 150, max = 170 }, cast = 1.5, cost = 70 }
local MANA = 2600
t.eq(math.floor(ns.Capacity({ BIG, SMALL }, MANA, 90)), math.floor(160 / 70 * MANA), "bound by mana")
t.eq(math.floor(ns.Capacity({ BIG }, 0, 90)), math.floor(510 / 2.5 * 63), "no mana: bound by time")

local you, spells = 2300, { BIG, SMALL }
local function new(difficulty, adds, cures)
	return ns.NewBossFight({ kind = adds, cures = cures, you = { name = "You", class = "PALADIN", max = you }, difficulty = difficulty,
		capacity = ns.Capacity(spells, MANA, ns.FightLength(adds)) })
end

-- A sensible healer: always the lowest one, the big heal when far down
local function play(difficulty, reaction, adds, cures)
	local f = new(difficulty, adds, cures)
	local mana, busy, idle, target, spell = MANA, nil, 0, nil, nil
	while not f.result do
		f:Step(0.1)
		if busy and f.time >= busy then
			f:Heal(target, (ns.RollHeal(spell.heal, 5, math.random, target == f.tank and spell.bonus or 0)))
			mana, busy, idle = mana - spell.cost, nil, f.time + reaction
		elseif not busy and f.time >= idle then
			local low = 1
			for i, m in ipairs(f.members) do
				if not m.dead and m.hp / m.max < low then low, target = m.hp / m.max, i end
			end
			spell = low < 0.45 and mana >= BIG.cost and BIG or SMALL
			if low < 0.85 and mana >= spell.cost then busy = f.time + spell.cast end
		end
	end
	return f
end

math.randomseed(7)
local GAMES = 200
local function wins(difficulty, reaction, adds, cures)
	local n = 0
	for _ = 1, GAMES do if play(difficulty, reaction, adds, cures).result.won then n = n + 1 end end
	return n / GAMES
end
local unhealed, longest = 0, 0
for _ = 1, GAMES do
	local f = new("easy")
	while not f.result do f:Step(0.1) end
	if f.result.won then unhealed = unhealed + 1 end
	longest = math.max(longest, f.time)
end
t.eq(unhealed, 0, "nobody heals: always a wipe")
local easy, normal, hard, slow = wins("easy", 0.4), wins("normal", 0.4), wins("hard", 0.4), wins("normal", 4)
print(("     won: easy %.0f%%, normal %.0f%%, hard %.0f%%, normal but slow %.0f%%; unhealed lasts up to %.0f s")
	:format(easy * 100, normal * 100, hard * 100, slow * 100, longest))
t.eq(easy > 0.95, true, "easy: a sensible healer wins")
t.eq(normal > 0.8, true, "normal: usually")
t.eq(hard <= normal, true, "hard is not easier")

local ILL = { poison = true, disease = true }
print(("     with adds and poison, neither protected nor cured: easy %.0f%%, normal %.0f%%, hard %.0f%%")
	:format(wins("easy", 0.4, "adds", ILL) * 100, wins("normal", 0.4, "adds", ILL) * 100, wins("hard", 0.4, "adds", ILL) * 100))
t.eq(wins("easy", 0.4, "adds", ILL) > 0.9, true, "adds: easy is won")
t.eq(wins("normal", 0.4, "adds", ILL) > 0.6, true, "adds: normal mostly")

-- The player's own numbers (health, mana and texts of 27 December), Oath on the tank
local was = { you, spells, MANA, BIG, SMALL }
BIG = { heal = { min = 765, max = 847 }, cast = 2.2, cost = 365, bonus = 600 }
SMALL = { heal = { min = 157, max = 171 }, cast = 1.5, cost = 70, bonus = 350 }
you, spells, MANA = 3031, { BIG, SMALL }, 2204
for _, adds in ipairs({ "boss", "adds", "pulls" }) do
	print(("     level 40ish with Oath, %s: easy %.0f%%, normal %.0f%%, hard %.0f%%"):format(adds,
		wins("easy", 0.4, adds, ILL) * 100, wins("normal", 0.4, adds, ILL) * 100, wins("hard", 0.4, adds, ILL) * 100))
end
you, spells, MANA, BIG, SMALL = unpack(was)

-- The wipe: always ends, and a healer lasts longer than none
local function lasts(heal)
	local sum, most = 0, 0
	for _ = 1, 60 do
		local f = heal and play("normal", 0.4, "wipe", ILL) or new("normal", "wipe", ILL)
		while not f.result do f:Step(0.1) end
		sum, most = sum + f.time, math.max(most, f.time)
	end
	return sum / 60, most
end
local with, most = lasts(true)
local without = lasts(false)
print(("     wipe: %.0f s with a healer (at most %.0f), %.0f without"):format(with, most, without))
t.eq({ with > without + 12, most < 300 }, { true, true }, "the wipe comes, later with heals")
t.eq(play("normal", 0.4, "wipe"):Summary()[1]:find("^You held out") ~= nil, true, "its summary")

-- Fire: it burns until you have moved enough
local b = ns.NewBossFight({ kind = "boss", fire = true, loot = true, capacity = 1, difficulty = "easy",
	you = { name = "You", class = "PALADIN", max = 1000 } })
b.nextSwing, b.special.at, b.nextFire = 1e9, 1e9, 0
for _ = 1, 30 do b:Step(0.1) end
t.eq({ b:Note(1), b.members[1].hp < 1000 }, { "MOVE!", true }, "fire under you")
b.moving, b.nextFire = true, 1e9
for _ = 1, 20 do b:Step(0.1) end
t.eq({ b:Note(1), #b.stats.moves }, { nil, 1 }, "moved out of it")
b.nextLoot = 0
local rolls = 0
for _, e in ipairs(b:Step(0.1)) do if e.kind == "loot" then rolls = rolls + 1 end end
t.eq(rolls, 1, "a loot roll")
t.eq(ns.KeepsCasting({ { text = "Gives your Flash of Light and Holy Light spells a 70% chance to not lose casting time when you take damage." } }),
	70, "Spiritual Focus (Classic wording, verify)")

-- Protection, adds and poison
local p = new("normal", "adds", ILL)
p.nextSwing, p.special.at, p.nextIll = 1e9, 1e9, 1e9
while not p.loose do p:Step(0.1) end
local on = p.loose.on
t.eq({ p:Note(on), on ~= p.tank }, { "ADD!", true }, "an add on another than the tank")
t.eq({ p:Protect(on, 10, 60), p:Protect(on, 10, 60) }, { true, false }, "protected, then Forbearance")
p:Step(0.1)
t.eq({ p.loose, p:Note(on) }, { nil, "PROTECTED" }, "the add leaves them")
p.nextAdd = 1e9
p:Protect(p.tank, 10, 60)
t.eq({ p:Victim() ~= p.tank, p:Victim() ~= on }, { true, true }, "a protected tank: the boss hits another")
p.nextIll = 0
p:Step(0.1)
local ill
for i, m in ipairs(p.members) do if m.ill then ill = i end end
t.eq({ p:Cure(ill, { magic = true }), p:Cure(ill, ILL), p.members[ill].ill }, { false, true }, "only what the spell cures")

-- Texts from the game's log
t.eq(ns.ParseSpecial("A targeted party member is protected from all physical attacks for 10 sec, but during that time they cannot attack"
	.. " or use physical abilities.  Applies Forbearance for 1 min. Cannot be cast while Forbearance is active."),
	{ kind = "protect", secs = 10, wait = 60 }, "Blessing of Protection")
t.eq(ns.ParseSpecial("Places a Blessing on the friendly target, granting immunity to movement impairing effects for 10 sec."), nil, "Freedom")
t.eq({ ns.RollHeal({ min = 100, max = 100 }, 100, fixed(0.5), 100, ns.CritWorth({ { text = "Increases the critical strike bonus of our"
	.. " Holy spells by 50%." } })) }, { 350, true }, "Oath, then a critical worth 75% more")

-- Counting
local f = new("normal")
t.eq({ f:Heal(1, 100) }, { 0, 100 }, "full health: all too much")
f:Hurt(1, 1400)
f.time = 3
t.eq({ f:Heal(1, 500) }, { 500, 0 }, "all of it needed")
t.eq(f.stats.answers, { 3 }, "time under half")
f:Hurt(3, 1e6)
t.eq({ f.members[3].dead, (f:Heal(3, 100)) }, { true, 0 }, "the dead stay dead")

local h = new("normal")
h.nextSwing, h.special.at = 1e9, 1e9
h:Hurt(1, 1000)
h:AddHot(1, 400, 12)
for _ = 1, 130 do h:Step(0.1) end
t.eq({ h.members[1].hp, h.members[1].hot }, { 1700 }, "over time: all four ticks")
t.eq(#play("easy", 0.4):Summary() >= 4, true, "summary")

t.eq({ ns.CritWorth({ { text = "Increases the critical strike healing bonus of your Holy spells by 50%." } }),
	ns.CritWorth({ { text = "Increases your critical strike chance by 5%." } }) }, { 1.75, 1.5 }, "as Forever words Holy Power")
t.done()
