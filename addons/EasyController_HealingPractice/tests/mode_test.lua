-- A practice with EasyController_HealMode only: no party wheel on a button.
local t = require("testlib")
local events
local function widget()
	local w = { attr = {} }
	function w:SetScript(n, fn) if n == "OnEvent" then events = fn end end
	return setmetatable(w, { __index = function(_, k) if k:match("^%u") then return function() end end end })
end
_G.CreateFrame, _G.SlashCmdList = widget, {}
_G.InCombatLockdown = function() return false end
_G.IsInGroup, _G.UnitIsDeadOrGhost, _G.issecretvalue = _G.InCombatLockdown, _G.InCombatLockdown, _G.InCombatLockdown
_G.GetTime = function() return 0 end
_G.wipe = function(x) for k in pairs(x) do x[k] = nil end end
_G.UnitHealthMax, _G.UnitPowerMax, _G.UnitPower = function() return 2300 end, function() return 2600 end, function() return 2600 end
_G.UnitClass, _G.UnitName = function() return "Paladin", "PALADIN" end, function() return "You" end
_G.GetSpellCritChance = function() return 0 end
_G.Enum = { PowerType = { Mana = 0 } }
-- (3 to 5 as the game words them; Oath of Light's as a guide quotes it, verify)
local TEXTS = { "Heals a friendly target for 160.", "Protects.",
	"Heals a friendly target for an amount equal to the Paladin's maximum health and restores 250 of their mana.",
	"A targeted party member is protected from all physical attacks for 10 sec, but during that time they cannot attack."
		.. "  Applies Forbearance for 1 min. Cannot be cast while Forbearance is active.",
	"Purifies the friendly target, removing 1 disease effect and 1 poison effect.",
	[6] = "Applies Light's Vigil to a friendly target for 30 sec. The caster's next Holy Shock on the target incurs no cooldown"
		.. " and heals the target and their party for 300 to 300. Only one Vigil per Paladin may be active in each party.",
	[7] = "Blasts the target with Holy energy, causing 189 to 200 Holy damage to an enemy, or 400 to 400 healing to an ally.",
	[90] = "Increases the critical strike bonus of your Holy spells by 50%.",
	[1328548] = "Swear an Oath to protect target ally for 1 hour, increasing the healing of your Holy Light on them by up to 600,"
		.. " your Flash of Light by up to 350, and your Holy Shock by up to 1,600." }
local casting
_G.UnitCastingInfo = function() return casting end
_G.C_ClassTalents = { GetActiveConfigID = function() return 7 end }
_G.C_Traits = {
	GetConfigInfo = function() return { treeIDs = { 1 } } end, GetTreeNodes = function() return { 1, 2 } end,
	GetNodeInfo = function(_, n) return { currentRank = (n - 1) * 5, activeEntry = { entryID = n } } end,
	GetEntryInfo = function() return { definitionID = 3 } end, GetDefinitionInfo = function() return { spellID = 90 } end,
}
_G.C_TooltipInfo = { GetTraitEntry = function(entry, rank)
	return { lines = { { leftText = ("Entry %d gives your Flash of Light spells a %d%% chance to not lose casting time."):format(entry, 14 * rank) } } }
end }
_G.C_Spell = {
	GetSpellDescription = function(id) return TEXTS[id] end,
	GetSpellName = function(id) return "talent " .. id end,
	RequestLoadSpellData = function() end,
	GetSpellInfo = function(id) return { iconID = 50 + id, name = id == 1 and "Flash of Light" or id == 7 and "Holy Shock" or "Spell " .. id, castTime = 1500 } end,
	GetSpellPowerCost = function() return {} end,
	GetSpellTexture = function(id) return id == 1328548 and 77 or nil end,
}
local looting = false
local given, calls = nil, 0
_G.EasyController_HealModeAPI = {
	On = function() return true end,
	Spells = function() return { 1, 2, 3, 4, 5, 6, 7 } end,
	Practice = function(p) given, calls = p, calls + 1 return calls ~= 2 end,
}
local function real_heal(flag) events(widget(), "UNIT_COMBAT", "player", "HEAL", flag or "", 1, 2) end
local ns = t.load("EasyController_HealingPractice", "Heals.lua", "Talents.lua", "Fight.lua", "Core.lua")
ns.Wheel = { Check = function() return true end, Spells = function() return {} end, On = function() return true end,
	Off = function() return true end }
ns.Loot = { Where = function() end, Hide = function() end, Step = function() end, Focused = function() return false end, Waiting = function() return looting end,
	Show = function() looting = true end }
for _, n in ipairs({ "StartPanel", "SetPanelText", "ShowHeal", "MarkRow", "DrawPanel", "CreateMinimapButton" }) do ns[n] = function() end end
events(widget(), "ADDON_LOADED", "EasyController_HealingPractice")
ns.Start()
t.eq({ ns.Running(), given.isHeal(1), given.isHeal(2), given.member(1).name }, { true, true, false, "You" }, "given the fight")
t.eq(table.concat(ns.db.log, "\n"):find("keeps casting | 70", 1, true) ~= nil, true, "a talent at its own rank, 5 of 5")
ns.OnUpdate(3.1)
ns.fight:Hurt(4, 900)
local hp = ns.fight.members[4].hp
given.used(4)
events(widget(), "UNIT_SPELLCAST_SENT", "player", "You", "g", 1)
real_heal() events(widget(), "UNIT_SPELLCAST_SUCCEEDED", "player", "g", 1)
t.eq(ns.fight.members[4].hp - hp, ns.fight.tank == 4 and 510 or 160, "its heal lands on the chosen member")
local tank = ns.fight.members[ns.fight.tank]
ns.fight:Hurt(ns.fight.tank, 1500)
hp = tank.hp
given.used(ns.fight.tank)
events(widget(), "UNIT_SPELLCAST_SENT", "player", "You", "h", 1)
real_heal() events(widget(), "UNIT_SPELLCAST_SUCCEEDED", "player", "h", 1)
t.eq(tank.hp - hp, 510, "more on the tank: Oath of Light")
t.eq({ given.can(2), given.can(3), given.can(4), given.can(5) }, { false, true, true, true }, "what is pretended")
casting = "Holy Light"
given.pretend(1, 3)
t.eq(given.can(3), true, "not while casting")
casting = nil
ns.fight:Hurt(1, 2000)
given.pretend(1, 3)
t.eq({ ns.fight.members[1].hp, given.can(3) }, { 2300, false }, "Lay on Hands: all of it, once")
local clock = 10
_G.GetTime = function() return clock end
given.pretend(1, 4)
t.eq(given.member(1).note, "PROTECTED", "Blessing of Protection")
t.eq(given.member(1).blessing, 54, "its icon on them")
local tank = given.member(ns.fight.tank)
t.eq({ tank.role, tank.oath, given.member(1).oath }, { "tank", 77 }, "Oath of Light's on the tank")
ns.fight.time = ns.fight.time + 11
t.eq(given.member(1).blessing, nil, "gone when it ends")
ns.fight.time = ns.fight.time - 11
clock = 20
ns.fight.members[2].ill = { kind = "poison", since = 0, at = 99, left = 5 }
given.pretend(2, 5)
t.eq({ given.member(2).note, given.can(5) }, { nil, true }, "cured, and again later")
-- Purify is a real cast: cures, and its mana counts
t.eq(given.isHeal(5), true, "Purify may be cast")
_G.C_Spell.GetSpellPowerCost = function() return { { type = 0, cost = 73 } } end
local function ill() ns.fight.members[2].ill = { kind = "poison", since = 0, at = 99, left = 5 } end
ill()
local mana, count = ns.fight.stats.mana, ns.fight.stats.casts
given.used(2)
events(widget(), "UNIT_SPELLCAST_SENT", "player", "You", "p", 5)
t.eq(given.member(2).note, "POISON", "not before it lands")
events(widget(), "UNIT_SPELLCAST_SUCCEEDED", "player", "p", 5)
t.eq({ given.member(2).note, ns.fight.stats.mana - mana, ns.fight.stats.casts - count }, { nil, 73, 0 }, "cured for its mana")
-- Out of mana: not cured; "nothing to dispel", sent or not: cured all the same
ill()
clock = 30
given.used(2)
events(widget(), "UNIT_SPELLCAST_FAILED", "player", "q", 5)
events(widget(), "UI_ERROR_MESSAGE", 5, "Not enough mana")
t.eq(given.member(2).note, "POISON", "no mana, no cure")
clock = 40
given.used(2)
events(widget(), "UNIT_SPELLCAST_FAILED", "player", "r", 5)
events(widget(), "UI_ERROR_MESSAGE", 6, "Nothing to dispel")
t.eq(given.member(2).note, nil, "refused before it was sent")
ill()
clock = 50
given.used(2)
events(widget(), "UNIT_SPELLCAST_SENT", "player", "You", "s", 5)
events(widget(), "UNIT_SPELLCAST_FAILED", "player", "s", 5)
events(widget(), "UI_ERROR_MESSAGE", 6, "Nothing to dispel")
t.eq(given.member(2).note, nil, "refused after")
_G.C_Spell.GetSpellPowerCost = function() return {} end
-- Hit while casting: the heal comes later
ns.db.delays = true
local real = math.random
math.random = function(n) return n and 1 or 0.999 end
ns.fight.nextSwing, ns.fight.special.at, ns.fight.nextFire, ns.fight.nextLoot, ns.fight.nextIll = 1e9, 1e9, 1e9, 0, 1e9
local other = ns.fight.tank == 3 and 4 or 3
ns.fight:Hurt(other, 500)
hp = ns.fight.members[other].hp
given.used(other)
events(widget(), "UNIT_SPELLCAST_SENT", "player", "You", "i", 1)
events(widget(), "UNIT_SPELLCAST_START", "player", "i", 1)
local step = ns.fight.Step
ns.fight.Step = function(f, e) local list = step(f, e) f:Hurt(1, 1) return list end
ns.OnUpdate(0.1)
ns.fight.Step = nil
t.eq(given.alert():find("Loot roll", 1, true) ~= nil, true, "a loot roll is announced")
real_heal() events(widget(), "UNIT_SPELLCAST_SUCCEEDED", "player", "i", 1)
t.eq(ns.fight.members[other].hp, hp, "not yet")
for _ = 1, 6 do ns.OnUpdate(0.1) end
t.eq({ ns.fight.members[other].hp - hp, ns.fight.stats.delayed }, { 160, 1 }, "half a second late")
-- Light's Vigil: nothing at first, then Holy Shock heals them all
local function cast(i, id, guid)
	given.used(i)
	events(widget(), "UNIT_SPELLCAST_SENT", "player", "You", guid, id)
	events(widget(), "UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
end
local function healths() local h = {} for i, m in ipairs(ns.fight.members) do h[i] = m.hp end return h end
local function gained(from) local g = {} for i, h in ipairs(healths()) do g[i] = h - from[i] end return g end
local function hurt() for i, m in ipairs(ns.fight.members) do ns.fight:Heal(i, m.max) ns.fight:Hurt(i, 1500) end return healths() end
other = ns.fight.tank == 2 and 3 or 2
local function expect(all, on, value) local e = {} for i = 1, 5 do e[i] = all end e[on] = value return e end
hp = hurt()
cast(other, 6, "j")
t.eq({ gained(hp), given.member(other).note }, { { 0, 0, 0, 0, 0 }, "VIGIL" }, "the Vigil itself heals nobody")
cast(other, 7, "k")
t.eq(gained(hp), { 0, 0, 0, 0, 0 }, "an instant heal waits for the game to tell")
real_heal()
real_heal()
t.eq({ gained(hp), given.member(other).note }, { expect(300, other, 700), nil }, "Holy Shock on it heals the group")
hp = hurt()
clock = clock + 5
cast(other, 7, "l")
real_heal("CRITICAL")
t.eq(gained(hp), expect(0, other, 600), "without a Vigil only its target; critical as the real one was")
hp = hurt()
clock = clock + 5
cast(other, 7, "m")
clock = clock + 0.5
ns.OnUpdate(0.01)
t.eq(gained(hp), expect(0, other, 400), "the game told nothing: it lands anyway")
math.random = real
ns.Stop("test")
t.eq({ given, calls }, { nil, 2 }, "told it is over")
events(widget(), "PLAYER_REGEN_ENABLED")
t.eq(calls, 3, "told again when it was locked")
-- /ecpractice roll
looting = false
_G.strtrim = function(x) return x end
SlashCmdList.ECPRACTICE("roll")
ns.OnUpdate(3.1)
for _ = 1, 15 do ns.OnUpdate(0.1) end
local early = looting
for _ = 1, 8 do ns.OnUpdate(0.1) end
t.eq({ ns.Running(), early, looting }, { true, false, true }, "a roll after 2 seconds")
SlashCmdList.ECPRACTICE("boss")
t.eq(ns.fight.nextLoot, 26, "only that once")
t.done()
