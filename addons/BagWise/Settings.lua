-- Settings panel in the game's AddOns settings (design 6.5): the numbers from design 7, all
-- editable, plus icon, auto-open, alts, secondary-profession and minimap toggles. /bw settings opens it.

local _, ns = ...

local Settings_ = {}
ns.Settings = Settings_

local category

-- scale: shown value = stored / scale (craft profit is stored in copper, edited in silver;
-- the AH cut is stored as a fraction, edited in percent).
local NUMBERS = {
	{ key = "lookahead", label = "Levelling look-ahead (skill points)" },
	{ key = "craftMinProfit", label = "Craft: minimum profit per craft (silver)", scale = 100 },
	{ key = "craftMinPct", label = "Craft: minimum profit (% of reagent cost)" },
	{ key = "learnPaybackCrafts", label = "Spread a recipe's learn cost over (crafts)" },
	{ key = "craftMinSoldPct", label = "Craft: your auctions of it sold at least (%)" },
	{ key = "craftTrialCrafts", label = "Craft: trial batch without history (crafts)" },
	{ key = "craftRecentDays", label = "Craft: make what you sold in the last (days)" },
	{ key = "sellMinSoldPct", label = "Sell: your auctions of it sold at least (%), else vendor" },
	{ key = "historyMinAuctions", label = "Your sales count after this many auctions" },
	{ key = "outcomeDays", label = "Count auctions ended in the last (days)" },
	{ key = "sellMinTotal", label = "Sell: minimum lot value (silver), else vendor", scale = 100 },
	{ key = "ahCut", label = "AH cut (%)", scale = 0.01 },
	{ key = "auctionatorMaxAgeDays", label = "Craft: output price at most (days old)" },
}

local CHECKS = {
	{ key = "icons", label = "Show icons on bag slots" },
	{ key = "autoOpen", label = "Open the to-do list at the mailbox, AH and recipe vendors" },
	{ key = "useAlts", label = "Suggest alts (their levelling, crafts and mail)" },
	{ key = "useSecondary", label = "Suggest secondary professions (Cooking, First Aid, Fishing)" },
}

local function shown(n)
	local v = ns.settings[n.key] / (n.scale or 1)
	return tostring(math.floor(v * 100 + 0.5) / 100)
end

local function create()
	local panel = CreateFrame("Frame")
	panel:Hide()
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText(ns.title)
	local y = -50
	local boxes = {}
	for _, n in ipairs(NUMBERS) do
		local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		label:SetPoint("TOPLEFT", 16, y)
		label:SetText(n.label)
		local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
		box:SetSize(80, 20)
		box:SetPoint("TOPLEFT", 380, y + 4)
		box:SetAutoFocus(false)
		local function commit(self)
			local v = tonumber(self:GetText())
			if v and v >= 0 and not (n.key == "learnPaybackCrafts" and v < 1) then
				ns.settings[n.key] = v * (n.scale or 1)
				ns.Engine.changed("settings")
			end
			self:SetText(shown(n))
			self:ClearFocus()
		end
		box:SetScript("OnEnterPressed", commit)
		box:SetScript("OnEditFocusLost", commit)
		box:SetScript("OnEscapePressed", function(self)
			self:SetText(shown(n))
			self:ClearFocus()
		end)
		boxes[#boxes + 1] = { box = box, n = n }
		y = y - 26
	end
	local checks = {}
	for _, c in ipairs(CHECKS) do
		local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
		cb:SetPoint("TOPLEFT", 12, y)
		local label = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
		label:SetText(c.label)
		cb:SetScript("OnClick", function(self)
			ns.settings[c.key] = self:GetChecked() and true or false
			ns.Engine.changed("settings")
		end)
		checks[#checks + 1] = { cb = cb, c = c }
		y = y - 26
	end
	local mm = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
	mm:SetPoint("TOPLEFT", 12, y)
	local mmLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	mmLabel:SetPoint("LEFT", mm, "RIGHT", 4, 0)
	mmLabel:SetText("Show the minimap button")
	mm:SetScript("OnClick", function(self)
		ns.settings.minimap.hide = not self:GetChecked()
		ns.UpdateMinimapButton()
	end)
	panel:SetScript("OnShow", function()
		for _, b in ipairs(boxes) do b.box:SetText(shown(b.n)) end
		for _, c in ipairs(checks) do c.cb:SetChecked(ns.settings[c.c.key]) end
		mm:SetChecked(not ns.settings.minimap.hide)
	end)
	category = Settings.RegisterCanvasLayoutCategory(panel, ns.title)
	Settings.RegisterAddOnCategory(category)
end

function Settings_.open()
	if category then Settings.OpenToCategory(category:GetID()) end
end

ns.part("settings", create)
