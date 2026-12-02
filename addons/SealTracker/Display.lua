-- The two displays (gold only: red reads as low health):
--   note:  small timer bar, always shown: the Seal and its time left,
--          draining, or "No Seal".
--   flash: big, centre of the screen, in combat only. Takes over from the
--          note for the last seconds of the Seal ("SEAL 5..1"), and flashes
--          "NO SEAL" for as long as you fight without one. Out of combat it
--          always hands back to the note.
-- Both can be dragged while unlocked (/seal unlock or the minimap button).

local _, ns = ...

local FLASH_SECONDS = 3 -- how long the test shows "NO SEAL"
local GOLD = { 1, 0.82, 0.1 }
local BRIGHT = { 1, 0.95, 0.4 } -- "NO SEAL": brighter gold, never red (red reads as low health)

local DEFAULT_POS = {
	flash = { "CENTER", "CENTER", 0, 140 },
	note = { "CENTER", "CENTER", 0, -180 },
}

local flash, note, vignette
local frames = {}

local function makeMovable(f, key, label)
	f.key = key
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		SealTrackerDB.positions[key] = { p, rp, x, y }
	end)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.55)
	f.dragBg = bg
	local tag = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	tag:SetPoint("BOTTOM", f, "TOP", 0, 2)
	tag:SetText(label)
	f.dragTag = tag
	frames[key] = f
end

local function pulse(f, low, seconds)
	local ag = f:CreateAnimationGroup()
	ag:SetLooping("BOUNCE")
	local a = ag:CreateAnimation("Alpha")
	a:SetFromAlpha(1)
	a:SetToAlpha(low)
	a:SetDuration(seconds)
	return ag
end

function ns.CreateDisplay()
	flash = CreateFrame("Frame", "SealTrackerFlash", UIParent)
	flash:SetSize(380, 90)
	flash:SetFrameStrata("HIGH")
	flash.icon = flash:CreateTexture(nil, "ARTWORK")
	flash.icon:SetSize(64, 64)
	flash.icon:SetPoint("LEFT", 8, 0)
	flash.text = flash:CreateFontString(nil, "OVERLAY")
	flash.text:SetFont(STANDARD_TEXT_FONT, 46, "THICKOUTLINE")
	flash.text:SetPoint("LEFT", flash.icon, "RIGHT", 14, 0)
	flash.anim = pulse(flash, 0.35, 0.25)
	makeMovable(flash, "flash", "Seal Tracker: combat flash")

	-- Gold screen-edge glow behind the "NO SEAL" flash. The game's edge
	-- texture is red, and tinting alone keeps it red, so it's made grey
	-- first and then tinted gold; two layers make up for the lost brightness.
	vignette = CreateFrame("Frame", nil, UIParent)
	vignette:SetAllPoints(UIParent)
	vignette:SetFrameStrata("BACKGROUND")
	for _ = 1, 2 do
		local t = vignette:CreateTexture(nil, "BACKGROUND")
		t:SetAllPoints()
		t:SetTexture("Interface\\FullScreenTextures\\LowHealth")
		t:SetDesaturated(true)
		t:SetVertexColor(1, 0.8, 0.15)
		t:SetBlendMode("ADD")
	end
	vignette:Hide()

	note = CreateFrame("Frame", "SealTrackerNote", UIParent)
	note:SetSize(220, 24)
	note.icon = note:CreateTexture(nil, "ARTWORK")
	note.icon:SetSize(22, 22)
	note.icon:SetPoint("LEFT", 1, 0)
	note.bar = CreateFrame("StatusBar", nil, note)
	note.bar:SetPoint("TOPLEFT", note.icon, "TOPRIGHT", 4, -2)
	note.bar:SetPoint("BOTTOMRIGHT", -1, 3)
	note.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	note.bar:SetStatusBarColor(GOLD[1], GOLD[2], GOLD[3], 0.75)
	note.bar:SetMinMaxValues(0, 1)
	local barBg = note.bar:CreateTexture(nil, "BACKGROUND")
	barBg:SetAllPoints()
	barBg:SetColorTexture(0, 0, 0, 0.6)
	note.text = note.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	note.text:SetPoint("LEFT", 4, 0)
	note.time = note.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	note.time:SetPoint("RIGHT", -4, 0)
	makeMovable(note, "note", "Seal Tracker: note")

	ns.ApplyPositions()
	ns.ApplyLock()

	-- Hidden frames don't get OnUpdate, so tick from a frame that stays shown.
	local driver, elapsed = CreateFrame("Frame"), 0
	driver:SetScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed >= 0.1 then
			elapsed = 0
			ns.Refresh()
		end
	end)
