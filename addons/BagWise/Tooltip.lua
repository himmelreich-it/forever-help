-- Item tooltip lines (design 6.2): one line per route that applies, the verdict first; a route
-- that doesn't qualify shows greyed out with its reason.
-- Forever can make tooltip data secret (combat, instances), so reads are guarded with
-- issecretvalue and the block simply doesn't appear then.

local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip

local GOLD = "|cffffd100"
local GREY = "|cff808080"
local WHITE = "|cffffffff"

local function profText(needs, key)
	local n = needs[key]
	if not n then return "" end
	local parts = {}
	for _, p in ipairs(n.profs) do
		parts[#parts + 1] = ("%s %d -> %d"):format(p.name or "?", p.from, p.to)
	end
	return " (" .. table.concat(parts, ", ") .. ")"
end

local function line(label, text, dim)
	return { (dim and GREY or GOLD) .. label .. "|r", (dim and GREY or WHITE) .. text .. "|r", dim = dim }
end

-- Lines for a verdict, also used by the to-do window: list of { label, text, dim }.
function Tooltip.lines(v)
	local out = {}
	local c = ns.Engine.ctx()
	-- Level
	if v.level.own > 0 then
		out[#out + 1] = line("Level", ("use %d%s"):format(v.level.own, profText(v.needs, v.holder)))
	end
	for _, g in ipairs(v.level.give) do
		out[#out + 1] = line("Level", ("keep %d -> %s%s"):format(g.count, ns.Chars.displayName(g.key), profText(v.needs, g.key)))
	end
	if v.level.total == 0 then
		for key, n in pairs(v.needs) do
			out[#out + 1] = line("Level", ("%s needs %d%s"):format(ns.Chars.displayName(key), n.total, profText(v.needs, key)), true)
		end
	end
	-- Craft
	local cr = v.craft
	local e = cr.best
	if e then
		local who = e.crafter ~= v.holder and (" by " .. ns.Chars.displayName(e.crafter)) or ""
		local learn = ""
		if not e.known then
			learn = ("  [learn: %s, %s]"):format(e.learnSource or "?", ns.money(e.learnCost))
		end
		local name = e.opt.name or "?"
		if cr.count > 0 then
			local trial = e.trial and "  (trial batch: no sales history yet)" or ""
			out[#out + 1] = line("Craft", ("%d -> %s%s  +%s each%s%s"):format(cr.count, name, who, ns.money(e.perUnit), learn, trial))
		elseif v.count == 0 then
			out[#out + 1] = line("Craft", ("%s%s %s each%s"):format(name, who, ns.money(e.perUnit), learn), true)
		else
			local why = cr.reason or e.reason or "none left"
			out[#out + 1] = line("Craft", ("%s%s %s each (%s)%s"):format(name, who, ns.money(e.perUnit), why, learn), true)
		end
	end
	-- Sell
	local s = v.sell
	local spd = ns.Outcomes.summary(s.outcomes)
	if s.count > 0 then
		out[#out + 1] = line("Sell", ("%s each · %s · %s"):format(ns.money(s.value), spd, s.source or "?"))
	elseif v.count == 0 then
		if s.value and not s.reason then
			out[#out + 1] = line("Sell", ("AH %s each · %s · %s"):format(ns.money(s.value), spd, s.source or "?"), true)
		end
	elseif s.left > 0 then
		local what = s.action == "vendor" and ("vendor %s"):format(ns.money(s.vendor)) or "keep"
		local detail = s.value and (" · AH %s · %s"):format(ns.money(s.value), spd) or ""
		out[#out + 1] = line("Sell", ("%s: %s%s"):format(what, s.reason or "?", detail), true)
	end
	if c and not ns.Recipes.ready and ns.Recipes.expected() then
		out[#out + 1] = line("", "recipes still loading", true)
	end
	return out
end

local function addLines(tooltip, lines)
	tooltip:AddLine(ns.title, 0.4, 0.8, 1)
	for _, l in ipairs(lines) do
		tooltip:AddLine("  " .. l[1] .. "  " .. l[2])
	end
end

local function onItem(tooltip, data)
	if not ns.db or not data or issecretvalue(data) then return end
	local id = data.id
	if issecretvalue(id) or type(id) ~= "number" then return end
	if not tooltip.AddLine then return end
	-- Only the main tooltip: comparison tooltips fire after it with the equipped item.
	if tooltip == GameTooltip then Tooltip.lastItemID = id end
	local v = ns.Engine.verdict(id)
	if not v then return end
	local lines = Tooltip.lines(v)
	if #lines == 0 then return end
	addLines(tooltip, lines)
end

-- BagPad fades Blizzard's tooltip on bag and bank slots and shows the item in its own detail panel,
-- built from C_TooltipInfo data, so lines added to GameTooltip never show there. With BagPad our
-- lines go into a tooltip of our own above the bags, shown while a slot has the mouse or the
-- gamepad cursor. Bag slots report that through Blizzard's EventRegistry events (the ones BagPad
-- itself listens to); bank slots through a post-hook on their OnEnter/OnLeave.
local tip, tipOwner
local bankWin, syncedSlot, syncedItem, bankWanted -- BagPad bank window, see syncBank
local watched = setmetatable({}, { __mode = "k" })
local bagpadSlots = setmetatable({}, { __mode = "k" }) -- BagPad bank window slots we've shown the box for

local function hideTip(button)
	if tip and (not button or tipOwner == button) then
		-- A BagPad bank box that goes away must be shown again by the next sync.
		if tipOwner and bagpadSlots[tipOwner] then syncedSlot, syncedItem = nil, nil end
		tip:Hide()
		tipOwner = nil
	end
end

-- The outer edges of a frame and its visible children, in screen pixels. BagPad draws its window
-- and detail panel as children of Blizzard's bag frame, larger than the frame itself, so the
-- frame's own edges would put the box over the items.
local function extent(frame)
	local s = frame:GetEffectiveScale()
	local l, b, r, t = frame:GetLeft(), frame:GetBottom(), frame:GetRight(), frame:GetTop()
	if not l then return nil end
	l, b, r, t = l * s, b * s, r * s, t * s
	for _, child in ipairs({ frame:GetChildren() }) do
		if child:IsVisible() and child:GetLeft() then
			local cs = child:GetEffectiveScale()
			l = math.min(l, child:GetLeft() * cs)
			b = math.min(b, child:GetBottom() * cs)
			r = math.max(r, child:GetRight() * cs)
			t = math.max(t, child:GetTop() * cs)
		end
	end
	return l, b, r, t
end

-- Outside the bag window, so it never covers items or buttons however big the bags get: above it
-- when there's room, else below, else beside it; only when none fits, over its top edge.
local function place(anchor)
	tip:ClearAllPoints()
	local l, b, r, t = extent(anchor)
	local ts = tip:GetEffectiveScale()
	local w, h = tip:GetWidth() * ts, tip:GetHeight() * ts
	local sw, sh = UIParent:GetWidth() * UIParent:GetEffectiveScale(), UIParent:GetHeight() * UIParent:GetEffectiveScale()
	local x, y -- bottom-left corner in screen pixels
	if not l then
		tip:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 4)
		return
	elseif sh - t >= h + 4 then
		x, y = r - w, t + 4
	elseif b >= h + 4 then
		x, y = r - w, b - 4 - h
	elseif sw - r >= w + 4 then
		x, y = r + 4, t - h
	elseif l >= w + 4 then
		x, y = l - 4 - w, t - h
	else
		x, y = r - w, t - h
	end
	tip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", math.max(0, x) / ts, math.max(0, y) / ts)
end

local function showTip(button, itemID, anchor)
	hideTip()
	if itemID then Tooltip.lastItemID = itemID end
	local v = itemID and ns.Engine.verdict(itemID)
	local lines = v and Tooltip.lines(v)
	if not lines or #lines == 0 then return end
	tip:SetOwner(UIParent, "ANCHOR_NONE")
	addLines(tip, lines)
	tip:Show()
	place(anchor)
	tipOwner = button
end

-- Whether the slot still has the mouse or the gamepad cursor.
-- In gamepad mode the hidden mouse pointer can still rest on the slot, so mouse-over alone isn't
-- enough: when Blizzard's tooltip has moved to another owner (Clean Up Bags, a bag button), or
-- the gamepad cursor is somewhere else, the slot has lost focus.
local function stillFocused(button)
	if not button:IsVisible() then return false end
	-- BagPad's bank slots: the rule BagPad itself uses (see syncBank below).
	if bagpadSlots[button] then return bankWanted() == button end
	if GameTooltip:IsShown() and GameTooltip:GetOwner() ~= button then return false end
	local nav = rawget(_G, "SmartNavigation")
	local current = nav and nav.currentButton
	if current then return current == button end
	return button:IsMouseOver()
end

local function onBagEnter(_, button)
	local ok, err = pcall(function()
		local info = C_Container.GetContainerItemInfo(button:GetBagID(), button:GetID())
		local anchor = ContainerFrameCombinedBags:IsShown() and ContainerFrameCombinedBags or button:GetParent()
		showTip(button, info and info.itemID, anchor)
	end)
	if not ok then ns.Deps.fail("bag tooltip", err) end
end

-- Called by Icons for each bank slot button it draws on.
function Tooltip.watchBankButton(button)
	if not tip or watched[button] then return end
	watched[button] = true
	button:HookScript("OnEnter", function(self)
		local ok, err = pcall(function()
			local info = C_Container.GetContainerItemInfo(self:GetBankTabID(), self:GetContainerSlotID())
			showTip(self, info and info.itemID, BankFrame)
		end)
		if not ok then ns.Deps.fail("bank tooltip", err) end
	end)
	button:HookScript("OnLeave", hideTip)
end

-- BagPad hides Blizzard's bank (alpha 0) and draws its own window, BagPadBankWindow, whose slots
-- are plain frames carrying .element = { kind = "slot", bag, slot }. The box follows the slot
-- BagPad itself would describe: the selected one, while the bank window has gamepad focus or the
-- mouse is on that slot (BagPad's own HasFocus/Hovered rule). BagPad runs UpdateFocus every 0.1 s
-- while the window is open, so a post-hook on it (plus SelectElement, for an instant response)
-- keeps the box in step on open, focus changes, re-renders and deposits.
bankWanted = function()
	local e = bankWin and bankWin.selected
	local slot = type(e) == "table" and e.kind == "slot" and e.frame
	if not slot or not slot:IsVisible() then return nil end
	local ok, focused = pcall(bankWin.HasFocus, bankWin)
	if not (ok and focused) then
		-- BagPad's Hovered() checks mouse mode: in gamepad mode the hidden pointer may rest here.
		local okH, hovered = pcall(bankWin.Hovered, bankWin)
		if not (okH and hovered and slot:IsMouseOver()) then return nil end
	end
	return slot, e
end

local function syncBank()
	local slot, e = bankWanted()
	if not slot then
		syncedSlot, syncedItem = nil, nil
		if tipOwner and bagpadSlots[tipOwner] then hideTip() end
		return
	end
	local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
	local id = info and info.itemID
	if syncedSlot == slot and syncedItem == id then return end
	bagpadSlots[slot] = true
	showTip(slot, id, bankWin.frame or slot:GetParent())
	-- After showTip, whose hideTip clears these. An item without lines stays synced, so it isn't
	-- retried every tick.
	syncedSlot, syncedItem = slot, id
end

function Tooltip.watchBagPadBank(win)
	if not tip then return end
	bankWin = win
	local function hook(name)
		hooksecurefunc(win, name, function()
			local ok, err = pcall(syncBank)
			if not ok then ns.Deps.fail("BagPad bank tooltip", err) end
		end)
	end
	hook("UpdateFocus")
	hook("SelectElement")
end

local function startOwnTip()
	if ns.Deps.bagAddon() ~= "BagPad" then return end
	-- Created at login, never while the bags are open (BagPad's taint notes).
	tip = CreateFrame("GameTooltip", "BagWiseTooltip", UIParent, "GameTooltipTemplate")
	-- Closing the bags or moving the gamepad cursor away doesn't always fire ExitButton.
	local elapsed = 0
	tip:HookScript("OnUpdate", function(_, dt)
		elapsed = elapsed + dt
		if elapsed < 0.1 then return end
		elapsed = 0
		if tipOwner and not stillFocused(tipOwner) then hideTip() end
	end)
	EventRegistry:RegisterCallback("ContainerFrameItemButton.EnterButton", onBagEnter, Tooltip)
	EventRegistry:RegisterCallback("ContainerFrameItemButton.ExitButton", function(_, button) hideTip(button) end, Tooltip)
end

ns.part("tooltip", function()
	startOwnTip()
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
		local ok, err = pcall(onItem, tooltip, data)
		if not ok then ns.Deps.fail("tooltip", err) end
	end)
end)
