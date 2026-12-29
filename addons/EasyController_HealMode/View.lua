-- What you look at: the party in the shape of the D-pad (you in the middle),
-- under it the four heals in the shape of the face buttons, the four with L2 on
-- its left and the four with R2 on its right. Nothing here is secure, so it can be drawn and moved in
-- a fight; Refresh is called by the secure code.
--
-- Health and mana are secret in combat: they are handed straight to the bar, the text and
-- the game's curves, and never read.
local _, ns = ...

local View = {}
ns.View = View

local TILE_W, TILE_H, GAP = 108, 36, 4
local ICON = 30
local PANE_W, PANE_H = 162, 122
local EVERY = 0.1
-- (the game's raid frames, and the slots of its gamepad action bar)
local BAR, BAR_BG = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill", "Interface\\RaidFrame\\Raid-Bar-Hp-Bg"
local SLOT = "gamepad-actionbar-squareslot-"

local frame, panes, db
local tiles, cells = {}, {}
local setup = false
local spells = {} -- slot index -> { name, icon, rank, id }, id only for a spell

local function newFrame(kind, parent, template)
	-- (a parent given to CreateFrame wakes the gamepad's navigation)
	local f = CreateFrame(kind, nil, nil, template)
	f:SetParent(parent)
	return f
end

local curves
local function healthCurves()
	if not curves then
		curves = { share = C_CurveUtil.CreateCurve(), percent = C_CurveUtil.CreateCurve(), color = C_CurveUtil.CreateColorCurve() }
		for _, c in pairs(curves) do c:SetType(Enum.LuaCurveType.Linear) end
		curves.share:AddPoint(0, 0)
		curves.share:AddPoint(1, 1)
		curves.percent:AddPoint(0, 0)
		curves.percent:AddPoint(1, 100)
		curves.color:AddPoint(0, CreateColor(1, 0.2, 0.2))
		curves.color:AddPoint(0.5, CreateColor(1, 0.85, 0.1))
		curves.color:AddPoint(1, CreateColor(1, 1, 1))
	end
	return curves
end

local function makeTile(i, x, y)
	local t = newFrame("StatusBar", frame)
	t:SetSize(TILE_W, TILE_H)
	t:SetPoint("CENTER", frame, "CENTER", x, y)
	t:SetStatusBarTexture(BAR)
	t:SetMinMaxValues(0, 1)
	-- The chosen one: a thick bright frame around it
	t.chosen = t:CreateTexture(nil, "BACKGROUND", nil, -2)
	t.chosen:SetPoint("TOPLEFT", -3, 3)
	t.chosen:SetPoint("BOTTOMRIGHT", 3, -3)
	t.chosen:SetColorTexture(1, 0.85, 0.2, 1)
	t.bg = t:CreateTexture(nil, "BACKGROUND")
	t.bg:SetAllPoints()
	t.bg:SetTexture(BAR_BG)
	-- (dark behind it, or the chosen one's frame would show through)
	t.dark = t:CreateTexture(nil, "BACKGROUND", nil, -1)
	t.dark:SetAllPoints()
	t.dark:SetColorTexture(0, 0, 0, 1)
	local member = ns.MEMBERS[i]
	t.glyph = t:CreateTexture(nil, "OVERLAY")
	t.glyph:SetSize(14, 14)
	t.glyph:SetPoint("LEFT", 3, 0)
	ns.CK:SetGlyph(t.glyph, member.glyph)
	t.name = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	t.name:SetPoint("TOPLEFT", 20, -3)
	t.name:SetPoint("RIGHT", -3, 0)
	t.name:SetJustifyH("LEFT")
	t.name:SetWordWrap(false)
	t.role = t:CreateTexture(nil, "OVERLAY")
	t.role:SetSize(12, 12)
	t.role:SetPoint("BOTTOMLEFT", 20, 2)
	t.role:Hide()
	t.hp = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	t.hp:SetPoint("BOTTOMRIGHT", -4, 2)
	return t
end

-- Your mana, above the party
local function makeMana()
	local m = newFrame("StatusBar", frame)
	m:SetHeight(16)
	m:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 6)
	m:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 6)
	m:SetStatusBarTexture(BAR)
	m:SetStatusBarColor(0.1, 0.4, 1)
	m:SetMinMaxValues(0, 1)
	local bg = m:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture(BAR_BG)
	m.text = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	m.text:SetPoint("CENTER")
	return m
end

local function drawMana()
	local kind = Enum.PowerType.Mana
	local most = UnitPowerMax("player", kind)
	-- (a warrior has none)
	local has = issecretvalue(most) or (most or 0) > 0
	frame.mana:SetShown(db.mana and has)
	if not (db.mana and has) then return end
	local c = healthCurves()
	frame.mana:SetValue(UnitPowerPercent("player", kind, false, c.share))
	frame.mana.text:SetFormattedText("%.0f   %.0f%%", UnitPower("player", kind), UnitPowerPercent("player", kind, false, c.percent))
	frame.mana.text:SetTextColor(UnitPowerPercent("player", kind, false, c.color):GetRGB())
end

local function makeCell(pane, i, x, y)
	local c = newFrame("Frame", pane)
	c:SetSize(ICON, ICON)
	c:SetPoint("CENTER", pane, "CENTER", x, y)
	c.shadow = c:CreateTexture(nil, "BACKGROUND", nil, -1)
	c.shadow:SetAtlas(SLOT .. "dropshadow")
	c.shadow:SetPoint("TOPLEFT", -3, 3)
	c.shadow:SetPoint("BOTTOMRIGHT", 3, -3)
	c.bg = c:CreateTexture(nil, "BACKGROUND")
	c.bg:SetAllPoints()
	c.bg:SetAtlas("gamepad-actionbar-slot-bg-empty")
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetPoint("TOPLEFT", 2, -2)
	c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	local mask = c:CreateMaskTexture()
	mask:SetAtlas("SquareMask")
	mask:SetAllPoints(c.icon)
	c.icon:AddMaskTexture(mask)
	c.cooldown = newFrame("Cooldown", c, "CooldownFrameTemplate")
	-- (its template anchors it already, before it has a parent: a SetPoint next to
	-- those is an error in the game, SetAllPoints replaces them)
	c.cooldown:SetAllPoints()
	-- (the game counts down in it: the time left is hidden from addons in a fight)
	c.cooldown:SetHideCountdownNumbers(false)
	c.cooldown:SetMinimumCountdownDuration(0)
	c.cooldown:SetCountdownFont("NumberFontNormalLarge")
	local over = newFrame("Frame", c)
	over:SetAllPoints()
	over:SetFrameLevel(c.cooldown:GetFrameLevel() + 1)
	c.border = over:CreateTexture(nil, "ARTWORK")
	c.border:SetAllPoints()
	c.border:SetAtlas(SLOT .. "border-normal")
	c.press = over:CreateTexture(nil, "ARTWORK", nil, 2)
	c.press:SetPoint("TOPLEFT", -5, 5)
	c.press:SetPoint("BOTTOMRIGHT", 5, -5)
	c.press:SetAtlas("gamepad-actionbar-fx-squareglw")
	c.press:Hide()
	c.glyph = over:CreateTexture(nil, "OVERLAY")
	c.glyph:SetSize(18, 18)
	c.glyph:SetPoint("CENTER", over, "TOPLEFT", 1, -1)
	ns.CK:SetGlyph(c.glyph, ns.SLOTS[i].glyph)
	c.label = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	c.label:SetPoint("TOP", c, "BOTTOM", 0, -1)
	c.label:SetWidth(62)
	c.label:SetMaxLines(2)
	c:EnableMouse(false)
	return c
end

---------------------------------------------------------------------------
-- Where it is and how big (saved)
---------------------------------------------------------------------------
-- As saved. Not kept on the screen here: at login the game may not have set the
-- interface's size yet, and the place would be lost.
local function applyPlace()
	frame:SetScale(db.scale)
	frame:ClearAllPoints()
	-- (a frame's offsets count in its own scale)
	frame:SetPoint("CENTER", UIParent, "CENTER", db.x / db.scale, db.y / db.scale)
end

function View.SetPlace(x, y, scale)
	db.x, db.y, db.scale = ns.ClampPlace(x, y, scale, UIParent:GetWidth(), UIParent:GetHeight())
	applyPlace()
	ns.Settings.Refresh()
end

function View.Build(saved)
	db = saved
	frame = newFrame("Frame", UIParent)
	frame:Hide()
	frame:SetSize(3 * TILE_W + 2 * GAP, 3 * TILE_H + 2 * GAP)
	frame:SetFrameStrata("MEDIUM")
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local x, y = self:GetCenter()
		local sx, sy = UIParent:GetCenter()
		View.SetPlace(x * db.scale - sx, y * db.scale - sy, db.scale)
	end)
	frame:SetScript("OnMouseWheel", function(_, turn) View.SetPlace(db.x, db.y, db.scale + 0.05 * turn) end)
	frame:EnableMouse(false)
	frame:EnableMouseWheel(false)
	applyPlace()
	frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	frame.hint:SetPoint("BOTTOM", frame, "TOP", 0, 44)

	local dx, dy = TILE_W + GAP, TILE_H + GAP
	for i, at in ipairs({ { 0, 0 }, { 0, dy }, { dx, 0 }, { 0, -dy }, { -dx, 0 } }) do
		tiles[i] = makeTile(i, at[1], at[2])
		ns.Buffs.Attach(tiles[i], ns.MEMBERS[i].unit)
	end

	-- Y, B, A, X where they are on the controller
	local places = { { 0, 45 }, { 50, 9 }, { 0, -27 }, { -50, 9 } }
	panes = {}
	for p = 1, 3 do
		local pane = newFrame("Frame", frame)
		pane:SetSize(PANE_W, PANE_H)
		if p == 1 then pane:SetPoint("TOP", frame, "BOTTOM", 0, -4)
		elseif p == 2 then pane:SetPoint("RIGHT", frame, "LEFT", -4, 0)
		else pane:SetPoint("LEFT", frame, "RIGHT", 4, 0) end
		for n, at in ipairs(places) do
			local i = (p - 1) * 4 + n
			cells[i] = makeCell(pane, i, at[1], at[2])
		end
		panes[p] = pane
	end
	for p, glyph in pairs({ [2] = "LT", [3] = "RT" }) do
		panes[p].hold = panes[p]:CreateTexture(nil, "OVERLAY")
		panes[p].hold:SetSize(24, 24)
		panes[p].hold:SetPoint("CENTER", p == 2 and -50 or 50, 45)
		ns.CK:SetGlyph(panes[p].hold, glyph)
	end
	frame.window = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	frame.window:SetPoint("BOTTOM", frame, "TOP", 0, 26)
	frame.mana = makeMana()

	local since = 0
	frame:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since < EVERY then return end
		since = 0
		View.Paint()
		ns.Secure.Check()
	end)
