-- The window's pages:
--   list    every set: press one to wear it, Edit for the rest, New set at the bottom
--   set     one set: wear, save worn gear, rename, icon, delete
--   slots   which slots a save stores (new set, or saving over one)
--   name    pick or type a name (new set, or rename)
--   icon    pick an icon from the gear worn now
--   delete  confirm
-- Everything works with d-pad and A/B; no pop-ups, so the pad never loses the window.

local _, ns = ...

local Logic, Sets, Window = ns.Logic, ns.Sets, ns.Window

local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local COLORS = { worn = { 0.3, 1, 0.3 }, missing = { 1, 0.3, 0.3 }, ready = { 0.8, 0.8, 0.8 } }

local function wear(id)
	local ok, why = Sets.wear(id)
	local set = Sets.get(id)
	Window.setStatus(ok and ("Changing to " .. (set and set.name or "set") .. "...") or why)
end

local function hideTooltip()
	GameTooltip:Hide()
end

local function setTooltip(self)
	if not self.setID then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetEquipmentSet(self.setID)
end

-- A square icon button.
local function iconButton(parent, size, x, y)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b:SetPoint("TOPLEFT", x, y)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:SetScript("OnLeave", hideTooltip)
	return b
end

---------------------------------------------------------------- list

local list = { hint = "Press a set to wear it." }
local rows = {}

local function createRow(parent, i)
	local y = -(i - 1) * 37
	local row = CreateFrame("Button", nil, parent)
	row:SetSize(290, 34)
	row:SetPoint("TOPLEFT", 0, y)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(30, 30)
	row.icon:SetPoint("LEFT", 2, 0)
	row.state = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.state:SetPoint("RIGHT", -6, 0)
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
	row.name:SetPoint("RIGHT", row.state, "LEFT", -6, 0)
	row.name:SetJustifyH("LEFT")
	row:SetScript("OnClick", function(self) wear(self.setID) end)
	row:SetScript("OnEnter", setTooltip)
	row:SetScript("OnLeave", hideTooltip)
	row.edit = Window.button(parent, "Edit", 68, 298, y - 2, function()
		Window.go("set", row.setID)
	end)
	return row
end

function list.create(parent)
	for i = 1, Logic.MAX_SETS do rows[i] = createRow(parent, i) end
	list.new = Window.button(parent, "New set from the gear you wear", 366, 0, -Logic.MAX_SETS * 37 - 6, function()
		Window.go("slots")
	end)
end

