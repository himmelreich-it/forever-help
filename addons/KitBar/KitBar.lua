-- KitBar: hover a HealKit unit frame and a row of spell icons appears along
-- its bottom edge; click an icon to cast that spell on that player. Works the
-- same in and out of combat. /kitbar to set the spells and icon size.
--
-- Why it is built this way:
-- - One shared bar, not one per frame. HealKit makes ~90 fixed secure frames
--   (HealKitParty1-5, HealKitRaid1-40, pets, target) at login; a secure OnEnter
--   wrap on each moves the bar there, sets the unit on the icons and shows it.
--   Secure snippets may show, move and resize protected frames in combat.
-- - The unit is read from the HealKit frame at hover time, so it always matches
--   what HealKit shows.
-- - Autohide (0.3 s after the cursor leaves both the frame and the bar) is the
--   client's own secure autohide, so it works in combat too.
-- - A click on a dead or missing player is dropped: HealKit notes a spell sent
--   at a dead player lands on you with Self Cast on Auto (e.g. Lay on Hands).
-- - Spells are cast by name, which casts the highest rank you know (verify).
-- - Secure attributes can't change in combat: spell list and size changes, and
--   wrapping frames, wait for PLAYER_REGEN_ENABLED.

local ADDON, ns = ...

local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local DELAY = 0.3

-- Left to right.
local defaults = {
	spells = { "Lay on Hands", "Blessing of Protection", "Blessing of Freedom", "Purify", "Flash of Light", "Holy Light" },
	width = 0, -- icon width; 0 = fill the frame's width
	height = 0, -- icon height; 0 = same as the width
	offset = 2, -- bar's distance above the frame's bottom edge
}

local db
local dirty = false

-- The bar: a secure header that also owns the hover snippets.
local bar = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
bar:SetFrameStrata("HIGH")
bar:SetSize(1, 1)
bar:Hide()

local buttons = {}
for i = 1, ns.MAX_SPELLS do
	local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
	b:SetSize(20, 20)
	if i == 1 then
		b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT")
	else
		b:SetPoint("LEFT", buttons[i - 1], "RIGHT")
	end
	-- act on the press, like HealKit's own frames
	b:RegisterForClicks("AnyDown")
	b:SetAttribute("useOnKeyDown", true)
	b:SetAttribute("type", "spell")
	b:SetAttribute("unit", "player")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.icon = icon
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self:GetAttribute("spell") or "")
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)
	bar:SetFrameRef("b" .. i, b)
	buttons[i] = b
end

-- Keep handles to the bar and its icons in the header's environment.
bar:Execute([[
	BAR = self
	BTN = newtable()
	for i = 1, ]] .. ns.MAX_SPELLS .. [[ do BTN[i] = self:GetFrameRef("b" .. i) end
]])

-- OnEnter on a HealKit frame (self = that frame).
local ENTER = [[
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
local HIDE = [[
	if CUR == self then
		CUR = nil
		BAR:Hide()
	end
]]

-- OnClick on an icon: drop clicks on a dead or missing player.
local CLICK = [[
	local u = self:GetAttribute("unit")
	if not u or SecureCmdOptionParse("[@" .. u .. ",noexists][@" .. u .. ",dead] stop") == "stop" then
		return false
	end
]]

for _, b in ipairs(buttons) do
	bar:WrapScript(b, "OnClick", CLICK)
end

local function print_(msg)
	print("|cff66ccffKitBar|r: " .. msg)
end

-- Icons only (allowed in combat; the spellbook may load after login).
local function updateIcons()
	for i, b in ipairs(buttons) do
		local name = db and db.spells[i]
		if name then b.icon:SetTexture(C_Spell.GetSpellTexture(name) or QUESTION) end
	end
end

-- Spell list, sizes and offset onto the secure frames. Out of combat only.
local function apply()
	if InCombatLockdown() then
		dirty = true
		return
	end
	local n = #db.spells
	for i, b in ipairs(buttons) do
		b:SetAttribute("spell", db.spells[i])
		b:SetShown(i <= n)
	end
	bar:SetAttribute("kb-count", n)
	bar:SetAttribute("kb-w", db.width)
	bar:SetAttribute("kb-h", db.height)
	bar:SetAttribute("kb-y", db.offset)
	bar:SetAttribute("kb-delay", DELAY)
	bar:Hide() -- picks up the new size on the next hover
	updateIcons()
end

-- Wrap every real HealKit frame once. Out of combat only.
local wrapped = {}
local function attach()
	if InCombatLockdown() then
		dirty = true
		return
	end
	local cells = HealKit and HealKit.cells
	if not cells then return end
	for _, cell in ipairs(cells) do
		if not cell.fake and not wrapped[cell] then
			bar:WrapScript(cell, "OnEnter", ENTER)
			bar:WrapScript(cell, "OnHide", HIDE)
			wrapped[cell] = true
		end
	end
end

-- HealKit builds its frames at login, or after combat on a /reload in combat
if HealKit and HealKit.CreateFrames then hooksecurefunc(HealKit, "CreateFrames", attach) end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("SPELLS_CHANGED")
ev:SetScript("OnEvent", function(_, event, arg)
	if event == "ADDON_LOADED" and arg == ADDON then
		KitBarDB = KitBarDB or {}
		db = KitBarDB
		for k, v in pairs(defaults) do
			if db[k] == nil then
				if type(v) == "table" then
					local copy = {}
					for i, x in ipairs(v) do copy[i] = x end
					v = copy
				end
				db[k] = v
			end
		end
		apply()
	elseif event == "PLAYER_LOGIN" then
		attach()
		updateIcons()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if dirty then
			dirty = false
			apply()
			attach()
		end
	elseif event == "SPELLS_CHANGED" then
		updateIcons()
	end
end)

local function show()
	print_("spells (left to right): " .. table.concat(db.spells, ", "))
	local size = db.width > 0 and (db.width .. " x " .. db.height) or "auto (fill the frame's width)"
	print_("icon size: " .. size .. "; offset: " .. db.offset)
	print_("/kitbar spells A, B, C ... | /kitbar size W [H] | /kitbar size auto | /kitbar offset Y | /kitbar reset")
end

SLASH_KITBAR1 = "/kitbar"
SlashCmdList.KITBAR = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	if cmd == "" then return show() end
	if InCombatLockdown() then return print_("not in combat.") end
	if cmd == "spells" then
		local list, err = ns.ParseSpells(rest)
		if not list then return print_(err) end
		db.spells = list
	elseif cmd == "size" then
		local w, h = ns.ParseSize(rest)
		if not w then return print_("size: a width, a width and height, or auto") end
		db.width, db.height = w, h
	elseif cmd == "offset" then
		local y = ns.ParseNumber(rest)
		if not y then return print_("offset: a number") end
		db.offset = y
	elseif cmd == "reset" then
		KitBarDB = nil
		db = nil
		ev:GetScript("OnEvent")(ev, "ADDON_LOADED", ADDON)
	else
		return show()
	end
	apply()
	show()
end
