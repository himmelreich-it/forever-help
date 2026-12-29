-- What you see, in combat only (your Seal itself is on the game's own tracker):
--   countdown: "SEAL 5..1" for the last seconds of the Seal, "NO SEAL" for as
--              long as you fight without one. Can be dragged while unlocked.
--   edge:      the screen's edge glows gold with "NO SEAL".
-- Each can be turned off, or all of it. Gold, never red: red reads as low health.

local _, ns = ...

local FLASH_SECONDS = 3 -- how long the test shows "NO SEAL"
local GOLD = { 1, 0.82, 0.1 }
local BRIGHT = { 1, 0.95, 0.4 } -- "NO SEAL"
local DEFAULT_POS = { "CENTER", "CENTER", 0, 140 }

local flash, edge

local function newFrame()
	-- (a parent given to CreateFrame wakes the gamepad's navigation)
	local f = CreateFrame("Frame")
	f:SetParent(UIParent)
	return f
end

local function makeMovable(f)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		SealTrackerDB.positions.flash = { p, rp, x, y }
	end)
	f.dragBg = f:CreateTexture(nil, "BACKGROUND")
	f.dragBg:SetAllPoints()
	f.dragBg:SetColorTexture(0, 0, 0, 0.55)
	f.dragTag = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	f.dragTag:SetPoint("BOTTOM", f, "TOP", 0, 2)
	f.dragTag:SetText("Seal Tracker")
end

function ns.CreateDisplay()
	flash = newFrame()
	flash:SetSize(380, 90)
	flash:SetFrameStrata("HIGH")
	flash.icon = flash:CreateTexture(nil, "ARTWORK")
	flash.icon:SetSize(64, 64)
	flash.icon:SetPoint("LEFT", 8, 0)
	flash.text = flash:CreateFontString(nil, "OVERLAY")
	flash.text:SetFont(STANDARD_TEXT_FONT, 46, "THICKOUTLINE")
	flash.text:SetPoint("LEFT", flash.icon, "RIGHT", 14, 0)
	flash.anim = flash:CreateAnimationGroup()
	flash.anim:SetLooping("BOUNCE")
	local a = flash.anim:CreateAnimation("Alpha")
	a:SetFromAlpha(1)
	a:SetToAlpha(0.35)
	a:SetDuration(0.3)
	makeMovable(flash)

	-- The game's edge texture is red, and tinting alone keeps it red, so it's
	-- made grey first and then tinted gold; two layers make up for the lost
	-- brightness.
	edge = newFrame()
	edge:SetAllPoints(UIParent)
	edge:SetFrameStrata("BACKGROUND")
	for _ = 1, 2 do
		local t = edge:CreateTexture(nil, "BACKGROUND")
		t:SetAllPoints()
		t:SetTexture("Interface\\FullScreenTextures\\LowHealth")
		t:SetDesaturated(true)
		t:SetVertexColor(1, 0.8, 0.15)
		t:SetBlendMode("ADD")
	end
	edge:Hide()

	ns.Apply()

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

-- The settings, onto the frames
function ns.Apply()
	if not flash then return end
	local p = SealTrackerDB.positions.flash or DEFAULT_POS
	flash:ClearAllPoints()
	flash:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	local unlocked = not SealTrackerDB.locked
	flash:EnableMouse(unlocked) -- locked, it never blocks clicks
	flash.dragBg:SetShown(unlocked)
	flash.dragTag:SetShown(unlocked)
	if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
	ns.Refresh()
end

local function write(text, color)
	flash.icon:SetTexture((ns.seal and ns.seal.icon) or ns.lastIcon or "Interface\\Icons\\Spell_Holy_RighteousnessAura")
	flash.text:SetText(text)
	flash.text:SetTextColor(color[1], color[2], color[3])
	flash:Show()
end

-- kind, seconds: see ns.Warning; nil: nothing to warn about
local function draw(kind, seconds)
	local db = SealTrackerDB
	if not db.on then kind = nil end
	edge:SetShown(kind == "none" and db.edge)
	if not kind or not db.countdown then
		flash.anim:Stop()
		flash:Hide()
		return
	end
	if kind == "none" then write("NO SEAL", BRIGHT) else write("SEAL " .. seconds, GOLD) end
	if kind ~= flash.kind then
		flash.kind = kind
		flash.anim:Stop()
		flash.anim:GetAnimations():SetDuration(kind == "none" and 0.15 or 0.3)
	end
	if not flash.anim:IsPlaying() then flash.anim:Play() end
end

-- The warnings as in a fight, as far as they are turned on: the last 5
-- seconds, then 3 s without a Seal
function ns.Test()
	local db = SealTrackerDB
	if not (db.on and (db.countdown or db.edge)) then
		print("Seal Tracker: the warnings are turned off (/seal)")
		return
	end
	ns.testStart = GetTime()
	ns.Refresh()
end

function ns.Refresh()
	if not flash then return end
	local left = ns.Remaining()
	if left and left <= 0 then
		ns.seal, left = nil, nil
	end
	if ns.seal then ns.lastIcon = ns.seal.icon end

	if SealTrackerDB.on and not SealTrackerDB.locked then
		-- Shown so it can be placed; no animation while dragging.
		edge:Hide()
		flash.anim:Stop()
		write("SEAL 5", GOLD)
		return
	end
	local t = ns.testStart and GetTime() - ns.testStart
	if t and t < ns.WARN_SECONDS + FLASH_SECONDS then
		draw(ns.Warning(true, t < ns.WARN_SECONDS, ns.WARN_SECONDS - t))
		return
	end
	ns.testStart = nil
	if UnitIsDeadOrGhost("player") then return draw(nil) end
	draw(ns.Warning(InCombatLockdown(), ns.seal ~= nil, left))
end
