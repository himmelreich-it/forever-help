-- The buttons that heal, pick and switch the mode on and off.
--
-- * Everything pressed in a fight runs in the game's secure code
--   (Snippets.lua); spells and keys are set up here, out of combat.
-- * Each heal has its unit written on it ("party2"), so it goes to the member
--   shown as chosen, never to a mouseover or your target.
-- * Easy Controller puts its own keys back when another takes them, but leaves
--   those it needs elsewhere (W.PlaceHolds): ours are added to that answer
--   while the mode is on. Whenever it sets all its keys again, ours go back
--   over them.
-- * A game window closing (or L1 + R1 let go) gives the pad's buttons back to
--   the game. Check() takes ours again, out of combat only: in a fight, off
--   and on again does it.
local _, ns = ...

local Secure = {}
ns.Secure = Secure

local NAME = "EasyController_HealMode"
local header, pick, toggle
local heals = {} -- the four face buttons, each with its spells: alone (1), with L2 (2), with R2 (3)
local keys = {} -- key -> true: those of the mode
local commands = {} -- game action -> true: those on the buttons
local states -- what the state driver looks at

local function button(name, template, clicks)
	local b = CreateFrame("Button", name, nil, template)
	b:SetParent(UIParent)
	b:SetSize(1, 1)
	b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -40, 40)
	b:RegisterForClicks(clicks)
	return b
end

function Secure.On() return header and header:GetAttribute("on") and true or false end
function Secure.Selected() return header and header:GetAttribute("sel") or 1 end
function Secure.Blocked(i) return heals[(i - 1) % 4 + 1]:GetAttribute("blocked" .. i) and true or false end

local TRIGGERS = { [2] = "PADLTRIGGER", [3] = "PADRTRIGGER" } -- by layer

-- What each trigger adds to a key: the game's own gamepad setting
local function prefixes()
	local list = {}
	for layer, trigger in pairs(TRIGGERS) do
		for _, mod in ipairs({ "Shift", "Ctrl", "Alt" }) do
			if C_CVar.GetCVar("GamePadEmulate" .. mod) == trigger then list[layer] = mod:upper() .. "-" end
		end
	end
	return list
end

-- The layer a press would cast from now: 1 alone, 2 with L2, 3 with R2 (as
-- Snippets.HEAL finds it)
local DOWN = { ["SHIFT-"] = IsShiftKeyDown, ["CTRL-"] = IsControlKeyDown, ["ALT-"] = IsAltKeyDown }
function Secure.Layer()
	local state = C_GamePad.GetDeviceMappedState()
	for layer = 2, 3 do
		local index, down = header:GetAttribute("index" .. layer), DOWN[header:GetAttribute("mod" .. layer) or ""]
		if (state and index and state.buttons[index]) or (down and down()) then return layer end
	end
	return 1
end

-- A window of ours has the buttons: the settings, or the practice's loot roll
local function ours()
	return ns.Settings and ns.Settings.IsShown() or (ns.practice and ns.practice.window()) or false
end

function Secure.Build(onRefresh, onPress)
	header = CreateFrame("Frame", NAME .. "Header", nil, "SecureHandlerStateTemplate")
	header:SetParent(UIParent)
	header:SetAttribute("_onstate-healmode", ns.Snippets.LAYER)
	header.Refresh = onRefresh
	header.Pressed = function(_, i, how) onPress(i, how) end
	for i, member in ipairs(ns.MEMBERS) do header:SetAttribute("unit" .. i, member.unit) end

	for i = 1, 4 do
		local b = button(NAME .. i, "SecureActionButtonTemplate", "AnyDown")
		b:SetAttribute("useOnKeyDown", true)
		b:SetAttribute("face", i)
		SecureHandlerSetFrameRef(header, "heal" .. i, b)
		SecureHandlerWrapScript(b, "OnClick", header, ns.Snippets.HEAL)
		heals[i] = b
	end
	pick = button(NAME .. "Pick", "SecureHandlerBaseTemplate", "AnyDown")
	pick:SetScript("OnClick", function() end)
	SecureHandlerWrapScript(pick, "OnClick", header, ns.Snippets.PICK)
	-- (a key sends its press and its release, a macro's /click one click that
	-- counts as a release: only that)
	toggle = button(NAME .. "Toggle", "SecureHandlerBaseTemplate", "AnyUp")
	toggle:SetScript("OnClick", function() end)
	SecureHandlerWrapScript(toggle, "OnClick", header, ns.Snippets.TOGGLE)

	local W, M = ns.CK.ConsumableWheel, ns.CK.Mapping
	local placeHolds = W.PlaceHolds
	function W:PlaceHolds(combo)
		return Secure.On() and keys[combo] or ours() or placeHolds(self, combo)
	end
	hooksecurefunc(M, "Apply", function() Secure.Rebind() end)