end

local function away(unit) return UnitIsDeadOrGhost(unit) or not UnitIsConnected(unit) end

local ROLES = { [Enum.LFGRole.Tank] = "roleicon-tiny-tank", [Enum.LFGRole.Healer] = "roleicon-tiny-healer",
	[Enum.LFGRole.Damage] = "roleicon-tiny-dps" }
local PRETEND_ROLES = { tank = Enum.LFGRole.Tank, damage = Enum.LFGRole.Damage, you = Enum.LFGRole.Healer }

local function drawRole(tile, role)
	local atlas = db.roles and role and ROLES[role]
	if atlas then tile.role:SetAtlas(atlas) end
	tile.role:SetShown(atlas and true or false)
end

local function live(tile, unit)
	if not UnitExists(unit) then return false end
	-- (hidden by the game: the one shown last stays)
	local role = UnitGroupRolesAssignedEnum(unit)
	if not issecretvalue(role) then drawRole(tile, role) end
	local _, class = UnitClass(unit)
	local color = class and RAID_CLASS_COLORS[class]
	if color then tile:SetStatusBarColor(color.r * 0.85, color.g * 0.85, color.b * 0.85) end
	tile.name:SetText(UnitName(unit))
	if away(unit) then
		tile:SetValue(0)
		tile.hp:SetText(UnitIsDeadOrGhost(unit) and "Dead" or "Offline")
		tile.hp:SetTextColor(0.6, 0.6, 0.6)
	else
		local c = healthCurves()
		tile:SetValue(UnitHealthPercent(unit, true, c.share))
		tile.hp:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, c.percent))
		tile.hp:SetTextColor(UnitHealthPercent(unit, true, c.color):GetRGB())
	end
	-- Too far for the first spell: faded, on red
	local first
	for i = 1, #ns.SLOTS do first = first or (spells[i] and spells[i].id and spells[i]) end
	local far = first and ns.CK.ConsumableWheel.OutOfRange(first.id, unit)
	tile:SetAlpha(far and 0.5 or 1)
	tile.bg:SetVertexColor(1, far and 0.2 or 1, far and 0.2 or 1)
	return true
