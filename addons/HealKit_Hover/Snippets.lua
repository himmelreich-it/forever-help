-- The secure snippets the bar runs (no game API here, so tests/ can check
-- them offline).
--
-- The client refuses a snippet whose text holds "{", "}" or the word
-- "function" anywhere, comments and strings included
-- (Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua). Hence the
-- brace-free macro placeholder.

local _, ns = ...

-- Stands for the hovered player in a macro's text (HealKit:MacroText fills
-- it in where HealKit aims a /cast); the hover snippet swaps in the unit.
ns.UNIT_MARK = "HKHOVERUNIT"

-- OnEnter on a HealKit frame (self = that frame).
ns.ENTER = [[
	local unit = self:GetAttribute("unit")
	local n = BAR:GetAttribute("kb-count") or 0
	if not unit or n == 0 then return end
	-- HealKit scales its frames: match their scale, so sizes are in the frame's units
	local parentScale = BAR:GetEffectiveScale() / BAR:GetScale()
	BAR:SetScale(self:GetEffectiveScale() / parentScale)
	local w = BAR:GetAttribute("kb-w") or 0
	if w <= 0 then w = self:GetWidth() / n end
	local h = BAR:GetAttribute("kb-h") or 0
	if h <= 0 then h = w end
	for i = 1, n do
		BTN[i]:SetWidth(w)
		BTN[i]:SetHeight(h)
		BTN[i]:SetAttribute("unit", unit)
		-- a macro: aim it at this player (the mark from HealKit:MacroText)
		local m = BTN[i]:GetAttribute("kb-macro")
		if m then BTN[i]:SetAttribute("macrotext", (gsub(m, "]] .. ns.UNIT_MARK .. [[", unit))) end
	end
	BAR:SetWidth(w * n)
	BAR:SetHeight(h)
	BAR:ClearAllPoints()
	BAR:SetPoint("BOTTOM", self, "BOTTOM", 0, BAR:GetAttribute("kb-y") or 0)
	CUR = self
	BAR:Show()
	-- (verify) UnregisterAutoHide also drops the frame added on the last hover
	BAR:UnregisterAutoHide()
	BAR:RegisterAutoHide(BAR:GetAttribute("kb-delay"))
	BAR:AddToAutoHide(self)
]]

-- OnHide on a HealKit frame: the bar goes with it (the player left the group,
-- or HealKit hid its frames).
ns.HIDE = [[
	if CUR == self then
		CUR = nil
		BAR:Hide()
	end
]]

-- OnClick on an icon: drop clicks on a dead or missing player.
ns.CLICK = [[
	local u = self:GetAttribute("unit")
	if not u or SecureCmdOptionParse("[@" .. u .. ",noexists][@" .. u .. ",dead] stop") == "stop" then
		return false
	end
]]
