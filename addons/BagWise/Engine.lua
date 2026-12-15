-- Glue between the game data and the pure logic (design 5): builds the levelling demand tables
-- a few professions per frame, caches verdicts per item, and clears them when something changes.
-- Bag buttons and tooltips ask Engine.verdict; a cache miss computes that one item only.

local _, ns = ...

local Engine = {}
ns.Engine = Engine

local REFRESH_SECONDS = 600 -- Auctionator prices change on a scan, our auction log on AH visits

local demand = {} -- [key] = { [skillLine] = { need, from, to, name, steps, stuck } }
local verdicts = {} -- [holder] = { [itemID] = verdict }
local ctx
local demandRun = 0
local listeners = {}
local pendingRefresh, pendingDemand = false, false

Engine.demandReady = false

function Engine.onUpdate(fn)
	listeners[#listeners + 1] = fn
end

local function notify()
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn)
		if not ok then ns.Deps.fail("update listener", err) end
	end
end

local function clearVerdicts()
	wipe(verdicts)
	ctx = nil
	ns.Recipes.clearOptions()
end

-- The verdict context for the current group (see Verdict.lua).
local function buildCtx()
	local group, me = ns.Chars.group()
	if not group then return nil end
	local chars, bound = {}, {}
	for key, c in pairs(group) do
		chars[key] = { name = c.name or key, holdings = ns.Chars.holdings(c) }
	end
	-- Item IDs with a bound copy anywhere in the group, as last scanned. Conservative: one bound
	-- copy keeps every copy off the AH list.
	for _, c in pairs(group) do
		for id in pairs(c.boundBags or {}) do bound[id] = true end
		for id in pairs(c.boundBank or {}) do bound[id] = true end
	end
	local price = ns.Price.functions(bound)
	local values = ns.Values.new(price, ns.settings)
	local c = {
		me = me, chars = chars, group = group, demand = demand, settings = ns.settings,
		price = price, values = values,
	}
	c.craftOptions = function(itemID)
		if not ns.Recipes.ready then return {} end
		local list, loading = ns.Recipes.craftOptions(itemID, group, values)
		if loading then
			C_Timer.After(3, function() Engine.changed("sources") end)
		end
		return list
	end
	return c
end

function Engine.ctx()
	if not ctx then ctx = buildCtx() end
	return ctx
end

-- nil until the demand tables are ready (icons wait, design 5).
function Engine.verdict(itemID, holder)
	if not Engine.demandReady or not itemID then return nil end
	local c = Engine.ctx()
	if not c then return nil end
	holder = holder or c.me
	local byItem = verdicts[holder]
	if not byItem then
		byItem = {}
		verdicts[holder] = byItem
	end
	local v = byItem[itemID]
	if v == nil then
		local ok, res = pcall(ns.Verdict.compute, itemID, holder, c)
		if not ok then
			ns.Deps.fail("verdict", res)
			res = false
		end
		v = res
		byItem[itemID] = v
	end
	return v or nil
end

-- Demand tables -------------------------------------------------------------------

