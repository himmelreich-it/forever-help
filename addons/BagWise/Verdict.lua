-- What to do with an item: Level, Craft or Sell (design 4.2-4.5). Pure logic: no game API.
--
-- A holder's count splits over the routes in a fixed order: Level first, then Craft, then Sell.
-- Level counts come from one allocation over the whole group, so two holders never both plan to
-- fill the same alt's need.
--
-- ctx:
--   me        the current character's key (it fills its alts first in the allocation)
--   chars     [key] = { name, holdings = {[itemID] = count} }
--   demand    [key] = { [skillLine] = { need = {[itemID] = count}, from, to, name } }
--   values    from Values.new
--   price     the raw price functions (craftValue, age, outcomes: see Price.lua)
--   settings  BagWiseDB.settings
--   craftOptions(itemID) -> list of options (see Verdict.craft)

local _, ns = ...

local Verdict = {}
ns.Verdict = Verdict

local EPS = 1e-9

local function sortedKeys(t, ctx)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b)
		if a == ctx.me then return true end
		if b == ctx.me then return false end
		return a < b
	end)
	return keys
end

-- Total demand for an item per character, with the professions behind it.
function Verdict.needs(itemID, ctx)
	local out = {}
	for key, profs in pairs(ctx.demand) do
		local total, parts = 0, {}
		for skillLine, d in pairs(profs) do
			local n = d.need[itemID]
			if n and n > 0 then
				total = total + n
				parts[#parts + 1] = { skillLine = skillLine, name = d.name, from = d.from, to = d.to, count = n }
			end
		end
		if total > 0 then
			table.sort(parts, function(a, b) return a.skillLine < b.skillLine end)
			out[key] = { total = total, profs = parts }
		end
	end
	return out
end

-- Group-wide Level allocation for one item.
-- Each holder covers its own need first. Then holders (me first, then by key) fill the other
-- characters' residual need (need - own holdings), largest residual first.
-- Returns [holder] = { own = n, give = {{key, count}}, total = n }, plus the needs table.
function Verdict.allocate(itemID, ctx)
	local needs = Verdict.needs(itemID, ctx)
	local held, residual = {}, {}
	for key, c in pairs(ctx.chars) do
		held[key] = c.holdings[itemID] or 0
	end
	for key, n in pairs(needs) do
		local r = n.total - (held[key] or 0)
		if r > 0 then residual[key] = r end
	end
	local alloc = {}
	for _, key in ipairs(sortedKeys(held, ctx)) do
		local have = held[key]
		local own = math.min(have, needs[key] and needs[key].total or 0)
		local spare = have - own
		local a = { own = own, give = {}, total = own }
		if spare > 0 then
			local order = {}
			for k, r in pairs(residual) do
				if k ~= key and r > 0 then order[#order + 1] = k end
			end
			table.sort(order, function(x, y)
				if residual[x] ~= residual[y] then return residual[x] > residual[y] end
				return x < y
			end)
			for _, k in ipairs(order) do
				if spare <= 0 then break end
				local n = math.min(spare, residual[k])
				residual[k] = residual[k] - n
				spare = spare - n
				a.give[#a.give + 1] = { key = k, count = n }
				a.total = a.total + n
			end
		end
		alloc[key] = a
	end
	return alloc, needs
end

-- A craft option:
--   recipeID, name, output = {itemID, quantity}, perCraft = units of this item per craft,
--   reagents = {{itemID, quantity}} (all inputs per craft, intermediate steps already flattened)
--   crafters = { [key] = { known = bool, learnCost = copper or nil, learnSource = text } }
-- Returns the evaluated option: profit per craft and per unit, whether it counts, and why not.
function Verdict.evaluate(opt, holder, itemID, ctx)
	local s, v = ctx.settings, ctx.values
	local e = { opt = opt }
	-- Crafter: the holder if it can, else the character holding the most of this item.
	local crafter
	if opt.crafters[holder] then
		crafter = holder
	else
		local most = -1
		for _, key in ipairs(sortedKeys(opt.crafters, ctx)) do
			local c = ctx.chars[key]
			local n = c and c.holdings[itemID] or 0
			if n > most then crafter, most = key, n end
		end
	end
	e.crafter = crafter
	local how = opt.crafters[crafter]
	e.known = how.known
	e.learnCost = how.learnCost
	e.learnSource = how.learnSource

	local out = opt.output.itemID
	local outValue = ctx.price.craftValue(out)
	if not outValue then
		e.reason = "no price for the output"
		return e
	end
	local age = ctx.price.age(out)
	if age and age > s.auctionatorMaxAgeDays then
		e.reason = ("output price %d d old"):format(age)
	end
	local cost = 0
	local share = {} -- reagent cost per item, to find the main reagent
	for _, r in ipairs(opt.reagents) do
		local owned = Verdict.groupHas(r.itemID, ctx)
		local unit
		if owned then
			unit = v.sell(r.itemID)
		else
			unit = v.buy(r.itemID)
		end
		if not unit then
			e.reason = "no price for a reagent"
			e.missing = r.itemID
			return e
		end
		cost = cost + unit * r.quantity
		share[r.itemID] = (share[r.itemID] or 0) + unit * r.quantity
	end
	-- The main reagent: the largest share of the cost among reagents the group holds (lowest ID
	-- on a tie), else among all. Only it drives a craft, so thread or dye don't each claim the
	-- whole recipe's profit, and a held gem still counts when the bars must be bought.
	local anyHeld = false
	for id in pairs(share) do
		if Verdict.groupHas(id, ctx) then anyHeld = true end
	end
	for id, c in pairs(share) do
		if not anyHeld or Verdict.groupHas(id, ctx) then
			if not e.main or c > share[e.main] or (c == share[e.main] and id < e.main) then e.main = id end
		end
	end
	local learn = 0
	if not how.known then
		if not how.learnCost then
			e.reason = "learn cost unknown"
		end
		learn = (how.learnCost or 0) / math.max(1, s.learnPaybackCrafts)
	end
	local income = outValue * opt.output.quantity * (1 - s.ahCut)
	e.cost = cost
	e.income = income
	e.profit = income - cost - learn
	e.perUnit = e.profit / opt.perCraft
	e.pct = cost > 0 and e.profit / cost * 100 or math.huge
	Verdict.demand(e, ctx.price.outcomes(out), opt.output.quantity, s)

	if e.profit < s.craftMinProfit then
		e.reason = e.reason or "profit too low"
	elseif e.pct < s.craftMinPct then
		e.reason = e.reason or ("below " .. s.craftMinPct .. " %")
	end
	e.reason = e.reason or e.demandReason
	e.ok = e.reason == nil
	return e
end

-- Whether our own auctions of an item have said enough to go by (see Outcomes.lua).
function Verdict.known(o, s)
	return o ~= nil and o.auctions > 0 and o.auctions >= s.historyMinAuctions
end

-- How many crafts the output's sales carry, from our own auctions:
--   * too little history: a trial batch of craftTrialCrafts, to learn whether it sells;
--   * mostly expires: none (demandReason "sold 1 of 6");
--   * otherwise what we sold in the last craftRecentDays, at least the trial batch.
-- Units we have listed now count against it. Sets e.outcomes, e.trial, e.capCrafts, e.demandReason.
function Verdict.demand(e, o, perCraft, s)
	e.outcomes = o
	local trialUnits = s.craftTrialCrafts * perCraft
	local units
	if Verdict.known(o, s) then
		if ns.Outcomes.rate(o) * 100 < s.craftMinSoldPct then
			e.demandReason = ns.Outcomes.text(o)
			e.capCrafts = 0
			return
		end
		units = math.max(o.recentSold, trialUnits)
	else
		e.trial = true
		units = trialUnits
	end
	local listed = o and o.listed or 0
	e.capCrafts = math.max(0, math.ceil((units - listed) / perCraft - EPS))
	if e.capCrafts == 0 then
		e.demandReason = listed > 0 and ("%d listed already"):format(listed) or "no sales to go by"
	end
end

function Verdict.groupHas(itemID, ctx)
	for _, c in pairs(ctx.chars) do
		if (c.holdings[itemID] or 0) > 0 then return true end
	end
	return false
end

local function better(a, b)
	if not b then return true end
	if a.perUnit ~= b.perUnit then return a.perUnit > b.perUnit end
	return a.opt.recipeID < b.opt.recipeID
end

-- Craft part for `left` units held by `holder`.
function Verdict.craft(itemID, holder, left, ctx)
	local options = ctx.craftOptions(itemID) or {}
	local bestOk, bestAny
	for _, opt in ipairs(options) do
		if next(opt.crafters) then
			local e = Verdict.evaluate(opt, holder, itemID, ctx)
			if e.profit and e.main == itemID then
				if e.ok and better(e, bestOk) then bestOk = e end
				if better(e, bestAny) then bestAny = e end
			end
		end
	end
	if not bestOk then
		return { count = 0, best = bestAny }
	end
	local e = bestOk
	local capCrafts = e.capCrafts
	if left <= 0 then return { count = 0, best = e } end
	local crafts = math.min(math.floor(left / e.opt.perCraft + EPS), capCrafts)
	if crafts <= 0 then
		return { count = 0, best = e, reason = "need " .. e.opt.perCraft .. " per craft" }
	end
	local count = math.min(left, math.ceil(crafts * e.opt.perCraft - EPS))
	return { count = count, crafts = crafts, best = e, capped = crafts == capCrafts }
end

-- Sell part for `left` units.
function Verdict.sell(itemID, left, ctx)
	local s, price = ctx.settings, ctx.price
	local r = { count = 0, left = left }
	local ok, why = price.sellable(itemID)
	r.vendor = price.vendor(itemID) or 0
	r.value = price.value(itemID)
	r.source = price.source and price.source(itemID)
	r.outcomes = price.outcomes(itemID)
	if not ok then
		r.reason = why or "can't be sold on the AH"
	elseif not r.value then
		r.reason = "no price"
	else
		r.net = r.value * (1 - s.ahCut)
		if r.net <= r.vendor then
			r.reason = "vendor pays more"
		elseif Verdict.known(r.outcomes, s) and ns.Outcomes.rate(r.outcomes) * 100 < s.sellMinSoldPct then
			r.reason = ns.Outcomes.text(r.outcomes)
		elseif left > 0 and left * r.net < (s.sellMinTotal or 0) then
			-- Not worth an AH trip: the whole lot brings less than the minimum.
			local total = left * r.net
			r.reason = "only " .. (ns.money and ns.money(total) or (math.floor(total) .. "c")) .. " in total"
		end
	end
	if r.reason then
		r.action = r.vendor > 0 and "vendor" or "keep"
	else
		r.count = left
	end
	return r
end

-- Full verdict for what `holder` has of an item.
function Verdict.compute(itemID, holder, ctx)
	local c = ctx.chars[holder]
	local count = c and c.holdings[itemID] or 0
	local alloc, needs = Verdict.allocate(itemID, ctx)
	local a = alloc[holder] or { own = 0, give = {}, total = 0 }
	local v = { itemID = itemID, holder = holder, count = count, needs = needs }
	v.level = { total = a.total, own = a.own, give = a.give }
	local left = count - a.total
	v.craft = Verdict.craft(itemID, holder, left, ctx)
	left = left - v.craft.count
	v.sell = Verdict.sell(itemID, left, ctx)
	if v.level.total > 0 then
		v.icon = "level"
	elseif v.craft.count > 0 then
		v.icon = "craft"
	elseif v.sell.count > 0 then
		v.icon = "sell"
	end
	return v
end
