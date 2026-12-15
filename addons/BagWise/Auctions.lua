-- Records what happens to your own auctions (rules in Outcomes.lua) and answers "how does this
-- item sell for us" for Verdict. Saved in BagWiseDB.auctions, upload-ready: no character names
-- in the log records.
--
-- Forever notes:
--   * Forever's AH is the modern one (C_AuctionHouse, Blizzard_AuctionHouseUI's Camelot files).
--   * The owned list is only read after a full result (HasFullOwnedAuctionResults): a list read
--     before the query is answered is empty and would close every pending auction.
--   * We ask for the list through Auctionator's AH queue (Auctionator.AH.QueryOwnedAuctions), so
--     our query doesn't trip the AH throttle in the middle of Auctionator's own. No Blizzard
--     frames are hooked: addons that touch them have broken the gamepad UI before.
--   * Sold and expired notifications arrive anywhere while you're online (ChatFrameUtil says so),
--     with the auction ID when the game gives one (nilable).
--   * buyoutAmount of an owned commodity auction is taken as the unit price (verify).

local _, ns = ...

local Auctions = {}
ns.Auctions = Auctions

local O = ns.Outcomes
local KEEP_DAYS = 90
-- Lower bound of each time-left band, in seconds (Enum.AuctionHouseTimeLeftBand).
local BAND_MIN = { [0] = 0, [1] = 1800, [2] = 7200, [3] = 43200 }

Auctions.counts = { snapshots = 0, events = 0, notes = 0, lastSnapshot = nil }

local function st()
	return ns.db.auctions
end

local function group()
	local c = ns.Chars.me()
	if not c or not c.faction then return nil end
	return { faction = c.faction, ruleset = c.ruleset or ns.Chars.ruleset() }
end

local function closed(records)
	if records and #records > 0 then ns.Engine.changed("prices") end
end

local function readOwned()
	local list = {}
	for _, a in ipairs(C_AuctionHouse.GetOwnedAuctions() or {}) do
		local id = a.itemKey and a.itemKey.itemID
		if id and a.auctionID then
			local left = a.timeLeftSeconds
			if not left and a.timeLeft then left = BAND_MIN[a.timeLeft] end
			list[#list + 1] = {
				id = a.auctionID, item = id, qty = a.quantity or 1,
				status = a.status == Enum.AuctionStatus.Sold and "sold" or "active",
				timeLeft = left, unit = a.buyoutAmount,
			}
		end
	end
	return list
end

local function snapshot()
	if not C_AuctionHouse.HasFullOwnedAuctionResults() then return end
	local _, key = ns.Chars.me()
	local g = group()
	if not key or not g then return end
	Auctions.counts.snapshots = Auctions.counts.snapshots + 1
	Auctions.counts.lastSnapshot = time()
	O.snapshot(st(), key, g, readOwned(), time())
	ns.Engine.changed("prices") -- results and listed counts
end

local queryPending = false
local function query(delay)
	if queryPending then return end
	queryPending = true
	C_Timer.After(delay, function()
		queryPending = false
		ns.Deps.call("Auctionator.AH.QueryOwnedAuctions", { { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } })
	end)
end

local function event(id, kind)
	local _, key = ns.Chars.me()
	if not key or not id then return end
	Auctions.counts.events = Auctions.counts.events + 1
	local r = O.event(st(), key, id, kind, time())
	closed(r and { r })
end

local function notification(kind, auctionID)
	local N = Enum.AuctionHouseNotification
	if kind == N.AuctionSold then
		Auctions.counts.notes = Auctions.counts.notes + 1
		event(auctionID, "soldNote")
	elseif kind == N.AuctionExpired then
		Auctions.counts.notes = Auctions.counts.notes + 1
		event(auctionID, "expired")
	end
end

-- Sales history of an item for the current faction + ruleset, or nil.
function Auctions.stats(itemID)
	local g = group()
	if not g or not ns.db.auctions then return nil end
	local s = ns.settings
	return O.stats(st(), itemID, g, time(), s.outcomeDays, s.craftRecentDays)
end

function Auctions.pendingCount()
	local n = 0
	for _, mine in pairs(st().pending) do
		for _ in pairs(mine) do n = n + 1 end
	end
	return n
end

ns.part("auctions", function()
	ns.db.auctions = O.init(ns.db.auctions)
	O.prune(st(), time(), KEEP_DAYS)
	ns.on("AUCTION_HOUSE_SHOW", function() query(1) end)
	ns.on("AUCTION_HOUSE_AUCTION_CREATED", function() query(2) end)
	ns.on("OWNED_AUCTIONS_UPDATED", snapshot)
	ns.on("AUCTION_HOUSE_AUCTIONS_EXPIRED", function(id) event(id, "expired") end)
	ns.on("AUCTION_CANCELED", function(id)
		event(id, "cancelled")
		query(2)
	end)
	ns.on("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", function(kind, _, auctionID) notification(kind, auctionID) end)
end)
