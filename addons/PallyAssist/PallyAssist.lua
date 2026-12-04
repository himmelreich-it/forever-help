-- Pally Assist: in a group, three click-to-cast prompts.
--   * Lay on Hands icon when the tank is low; click casts it on the tank.
--   * Blessing of Protection icon when the healer is low; click casts it on the healer.
--   * Blessing of Freedom row with the name of each rooted party member; click casts it on them.
-- Macros work too: /click PallyAssistLoH, /click PallyAssistBoP, /click PallyAssistBoF1 (..5).
--
-- Forever quirks behind the design:
--   * Secure buttons can't change unit, show or hide in combat. So every button
--     is bound to its unit out of combat (roster changes wait for combat to end)
--     and "showing" means alpha. A faded button still takes clicks.
--   * Unit health is a secret value for addons (UnitHealth: SecretReturns). We
--     can't compare it, so UnitHealthPercent evaluates a step curve (low -> 1,
--     else 0, dead -> 0) and the secret result goes straight into SetAlpha,
--     which accepts secrets.
--   * Roles and names may be secret in combat (identity restrictions): read
--     them out of combat only.
--   * Debuffs are secret in combat (C_Secrets.ShouldAurasBeSecret). A root is
--     only recognised on readable debuffs; when the client hides them we keep
--     the last state for a few seconds. Expect the Freedom rows to work out of
--     combat and only partly, or not at all, in combat (verify).

local ADDON, ns = ...

local SPELL = {
	loh = { name = "Lay on Hands", id = 633 },
	bop = { name = "Blessing of Protection", id = 1022 },
	bof = { name = "Blessing of Freedom", id = 1044 },
}
local MAX_ROWS = 5 -- player + party1..4
local ROOT_HOLD = 4 -- seconds a seen root survives while debuffs are hidden
local TICK = 0.1

local defaults = {
	locked = true,
	pos = nil, -- { point, relativePoint, x, y }
	lohPct = 20,
	bopPct = 30,
	tank = nil, -- name override
	healer = nil, -- name override
}

local function isSecret(v) return issecretvalue(v) end
local function plain(v) if isSecret(v) then return nil end return v end

local function safe(fn, ...)
	local ok, v = pcall(fn, ...)
	if not ok then return nil end
	return plain(v)
end

-- Step curve over health fraction 0..1: alpha 0 when dead, 1 up to pct, 0 above.
-- Assumes Step holds each point's value until the next point (verify: /pa curve).
local function lowCurve(pct)
	local c = C_CurveUtil.CreateCurve()
	c:SetType(Enum.LuaCurveType.Step)
	c:AddPoint(0, 0)
	c:AddPoint(0.001, 1)
	c:AddPoint(pct / 100, 0)
	return c
end

local anchor, lohBtn, bopBtn
local rows = {}
local curves = {}
local dirty = false

local function iconOf(spell)
	return safe(C_Spell.GetSpellTexture, spell.name) or safe(C_Spell.GetSpellTexture, spell.id)
end

local function makeButton(name, spell, size)
	local b = CreateFrame("Button", name, anchor, "SecureActionButtonTemplate")
	b:SetSize(size, size)
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("useOnKeyDown", false) -- /click sends key up (see RFToggle)
	b:SetAttribute("type", "spell")
	b:SetAttribute("spell", spell.name)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexture(iconOf(spell))
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	b.spell = spell
	return b
end

-- Out of combat only.
local function bind(b, unit)
	b.unit = unit
	b:SetAttribute("unit", unit)
	b.label:SetText(unit and (safe(UnitName, unit) or unit) or "")
	if unit then b:Show() else b:Hide() end
end

local function savePos()
	local point, _, relativePoint, x, y = anchor:GetPoint(1)
	PallyAssistDB.pos = { point, relativePoint, x, y }
end

local function applyPos()
	anchor:ClearAllPoints()
	local p = PallyAssistDB.pos
	if p then
		anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		anchor:SetPoint("CENTER", UIParent, "CENTER", 0, -150)
	end
end

