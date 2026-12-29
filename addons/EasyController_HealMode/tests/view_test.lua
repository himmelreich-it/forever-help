-- The whole addon loaded and drawn against stand-ins: what shows for the
-- party, for a practice, and for the spells.
local t = require("testlib")
local events, all = nil, {}
local looting, window = false, false
local faded = {} -- frame -> drawn see-through now
local META = { __index = function(_, k) if k:match("^%u") then return function() end end end }
local function widget(kind)
	local w = { kind = kind, attr = {}, scripts = {}, shown = true, texts = {} }
	function w:SetScript(n, fn) self.scripts[n] = fn; if n == "OnEvent" then events = fn end end
	function w:GetAttribute(k) return self.attr[k] end
	function w:SetAttribute(k, v) self.attr[k] = v end
	function w:HookScript(n, fn) self.hooks = self.hooks or {} self.hooks[n] = fn end
	function w:SetText(s) self.text = s end
	function w:SetFormattedText(f, ...) self.text = f:format(...) end
	function w:SetShown(s) self.shown = s end
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:IsShown() return self.shown end
	function w:SetValue(v) self.value = v end
	function w:GetWidth() return 1228 end
	function w:GetHeight() return 768 end
	function w:SetAtlas(a) self.atlas = a end
	function w:CreateAnimationGroup()
		local target
		return { CreateAnimation = function()
				local a = widget("Alpha")
				function a:SetTarget(region) target = region end
				return a
			end, SetLooping = function() end, IsPlaying = function() return faded[target] or false end,
			Play = function() faded[target] = true end, Stop = function() faded[target] = nil end }
	end
	function w:GetChecked() return self.checked end
	function w:SetChecked(v) self.checked = v end
	function w:SetTexture(x) self.texture = x end
	function w:SetUnit(u) self.unit = u end
	function w:UpdateAllAuras() self.read = (self.read or 0) + 1 end
	function w:AddAuraSlot(key, filter, options)
		self.slots = self.slots or {}
		self.slots[key] = { filter = filter, ids = options.candidateFilters.includeSpellIDs, button = widget("AuraButton") }
		options.initializeFrame(self.slots[key].button)
	end
	-- (as in the game: nothing moves into an aura button, its parts are born there)
	function w:SetParent(p) assert(p.kind ~= "AuraButton", "Reparenting disallowed") self.parent = p end
	function w:SetDurationCooldown(c) assert(c.parent == self, "must be a descendant of owner") self.swirl = c end
	function w:GetFrameLevel() return 1 end
	function w:CreateTexture() return widget("Texture") end
	function w:CreateMaskTexture() return widget("Mask") end
	function w:CreateFontString() local s = widget("FontString") self.texts[#self.texts + 1] = s return s end
	all[#all + 1] = w
	return setmetatable(w, META)
end
_G.CreateFrame = function(kind, _, parent, template)
	local w = widget(kind)
	w.parent = parent
	-- (as in the game: this template's own anchors can't be mixed with ours)
	if template == "CooldownFrameTemplate" then
		local anchored = true
		function w:ClearAllPoints() anchored = false end
		function w:SetAllPoints() anchored = false end
		function w:SetPoint() assert(not anchored, "SetPoint would result in anchor family connection") end
	end
	return w
end
_G.AuraContainerSortMethod = { Expiration = 4 }
_G.UIParent = widget()
_G.SlashCmdList = {}
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.wipe = function(x) for k in pairs(x) do x[k] = nil end end
_G.hooksecurefunc = function() end
local no, yes = function() return false end, function() return true end
_G.InCombatLockdown, _G.UnitIsDeadOrGhost, _G.UnitIsConnected = no, no, yes
_G.IsShiftKeyDown, _G.IsControlKeyDown, _G.IsAltKeyDown = no, no, no
_G.UnitExists = function(u) return u == "player" or u == "party1" end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.UnitName = function(u) return "Name-" .. u end
local maxMana = 2789
_G.UnitPower, _G.UnitPowerMax = function() return 1400 end, function() return maxMana end
_G.UnitPowerPercent = function(_, _, _, curve) return _G.UnitHealthPercent(nil, nil, curve) end
local sent, inGroup, inDungeon, locked = {}, true, false, false
_G.LE_GAME_ERR_OUT_OF_MANA, _G.LE_PARTY_CATEGORY_INSTANCE = 5, 2
_G.IsInGroup = function(kind) return kind == nil and inGroup end
_G.IsInInstance = function() return inDungeon end
_G.C_ChatInfo = { InChatMessagingLockdown = function() return locked end,
	SendChatMessage = function(_, channel) sent[#sent + 1] = channel end }
_G.UnitHealthPercent = function(_, _, curve) return curve.color and { GetRGB = function() return 1, 1, 1 end } or 0.5 * curve.top end
_G.issecretvalue = no
_G.C_GamePad = { ButtonBindingToIndex = function() return 8 end,
	GetDeviceMappedState = function() return { buttons = {} } end }
_G.GetTime = function() return 0 end
_G.RAID_CLASS_COLORS = { PALADIN = { r = 1, g = 0.5, b = 0.7 }, MAGE = { r = 0, g = 1, b = 1 } }
_G.CreateColor = function() return {} end
_G.Enum = { PowerType = { Mana = 0 }, LuaCurveType = { Linear = 1 }, LFGRole = { Tank = 0, Healer = 1, Damage = 2 } }
_G.UnitGroupRolesAssignedEnum = function(u) return u == "party1" and 0 or 2 end
_G.PartyFrame, _G.GamepadMainActionBarFrame, _G.GamepadPersistentInputLegend = {}, {}, {}
_G.GamepadGroupLootRollFrame = { IsShown = function() return looting end }
_G.C_CurveUtil = {
	CreateCurve = function() return { SetType = function() end, AddPoint = function(self, _, y) self.top = y end } end,
	CreateColorCurve = function() return { color = true, SetType = function() end, AddPoint = function() end } end,
}
local NAMES = { [19750] = "Flash of Light", [635] = "Holy Light" }
_G.C_Spell = {
	GetSpellName = function(id) return NAMES[id] or "Unlearned " .. id end,
	GetSpellInfo = function(s)
		if s == "Flash of Light" or s == 19940 then return { spellID = 19940, name = "Flash of Light", iconID = 1 } end
		if s == "Holy Light(Rank 3)" or s == 647 then return { spellID = 647, name = "Holy Light", iconID = 2 } end
	end,
	GetSpellSubtext = function() return "Rank 3" end,
	GetSpellCooldownDuration = function() end,
}
_G.C_Spell.IsSpellHelpful = function(id) return id ~= 99 end
_G.RegisterStateDriver = no
local pad = {}
_G.ClearOverrideBindings = function() pad = {} end
_G.SetOverrideBindingClick = function(_, _, k, to, action) pad[k] = { to, action } end
_G.Enum.SpellBookSpellBank = { Player = 0 }
_G.Enum.SpellBookItemType = { Spell = 1 }
local BOOK = { { spellID = 647, itemType = 1, name = "Holy Light", iconID = 2 }, { spellID = 19940, itemType = 1, name = "Flash of Light", iconID = 1 },
	{ spellID = 99, itemType = 1, name = "Judgement", iconID = 3 }, { spellID = 5, itemType = 1, name = "Passive", isPassive = true } }
_G.C_SpellBook = { GetNumSpellBookSkillLines = function() return 1 end,
	GetSpellBookSkillLineInfo = function() return { name = "Holy", itemIndexOffset = 0, numSpellBookItems = #BOOK } end,
	GetSpellBookItemInfo = function(i) return BOOK[i] end }
_G.GetMacroInfo = function(m) if m == 121 or m == "Clean" then return "Clean", 7, "/cast [@mouseover] Purify" end end
_G.GetNumBindings = function() return 3 end
_G.GetBinding = function(i) return (unpack or table.unpack)(({ { "HEADER_X" }, { "JUMP", "BINDING_HEADER_MOVEMENT" }, { "CLICK Foo:Left", "Other" } })[i]) end
_G.GetBindingName = function() return "Jump" end
_G.BINDING_HEADER_MOVEMENT = "Movement Keys"
_G.Constants = { MacroConsts = { MAX_CHARACTER_MACROS = 30, MAX_ACCOUNT_MACROS = 120 } }
_G.GetNumMacros = function() return 0, 1 end
_G.C_CVar = { GetCVar = function(n) return n == "GamePadEmulateShift" and "PADLTRIGGER" or "" end }
_G.GetBindingAction = function() return "" end
_G.SecureHandlerSetFrameRef, _G.SecureHandlerWrapScript, _G.SecureHandlerExecute = no, no, no
_G.ControllerKeyboard = {
	ConsumableWheel = { PlaceHolds = no, OutOfRange = no },
	Mapping = { Apply = no, CoreActive = yes, GameWindow = function() return window end },
	SetGlyph = function() end,
	Paddles = { frame = {} },
	Toggle = {}, -- (its view: made when first needed)
}
local ns = t.load("EasyController_HealMode", "Logic.lua", "Snippets.lua", "Secure.lua", "Catalog.lua", "GroupWindow.lua", "Buffs.lua", "View.lua", "Settings.lua", "Core.lua")
events(widget(), "ADDON_LOADED", "EasyController_HealMode")
events(widget(), "PLAYER_LOGIN")

local function texts()
	local found = {}
	for _, w in ipairs(all) do if w.kind == "FontString" and w.text and w.text ~= "" then found[#found + 1] = w.text end end
	return found
end
t.eq(texts(), { "Flash of Light" }, "off: known default spells labelled")
SlashCmdList.ECHEAL("set l2+circle Holy Light(Rank 3)")
t.eq(EasyController_HealModeDB.spells.LB, "Holy Light(Rank 3)", "set")
ns.View.Paint()
t.eq(texts(), { "Name-player", "50%", "Name-party1", "50%", "Flash of Light", "Holy Light 3", "1400   50%" }, "party, health and spells shown")
-- Sized with the wheel, moved by dragging
local place, frame = EasyController_HealModeDB, nil
for _, w in ipairs(all) do if w.scripts.OnMouseWheel then frame = w end end
frame.scripts.OnMouseWheel(frame, 1)
t.eq({ place.x, place.y, place.scale }, { 0, -170, 1.05 }, "wheel up: bigger, same place")
SlashCmdList.ECHEAL("scale 0.5")
function UIParent:GetCenter() return 614, 384 end
function frame:GetCenter() return 1428, 968 end
frame.scripts.OnDragStop(frame)
t.eq({ place.x, place.y, place.scale }, { 100, 100, 0.5 }, "dropped where it was dragged")
local made
_G.GetMacroIndexByName = function() return 0 end
_G.GetNumMacros = function() return 18, 10 end
_G.CreateMacro = function(...) made = { ... } end
SlashCmdList.ECHEAL("macro")
t.eq(made, { "HealMode", 1, "/click EasyController_HealModeToggle", true }, "macro made")
local pippa = { name = "Pippa", class = "MAGE", hp = 25, max = 100 }
local used
EasyController_HealModeAPI.Practice({ isHeal = yes, member = function() return pippa end, used = function(i) used = i end, can = no, pretend = no, window = no, alert = no })
ns.View.Paint()
t.eq(texts()[9], "Pippa", "pretend members shown")
ns.View.Press(2)
EasyController_HealModeAPI.Practice(nil)
EasyController_HealModeAPI.Practice({ isHeal = function(id) return id == 19940 end, member = function() return pippa end,
	used = function(i) used = i end, can = yes, window = no, alert = no, pretend = function(i, id) return "pretend " .. i .. " " .. id end })
local presses = {}
for _, w in ipairs(all) do if rawget(w, "Pressed") then for i = 1, 8 do presses[i] = function() w:Pressed(i, i > 4 and "held" or "") end end end end
presses[6]()
t.eq(texts()[1], "pretend 1 647", "one not cast is pretended")
t.eq(used, nil, "and is not a heal")
presses[1]()
t.eq(used, 1, "a heal is, on the chosen one")
t.eq(EasyController_HealModeDB.log[1]:find("press | LB | 647 | on | player | practice | blocked", 1, true) ~= nil, true, "logged")
used = nil
frame.noteUntil = -1
EasyController_HealModeAPI.Practice(nil)
ns.View.Paint()
t.eq(texts()[1], "Name-player", "the real ones again")
-- A saved place is left as it is at login, whatever the screen's size then
EasyController_HealModeDB = { x = -26, y = 390, scale = 0.8, point = { "TOP" } }
events = nil
ns = t.load("EasyController_HealMode", "Logic.lua", "Snippets.lua", "Secure.lua", "Catalog.lua", "GroupWindow.lua", "Buffs.lua", "View.lua", "Settings.lua", "Core.lua")
events(widget(), "ADDON_LOADED", "EasyController_HealMode")
events(widget(), "PLAYER_LOGIN")
place = EasyController_HealModeDB
t.eq({ place.x, place.y, place.scale }, { -26, 390, 0.8 }, "the saved place kept")

-- Options: the group window, roles, and what a loot roll shows
SlashCmdList.ECHEAL("")
t.eq({ ns.Settings.IsShown(), place.roles, place.hideGroup }, { true, true }, "settings open")
t.eq(ns.List(1), { { header = "For the party" }, { value = 647, name = "Holy Light", icon = 2, note = "Rank 3" },
	{ value = "Flash of Light", name = "Flash of Light", icon = 1, note = "Rank 3" }, { header = "Your other spells" },
	{ value = 99, name = "Judgement", icon = 3, note = "Rank 3" } }, "spells: the party's first, the best rank by name")
t.eq(ns.List(2)[2], { value = "macro:Clean", name = "Clean", icon = 7, note = "on the chosen member" }, "macros")
t.eq(ns.List(3), { { header = "Movement Keys" }, { value = "cmd:JUMP", name = "Jump", icon = 134400 } }, "game actions")
-- With the pad alone: a button, a list, a pick
local function key(k) ns.Settings.Pad(pad[k][2]) end
key("PAD1")
key("PADDDOWN")
key("PAD1")
t.eq(place.spells.Y, 99, "a spell picked with the pad: the one after what was on it")
key("PADDDOWN")
key("PADRSHOULDER")
key("PAD1")
key("PAD1")
local got = 0
for _, v in pairs(place.spells) do if v == "macro:Clean" then got = got + 1 end end
t.eq(got, 1, "then a macro")
key("PADRSHOULDER")
key("PAD1")
key("PAD1")
local n = 0
for _, v in pairs(place.spells) do if v == "cmd:JUMP" then n = n + 1 end end
t.eq(n, 1, "then a game action")
key("PAD3")
n = 0
for _, v in pairs(place.spells) do if v == "cmd:JUMP" then n = n + 1 end end
t.eq(n, 0, "emptied")
ns.Settings.Place(true)
t.eq(ns.Settings.IsShown(), true, "placing")
key("PAD2")
key("PAD2")
t.eq({ ns.Settings.IsShown(), next(pad) }, { false }, "closed: the pad given back")
SlashCmdList.ECHEAL("")
place.hideGroup = true
ns.Secure.On = yes
ns.View.Refresh()
t.eq(faded[PartyFrame], true, "the group window out of sight")
local CK = ControllerKeyboard
t.eq({ faded[GamepadMainActionBarFrame], faded[GamepadPersistentInputLegend], faded[CK.Paddles.frame] }, { true, true, true },
	"the controller's bar too, without asking")
local halo = { back = {}, front = {} }
CK.Toggle.view = { halos = { halo } }
ns.View.Refresh()
t.eq({ faded[CK.Toggle.view], faded[halo.back], faded[halo.front] }, { true, true, true }, "and Easy Controller's part with its glow, once it is there")
place.hideBar = false
ns.View.Refresh()
t.eq({ faded[GamepadMainActionBarFrame], faded[CK.Toggle.view], faded[PartyFrame] }, { nil, nil, true }, "off in the settings: the bar only")
place.hideBar = true
ns.View.Refresh()
events(widget(), "PLAYER_REGEN_DISABLED")
t.eq(ns.Settings.IsShown(), false, "a fight closes the settings")
looting = true
ns.View.Paint()
local function shows(what) for _, s in ipairs(texts()) do if s:find(what, 1, true) then return true end end return false end
t.eq(shows("Loot roll waiting"), true, "a roll is announced")
window = true
ns.View.Paint()
t.eq(shows("A window has your buttons"), true, "and said when it has the buttons")
-- Cooldowns: drawn when the display opens, and logged after a cast
local cooling, after = {}, nil
_G.C_Spell.GetSpellCooldownDuration = function(id) cooling[id] = true return {} end
_G.C_Timer = { After = function(_, fn) after = fn end }
place.spells = { A = "Flash of Light" }
events(widget(), "SPELLS_CHANGED")
cooling = {}
ns.View.Refresh()
t.eq(cooling, { [19940] = true }, "a running cooldown shows when it opens")
for _, w in ipairs(all) do
	if w.kind == "Cooldown" then w.GetCountdownFontString = function() return { IsShown = yes, GetText = function() return "9" end } end end
end
events(widget(), "UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 19940)
after()
t.eq(place.log[#place.log]:find("timer | 19940 | swirl | number | 9", 1, true) ~= nil, true, "logged")
-- Out of mana: told once in a while, to whom you chose
local clock = 100
_G.GetTime = function() return clock end
local function dry(tell) clock = clock + 31 place.tell = tell events(widget(), "UI_ERROR_MESSAGE", 5, "Not enough mana") end
t.eq(place.tell, "off", "nobody unless you say so")
dry("off")
dry("party")
events(widget(), "UI_ERROR_MESSAGE", 5, "Not enough mana")
clock = clock + 31
events(widget(), "UI_ERROR_MESSAGE", 6, "Interrupted")
dry("say")
inDungeon = true
dry("say")
locked = true
dry("party")
locked, inGroup = false, false
dry("party")
t.eq(sent, { "PARTY", "PARTY", "SAY" }, "party once; say in a dungeon only; not when locked, not alone")
t.eq(shows("1400   50%"), true, "the mana bar")
local function bars()
	local n = 0
	for _, w in ipairs(all) do if type(rawget(w, "text")) == "table" and w.shown then n = n + 1 end end
	return n
end
local before = bars()
maxMana = 0
ns.View.Paint()
t.eq(before - bars(), 1, "no bar for who has no mana")
ns.Secure.On = no
ns.View.Refresh()
t.eq(next(faded), nil, "everything back again")

-- Your blessing and Oath of Light: the game's icons on every tile, plain ones in practice
local boxes = {}
for _, w in ipairs(all) do if w.kind == "AuraContainer" then boxes[#boxes + 1] = w end end
boxes = { select(#boxes - 4, (unpack or table.unpack)(boxes)) } -- (of the addon loaded last)
local units = {}
for i, b in ipairs(boxes) do units[i] = b.unit end
t.eq(units, { "player", "party1", "party2", "party3", "party4" }, "one for each, you too")
local slot = boxes[1].slots
t.eq({ slot.oath.filter, slot.oath.ids[1328548], slot.blessing.ids[1044], slot.blessing.ids[1328548] },
	{ "HELPFUL|PLAYER", true, true }, "yours only, each in its own place")
t.eq({ slot.oath.button.swirl ~= nil, slot.blessing.button.swirl ~= nil }, { true, true }, "with the time left")
ns.Secure.On = yes
local reads = boxes[2].read
ns.View.Refresh()
t.eq({ boxes[2].shown, boxes[2].read - reads }, { true, 1 }, "read again when the group changes")
place.buffs = false
ns.View.Refresh()
t.eq(boxes[2].shown, false, "off in the settings")
place.buffs = true
pippa.oath, pippa.blessing = 77, 78
EasyController_HealModeAPI.Practice({ isHeal = yes, member = function() return pippa end, used = no, can = no, pretend = no, window = no, alert = no })
ns.View.Paint()
local function pictures()
	local n = 0
	for _, w in ipairs(all) do if w.kind == "Texture" and w.shown and (w.texture == 77 or w.texture == 78) then n = n + 1 end end
	return n
end
t.eq({ boxes[2].shown, pictures() }, { false, 10 }, "practice: its own, not the real party's")
EasyController_HealModeAPI.Practice(nil)
ns.View.Paint()
t.eq({ boxes[2].shown, pictures() }, { true, 0 }, "and the real ones again")
for _, line in ipairs(place.log) do assert(not line:find("buff icons", 1, true), line) end

local tank
for _, w in ipairs(all) do if w.atlas == "roleicon-tiny-tank" then tank = w end end
t.eq(tank ~= nil, true, "the tank's icon")
t.done()
