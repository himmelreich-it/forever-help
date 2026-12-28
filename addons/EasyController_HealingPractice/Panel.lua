-- The practice panel: the boss with its cast bar, the pretend party (the wheel
-- is closed most of the time, as in a real group), then the summary. A plain
-- frame: drag it with the mouse; its place is kept. The buttons to choose a
-- fight are on it too, plain ones: the game's own menus (MenuUtil) must not be
-- opened by an addon in gamepad mode. Closing one switches the gamepad action
-- bar from the addon's code, and the game then refuses its own interact key
-- (SetPreferredGamepadInteractTarget) until a /reload; seen in game.
local _, ns = ...

local WIDTH, ROW, GAP = 280, 26, 3
local TOP, SIDE = 32, 12 -- the window's border: its title, its sides
-- (the game's raid frames)
local BAR, BAR_BG = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill", "Interface\\RaidFrame\\Raid-Bar-Hp-Bg"
local panel

-- The gamepad's smart navigation watches CreateFrame calls that give a parent
-- and would run on from our (tainted) code; a parent set afterwards it doesn't
-- see (Easy Controller's CK.NewFrame does the same)
local function newFrame(kind, parent, template)
	local f = CreateFrame(kind, nil, nil, template)
	f:SetParent(parent)
	return f
end

local function bar(parent, height, r, g, b)
	local s = newFrame("StatusBar", parent)
	s:SetHeight(height)
	s:SetStatusBarTexture(BAR)
	s:SetStatusBarColor(r, g, b)
	s:SetMinMaxValues(0, 1)
	local bg = s:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetTexture(BAR_BG)
	s.left = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s.left:SetPoint("LEFT", 6, 0)
	s.right = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s.right:SetPoint("RIGHT", -6, 0)
	return s
end

local function button(parent, width, text, onClick)
	local b = newFrame("Button", parent, "UIPanelButtonTemplate")
	b:SetSize(width, 24)
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	-- Chosen: ticked, the others dimmed
	b.chosen = b:CreateTexture(nil, "OVERLAY")
	b.chosen:SetAtlas("checkmark-minimal")
	b.chosen:SetSize(14, 14)
	b.chosen:SetPoint("TOPRIGHT", 0, 2)
	b.chosen:Hide()
	return b
end

local FIGHTS = { { "boss", "Boss" }, { "adds", "Adds" }, { "pulls", "Pulls" }, { "wipe", "Wipe" } }
local EXTRAS = { { "fire", "Moving" }, { "delays", "Delays" }, { "loot", "Loot rolls" } } -- each on or off
local LEVELS = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }

-- What shows now: the boss and the party once there is a fight; the levels
-- while none is running; the button that starts or stops it
local function layout()
	local running, fight = ns.Running(), ns.fight ~= nil
	panel.boss:SetShown(fight)
	panel.cast:SetShown(fight)
	for _, row in ipairs(panel.rows) do row:SetShown(fight) end
	local y = fight and TOP + 24 + 20 + 8 + 5 * (ROW + GAP) + 5 or TOP
	panel.text:ClearAllPoints()
	panel.text:SetPoint("TOPLEFT", SIDE, -y)
	panel.text:SetPoint("RIGHT", -SIDE, 0)
	local text = panel.text:GetText()
	if text and text ~= "" then y = y + panel.text:GetStringHeight() + 8 end
	for _, row in ipairs({ { panel.fights, FIGHTS, "fight" }, { panel.levels, LEVELS, "difficulty" }, { panel.extras, EXTRAS } }) do
		local buttons, choices, key = row[1], row[2], row[3]
		for i, b in ipairs(buttons) do
			b:SetShown(not running)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", SIDE + (i - 1) * (WIDTH / #choices), -y)
			local value = choices[i][1]
			local chosen
			if key then chosen = ns.db[key] == value else chosen = ns.db[value] end
			b.chosen:SetShown(chosen)
			b:SetAlpha(chosen and 1 or 0.65)
		end
		if not running then y = y + 28 end
	end
	panel.go:ClearAllPoints()
	panel.go:SetPoint("TOPLEFT", SIDE, -y)
	panel.go:SetText(running and "Stop" or "Start the fight")
	panel:SetHeight(y + 24 + 12)
end

local function place()
	local p = ns.db.point
	panel:ClearAllPoints()
	panel:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function build()
	panel = newFrame("Frame", UIParent, "DefaultPanelTemplate")
	panel:Hide()
	panel:SetSize(WIDTH + 2 * SIDE, 250)
	panel:SetTitle("Healing Practice")
	panel:SetClampedToScreen(true)
	panel:SetMovable(true)
	panel:EnableMouse(true)
	panel:RegisterForDrag("LeftButton")
	panel:SetScript("OnDragStart", panel.StartMoving)
	panel:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relative, x, y = self:GetPoint(1)
		ns.db.point = { point, relative, x, y }
	end)
	local close = newFrame("Button", panel, "UIPanelCloseButtonNoScripts")
	close:SetPoint("TOPRIGHT", 1, 0)
	close:SetScript("OnClick", function() ns.TogglePanel() end)

	panel.boss = bar(panel, 22, 0.75, 0.1, 0.1)
	panel.boss:SetPoint("TOPLEFT", SIDE, -TOP)
	panel.boss:SetPoint("RIGHT", -SIDE, 0)
	-- The game's cast bar
	panel.cast = newFrame("StatusBar", panel)
	panel.cast:SetHeight(16)
	panel.cast:SetStatusBarTexture("ui-castingbar-filling-standard")
	panel.cast:SetMinMaxValues(0, 1)
	local under = panel.cast:CreateTexture(nil, "BACKGROUND")
	under:SetAtlas("ui-castingbar-background")
	under:SetAllPoints()
	local edge = panel.cast:CreateTexture(nil, "OVERLAY")
	edge:SetAtlas("ui-castingbar-frame")
	edge:SetPoint("TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", 1, -1)
	panel.cast.left = panel.cast:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panel.cast.left:SetPoint("CENTER")
	panel.cast:SetPoint("TOPLEFT", panel.boss, "BOTTOMLEFT", 0, -4)
	panel.cast:SetPoint("RIGHT", -SIDE, 0)
	panel.rows = {}
	for i = 1, 5 do
		local row = bar(panel, ROW, 1, 1, 1)
		row:SetPoint("TOPLEFT", panel.cast, "BOTTOMLEFT", 0, -8 - (i - 1) * (ROW + GAP))
		row:SetPoint("RIGHT", -SIDE, 0)
		-- The one your heal is on its way to
		row.mark = row:CreateTexture(nil, "ARTWORK", nil, 2)
		row.mark:SetAllPoints()
		row.mark:SetColorTexture(1, 1, 1, 0.25)
		row.mark:Hide()
		row.heal = row:CreateFontString(nil, "OVERLAY", "GameFontGreenSmall")
		row.heal:SetPoint("RIGHT", -46, 0)
		panel.rows[i] = row
	end
	panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	panel.text:SetJustifyH("LEFT")
	panel.text:SetSpacing(2)
	local function choose(choices, key)
		local buttons = {}
		for i, choice in ipairs(choices) do
			buttons[i] = button(panel, WIDTH / #choices - 2, choice[2], function()
				if key then ns.db[key] = choice[1] else ns.db[choice[1]] = not ns.db[choice[1]] end
				layout()
			end)
		end
		return buttons
	end
	panel.fights, panel.levels, panel.extras = choose(FIGHTS, "fight"), choose(LEVELS, "difficulty"), choose(EXTRAS)
	panel.go = button(panel, WIDTH, "", function()
		if ns.Running() then ns.Stop("by you") else ns.Start() end
	end)
	panel:SetScript("OnUpdate", function(_, elapsed) ns.OnUpdate(elapsed) end)
	place()
