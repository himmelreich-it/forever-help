-- Recipe data from SkillUp Forever (design 2, 4.3): reagents, output, colour thresholds, how a
-- recipe is learned and where its recipe item comes from, and which character knows what.
-- We keep no recipe lists of our own; the index below is rebuilt each session from SkillUp.
--
-- SkillUp answers nil, "loading" while its saved variables load, and RecipeSources answers
-- "loading" per profession while it reads its sources: those are retried, never cached as "no".

local _, ns = ...

local Recipes = {}
ns.Recipes = Recipes

local API = "SkillUpForever.API."
local PER_TICK = 150

local db = {} -- [recipeID] = { id, skillLine, reagents, output, skill, req }
local usedIn = {} -- [itemID] = { recipeID, ... }
local bySkillLine = {} -- [skillLine] = { recipeID, ... }
local sources = {} -- [recipeID] = RecipeSources answer, or false for none
local options = {} -- [itemID] = craft options for the current group
local building = false

Recipes.ready = false
Recipes.bonus = 0 -- SkillUp's Working Overtime bonus as a probability
Recipes.count = 0

function Recipes.get(id)
	return db[id]
end

function Recipes.forSkillLine(skillLine)
	return bySkillLine[skillLine] or {}
end

function Recipes.clearOptions()
	wipe(options)
end

local function add(list, key, value)
	local l = list[key]
	if not l then
		l = {}
		list[key] = l
	end
	l[#l + 1] = value
end

-- Reads every recipe, a few per frame, then calls done().
-- Whether SkillUp is installed and enabled (its API can appear later than our login: ForeverCore
-- waits for the end of combat before it starts).
function Recipes.expected()
	local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "SkillUpForever")
	return ok and loaded == true or ns.Deps.hasSkillUp()
end