local function createUI()
	anchor = CreateFrame("Frame", "PallyAssistAnchor", UIParent)
	anchor:SetSize(100, 40)
	anchor:SetMovable(true)
	anchor:SetClampedToScreen(true)
	anchor:RegisterForDrag("LeftButton")
	anchor:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
	anchor:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); savePos() end)
	anchor.bg = anchor:CreateTexture(nil, "BACKGROUND")
	anchor.bg:SetAllPoints()
	anchor.bg:SetColorTexture(0, 0.4, 1, 0.3)
	anchor.title = anchor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	anchor.title:SetPoint("BOTTOM", anchor, "TOP", 0, 2)
	anchor.title:SetText("Pally Assist: drag, then /pa lock")
	applyPos()

	lohBtn = makeButton("PallyAssistLoH", SPELL.loh, 40)
	lohBtn:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
	lohBtn.label:SetPoint("TOP", lohBtn, "BOTTOM", 0, -1)
	bopBtn = makeButton("PallyAssistBoP", SPELL.bop, 40)
	bopBtn:SetPoint("TOPLEFT", lohBtn, "TOPRIGHT", 12, 0)
	bopBtn.label:SetPoint("TOP", bopBtn, "BOTTOM", 0, -1)
	for i = 1, MAX_ROWS do
		local r = makeButton("PallyAssistBoF" .. i, SPELL.bof, 24)
		r:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -56 - (i - 1) * 28)
		r.label:SetPoint("LEFT", r, "RIGHT", 4, 0)
		r.label:SetTextColor(1, 1, 1)
		r.rootedUntil = 0
		rows[i] = r
	end
end

local function roleOf(unit) return safe(UnitGroupRolesAssigned, unit) end
local function nameOf(unit) return safe(UnitName, unit) end

-- Re-bind buttons to the current group. Out of combat only.
local function rebuild()
	if InCombatLockdown() then dirty = true return end
	dirty = false
	local inGroup = IsInGroup()
	local inRaid = IsInRaid()
	local units = inGroup and ns.GroupUnits(inRaid, GetNumGroupMembers()) or {}
	bind(lohBtn, ns.PickUnit(units, "TANK", PallyAssistDB.tank, roleOf, nameOf))
	bind(bopBtn, ns.PickUnit(units, "HEALER", PallyAssistDB.healer, roleOf, nameOf))
	local partyUnits = inGroup and ns.GroupUnits(false, inRaid and 5 or GetNumGroupMembers()) or {}
	for i, r in ipairs(rows) do
		local u = partyUnits[i]
		if u and not safe(UnitExists, u) then u = nil end
		bind(r, u)
	end
	if inGroup or not PallyAssistDB.locked then anchor:Show() else anchor:Hide() end
end

local function readDebuffs(unit)
	return function(i)
		local okS, hidden = pcall(C_Secrets.ShouldUnitAuraIndexBeSecret, unit, i, "HARMFUL")
		if not okS or isSecret(hidden) or hidden then return "secret" end
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
		if not ok or isSecret(a) then return "secret" end
		if type(a) ~= "table" then return nil end
		if isSecret(a.name) then return "secret" end
		return a.name
	end
end

local function setAlpha(b, a) pcall(b.SetAlpha, b, a) end

local function healthAlpha(b, curve)
	if not b.unit then return end
	local ok, a = pcall(UnitHealthPercent, b.unit, true, curve)
	if ok then setAlpha(b, a) else setAlpha(b, 0) end
end

local function update()
	if not PallyAssistDB.locked then
		setAlpha(lohBtn, 1); setAlpha(bopBtn, 1)
		for _, r in ipairs(rows) do setAlpha(r, 1) end
		return
	end
	healthAlpha(lohBtn, curves.loh)
	healthAlpha(bopBtn, curves.bop)
	local now = GetTime()
	for _, r in ipairs(rows) do
		if r.unit then
			local rooted = ns.ScanRoots(readDebuffs(r.unit))
			if rooted then
				r.rootedUntil = now + ROOT_HOLD
			elseif rooted == false then
				r.rootedUntil = 0
			end -- nil: can't tell, keep the last state until it times out
			setAlpha(r, r.rootedUntil > now and 1 or 0)
		end
	end
end

