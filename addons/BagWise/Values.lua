-- What an item is worth to us, from raw price reads. Pure logic: no game API.
--
-- `price` is a table of functions (see Price.lua for the game side):
--   value(id)      -> copper or nil   AH value (Auctionator's latest price)
--   vendor(id)     -> copper          what a vendor pays, 0 if nothing
--   sellable(id)   -> bool, reason    can go on the AH (not bound, not a quest item)

local _, ns = ...

local Values = {}
ns.Values = Values

-- A vendor sells an item for about four times what it pays for it (Classic rule, verify on
-- Forever). Used only to estimate a reagent or recipe that has no AH price.
Values.VENDOR_MARKUP = 4

function Values.new(price, settings)
	local v = { price = price, cut = settings.ahCut }

	-- AH proceeds after the cut, or nil when the item can't go on the AH or has no price.
	function v.ahNet(id)
		if not price.sellable(id) then return nil end
		local value = price.value(id)
		return value and value * (1 - v.cut) or nil
	end

	-- What you give up by using an owned item: the better of AH proceeds and vendor.
	function v.sell(id)
		local net = v.ahNet(id) or 0
		local vendor = price.vendor(id) or 0
		return math.max(net, vendor)
	end

	-- What it costs to get one more: AH value, else an estimate from the vendor price.
	-- Returns cost, estimated (true when it is the vendor estimate), or nil when unknown.
	function v.buy(id)
		local value = price.value(id)
		if value then return value, false end
		local vendor = price.vendor(id) or 0
		if vendor > 0 then return vendor * Values.VENDOR_MARKUP, true end
		return nil
	end

	return v
end

-- Median of a list of numbers; nil for an empty list.
function Values.median(list)
	if #list == 0 then return nil end
	local t = {}
	for i, v in ipairs(list) do t[i] = v end
	table.sort(t)
	local m = math.floor((#t + 1) / 2)
	if #t % 2 == 1 then return t[m] end
	return (t[m] + t[m + 1]) / 2
end

-- Summary of an Auctionator price history (newest day first or any order):
--   history: { { rawDay, minSeen, available }, ... }
-- Returns { median = median daily low over the `days` scan days up to the newest,
--           listed = units listed on the newest day, days = scan days used }, or nil.
function Values.market(history, days)
	local newest
	for _, h in ipairs(history or {}) do
		if h.rawDay and (not newest or h.rawDay > newest.rawDay) then newest = h end
	end
	if not newest then return nil end
	local lows = {}
	for _, h in ipairs(history) do
		if h.rawDay and h.minSeen and h.rawDay > newest.rawDay - days then lows[#lows + 1] = h.minSeen end
	end
	return { median = Values.median(lows), listed = newest.available, days = #lows }
end
