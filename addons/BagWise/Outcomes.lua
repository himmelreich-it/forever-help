-- What happened to your own auctions: sold, expired, cancelled or unknown. Pure logic: no game
-- API; Auctions.lua feeds it snapshots and events and passes `now`.
--
-- Why this exists: region "sold per day" is an estimate from scans and can't tell an auction that
-- sold from one that expired. Your own auctions can. The rules:
--   * The owned-auction list belongs to the logged-in character, so pending auctions are kept per
--     character and a snapshot is compared only with that character's pending ones.
--   * Units, not auctions: a commodity auction can sell in parts. An auction still listed with
--     fewer units than before sold the difference.
--   * Certain signals first: "Sold" status, the expired and cancelled events, the sold/expired
--     notifications. An auction that vanished from the list before its earliest end time sold
--     (cancels arrive as events). One that vanished after it could have sold or expired: unknown,
--     left out of the rates, until the auction's mail settles it.
--   * Auction mail (Outcomes.mail) is certain and waits up to 30 days, so it covers auctions that
--     ended while the character was offline. It only settles auctions we knew about, matched on
--     item, units and time. Units already counted as sold or expired are "owed" a mail: that mail
--     is used up on them, so it can't settle a different auction or count twice.
--   * A record carries no character name: item, units, unit price, times, outcome, faction and
--     ruleset. Its id is the auction ID (unique per auction house, verify).
--
-- State (BagWiseDB.auctions):
--   pending[char][auctionID] = { item, qty, left, sold, unit, seen, last, ends, soldNote, mailSold,
--                                faction, ruleset }   mailSold = units sold according to the mail
--   log = { record, ... }    record = { id, item, qty, sold, expired, cancelled, unknown, unit,
--                                        posted, ended, ends, outcome, via, owedSold, owedExpired,
--                                        faction, ruleset }
--   mailSeen[char] = { { kind, item, qty, at }, ... }   mails already used, while they may still be in the inbox
--   soldSeen[auctionID] = time   "Sold" entries already counted that we never saw active
--   credit[char][item] = units    units counted as sold from a listed auction that shrank; a
--                                  "Sold" entry with an unknown ID uses this up first, so the sold
--                                  part of a commodity isn't counted twice (verify how it shows)

local _, ns = ...

local Outcomes = {}
ns.Outcomes = Outcomes

local DAY = 86400
Outcomes.PENDING_GRACE = 3 * DAY -- a pending auction this long past its end is closed as unknown
Outcomes.SOLD_SEEN_KEEP = 2 * DAY
Outcomes.MAIL_KEEP = 32 * DAY -- auction mail lives 30 days
local EARLY = 600 -- a mail may seem to arrive this much before the auction's end (clock differences)
local SALE_DELAY = 2 * 3600 -- sale money is mailed about an hour after the sale (verify)
local EXPIRE_DELAY = 2 * DAY -- `ends` is a lower bound when the game only gave a time-left band
local SAME_MAIL = 600 -- arrival times this close are the same mail read again

function Outcomes.init(st)
	st = st or {}
	st.pending = st.pending or {}
	st.log = st.log or {}
	st.soldSeen = st.soldSeen or {}
	st.credit = st.credit or {}
	st.mailSeen = st.mailSeen or {}
	return st
end

local function setOutcome(r)
	if r.unknown > 0 and r.sold == 0 and r.expired == 0 then
		r.outcome = "unknown"
	elseif r.sold > 0 and (r.expired > 0 or r.unknown > 0) or r.expired > 0 and r.unknown > 0 then
		r.outcome = "partial"
	elseif r.sold > 0 then
		r.outcome = "sold"
	elseif r.expired > 0 then
		r.outcome = "expired"
	else
		r.outcome = "cancelled"
	end
end