function list.refresh()
	local sets = Sets.list()
	for i, row in ipairs(rows) do
		local set = sets[i]
		row.setID = set and set.id
		row:SetShown(set ~= nil)
		row.edit:SetShown(set ~= nil)
		if set then
			local text, kind = Logic.describe(set)
			row.icon:SetTexture(set.icon or QUESTION_MARK)
			row.name:SetText(set.name)
			row.state:SetText(text)
			row.state:SetTextColor(unpack(COLORS[kind]))
		end
	end
	list.new:SetEnabled(#sets < Logic.MAX_SETS)
	Window.setHint(#sets == 0 and "No sets yet. Put your gear on and make one." or list.hint)
	return rows[1].setID and rows[1] or list.new
end

-- arg: the set to put the cursor on.
function list.show(id)
	local first = list.refresh()
	for _, row in ipairs(rows) do
		if id and row.setID == id then return row end
	end
	return first
end

function list.hide()
	hideTooltip()
end

Window.register("list", list)

---------------------------------------------------------------- set

local set = {}

function set.create(parent)
	set.icon = parent:CreateTexture(nil, "ARTWORK")
	set.icon:SetSize(40, 40)
	set.icon:SetPoint("TOPLEFT", 0, 0)
	set.name = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	set.name:SetPoint("TOPLEFT", 50, -3)
	set.state = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	set.state:SetPoint("TOPLEFT", 50, -24)

	local function add(i, label, fn)
		return Window.button(parent, label, 366, 0, -56 - (i - 1) * 38, fn)
	end
	set.wear = add(1, "Wear", function() wear(set.id) end)
	add(2, "Save the gear you wear into this set", function() Window.go("slots", set.id) end)
	add(3, "Rename", function() Window.go("name", { id = set.id }) end)
	add(4, "Change icon", function() Window.go("icon", set.id) end)
	add(5, "Delete", function() Window.go("delete", set.id) end)
end

function set.refresh()
	local s = Sets.get(set.id)
	if not s then
		Window.go("list")
		return
	end
	local text, kind = Logic.describe(s)
	set.icon:SetTexture(s.icon or QUESTION_MARK)
	set.name:SetText(s.name)
	set.state:SetText(text)
	set.state:SetTextColor(unpack(COLORS[kind]))
end

function set.show(id)
	set.id = id
	set.refresh()
	return set.wear
end

function set.back()
	Window.go("list", set.id)
end

Window.register("set", set)

---------------------------------------------------------------- slots

local slots = { hint = "Bright slots are saved, dark ones are left alone." }
local slotButtons = {}

local function drawSlots()
	local worn = Sets.wornIcons()
	for _, b in ipairs(slotButtons) do
		local skip = slots.ignored[b.slot.id]
		b.icon:SetTexture(worn[b.slot.id] or b.empty)
		b.icon:SetDesaturated(skip and true or false)
		b.icon:SetAlpha(skip and 0.35 or 1)
		b.skip:SetShown(skip and true or false)
	end
	slots.save:SetEnabled(Logic.countSaved(slots.ignored) > 0)
end

local function describeSlot(b)
	local text
	if slots.ignored[b.slot.id] then
		text = "left alone"
	elseif GetInventoryItemTexture("player", b.slot.id) then
		text = "saved"
	else
		text = "saved as empty: the set takes this slot's item off"
	end
	Window.setStatus(b.slot.label .. ": " .. text)
end

function slots.create(parent)
	for i, slot in ipairs(Logic.SLOTS) do
		local col, row = (i - 1) % 5, math.floor((i - 1) / 5)
		local b = iconButton(parent, 56, 20 + col * 68, -row * 68)
		local _, empty = C_PaperDollInfo.GetInventorySlotInfo(slot.key)
		b.slot, b.empty = slot, empty or QUESTION_MARK
		b.skip = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.skip:SetPoint("BOTTOM", 0, 3)
		b.skip:SetText("skip")
		b:SetScript("OnClick", function(self)
			slots.ignored[slot.id] = not slots.ignored[slot.id] or nil
			drawSlots()
			describeSlot(self)
		end)
		b:SetScript("OnEnter", function(self)
			describeSlot(self)
			if GetInventoryItemTexture("player", slot.id) then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetInventoryItem("player", slot.id)
			end
		end)
		slotButtons[i] = b
	end
	slots.save = Window.button(parent, "", 366, 0, -290, function()
		if not slots.id then
			Window.go("name", { ignored = slots.ignored })
		elseif Sets.save(slots.id, slots.ignored) then
			local s = Sets.get(slots.id)
			Window.go("set", slots.id)
			Window.setStatus("Saved" .. (s and (" " .. s.name) or "") .. ".")
		end
	end)
end

slots.refresh = drawSlots

-- id: the set to save over; nil for a new one.
function slots.show(id)
	slots.id = id
	slots.ignored = id and Sets.ignoredSlots(id) or Logic.defaultIgnored(Sets.wornIcons())
	slots.save:SetText(id and "Save over this set" or "Next: name the set")
	drawSlots()
	return slots.save
end

function slots.back()
	if slots.id then Window.go("set", slots.id) else Window.go("list") end
end

function slots.hide()
	hideTooltip()
	Window.setStatus("")
end

Window.register("slots", slots)

---------------------------------------------------------------- name

local name = { hint = "Pick a name, or type your own." }
local nameButtons = {}

local function useName(text)
	local own = name.id and Sets.get(name.id)
	local good, why = Logic.checkName(text, Sets.names(), own and own.name)
	if not good then
		Window.setStatus(why)
		return
	end
	name.box:ClearFocus()
	if name.id then
		Sets.modify(name.id, good)
		Window.go("set", name.id)
		Window.setStatus("Renamed to " .. good .. ".")
	elseif Sets.create(good, name.ignored) then
		local made = Sets.find(good)
		Window.go("list", made and made.id)
		Window.setStatus("Saved " .. good .. ".")
	end
end

function name.create(parent)
	name.box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	name.box:SetSize(230, 30)
	name.box:SetPoint("TOPLEFT", 8, 0)
	name.box:SetAutoFocus(false)
	name.box:SetMaxLetters(Logic.MAX_NAME)
	name.box:SetScript("OnEnterPressed", function(self) useName(self:GetText()) end)
	name.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	Window.button(parent, "Use this name", 116, 250, 0, function() useName(name.box:GetText()) end)
	for i = 1, 10 do
		local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
		nameButtons[i] = Window.button(parent, "", 178, col * 188, -48 - row * 38, function(self)
			useName(self:GetText())
		end)
	end
end

-- arg.id: the set to rename; arg.ignored: slots a new set leaves alone.
function name.show(arg)
	name.id, name.ignored = arg.id, arg.ignored
	local s = arg.id and Sets.get(arg.id)
	name.box:SetText(s and s.name or "")
	local names = Logic.suggestNames(Sets.names(), #nameButtons)
	for i, b in ipairs(nameButtons) do
		b:SetShown(names[i] ~= nil)
		if names[i] then b:SetText(names[i]) end
	end
	return names[1] and nameButtons[1] or name.box
end

function name.back()
	if name.id then Window.go("set", name.id) else Window.go("slots") end
end

function name.hide()
	name.box:ClearFocus()
end

Window.register("name", name)

---------------------------------------------------------------- icon

local icon = { hint = "Pick an icon from the gear you wear." }
local iconButtons = {}

function icon.create(parent)
	for i = 1, #Logic.SLOTS do
		local col, row = (i - 1) % 5, math.floor((i - 1) / 5)
		local b = iconButton(parent, 56, 20 + col * 68, -row * 68)
		b:SetScript("OnClick", function(self)
			local s = Sets.get(icon.id)
			if s then Sets.modify(icon.id, s.name, self.texture) end
			Window.go("set", icon.id)
		end)
		iconButtons[i] = b
	end
end

function icon.show(id)
	icon.id = id
	local worn, used = Sets.wornIcons(), {}
	local choices = {}
	for _, slot in ipairs(Logic.SLOTS) do
		local texture = worn[slot.id]
		if texture and not used[texture] then
			used[texture] = true
			choices[#choices + 1] = texture
		end
	end
	for i, b in ipairs(iconButtons) do
		b.texture = choices[i]
		b:SetShown(choices[i] ~= nil)
		b.icon:SetTexture(choices[i])
	end
	return choices[1] and iconButtons[1]
end

function icon.back()
	Window.go("set", icon.id)
end

Window.register("icon", icon)

---------------------------------------------------------------- delete

local del = { hint = "Your items stay; only the set goes." }

function del.create(parent)
	del.text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	del.text:SetPoint("TOPLEFT", 0, -6)
	del.yes = Window.button(parent, "Delete", 178, 0, -44, function()
		local s = Sets.get(del.id)
		Sets.delete(del.id)
		Window.go("list")
		Window.setStatus(s and ("Deleted " .. s.name .. ".") or "")
	end)
	del.no = Window.button(parent, "Keep", 178, 188, -44, function() Window.go("set", del.id) end)
end

function del.show(id)
	del.id = id
	local s = Sets.get(id)
	del.text:SetText("Delete " .. (s and s.name or "this set") .. "?")
	return del.no
end

function del.back()
	Window.go("set", del.id)
end

Window.register("delete", del)
