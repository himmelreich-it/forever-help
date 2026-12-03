-- Levelling demand for one profession of one character (design 4.2). Pure logic: no game API.
--
-- Walks skill points from the current rank to rank + lookahead, picks the cheapest recipe per
-- expected skill point at each one, and adds up the reagents. All runs share one pool of the
-- group's owned stock, so two routes can't plan on the same items: owned items cost their sell
-- value (what you give up), and once the pool runs dry the buy price applies. That is what lets
-- your own materials win the route.

local _, ns = ...

local Route = {}
ns.Route = Route

Route.CAP = 300 -- skill cap (verify in game: /tf check)
-- A reagent with no price at all, neither AH nor vendor, costs this much per unit (1 gold), so a
-- recipe that needs it can still be chosen when nothing else can, but loses to any priced one.
Route.UNKNOWN_COST = 10000
local EPS = 1e-9

-- Chance of a skill point, as SkillUp's Model.Chance: certain while orange, none from grey,
-- linear in between plus the bonus (a probability, 0.1 = ten points). nil below orange.
function Route.chance(skill, s, bonus)
	if not skill or skill.grey < skill.yellow or s < skill.orange then return nil end
	if s < skill.yellow then return 1 end
	if s >= skill.grey then return 0 end
	return math.min(1, (skill.grey - s) / (skill.grey - skill.yellow) + (bonus or 0))
end

local function ceil(x)
	return math.ceil(x - EPS)
end

-- input:
--   rank (effective skill), racial (bonus included in rank), lookahead, cap (default Route.CAP),
--   bonus (chance bonus, a probability)
--   recipes: list of { id, skill = {orange, yellow, green, grey}, reagents = {{itemID, quantity}},
--            known = bool, trainAt = skill or nil, trainFee = copper or nil }
--   makes:   [itemID] = { reagents = {{itemID, quantity}}, quantity = output per craft }
--            reagents this character can make itself, one step deep (bars from ore)
--   pool:    [itemID] = count, shared between runs and drawn down here
--   sell(id) -> copper   value of an owned unit
--   buy(id)  -> copper or nil   cost of one more unit
-- returns { need = {[itemID] = count}, steps = {{recipeID, from, to, crafts}}, from, to, stuck }
function Route.demand(input)
	local pool = input.pool
	local from = input.rank
	local to = math.min(from + input.lookahead, input.cap or Route.CAP)
	local need, steps = {}, {}
	local trained = {}

	local function buyCost(id)
		return input.buy(id) or Route.UNKNOWN_COST
	end

	-- Cost of one unit made from raw materials, or nil when the character can't make it.
	local function makeCost(id)
		local m = input.makes and input.makes[id]
		if not m then return nil end
		local total = 0
		for _, r in ipairs(m.reagents) do
			local have = pool[r.itemID] or 0
			total = total + r.quantity * (have > 0 and input.sell(r.itemID) or buyCost(r.itemID))
		end
		return total / m.quantity
	end

	local function unitCost(id)
		if (pool[id] or 0) > 0 then return input.sell(id) end
		local made = makeCost(id)
		local bought = input.buy(id)
		if made and (not bought or made < bought) then return made end
		return bought or Route.UNKNOWN_COST
	end

	local function take(id, n)
		local have = pool[id] or 0
		local a = math.min(n, have)
		if a > 0 then pool[id] = have - a end
		return a
	end

	local function consume(id, n)
		local a = take(id, n)
		need[id] = (need[id] or 0) + a
		local rest = n - a
		if rest <= EPS then return end
		local made = makeCost(id)
		local bought = input.buy(id)
		if made and (not bought or made < bought) then
			local m = input.makes[id]
			for _, r in ipairs(m.reagents) do
				local raw = rest * r.quantity / m.quantity
				take(r.itemID, raw)
				need[r.itemID] = (need[r.itemID] or 0) + raw
			end
		else
			need[id] = need[id] + rest
		end
	end

	local stuck
	local s = from
	while s < to do
		local best, bestCost, bestChance
		for _, r in ipairs(input.recipes) do
			-- Trainers ask for base skill; s is effective skill (base + racial bonus).
			local usable = r.known or trained[r.id] or (r.trainAt and r.trainAt <= s - (input.racial or 0))
			local sk = r.skill
			if usable and sk and s >= sk.orange and s < sk.green then
				local c = Route.chance(sk, s, input.bonus)
				if c and c > 0 then
					local cost = 0
					for _, g in ipairs(r.reagents) do
						cost = cost + g.quantity * unitCost(g.itemID)
					end
					if not (r.known or trained[r.id]) then cost = cost + (r.trainFee or 0) end
					local perPoint = cost / c
					-- Ties go to the lower ID, so the route is stable. A recipe still to
					-- train pays its fee once, so known recipes win close calls.
					if not best or perPoint < bestCost - EPS
						or (math.abs(perPoint - bestCost) <= EPS and r.id < best.id) then
						best, bestCost, bestChance = r, perPoint, c
					end
				end
			end
		end
		if not best then
			stuck = s
			break
		end
		trained[best.id] = true
		local crafts = 1 / bestChance
		for _, g in ipairs(best.reagents) do
			consume(g.itemID, g.quantity * crafts)
		end
		local last = steps[#steps]
		if last and last.recipeID == best.id then
			last.to = s + 1
			last.crafts = last.crafts + crafts
		else
			steps[#steps + 1] = { recipeID = best.id, from = s, to = s + 1, crafts = crafts }
		end
		s = s + 1
	end

	local out = {}
	for id, n in pairs(need) do
		local c = ceil(n)
		if c > 0 then out[id] = c end
	end
	for _, step in ipairs(steps) do step.crafts = ceil(step.crafts) end
	return { need = out, steps = steps, from = from, to = stuck or to, stuck = stuck }
end
