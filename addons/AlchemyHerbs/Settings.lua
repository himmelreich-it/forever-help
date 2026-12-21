-- Settings panel in the game's AddOns settings: target skill (per character), safe counts,
-- the herbs-only ending, and the minimap button. Right-click the minimap button or /herbs options.

local _, ns = ...

local Settings_ = {}
ns.Settings = Settings_

local category

local CHECKS = {
	{ key = "safe", label = "Plan for 9 in 10 players (a few more herbs, less chance to run short)" },
	{ key = "herbsOnly", label = "Herbs only: keep Draught of Detect Demon from 272 to 300 (about 145 Gromsblood)\n"
		.. "instead of Major Discolored Healing Potion (about 29 Plaguebloom + 29 Murloc Eyes)" },
	{ key = "dockQuestie", label = "Dock the panel under Questie's quest tracker (without SkillUp)" },
}

local function create()
	local panel = CreateFrame("Frame")
	panel:Hide()
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText(ns.title)

	local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("TOPLEFT", 16, -56)
	label:SetText("Target Alchemy skill for this character (1-" .. ns.Route.MAX .. ")")
	local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	box:SetSize(60, 20)
	box:SetPoint("LEFT", label, "RIGHT", 16, 0)
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(3)
	local function commit(self)
		local text = self:GetText()
		if text ~= tostring(ns.char.target) and not ns.setTarget(text) then
			ns.print("the target must be a skill from 1 to " .. ns.Route.MAX .. "; kept " .. ns.char.target)
		end
		self:SetText(tostring(ns.char.target))
		self:ClearFocus()
	end
	box:SetScript("OnEnterPressed", commit)
	box:SetScript("OnEditFocusLost", commit)
	box:SetScript("OnEscapePressed", function(self)
		self:SetText(tostring(ns.char.target))
		self:ClearFocus()
	end)

	local y = -90
	local checks = {}
	for _, c in ipairs(CHECKS) do
		local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		cb:SetPoint("TOPLEFT", 12, y)
		local l = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		l:SetPoint("TOPLEFT", cb, "TOPRIGHT", 4, -6)
		l:SetJustifyH("LEFT")
		l:SetText(c.label)
		cb:SetScript("OnClick", function(self)
			ns.db[c.key] = self:GetChecked() and true or false
			ns.changed()
		end)
		checks[#checks + 1] = { cb = cb, key = c.key }
		y = y - 26 - math.max(0, l:GetStringHeight() - 14)
	end
	local mm = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
	mm:SetPoint("TOPLEFT", 12, y)
	local mmLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	mmLabel:SetPoint("LEFT", mm, "RIGHT", 4, 0)
	mmLabel:SetText("Show the minimap button")
	mm:SetScript("OnClick", function(self)
		ns.db.minimap.hide = not self:GetChecked()
		ns.UpdateMinimapButton()
	end)

	panel:SetScript("OnShow", function()
		box:SetText(tostring(ns.char.target))
		for _, c in ipairs(checks) do c.cb:SetChecked(ns.db[c.key]) end
		mm:SetChecked(not ns.db.minimap.hide)
	end)
	category = Settings.RegisterCanvasLayoutCategory(panel, ns.title)
	Settings.RegisterAddOnCategory(category)
end

function Settings_.open()
	if category then Settings.OpenToCategory(category:GetID()) end
end

ns.part("settings", create)
