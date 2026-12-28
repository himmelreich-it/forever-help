-- Wheel.lua and Core.lua against a stand-in for Easy Controller's wheel, with
-- the quirks that matter: its cache of written attributes, and
-- EasyController_PartyTarget's sixth place added after it.
local t = require("testlib")

local combat, group, now = false, false, 0
local prints, events = {}, nil
local HEAL, HANDS = 19940, 2800

local function widget()
	local w = { attr = {}, hooks = {} }
	function w:GetAttribute(k) return self.attr[k] end
	function w:SetAttribute(k, v) assert(not combat, "locked: " .. k); self.attr[k] = v end
	function w:HookScript(name, fn) self.hooks[name] = fn end
	function w:SetScript(name, fn) if name == "OnEvent" then events = fn end end
	function w:IsShown() return false end
	return setmetatable(w, { __index = function() return function() end end })
end

-- Easy Controller
local W = { frame = widget(), buttons = {}, lists = {}, partyToggles = { a = { ckSpell = HEAL }, b = { ckSpell = HANDS } } }
for i = 1, 8 do W.buttons[i] = widget() end
function W.isParty(wid) return type(wid) == "string" and wid:sub(1, 1) == "p" end
for _, name in ipairs({ "PaintParty", "RangeParty", "TrackParty", "ApplyPage", "PageItems", "Paint" }) do W[name] = function() end end
local UNITS, written = { "player", "party1", "party2", "party3", "party4" }, {}
local function put(k, v)
	if written[k] == v then return end
	written[k] = v
	W.frame:SetAttribute(k, v)
end
function W.StoreParty(self, id)
	local key, list = "ck-p" .. id .. "-1-", {}
	for i, unit in ipairs(UNITS) do
		put(key .. i .. "-t", "spell")
		put(key .. i .. "-u", unit)
		list[i] = { unit = unit }
	end
	put("ck-p" .. id .. "-total", 5)
	self.lists["p" .. id] = { list }
	W.frame:SetAttribute(key .. "6-t", "cmd") -- EasyController_PartyTarget
	list[6] = { unit = "target" }
end
W:StoreParty(HEAL)
W:StoreParty(HANDS)

_G.ControllerKeyboard = { ConsumableWheel = W }
_G.InCombatLockdown = function() return combat end
_G.IsInGroup = function() return group end
_G.UnitIsDeadOrGhost = function() return false end
_G.GetTime = function() return now end
_G.issecretvalue = function() return false end
_G.wipe = function(x) for k in pairs(x) do x[k] = nil end end
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.CreateFrame = widget
_G.SlashCmdList = {}
_G.hooksecurefunc = function(tbl, name, fn)
	local old = tbl[name]
	tbl[name] = function(...) old(...) fn(...) end
