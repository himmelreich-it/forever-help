-- The GearPad window: one frame, one page shown at a time. Pages.lua registers the pages.
--
-- Forever notes:
--   * Blizzard's navigation collects the window's buttons once, when the window opens, hidden
--     ones included (Utility.FindButtonGroups). So every page and button is created up front
--     and a page only shows, hides and relabels them.
--   * After a page change the pad cursor is moved with SmartNavigation:SetTargetButtonForFrame,
--     one of the calls Blizzard wraps so addons can use it out of combat without taint.
--   * B calls the frame's SmartNavigationCloseHandler; returning true means "handled".

local _, ns = ...

local Window = {}
ns.Window = Window

local frame, hint, status, backButton
local pages = {}
local current

-- page: hint (text), create(parent), show(arg) -> button the cursor lands on,
-- optional refresh() (may return such a button), back() and hide().
function Window.register(name, page)
	pages[name] = page
end

function Window.button(parent, label, width, x, y, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, 30)
	b:SetPoint("TOPLEFT", x, y)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

function Window.setStatus(text)
	if status then status:SetText(text or "") end
end

function Window.setHint(text)
	hint:SetText(text or "")
end

local function land(button)
	if not button or not Window.isShown() or InCombatLockdown() then return end
	if not SmartNavigation or not ns.isGamepadUI() then return end
	SmartNavigation:SetTargetButtonForFrame(frame, button)
end

function Window.go(name, arg)
	local old = current and pages[current]
	if old and old.hide then old.hide() end
	current = name
	local page = pages[name]
	Window.setHint(page.hint)
	local button = page.show(arg)
	if current ~= name then return end -- show() found its set gone and went elsewhere
	for other, p in pairs(pages) do
		p.frame:SetShown(other == name)
	end
	backButton:SetShown(page.back ~= nil)
	land(button)
	return button
end

function Window.back()
	local page = pages[current]
	Window.setStatus("")
	if page.back then page.back() else Window.close() end
end

local function create()
	frame = CreateFrame("Frame", "GearPadFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(400, 540)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:EnableMouse(true)
	frame:Hide()
	frame.SmartNavigationCloseHandler = function()
		Window.back()
		return true
	end

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -5)
	title:SetText("GearPad")

	hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	hint:SetPoint("TOPLEFT", 16, -34)
	hint:SetWidth(368)
	hint:SetJustifyH("LEFT")

	status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	status:SetPoint("BOTTOMLEFT", 16, 20)
	status:SetWidth(270)
	status:SetJustifyH("LEFT")

	for _, page in pairs(pages) do
		local p = CreateFrame("Frame", nil, frame)
		p:SetPoint("TOPLEFT", 16, -70)
		p:SetPoint("BOTTOMRIGHT", -16, 48)
		p:Hide()
		page.frame = p
		page.create(p)
	end

	backButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	backButton:SetSize(90, 26)
	backButton:SetPoint("BOTTOMRIGHT", -16, 12)
	backButton:SetText("Back")
	backButton:SetScript("OnClick", Window.back)
end

function Window.frame()
	return frame
end

function Window.isShown()
	return frame ~= nil and frame:IsShown()
end

-- Redraw the page shown; the pad cursor stays where it is unless its button vanished.
function Window.refresh()
	if not Window.isShown() then return end
	local page = pages[current]
	if not page.refresh then return end
	local button = page.refresh()
	-- The button under the cursor can vanish, e.g. the row of a set just deleted.
	local under = SmartNavigation and SmartNavigation:GetCurrentButton()
	if button and under and not under:IsVisible() then land(button) end
end

-- The game can leave its pad cursor suspended with no window open: a quest update that finds the
-- cursor on a hidden button focuses the closed world map, and that errors halfway
-- (QuestMapFrame_DoFullUpdate -> FocusMap -> SoftCursor.lua:174, seen 2026-12-28). A window opened
-- then takes the d-pad and face buttons for good: they are given back in SmartNavigation's OnHide,
-- and a suspended cursor is never shown, so never hidden. Addons can't lift it; the map does.
function Window.padStuck()
	return ns.isGamepadUI() and SmartNavigation ~= nil and SmartNavigation.isCursorSuspended == true
		and not SmartNavigation:IsShown()
end

Window.PAD_STUCK = "the game's controller cursor is stuck. Open and close the world map (M on the keyboard) to free it."

function Window.open()
	if InCombatLockdown() then
		ns.print("can't open in combat.")
		return
	end
	if not frame then create() end
	Window.setStatus("")
	local button = Window.go("list")
	if Window.padStuck() then
		-- Mouse only: without ShowUIPanel the game doesn't hand this window the pad.
		frame:Show()
		ns.print(Window.PAD_STUCK .. " Until then GearPad works with the mouse only.")
		return
	end
	ShowUIPanel(frame)
	land(button) -- only now does the navigation know the window
end

function Window.close()
	if frame then HideUIPanel(frame) end
end

function Window.toggle()
	if Window.isShown() then Window.close() else Window.open() end
end

-- Close before combat starts. Once the combat restriction is active the manager refuses our
-- HideUIPanel and would keep the d-pad and face buttons for a window that is gone. This event
-- always fires before a restriction becomes active (RestrictedActionsDocumentation.lua).
ns.on("ADDON_RESTRICTION_STATE_CHANGED", function(kind, state)
	if kind == Enum.AddOnRestrictionType.Combat and state ~= Enum.AddOnRestrictionState.Inactive
		and Window.isShown() then
		Window.close()
	end
end)

for _, event in ipairs({ "EQUIPMENT_SETS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" }) do
	ns.on(event, Window.refresh)
end

ns.on("EQUIPMENT_SWAP_FINISHED", function(done, setID)
	local set = setID and ns.Sets.get(setID)
	if set then
		Window.setStatus(done and ("Now wearing " .. set.name .. ".") or ("Could not change everything to " .. set.name .. "."))
	end
	Window.refresh()
end)
