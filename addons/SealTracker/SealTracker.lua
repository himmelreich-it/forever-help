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

ns.WARN_SECONDS = 5 -- warn this long before the Seal runs out
ns.DEFAULT_DURATION = 30 -- used until the real duration has been seen

local defaults = {
	locked = true,
	positions = {}, -- frame key -> { point, relativePoint, x, y }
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
	ns.expiredAt = nil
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
		for k, v in pairs(defaults) do
			if SealTrackerDB[k] == nil then SealTrackerDB[k] = v end
		end
		SealTrackerDB.trace, SealTrackerDB.debug = nil, nil -- left by the 0.1.3 debugging recorder
		local _, class = UnitClass("player")
		if class ~= "PALADIN" then return end -- stay dormant on other classes
		ns.enabled = true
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
	elseif event == "PLAYER_REGEN_DISABLED" then
		ns.Rescan()
		ns.OnCombatStart()
	else -- PLAYER_ENTERING_WORLD, PLAYER_REGEN_ENABLED, UNIT_AURA
		ns.Rescan()
	end
end)

local function setLocked(locked)
	SealTrackerDB.locked = locked
	ns.ApplyLock()
	print("Seal Tracker: frames " .. (locked and "locked" or "unlocked; drag them, then lock again"))
end
ns.SetLocked = setLocked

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
	if msg == "lock" then
		setLocked(true)
	elseif msg == "unlock" then
		setLocked(false)
	elseif msg == "test" then
		ns.Test()
	elseif msg == "reset" then
		SealTrackerDB.positions = {}
		ns.ApplyPositions()
		print("Seal Tracker: positions reset")
	elseif msg == "minimap" then
		SealTrackerDB.minimap.hide = not SealTrackerDB.minimap.hide
		ns.UpdateMinimapButton()
	else
		ns.Rescan()
		local left = ns.Remaining()
		local s = ns.seal
		print("Seal Tracker: " .. (s and (s.name .. (left and string.format(", %.0f s left", left) or ", no expiry")
			.. (s.predicted and " (from your cast)" or "")) or "no Seal"))
		print("  /seal lock | unlock | test | reset | minimap")
	end
end
