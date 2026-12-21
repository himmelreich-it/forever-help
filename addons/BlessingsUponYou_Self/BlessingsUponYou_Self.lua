-- BlessingsUponYou_Self: the Bless Target key (and its macro) of Blessings Upon You
-- blesses you when you have no target, or an enemy (anyone you can't help) targeted.
-- With a friendly target, or a friendly unit under the mouse with mouseover blessing
-- on, Blessings Upon You works as before.
--
-- How it plugs in (Blessings Upon You keeps its logic in file locals, so this only
-- touches its one global, the key's button BlessingsUponYouSmartButton):
-- * A second secure wrap on its OnClick. Wraps chain: the newest runs first, and the
--   button it returns ("self") is what the older one, Blessings Upon You's, gets. Its
--   snippet still swallows presses in combat and still switches to the mouseover.
-- * The "self" button reads type-self / unit-self / spell-self, which we keep pointed
--   at the blessing you need, out of combat (attributes are locked in combat; the key
--   is off in combat anyway).
-- * Your own buffs are read out of combat only (Forever hides auras in combat).
-- Relies on Blessings Upon You 1.4.x: if the button is gone, this says so and stays off.
local ADDON, ns = ...

local PREFIX = "|cfff5c542Blessings Upon You (self)|r: "
local function say(text) print(PREFIX .. text) end

local button = _G.BlessingsUponYouSmartButton
if not button then
	say("Blessings Upon You changed (no key button); self-blessing off. Tell Claude.")
	return
end

local defaults = { enabled = true, order = nil } -- order nil = ns.DEFAULT_ORDER
local wrapped, dirty = false, false

local function issecret(v) return issecretvalue(v) end

local function order()
	return BlessingsUponYou_SelfDB.order or ns.DEFAULT_ORDER
end

-- Blessings you know, by key. A name only resolves for spells in your spellbook.
local function knownBlessings()
	local known = {}
	for key, b in pairs(ns.BLESSINGS) do
		local ok, info = pcall(C_Spell.GetSpellInfo, b.name)
		if ok and not issecret(info) and type(info) == "table" then known[key] = true end
	end
	return known
end

-- Blessings on you: { [key] = { fromMe, expirationTime, duration } }, or nil when hidden.
local function readOwnBlessings()
	local have = {}
	for i = 1, 255 do
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or issecret(a) then return nil end
		if a == nil then break end
		if issecret(a.name) then return nil end
		local key = ns.KeyOf(a.name)
		if key then
			local src = a.sourceUnit
			local fromMe = not issecret(src) and src ~= nil
				and (src == "player" or UnitIsUnit(src, "player") == true)
			local exp, dur = a.expirationTime, a.duration
			if issecret(exp) or issecret(dur) then exp, dur = nil, nil end
			if not have[key] or fromMe then
				have[key] = { fromMe = fromMe, expirationTime = exp, duration = dur }
			end
		end
	end
	return have
end

-- Point the "-self" attributes at what you need, or clear them. Out of combat only.
local function update()
	if InCombatLockdown() then dirty = true return end
	dirty = false
	local spell
	if BlessingsUponYou_SelfDB.enabled then
		local have = readOwnBlessings()
		local key = have and ns.SelfPick(have, order(), knownBlessings(), GetTime())
		spell = key and ns.BLESSINGS[key].name
	end
	if ns.applied and spell == ns.current then return end
	button:SetAttribute("type-self", "spell")
	button:SetAttribute("unit-self", "player")
	button:SetAttribute("spell-self", spell)
	ns.current, ns.applied = spell, true
end

local function wrap()
	if wrapped then return end
	if InCombatLockdown() then dirty = true return end
	local header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
	wrapped = pcall(SecureHandlerWrapScript, button, "OnClick", header, ns.SNIPPET)
	if not wrapped then say("couldn't hook the Bless Target key; self-blessing off. Tell Claude.") end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		self:UnregisterEvent("ADDON_LOADED")
		BlessingsUponYou_SelfDB = BlessingsUponYou_SelfDB or {}
		for k, v in pairs(defaults) do
			if BlessingsUponYou_SelfDB[k] == nil then BlessingsUponYou_SelfDB[k] = v end
		end
		local _, class = UnitClass("player")
		if class ~= "PALADIN" then return end
		ns.enabled = true
		wrap()
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("SPELLS_CHANGED")
		self:RegisterUnitEvent("UNIT_AURA", "player")
		-- Fading needs no event: re-check now and then.
		C_Timer.NewTicker(5, function() if not InCombatLockdown() then update() end end)
		update()
	elseif event == "PLAYER_REGEN_ENABLED" then
		wrap()
		update()
	elseif event == "UNIT_AURA" then
		if not InCombatLockdown() then update() end
	else -- PLAYER_ENTERING_WORLD, SPELLS_CHANGED
		update()
	end
end)

local function status()
	local names = {}
	for _, key in ipairs(order()) do names[#names + 1] = key:lower() end
	say((BlessingsUponYou_SelfDB.enabled and "on" or "off")
		.. (wrapped and "" or " (key not hooked yet)")
		.. ". With no target or an enemy, the key casts: " .. (ns.current or "nothing (you're set)")
		.. (dirty and " (updates after combat)" or ""))
	say("order: " .. table.concat(names, ", ") .. ". /bupself on | off | order might kings wisdom light")
end

SLASH_BUPSELF1 = "/bupself"
SlashCmdList.BUPSELF = function(msg)
	if not ns.enabled then say("only active on paladins.") return end
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	if cmd == "on" or cmd == "off" then
		BlessingsUponYou_SelfDB.enabled = cmd == "on"
		update()
	elseif cmd == "order" then
		local list, bad = ns.ParseOrder(arg)
		if not list then
			say("unknown blessing '" .. bad .. "'. Use might, kings, wisdom, light, sanctuary.")
			return
		end
		BlessingsUponYou_SelfDB.order = list
		update()
	elseif cmd == "reset" then
		BlessingsUponYou_SelfDB.order = nil
		update()
	end
	status()
end
