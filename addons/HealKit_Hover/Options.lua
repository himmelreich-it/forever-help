-- HealKit Hover's page in Options > AddOns: two rows of six slots, the top bar
-- and the bottom bar. Each slot has its place on the bar; an empty one is a gap.
--   Click a slot for the picker: your spells by spellbook tab (ranks inside),
--   your macros, Move left / right, Clear. Or drop a spell from the spellbook
--   or a macro from the macro window onto it.
--   Drag a slot to pick it up; dropping it on a filled slot puts that one in
--   your hand, like action bars, so reordering is drag, drop, drop. Dropped
--   anywhere else, it's gone from the bar. Not in a fight: the game blocks
--   addons from putting a spell on the cursor then.
-- Same picker idea as HealKit's click slots, so the two feel alike.

local _, ns = ...

local SLOT = 40
local STEP = 62 -- slot plus room for its name underneath
local LEFT = 16
local LABEL = 64 -- room for the row name left of the slots
local ROWGAP = 92 -- one row of slots to the next: slot, name and rank, spacing

local panel = CreateFrame("Frame")
panel:Hide()
local category = Settings.RegisterCanvasLayoutCategory(panel, "HealKit Hover")
Settings.RegisterAddOnCategory(category)

function ns.OpenOptions()
	Settings.OpenToCategory(category:GetID())
end

local slots = {}

local function cdb() return HealKit_HoverCharDB end

local function refresh()
	if not cdb() then return end
	for i, s in ipairs(slots) do
		local v = cdb().slots[i]
		local icon, name = ns.Describe(v)
		s.icon:SetTexture(icon)
		s.icon:SetShown(v ~= nil)
		local missing = v and v.kind == "macro" and not GetMacroInfo(v.name)
		s.name:SetText(name and (missing and ("|cffff6040" .. name .. "|r") or name) or "|cff808080Empty|r")
		s.sub:SetText(v and (v.sub or (v.kind == "macro" and "Macro") or "") or "")
	end
end
panel.OnRefresh = refresh
panel:SetScript("OnShow", refresh)

local function set(i, v)
	cdb().slots[i] = v
	ns.Apply()
	refresh()
end

-- A spell ID as a slot: your best rank keeps the name (follows new ranks),
-- a lower rank stays that rank.
local function spellSlot(id)
	local info = C_Spell.GetSpellInfo(id)
	if not info then return nil end
	local best = C_Spell.GetSpellInfo(info.name)
	if best and best.spellID == id then return { kind = "spell", name = info.name } end
	local sub = C_Spell.GetSpellSubtext(id)
	return { kind = "spell", id = id, name = info.name, sub = (sub and sub ~= "") and sub or nil }
end

-- A spell slot we put on the cursor, and the spell ID the cursor then shows:
-- dropped, it comes back as it was ("Highest rank" stays that, whatever rank
-- the cursor holds).
local held, heldID

-- What the cursor holds, as a slot: a spell from the spellbook or a macro
-- from the macro window.
local function fromCursor()
	local kind, a, _, spellID = GetCursorInfo()
	if kind == "macro" then
		local name = GetMacroInfo(a)
		return name and { kind = "macro", name = name }
	elseif kind == "spell" and spellID then
		-- (verify) 4th return is the spell ID on Forever, as HealKit reads it
		if held and spellID == heldID then return held end
		return spellSlot(spellID)
	end
end

-- A slot onto the game's cursor, as the spellbook or macro window would.
-- Returns true when the cursor holds it.
local function pickup(v)
	if v.kind == "macro" then
		local index = GetMacroIndexByName(v.name)
		if index and index > 0 then PickupMacro(index) end
	else
		pcall(C_Spell.PickupSpell, v.id or v.name)
		local kind, _, _, spellID = GetCursorInfo()
		if kind == "spell" then held, heldID = v, spellID end
	end
	return GetCursorInfo() ~= nil
end

-- What the cursor holds into slot i; the slot's old content goes onto the
-- cursor (out of combat), so a drop is also a swap.
local function drop(i)
	local v = fromCursor()
	if not v then return false end
	local old = cdb().slots[i]
	if old and InCombatLockdown() then
		-- old can't go onto the cursor in a fight: it would be lost
		ns.print("swap slots after the fight; an empty slot works now.")
		return true
	end
	ClearCursor()
	held, heldID = nil, nil
	set(i, v)
	if old then pickup(old) end
	return true
