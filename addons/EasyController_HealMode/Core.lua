-- EasyController_HealMode: a healing mode for the controller. One button turns
-- it on: the D-pad (L1 / LB: you) then chooses who, who stays chosen, and the face
-- buttons, alone or with L2 / LT or R2 / RT held, cast twelve heals of yours on them. The
-- party's health and the heals are drawn together in the middle of the
-- screen. The same button turns it off, and every button is as it was.
--
-- Turn it on with "/click EasyController_HealModeToggle" in a macro
-- (/echeal macro makes one), put on a button in Easy Controller.
-- Party of five; raids not yet. Relies on Easy Controller 1.31.x internals:
-- if an update breaks it, the check below turns this addon off.
local ADDON, ns = ...

local function say(text) print("|cff33ff99Healing Mode|r: " .. text) end

local CK = _G.ControllerKeyboard
local W, M = CK and CK.ConsumableWheel, CK and CK.Mapping
if not (W and M and W.PlaceHolds and W.OutOfRange and M.Apply and M.CoreActive and M.GameWindow and CK.SetGlyph) then
	say("Easy Controller changed; healing mode is off. Tell Claude.")
	return
end
ns.CK = CK

local MACRO = "HealMode"
local db
local ready, waiting = false, false
local ids = {} -- slot index -> spell ID now cast