end

-- Opened to choose a fight; closed, a running one stops
function ns.TogglePanel()
	if not panel then build() end
	if panel:IsShown() then
		ns.Stop("closed")
		panel:Hide()
	else
		layout()
		panel:Show()
	end
end

-- A fight starts
function ns.StartPanel()
	if not panel then build() end
	for _, row in ipairs(panel.rows) do
		row.healedAt = nil
		row.heal:SetText("")
		row.mark:Hide()
	end
	layout()
	panel:Show()
end

function ns.SetPanelText(text)
	if not panel then return end
	if panel.text:GetText() == text then return end
	panel.text:SetText(text)
	layout()
end

function ns.ShowHeal(i, healed, crit)
	local row = panel and panel.rows[i]
	if not row then return end
	row.heal:SetText("+" .. healed .. (crit and "!" or ""))
	row.healedAt = GetTime()
end

function ns.MarkRow(i)
	for n, row in ipairs(panel and panel.rows or {}) do row.mark:SetShown(n == i) end
end

function ns.DrawPanel(fight)
	local boss, cast = panel.boss, fight.cast
	boss:SetValue(fight.boss.hp)
	boss.left:SetText(fight.boss.name)
	boss.right:SetText(math.ceil(fight.boss.hp * 100) .. "%")
	panel.cast:SetValue(cast and math.min(1, (fight.time - cast.starts) / (cast.ends - cast.starts)) or 0)
	panel.cast.left:SetText(cast and cast.name or "")
	local now = GetTime()
	for i, row in ipairs(panel.rows) do
		local m = fight.members[i]
		local color = RAID_CLASS_COLORS[m.class]
		row:SetValue(m.hp / m.max)
		row:SetStatusBarColor(color.r * 0.8, color.g * 0.8, color.b * 0.8)
		local note = fight:Note(i)
		row.left:SetText(m.name .. (m.role == "tank" and " (tank)" or "") .. (note and "  |cffff7060" .. note .. "|r" or ""))
		row.right:SetText(m.dead and "Dead" or math.ceil(100 * m.hp / m.max) .. "%")
		if row.healedAt then
			local left = 1.5 - (now - row.healedAt)
			row.heal:SetAlpha(math.max(0, math.min(1, left)))
			if left <= 0 then row.healedAt = nil end
		end
	end
end
