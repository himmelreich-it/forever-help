-- EasyController_BiggerPartyWheel: Easy Controller's party spell wheel
-- ("wheel:party:<spell>") at the size you choose, each portrait replaced by a
-- health fill if you like, the health in each member's class colour.
-- Options > AddOns, or /ecwheel.
--
-- Drawing only: Easy Controller's secure code, and so who a spell goes to,
-- is left alone. The stick picks a member by direction, not by distance, so
-- aiming is the same at any size. The slots' invisible mouse buttons do keep
-- their old places: with a mouse, a much bigger wheel can miss.
--
-- * Size: Easy Controller draws the party wheel in one plain frame
--   (ConsumableWheel.pview), which we scale. Its mini and D-pad wheels share
--   that frame, so they put it back to 1.
-- * Place: the wheel opens on its button, moved in to stay on the screen; we
--   move it in further for the bigger size. Out of combat only, as they do.
-- * Health fill: a round status bar over the portrait's place, draining from
--   the top. The ring around it stays, or goes (option).
-- * Class colour: ring and fill; the percentage keeps its green, yellow, red.
-- * Health is secret in combat: the fill's value and each arc's alpha come
--   from the game's own curves, handed straight on and never read here.
-- Relies on Easy Controller 1.31.x internals: if an update breaks it, the
-- check below turns this addon off with a chat message.
local ADDON, ns = ...

local TITLE = "Easy Controller - Bigger Party Wheel"
local PREFIX = "|cff33ff99EC Bigger Party Wheel|r: "
local function say(text) print(PREFIX .. text) end

local CK = _G.ControllerKeyboard
local W = CK and CK.ConsumableWheel
if not (W and W.isParty and W.PaintParty and W.PaintSmallBase and W.RangeParty and W.PlaceParty and W.PlacePartyKeys) then
	say("Easy Controller changed; the wheel keeps its own size. Tell Claude.")
	return
end

