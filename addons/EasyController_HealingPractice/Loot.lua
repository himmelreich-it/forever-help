-- A pretend loot roll in the middle of the fight, with the buttons of the
-- game's own (GroupLootFrame.lua, GamepadGroupLootRollFrame): it shows without
-- taking your buttons; touchpad / View (PADBACK) gives them to it and back;
-- A need, X greed, B pass, the D-pad to another item; after the last one they
-- go back by themselves. The game's own window can't be used: opened by an
-- addon it would taint the gamepad code.
-- Its keys lie over those of healing mode, which come back when they are
-- cleared. Out of combat only, as all of the practice.
local _, ns = ...

local Loot = {}
ns.Loot = Loot

local NAME = "EasyController_HealingPracticeLoot"
local SECONDS = 30
local BLINK = 4 -- seconds a new one blinks: the game's comes silently, at the edge of the screen
local WIDTH, ROW = 320, 46
local TOP, FOOT = 28, 36
-- (made up)
local ITEMS = { "Mace of Late Heals", "Boots of Standing in Fire", "Ring of the Empty Mana Bar", "Cloak of Lost Aggro",
	"Helm of One More Pull", "Gloves of Ninja Looting", "Belt of the Patient Healer" }
local KEYS = { PAD1 = "need", PAD3 = "greed", PAD2 = "pass", PADDUP = "up", PADDDOWN = "down" }
local BLOCKED = { "PAD4", "PADDLEFT", "PADDRIGHT", "PADLSHOULDER" }
local MODIFIERS = { "SHIFT-", "CTRL-", "ALT-" }

local window, catcher
local rows = {}
local items = {} -- { name, left }
local chosen = 1
local focused = false
local age = 0
local stats

local function newFrame(kind, parent, name, template)
	local f = CreateFrame(kind, name, nil, template)
	f:SetParent(parent)
	return f
end

