-- Price reads (design 4.1): Auctionator if fresh, else TSM market, else TSM region average.
-- Sold per day from TSM's region data. Results are cached per item until Engine clears them.
--
-- Forever notes:
--   * Auctionator's price age is whole days (scan day difference), so the tooltip says "today"
--     or "2 d old", not hours.
--   * TSM rounds custom price results and returns nil for 0, so sold per day is asked for
--     x1000 and divided back, as TSM itself does.

local _, ns = ...

local Price = {}
ns.Price = Price

local CALLER = "TinkerForever"
local cache = {}

function Price.clear()
	wipe(cache)
end

local function tsm(source, id)
	if not ns.Deps.hasTSM() then return nil end
	local v = ns.Deps.call("TSM_API.GetCustomPriceValue", source, "i:" .. id)
	return type(v) == "number" and v or nil
end

local function read(id)
	local p = {}
	if ns.Deps.hasAuctionator() then
		local value = ns.Deps.call("Auctionator.API.v1.GetAuctionPriceByItemID", CALLER, id)
		local age = ns.Deps.call("Auctionator.API.v1.GetAuctionAgeByItemID", CALLER, id)
		if type(value) == "number" and value > 0 and type(age) == "number" and age <= ns.settings.auctionatorMaxAgeDays then
			p.value = value
			p.source = age == 0 and "Auctionator, today" or ("Auctionator, %d d old"):format(age)
		end
	end
	if not p.value then
		local v = tsm("DBMarket", id)
		if v then
			p.value, p.source = v, "TSM market"
		else
			v = tsm("DBRegionMarketAvg", id)
			if v then p.value, p.source = v, "TSM region" end
		end
	end
	if ns.Deps.hasTSMRegion() then
		-- nil here means TSM rounded 0 sales away, so it is 0, not unknown.
		p.soldPerDay = (tsm("DBRegionSoldPerDay * 1000", id) or 0) / 1000
	end
	local info = { C_Item.GetItemInfo(id) }
	-- Not cached by the client yet: ask for it; ITEM_DATA_LOAD_RESULT drops this partial read.
	p.partial = info[1] == nil
	if p.partial then C_Item.RequestLoadItemDataByID(id) end
	local sell = info[11]
	if type(sell) ~= "number" and ns.Deps.hasAuctionator() then
		sell = ns.Deps.call("Auctionator.API.v1.GetVendorPriceByItemID", CALLER, id)
	end
	p.vendor = type(sell) == "number" and sell or 0
	local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(id)
	p.quest = classID == Enum.ItemClass.Questitem
	p.bop = info[14] == Enum.ItemBind.OnAcquire
	return p
end

local function get(id)
	local p = cache[id]
	if not p then
		p = read(id)
		cache[id] = p
	end
	return p
end

-- A partial read is replaced once the client has the item.
ns.on("ITEM_DATA_LOAD_RESULT", function(id, ok)
	if ok and cache[id] and cache[id].partial then
		cache[id] = nil
		ns.Engine.changed("item")
	end
end)

-- The raw price functions Values and Verdict take (see Values.lua).
-- `bound` is the set of item IDs seen bound in the holder's bags.
function Price.functions(bound)
	return {
		value = function(id) return get(id).value end,
		source = function(id) return get(id).source end,
		vendor = function(id) return get(id).vendor end,
		soldPerDay = function(id) return get(id).soldPerDay end,
		sellable = function(id)
			local p = get(id)
			if p.quest then return false, "quest item" end
			if p.bop or (bound and bound[id]) then return false, "soulbound" end
			return true
		end,
	}
end