end

local function pretend(tile, member)
	if not member then return false end
	local color, share = RAID_CLASS_COLORS[member.class], member.hp / member.max
	tile:SetStatusBarColor(color.r * 0.85, color.g * 0.85, color.b * 0.85)
	tile.name:SetText(member.note and "|cffff7060" .. member.note .. "|r" or member.name)
	drawRole(tile, PRETEND_ROLES[member.role])
	ns.Buffs.Pretend(tile, db.buffs and member or nil)
	tile:SetValue(share)
	tile.hp:SetText(member.dead and "Dead" or math.ceil(share * 100) .. "%")
	if member.dead then tile.hp:SetTextColor(0.6, 0.6, 0.6)
	elseif share < 0.5 then tile.hp:SetTextColor(1, 0.3, 0.2)
	else tile.hp:SetTextColor(1, 1, 1) end
	tile:SetAlpha(1)
	tile.bg:SetVertexColor(1, 1, 1)
	return true
end

function View.Paint()
	drawMana()
	local chosen, practice = ns.Secure.Selected(), ns.practice
	for i, tile in ipairs(tiles) do
		local here
		if practice then
			here = pretend(tile, practice.member(i))
		else
			ns.Buffs.Pretend(tile, nil)
			here = live(tile, ns.MEMBERS[i].unit)
		end
		if not here then
			-- Nobody there: only its direction, faint
			tile:SetValue(0)
			tile.name:SetText("")
			tile.hp:SetText("")
			tile.role:Hide()
			ns.Buffs.Pretend(tile, nil)
			tile:SetAlpha(0.3)
		end
		tile.chosen:SetShown(here and i == chosen)
	end
	-- The four that a press would cast now stand out
	-- (none of them while a window of the game has the buttons)
	local window = not setup and (ns.CK.Mapping:GameWindow() or practice and practice.window())
	local layer = ns.Secure.Layer()
	for p, pane in ipairs(panes) do
		pane:SetAlpha(window and 0.2 or (setup or p == layer) and 1 or 0.5)
	end
	-- (its file is marked for one game type: not sure it is always there)
	local rolls = GamepadGroupLootRollFrame and GamepadGroupLootRollFrame:IsShown()
	local alert = practice and practice.alert()
	if alert then
		frame.window:SetText(alert)
	elseif window then
		frame.window:SetText("|cffff7060A window has your buttons|r: touchpad / View to heal again")
	else
		frame.window:SetText(rolls and "Loot roll waiting: touchpad / View to choose" or "")
	end
	local now = GetTime()
	if frame.noteUntil and now > frame.noteUntil then
		frame.noteUntil = nil
		if not setup then frame.hint:SetText("") end
	end
	for _, c in ipairs(cells) do
		if c.pressedAt and now - c.pressedAt > 0.15 then
			c.pressedAt = nil
			c.press:Hide()
		end
	end
