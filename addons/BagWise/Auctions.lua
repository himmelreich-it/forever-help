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
--   * What ended while the character was offline is settled from the inbox: "Auction expired" mails
--     and sale invoices, read when a mailbox opens. Reading only: nothing is hooked or taken.
--     A mail's arrival is its days left counted back from 30, as TSM's Forever build does (verify).
--   * buyoutAmount of an owned commodity auction is taken as the unit price (verify).

local _, ns = ...

local Auctions = {}
ns.Auctions = Auctions

local O = ns.Outcomes
local KEEP_DAYS = 90
-- Lower bound of each time-left band, in seconds (Enum.AuctionHouseTimeLeftBand).
local BAND_MIN = { [0] = 0, [1] = 1800, [2] = 7200, [3] = 43200 }

local DAY = 86400
local MAIL_DAYS = 30

Auctions.counts = { snapshots = 0, events = 0, notes = 0, lastSnapshot = nil }
Auctions.lastMails = {} -- auction mails in the last inbox read, for /bw check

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

-- Auction mail -----------------------------------------------------------------

local function expiredItem(index)
	local item, qty = nil, 0
	for i = 1, ATTACHMENTS_MAX_RECEIVE do
		if HasInboxItem(index, i) then
			local _, id, _, count = GetInboxItem(index, i)
			if not id or item and id ~= item then return nil end -- not loaded yet, or not an auction's mail
			item, qty = id, qty + (count or 1)
		end
	end
	return item, qty
end

-- Item ID for the name on a sale invoice, among the items we could have sold. The second result is
-- true when a name isn't loaded yet.
local function itemByName(name, items)
	local loading = false
	for id in pairs(items) do
		local known = C_Item.GetItemNameByID(id)
		if not known then
			C_Item.RequestLoadItemDataByID(id)
			loading = true
		elseif name == known or name:sub(1, #known + 4) == known .. " of " then -- "... of the Bear"
			return id
		end
	end
	return nil, loading
end

local retries = 0
local function readInbox()
	local _, key = ns.Chars.me()
	local g = group()
	if not key or not g then return end
	local expiredText = AUCTION_EXPIRED_MAIL_SUBJECT:gsub("%%s", "")
	local items = O.mailItems(st(), key, g)
	local now, mails, wait = time(), {}, false
	for i = 1, (GetInboxNumItems()) do
		local _, _, _, subject, _, _, daysLeft, _, _, _, _, canReply = GetInboxHeaderInfo(i)
		local at = daysLeft and math.floor(now + (daysLeft - MAIL_DAYS) * DAY)
		local invoice, name, _, _, _, _, _, _, _, _, count = GetInboxInvoiceInfo(i)
		if at and invoice == "seller" and name then
			local id, loading = itemByName(name, items)
			wait = wait or loading
			mails[#mails + 1] = { kind = "sold", item = id, name = name, qty = math.max(count or 1, 1), at = at }
		elseif at and not invoice and not canReply and subject and subject:find(expiredText, 1, true) then
			local id, qty = expiredItem(i)
			if id then mails[#mails + 1] = { kind = "expired", item = id, name = ns.itemName(id), qty = qty, at = at } end
		end
	end
	Auctions.lastMails = mails
	local known = {}
	for _, m in ipairs(mails) do
		if m.item then known[#known + 1] = m end
	end
	if O.mail(st(), key, g, known, now) > 0 then ns.Engine.changed("prices") end
	if wait and retries < 5 then
		retries = retries + 1
		C_Timer.After(1, function()
			local ok, err = pcall(readInbox)
			if not ok then ns.Deps.fail("read inbox", err) end
		end)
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
	ns.on("MAIL_SHOW", function() retries = 0 end)
	ns.on("MAIL_INBOX_UPDATE", readInbox)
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
