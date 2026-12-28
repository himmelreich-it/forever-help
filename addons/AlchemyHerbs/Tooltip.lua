-- One line on item tooltips for the route's herbs and vials: how many to keep, so another addon's
-- "auction it" or "vendor it" doesn't cost you herbs you need.
-- Blizzard's own bag slots show it; an addon that hides the game tooltip on bag slots hides it too.
-- Forever can make tooltip data secret (combat, instances): then there is no line.

local _, ns = ...

local function onItem(tooltip, data)
	if tooltip ~= GameTooltip or not data or issecretvalue(data) then return end
	local id = data.id
	if issecretvalue(id) or not ns.Route.ITEMS[id] then return end
	local state = ns.compute()
	if not state then return end
	for _, row in ipairs(state.rows) do
		if row.id == id then
			local text = ns.Logic.keepText(row, state.plan.to)
			if ns.bankStatus() then text = text .. " (bank not counted)" end
			tooltip:AddLine(ns.title .. ": " .. text, 0.4, 0.8, 1, true)
			return
		end
	end
end

ns.part("tooltip", function()
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, onItem)
end)
