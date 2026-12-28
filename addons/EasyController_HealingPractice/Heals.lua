-- Pure logic: what a heal does, read from its (English) description, since the
-- game hides real heal amounts from addons. No game API; offline tests load it.
-- Forever's descriptions already include your +healing (HealKit relies on it).
local _, ns = ...

-- "1,234" is one number
local function plain(text)
	return (text:gsub("(%d),%f[%d](%d%d%d)%f[%D]", "%1%2"))
end

-- { min, max, hot = { total, secs }, group } or nil when it isn't a heal of a
-- known amount (Lay on Hands, blessings, Cleanse...)
function ns.ParseHeal(description)
	if type(description) ~= "string" then return nil end
	local text = plain(description):lower():gsub("%s+", " ")
	local at = text:find("heal", 1, true)
	if not at then return nil end
	local heal = {}
	local rest = text:sub(at)
	-- "Heals a friendly target for 42 to 51." / "... or 204 to 220 healing to an ally"
	local min, max = text:match("(%d+) to (%d+) healing")
	if not min then min, max = rest:match("for (%d+) to (%d+)") end
	if not min then
		-- "Heals ... for 160." but not "for 32 over 12 sec"
		local n, after = rest:match("^heal[^%.%d]-for (%d+)(.*)")
		if n and not after:find("^%D-over %d+ sec") then min, max = n, n end
	end
	heal.min, heal.max = tonumber(min), tonumber(max)
	-- "for 32 over 12 sec", "of 45 damage over 15 sec", "and another 98 over 21 sec"
	local total, secs = rest:match("(%d+)[^%d%.]-over (%d+) sec")
	if total and tonumber(secs) >= 3 then heal.hot = { total = tonumber(total), secs = tonumber(secs) } end
	if not (heal.min or heal.hot) then return nil end
	heal.min, heal.max = heal.min or 0, heal.max or 0
	heal.group = text:find("party members", 1, true) and true or nil
	return heal
end

-- What a spell that is only pretended does (never cast for real: it would cost
-- you its long cooldown, and all your mana), or nil:
-- { kind = "full" }: Lay on Hands; { kind = "protect", secs, wait }: Blessing of
-- Protection, wait = Forbearance; { kind = "cleanse", poison, disease, magic }
function ns.ParseSpecial(description)
	if type(description) ~= "string" then return nil end
	local text = description:lower():gsub("%s+", " ")
	if text:find("heals a friendly target for an amount equal to", 1, true) then return { kind = "full" } end
	local secs = text:match("protected from all physical attacks for (%d+) sec")
	if secs then
		local wait = text:match("forbearance for (%d+) min")
		return { kind = "protect", secs = tonumber(secs), wait = wait and wait * 60 or 0 }
	end
	local removes = text:match("removing (.*)") or text:match("removes (.*)")
	if removes then
		local c = { kind = "cleanse" }
		for _, what in ipairs({ "poison", "disease", "magic" }) do c[what] = removes:find(what, 1, true) and true or nil end
		if c.poison or c.disease or c.magic then return c end
	end
	return nil
end

-- Light's Vigil: heals nothing itself; the next Holy Shock on its target also
-- heals the whole party. { min, max, secs } or nil
function ns.ParseVigil(description)
	if type(description) ~= "string" then return nil end
	local text = plain(description):lower():gsub("%s+", " ")
	if not text:find("next holy shock on the target", 1, true) then return nil end
	local min, max = text:match("their party for (%d+) to (%d+)")
	if not min then return nil end
	return { min = tonumber(min), max = tonumber(max), secs = tonumber(text:match("for (%d+) sec")) or 30 }
end

-- Oath of Light: what it adds to each heal on its target, by lower-case spell
-- name; nil when the text says none
function ns.ParseOath(description)
	if type(description) ~= "string" then return nil end
	local text, oath = plain(description):lower(), {}
	for _, name in ipairs({ "holy light", "flash of light", "holy shock" }) do
		oath[name] = tonumber(text:match(name .. "[^%d]-by up to (%d+)") or text:match(name .. "[^%d]-by (%d+)"))
	end
	return next(oath) and oath or nil
end

-- How much a critical heal is worth with your talents (1.5 without any).
-- list: { { name, rank, text } }. Healing Light is in the spells' own texts
-- already (seen: Flash of Light 140-153 became 157-171), and what makes casts
-- faster or cheaper works by itself: they are real casts.
function ns.CritWorth(list)
	for _, talent in ipairs(list) do
		-- ("critical strike bonus", "critical strike healing bonus")
		local more = plain(talent.text or ""):lower():match("critical strike[%a ]- bonus[^%.]-by (%d+)%%")
		if more then return 1.5 + 0.5 * more / 100 end
	end
	return 1.5
end

-- The chance in % that a hit doesn't delay your cast (Spiritual Focus)
function ns.KeepsCasting(list)
	for _, talent in ipairs(list) do
		local text = plain(talent.text or ""):lower()
		local chance = text:match("(%d+)%% chance to avoid") or text:match("(%d+)%% chance to not lose casting time")
		if chance then return tonumber(chance) end
	end
	return 0
end

-- One cast's direct healing: rolled in its range, more with a bonus (Oath of
-- Light), then more on a critical
function ns.RollHeal(heal, critChance, random, bonus, critWorth)
	local amount = heal.min + (heal.max - heal.min) * random()
	if amount > 0 then amount = amount + (bonus or 0) end
	local crit = amount > 0 and random() * 100 < (critChance or 0)
	return math.floor(amount * (crit and (critWorth or 1.5) or 1) + 0.5), crit
end

-- How much these spells can heal in `duration` seconds with `mana`: the
-- fastest one cast without a pause, or the cheapest until the mana is gone,
-- whichever is less. spells: { { heal, cast = seconds, cost = mana, bonus } }, bonus:
-- what Oath of Light adds on the tank, who gets about half of your heals
function ns.Capacity(spells, mana, duration)
	local perSecond, perMana = 0, 0
	for _, s in ipairs(spells) do
		local amount = (s.heal.min + s.heal.max) / 2 + (s.heal.hot and s.heal.hot.total or 0) + 0.5 * (s.bonus or 0)
		perSecond = math.max(perSecond, amount / math.max(1.5, s.cast or 0))
		if (s.cost or 0) > 0 then perMana = math.max(perMana, amount / s.cost) end
	end
	local byTime = perSecond * duration * 0.7
	if perMana <= 0 or (mana or 0) <= 0 then return byTime end
	return math.min(byTime, perMana * mana)
end
