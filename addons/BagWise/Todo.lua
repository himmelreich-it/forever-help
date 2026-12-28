-- The to-do window (design 6.3): mail to alts, post on the AH, craft, learn a recipe, plus one
-- summary line per alt. Opens from /bw, the minimap button or a key binding, and by itself at
-- the mailbox, the AH, and a merchant that sells a recipe on the learn list.
-- Forever scrambles creature IDs, so the merchant check reads the merchant's stock
-- (GetMerchantItemID), never the NPC.
-- Gamepad: the window opens and closes through ShowUIPanel / HideUIPanel, as GearPad's does, so
-- Blizzard's FrameControlsManager focuses it and B (circle) closes it. It has no UIPanelWindows
-- entry, so those calls only show/hide and broadcast. A hide from elsewhere (Escape via
-- UISpecialFrames) is broadcast from OnHide. The manager refuses addon calls in combat, so in
-- combat the window shows and hides plainly, and it closes when combat starts.

local _, ns = ...

local Todo = {}
ns.Todo = Todo

local WIDTH, HEIGHT, ROW = 620, 520, 20
local SECTIONS = {
	{ key = "top", title = "First" },
	{ key = "mail", title = "Mail to alts" },
	{ key = "post", title = "Post on the AH" },
	{ key = "craft", title = "Craft" },
	{ key = "learn", title = "Learn a recipe" },
	{ key = "alts", title = "Alts" },
}

local frame, scroll, child
local rows = {}
local sectionY = {}
local autoOpenedBy
local closing = false -- our own close is under way (see OnHide)

local function holdingsOf(key)
	local c = ns.db.chars[key]
	return c and ns.Chars.holdings(c) or {}
end

