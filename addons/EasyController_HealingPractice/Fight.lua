-- Pure logic: the pretend party and the fight. No game API; offline tests load
-- it. Its damage is set from what your own heals and mana can do (ns.Capacity)
-- so it is as hard at any level.
local _, ns = ...

ns.DIFFICULTY = { easy = 0.5, normal = 0.8, hard = 1 } -- share of your capacity it asks for
ns.DURATION = 90 -- seconds, with every damage dealer alive
local PULLS, PULL_TIME, REST = 4, 30, 8 -- the pulls: how many, how long each lasts, the pause between
local SOFT, WORSE, WORSE_EVERY = 0.4, 1.2, 15 -- the wipe: starts soft, then this much harder every 15 s
local FIRE_WARNING, FIRE_BURNS, FIRE_SHARE, FIRE_STEPS = 1.5, 8, 0.08, 1.5 -- burns 8% a second until you have moved 1.5 s
local PULL_NEED = 1.3 -- one target to heal is easier than five
local TICK = 0.1
local LOW = 0.5 -- under this share of health, the time until your heal is noted
local HOT_EVERY = 3
local ILL_EVERY, ILL_TICKS = 3, 5 -- a poison: a tick every 3 s
local ILLS = { "poison", "disease", "magic" }
local ADD_EVERY, ADD_STAYS, ADD_HITS = 24, 10, 6 -- an add hits one of them for 10 s

local TANKS = { { "Bramwell", "WARRIOR" }, { "Hildegard", "WARRIOR" }, { "Fernanda", "DRUID" }, { "Aldous", "PALADIN" } }
local DAMAGE = {
	{ "Pippa", "MAGE" }, { "Corvin", "ROGUE" }, { "Thessaly", "HUNTER" }, { "Mordecai", "WARLOCK" },
	{ "Isolde", "PRIEST" }, { "Garrick", "SHAMAN" }, { "Quill", "MAGE" }, { "Rowena", "ROGUE" },
}