end

function ns.ApplyPositions()
	for key, f in pairs(frames) do
		local p = SealTrackerDB.positions[key] or DEFAULT_POS[key]
		f:ClearAllPoints()
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end
end

function ns.ApplyLock()
	local unlocked = not SealTrackerDB.locked
	for _, f in pairs(frames) do
		f:EnableMouse(unlocked) -- locked frames never block clicks
		f.dragBg:SetShown(unlocked)
		f.dragTag:SetShown(unlocked)
	end
	if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
	ns.Refresh()
end

local function sealIcon()
	return (ns.seal and ns.seal.icon) or ns.lastIcon or "Interface\\Icons\\Spell_Holy_RighteousnessAura"
end

local function showFlash(text, color, alarm)
	flash.icon:SetTexture(sealIcon())
	flash.text:SetText(text)
	flash.text:SetTextColor(color[1], color[2], color[3])
	flash:Show()
	if alarm ~= flash.alarm then
		flash.alarm = alarm
		flash.anim:Stop()
		flash.anim:GetAnimations():SetDuration(alarm and 0.15 or 0.3)
	end
	if not flash.anim:IsPlaying() then flash.anim:Play() end
	vignette:SetShown(alarm)
end

local function hideFlash()
	flash.anim:Stop()
	flash:Hide()
	vignette:Hide()
end

-- fraction: share of the Seal left (0-1) for the bar; nil = empty bar.
local function showNote(text, seconds, fraction)
	note.icon:SetTexture(sealIcon())
	note.text:SetText(text)
	note.time:SetText(seconds and string.format("%d s", math.ceil(seconds)) or "")
	note.bar:SetValue(fraction or 0)
	note:Show()
end

-- Called by the game when a fight starts (after a rescan).
function ns.OnCombatStart()
	ns.Refresh()
end

function ns.Test()
	ns.testStart = GetTime()
	print("Seal Tracker: test, combat flash then note")
	ns.Refresh()
end

-- Test: 5 s countdown, 3 s "NO SEAL", then 4 s of the out-of-combat note.
local function renderTest(now)
	local t = now - ns.testStart
	if t < ns.WARN_SECONDS then
		showFlash("SEAL " .. math.ceil(ns.WARN_SECONDS - t), GOLD, false)
		note:Hide()
	elseif t < ns.WARN_SECONDS + FLASH_SECONDS then
		showFlash("NO SEAL", BRIGHT, true)
		note:Hide()
	elseif t < ns.WARN_SECONDS + FLASH_SECONDS + 4 then
		hideFlash()
		showNote("Seal of Test", 12 - (t - ns.WARN_SECONDS - FLASH_SECONDS) * 3, 0.4 - (t - ns.WARN_SECONDS - FLASH_SECONDS) / 10)
	else
		ns.testStart = nil
		note:Hide()
	end
end

function ns.Refresh()
	if not flash then return end
	local now = GetTime()
	local inCombat = InCombatLockdown()

	local left = ns.Remaining()
	if left and left <= 0 then
		ns.lastIcon, ns.lastName = ns.seal.icon, ns.seal.name
		ns.seal = nil
		ns.expiredAt = now
		left = nil
	end
	if ns.seal then ns.lastIcon, ns.lastName = ns.seal.icon, ns.seal.name end

	if not SealTrackerDB.locked then
		-- Show both so they can be placed; no animation while dragging.
		flash.anim:Stop()
		vignette:Hide()
		flash.icon:SetTexture(sealIcon())
		flash.text:SetText("SEAL 5")
		flash.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		flash:Show()
		showNote("Seal of Example", 18, 0.6)
		return
	end
	if ns.testStart then
		renderTest(now)
		return
	end

	if UnitIsDeadOrGhost("player") then
		hideFlash()
		note:Hide()
		return
	end
	local s = ns.seal
	if inCombat and s and left and left <= ns.WARN_SECONDS then
		note:Hide()
		showFlash("SEAL " .. math.ceil(left), GOLD, false)
	elseif inCombat and not s then
		note:Hide()
		showFlash("NO SEAL", BRIGHT, true)
	else
		hideFlash()
		if s then
			local d = s.duration and s.duration > 0 and s.duration or ns.DEFAULT_DURATION
			showNote(s.name, left, left and math.min(1, left / d) or 1)
		else
			showNote("No Seal")
		end
	end
end
