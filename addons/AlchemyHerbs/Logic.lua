-- Pure logic: crafts per step and reagents needed from a skill to a target. No game API, so the
-- offline tests load it.
--
-- Skill-up model: the community model Wowhead's Forever planner uses ("Blizzard never published
-- skill-up chances"): 100% below yellow, (grey - skill) / (grey - yellow) from yellow to grey,
-- 0 at grey. It reproduces Wowhead's published craft counts. Forever's Working Overtime legacy
-- talent raises the chance; it is left out, so counts err on the high side, never the low side.

local _, ns = ...

local Logic = {}
ns.Logic = Logic

local Z90 = 1.2816 -- one-sided 90% normal quantile: "9 in 10 players" counts

function Logic.chance(skill, t)
	if skill >= t[4] then return 0 end
	if skill < t[2] then return 1 end
	return (t[4] - skill) / (t[4] - t[2])
end

-- The step for a base skill (learning a recipe asks for base skill). Past the route's end the
-- last step carries on; the grey check below still guards it.
local function stepAt(steps, skill)
	for _, s in ipairs(steps) do
		if skill >= s.from and skill < s.to then return s end
	end
	local last = steps[#steps]
	if last and skill >= last.to then return last end
end

-- Whole crafts to plan for: the mean, or the mean plus 1.28 standard deviations ("safe"),
-- rounded up. The epsilon keeps 12.0000000001 from becoming 13.
local function whole(mean, variance, safe)
	local x = mean
	if safe then x = mean + Z90 * math.sqrt(variance) end
	return math.ceil(x - 1e-6)
end

-- opts: rank (base skill), bonus (racial skill bonus: steps follow base skill, colours use
-- rank + bonus), target (base
-- skill), safe (boolean), steps (default route.STEPS). Returns a plan, or nil and a reason.
--   plan.steps = { { step, from, to, crafts, mean } } in route order, from/to in base skill;
--                crafts is the step on its own rounded up, mean the expected crafts
--   plan.need  = { [itemID] = count }
--   plan.order = { itemID, ... } in order of first use
-- Each item's count is rounded once, from its total over all steps: rounding every step up
-- would add a herb or two per step that you don't need.
function Logic.plan(route, opts)
	local rank, target, bonus = opts.rank, opts.target, opts.bonus or 0
	local steps = opts.steps or route.STEPS
	if type(rank) ~= "number" or type(target) ~= "number" then return nil, "no skill or target" end
	target = math.min(target, route.MAX)
	local plan = { from = rank, to = target, steps = {}, need = {}, order = {} }
	if target <= rank then return plan end

	local current -- { step, from, to, mean, var }
	local acc = {}
	for skill = rank, target - 1 do
		local eff = skill + bonus
		local step = stepAt(steps, skill)
		if not step then return nil, ("no route step covers skill %d"):format(skill) end
		if skill < step.t[1] then -- learning a recipe asks for base skill
			return nil, ("%s needs skill %d, the route uses it from %d"):format(step.name, step.t[1], skill)
		end
		local p = Logic.chance(eff, step.t)
		if p <= 0 then return nil, ("%s is grey at skill %d"):format(step.name, eff) end
		if not current or current.step ~= step then
			current = { step = step, from = skill, mean = 0, var = 0 }
			acc[#acc + 1] = current
		end
		current.to = skill + 1
		current.mean = current.mean + 1 / p
		current.var = current.var + (1 - p) / (p * p)
	end

	-- Steps are independent, so an item's mean and variance add up over steps (qty x crafts).
	local mean, var = {}, {}
	for _, a in ipairs(acc) do
		plan.steps[#plan.steps + 1] = {
			step = a.step, from = a.from, to = a.to, crafts = whole(a.mean, a.var, opts.safe), mean = a.mean,
		}
		for _, r in ipairs(a.step.reagents) do
			local id, qty = r[1], r[2]
			if not mean[id] then
				plan.order[#plan.order + 1] = id
				mean[id], var[id] = 0, 0
			end
			mean[id] = mean[id] + qty * a.mean
			var[id] = var[id] + qty * qty * a.var
		end
	end
	for id in pairs(mean) do plan.need[id] = whole(mean[id], var[id], opts.safe) end
	return plan
end

-- Rows for the reagent list: what is still missing after what you hold.
-- have = { [itemID] = count }. Rows come grouped by kind (herb, drop, vendor), in order of use.
local KIND_ORDER = { herb = 1, drop = 2, vendor = 3 }
function Logic.rows(route, plan, have)
	local rows = {}
	for i, id in ipairs(plan.order) do
		local item = route.ITEMS[id] or { name = "item " .. id, kind = "vendor" }
		local need, got = plan.need[id], have[id] or 0
		rows[#rows + 1] = {
			id = id, name = item.name, kind = item.kind, note = item.note, use = i,
			need = need, have = got, missing = math.max(0, need - got),
		}
	end
	table.sort(rows, function(a, b)
		local ka, kb = KIND_ORDER[a.kind] or 9, KIND_ORDER[b.kind] or 9
		if ka ~= kb then return ka < kb end
		return a.use < b.use
	end)
	return rows
end

-- Tooltip text for a row: what of it to keep for the route.
function Logic.keepText(row, target)
	if row.have == 0 then return ("need %d for Alchemy %d"):format(row.need, target) end
	if row.missing > 0 then
		return ("keep all %d for Alchemy %d, %d short"):format(row.have, target, row.missing)
	end
	local spare = row.have - row.need
	if spare == 0 then return ("keep all %d for Alchemy %d"):format(row.have, target) end
	return ("keep %d for Alchemy %d, %d spare"):format(row.need, target, spare)
end

-- Rank training the target needs beyond the current cap: { rank, ... } in order.
function Logic.training(route, maxRank, target)
	local out = {}
	maxRank = maxRank or 0
	if target <= maxRank then return out end
	for _, r in ipairs(route.RANKS) do
		if r.cap > maxRank then
			out[#out + 1] = r
			if r.cap >= target then break end
		end
	end
	return out
end