end

local function dragStart(s)
	local v = cdb() and cdb().slots[s.index]
	if not v or GetCursorInfo() then return end
	if InCombatLockdown() then return ns.print("drag slots after the fight; Move left / right works now.") end
	set(s.index, nil)
	-- a spell you don't know or a deleted macro can't be picked up: it stays
	if not pickup(v) then set(s.index, v) end
end

local function withIcon(icon, text)
	return icon and ("|T" .. icon .. ":16:16|t " .. text) or text
end

-- Your spellbook by tab: active spells that can land on a friend (heals,
-- buffs, no-target spells); harm-only spells are left out, like HealKit's
-- Healing tab.
local function addSpells(root, i)
	local bank = Enum.SpellBookSpellBank.Player
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info and not info.shouldHide then
			local list, byName = {}, {}
			for idx = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = C_SpellBook.GetSpellBookItemInfo(idx, bank)
				local id = item and item.spellID
				if id and not item.isPassive and item.itemType == Enum.SpellBookItemType.Spell
					and not (C_Spell.IsSpellHarmful(id) and not C_Spell.IsSpellHelpful(id)) then
					local e = byName[item.name]
					if not e then
						e = { name = item.name, ranks = {} }
						byName[item.name] = e
						list[#list + 1] = e
					end
					e.ranks[#e.ranks + 1] = { id = id, sub = item.subName, icon = item.iconID }
				end
			end
			if #list > 0 then
				local tab = root:CreateButton(withIcon(info.iconID, info.name))
				for _, e in ipairs(list) do
					local top = e.ranks[#e.ranks]
					local highest = { kind = "spell", name = e.name }
					if #e.ranks == 1 then
						tab:CreateButton(withIcon(top.icon, e.name), function() set(i, highest) end)
					else
						local sp = tab:CreateButton(withIcon(top.icon, e.name))
						sp:CreateButton("Highest rank", function() set(i, highest) end)
						sp:CreateDivider()
						for n, r in ipairs(e.ranks) do
							local label = (r.sub and r.sub ~= "") and r.sub or ("Rank " .. n)
							sp:CreateButton(label, function() set(i, spellSlot(r.id)) end)
						end
					end
				end
			end
		end
	end
end

-- Your macros, account-wide first then this character's, as in the macro window.
local function addMacros(root, i)
	local menu = root:CreateButton("Macros")
	local numAccount, numChar = GetNumMacros()
	local first = Constants.MacroConsts.MAX_ACCOUNT_MACROS + 1
	local any = false
	local function add(index)
		local name, icon = GetMacroInfo(index)
		if not name then return end
		any = true
		menu:CreateButton(withIcon(icon, name), function() set(i, { kind = "macro", name = name }) end)
	end
	for index = 1, numAccount do add(index) end
	for index = first, first + numChar - 1 do add(index) end
	if not any then menu:CreateTitle("No macros yet") end
	menu:CreateDivider()
	menu:CreateButton("Open the macro window", function() ShowMacroFrame() end)
end

local function openMenu(s)
	local i = s.index
	MenuUtil.CreateContextMenu(s, function(_, root)
		local where = i > ns.ROW and "Bottom bar" or "Top bar"
		root:CreateTitle(where .. ", slot " .. ((i - 1) % ns.ROW + 1))
		addSpells(root, i)
		root:CreateDivider()
		addMacros(root, i)
		if cdb().slots[i] then
			root:CreateDivider()
			local function move(label, dir)
				root:CreateButton(label, function() ns.Move(cdb().slots, i, dir) ns.Apply() refresh() end)
			end
			local col = (i - 1) % ns.ROW
			if col > 0 then move("Move left", -1) end
			if col < ns.ROW - 1 then move("Move right", 1) end
			if i > ns.ROW then move("Move to the top bar", -ns.ROW) else move("Move to the bottom bar", ns.ROW) end
			root:CreateButton("Clear", function() set(i, nil) end)
		end
	end)
end

local function onEnter(s)
	local v = cdb() and cdb().slots[s.index]
	GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
	if v and v.kind == "spell" then
		local info = C_Spell.GetSpellInfo(v.id or v.name)
		if info then GameTooltip:SetSpellByID(info.spellID) else GameTooltip:AddLine(v.name .. ": not in your spellbook") end
	elseif v then
		GameTooltip:AddLine(v.name)
		local _, _, body = GetMacroInfo(v.name)
		if body then
			GameTooltip:AddLine("Each /cast goes to the player you hover.", 0.43, 0.83, 0.43, true)
			for line in (body .. "\n"):gmatch("(.-)\r?\n") do
				if line ~= "" then GameTooltip:AddLine(line, 0.6, 0.6, 0.6, true) end
			end
		else
			GameTooltip:AddLine("This macro no longer exists: pick another one.", 1, 0.5, 0.25, true)
		end
	else
		GameTooltip:AddLine("Empty")
		GameTooltip:AddLine("Click to pick a spell or macro, or drop one here.", 0.6, 0.6, 0.6, true)
	end
	if v then
		GameTooltip:AddLine("Drag to move; drop on another slot to swap.", 0.6, 0.6, 0.6, true)
	end
	GameTooltip:Show()
end

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", LEFT, -16)
title:SetText("HealKit Hover")

local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
hint:SetWidth(LABEL + STEP * ns.ROW + 160)
hint:SetJustifyH("LEFT")
hint:SetText("Hover a HealKit frame and these show on it: the top row along its top edge, the bottom row along "
	.. "its bottom edge; click one to cast it on that player. Each slot keeps its place, so an empty slot leaves "
	.. "a gap there, and a click in a gap goes to the HealKit frame. Use gaps to split icons into groups.\n"
	.. "Click a slot to pick a spell or macro, or drop one from your spellbook or macro window. Drag slots to "
	.. "reorder: dropping on a filled slot picks that one up.")

for r, label in ipairs({ "Top bar", "Bottom bar" }) do
	local fs = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	fs:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -20 - (r - 1) * ROWGAP - (SLOT / 2 - 6))
	fs:SetText(label)
end

for i = 1, ns.MAX_SLOTS do
	local s = CreateFrame("Button", nil, panel)
	s.index = i
	s:SetSize(SLOT, SLOT)
	local row, col = math.floor((i - 1) / ns.ROW), (i - 1) % ns.ROW
	s:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", LABEL + col * STEP + (STEP - SLOT) / 2, -20 - row * ROWGAP)
	local bg = s:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.5)
	local border = s:CreateTexture(nil, "BORDER")
	border:SetPoint("TOPLEFT", -1, 1)
	border:SetPoint("BOTTOMRIGHT", 1, -1)
	border:SetColorTexture(0.4, 0.4, 0.4, 0.8)
	bg:SetDrawLayer("BACKGROUND", 1)
	s.icon = s:CreateTexture(nil, "ARTWORK")
	s.icon:SetAllPoints()
	s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	s:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	s.name = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	s.name:SetPoint("TOP", s, "BOTTOM", 0, -4)
	s.name:SetWidth(STEP - 4)
	s.name:SetWordWrap(true)
	s.name:SetMaxLines(2)
	s.sub = s:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	s.sub:SetPoint("TOP", s.name, "BOTTOM", 0, -1)
	s.sub:SetWidth(STEP - 4)
	s.sub:SetWordWrap(false)
	s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	s:SetScript("OnClick", function(self)
		if not drop(self.index) then openMenu(self) end
	end)
	s:SetScript("OnReceiveDrag", function(self) drop(self.index) end)
	s:RegisterForDrag("LeftButton")
	s:SetScript("OnDragStart", dragStart)
	s:SetScript("OnEnter", onEnter)
	s:SetScript("OnLeave", function() GameTooltip:Hide() end)
	slots[i] = s
end

local notes = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
notes:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -20 - ROWGAP - SLOT - 52)
notes:SetWidth(LABEL + STEP * ns.ROW + 160)
notes:SetJustifyH("LEFT")
notes:SetSpacing(3)
notes:SetText("Saved per character. Changes made in a fight reach the bar when it ends.\n"
	.. "Macros: HealKit aims each /cast at the player you hover, as on its own clicks. A renamed macro is followed; "
	.. "a deleted one leaves a gap.\n"
	.. "Clicks on a dead player do nothing, so resurrections don't work from the bar.\n"
	.. "Icon size and position: /hkhover size W [H], /hkhover size auto (a sixth of the frame's width), "
	.. "/hkhover offset Y (distance in from the frame's edges).")
