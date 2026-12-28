-- The herb list as a small see-through panel, used when ForeverCore (SkillUp) is not there to
-- give us a tracker section (Tracker.lua). One line per herb with
-- "have/need Herb", as in the tracker section: orange while short, green once covered.
-- Click the title to fold it to one line; drag the title to move it.
-- Only the title takes the mouse, so clicks on the list go through to the world.
--
-- Questie: with "Dock under Questie's tracker" on (the default), the panel hangs below Questie's
-- quest list while that list is shown, and moves and grows with it; it can't be dragged then.
-- Questie has no API for tracker sections, so the list is found by its frame name
-- (Questie_BaseFrame, Modules/Tracker/TrackerBaseFrame.lua), as SkillUp's ForeverCore finds it.
-- Questie builds it a few seconds after login, so we look for it for a minute.

local _, ns = ...

local Window = {}
ns.Window = Window

local WIDTH = 190
local ROW = 16
local PAD = 6
local frame, title, body
local lines = {}
local hooked -- the Questie list we hooked
local FIND_EVERY, FIND_FOR = 2, 60

-- Questie's quest list when docking is on and the list is on screen.
local function questie()
	if not ns.db.dockQuestie then return nil end
	local list = rawget(_G, "Questie_BaseFrame")
	if type(list) == "table" and list.IsShown and list:IsShown() then return list end
	return nil
end

local function place()
	if not frame or frame.moving then return end -- being dragged: leave it
	frame:ClearAllPoints()
	local list = questie()
	if list then
		-- Questie's list can be narrower than the panel (folded), so on the right half of the
		-- screen line up the right edges: the panel then grows to the left, not off the screen.
		local x = list:GetCenter()
		local side = "LEFT"
		if x and x * list:GetEffectiveScale() > UIParent:GetCenter() * UIParent:GetEffectiveScale() then
			side = "RIGHT"
		end
		frame:SetPoint("TOP" .. side, list, "BOTTOM" .. side, 0, -4)
	else
		local pos = ns.db.pos or { x = 20, y = -200 }
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", pos.x, pos.y)
	end
end

-- Follow the list being shown and hidden (no quests tracked, Questie's tracker turned off).
local function hookQuestie()
	local list = rawget(_G, "Questie_BaseFrame")
	if hooked or type(list) ~= "table" or not list.HookScript then return false end
	hooked = list
	list:HookScript("OnShow", place)
	list:HookScript("OnHide", place)
	place()
	return true
end

local GREEN, ORANGE, GREY = "|cff40ff40", "|cffffa040", "|cff9d9d9d"

local function line(i)
	local l = lines[i]
	if l then return l end
	l = CreateFrame("Frame", nil, body)
	l:SetSize(WIDTH - 2 * PAD, ROW)
	l:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
	l.icon = l:CreateTexture(nil, "ARTWORK")
	l.icon:SetSize(14, 14)
	l.icon:SetPoint("LEFT")
	l.name = l:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	l.name:SetPoint("LEFT", l.icon, "RIGHT", 4, 0)
	l.name:SetPoint("RIGHT")
	l.name:SetJustifyH("LEFT")
	l.name:SetWordWrap(false)
	lines[i] = l
	return l
end

local function render()
	local state, err = ns.compute()
	local fold = ns.db.folded and "+" or "-"
	local items = {}
	if not state then
		title:SetText(fold .. " Herbs")
		items[1] = { text = ORANGE .. err .. "|r" }
	else
		title:SetText(("%s Herbs %d-%d"):format(fold, state.alchemy.rank, state.plan.to))
		local done = {}
		for _, r in ipairs(state.rows) do
			if r.kind == "herb" then
				local count = ("%d/%d"):format(r.have, r.need)
				if r.missing > 0 then
					items[#items + 1] = { id = r.id, text = ORANGE .. count .. "|r " .. r.name }
				else
					done[#done + 1] = { id = r.id, text = GREEN .. count .. "|r " .. GREY .. r.name .. "|r" }
				end
			end
		end
		for _, d in ipairs(done) do items[#items + 1] = d end -- done herbs at the bottom
		if #state.plan.steps == 0 then items = { { text = GREEN .. "Target reached|r" } } end
		if ns.bankStatus() then table.insert(items, 1, { text = ORANGE .. "Bank not counted (/herbs check)|r" }) end
	end

	for i, it in ipairs(items) do
		local l = line(i)
		l.icon:SetTexture(it.id and C_Item.GetItemIconByID(it.id) or nil)
		l.icon:SetShown(it.id ~= nil)
		l.name:SetText(it.text)
		l:Show()
	end
	for i = #items + 1, #lines do lines[i]:Hide() end

	body:SetShown(not ns.db.folded)
	local h = ROW + 2 * PAD
	if not ns.db.folded then h = h + #items * ROW + 2 end
	frame:SetHeight(h)
end

local function create()
	frame = CreateFrame("Frame", "AlchemyHerbsFrame", UIParent)
	frame:SetSize(WIDTH, 40)
	place()
	frame:SetFrameStrata("LOW")
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	local bg = frame:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.35)

	local header = CreateFrame("Button", nil, frame)
	header:SetPoint("TOPLEFT", PAD, -PAD)
	header:SetPoint("TOPRIGHT", -PAD, -PAD)
	header:SetHeight(ROW)
	header:RegisterForClicks("LeftButtonUp")
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnClick", function()
		ns.db.folded = not ns.db.folded
		render()
	end)
	header:SetScript("OnDragStart", function()
		if questie() then return end -- docked: it moves with Questie's list
		frame:StartMoving()
		frame.moving = true
	end)
	header:SetScript("OnDragStop", function()
		if not frame.moving then return end
		frame.moving = nil
		frame:StopMovingOrSizing()
		local x, y = frame:GetLeft() - UIParent:GetLeft(), frame:GetTop() - UIParent:GetTop()
		ns.db.pos = { x = x, y = y }
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
	end)
	title = header:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	title:SetPoint("LEFT")
	title:SetJustifyH("LEFT")

	body = CreateFrame("Frame", nil, frame)
	body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
	body:SetSize(WIDTH - 2 * PAD, 10)

	frame:SetScript("OnShow", render)
	frame:Hide()
end

function Window.setShown(shown)
	if frame then frame:SetShown(shown) end
end

function Window.refresh()
	if frame and frame:IsShown() then
		place() -- the dock setting may have changed
		render()
	end
end

ns.part("window", function()
	create()
	local waited = 0
	local function find()
		if hookQuestie() or waited >= FIND_FOR then return end
		waited = waited + FIND_EVERY
		C_Timer.After(FIND_EVERY, find)
	end
	find()
end)
