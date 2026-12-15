-- Price reads (design 4.1), Auctionator only: its latest price for Sell and reagents, and for a
-- craft's output the lower of that and the median daily low of the last week, so one odd listing
-- doesn't make a craft look profitable. How an item sells for us comes from Auctions.lua (our own
-- sold and expired auctions). Results are cached per item until Engine clears them.
--
-- Forever notes:
--   * Auctionator's price age is whole days (scan day difference), so the tooltip says "today"
--     or "2 d old", not hours.
--   * Auctionator has no public call for its history; Deps.method reads it through its database
--     object (GetPriceHistory), guarded, and /bw check says whether that works.
--   * TradeSkillMaster isn't used: it breaks the gamepad UI, and its sales are region estimates
--     that can't tell sold from expired.

local _, ns = ...

local Price = {}
ns.Price = Price

local CALLER = "BagWise"
local cache = {}

function Price.clear()
	wipe(cache)
end

local MARKET_DAYS = 7

local function read(id)
	local p = {}
	if ns.Deps.hasAuctionator() then
		local value = ns.Deps.call("Auctionator.API.v1.GetAuctionPriceByItemID", CALLER, id)
		local age = ns.Deps.call("Auctionator.API.v1.GetAuctionAgeByItemID", CALLER, id)
		if type(value) == "number" and value > 0 then
			p.value = value
			p.age = type(age) == "number" and age or nil
			p.source = p.age == 0 and "Auctionator, today" or ("Auctionator, %s d old"):format(tostring(p.age or "?"))
		end
		if ns.Deps.hasAuctionatorHistory() then
			local history = ns.Deps.method("Auctionator.Database", "GetPriceHistory", tostring(id))
			p.market = type(history) == "table" and ns.Values.market(history, MARKET_DAYS) or nil
		end
		p.outcomes = ns.Auctions.stats(id)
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
		age = function(id) return get(id).age end,
		-- Output value for a craft: the lower of the latest price and the week's median low.
		craftValue = function(id)
			local p = get(id)
			local m = p.market and p.market.median
			if p.value and m then return math.min(p.value, m) end
			return p.value
		end,
		listed = function(id) local m = get(id).market return m and m.listed end,
		outcomes = function(id) return get(id).outcomes end,
		sellable = function(id)
			local p = get(id)
			if p.quest then return false, "quest item" end
			if p.bop or (bound and bound[id]) then return false, "soulbound" end
			return true
		end,
	}
end