-- Your place first, as on the wheel; the tank in any of the others
local function party(you, random)
	local others = {}
	local tank = TANKS[random(#TANKS)]
	others[1] = { name = tank[1], class = tank[2], role = "tank", max = math.floor(you.max * 1.5) }
	local pool = {}
	for i, d in ipairs(DAMAGE) do pool[i] = d end
	for _ = 1, 3 do
		local d = table.remove(pool, random(#pool))
		others[#others + 1] = { name = d[1], class = d[2], role = "damage", max = math.floor(you.max * (0.8 + 0.2 * random())) }
	end
	local members = { { name = you.name, class = you.class, role = "you", max = you.max } }
	while #others > 0 do members[#members + 1] = table.remove(others, random(#others)) end
	for _, m in ipairs(members) do m.hp = m.max end
	return members
end

local Fight = {}
Fight.__index = Fight

-- The boss fight: steady hits on the tank, and two announced attacks in turn:
-- a big hit on the tank, and one on everybody.
-- opts: you = { name, class, max }, capacity (over ns.FightLength), difficulty, random;
-- kind = "boss";
--   "adds": every now and then one gets away from the tank and beats another
--   member, until the tank has it back or that member can't be hit;
--   "pulls": four pulls without a boss, short pauses between, on one mana bar;
--   "wipe": adds, and everything hits harder and harder: how long can you hold?
-- cures = { poison, disease, magic }: those you can remove, so they are thrown;
-- fire: fire under you now and then, until you move; loot: loot rolls appear
function ns.FightLength(kind)
	return kind == "pulls" and PULLS * PULL_TIME + (PULLS - 1) * REST or ns.DURATION
end

function ns.NewBossFight(opts)
	local f = setmetatable({}, Fight)
	f.kind = opts.kind or "boss"
	local pulls, withAdds = f.kind == "pulls", f.kind ~= "boss"
	f.random = opts.random or math.random
	f.members = party(opts.you, f.random)
	for i, m in ipairs(f.members) do if m.role == "tank" then f.tank = i end end
	f.boss = { name = "Gorvath the Unpractised", hp = 1 }
	f.time, f.carry, f.version = 0, 0, 0
	f.stats = { healed = 0, over = 0, casts = 0, mana = 0, answers = {}, deaths = {}, cures = {}, used = {}, moves = {},
		loot = { rolled = {}, missed = 0, away = 0 }, delayed = 0 }
	f.events, f.ills = {}, {}
	for _, ill in ipairs(ILLS) do if opts.cures and opts.cures[ill] then f.ills[#f.ills + 1] = ill end end
	f.nextIll = #f.ills > 0 and 14 or math.huge
	f.nextAdd = pulls and 10 or withAdds and 18 or math.huge
	f.nextFire = opts.fire and 22 or math.huge
	f.nextLoot = opts.loot and 26 or math.huge
	f.nextSwing = 1.5
	f.special = { at = pulls and math.huge or 10, kind = "crush" }
	f.pull = pulls and 1 or nil
	if pulls then f.boss.name = "Pull 1 of " .. PULLS end

	-- What must be healed, on top of most of what the health bars can take
	local need = opts.capacity * (ns.DIFFICULTY[opts.difficulty] or ns.DIFFICULTY.normal)
	-- (poisons and adds take their part out of it, not on top; each is also bounded
	-- by the health of who gets it)
	local ills, adds = #f.ills > 0 and 0.15 * need or 0, withAdds and 0.3 * need or 0
	need = need - ills - adds
	f.ill = math.min(0.25 * opts.you.max, ills / 4) / ILL_TICKS
	f.add = math.min(0.6 * opts.you.max, adds / (pulls and PULLS or 3) + 0.1 * opts.you.max) / ADD_HITS
	local tankTotal = 0.8 * f.members[f.tank].max + 0.75 * need
	f.swing = 0.55 * tankTotal / (ns.DURATION / 2)
	f.crush = math.min(0.45 * f.members[f.tank].max, 0.45 * tankTotal / 4)
	f.nova = math.min(0.4 * opts.you.max, (0.6 * 4 * opts.you.max + 0.25 * need) / 4 / 4)
	if pulls then f.swing = (0.8 * f.members[f.tank].max + PULL_NEED * need) / (PULLS * PULL_TIME / 2) end
	return f
end

local function push(f, event) f.events[#f.events + 1] = event end

function Fight:Finish(won, reason)
	if self.result then return end
	self.result = { won = won, reason = reason, time = self.time }
	self.cast = nil
	push(self, { kind = "end" })
end

-- quiet: no hit that would delay a cast (poison)
function Fight:Hurt(i, amount, quiet)
	local m = self.members[i]
	if m.dead or self.result then return end
	if not quiet then push(self, { kind = "hit", member = i }) end
	if self.kind == "wipe" then amount = amount * SOFT * WORSE ^ (self.time / WORSE_EVERY) end
	m.hp = math.max(0, m.hp - math.floor(amount + 0.5))
	self.version = self.version + 1
	if m.hp <= 0 then
		m.dead, m.lowSince, m.hot, m.ill = true, nil, nil, nil
		self.stats.deaths[#self.stats.deaths + 1] = m.name
		push(self, { kind = "death", member = i })
		local alive = 0
		for _, o in ipairs(self.members) do if o.role == "damage" and not o.dead then alive = alive + 1 end end
		if self.kind == "wipe" then
			local left = 0
			for _, o in ipairs(self.members) do if not o.dead then left = left + 1 end end
			if m.role == "you" then self:Finish(false, "you died") elseif left < 2 then self:Finish(false, "only you are left") end
		elseif m.role == "tank" then
			self:Finish(false, m.name .. ", your tank, died")
		elseif m.role == "you" then
			self:Finish(false, "you died")
		elseif alive == 0 then
			self:Finish(false, "nobody left to kill the boss")
		end
	elseif not m.lowSince and m.hp < LOW * m.max then
		m.lowSince = self.time
	end
end

-- Returns what it healed and what was too much
function Fight:Heal(i, amount, quiet)
	local m = self.members[i]
	if not m or self.result then return 0, 0 end
	local healed = m.dead and 0 or math.min(amount, m.max - m.hp)
	if healed > 0 then
		m.hp = m.hp + healed
		self.version = self.version + 1
	end
	if m.lowSince and healed > 0 and not quiet then
		self.stats.answers[#self.stats.answers + 1] = self.time - m.lowSince
		m.lowSince = m.hp < LOW * m.max and self.time or nil
	elseif m.hp >= LOW * m.max then
		m.lowSince = nil
	end
	self.stats.healed = self.stats.healed + healed
	self.stats.over = self.stats.over + amount - healed
	return healed, amount - healed
end

-- Blessing of Protection: nothing hits them for a while, and they hit nothing.
-- False: still under Forbearance
function Fight:Protect(i, secs, wait)
	local m = self.members[i]
	if m.dead or self.time < (m.forbid or 0) then return false end
	m.safe, m.forbid = self.time + secs, self.time + (wait or 0)
	return true
end

-- What ails member i is gone, if the spell cures that. False: nothing to cure
function Fight:Cure(i, cures)
	local m = self.members[i]
	if m.dead or not m.ill or not cures[m.ill.kind] then return false end
	self.stats.cures[#self.stats.cures + 1] = self.time - m.ill.since
	m.ill = nil
	return true
end

-- Light's Vigil on member i; one at a time. vigil: { min, max, secs }
function Fight:Vigil(i, vigil)
	if self.members[i].dead then return end
	self.vigil = { on = i, till = self.time + vigil.secs, min = vigil.min, max = vigil.max }
end

-- A Holy Shock on member i: the Vigil it uses up, or nil
function Fight:TakeVigil(i)
	local v = self.vigil
	if not v or v.on ~= i or self.time > v.till then return nil end
	self.vigil = nil
	return v
end

-- One word on a member in trouble, or nil
function Fight:Note(i)
	local m = self.members[i]
	if m.dead then return nil end
	if m.role == "you" and self.fire then return "MOVE!" end
	if self.time < (m.safe or 0) then return "PROTECTED" end
	if self.loose and self.loose.on == i then return "ADD!" end
	if m.ill then return m.ill.kind:upper() end
	return self.vigil and self.vigil.on == i and self.time <= self.vigil.till and "VIGIL" or nil
end

function Fight:Safe(i) return self.time < (self.members[i].safe or 0) end

-- One of the living who can be hit, not the tank; nil: nobody
function Fight:Someone()
	local list = {}
	for i, m in ipairs(self.members) do
		if not m.dead and m.role ~= "tank" and not self:Safe(i) then list[#list + 1] = i end
	end
	return #list > 0 and list[self.random(#list)] or nil
end

-- Who the boss hits: the tank; another while the tank can't be hit, or is dead
function Fight:Victim()
	if not self:Safe(self.tank) and not self.members[self.tank].dead then return self.tank end
	return self:Someone()
end

function Fight:Trouble()
	local t = self.time
	for i, m in ipairs(self.members) do
		if m.ill and not m.dead and t >= m.ill.at then
			m.ill.at, m.ill.left = m.ill.at + ILL_EVERY, m.ill.left - 1
			self:Hurt(i, self.ill, true)
			if m.ill and m.ill.left < 1 then m.ill = nil end
		end
	end
	if t >= self.nextIll then
		self.nextIll = t + 18 + 4 * self.random()
		local i = self:Someone()
		if i then
			self.members[i].ill = { kind = self.ills[self.random(#self.ills)], since = t, at = t + ILL_EVERY, left = ILL_TICKS }
		end
	end
	if self.loose then
		local on = self.loose.on
		if t >= self.loose.ends or self.members[on].dead or self:Safe(on) then
			self.loose = nil
		elseif t >= self.loose.at then
			self.loose.at = t + 1.5
			self:Hurt(on, self.add * (0.8 + 0.4 * self.random()))
		end
	elseif t >= self.nextAdd then
		self.nextAdd = t + ADD_EVERY
		local on = self:Someone()
		if on then self.loose = { on = on, at = t + 1.5, ends = t + ADD_STAYS } end
	end
end

-- Fire under you: warned, then it burns until you have moved enough
-- (self.moving: set from outside)
function Fight:Fire()
	local t, fire = self.time, self.fire
	if not fire then
		if t >= self.nextFire then
			self.fire = { since = t, at = t + FIRE_WARNING, ends = t + FIRE_WARNING + FIRE_BURNS, moved = 0 }
			self.nextFire = t + 28 + 6 * self.random()
		end
		return
	end
	if self.moving then fire.moved = fire.moved + TICK end
	if fire.moved >= FIRE_STEPS or t >= fire.ends then
		self.stats.moves[#self.stats.moves + 1] = t - fire.since
		self.fire = nil
	elseif t >= fire.at then
		fire.at = t + 1
		self:Hurt(1, FIRE_SHARE * self.members[1].max)
	end
end

-- Between two pulls. True while it lasts
function Fight:Resting()
	if not self.rest then return false end
	if self.time < self.rest then return true end
	self.rest, self.pull = nil, self.pull + 1
	self.boss.hp, self.boss.name = 1, ("Pull %d of %d"):format(self.pull, PULLS)
	self.nextSwing = self.time + 1
	self.nextAdd = self.time + 8
	return false
end

-- A heal over time: a new one takes the old one's place
function Fight:AddHot(i, total, secs)
	local m = self.members[i]
	if not m or m.dead or self.result then return end
	local ticks = math.max(1, math.floor(secs / HOT_EVERY))
	m.hot = { left = ticks, amount = math.floor(total / ticks + 0.5), at = self.time + HOT_EVERY }
end

function Fight:Tick()
	self.time = self.time + TICK
	local t = self.time
	for i, m in ipairs(self.members) do
		if m.hot and t >= m.hot.at then
			self:Heal(i, m.hot.amount, true)
			m.hot.left, m.hot.at = m.hot.left - 1, m.hot.at + HOT_EVERY
			if m.hot.left < 1 then m.hot = nil end
		end
	end
	if t >= self.nextLoot then
		self.nextLoot = t + 40
		push(self, { kind = "loot" })
	end
	if self:Resting() then return end
	self:Fire()
	if t >= self.nextSwing then
		self.nextSwing = self.nextSwing + 2
		local on = self:Victim()
		if on then self:Hurt(on, self.swing * (0.75 + 0.5 * self.random())) end
	end
	if self.cast then
		if t >= self.cast.ends then
			local kind = self.cast.kind
			self.cast = nil
			if kind == "crush" then
				local on = self:Victim()
				if on then self:Hurt(on, self.crush * (0.9 + 0.2 * self.random())) end
			else
				for i = 1, #self.members do self:Hurt(i, self.nova * (0.9 + 0.2 * self.random())) end
			end
			self.special = { at = t + 8 + 2 * self.random(), kind = kind == "crush" and "nova" or "crush" }
		end
	elseif t >= self.special.at then
		local crush = self.special.kind == "crush"
		self.cast = { kind = self.special.kind, name = crush and "Crushing Blow (tank)" or "Shadow Nova (everyone)",
			starts = t, ends = t + (crush and 2.5 or 2) }
	end
	self:Trouble()
	if self.result then return end
	local alive = 0
	for i, m in ipairs(self.members) do if m.role == "damage" and not m.dead and not self:Safe(i) then alive = alive + 1 end end
	-- (the wipe's boss never dies)
	local length = self.pull and PULL_TIME or ns.DURATION
	local least = self.kind == "wipe" and 0.1 or 0
	self.boss.hp = math.max(least, self.boss.hp - TICK / length * alive / 3)
	if self.boss.hp > 0 then return end
	if self.pull and self.pull < PULLS then
		self.rest, self.loose, self.fire = t + REST, nil, nil
		self.boss.name = "The tank runs on..."
	else
		self:Finish(true, "boss down")
	end
end

-- Moves the fight on; returns what happened: { { kind = "death", "hit", "loot" or "end", member } }
function Fight:Step(elapsed)
	self.events = {}
	self.carry = self.carry + math.min(elapsed, 0.5)
	while self.carry >= TICK and not self.result do
		self.carry = self.carry - TICK
		self:Tick()
	end
	return self.events
end

local function clock(s) return ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60)) end

local function average(list)
	local sum = 0
	for _, v in ipairs(list) do sum = sum + v end
	return sum / #list
end

-- The lines shown when it is over
function Fight:Summary()
	local s, r = self.stats, self.result
	local lines = { r.won and ((self.pull and "All pulls done in " or "Boss down in ") .. clock(r.time))
		or ("Wipe at " .. clock(r.time) .. ": " .. r.reason) }
	if self.kind == "wipe" then lines[1] = "You held out " .. clock(r.time) .. " (" .. r.reason .. ")" end
	local all = s.healed + s.over
	lines[#lines + 1] = ("Healed %d in %d casts, %d%% too much"):format(s.healed, s.casts,
		all > 0 and math.floor(100 * s.over / all + 0.5) or 0)
	lines[#lines + 1] = "Mana spent: " .. s.mana
	lines[#lines + 1] = "Deaths: " .. (#s.deaths > 0 and table.concat(s.deaths, ", ") or "none")
	if #s.answers > 0 then
		lines[#lines + 1] = ("Under half health until your heal: %.1f s on average"):format(average(s.answers))
	end
	if #s.cures > 0 then lines[#lines + 1] = ("Cured %d, after %.1f s on average"):format(#s.cures, average(s.cures)) end
	if #s.moves > 0 then lines[#lines + 1] = ("Out of the fire after %.1f s on average"):format(average(s.moves)) end
	if s.delayed > 0 then lines[#lines + 1] = ("Heals late because you were hit: %d"):format(s.delayed) end
	if #s.loot.rolled + s.loot.missed > 0 then
		lines[#lines + 1] = ("Loot: %d rolled%s, %d missed, %.1f s without your heals"):format(#s.loot.rolled,
			#s.loot.rolled > 0 and (" after %.1f s"):format(average(s.loot.rolled)) or "", s.loot.missed, s.loot.away)
	end
	if #s.used > 0 then lines[#lines + 1] = "Used: " .. table.concat(s.used, ", ") end
	return lines
end