local function buildCurves()
	curves.loh = lowCurve(PallyAssistDB.lohPct)
	curves.bop = lowCurve(PallyAssistDB.bopPct)
end

local function applyLock()
	local locked = PallyAssistDB.locked
	anchor:EnableMouse(not locked)
	anchor.bg:SetShown(not locked)
	anchor.title:SetShown(not locked)
	rebuild()
	update()
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		self:UnregisterEvent("ADDON_LOADED")
		PallyAssistDB = PallyAssistDB or {}
		for k, v in pairs(defaults) do
			if PallyAssistDB[k] == nil then PallyAssistDB[k] = v end
		end
		local _, class = UnitClass("player")
		if class ~= "PALADIN" then return end -- stay dormant on other classes
		ns.enabled = true
		buildCurves()
		createUI()
		self:RegisterEvent("PLAYER_ENTERING_WORLD")
		self:RegisterEvent("GROUP_ROSTER_UPDATE")
		self:RegisterEvent("PLAYER_ROLES_ASSIGNED")
		self:RegisterEvent("PLAYER_REGEN_ENABLED")
		local elapsed = 0
		self:SetScript("OnUpdate", function(_, dt)
			elapsed = elapsed + dt
			if elapsed < TICK then return end
			elapsed = 0
			if anchor:IsShown() then update() end
		end)
	elseif event == "PLAYER_ENTERING_WORLD" then
		applyLock()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if dirty then rebuild() end
	else -- GROUP_ROSTER_UPDATE, PLAYER_ROLES_ASSIGNED
		rebuild()
	end
end)

local function setOverride(key, label)
	if InCombatLockdown() then print("Pally Assist: not in combat") return end
	local name = safe(UnitName, "target")
	PallyAssistDB[key] = name -- nil clears it
	print("Pally Assist: " .. label .. " = " .. (name or "from group roles"))
	rebuild()
end

local function status()
	print("Pally Assist: LoH at " .. PallyAssistDB.lohPct .. "% on " .. tostring(lohBtn.unit and nameOf(lohBtn.unit))
		.. ", BoP at " .. PallyAssistDB.bopPct .. "% on " .. tostring(bopBtn.unit and nameOf(bopBtn.unit))
		.. (dirty and " (roster update waits for combat to end)" or ""))
	print("  auras secret now: " .. tostring(safe(C_Secrets.ShouldAurasBeSecret)))
	print("  /pa lock | unlock | tank | healer | loh N | bop N | reset | curve")
	print("  tank/healer: target someone to pin them, no target to go back to group roles")
end

SLASH_PALLYASSIST1 = "/pa"
SLASH_PALLYASSIST2 = "/pallyassist"
SlashCmdList.PALLYASSIST = function(msg)
	if not ns.enabled then print("Pally Assist: only active on paladins.") return end
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	if (cmd == "lock" or cmd == "unlock" or cmd == "reset") and InCombatLockdown() then
		print("Pally Assist: not in combat")
	elseif cmd == "lock" or cmd == "unlock" then
		PallyAssistDB.locked = cmd == "lock"
		applyLock()
	elseif cmd == "reset" then
		PallyAssistDB.pos = nil
		applyPos()
	elseif cmd == "tank" then
		setOverride("tank", "tank")
	elseif cmd == "healer" then
		setOverride("healer", "healer")
	elseif (cmd == "loh" or cmd == "bop") and tonumber(arg) then
		PallyAssistDB[cmd .. "Pct"] = math.max(1, math.min(99, tonumber(arg)))
		buildCurves()
		print("Pally Assist: " .. cmd .. " threshold " .. PallyAssistDB[cmd .. "Pct"] .. "%")
	elseif cmd == "curve" then
		-- Out-of-combat check of the step-curve assumption.
		local c = curves.loh
		print(string.format("Pally Assist: LoH curve at 0 / 10%% / 50%% / 100%% = %s / %s / %s / %s (want 0 / 1 / 0 / 0)",
			tostring(safe(c.Evaluate, c, 0)), tostring(safe(c.Evaluate, c, 0.1)),
			tostring(safe(c.Evaluate, c, 0.5)), tostring(safe(c.Evaluate, c, 1))))
	else
		status()
	end
end