-- db.log: the last presses and what the game answered, read after a /reload
local LOG_MAX = 150
local function log(...)
	local parts = { ("%.2f"):format(GetTime()) }
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if issecretvalue(v) then parts[#parts + 1] = "<secret>" elseif v then parts[#parts + 1] = tostring(v) end
	end
	db.log[#db.log + 1] = table.concat(parts, " | ")
	if #db.log > LOG_MAX then table.remove(db.log, 1) end
end

ns.Log = log

local function slotIndex(id)
	for i, slot in ipairs(ns.SLOTS) do if slot.id == id then return i end end
end

-- The class's defaults, by name, once the game knows the names
local function fillDefaults()
	if db.spells then return end
	local _, class = UnitClass("player")
	local list = {}
	for slot, id in pairs(ns.DEFAULTS[class] or {}) do
		local name = C_Spell.GetSpellName(id)
		if not name then return end
		list[slot] = name
	end
	db.spells = list
end

-- Your spells onto the buttons and the display; in a fight, after it
local function apply()
	if not ready then return end
	if InCombatLockdown() then
		waiting = true
		return
	end
	waiting = false
	fillDefaults()
	local cast, shown = {}, {}
	wipe(ids)
	for i, slot in ipairs(ns.SLOTS) do
		-- (nil: a spell you don't know yet, a macro that is gone; its button stays empty)
		local is = ns.Resolve(db.spells and db.spells[slot.id])
		shown[i] = is
		if is then cast[i], ids[i] = is.spell or { macro = is.macro, command = is.command }, is.id end
	end
	ns.Secure.Apply(cast)
	ns.View.SetSpells(shown)
	ns.View.Refresh()
end

-- What is on button i now (Catalog.lua), or nil
function ns.Content(i) return ns.Resolve(db.spells and db.spells[ns.SLOTS[i].id]) end

-- spell: see Catalog.lua; false: nothing
function ns.SetSpell(i, spell)
	if InCombatLockdown() then return say("not in combat.") end
	if ns.practice then return say("stop the practice first.") end
	if not db.spells then db.spells = {} end
	db.spells[ns.SLOTS[i].id] = spell or nil
	apply()
end

-- A spell or macro dragged onto a button. False: nothing on the cursor
function ns.Drop(i)
	local kind, index, _, id = GetCursorInfo()
	local macro = kind == "macro" and GetMacroInfo(index)
	if macro then id = "macro:" .. macro elseif kind ~= "spell" then id = nil end
	if not id then return false end
	ClearCursor()
	ns.SetSpell(i, id)
	return true
end

---------------------------------------------------------------------------
-- For EasyController_HealingPractice
---------------------------------------------------------------------------
EasyController_HealModeAPI = {}

function EasyController_HealModeAPI.On() return ns.Secure.On() end

-- The spell IDs on the buttons
function EasyController_HealModeAPI.Spells()
	local list = {}
	for _, id in pairs(ids) do list[#list + 1] = id end
	return list
end

-- practice, or nil when it is over:
--   isHeal(id): cast for real; its healing goes to the member of used(i)
--   member(i): { name, class, role, hp, max, dead, note, oath, blessing }, the last two icons
--   can(id): pretended for now, such as Lay on Hands
--   window(): true while its loot window has the buttons; alert(): a line to show, or nil
--   pretend(i, id): a press of one that isn't cast; returns a line to show
-- False when the game has the buttons locked: call it again after the fight.
function ns.Grey()
	local dead = {}
	for i = 1, #ns.SLOTS do
		dead[i] = ns.Secure.Blocked(i) and not (ids[i] and ns.practice.can(ids[i]))
	end
	ns.View.Grey(dead)
end

function EasyController_HealModeAPI.Practice(practice)
	if not ready then return true end
	local allowed
	if practice then
		allowed = {}
		for i, id in pairs(ids) do allowed[i] = practice.isHeal(id) or nil end
	end
	ns.practice = practice
	local done = ns.Secure.Practice(allowed)
	ns.Grey()
	ns.View.Refresh()
	return done
end

-- Out of mana: the game hides how much you have, but not its "Not enough mana"
-- when a spell fails for it. Told at most once in TELL_QUIET seconds
local TELL, TELL_QUIET = "Out of mana!", 30
local toldAt

local function outOfMana()
	ns.View.Note("|cff66aaffOut of mana!|r")
	if db.tell == "off" or ns.practice or toldAt and GetTime() - toldAt < TELL_QUIET then return end
	-- (as far as known an addon may use /s by itself in a dungeon only; elsewhere the party gets it)
	local channel
	if db.tell == "say" and IsInInstance() then channel = "SAY"
	elseif IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then channel = "INSTANCE_CHAT"
	elseif IsInGroup() then channel = "PARTY" end
	if not channel then return end
	-- (at times, such as in a boss fight, the game keeps addons out of the chat)
	local locked = C_ChatInfo.InChatMessagingLockdown()
	if issecretvalue(locked) or locked then return log("out of mana", channel, "chat locked") end
	toldAt = GetTime()
	log("out of mana", channel, pcall(C_ChatInfo.SendChatMessage, TELL, channel))
end

local function pressed(i, how)
	ns.View.Press(i)
	local member, blocked = ns.Secure.Selected(), ns.Secure.Blocked(i)
	log("press", ns.SLOTS[i].id, ids[i], "on", ns.MEMBERS[member].unit, ns.practice and "practice", blocked and "blocked",
		how ~= "" and how)
	if blocked then
		ns.View.Note(ids[i] and ns.practice.pretend(member, ids[i]) or "Macros don't run in practice")
		ns.Grey()
	elseif ns.practice then
		ns.practice.used(member)
	end
end

---------------------------------------------------------------------------
-- Events and commands
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, event, arg, ...)
	if event == "ADDON_LOADED" then
		if arg ~= ADDON then return end
		self:UnregisterEvent("ADDON_LOADED")
		EasyController_HealModeDB = EasyController_HealModeDB or {}
		db = EasyController_HealModeDB
		db.point = nil -- (0.1)
		db.log = {}
		for key, value in pairs(ns.HOME) do
			if db[key] == nil then db[key] = value end
		end
		if db.roles == nil then db.roles = true end
		if db.mana == nil then db.mana = true end
		if db.buffs == nil then db.buffs = true end
		if db.hideBar == nil then db.hideBar = true end
		db.tell = db.tell or "off"
		for _, e in ipairs({ "PLAYER_LOGIN", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE",
			"SPELL_UPDATE_COOLDOWN", "CVAR_UPDATE", "UPDATE_MACROS",
			"PLAYER_REGEN_DISABLED" }) do
			self:RegisterEvent(e)
		end
		self:RegisterEvent("UI_ERROR_MESSAGE")
		for _, e in ipairs({ "SENT", "SUCCEEDED", "FAILED", "INTERRUPTED" }) do
			self:RegisterUnitEvent("UNIT_SPELLCAST_" .. e, "player")
		end
	elseif event == "PLAYER_LOGIN" then
		-- (Easy Controller's settings, for the icons, are there by now)
		local wasOn = false
		ns.Secure.Build(function()
			local on = ns.Secure.On()
			if on ~= wasOn then
				wasOn = on
				log(on and "on" or "off", on and ns.Secure.Describe(), InCombatLockdown() and "in combat")
			end
			ns.View.Refresh()
		end, pressed)
		ns.View.Build(db)
		ns.Settings.Build(db)
		ready = true
		apply()
	elseif not ready then
		return
	elseif event == "SPELLS_CHANGED" or event == "UPDATE_MACROS" then
		apply()
	elseif event == "PLAYER_REGEN_DISABLED" then
		if ns.Settings.IsShown() then ns.Settings.Show(false) end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if waiting then apply() end
	elseif event == "CVAR_UPDATE" then
		if type(arg) == "string" and arg:lower():find("gamepademulate", 1, true) then apply() end
	elseif event == "GROUP_ROSTER_UPDATE" then
		ns.View.Refresh()
	elseif event == "UI_ERROR_MESSAGE" or event:find("^UNIT_SPELLCAST") then
		if not ns.Secure.On() then return end
		log(event, ...)
		if event == "UNIT_SPELLCAST_SUCCEEDED" then
			local _, id = ...
			C_Timer.After(0.5, function()
				if not issecretvalue(id) then log("timer", id, ns.View.CooldownState(id)) end
			end)
		end
		if event == "UI_ERROR_MESSAGE" and not issecretvalue(arg) and arg == LE_GAME_ERR_OUT_OF_MANA then outOfMana() end
	elseif ns.Secure.On() then
		ns.View.Cooldowns()
	end
end)

function ns.MakeMacro()
	if InCombatLockdown() then return say("not in combat.") end
	local body = "/click EasyController_HealModeToggle"
	local first = C_Spell.GetSpellInfo(ids[1] or ids[2] or 19750)
	local icon = first and first.iconID or 134400
	if GetMacroIndexByName(MACRO) > 0 then
		EditMacro(MACRO, MACRO, icon, body)
	else
		local _, own = GetNumMacros()
		if own >= Constants.MacroConsts.MAX_CHARACTER_MACROS then return say("your character's macros are full: delete one first.") end
		CreateMacro(MACRO, icon, body, true)
	end
	say("macro \"" .. MACRO .. "\" ready: put it on a button in /ec config, Gamepad, the Macros list.")
end

SLASH_ECHEAL1 = "/echeal"
SlashCmdList.ECHEAL = function(msg)
	if not ready then return end
	local command, rest = strtrim(msg or ""):match("^(%S*)%s*(.*)$")
	command = command:lower()
	if command == "" or command == "setup" then
		if InCombatLockdown() then return say("not in combat.") end
		if ns.practice then return say("stop the practice first.") end
		ns.Settings.Show(not ns.Settings.IsShown())
	elseif command == "macro" then
		ns.MakeMacro()
	elseif command == "scale" and tonumber(rest) then
		ns.View.SetPlace(db.x, db.y, tonumber(rest))
	elseif command == "set" or command == "clear" then
		local slot, spell = ns.ParseSlot(rest)
		if not slot or (command == "set" and not spell) then
			return say("/echeal set l2+circle Holy Light   (triangle, circle, cross, square; l2+ or r2+ in front)")
		end
		if command == "set" and not ns.Resolve(spell) then return say("no spell or macro called " .. spell .. ".") end
		ns.SetSpell(slotIndex(slot), command == "set" and spell or false)
	else
		say("/echeal (the settings) | macro | set <button> <spell> | clear <button> | scale 0.5-2")
	end
end