end

function View.Cooldowns()
	for i, c in ipairs(cells) do
		local duration = spells[i] and spells[i].id and C_Spell.GetSpellCooldownDuration(spells[i].id, true)
		if duration then c.cooldown:SetCooldownFromDurationObject(duration) else c.cooldown:Clear() end
	end
end

-- For the log: whether spell id's icon counts down, and what it says
local function yesNo(v, what)
	if issecretvalue(v) then return what .. " hidden" end
	return (v and "" or "no ") .. what
end

function View.CooldownState(id)
	for i, c in ipairs(cells) do
		if spells[i] and spells[i].id == id then
			local number = c.cooldown:GetCountdownFontString()
			return yesNo(c.cooldown:IsShown(), "swirl"), yesNo(number:IsShown(), "number"), number:GetText()
		end
	end
end

-- list: slot index -> { name, icon, rank, id }, id only for a spell
function View.SetSpells(list)
	spells = list
	for i, c in ipairs(cells) do
		local s = list[i]
		c.icon:SetTexture(s and s.icon or nil)
		c.label:SetText(s and (ns.ShortName(s.name) .. (s.rank and " " .. s.rank or "")) or "")
		c:SetShown(s ~= nil or setup)
	end
	View.Cooldowns()
end

-- What practice has no use for (now): grey. dead: slot index -> true
function View.Grey(dead)
	for i, c in ipairs(cells) do c.icon:SetDesaturated(dead[i] or false) end
end

-- A line above the party for a moment
function View.Note(text)
	frame.hint:SetText(text)
	frame.noteUntil = GetTime() + 2
end

function View.Press(i)
	local c = cells[i]
	c.pressedAt = GetTime()
	c.press:Show()
end

function View.Refresh()
	local on = ns.Secure.On()
	frame:SetShown(setup or on)
	ns.HideGroupWindow(on and db.hideGroup)
	ns.HideController(on and db.hideBar)
	if frame:IsShown() then
		ns.Buffs.Refresh(db.buffs and not ns.practice)
		View.Paint()
		View.Cooldowns()
	end
end

-- To drag it to its place and size it with the wheel
function View.Setup(on)
	setup = on
	frame.noteUntil = nil
	frame.hint:SetText(on and "Drag the party tiles; mouse wheel: size" or "")
	frame:EnableMouse(on)
	frame:EnableMouseWheel(on)
	for i, c in ipairs(cells) do
		c:SetShown(on or spells[i] ~= nil)
	end
	View.Refresh()
end

