-- HealKit Hover: hover a HealKit unit frame and two bars of spell icons appear
-- on it, one along its top edge and one along its bottom edge (six places
-- each); click an icon to cast that spell or macro on that player. Each slot
-- has a fixed place, so an empty slot leaves a gap that clicks through to the
-- HealKit frame: gaps split the icons into groups and keep misclicks apart.
-- Works the same in and out of combat. Set the slots in Options > AddOns >
-- HealKit Hover (/hkhover opens it); /hkhover size and /hkhover offset set
-- the icons.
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
--   So a resurrection on the bar does nothing.
-- - Spells by name cast the highest rank you know (verify); a picked rank is
--   cast by its spell ID.
-- - Macros: HealKit's own aiming (HealKit:MacroText) adds "@unit" to every
--   un-aimed /cast; the hover snippet fills in the unit. Mouseover can fall back
--   to you or your target on Forever (HealKit), so it isn't used. A macro
--   HealKit can't read is left off the bar: run raw, it would hit your target.
-- - Slots are per character (other classes have other spells); icon size and
--   offset are account-wide.
-- - Secure attributes can't change in combat: slot and size changes, and
--   wrapping frames, wait for PLAYER_REGEN_ENABLED.

local ADDON, ns = ...

local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local DELAY = 0.3

local defaults = {
	width = 0, -- icon width; 0 = a sixth of the frame's width
	height = 0, -- icon height; 0 = same as the width
	offset = 2, -- each bar's distance in from the frame's edge
}

local db, cdb
local dirty = false

-- The bar: a secure header that also owns the hover snippets. It covers the
-- hovered frame and takes no mouse; the icons place themselves on hover.
local bar = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
bar:SetFrameStrata("HIGH")
bar:SetSize(1, 1)
bar:Hide()

local buttons = {}
for i = 1, ns.MAX_SLOTS do
	local b = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
	b:SetSize(20, 20)
	b:SetPoint("CENTER", bar, "CENTER")
	b:Hide()
	-- act on the press, like HealKit's own frames
	b:RegisterForClicks("AnyDown")
	b:SetAttribute("useOnKeyDown", true)
	b:SetAttribute("unit", "player")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.icon = icon
	-- the spell's cooldown: swipe and countdown numbers
	local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
	cd:SetAllPoints()
	cd:SetHideCountdownNumbers(false)
	b.cd = cd
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	-- The spell's own tooltip (rank, cost, cast time, description); for a
	-- macro, the tooltip of its spell (at the rank it casts), plus its name.
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		local info = self.tipSpell and C_Spell.GetSpellInfo(self.tipSpell)
		if info then
			GameTooltip:SetSpellByID(info.spellID)
			if self.entry and self.entry.kind == "macro" then
				GameTooltip:AddLine("Macro: " .. self.entry.name, 0.43, 0.83, 0.43)
			end
		else
			GameTooltip:SetText(self.label or "")
		end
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
	for i = 1, ]] .. ns.MAX_SLOTS .. [[ do BTN[i] = self:GetFrameRef("b" .. i) end
]])

local ENTER, HIDE, CLICK = ns.ENTER, ns.HIDE, ns.CLICK

for _, b in ipairs(buttons) do
	bar:WrapScript(b, "OnClick", CLICK)
end

local function print_(msg)
	print("|cff66ccffHealKit Hover|r: " .. msg)
end
ns.print = print_

-- A slot's icon and label, for the bar and the options panel.
function ns.Describe(v)
	if not v then return nil, nil end
	if v.kind == "macro" then
		if not GetMacroInfo(v.name) then return QUESTION, v.name end
		return HealKit:MacroIcon(v.name), v.name
	end
	return C_Spell.GetSpellTexture(v.id or v.name) or QUESTION, v.name
end

-- A macro renamed in the macro window: the one macro with the text it had
-- when last read, or nil (deleted, or two copies).
local function renamedTo(body)
	local numAccount, numChar = GetNumMacros()
	local first = Constants.MacroConsts.MAX_ACCOUNT_MACROS + 1
	local found, count = nil, 0
	for _, range in ipairs({ { 1, numAccount }, { first, first + numChar - 1 } }) do
		for i = range[1], range[2] do
			local name, _, b = GetMacroInfo(i)
			if name and b == body then found, count = name, count + 1 end
		end
	end
	return count == 1 and found or nil
end

