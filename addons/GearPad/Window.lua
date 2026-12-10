-- The GearPad window. Test build: two pages of dummy buttons to prove that Blizzard's
-- gamepad navigation reaches an addon window, follows a page swap done with Show/Hide,
-- and gives focus back when the window closes. The real screens replace the pages.

local _, ns = ...

local Window = {}
ns.Window = Window

local frame, status
local pages = {}

local function setStatus(text)
	status:SetText(text)
end

local function button(parent, label, x, y, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(150, 32)
	b:SetPoint("TOPLEFT", x, y)
	b:SetText(label)
	b:SetScript("OnClick", onClick)
	return b
end

local function showPage(n)
	for i, page in ipairs(pages) do
		page:SetShown(i == n)
	end
	setStatus("Page " .. n .. " shown")
end

local function page(index)
	local p = CreateFrame("Frame", nil, frame)
	p:SetPoint("TOPLEFT", 16, -60)
	p:SetPoint("BOTTOMRIGHT", -16, 48)
	pages[index] = p
	return p
end

local function create()
	frame = CreateFrame("Frame", "GearPadFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(360, 320)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:Hide()

	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	title:SetPoint("TOP", 0, -5)
	title:SetText("GearPad (test build)")

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	hint:SetPoint("TOPLEFT", 16, -34)
	hint:SetText("Move with the d-pad, press with A, close with B.")

	status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	status:SetPoint("BOTTOMLEFT", 16, 18)

	local one = page(1)
	for i = 1, 6 do
		local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
		button(one, "Button " .. i, col * 170, -row * 44, function() setStatus("Pressed button " .. i) end)
	end
	button(one, "Show page 2", 0, -3 * 44, function() showPage(2) end)

	local two = page(2)
	for i = 1, 3 do
		button(two, "Page 2 button " .. i, 0, -(i - 1) * 44, function() setStatus("Pressed page 2 button " .. i) end)
	end
	button(two, "Back to page 1", 170, 0, function() showPage(1) end)

	showPage(1)
end

function Window.frame()
	return frame
end

function Window.isShown()
	return frame ~= nil and frame:IsShown()
end

function Window.open()
	if InCombatLockdown() then
		ns.print("can't open in combat.")
		return
	end
	if not frame then create() end
	ShowUIPanel(frame)
end

function Window.close()
	if frame then HideUIPanel(frame) end
end

function Window.toggle()
	if Window.isShown() then Window.close() else Window.open() end
end