local function computeDemand()
	if not ns.Recipes.ready then
		-- Without SkillUp there is no Level or Craft, but Sell still works.
		if not ns.Recipes.expected() then
			wipe(demand)
			Engine.demandReady = true
			clearVerdicts()
			notify()
		end
		return
	end
	local group, me = ns.Chars.group()
	if not group then return end
	demandRun = demandRun + 1
	local run = demandRun
	-- One shared pool of the group's owned stock (design 4.2).
	local pool = {}
	for _, c in pairs(group) do
		for id, n in pairs(ns.Chars.holdings(c)) do pool[id] = (pool[id] or 0) + n end
	end
	-- Current character first, then the alts by key; professions by skill line.
	local jobs = {}
	local keys = {}
	for key in pairs(group) do
		if key ~= me then keys[#keys + 1] = key end
	end
	table.sort(keys)
	table.insert(keys, 1, me)
	for _, key in ipairs(keys) do
		local lines = {}
		for sl in pairs(group[key].professions or {}) do lines[#lines + 1] = sl end
		table.sort(lines)
		for _, sl in ipairs(lines) do jobs[#jobs + 1] = { key = key, sl = sl } end
	end
	local fresh = {}
	local i = 0
	local function step()
		if run ~= demandRun then return end -- a newer run started
		i = i + 1
		local job = jobs[i]
		if not job then
			wipe(demand)
			for k, v in pairs(fresh) do demand[k] = v end
			Engine.demandReady = true
			clearVerdicts()
			notify()
			return
		end
		local char = group[job.key]
		local ok, err = pcall(function()
			local input = ns.Recipes.routeInput(job.key, char, job.sl)
			if #input.recipes == 0 then return end
			input.lookahead = ns.settings.lookahead
			input.pool = pool
			local values = Engine.ctx() and Engine.ctx().values
			if not values then return end
			input.sell = values.sell
			input.buy = function(id) return (values.buy(id)) end
			local r = ns.Route.demand(input)
			r.name = char.professions[job.sl].name
			fresh[job.key] = fresh[job.key] or {}
			fresh[job.key][job.sl] = r
		end)
		if not ok then ns.Deps.fail("route " .. tostring(job.sl), err) end
		C_Timer.After(0, step)
	end
	step()
end

function Engine.demand()
	return demand
end

-- Change signals --------------------------------------------------------------------

-- kind: "professions" and "settings" recompute demand; everything else clears verdicts.
function Engine.changed(kind)
	if kind == "professions" or kind == "settings" then pendingDemand = true end
	-- A setting can drop alts or professions: hold verdicts until demand is rebuilt, so the old
	-- tables don't suggest them in the meantime; cancel a run already stepping on the old group.
	if kind == "settings" then
		Engine.demandReady = false
		demandRun = demandRun + 1
	end
	if kind == "settings" or kind == "prices" then ns.Price.clear() end
	if pendingRefresh then return end
	pendingRefresh = true
	C_Timer.After(0.5, function()
		pendingRefresh = false
		clearVerdicts()
		if pendingDemand then
			pendingDemand = false
			computeDemand()
		else
			notify()
		end
	end)
end

function Engine.reset()
	ns.Price.clear()
	Engine.demandReady = false
	clearVerdicts()
	ns.Recipes.build(function() Engine.changed("professions") end)
end

ns.part("engine", function()
	ns.Recipes.build(function()
		Engine.changed("professions")
	end)
	if not ns.Recipes.expected() then Engine.changed("professions") end
	C_Timer.NewTicker(REFRESH_SECONDS, function()
		ns.Price.clear()
		Engine.changed("prices")
	end)
	ns.on("AUCTION_HOUSE_CLOSED", function()
		ns.Price.clear()
		Engine.changed("prices")
	end)
end)

-- /bw debug ---------------------------------------------------------------------------

function Engine.debug(itemID)
	if not itemID then
		ns.print("/bw debug: hover an item first, or type part of its name (/bw debug peacebloom), or shift-click it in")
		return
	end
	local p = ns.print
	if not ns.Recipes.ready then p("recipes not loaded yet (SkillUp)") end
	if not Engine.demandReady then p("demand tables not ready yet") return end
	local c = Engine.ctx()
	local v = Engine.verdict(itemID)
	if not v then p("no verdict for", itemID, "(see /bw log)") return end
	p(("%s (%d): you hold %d, icon %s"):format(ns.itemName(itemID), itemID, v.count, tostring(v.icon)))
	p(("  price %s [%s], craft value %s, vendor %s, %s on the AH (Auctionator)"):format(ns.money(c.price.value(itemID)),
		tostring(c.price.source(itemID)), ns.money(c.price.craftValue(itemID)), ns.money(c.price.vendor(itemID)),
		tostring(c.price.listed(itemID))))
	local own = c.price.outcomes(itemID)
	p(("  our auctions: %s%s"):format(ns.Outcomes.summary(own), own and (", %d unknown, %d sold in %d d"):format(own.unknown,
		own.recentSold, ns.settings.craftRecentDays) or ""))
	for key, n in pairs(v.needs) do
		for _, pr in ipairs(n.profs) do
			p(("  need %d for %s %s %d->%d"):format(pr.count, ns.Chars.displayName(key), pr.name or pr.skillLine, pr.from, pr.to))
		end
	end
	p(("  Level: own %d, total %d"):format(v.level.own, v.level.total))
	for _, g in ipairs(v.level.give) do p(("    give %d to %s"):format(g.count, ns.Chars.displayName(g.key))) end
	local list = c.craftOptions(itemID)
	p(("  Craft: %d units; %d options"):format(v.craft.count, #list))
	-- Recipes nobody in the group can make go on one summary line: cloth has 100+ of them.
	local nobody = {}
	for _, o in ipairs(list) do
		local e = next(o.crafters) and ns.Verdict.evaluate(o, v.holder, itemID, c)
		if e then
			p(("    %s by %s: profit %s/craft, %s/unit, %s%%, cap %s crafts%s%s"):format(o.name, ns.Chars.displayName(e.crafter),
				ns.money(e.profit), ns.money(e.perUnit), e.pct and ("%d"):format(math.min(e.pct, 9999)) or "?",
				tostring(e.capCrafts), e.trial and " (trial)" or "", e.ok and " OK" or (" - " .. tostring(e.reason))))
		else
			nobody[#nobody + 1] = o.name or "?"
		end
	end
	if #nobody > 0 then
		local shown = {}
		for i = 1, math.min(3, #nobody) do shown[i] = nobody[i] end
		p(("    %d recipe%s nobody in the group can make (%s%s)"):format(#nobody, #nobody == 1 and "" or "s", table.concat(shown, ", "),
			#nobody > 3 and ", ..." or ""))
	end
	local s = v.sell
	p(("  Sell: %d%s"):format(s.count, s.reason and (" - " .. s.reason .. ", " .. tostring(s.action)) or ""))
end