-- The macro text with ns.UNIT_MARK where the player goes, or nil (deleted, or
-- HealKit can't read it). Follows a rename; remembers the text for that.
local function macroTemplate(v)
	if not GetMacroInfo(v.name) and v.body then v.name = renamedTo(v.body) or v.name end
	local _, _, body = GetMacroInfo(v.name)
	if not body or not (HealKit and HealKit.MacroText) then return nil end
	v.body = body
	return HealKit:MacroText(v.name, ns.UNIT_MARK)
end

-- What the bars show, by slot (sparse: an empty slot, or a macro that can't
-- run, is a gap), and how many slots are filled.
local shown = {}
local function entries()
	wipe(shown)
	local count = 0
	local slots = cdb and cdb.slots or {}
	for i = 1, ns.MAX_SLOTS do
		local v = slots[i]
		if v and v.kind == "macro" then
			local t = macroTemplate(v)
			if t then shown[i] = { v = v, macro = t } end
		elseif v and v.kind == "spell" then
			shown[i] = { v = v, spell = v.id or v.name }
		end
		if shown[i] then count = count + 1 end
	end
	return shown, count
end

-- The spell a macro's cooldown follows: the first candidate you know.
-- keepRank: that rank (for the tooltip); the cooldown is shared by all ranks.
local function macroSpell(body, keepRank)
	for _, name in ipairs(ns.MacroSpells(body, keepRank)) do
		if C_Spell.GetSpellInfo(name) then return name end
	end
end

-- Cooldowns on the icons. Through a duration object, as HealKit does for
-- auras: start and duration from C_Spell.GetSpellCooldown can be secret to
-- addon code, and SetCooldown refuses secrets from tainted code. pcall: the
-- Cooldown setters are marked protected (verify they work in combat on a
-- child of a secure button). The global cooldown is left out.
local function updateCooldowns()
	for _, b in ipairs(buttons) do
		local dur
		if b.cdSpell then
			local ok, d = pcall(C_Spell.GetSpellCooldownDuration, b.cdSpell, true)
			dur = ok and d or nil
		end
		if not (dur and pcall(b.cd.SetCooldownFromDurationObject, b.cd, dur)) then b.cd:Clear() end
	end
end

-- Icons only (allowed in combat; the spellbook may load after login).
local function updateIcons()
	for _, b in ipairs(buttons) do
		if b.entry then b.icon:SetTexture((ns.Describe(b.entry))) end
	end
end

-- Slots, sizes and offset onto the secure frames. Out of combat only.
-- Skipped when nothing changed (SPELLS_CHANGED and UPDATE_MACROS fire often,
-- and a change hides the bar).
local last
local function apply()
	if not db or not cdb then return end
	if InCombatLockdown() then
		dirty = true
		return
	end
	local list, count = entries()
	local sig = { db.width, db.height, db.offset }
	for i = 1, ns.MAX_SLOTS do
		local e = list[i]
		sig[#sig + 1] = e and tostring(e.spell or e.macro) or ""
	end
	sig = table.concat(sig, "\0")
	if sig ~= last then
		last = sig
		for i, b in ipairs(buttons) do
			local e = list[i]
			b:SetAttribute("type", e and (e.macro and "macro" or "spell") or nil)
			b:SetAttribute("spell", e and e.spell or nil)
			b:SetAttribute("kb-macro", e and e.macro or nil)
			b:SetAttribute("macrotext", nil)
			b:SetShown(e ~= nil)
		end
		bar:SetAttribute("kb-count", count)
		bar:SetAttribute("kb-w", db.width)
		bar:SetAttribute("kb-h", db.height)
		bar:SetAttribute("kb-y", db.offset)
		bar:SetAttribute("kb-delay", DELAY)
		bar:Hide() -- picks up the new size on the next hover
	end
	for i, b in ipairs(buttons) do
		local e = list[i]
		b.entry = e and e.v
		b.label = b.entry and (b.entry.sub and (b.entry.name .. " (" .. b.entry.sub .. ")") or b.entry.name)
		b.cdSpell = e and (e.spell or macroSpell(e.v.body)) or nil
		b.tipSpell = e and (e.spell or macroSpell(e.v.body, true) or b.cdSpell) or nil
	end
	updateIcons()
	updateCooldowns()
end
ns.Apply = apply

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
ev:RegisterEvent("UPDATE_MACROS")
ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
ev:SetScript("OnEvent", function(_, event, arg)
	if event == "ADDON_LOADED" and arg == ADDON then
		HealKit_HoverDB = HealKit_HoverDB or {}
		db = HealKit_HoverDB
		for k, v in pairs(defaults) do
			if db[k] == nil then db[k] = v end
		end
		HealKit_HoverCharDB = HealKit_HoverCharDB or {}
		cdb = HealKit_HoverCharDB
		cdb.slots = cdb.slots or {}
		-- 0.6 and older: one bar, gaps closed; keep the icons in the order shown
		if not cdb.fixedSlots then
			cdb.slots = ns.Compact(cdb.slots)
			cdb.fixedSlots = true
		end
		-- the bar is built at PLAYER_LOGIN: HealKit reads macros through the
		-- spellbook (self-only spells stay unaimed), which isn't ready yet
	elseif event == "PLAYER_LOGIN" then
		attach()
		apply()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if dirty then
			dirty = false
			apply()
			attach()
		end
	elseif event == "SPELL_UPDATE_COOLDOWN" then
		updateCooldowns()
	elseif event == "SPELLS_CHANGED" or event == "UPDATE_MACROS" then
		-- new ranks change icons; a macro edit changes its text (apply skips
		-- the secure work when nothing the bar uses changed)
		if IsLoggedIn() then apply() end
	end
end)

local function show()
	local size = db.width > 0 and (db.width .. " x " .. db.height) or "auto (six icons fill the frame's width)"
	print_("icon size: " .. size .. "; offset: " .. db.offset)
	print_("/hkhover opens the options | /hkhover size W [H] | /hkhover size auto | /hkhover offset Y | /hkhover reset (size and offset)")
end

SLASH_HKHOVER1 = "/hkhover"
SlashCmdList.HKHOVER = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	if cmd == "" then
		-- (verify) the Settings panel may be blocked in combat
		if InCombatLockdown() then return print_("options open after the fight.") end
		return ns.OpenOptions()
	end
	if cmd == "size" then
		local w, h = ns.ParseSize(rest)
		if not w then return print_("size: a width, a width and height, or auto") end
		db.width, db.height = w, h
	elseif cmd == "offset" then
		local y = ns.ParseNumber(rest)
		if not y then return print_("offset: a number") end
		db.offset = y
	elseif cmd == "reset" then
		for k, v in pairs(defaults) do db[k] = v end
	else
		return show()
	end
	if InCombatLockdown() then print_("saved; the bar changes after the fight.") end
	apply()
	show()
end
