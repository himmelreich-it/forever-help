-- What an item is worth to us, from raw price reads. Pure logic: no game API.
--
-- `price` is a table of functions (see Price.lua for the game side):
--   value(id)      -> copper or nil   AH value (Auctionator if fresh, else TSM)
--   vendor(id)     -> copper          what a vendor pays, 0 if nothing
--   soldPerDay(id) -> number or nil   region sales per day (TSM)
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