function Recipes.build(done)
	if building then return end
	if not ns.Deps.hasSkillUp() then
		if Recipes.expected() then C_Timer.After(3, function() Recipes.build(done) end) end
		return
	end
	local ids, why = ns.Deps.call(API .. "Recipes")
	if not ids then
		if why == "loading" then C_Timer.After(3, function() Recipes.build(done) end) end
		return
	end
	building = true
	Recipes.ready = false
	wipe(db)
	wipe(usedIn)
	wipe(bySkillLine)
	local i = 0
	local function step()
		local last = math.min(i + PER_TICK, #ids)
		for n = i + 1, last do
			local id = ids[n]
			local r = ns.Deps.call(API .. "Recipe", id)
			if type(r) == "table" then
				local sk = ns.Deps.call(API .. "RecipeSkill", id)
				local req = ns.Deps.call(API .. "RecipeRequirement", id)
				local rec = {
					id = id,
					skillLine = r.skillLineID,
					reagents = r.reagents or {},
					output = r.output or false,
					skill = type(sk) == "table" and sk or nil,
					req = type(req) == "table" and req or nil,
				}
				if rec.skill and rec.skill.chanceBonus then
					Recipes.bonus = rec.skill.chanceBonus / 100
				end
				db[id] = rec
				add(bySkillLine, rec.skillLine, id)
				for _, g in ipairs(rec.reagents) do add(usedIn, g.itemID, id) end
			end
		end
		i = last
		if i < #ids then
			C_Timer.After(0, step)
		else
			Recipes.count = #ids
			Recipes.ready = true
			building = false
			done()
		end
	end
	step()
end

function Recipes.knows(key, id)
	return ns.Deps.call(API .. "Knows", key, id) == true
end

-- Where a recipe item comes from, as one line; nil when no source the group can use.
local function sourceText(src)
	for _, v in ipairs(src.vendors or {}) do
		if v.usable then return ("vendor: %s, %s"):format(v.name or "?", v.zone or "?") end
	end
	for _, q in ipairs(src.quests or {}) do
		if q.usable then return ("quest: %s"):format(q.title or "?") end
	end
	for _, d in ipairs(src.drops or {}) do
		if d.usable then return ("drop: %s (%s%%)"):format(d.name or "?", d.chance or "?") end
	end
	if src.world then return "world drop" end
	return nil
end

-- How `key` could make recipe `id`: { known = true }, { known = false, learnCost, learnSource },
-- or nil when it can't (no profession, skill too low, no usable source).
-- The second return is "loading" when SkillUp is still reading sources.
function Recipes.learn(key, char, id, values)
	local rec = db[id]
	if not rec then return nil end
	local prof = char.professions and char.professions[rec.skillLine]
	if not prof then return nil end
	if Recipes.knows(key, id) then return { known = true } end
	local req = rec.req
	if not req or (req.skill and prof.rank < req.skill) then return nil end
	if req.source == "trainer" then
		return { known = false, learnCost = req.trainerFee or 0, learnSource = "trainer" }
	end
	if req.source ~= "item" then return nil end
	local src = sources[id]
	if src == nil then
		local why
		src, why = ns.Deps.call(API .. "RecipeSources", id)
		if why == "loading" then return nil, "loading" end
		src = type(src) == "table" and src or false
		sources[id] = src
	end
	if not src then return nil end
	local text = sourceText(src)
	if not text then return nil end
	local itemID = req.recipeItem or src.itemID
	local cost = itemID and values.buy(itemID)
	return { known = false, learnCost = cost, learnSource = text, recipeItem = itemID }
end

local function qtyOf(reagents, itemID)
	for _, g in ipairs(reagents) do
		if g.itemID == itemID then return g.quantity end
	end
	return 0
end

local function crafterSet(group, values, list, pending)
	local out = {}
	for key, char in pairs(group) do
		local all = { known = true, learnCost = 0, sources = {} }
		local ok = true
		for _, id in ipairs(list) do
			local how, why = Recipes.learn(key, char, id, values)
			if why == "loading" then pending.loading = true end
			if not how then
				ok = false
				break
			end
			if not how.known then
				all.known = false
				all.learnCost = how.learnCost and all.learnCost and all.learnCost + how.learnCost or nil
				if all.sources[#all.sources] ~= how.learnSource then
					all.sources[#all.sources + 1] = how.learnSource
				end
				all.recipeItem = all.recipeItem or how.recipeItem
				all.learnRecipe = all.learnRecipe or id
			end
		end
		if ok then
			all.learnSource = table.concat(all.sources, "; ")
			if all.known then all.learnCost = nil end
			out[key] = all
		end
	end
	return out
end

-- Recipes that use an item directly or through one intermediate step (design 4.3), with who can
-- make them. Memoised per item until Engine clears it. Second return: true when SkillUp was still
-- loading sources, so the answer may grow.
function Recipes.craftOptions(itemID, group, values)
	local cached = options[itemID]
	if cached then return cached.list, cached.loading end
	local list, pending = {}, {}
	for _, id1 in ipairs(usedIn[itemID] or {}) do
		local r1 = db[id1]
		if r1 and r1.output then
			local q = qtyOf(r1.reagents, itemID)
			list[#list + 1] = {
				recipeID = id1, chain = { id1 }, output = r1.output, perCraft = q, reagents = r1.reagents,
				crafters = crafterSet(group, values, { id1 }, pending),
			}
			-- One intermediate step: r1 makes I, r2 uses I.
			local mid, made = r1.output.itemID, r1.output.quantity
			for _, id2 in ipairs(usedIn[mid] or {}) do
				local r2 = db[id2]
				if r2 and r2.output and r2.output.itemID ~= itemID then
					local need = qtyOf(r2.reagents, mid)
					local flat = {}
					for _, g in ipairs(r2.reagents) do
						if g.itemID ~= mid then flat[#flat + 1] = { itemID = g.itemID, quantity = g.quantity } end
					end
					for _, g in ipairs(r1.reagents) do
						flat[#flat + 1] = { itemID = g.itemID, quantity = g.quantity * need / made }
					end
					list[#list + 1] = {
						recipeID = id2, chain = { id1, id2 }, output = r2.output, perCraft = q * need / made,
						reagents = flat, crafters = crafterSet(group, values, { id1, id2 }, pending),
					}
				end
			end
		end
	end
	for _, o in ipairs(list) do
		o.name = ns.recipeName(o.recipeID)
	end
	options[itemID] = { list = list, loading = pending.loading }
	return list, pending.loading
end

-- Route input for one character's profession (design 4.2).
function Recipes.routeInput(key, char, skillLine)
	local prof = char.professions[skillLine]
	local list = {}
	for _, id in ipairs(bySkillLine[skillLine] or {}) do
		local r = db[id]
		if r.skill then
			local known = Recipes.knows(key, id)
			local trainAt = r.req and r.req.source == "trainer" and r.req.skill or nil
			if known or trainAt then
				list[#list + 1] = {
					id = id, skill = r.skill, reagents = r.reagents, known = known,
					trainAt = trainAt, trainFee = r.req and r.req.trainerFee,
				}
			end
		end
	end
	-- Reagents this character can make itself, one step deep, from any of its professions.
	local makes = {}
	for sl, p in pairs(char.professions) do
		for _, id in ipairs(bySkillLine[sl] or {}) do
			local r = db[id]
			if r.output and not makes[r.output.itemID] then
				local trainAt = r.req and r.req.source == "trainer" and r.req.skill
				if Recipes.knows(key, id) or (trainAt and trainAt <= p.rank + (p.bonus or 0)) then
					makes[r.output.itemID] = { reagents = r.reagents, quantity = r.output.quantity }
				end
			end
		end
	end
	-- Colours are in effective skill (base + racial bonus); the cap moves with the bonus.
	local bonus = prof.bonus or 0
	return { rank = prof.rank + bonus, racial = bonus, cap = ns.Route.CAP + bonus, recipes = list, makes = makes, bonus = Recipes.bonus }
end
