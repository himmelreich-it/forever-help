-- The settings (/echeal): a big window in the way of Easy Controller's own,
-- driven with the pad or the mouse. Left: the twelve buttons as they lie on
-- the controller, and the options; right: your spells, macros and the game's
-- actions to put on them. Nothing has to be dragged from the spellbook.
--
-- The game's art, but none of its windows' code: while it is open the pad's
-- buttons are bound to a hidden button of ours, out of combat only, and given
-- back when it closes (the same way as the practice's loot roll).
local _, ns = ...

local Settings = {}
ns.Settings = Settings

local NAME = "EasyController_HealModeSettingsPad"
local W, H = 860, 572
local ROWS, ROW_H, LIST_W = 10, 38, 296
local ICON = 44
local KEYS = { PAD1 = "ok", PAD2 = "back", PAD3 = "empty", PADDUP = "up", PADDDOWN = "down", PADDLEFT = "left", PADDRIGHT = "right",
	PADLSHOULDER = "previous", PADRSHOULDER = "next", PAD4 = "nothing" }
local MODIFIERS = { "SHIFT-", "CTRL-", "ALT-" }

local window, catcher, done, db
local slots, rows, tabs, checks = {}, {}, {}, {}
local items = {} -- what the D-pad moves between on the left: { x, y, frame, run, slot }
local focus, chosen = 1, 1 -- the item, and the button (slot index) a pick goes to
local inList, at, first = false, 1, 1 -- the list has the D-pad; its row with the focus; the first one shown
local tab, list = 1, {}
local placing = false

local function newFrame(kind, parent, template, name)
	-- (a parent given to CreateFrame wakes the gamepad's navigation)
	local f = CreateFrame(kind, name, nil, template)
	f:SetParent(parent)
	return f
end

local function text(parent, font, s)
	local t = parent:CreateFontString(nil, "OVERLAY", font)
	t:SetJustifyH("LEFT")
	t:SetText(s or "")
	return t
end

local function atlas(parent, layer, name, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetAtlas(name)
	return t
end

-- A square of the game's gamepad action bar: slot, icon, border
local function squareIcon(parent, size)
	local f = newFrame("Button", parent)
	f:SetSize(size, size)
	atlas(f, "BACKGROUND", "gamepad-actionbar-slot-bg-empty"):SetAllPoints()
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetPoint("TOPLEFT", 3, -3)
	f.icon:SetPoint("BOTTOMRIGHT", -3, 3)
	local mask = f:CreateMaskTexture()
	mask:SetAtlas("SquareMask")
	mask:SetAllPoints(f.icon)
	f.icon:AddMaskTexture(mask)
	f.border = atlas(f, "OVERLAY", "gamepad-actionbar-squareslot-border-normal")
	f.border:SetAllPoints()
	return f
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function drawSlots()
	for i, s in ipairs(slots) do
		local is = ns.Content(i)
		s.icon:SetTexture(is and is.icon or nil)
		s.label:SetText(is and (ns.ShortName(is.name) .. (is.rank and " " .. is.rank or "")) or "|cff808080empty|r")
		s.border:SetAtlas(i == chosen and "gamepad-actionbar-squareslot-border-selected" or "gamepad-actionbar-squareslot-border-normal")
	end
end

local function drawList()
	local value = db.spells and db.spells[ns.SLOTS[chosen].id]
	first = math.max(1, math.min(first, #list - ROWS + 1))
	for n, row in ipairs(rows) do
		local e = list[first + n - 1]
		row:SetShown(e ~= nil)
		if e then
			row.head:SetText(e.header or "")
			row.line:SetShown(e.header ~= nil)
			row.square:SetShown(not e.header)
			row.square.icon:SetTexture(e.icon)
			row.name:SetText(e.name or "")
			row.note:SetText(e.note or "")
			row.name:SetPoint("LEFT", 48, e.note and 7 or 0)
			row.on:SetShown(e.value ~= nil and e.value == value)
			row.focus:SetShown(inList and first + n - 1 == at)
		end
	end
	window.none:SetShown(#list == 0)
	window.pages:SetText(#list > 0 and ("%d - %d of %d"):format(first, math.min(#list, first + ROWS - 1), #list) or "")
	for i, b in ipairs(tabs) do b:SetEnabled(i ~= tab) end
end

local function draw()
	if not window then return end
	drawSlots()
	drawList()
	for key, c in pairs(checks) do c:SetChecked(db[key]) end
	window.percent:SetText(math.floor(db.scale * 100 + 0.5) .. "%")
	window.tell:SetText(({ off = "Nobody", party = "Party", say = "Say" })[db.tell])
	for i, item in ipairs(items) do item.glow:SetShown(not inList and i == focus) end
	local slot = ns.SLOTS[chosen]
	ns.CK:SetGlyph(window.forGlyph, slot.glyph)
	window.forText:SetText("Put on" .. (slot.layer == 2 and " L2 / LT +" or slot.layer == 3 and " R2 / RT +" or ""))
	window.verb:SetText(inList and "Put it there" or "Choose")
	window.verbBack:SetText(inList and "Back to the buttons" or "Close")
end

function Settings.Refresh() if window and window:IsShown() then draw() end end

---------------------------------------------------------------------------
-- Moving about
---------------------------------------------------------------------------
-- Row i of the list, or the next that is no title, seen from it by step
local function goTo(i, step)
	while list[i] and list[i].header do i = i + step end
	if not list[i] then return end
	at = i
	if at < first then first = (list[at - 1] and list[at - 1].header) and at - 1 or at end
	if at > first + ROWS - 1 then first = at - ROWS + 1 end
end

local function setTab(n)
	tab = (n - 1) % #ns.TABS + 1
	list = ns.List(tab)
	at, first = 1, 1
	goTo(1, 1)
end

local function pickSlot(i)
	chosen, focus, inList = i, i, true
	-- Its content is the row to start on
	local value = db.spells and db.spells[ns.SLOTS[i].id]
	for n, e in ipairs(list) do if e.value and e.value == value then return goTo(n, 1) end end
end

local function put(entry)
	if not entry or not entry.value then return end
	ns.SetSpell(chosen, entry.value)
	inList, focus = false, chosen
end

-- The nearest item that way; sideways counts double
local function move(dx, dy)
	local from, best, least = items[focus], nil, nil
	for i, item in ipairs(items) do
		local x, y = item.x - from.x, item.y - from.y
		local along, aside = x * dx + y * dy, math.abs(x * dy) + math.abs(y * dx)
		if along > 5 then
			local far = along + 2 * aside
			if not least or far < least then best, least = i, far end
		end
	end
	if best then focus = best elseif dx > 0 then inList = true end
end

local STEP = { up = -1, down = 1, left = -ROWS, right = ROWS }
local WAY = { up = { 0, 1 }, down = { 0, -1 }, left = { -1, 0 }, right = { 1, 0 } }

function Settings.Pad(action)
	if placing then
		if action == "ok" or action == "back" then Settings.Place(false) end
		return
	end
	if action == "previous" or action == "next" then
		setTab(tab + (action == "next" and 1 or -1))
	elseif action == "back" then
		if not inList then return Settings.Show(false) end
		inList = false
	elseif inList and STEP[action] then
		local step = STEP[action]
		goTo(math.max(1, math.min(#list, at + step)), step > 0 and 1 or -1)
	elseif inList and action == "ok" then
		put(list[at])
	elseif WAY[action] then
		move(WAY[action][1], WAY[action][2])
		if items[focus].slot then chosen = items[focus].slot end
	elseif action == "ok" then
		items[focus].run()
	elseif action == "empty" and (inList or items[focus].slot) then
		ns.SetSpell(chosen, false)
	end
	-- (closed, or moving the display, by what was pressed)
	if window:IsShown() then draw() end
end

local function bind(on)
	ClearOverrideBindings(catcher)
	if not on then return end
	for key, action in pairs(KEYS) do
		SetOverrideBindingClick(catcher, true, key, NAME, action)
		for _, mod in ipairs(MODIFIERS) do SetOverrideBindingClick(catcher, true, mod .. key, NAME, "nothing") end
	end
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function inset(x, y, w, h)
	local f = newFrame("Frame", window, "InsetFrameTemplate")
	f:SetPoint("TOPLEFT", x, y)
	f:SetSize(w, h)
	return f
end

local function button(parent, w, label, run)
	local b = newFrame("Button", parent, "UIPanelButtonTemplate")
	b:SetSize(w, 26)
	b:SetText(label)
	b:SetScript("OnClick", run)
	return b
end

-- One more thing for the D-pad; x, y: its middle in the window
local function item(frame, x, y, run, slot)
	local glow = frame:CreateTexture(nil, "OVERLAY", nil, 7)
	glow:SetAtlas("gamepad-actionbar-fx-squareglw")
	glow:SetPoint("TOPLEFT", -5, 5)
	glow:SetPoint("BOTTOMRIGHT", 5, -5)
	items[#items + 1] = { x = x, y = y, run = run, slot = slot, glow = glow }
end

local function buildSlots()
	local places = { { 0, 62 }, { 52, 2 }, { 0, -58 }, { -52, 2 } }
	for layer = 1, 3 do
		-- L2, alone, R2 from left to right
		local cx = ({ 265, 100, 430 })[layer]
		local head = text(window, "GameFontNormal", ({ "On its own", "held", "held" })[layer])
		head:SetPoint("CENTER", window, "TOPLEFT", cx + (layer > 1 and 14 or 0), -66)
		if layer > 1 then
			local glyph = window:CreateTexture(nil, "OVERLAY")
			glyph:SetSize(26, 26)
			glyph:SetPoint("RIGHT", head, "LEFT", -4, 0)
			ns.CK:SetGlyph(glyph, layer == 2 and "LT" or "RT")
		end
		for face, p in ipairs(places) do
			local i = (layer - 1) * 4 + face
			local x, y = cx + p[1], -182 + p[2]
			local s = squareIcon(window, ICON)
			s:SetPoint("CENTER", window, "TOPLEFT", x, y)
			s.label = text(s, "GameFontHighlightSmall")
			s.label:SetPoint("TOP", s, "BOTTOM", 0, -1)
			s.label:SetWidth(60)
			s.label:SetMaxLines(2)
			s.label:SetJustifyH("CENTER")
			local glyph = s:CreateTexture(nil, "OVERLAY", nil, 5)
			glyph:SetSize(20, 20)
			glyph:SetPoint("CENTER", s, "TOPLEFT", 3, -3)
			ns.CK:SetGlyph(glyph, ns.SLOTS[i].glyph)
			s:RegisterForClicks("AnyUp")
			s:SetScript("OnReceiveDrag", function() ns.Drop(i) draw() end)
			s:SetScript("OnClick", function(_, mouse)
				if mouse == "RightButton" then ns.SetSpell(i, false) elseif not ns.Drop(i) then pickSlot(i) end
				draw()
			end)
			slots[i] = s
		end
	end
	for i, s in ipairs(slots) do
		local layer, face = ns.SLOTS[i].layer, ns.SLOTS[i].face
		item(s, ({ 265, 100, 430 })[layer] + places[face][1], -182 + places[face][2], function() pickSlot(i) end, i)
	end
end

local function buildOptions()
	local function check(x, y, key, label)
		local c = newFrame("CheckButton", window, "MinimalCheckboxTemplate")
		c:SetPoint("TOPLEFT", x, y)
		text(c, "GameFontHighlight", label):SetPoint("LEFT", c, "RIGHT", 6, 0)
		local function run()
			db[key] = not db[key]
			ns.View.Refresh()
			draw()
		end
		c:SetScript("OnClick", run)
		checks[key] = c
		item(c, x + 15, y - 14, run)
	end
	check(22, -344, "roles", "Show group roles (tank, healer, damage)")
	check(370, -344, "mana", "Your mana bar")
	check(370, -376, "buffs", "Blessing and Oath")
	check(22, -376, "hideGroup", "Hide the group window while healing mode is on")
	check(22, -408, "hideBar", "Hide the controller's action bar while healing mode is on")

	text(window, "GameFontHighlight", "Size of the display"):SetPoint("TOPLEFT", 28, -451)
	local function size(change)
		return function() ns.View.SetPlace(db.x, db.y, db.scale + change) draw() end
	end
	local smaller, bigger = button(window, 30, "-", size(-0.05)), button(window, 30, "+", size(0.05))
	smaller:SetPoint("TOPLEFT", 170, -445)
	bigger:SetPoint("TOPLEFT", 254, -445)
	item(smaller, 185, -458, size(-0.05))
	item(bigger, 269, -458, size(0.05))
	-- Who hears that you are out of mana: a press goes on to the next choice
	text(window, "GameFontHighlight", "Out of mana, tell"):SetPoint("TOPLEFT", 308, -451)
	local function tell()
		db.tell = db.tell == "off" and "party" or db.tell == "party" and "say" or "off"
		draw()
	end
	window.tell = button(window, 90, "", tell)
	window.tell:SetPoint("TOPLEFT", 430, -445)
	item(window.tell, 475, -458, tell)
	window.percent = text(window, "GameFontNormal")
	window.percent:SetPoint("CENTER", window, "TOPLEFT", 227, -458)

	local x = 22
	for _, b in ipairs({ { "Move the display", function() Settings.Place(true) end }, { "Make the macro", ns.MakeMacro },
		{ "Empty this button", function() ns.SetSpell(chosen, false) draw() end } }) do
		button(window, 156, b[1], b[2]):SetPoint("TOPLEFT", x, -488)
		x = x + 164
	end
	-- (emptying is a button of the pad's)
	local placeIt, makeIt = newFrame("Frame", window), newFrame("Frame", window)
	for n, f in ipairs({ placeIt, makeIt }) do
		f:SetSize(156, 26)
		f:SetPoint("TOPLEFT", 22 + (n - 1) * 164, -488)
	end
	item(placeIt, 100, -501, function() Settings.Place(true) end)
	item(makeIt, 264, -501, ns.MakeMacro)
end

local function buildList()
	local x = 540
	window.forText = text(window, "GameFontNormal")
	window.forText:SetPoint("TOPLEFT", x + 6, -40)
	window.forGlyph = window:CreateTexture(nil, "OVERLAY")
	window.forGlyph:SetSize(24, 24)
	window.forGlyph:SetPoint("LEFT", window.forText, "RIGHT", 4, 0)
	for i, t in ipairs(ns.TABS) do
		tabs[i] = button(window, 98, t[1], function() setTab(i) draw() end)
		tabs[i]:SetPoint("TOPLEFT", x + (i - 1) * 100, -62)
	end
	local area = newFrame("Frame", window)
	area:SetPoint("TOPLEFT", x, -92)
	area:SetSize(LIST_W, ROWS * ROW_H)
	area:EnableMouseWheel(true)
	area:SetScript("OnMouseWheel", function(_, turn)
		first = first - 3 * turn
		draw()
	end)
	for n = 1, ROWS do
		local row = newFrame("Button", area)
		row:SetSize(LIST_W, ROW_H)
		row:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
		row.focus = atlas(row, "BACKGROUND", "Options_List_Active")
		row.focus:SetAllPoints()
		local hover = atlas(row, "HIGHLIGHT", "Options_List_Hover")
		hover:SetAllPoints()
		row.head = text(row, "GameFontNormal")
		row.head:SetPoint("BOTTOMLEFT", 6, 8)
		row.line = atlas(row, "ARTWORK", "spellbook-divider")
		row.line:SetPoint("BOTTOMLEFT", 2, 2)
		row.line:SetPoint("BOTTOMRIGHT", -2, 2)
		row.line:SetHeight(4)
		row.square = squareIcon(row, 34)
		row.square:SetPoint("LEFT", 6, 0)
		row.square:EnableMouse(false)
		row.name = text(row, "GameFontHighlight")
		row.name:SetPoint("LEFT", 48, 0)
		row.name:SetWidth(LIST_W - 76)
		row.name:SetWordWrap(false)
		row.note = text(row, "GameFontDisableSmall")
		row.note:SetPoint("LEFT", 48, -9)
		row.on = atlas(row, "OVERLAY", "checkmark-minimal")
		row.on:SetSize(20, 20)
		row.on:SetPoint("RIGHT", -6, 0)
		row:SetScript("OnClick", function()
			local e = list[first + n - 1]
			if not e or e.header then return end
			at = first + n - 1
			put(e)
			draw()
		end)
		rows[n] = row
	end
	window.none = text(window, "GameFontDisable", "Nothing here yet.")
	window.none:SetPoint("TOPLEFT", x + 10, -110)
	window.pages = text(window, "GameFontDisableSmall")
	window.pages:SetPoint("TOPLEFT", x + 6, -482)
end

local function buildFooter()
	local x = 16
	for _, h in ipairs({ { "A", "verb", 150 }, { "B", "verbBack", 170 }, { "X", nil, 110, "Empty" },
		{ "LB", nil, 30 }, { "RB", nil, 130, "Other list" } }) do
		local glyph = window:CreateTexture(nil, "OVERLAY")
		glyph:SetSize(24, 24)
		glyph:SetPoint("BOTTOMLEFT", x, 10)
		ns.CK:SetGlyph(glyph, h[1])
		local t = text(window, "GameFontHighlight", h[4])
		t:SetPoint("LEFT", glyph, "RIGHT", 5, 0)
		if h[2] then window[h[2]] = t end
		x = x + h[3]
	end
	text(window, "GameFontDisableSmall", "Mouse: right-click empties a button"):SetPoint("BOTTOMRIGHT", -16, 16)
end

local function build()
	catcher = newFrame("Button", UIParent, nil, NAME)
	catcher:RegisterForClicks("AnyDown")
	catcher:SetScript("OnClick", function(_, action) Settings.Pad(action) end)

	window = newFrame("Frame", UIParent, "DefaultPanelTemplate")
	window:Hide()
	window:SetSize(W, H)
	window:SetPoint("CENTER")
	window:SetFrameStrata("HIGH")
	window:SetTitle("Healing Mode")
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", window.StopMovingOrSizing)
	local close = newFrame("Button", window, "UIPanelCloseButtonNoScripts")
	close:SetPoint("TOPRIGHT", 1, 0)
	close:SetScript("OnClick", function() Settings.Show(false) end)
	inset(10, -28, 520, 302)
	inset(10, -334, 520, 190)
	inset(534, -28, 316, 496)
	buildSlots()
	buildOptions()
	buildList()
	buildFooter()

	done = button(UIParent, 120, "Done", function() Settings.Place(false) end)
	done:SetPoint("CENTER", 0, -40)
	done:SetFrameStrata("DIALOG")
	done:Hide()
end

function Settings.Build(saved) db = saved end

function Settings.IsShown() return window and (placing or window:IsShown()) or false end

-- The display in its place, to be dragged; the window is away meanwhile
function Settings.Place(on)
	placing = on
	window:SetShown(not on)
	done:SetShown(on)
	ns.View.Setup(on)
	if not on then draw() end
end

function Settings.Show(on)
	if not window then
		if not on then return end
		build()
	end
	if placing then Settings.Place(false) end
	if on then
		inList, focus, chosen = false, 1, 1
		setTab(tab)
	end
	window:SetShown(on)
	bind(on)
	if on then draw() else ns.Secure.Rebind() end
end