local function draw()
	window:SetShown(#items > 0)
	window:SetHeight(TOP + #items * ROW + FOOT)
	window.edge:SetShown(focused or (age < BLINK and age % 0.6 < 0.4))
	for i, row in ipairs(rows) do
		local item = items[i]
		row:SetShown(item ~= nil)
		if item then
			row.name:SetText(item.name)
			row:SetValue(item.left / SECONDS)
			row.mark:SetShown(focused and i == chosen)
		end
	end
	for _, part in ipairs(window.choices) do part:SetShown(focused) end
	window.help:SetText(focused and "" or "Touchpad / View to choose")
end

local function bind()
	ClearOverrideBindings(catcher)
	if #items == 0 then return end
	SetOverrideBindingClick(catcher, true, "PADBACK", NAME, "toggle")
	if not focused then return end
	for key, action in pairs(KEYS) do
		SetOverrideBindingClick(catcher, true, key, NAME, action)
		for _, mod in ipairs(MODIFIERS) do SetOverrideBindingClick(catcher, true, mod .. key, NAME, "nothing") end
	end
	for _, key in ipairs(BLOCKED) do
		SetOverrideBindingClick(catcher, true, key, NAME, "nothing")
		for _, mod in ipairs(MODIFIERS) do SetOverrideBindingClick(catcher, true, mod .. key, NAME, "nothing") end
	end
end

local function gone(i)
	table.remove(items, i)
	if chosen > i or chosen > #items then chosen = math.max(1, chosen - 1) end
	if #items == 0 then focused = false end
	bind()
end

local function press(action)
	if #items == 0 then return end
	if action == "toggle" then
		focused = not focused
		bind()
	elseif focused and action == "up" then
		chosen = math.max(1, chosen - 1)
	elseif focused and action == "down" then
		chosen = math.min(#items, chosen + 1)
	elseif focused and (action == "need" or action == "greed" or action == "pass") then
		stats.rolled[#stats.rolled + 1] = SECONDS - items[chosen].left
		gone(chosen)
	end
	draw()
end

local function build()
	catcher = newFrame("Button", UIParent, NAME)
	catcher:RegisterForClicks("AnyDown")
	catcher:SetScript("OnClick", function(_, action) press(action) end)
	window = newFrame("Frame", UIParent, nil, "DefaultPanelTemplate")
	window:SetTitle("Loot Rolls (practice)")
	window:SetSize(WIDTH, 100)
	window:SetFrameStrata("HIGH")
	-- (where the game's is)
	window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
	window.edge = window:CreateTexture(nil, "BACKGROUND", nil, -8)
	window.edge:SetPoint("TOPLEFT", -3, 3)
	window.edge:SetPoint("BOTTOMRIGHT", 3, -3)
	window.edge:SetColorTexture(1, 0.85, 0.2, 1)
	for i = 1, 2 do
		local row = newFrame("StatusBar", window)
		row:SetSize(WIDTH - 74, 10)
		row:SetPoint("TOPLEFT", 60, -TOP - 28 - (i - 1) * ROW)
		row:SetStatusBarTexture("ui-castingbar-filling-standard")
		local under = row:CreateTexture(nil, "BACKGROUND")
		under:SetAtlas("ui-castingbar-background")
		under:SetAllPoints()
		local icon = row:CreateTexture(nil, "ARTWORK")
		icon:SetSize(34, 34)
		icon:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT", -8, -3)
		icon:SetTexture(134400)
		local edge = row:CreateTexture(nil, "OVERLAY")
		edge:SetAtlas("loottoast-itemborder-green")
		edge:SetPoint("TOPLEFT", icon, -4, 4)
		edge:SetPoint("BOTTOMRIGHT", icon, 4, -4)
		row:SetMinMaxValues(0, 1)
		row.mark = row:CreateTexture(nil, "BACKGROUND", nil, -1)
		row.mark:SetAtlas("Options_List_Active")
		row.mark:SetPoint("TOPLEFT", -50, 24)
		row.mark:SetPoint("BOTTOMRIGHT", 6, -6)
		row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.name:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, 4)
		row.name:SetTextColor(0.12, 1, 0)
		rows[i] = row
	end
	window.help = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	window.help:SetPoint("BOTTOM", 0, 12)
	-- Need, greed, pass: the button and the game's own sign for it
	window.choices = {}
	for i, c in ipairs({ { "A", "need", "Need" }, { "X", "greed", "Greed" }, { "B", "pass", "Pass" } }) do
		local glyph = window:CreateTexture(nil, "OVERLAY")
		glyph:SetSize(20, 20)
		glyph:SetPoint("BOTTOMLEFT", 16 + (i - 1) * 100, 9)
		_G.ControllerKeyboard:SetGlyph(glyph, c[1])
		local sign = window:CreateTexture(nil, "OVERLAY")
		sign:SetSize(20, 20)
		sign:SetPoint("LEFT", glyph, "RIGHT", 2, 0)
		sign:SetAtlas("lootroll-toast-icon-" .. c[2] .. "-up")
		local label = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		label:SetPoint("LEFT", sign, "RIGHT", 2, 0)
		label:SetText(c[3])
		for _, part in ipairs({ glyph, sign, label }) do window.choices[#window.choices + 1] = part end
	end
end

-- One or two items to roll for. into: { rolled = { seconds }, missed, away }
function Loot.Show(into, random)
	if #items > 0 or InCombatLockdown() then return end
	if not window then build() end
	stats, chosen, focused, age = into, 1, false, 0
	local first = random(#ITEMS)
	for i = 1, random(2) do items[i] = { name = ITEMS[(first + i - 2) % #ITEMS + 1], left = SECONDS } end
	bind()
	draw()
	PlaySound(SOUNDKIT.UI_BONUS_LOOT_ROLL_START)
end

-- For the log: whether it can be seen, how solid, and its place on the screen
function Loot.Where()
	if not window then return "none" end
	local x, y, w, h = window:GetRect()
	return tostring(window:IsVisible()), window:GetEffectiveAlpha(), window:GetEffectiveScale(),
		("%d,%d %dx%d"):format(x or -1, y or -1, w or -1, h or -1)
end

function Loot.Step(elapsed)
	if #items == 0 then return end
	age = age + elapsed
	if focused then stats.away = stats.away + elapsed end
	for i = #items, 1, -1 do
		items[i].left = items[i].left - elapsed
		if items[i].left <= 0 then
			stats.missed = stats.missed + 1
			gone(i)
		end
	end
	draw()
end

function Loot.Hide()
	if not window then return end
	wipe(items)
	focused = false
	bind()
	draw()
end

function Loot.Waiting() return #items > 0 end
function Loot.Focused() return focused end