end

-- A window has the buttons for now: one of the game, or of ours
function Secure.Lent() return not ns.CK.Mapping:CoreActive() or ours() end

function Secure.Rebind()
	-- (a window of the game, such as a loot roll, has the pad: ours are still under
	-- its keys and come back when it closes)
	if InCombatLockdown() or not Secure.On() or Secure.Lent() then return end
	SecureHandlerExecute(header, ns.Snippets.REBIND)
end

-- The layers' modifiers for the state driver: "[mod:shift] 2; [mod:alt] 3; 1"
local function drive(adds)
	local list = ""
	for layer = 2, 3 do
		if adds[layer] then list = list .. "[mod:" .. adds[layer]:sub(1, -2):lower() .. "] " .. layer .. "; " end
	end
	if list == states then return end
	states = list
	RegisterStateDriver(header, "healmode", list .. "1")
end

-- spells: slot index -> what to cast, a name or a spell ID; { macro = text } or
-- { command = a key binding of the game }. Out of combat.
function Secure.Apply(spells)
	local filled = {}
	wipe(commands)
	for i = 1, #ns.SLOTS do
		local b, n = heals[ns.SLOTS[i].face], ns.SLOTS[i].layer
		filled[i] = spells[i] ~= nil
		b:SetAttribute("filled" .. i, filled[i] or nil)
		-- ("*": whatever modifiers are held)
		local other = type(spells[i]) == "table" and spells[i] or nil
		b:SetAttribute("*type" .. n, other and other.macro and "macro" or filled[i] and not other and "spell" or nil)
		b:SetAttribute("*spell" .. n, not other and spells[i] or nil)
		b:SetAttribute("body" .. n, other and other.macro)
		b:SetAttribute("*macrotext" .. n, nil)
		b:SetAttribute("free" .. i, other and other.macro and true or nil)
		header:SetAttribute("command" .. i, other and other.command)
		if other and other.command then commands[other.command] = true end
	end
	local adds = prefixes()
	drive(adds)
	for layer, trigger in pairs(TRIGGERS) do
		local index = C_GamePad.ButtonBindingToIndex(trigger)
		header:SetAttribute("index" .. layer, index and index + 1)
		header:SetAttribute("mod" .. layer, adds[layer])
	end
	local healKeys, picks = ns.Keys(adds, filled)
	wipe(keys)
	for n = 1, #ns.SLOTS do
		header:SetAttribute("healkey" .. n, healKeys[n])
		if healKeys[n] then keys[healKeys[n]] = true end
	end
	for n = 1, #ns.LAYERS * #ns.MEMBERS do
		header:SetAttribute("pickkey" .. n, picks[n] and picks[n][1])
		header:SetAttribute("pickto" .. n, picks[n] and tostring(picks[n][2]))
		if picks[n] then keys[picks[n][1]] = true end
	end
	SecureHandlerExecute(header, ns.Snippets.RESELECT) -- (writes the macros' texts)
	Secure.Rebind()
end

-- Practice: every member can be chosen, every heal goes to you, and what
-- isn't a heal does nothing. allowed: slot index -> true, or nil: over.
function Secure.Practice(allowed)
	if InCombatLockdown() then return false end
	header:SetAttribute("practice", allowed and true or nil)
	for i = 1, #ns.SLOTS do
		heals[(i - 1) % 4 + 1]:SetAttribute("blocked" .. i, allowed and not allowed[i] or nil)
	end
	SecureHandlerExecute(header, ns.Snippets.RESELECT)
	return true
end

-- For the log: what each heal key runs now
function Secure.Describe()
	local parts = {}
	for n = 1, #ns.SLOTS do
		local key = header:GetAttribute("healkey" .. n)
		if key then parts[#parts + 1] = key .. "=" .. tostring(GetBindingAction(key, true)) end
	end
	return table.concat(parts, ", ")
end

-- Our keys taken by something else since: taken again, unless a window has
-- the pad
function Secure.Check()
	if InCombatLockdown() or not Secure.On() or Secure.Lent() then return end
	for key in pairs(keys) do
		local action = GetBindingAction(key, true) or ""
		if not action:find("^CLICK " .. NAME) and not commands[action] then return Secure.Rebind() end
	end
end