-- style: "portrait" (Easy Controller's own), "fill" (health fill, ring kept),
-- "fillonly" (health fill, no ring)
local defaults = { scale = 1.5, style = "fill", classRing = true }
local db = defaults -- the saved table once loaded

-- Each arc's curve: clear until the health is above its share, then opaque
local curves = {}
local function alphaCurve(n, count)
	local key = n .. "/" .. count
	local curve = curves[key]
	if not curve then
		local from = (n - 1) / count
		curve = C_CurveUtil.CreateCurve()
		curve:SetType(Enum.LuaCurveType.Linear)
		curve:AddPoint(0, 0)
		if from > 0 then curve:AddPoint(from, 0) end
		curve:AddPoint(from + 0.0001, 1)
		curve:AddPoint(1, 1)
		curves[key] = curve
	end
	return curve
end

-- The health as it is (0 to 1), and Easy Controller's colours for it
local valueCurve, healthCurve
local function healthCurves()
	if not healthCurve then
		valueCurve = C_CurveUtil.CreateCurve()
		valueCurve:SetType(Enum.LuaCurveType.Linear)
		valueCurve:AddPoint(0, 0)
		valueCurve:AddPoint(1, 1)
		local curve = C_CurveUtil.CreateColorCurve()
		curve:SetType(Enum.LuaCurveType.Linear)
		curve:AddPoint(0, CreateColor(1, 0.15, 0.15))
		curve:AddPoint(0.5, CreateColor(1, 0.85, 0.1))
		curve:AddPoint(1, CreateColor(0.2, 1, 0.2))
		healthCurve = curve
	end
	return valueCurve, healthCurve
end

local function isAway(unit)
	return UnitIsDeadOrGhost(unit) or not UnitIsConnected(unit)
end

local function classColor(unit)
	local _, class = UnitClass(unit)
	return class and RAID_CLASS_COLORS[class]
end

local function colorRing(ring, unit)
	-- (dead or offline: Easy Controller's grey track stays)
	local color = not isAway(unit) and classColor(unit)
	if not color then return end
	for n, arc in ipairs(ring.arcs) do
		arc:SetVertexColor(color.r, color.g, color.b, UnitHealthPercent(unit, true, alphaCurve(n, #ring.arcs)))
	end
end

-- A member's fill, made the first time it is wanted: under the slot's rim and
-- the percentage (`over`), shrinking with it when pressed (`visual`)
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function fillOf(seg)
	if seg.bpwFill then return seg.bpwFill end
	local slot = seg.slot
	-- (parent set afterwards: the gamepad's smart navigation watches CreateFrame
	-- calls that give one, and would run on from our tainted code)
	local bar = CreateFrame("StatusBar")
	bar:SetParent(slot.visual)
	bar:SetAllPoints(slot.icon)
	bar:SetFrameLevel(slot.cooldown:GetFrameLevel())
	bar:SetOrientation("VERTICAL")
	bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	bar:SetMinMaxValues(0, 1)
	local mask = bar:CreateMaskTexture()
	mask:SetAllPoints(bar)
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	bar:GetStatusBarTexture():AddMaskTexture(mask)
	-- Too far: red behind the fill, seen through it (the portrait's red is gone)
	bar.far = slot.visual:CreateTexture(nil, "BACKGROUND", nil, 1)
	bar.far:SetAllPoints(slot.icon)
	bar.far:SetTexture(CIRCLE)
	bar.far:SetVertexColor(0.9, 0.15, 0.15, 0.8)
	bar.far:Hide()
	seg.bpwFill = bar
	return bar
end

local function setFill(bar, unit)
	local value = healthCurves()
	bar:SetValue(isAway(unit) and 0 or UnitHealthPercent(unit, true, value))
end

local function colorFill(bar, unit)
	local texture = bar:GetStatusBarTexture()
	-- An enemy (EasyController_PartyTarget's place): grey, no heal goes there
	if not UnitCanAssist("player", unit) then
		texture:SetVertexColor(0.5, 0.5, 0.5)
		return
	end
	local color = db.classRing and classColor(unit)
	if color then
		texture:SetVertexColor(color.r, color.g, color.b)
	else
		local _, curve = healthCurves()
		texture:SetVertexColor(UnitHealthPercent(unit, true, curve):GetRGB())
	end
end

-- The percentage: in the middle of a fill, else at the portrait's bottom,
-- where Easy Controller puts it
local function placePercent(seg, filled)
	if (seg.bpwFilled or false) == filled then return end
	seg.bpwFilled = filled
	seg.hp:ClearAllPoints()
	if filled then
		seg.hp:SetPoint("CENTER", seg.slot.over, "CENTER", 0, 0)
	else
		seg.hp:SetPoint("BOTTOM", seg.slot.over, "BOTTOM", 0, 3)
	end
end

local function drawFill(seg, unit)
	local filled = db.style ~= "portrait"
	if filled then
		local bar = fillOf(seg)
		-- A health the game won't give: the portrait stays
		filled = pcall(setFill, bar, unit)
		if filled then
			if not pcall(colorFill, bar, unit) then bar:GetStatusBarTexture():SetVertexColor(0.2, 1, 0.2) end
			bar:SetAlpha(seg.far and 0.5 or 1)
			bar.far:SetShown(seg.far or false)
			-- (Easy Controller shows it again at each full drawing)
			seg.slot.icon:Hide()
			if db.style == "fillonly" and seg.ring then seg.ring:Hide() end
		end
	end
	if seg.bpwFill then
		seg.bpwFill:SetShown(filled)
		if not filled then seg.bpwFill.far:Hide() end
	end
	placePercent(seg, filled)
end

-- After each of Easy Controller's own health drawings, in the same frame, so
-- no flicker: when it was forced to draw (`now`), else five a second while the
-- wheel is open (it notes when in `rangedAt`)
local drawnAt
hooksecurefunc(W, "RangeParty", function(self, now)
	if not self.pview or (not now and self.rangedAt == drawnAt) then return end
	drawnAt = self.rangedAt
	local list = self:PageItems()
	for i, seg in ipairs(self.pview.members) do
		local item = list[i]
		if item and item.unit and seg.slot:IsShown() then
			drawFill(seg, item.unit)
			if db.classRing and seg.ring and seg.ring:IsShown() then
				-- A value the game won't give: the health's colour stays
				pcall(colorRing, seg.ring, item.unit)
			end
		end
	end
end)

hooksecurefunc(W, "PaintParty", function(self)
	if self.pview then self.pview:SetScale(db.scale) end
end)
hooksecurefunc(W, "PaintSmallBase", function(self)
	if self.pview then self.pview:SetScale(1) end
end)

hooksecurefunc(W, "PlaceParty", function(_, toggle)
	-- (ckSpell: a party spell's key; a mini wheel's has none)
	if not toggle.ckSpell or InCombatLockdown() then return end
	local x, y = toggle:GetAttribute("ck-ax"), toggle:GetAttribute("ck-ay")
	if not (x and y) then return end
	toggle:SetAttribute("ck-ax", ns.Clamp(x, UIParent:GetWidth(), db.scale))
	toggle:SetAttribute("ck-ay", ns.Clamp(y, UIParent:GetHeight(), db.scale))
end)

local function apply()
	W:PlacePartyKeys()
	if W.frame and W.frame:IsShown() and W.isParty(W.paintedWheel) then W:Paint() end
end

local category, scaleSetting
local function buildOptions()
	category = Settings.RegisterVerticalLayoutCategory(TITLE)
	scaleSetting = Settings.RegisterAddOnSetting(category, "ECBiggerPartyWheel_Scale", "scale", db, "number",
		"Party wheel size", defaults.scale)
	scaleSetting:SetValueChangedCallback(apply)
	local options = Settings.CreateSliderOptions(ns.MIN_SCALE, ns.MAX_SCALE, ns.STEP)
	options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
		return ("%d%%"):format(value * 100 + 0.5)
	end)
	Settings.CreateSlider(category, scaleSetting, options, "100% is Easy Controller's own size.")

	local style = Settings.RegisterAddOnSetting(category, "ECBiggerPartyWheel_Style", "style", db, "string",
		"Party members", defaults.style)
	style:SetValueChangedCallback(apply)
	Settings.CreateDropdown(category, style, function()
		local choices = Settings.CreateControlTextContainer()
		choices:Add("portrait", "Portrait and health ring")
		choices:Add("fill", "Health fill and health ring")
		choices:Add("fillonly", "Health fill, no ring")
		return choices:GetData()
	end, "The health fill takes the portrait's place and drains as they lose health.")

	local ring = Settings.RegisterAddOnSetting(category, "ECBiggerPartyWheel_ClassRing", "classRing", db, "boolean",
		"Health in class colour", defaults.classRing)
	ring:SetValueChangedCallback(apply)
	Settings.CreateCheckbox(category, ring,
		"Colours the ring and the fill. The percentage keeps its green, yellow or red.")
	Settings.RegisterAddOnCategory(category)
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(self, _, name)
	if name ~= ADDON then return end
	self:UnregisterEvent("ADDON_LOADED")
	EasyController_BiggerPartyWheelDB = EasyController_BiggerPartyWheelDB or {}
	db = EasyController_BiggerPartyWheelDB
	for key, value in pairs(defaults) do
		if db[key] == nil then db[key] = value end
	end
	buildOptions()
end)

SLASH_ECWHEEL1 = "/ecwheel"
SlashCmdList.ECWHEEL = function(msg)
	local scale = ns.ParseScale(msg)
	if scale then
		scaleSetting:SetValue(scale)
		say(("party wheel at %d%%."):format(scale * 100 + 0.5))
	else
		Settings.OpenToCategory(category:GetID())
	end
end