local function finish(st, p, id, now, rest, via)
	-- `rest` is what happened to the units still listed: "sold", "expired", "cancelled", "unknown".
	-- Units the mail says sold count even when no list showed it.
	local mailSold = p.mailSold or 0
	local sold = math.max(p.sold, mailSold)
	local left = p.left - (sold - p.sold)
	local r = {
		id = id, item = p.item, qty = p.qty, unit = p.unit, posted = p.seen, ended = now, ends = p.ends, via = via,
		sold = sold, expired = 0, cancelled = 0, unknown = 0, faction = p.faction, ruleset = p.ruleset,
	}
	if left > 0 then r[rest] = r[rest] + left end
	r.owedSold = r.sold - mailSold
	r.owedExpired = r.expired
	setOutcome(r)
	st.log[#st.log + 1] = r
	return r
end

-- Close a pending auction that is no longer listed. Returns the record.
local function vanished(st, p, id, now)
	if p.ends and now < p.ends then return finish(st, p, id, now, "sold", "vanished early") end
	if p.soldNote then return finish(st, p, id, now, "sold", "notification") end
	return finish(st, p, id, now, "unknown", "vanished late")
end

-- A full owned-auction list for `char`.
--   list: { { id, item, qty, status = "active" | "sold", timeLeft = seconds or nil, unit }, ... }
--   group: { faction, ruleset } of the character
-- Returns the records closed by this snapshot.
function Outcomes.snapshot(st, char, group, list, now)
	local mine = st.pending[char] or {}
	st.pending[char] = mine
	local active, soldQty, info = {}, {}, {}
	for _, e in ipairs(list) do
		info[e.id] = info[e.id] or e
		if e.status == "sold" then
			soldQty[e.id] = (soldQty[e.id] or 0) + e.qty
		else
			active[e.id] = (active[e.id] or 0) + e.qty
			info[e.id] = e
		end
	end
	local closed = {}
	local credit = st.credit[char] or {}
	st.credit[char] = credit
	-- Pending auctions: compare units left.
	for id, p in pairs(mine) do
		local left = active[id] or 0
		local gone = p.left - left
		if left > 0 then
			if gone > 0 then
				p.sold = p.sold + gone
				p.left = left
				credit[p.item] = (credit[p.item] or 0) + gone
			end
			p.last = now
			local e = info[id]
			if e.timeLeft then p.ends = now + e.timeLeft end
		elseif soldQty[id] then
			closed[#closed + 1] = finish(st, p, id, now, "sold", "status")
			mine[id] = nil
			st.soldSeen[id] = now
		else
			closed[#closed + 1] = vanished(st, p, id, now)
			mine[id] = nil
		end
	end
	-- New auctions.
	for id, e in pairs(info) do
		if active[id] and not mine[id] then
			mine[id] = {
				item = e.item, qty = active[id], left = active[id], sold = 0, unit = e.unit,
				seen = now, last = now, ends = e.timeLeft and now + e.timeLeft or nil,
				faction = group.faction, ruleset = group.ruleset,
			}
		elseif not active[id] and soldQty[id] and not st.soldSeen[id] then
			st.soldSeen[id] = now
			-- Units already counted from a shrinking listed auction of the item aren't new sales.
			local used = math.min(credit[e.item] or 0, soldQty[id])
			credit[e.item] = (credit[e.item] or 0) - used
			if credit[e.item] <= 0 then credit[e.item] = nil end
			if soldQty[id] > used then
				-- Posted and sold between two looks: never pending, still a sale.
				local n = soldQty[id] - used
				local p = {
					item = e.item, qty = n, left = 0, sold = n, unit = e.unit,
					seen = now, faction = group.faction, ruleset = group.ruleset,
				}
				closed[#closed + 1] = finish(st, p, id, now, "sold", "status")
			end
		end
	end
	return closed
end

-- An event for one of `char`'s auctions: "expired", "cancelled" or "soldNote".
-- Returns the closed record, or nil (unknown auction, or soldNote).
function Outcomes.event(st, char, id, kind, now)
	local mine = st.pending[char]
	local p = mine and mine[id]
	if not p then return nil end
	if kind == "soldNote" then
		p.soldNote = true
		return nil
	end
	mine[id] = nil
	return finish(st, p, id, now, kind, "event")
end

-- Auction mail -----------------------------------------------------------------

-- Can a mail that arrived at `at` belong to an auction posted at `posted` that ended at `ends`?
-- `ended` (when we noticed) stands in for `ends` in records that lack it.
local function inTime(kind, at, posted, ends, ended)
	if posted and at < posted - EARLY then return false end
	if kind == "sold" then
		local last = ends or ended
		return not last or at <= last + SALE_DELAY
	end
	if ends then return at >= ends - EARLY and at <= ends + EXPIRE_DELAY end
	return not ended or at <= ended + EARLY
end

-- Which of a record's units a mail can be about: "owedSold" / "owedExpired" (already counted, the
-- mail only confirms), "unknown", or for a sale "expired": units that sold unseen before an expiry
-- we saw online, as long as no expired mail has claimed them. nil when none fit.
local function mailField(r, m)
	local owed = m.kind == "sold" and "owedSold" or "owedExpired"
	if (r[owed] or 0) >= m.qty then return owed end
	if r.unknown >= m.qty then return "unknown" end
	if m.kind == "sold" and (r.owedExpired or 0) >= m.qty then return "expired" end
end

-- The auction a mail is about: a pending one of `char`, or a log record with units still unknown
-- or owed a mail. Log records name no character; item, units and time identify them well enough.
-- Returns auctionID, pending or nil, record.
local function findForMail(st, char, group, m)
	local best, bestScore
	local function consider(c, exact, owed, distance)
		-- Same number of units first, then units owed a mail, then the nearest end time.
		local score = (exact and 0 or 2e9) + (owed and 0 or 1e9) + math.min(math.abs(distance), 9e8)
		if not bestScore or score < bestScore then best, bestScore = c, score end
	end
	for id, p in pairs(st.pending[char] or {}) do
		local room = m.kind == "sold" and p.qty - (p.mailSold or 0) or p.left
		-- Without an end time only a sale can be placed.
		if p.item == m.item and room >= m.qty and (p.ends or m.kind == "sold") and inTime(m.kind, m.at, p.seen, p.ends) then
			consider({ id = id, pending = p }, room == m.qty, false, m.at - (p.ends or m.at))
		end
	end
	for _, r in ipairs(st.log) do
		if r.item == m.item and r.faction == group.faction and r.ruleset == group.ruleset
			and inTime(m.kind, m.at, r.posted, r.ends, r.ended) then
			local field = mailField(r, m)
			if field then
				-- Taking units back from "expired" is the last resort, after every other candidate.
				local distance = (m.at - (r.ends or r.ended))
				consider({ record = r }, r[field] == m.qty and field ~= "expired", field:find("^owed") ~= nil,
					field == "expired" and 9e8 or distance)
			end
		end
	end
	return best
end

local function applyMail(r, m)
	local field = mailField(r, m)
	r[field] = r[field] - m.qty
	if field == "owedSold" or field == "owedExpired" then return end
	if field == "expired" then r.owedExpired = r.owedExpired - m.qty end
	r[m.kind] = r[m.kind] + m.qty
	r.via = "mail"
	if m.kind == "expired" then r.ended = m.at end
	setOutcome(r)
end

-- The auction mails now in `char`'s inbox: { { kind = "sold" | "expired", item, qty, at = arrival }, ... }.
-- Safe to call again with the same inbox. Sets m.matched on each mail that belongs to a known
-- auction, and returns how many were new.
function Outcomes.mail(st, char, group, mails, now)
	local seen = st.mailSeen[char] or {}
	st.mailSeen[char] = seen
	local used, new = {}, 0
	local function seenBefore(m)
		for _, s in ipairs(seen) do
			if not used[s] and s.kind == m.kind and s.item == m.item and s.qty == m.qty and math.abs(s.at - m.at) <= SAME_MAIL then
				used[s] = true
				return true
			end
		end
	end
	for _, m in ipairs(mails) do
		if seenBefore(m) then
			m.matched = true
		else
			local c = findForMail(st, char, group, m)
			if c then
				m.matched = true
				new = new + 1
				local s = { kind = m.kind, item = m.item, qty = m.qty, at = m.at }
				seen[#seen + 1] = s
				used[s] = true
				local p = c.pending
				if p and m.kind == "sold" then
					p.mailSold = (p.mailSold or 0) + m.qty
					if p.mailSold >= p.qty then
						finish(st, p, c.id, m.at, "sold", "mail")
						st.pending[char][c.id] = nil
						-- Its "Sold" entry may still be listed at the AH.
						st.soldSeen[c.id] = now
					end
				else
					if p then
						c.record = finish(st, p, c.id, m.at, "unknown", "mail")
						st.pending[char][c.id] = nil
					end
					applyMail(c.record, m)
				end
			end
		end
	end
	return new
end

-- Item IDs of `char`'s auctions a sale mail could be about. Sale mails name the item without its ID.
function Outcomes.mailItems(st, char, group)
	local items = {}
	for _, p in pairs(st.pending[char] or {}) do items[p.item] = true end
	-- Mails already used keep their item, so they are recognised when read again.
	for _, m in ipairs(st.mailSeen[char] or {}) do items[m.item] = true end
	for _, r in ipairs(st.log) do
		if r.faction == group.faction and r.ruleset == group.ruleset and (r.unknown > 0 or (r.owedSold or 0) > 0 or (r.owedExpired or 0) > 0) then
			items[r.item] = true
		end
	end
	return items
end

-- Drop log records older than keepDays; close pending auctions long past their end as unknown.
function Outcomes.prune(st, now, keepDays)
	local keep = {}
	for _, r in ipairs(st.log) do
		if r.ended >= now - keepDays * DAY then keep[#keep + 1] = r end
	end
	st.log = keep
	for _, mine in pairs(st.pending) do
		for id, p in pairs(mine) do
			local ends = p.ends or (p.last + 2 * DAY)
			if now > ends + Outcomes.PENDING_GRACE then
				finish(st, p, id, now, "unknown", "never seen again")
				mine[id] = nil
			end
		end
	end
	for id, t in pairs(st.soldSeen) do
		if t < now - Outcomes.SOLD_SEEN_KEEP then st.soldSeen[id] = nil end
	end
	for char, seen in pairs(st.mailSeen) do
		local recent = {}
		for _, s in ipairs(seen) do
			if s.at >= now - Outcomes.MAIL_KEEP then recent[#recent + 1] = s end
		end
		st.mailSeen[char] = recent
	end
	-- Credit only bridges the hour a Sold entry stays listed; a login later it is stale.
	st.credit = {}
end

-- Sales history of one item for a faction + ruleset group.
--   days: records ended in the last `days` count for the rate
--   recentDays: sold units in the last `recentDays` (the craft cap)
-- Returns { sold, expired, unknown, auctions, recentSold, listed } or nil when there is nothing.
-- `auctions` counts records with a known result (some units sold or expired).
function Outcomes.stats(st, item, group, now, days, recentDays)
	local s = { sold = 0, expired = 0, unknown = 0, auctions = 0, recentSold = 0, listed = 0 }
	local any = false
	for _, r in ipairs(st.log) do
		if r.item == item and r.faction == group.faction and r.ruleset == group.ruleset and r.ended >= now - days * DAY then
			any = true
			s.sold = s.sold + r.sold
			s.expired = s.expired + r.expired
			s.unknown = s.unknown + r.unknown
			if r.sold + r.expired > 0 then s.auctions = s.auctions + 1 end
			if r.ended >= now - recentDays * DAY then s.recentSold = s.recentSold + r.sold end
		end
	end
	for _, mine in pairs(st.pending) do
		for _, p in pairs(mine) do
			if p.item == item and p.faction == group.faction and p.ruleset == group.ruleset then
				any = true
				s.listed = s.listed + p.left
			end
		end
	end
	return any and s or nil
end

-- Share of units sold, among units with a known result; nil without any.
function Outcomes.rate(s)
	if not s or s.sold + s.expired == 0 then return nil end
	return s.sold / (s.sold + s.expired)
end

-- "sold 4 of 6", or nil without a known result (see Outcomes.summary for display).
function Outcomes.text(s)
	if not s or s.sold + s.expired == 0 then return nil end
	return ("sold %d of %d"):format(s.sold, s.sold + s.expired)
end

-- One line for tooltips and lists: "sold 4 of 6 · 3 listed", "no sales yet · 3 listed", "no sales yet".
function Outcomes.summary(s)
	local parts = { Outcomes.text(s) or "no sales yet" }
	if s and s.listed > 0 then parts[#parts + 1] = s.listed .. " listed" end
	return table.concat(parts, " · ")
end
