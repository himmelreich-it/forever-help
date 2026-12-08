-- EasyController_MaxDps: fills the gaps in MaxDps's support for WoW Forever's
-- gamepad action bar (GamepadMainActionBarFrame, Blizzard_GamepadActionBars).
--
-- MaxDps already scans the gamepad main bars and the stance bar by global
-- name (MaxDps/Buttons.lua, FetchBlizzard). What it misses:
-- * Paging: changing gamepad page keeps the same button frames and swaps
--   their action slots (UpdatePageableGamepadButtonAction). MaxDps doesn't
--   rescan then, so its spell -> button table goes stale. We hook the page
--   change and ask for a rescan.
-- * Testing without a spec: MaxDps suggests nothing before level 10, so
--   /ecmaxdps test <spell> glows a spell by hand, and /ecmaxdps status lists
--   what each gamepad button holds.
-- The friendly/hostile targeting and shortcuts bars are left alone: their
-- buttons never hold an action slot (action 0, StaticOverrideActionBar.lua),
-- so there is nothing MaxDps could glow there.
-- MaxDps also rescans on UPDATE_BONUS_ACTIONBAR (Stealth), but only while its
-- rotation runs; our rescan a frame later also covers the test glow.
local _, ns = ...
local MaxDps = _G.MaxDps

local PREFIX = "|cff33ff99EC MaxDps|r: "
local testSpell -- spell ID glowed by /ecmaxdps test until /ecmaxdps clear

local function say(text)
	print(PREFIX .. text)
end

local function isGamepadUI()
	return C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

local function pageUnit()
	return GamepadMainActionBarFrame and GamepadMainActionBarFrame.PageUnit
end

-- Calls fn(barName, button) for every button of every gamepad bar but the possess bar
local function eachButton(fn)
	local unit = pageUnit()
	local bars = unit and unit.actionBars
	if not bars then return end
	for barName, bar in pairs(bars) do
		if not ns.SKIP_BARS[barName] then
			for _, key in ipairs(ns.BUTTON_KEYS) do
				local group = bar[key.group]
				local button = group and group[key.button]
				if button then fn(barName, button) end
			end
		end
	end
end

-- What the button holds now: "spell", spellID / "item" / nil
local function resolve(button)
	local slot = button.action
	if type(slot) ~= "number" or slot <= 0 or not C_ActionBar.HasAction(slot) then return nil end
	local actionType, id = GetActionInfo(slot)
	if issecretvalue(actionType) or issecretvalue(id) then return nil end
	return ns.SpellForAction(actionType, id, GetMacroSpell)
end

-- MaxDps:Fetch rebuilds its table and clears the glow
hooksecurefunc(MaxDps, "Fetch", function()
	if testSpell then MaxDps:GlowNextSpell(testSpell) end
end)

-- One rescan on the next frame, after the game has updated its buttons
local pending = false
local function rescan()
	if pending or not MaxDps.db then return end
	if not (MaxDps.rotationEnabled or testSpell) then return end
	pending = true
	C_Timer.After(0, function()
		pending = false
		MaxDps:Fetch()
	end)
end

local hookedPaging = false
local function hookPaging()
	local unit = pageUnit()
	if hookedPaging or not unit then return end
	hooksecurefunc(unit, "OnPageChange", rescan)
	hookedPaging = true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
events:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" then hookPaging() end
	rescan()
end)

local function spellID(arg)
	local id = tonumber(arg)
	if id then return id end
	local info = arg ~= "" and C_Spell.GetSpellInfo(arg)
	return info and info.spellID
end

local function status()
	say("gamepad mode: " .. (isGamepadUI() and "on" or "off")
		.. ", MaxDps rotation: " .. (MaxDps.rotationEnabled and "running" or "off")
		.. ", test spell: " .. (testSpell and tostring(C_Spell.GetSpellName(testSpell)) or "none"))
	local count = 0
	eachButton(function(barName, button)
		local kind, id = resolve(button)
		if kind then
			count = count + 1
			say(("%s %s: slot %d, %s, %s"):format(barName, button:GetName() or "?", button.action,
				button:IsVisible() and "shown" or "hidden",
				kind == "spell" and tostring(C_Spell.GetSpellName(id)) or kind))
		end
	end)
	say(count .. " gamepad buttons with a spell or item")
end

SLASH_ECMAXDPS1 = "/ecmaxdps"
SlashCmdList.ECMAXDPS = function(msg)
	local cmd, arg = ns.ParseCommand(msg)
	if cmd == "test" then
		local id = spellID(arg)
		if not id then
			say("unknown spell: " .. arg)
			return
		end
		testSpell = id
		MaxDps:Fetch()
		say("glowing " .. tostring(C_Spell.GetSpellName(id)) .. ". /ecmaxdps clear to stop.")
	elseif cmd == "clear" then
		testSpell = nil
		MaxDps:GlowClear()
		say("test glow off")
	elseif cmd == "status" then
		status()
	else
		say("/ecmaxdps test <spell name or ID> | clear | status")
	end
end