end
_G.UnitHealthMax = function() return 2300 end
_G.UnitPowerMax = function() return 2600 end
_G.UnitPower = function() return 2600 end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.UnitName = function() return "You" end
_G.GetSpellCritChance = function() return 0 end
_G.Enum = { PowerType = { Mana = 0 } }
_G.C_Timer = { After = function(_, fn) fn() end }
_G.C_ClassTalents = { GetActiveConfigID = function() end }
_G.C_Spell = {
	GetSpellDescription = function(id)
		return id == HEAL and "Heals a friendly target for 160." or "Heals a friendly target for your maximum health."
	end,
	GetSpellInfo = function() return { name = "x", castTime = 1500 } end,
	GetSpellPowerCost = function() return { { type = 0, cost = 70 } } end,
	RequestLoadSpellData = function() end,
}
local realPrint = print
_G.print = function(s) prints[#prints + 1] = s end

local ns = t.load("EasyController_HealingPractice", "Heals.lua", "Talents.lua", "Fight.lua", "Wheel.lua", "Core.lua")
ns.Loot = { Hide = function() end, Step = function() end, Show = function() end, Focused = function() return false end,
	Waiting = function() return false end }
for _, name in ipairs({ "StartPanel", "SetPanelText", "ShowHeal", "MarkRow", "DrawPanel", "CreateMinimapButton" }) do
	ns[name] = function() end
end
local function fire(...) events(widget(), ...) end
fire("ADDON_LOADED", "EasyController_HealingPractice")

local function copy(x) local c = {} for k, v in pairs(x) do c[k] = v end return c end
local before = copy(W.frame.attr)
local K = "ck-p" .. HEAL .. "-1-"
local function units() local u = {} for i = 1, 5 do u[i] = W.frame.attr[K .. i .. "-u"] end return u end

-- Practising
ns.Start()
t.eq(ns.Running(), true, "started")
t.eq(units(), { "player", "player", "player", "player", "player" }, "every place heals you")
t.eq(W.frame.attr[K .. "6-t"], nil, "the target's place is off")
t.eq(W.frame.attr["ck-p" .. HANDS .. "-total"], 0, "Lay on Hands doesn't open")
W:StoreParty(HEAL) -- the bags changed: Easy Controller fills its wheels again
t.eq({ units()[3], W.frame.attr[K .. "6-t"], #W.lists["p" .. HEAL][1] }, { "player", nil, 5 }, "kept when it fills again")

-- A heal goes to the place used
W.frame.attr.wheel = "p" .. HEAL
ns.OnUpdate(3.1)
ns.fight:Hurt(3, 1000)
local function cast(place, guid, ending)
	W.buttons[place].hooks.PreClick()
	fire("UNIT_SPELLCAST_SENT", "player", "You", guid, HEAL)
	fire("UNIT_SPELLCAST_START", "player", guid, HEAL)
	fire("UNIT_SPELLCAST_STOP", "player", guid, HEAL)
	fire("UNIT_COMBAT", "player", "HEAL", "", 1, 2)
	fire(ending, "player", guid, HEAL)
end
local hp = ns.fight.members[3].hp
cast(3, "g1", "UNIT_SPELLCAST_SUCCEEDED")
t.eq({ ns.fight.members[3].hp - hp, ns.fight.stats.casts, ns.fight.stats.mana }, { 160, 1, 70 }, "healed the third place")
cast(3, "g2", "UNIT_SPELLCAST_INTERRUPTED")
t.eq(ns.fight.members[3].hp - hp, 160, "an interrupted cast heals nobody")
fire("UNIT_SPELLCAST_SENT", "player", "You", "g3", HEAL)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g3", HEAL)
t.eq(ns.fight.members[3].hp - hp, 160, "a heal from the bar isn't the wheel's")
-- Two in a row: the second sent before the first lands
W.buttons[3].hooks.PreClick()
fire("UNIT_SPELLCAST_SENT", "player", "You", "g4", HEAL)
W.buttons[1].hooks.PreClick()
fire("UNIT_SPELLCAST_SENT", "player", "You", "g5", HEAL)
fire("UNIT_COMBAT", "player", "HEAL", "", 1, 2)
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g4", HEAL)
t.eq(ns.fight.members[3].hp - hp, 320, "each cast keeps its own place")
W.frame.attr.wheel = nil

-- Given back, exactly
fire("PLAYER_REGEN_DISABLED")
combat = true
t.eq({ ns.Running(), W.frame.attr }, { false, before }, "a real fight: the wheel is as it was")
t.eq(#W.lists["p" .. HEAL][1], 6, "its members too")
ns.Start()
t.eq(ns.Running(), false, "not in combat")
combat = false
group = true
ns.Start()
t.eq(ns.Running(), false, "not in a group")
group = false

-- Stopped with the wheel locked: given back when combat ends
ns.Start()
combat = true
ns.Stop("test")
t.eq(units()[2], "player", "locked: not yet")
combat = false
fire("PLAYER_REGEN_ENABLED")
t.eq(W.frame.attr, before, "given back after combat")
t.eq(W.lists["p" .. HEAL][1][2].unit, "party1", "its members too, after combat")

-- To the end
ns.Start()
ns.OnUpdate(3.1)
for _ = 1, 3000 do ns.OnUpdate(0.1) end
t.eq({ ns.Running(), ns.fight.result.won, W.frame.attr }, { false, false, before }, "a wipe ends it and gives the wheel back")

_G.print = realPrint
t.done()
