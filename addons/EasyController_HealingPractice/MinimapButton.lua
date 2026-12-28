-- Minimap button, no libraries: a click opens or closes the
-- practice panel, drag moves it around the minimap.

local _, ns = ...

local ICON = "Interface\\Icons\\Spell_Holy_FlashHeal"
local button

local function place()
	local angle = math.rad(ns.db.minimap.angle)
	local r = (Minimap:GetWidth() / 2) + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function dragUpdate()
	local mx, my = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale()
	local cx, cy = GetCursorPosition()
	local dx, dy = cx / scale - mx, cy / scale - my
	local atan2 = math.atan2 or math.atan
	ns.db.minimap.angle = math.deg(atan2(dy, dx)) % 360
	place()
end

function ns.CreateMinimapButton()
	-- (parent set afterwards: see Panel.lua)
	button = CreateFrame("Button", "ECHealingPracticeMinimapButton")
	button:SetParent(Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local bg = button:CreateTexture(nil, "BACKGROUND")
	bg:SetSize(20, 20)
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetPoint("TOPLEFT", 7, -5)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(17, 17)
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetPoint("TOPLEFT", 7, -6)
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetPoint("TOPLEFT")

	button:SetScript("OnClick", function()
		GameTooltip:Hide()
		ns.TogglePanel()
	end)
	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", dragUpdate)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Healing Practice")
		GameTooltip:AddLine("Click: open or close", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	place()
	ns.UpdateMinimapButton()
end

function ns.UpdateMinimapButton()
	if not button then return end
	button:SetShown(not ns.db.minimap.hide)
end
