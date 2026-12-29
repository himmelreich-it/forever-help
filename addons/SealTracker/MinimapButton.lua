-- Minimap button, no libraries: left-click locks/unlocks the countdown,
-- right-click opens the settings, drag moves it around the minimap.

local _, ns = ...

local ICON = "Interface\\Icons\\Spell_Holy_RighteousnessAura"
local button

local function place()
	local angle = math.rad(SealTrackerDB.minimap.angle)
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
	SealTrackerDB.minimap.angle = math.deg(atan2(dy, dx)) % 360
	place()
end

function ns.CreateMinimapButton()
	-- (a parent given to CreateFrame wakes the gamepad's navigation)
	button = CreateFrame("Button", "SealTrackerMinimapButton")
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
	button.icon = icon
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetPoint("TOPLEFT")

	button:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then
			ns.OpenSettings()
		else
			ns.ToggleLock()
		end
		GameTooltip:Hide()
	end)
	button:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", dragUpdate)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:AddLine("Seal Tracker")
		GameTooltip:AddLine(SealTrackerDB.locked and "Countdown locked" or "Countdown unlocked: drag it", 1, 1, 1)
		GameTooltip:AddLine("Left-click: lock / unlock", 0.7, 0.7, 0.7)
		GameTooltip:AddLine("Right-click: settings", 0.7, 0.7, 0.7)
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
	button:SetShown(not SealTrackerDB.minimap.hide)
	-- Unlocked shows the icon in grey, a cue that the countdown is movable.
	button.icon:SetDesaturated(not SealTrackerDB.locked)
end