local function sortedIDs(t)
	local ids = {}
	for id in pairs(t) do ids[#ids + 1] = id end
	table.sort(ids)
	return ids
end

local function profShort(v, key)
	local n = v.needs[key]
	if not n then return "" end
	local parts = {}
	for _, p in ipairs(n.profs) do parts[#parts + 1] = ("%s %d -> %d"):format(p.name or "?", p.from, p.to) end
	return table.concat(parts, ", ")
end

-- What one holder should do: mail per recipient, posts, crafts and learns.
local function planFor(holder)
	local plan = { mail = {}, post = {}, craft = {}, learn = {} }
	for _, id in ipairs(sortedIDs(holdingsOf(holder))) do
		local v = ns.Engine.verdict(id, holder)
		if v then
			for _, g in ipairs(v.level.give) do
				plan.mail[g.key] = plan.mail[g.key] or {}
				table.insert(plan.mail[g.key], { itemID = id, count = g.count, why = profShort(v, g.key) })
			end
			local cr = v.craft
			local e = cr.best
			if cr.count > 0 then
				local mail
				if e.crafter ~= holder then
					plan.mail[e.crafter] = plan.mail[e.crafter] or {}
					mail = { itemID = id, count = cr.count, why = "to craft " .. e.opt.name }
					table.insert(plan.mail[e.crafter], mail)
				end
				plan.craft[#plan.craft + 1] = {
					crafter = e.crafter, crafts = cr.crafts, e = e, itemID = id, holder = holder, mail = mail,
				}
				if not e.known then
					plan.learn[#plan.learn + 1] = { crafter = e.crafter, e = e }
				end
			end
			if v.sell.count > 0 then
				plan.post[#plan.post + 1] = { itemID = id, count = v.sell.count, s = v.sell }
			end
		end
	end
	return plan
end

local function mailText(key, items)
	local parts = {}
	for _, it in ipairs(items) do
		parts[#parts + 1] = ("%d %s%s"):format(it.count, ns.itemName(it.itemID), it.why ~= "" and (" (" .. it.why .. ")") or "")
	end
	return ns.Chars.displayName(key) .. ": " .. table.concat(parts, ", ")
end

-- Builds the list: { [section] = { { text, onClick, hint } } }, plus recipe items to learn.
function Todo.collect()
	local out = { top = {}, mail = {}, post = {}, craft = {}, learn = {}, alts = {} }
	local learnItems = {}
	local group, me = ns.Chars.group()
	if not group or not ns.Engine.demandReady then
		local text = "Working out the levelling routes..."
		if not ns.Recipes.ready and ns.Recipes.expected() then text = "Waiting for SkillUp's recipes..." end
		out.top[1] = { text = text }
		return out, learnItems
	end
	local keys = sortedIDs(group)
	for _, key in ipairs(keys) do
		for sl, p in pairs(group[key].professions or {}) do
			-- Only professions with recipes; Herbalism and Skinning have no window to open.
			if not p.scannedAt and #ns.Recipes.forSkillLine(sl) > 0 then
				out.top[#out.top + 1] = { text = ("Open %s on %s once"):format(p.name or "?", ns.Chars.displayName(key)) }
			end
		end
	end

	local plans = {}
	for _, key in ipairs(keys) do plans[key] = planFor(key) end
	-- Each holder is capped at the output's sales on its own; share one cap per crafter and recipe
	-- across holders (current character first), and trim the "to craft" mail to match.
	local holders = { me }
	for _, key in ipairs(keys) do
		if key ~= me then holders[#holders + 1] = key end
	end
	local used = {}
	for _, key in ipairs(holders) do
		local kept = {}
		for _, c in ipairs(plans[key].craft) do
			local id = c.crafter .. ":" .. c.e.opt.recipeID
			local left = (c.e.capCrafts or math.huge) - (used[id] or 0)
			c.crafts = math.min(c.crafts, math.max(left, 0))
			used[id] = (used[id] or 0) + c.crafts
			if c.mail then c.mail.count = math.ceil(c.crafts * c.e.opt.perCraft - 1e-9) end
			if c.crafts > 0 then kept[#kept + 1] = c end
		end
		plans[key].craft = kept
		for to, items in pairs(plans[key].mail) do
			local live = {}
			for _, it in ipairs(items) do
				if it.count > 0 then live[#live + 1] = it end
			end
			plans[key].mail[to] = #live > 0 and live or nil
		end
	end
	local mine = plans[me]

	for _, key in ipairs(sortedIDs(mine.mail)) do
		local items = mine.mail[key]
		out.mail[#out.mail + 1] = {
			text = mailText(key, items),
			hint = "At a mailbox: click to attach these (whole stacks)",
			onClick = function() ns.Mail.fill(key, items) end,
		}
	end
	for _, p in ipairs(mine.post) do
		local name = ns.itemName(p.itemID)
		out.post[#out.post + 1] = {
			text = ("%d %s · ~%s each · %s"):format(p.count, name, ns.money(p.s.value), ns.Outcomes.summary(p.s.outcomes)),
			hint = "At the AH: click to search it in Auctionator",
			onClick = function() Todo.search(name) end,
		}
	end
	-- Crafts and learns for me come from every holder's plan (alts may mail me mats). One line per
	-- recipe: holders' crafts add up, capped at the output's sales (each holder is capped alone).
	local merged, order = {}, {}
	for _, key in ipairs(keys) do
		for _, c in ipairs(plans[key].craft) do
			if c.crafter == me then
				local rid = c.e.opt.recipeID
				local m = merged[rid]
				if not m then
					m = { e = c.e, crafts = 0, from = {} }
					merged[rid] = m
					order[#order + 1] = rid
				end
				m.crafts = m.crafts + c.crafts
				if c.holder ~= me then m.from[#m.from + 1] = ns.Chars.displayName(c.holder) end
			end
		end
	end
	for _, rid in ipairs(order) do
		local m = merged[rid]
		local e = m.e
		local via = #e.opt.chain > 1 and (", make " .. ns.recipeName(e.opt.chain[1]) .. " first") or ""
		local from = #m.from > 0 and (", mats from " .. table.concat(m.from, ", ")) or ""
		out.craft[#out.craft + 1] = {
			text = ("%dx %s -> +%s total (%s%s%s)"):format(m.crafts, e.opt.name, ns.money(e.profit * m.crafts),
				e.known and "known" or "learn first", via, from),
		}
	end
	local seenLearn = {}
	for _, key in ipairs(keys) do
		for _, l in ipairs(plans[key].learn) do
			local e = l.e
			local rid = e.opt.recipeID
			if l.crafter == me and not seenLearn[rid] then
				seenLearn[rid] = true
				-- Crafts until the learn cost is earned back, from the profit before the learn share.
				local gross = e.learnCost and e.profit + e.learnCost / math.max(1, ns.settings.learnPaybackCrafts)
				local payback = gross and gross > 0 and math.ceil(e.learnCost / gross) or nil
				out.learn[#out.learn + 1] = {
					text = ("%s · %s · %s%s"):format(e.opt.name, e.learnSource or "?", ns.money(e.learnCost),
						payback and (" · pays back after %d craft%s"):format(payback, payback == 1 and "" or "s") or ""),
				}
				local how = e.opt.crafters[me]
				if how and how.recipeItem then learnItems[how.recipeItem] = true end
			end
		end
	end

	-- One summary line per alt (S19).
	for _, key in ipairs(keys) do
		if key ~= me then
			local todo = {}
			for _, to in ipairs(sortedIDs(plans[key].mail)) do
				local items = plans[key].mail[to]
				local n = 0
				for _, it in ipairs(items) do n = n + it.count end
				todo[#todo + 1] = ("mail %d %s to %s"):format(n, #items == 1 and ns.itemName(items[1].itemID) or "items",
					ns.Chars.displayName(to))
			end
			for _, k2 in ipairs(keys) do
				for _, c in ipairs(plans[k2].craft) do
					if c.crafter == key then todo[#todo + 1] = ("craft %dx %s"):format(c.crafts, c.e.opt.name) end
				end
			end
			if #plans[key].post > 0 then todo[#todo + 1] = ("post %d items"):format(#plans[key].post) end
			if #todo > 0 then
				local shown = {}
				for i = 1, math.min(3, #todo) do shown[i] = todo[i] end
				out.alts[#out.alts + 1] = {
					text = ("%s: %d to do (%s%s)"):format(ns.Chars.displayName(key), #todo, table.concat(shown, ", "),
						#todo > 3 and ", ..." or ""),
				}
			end
		end
	end
	return out, learnItems
end

function Todo.search(name)
	if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then
		ns.print("open the auction house first")
		return
	end
	ns.Deps.call("Auctionator.API.v1.MultiSearchExact", "BagWise", { name })
end

-- Window ------------------------------------------------------------------------------

local function row(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, child)
	r:SetHeight(ROW)
	r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.text:SetPoint("LEFT")
	r.text:SetPoint("RIGHT")
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	r:SetScript("OnClick", function(self)
		if self.onClick then self.onClick() end
	end)
	r:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(self.full, 1, 1, 1, true)
		if self.hint then GameTooltip:AddLine(self.hint, 0.6, 0.8, 1, true) end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	rows[i] = r
	return r
end

function Todo.render()
	if not frame or not frame:IsShown() then return end
	local data = Todo.collect()
	local i, y = 0, 0
	for _, sec in ipairs(SECTIONS) do
		local list = data[sec.key]
		if #list > 0 or sec.key ~= "top" then
			i = i + 1
			local h = row(i)
			h:ClearAllPoints()
			h:SetPoint("TOPLEFT", 4, -y)
			h:SetPoint("TOPRIGHT", -4, -y)
			h.text:SetText("|cffffd100" .. sec.title .. "|r")
			h.full, h.hint, h.onClick = sec.title, nil, nil
			h:Show()
			sectionY[sec.key] = y
			y = y + ROW + 2
			if #list == 0 then
				i = i + 1
				local r = row(i)
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", 12, -y)
				r:SetPoint("TOPRIGHT", -4, -y)
				r.text:SetText("|cff808080nothing|r")
				r.full, r.hint, r.onClick = "nothing", nil, nil
				r:Show()
				y = y + ROW
			end
			for _, l in ipairs(list) do
				i = i + 1
				local r = row(i)
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", 12, -y)
				r:SetPoint("TOPRIGHT", -4, -y)
				r.text:SetText(l.text)
				r.full, r.hint, r.onClick = l.text, l.hint, l.onClick
				r:Show()
				y = y + ROW
			end
			y = y + 6
		end
	end
	for n = i + 1, #rows do rows[n]:Hide() end
	child:SetHeight(math.max(y, 1))
end

local function create()
	frame = CreateFrame("Frame", "BagWiseTodoFrame", UIParent, "BasicFrameTemplateWithInset")
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetFrameStrata("MEDIUM")
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetClampedToScreen(true)
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relPoint, x, y = self:GetPoint()
		ns.db.todo.pos = { point, relPoint, x, y }
	end)
	local pos = ns.db.todo.pos
	if pos then
		frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else
		frame:SetPoint("CENTER")
	end
	frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	frame.title:SetPoint("TOP", 0, -5)
	frame.title:SetText(ns.title)
	scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 10, -30)
	scroll:SetPoint("BOTTOMRIGHT", -30, 10)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(WIDTH - 44, 1)
	scroll:SetScrollChild(child)
	frame:SetScript("OnShow", Todo.render)
	frame:Hide()
	-- B (circle) on the pad: SmartNavigation asks this first; true means handled.
	frame.SmartNavigationCloseHandler = function()
		Todo.close()
		return true
	end
	-- Hidden by someone else (Escape): tell the gamepad manager, or it keeps focus on a hidden frame.
	frame:SetScript("OnHide", function(self)
		autoOpenedBy = nil
		if not closing and not InCombatLockdown() then HideUIPanel(self, nil, true) end
	end)
	table.insert(UISpecialFrames, "BagWiseTodoFrame") -- Escape closes it
end

-- The game's pad cursor can be left suspended with no window open; a window that takes the pad
-- then never gives the buttons back (GearPad's Window.padStuck has the whole story).
local function padStuck()
	return C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
		and SmartNavigation ~= nil and SmartNavigation.isCursorSuspended == true and not SmartNavigation:IsShown()
end

function Todo.show(section)
	if not frame then create() end
	if not frame:IsShown() then
		if InCombatLockdown() then
			frame:Show()
		elseif padStuck() then
			frame:Show() -- mouse only: the pad stays with the game
			ns.print("the game's controller cursor is stuck. Open and close the world map (M on the keyboard) "
				.. "to free it. Until then this window works with the mouse only.")
		else
			ShowUIPanel(frame)
		end
	end
	Todo.render()
	if section and sectionY[section] then scroll:SetVerticalScroll(sectionY[section]) end
end

-- beforeCombat: from ADDON_RESTRICTION_STATE_CHANGED, where HideUIPanel still works (as GearPad).
function Todo.close(beforeCombat)
	if not frame or not frame:IsShown() then return end
	closing = true
	if InCombatLockdown() and not beforeCombat then frame:Hide() else HideUIPanel(frame) end
	closing = false
end

function Todo.toggle()
	if frame and frame:IsShown() then
		Todo.close()
	else
		Todo.show()
		autoOpenedBy = nil
	end
end

local function autoOpen(by, section)
	if not ns.settings.autoOpen then return end
	if frame and frame:IsShown() then
		Todo.show(section)
		return
	end
	Todo.show(section)
	autoOpenedBy = by
end

-- The mailbox, AH and bank close the list however it was opened; a merchant only when it opened it.
local function autoClose(by, always)
	if always or autoOpenedBy == by then Todo.close() end
	autoOpenedBy = nil
end

local function merchantHasRecipe()
	local _, learnItems = Todo.collect()
	if not next(learnItems) then return false end
	for i = 1, GetMerchantNumItems() do
		local id = GetMerchantItemID(i)
		if id and learnItems[id] then return true end
	end
	return false
end

ns.part("todo", function()
	ns.Engine.onUpdate(Todo.render)
	ns.on("MAIL_SHOW", function() autoOpen("mail", "mail") end)
	ns.on("MAIL_CLOSED", function() autoClose("mail", true) end)
	ns.on("AUCTION_HOUSE_SHOW", function() autoOpen("ah", "post") end)
	ns.on("AUCTION_HOUSE_CLOSED", function() autoClose("ah", true) end)
	ns.on("BANKFRAME_CLOSED", function() autoClose("bank", true) end)
	ns.on("MERCHANT_SHOW", function()
		if merchantHasRecipe() then autoOpen("merchant", "learn") end
	end)
	ns.on("MERCHANT_CLOSED", function() autoClose("merchant") end)
	-- Close before combat restricts us: the manager would refuse HideUIPanel and keep the pad's
	-- d-pad and face buttons on a window that is gone (fires before the restriction is active).
	ns.on("ADDON_RESTRICTION_STATE_CHANGED", function(kind, state)
		if kind == Enum.AddOnRestrictionType.Combat and state ~= Enum.AddOnRestrictionState.Inactive then Todo.close(true) end
	end)
end)
