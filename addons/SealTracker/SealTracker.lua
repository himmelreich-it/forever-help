-- Seal Tracker: knows which Seal you have and when it runs out.
--
-- Forever hides your buffs from addons in combat ("secret" auras) but not
-- your own casts. So:
--   * out of combat the Seal and its expiry come from the buff itself, and
--     its duration is remembered per spell;
--   * in combat the last Seal seen keeps counting down, and a Seal you cast
--     restarts the timer with the remembered duration (30 s until one is seen).
--     Only spells you know count: Seal of Command's proc is a cast of its own
--     named "Seal of Command" (20424, the Seal is 20915), and counting it kept
--     the timer alive after the real Seal ran out (seen in a recorded fight).
-- Judgement doesn't consume Seals in Forever (seen in a recorded fight), so
-- the only ends are the timer, a new Seal, death, and the out-of-combat rescan.

local ADDON, ns = ...

ns.DEFAULT_DURATION = 30 -- used until the real duration has been seen

ns.defaults = {
	on = true,
	countdown = true, -- "SEAL 5..1" and "NO SEAL"
	edge = true, -- the gold screen edge
	locked = true,
	positions = {}, -- flash = { point, relativePoint, x, y }
	minimap = { angle = 200, hide = false },
	durations = {}, -- spellID -> seconds, learned from readable buffs
}

ns.seal = nil -- { name, icon, spellID, expires (0 = never), predicted }

local function isSecret(v)
	return issecretvalue(v)
end

local function plain(v)
	if isSecret(v) then return nil end
	return v
end

local function isSealName(name)
	return type(name) == "string" and name:sub(1, 8) == "Seal of "
end

local function spellNameAndIcon(spellID)
	local ok, name = pcall(C_Spell.GetSpellName, spellID)
	local okIcon, icon = pcall(C_Spell.GetSpellTexture, spellID)
	return ok and plain(name) or nil, okIcon and plain(icon) or nil
end

local function aurasSecretNow()
	local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
	return not ok or isSecret(v) or v == true
end

-- Returns readable, seal. readable = false means "can't see", not "no Seal".
local function readSeal()
	if aurasSecretNow() then return false end
	for i = 1, 80 do
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or isSecret(a) then return false end
		if type(a) ~= "table" then return true, nil end
		local name, icon = plain(a.name), plain(a.icon)
		local duration, expires, spellID = plain(a.duration), plain(a.expirationTime), plain(a.spellId)
		if not name then return false end
		if isSealName(name) then
			if spellID and duration and duration > 0 then
				SealTrackerDB.durations[spellID] = duration
			end
			return true, { name = name, icon = icon, spellID = spellID, expires = expires or 0, duration = duration }
		end
	end
	return true, nil
end

function ns.Rescan()
	local readable, seal = readSeal()
	if not readable then return end -- keep the snapshot / prediction
	if seal then
		ns.SetSeal(seal)
		return
	end
	local left = ns.Remaining()
	if left and left < 1 then
		-- The buff left at its expiry: let the display treat it as running out.
		ns.seal.expires = GetTime()
		if ns.Refresh then ns.Refresh() end
	elseif ns.seal then
		ns.SetSeal(nil) -- cancelled or replaced
	end
end

function ns.SetSeal(seal)
	ns.seal = seal
	if ns.Refresh then ns.Refresh() end
end

-- Seconds left, or nil when there's no Seal or it never expires.
function ns.Remaining()
	local s = ns.seal
	if not s or not s.expires or s.expires == 0 then return nil end
	return s.expires - GetTime()
end

local function onSpellCast(spellID)
	spellID = plain(spellID)
	if not spellID then return end
	local name, icon = spellNameAndIcon(spellID)
	if not isSealName(name) then return end
	-- A Seal's proc carries the Seal's name but isn't a spell you know
	local okKnown, known = pcall(C_SpellBook.IsSpellKnown, spellID)
	if not okKnown or plain(known) ~= true then return end
	local duration = SealTrackerDB.durations[spellID] or ns.DEFAULT_DURATION
	ns.SetSeal({ name = name, icon = icon, spellID = spellID, expires = GetTime() + duration, duration = duration, predicted = true })
	-- Out of combat the real buff arrives with UNIT_AURA and replaces this.
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1, _, arg3)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		self:UnregisterEvent("ADDON_LOADED")
		SealTrackerDB = SealTrackerDB or {}
		for k, v in pairs(ns.defaults) do
			if SealTrackerDB[k] == nil then SealTrackerDB[k] = type(v) == "table" and CopyTable(v) or v end
		end
		SealTrackerDB.positions.note = nil -- the bar, gone in 0.2.0
		local _, class = UnitClass("player")
		if class ~= "PALADIN" then return end -- stay dormant on other classes
		ns.enabled = true
		ns.CreateSettings()
		ns.CreateDisplay()
		ns.CreateMinimapButton()
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		self:RegisterEvent("PLAYER_REGEN_DISABLED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		self:RegisterEvent("PLAYER_DEAD")
		self:RegisterUnitEvent("UNIT_AURA", "player")
		self:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
		onSpellCast(arg3)
	elseif event == "PLAYER_DEAD" then
		ns.SetSeal(nil)
	else -- PLAYER_ENTERING_WORLD, PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED, UNIT_AURA
		ns.Rescan()
		ns.Refresh()
	end
end)

local function setLocked(locked)
	ns.Set("locked", locked)
	local how = SealTrackerDB.on and "drag the countdown, then lock again" or "turn it on (/seal on) to see and drag the countdown"
	print("Seal Tracker: " .. (locked and "locked" or "unlocked; " .. how))
end

function ns.ToggleLock()
	setLocked(not SealTrackerDB.locked)
end

SLASH_SEALTRACKER1 = "/seal"
SLASH_SEALTRACKER2 = "/sealtracker"
SlashCmdList.SEALTRACKER = function(msg)
	if not ns.enabled then
		print("Seal Tracker: only active on paladins.")
		return
	end
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "" then
		ns.OpenSettings()
	elseif msg == "on" or msg == "off" then
		ns.Set("on", msg == "on")
		print("Seal Tracker: " .. msg)
	elseif msg == "lock" or msg == "unlock" then
		setLocked(msg == "lock")
	elseif msg == "test" then
		ns.Test()
	elseif msg == "reset" then
		SealTrackerDB.positions = {}
		ns.Apply()
		print("Seal Tracker: position reset")
	elseif msg == "minimap" then
		ns.Set("hide", not SealTrackerDB.minimap.hide)
	else
		print("Seal Tracker: /seal (the settings) | on | off | lock | unlock | test | reset | minimap")
	end
end
