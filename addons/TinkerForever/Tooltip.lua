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
			out[#out + 1] = line("Craft", ("%d -> %s%s  +%s each%s"):format(cr.count, name, who, ns.money(e.perUnit), learn))
		elseif v.count == 0 then
			out[#out + 1] = line("Craft", ("%s%s %s each%s"):format(name, who, ns.money(e.perUnit), learn), true)
		else
			local why = cr.reason or e.reason or "none left"
			out[#out + 1] = line("Craft", ("%s%s %s each (%s)%s"):format(name, who, ns.money(e.perUnit), why, learn), true)
		end
	end
	-- Sell
	local s = v.sell
	local spd = s.soldPerDay and (ns.Verdict.fmtRate(s.soldPerDay) .. "/day") or "?/day"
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
local watched = setmetatable({}, { __mode = "k" })

local function hideTip(button)
	if tip and (not button or tipOwner == button) then
		tip:Hide()
		tipOwner = nil
	end
end

local function showTip(button, itemID, anchor)
	hideTip()
	local v = itemID and ns.Engine.verdict(itemID)
	local lines = v and Tooltip.lines(v)
	if not lines or #lines == 0 then return end
	tip:SetOwner(UIParent, "ANCHOR_NONE")
	addLines(tip, lines)
	tip:Show()
	-- Below the bags, clear of BagPad's header buttons; above them when there's no room below.
	tip:ClearAllPoints()
	local need = (tip:GetHeight() + 8) * tip:GetEffectiveScale()
	local bottom = (anchor:GetBottom() or 0) * anchor:GetEffectiveScale()
	if bottom >= need then
		tip:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
	else
		tip:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 4)
	end
	tipOwner = button
end

-- Whether the slot still has the mouse or the gamepad cursor. Moving the gamepad cursor off the
-- item grid (to the bag buttons) doesn't always fire ExitButton, so this is checked as well.
local function stillFocused(button)
	if not button:IsVisible() then return false end
	if button:IsMouseOver() then return true end
	local nav = rawget(_G, "SmartNavigation")
	return nav ~= nil and nav.currentButton == button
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

local function startOwnTip()
	if ns.Deps.bagAddon() ~= "BagPad" then return end
	-- Created at login, never while the bags are open (BagPad's taint notes).
	tip = CreateFrame("GameTooltip", "TinkerForeverTooltip", UIParent, "GameTooltipTemplate")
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
