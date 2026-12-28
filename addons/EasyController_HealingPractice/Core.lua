-- EasyController_HealingPractice: practise healing alone with Easy
-- Controller's party spell wheel. A pretend party of five and a boss; your
-- heals are real casts (cast time, mana, cooldown) that land on you, and the
-- addon gives their healing to the member you picked. Minimap button, or
-- /ecpractice. EasyController_HealMode, when there, practises the same way.
--
-- Out of combat and out of a group only: a real fight, a group, your death or
-- a loading screen stops it and gives the wheel back (Wheel.lua).
-- * The healing is rolled from the spell's own description (Heals.lua): the
--   game never tells addons what a heal really did. English client only.
-- * A cast is followed by its castGUID: SENT (noted with the place used just
--   before), START, then SUCCEEDED, or one of the failures.
-- * db.log: what the game sent during the last practice, for checking after a
--   /reload (there is no error-catching addon to rely on).
local ADDON, ns = ...

local PREFIX = "|cff33ff99Healing Practice|r: "
function ns.Say(text) print(PREFIX .. text) end

local defaults = { difficulty = "easy", fight = "boss", fire = true, delays = true, loot = true, point = { "LEFT", "LEFT", 260, 40 } }
local COUNTDOWN = 3
local USED_FOR = 1 -- seconds a used place waits for its cast to be sent (spell queue)
local LOG_MAX = 400

local used -- { place, at }: the last place used, its cast not sent yet
local OATH = 1328548 -- Oath of Light (id from HealKit)
local PRETEND_WAIT = 1.5
local LATE, LATE_MOST = 0.5, 1 -- a hit delays your cast this much, all of them no more than this (verify for Forever)

local oath, critWorth, keeps = nil, 1.5, 0 -- as your talents have them, read when a practice starts
local specials = {} -- spell ID -> what a pretended spell does (ns.ParseSpecial)
local curing -- { place, id, at }: the last cure pressed, until the game refuses it
local usedUp = {} -- spell ID -> true: once a fight
local pretendAt = 0
local moving = false
local late = {} -- { cast, at }: cast, but not landed yet
local REAL_WAIT = 0.4 -- seconds a cast waits for the game to tell whether it was critical
local realHeal -- { at, crit }: the last real heal on you, not matched to a cast yet
local unsure -- { cast, at }: cast, the game hasn't told yet
local casts = {} -- castGUID -> { place, spell }
local heals -- spell ID -> { heal, cast, cost }, those met in this practice
local countdown -- seconds before the fight moves
local running = false
local rollSoon = false -- /ecpractice roll: the first loot roll 2 seconds into the next fight
local giveBack = false -- the wheel still to be given back (locked)

local function log(...)
	local parts = { ("%.2f"):format(GetTime()) }
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		parts[#parts + 1] = issecretvalue(v) and "<secret>" or tostring(v)
	end
	local list = ns.db.log
	if #list < LOG_MAX then list[#list + 1] = table.concat(parts, " | ") end
end

-- A number the game may hide: nil then
local function open(ok, value)
	if ok and not issecretvalue(value) and type(value) == "number" then return value end
	return nil
end

---------------------------------------------------------------------------
-- Your heals
---------------------------------------------------------------------------
local function manaCost(id)
	for _, c in ipairs(C_Spell.GetSpellPowerCost(id) or {}) do
		if c.type == Enum.PowerType.Mana then return c.cost end
	end
	return 0
end

-- { heal, cast, cost } or nil. Second result: true when the game hasn't
-- loaded its description yet (asked for; try again)
local function readSpell(id)
	if heals and heals[id] then return heals[id] end
	local text = C_Spell.GetSpellDescription(id)
	if issecretvalue(text) then return nil end
	if not text or text == "" then
		C_Spell.RequestLoadSpellData(id)
		return nil, true
	end
	local info = C_Spell.GetSpellInfo(id)
	local vigil = ns.ParseVigil(text)
	local heal = vigil and { min = 0, max = 0 } or ns.ParseHeal(text)
	log("spell", id, info and info.name, text, heal and (heal.min .. "-" .. heal.max) or "not a heal",
		info and info.castTime, manaCost(id))
	specials[id] = not heal and ns.ParseSpecial(text) or nil
	if not heal then return nil end
	local spell = { name = info and info.name or "", heal = heal, vigil = vigil,
		cast = (info and info.castTime or 0) / 1000, cost = manaCost(id) }
	if heals then heals[id] = spell end
	return spell
end

function ns.IsHeal(id) return readSpell(id) ~= nil end

-- Purify and the like: a real cast on you, so its mana is really gone; it
-- cures the member you picked. nil: not one of those
local function readCure(id)
	local what = specials[id]
	if not (what and what.kind == "cleanse") then return nil end
	return { name = C_Spell.GetSpellName(id) or "", cure = what, cast = 0, cost = manaCost(id) }
end

-- Oath of Light on the tank and your talents. True: the game hasn't loaded a text yet
local function readTalents()
	local text = C_Spell.GetSpellDescription(OATH)
	if not text or text == "" then C_Spell.RequestLoadSpellData(OATH) end
	oath = ns.ParseOath(text)
	local talents = ns.ReadTalents()
	critWorth, keeps = ns.CritWorth(talents), ns.KeepsCasting(talents)
	log("oath", text, oath and "read" or "not read")
	for _, talent in ipairs(talents) do log("talent", talent.name, talent.rank, talent.id, talent.text) end
	log("critical heals", critWorth, "keeps casting", keeps)
	return not text or text == ""
end

local function bonusOf(spell) return oath and oath[spell.name:lower()] or 0 end

-- A press of a spell that isn't cast for real. Returns what to show
local function pretend(i, id)
	local fight, what = ns.fight, specials[id]
	local info = C_Spell.GetSpellInfo(id)
	local name = info and info.name or "This"
	if not running or countdown then return "The fight hasn't started" end
	if not what then return name .. " has no use in this fight" end
	if usedUp[id] then return name .. " is used up: once a fight" end
	if UnitCastingInfo("player") or GetTime() < pretendAt then return "Not ready: still casting" end
	local member = fight.members[i]
	if member.dead then return member.name .. " is dead" end
	local said
	if what.kind == "full" then
		local healed = fight:Heal(i, fight.members[1].max)
		ns.ShowHeal(i, healed, false)
		said = name .. ": " .. member.name .. " +" .. healed .. " (your mana would be gone)"
	elseif what.kind == "protect" then
		if not fight:Protect(i, what.secs, what.wait) then return member.name .. " still has Forbearance" end
		member.blessing = info and info.iconID
		said = name .. " on " .. member.name .. (i == fight.tank and ": the boss turns to the others!" or "")
	else
		if not fight:Cure(i, what) then return "Nothing to cure on " .. member.name end
		said = member.name .. " cured"
	end
	if what.kind ~= "cleanse" then
		usedUp[id] = true
		fight.stats.used[#fight.stats.used + 1] = name
	end
	pretendAt = GetTime() + PRETEND_WAIT
	fight.stats.mana = fight.stats.mana + manaCost(id)
	log("pretend", name, i, said)
	return said
end

-- The wheel and the healing mode as they were. False: still locked
local function restore()
	local wheel = ns.Wheel.Off()
	local mode = _G.EasyController_HealModeAPI
	return (not mode or mode.Practice(nil)) and wheel
end

---------------------------------------------------------------------------
-- Start and stop
---------------------------------------------------------------------------
function ns.Running() return running end

local function refusal()
	if InCombatLockdown() then return "not in combat." end
	if IsInGroup() then return "not in a group." end
	if UnitIsDeadOrGhost("player") then return "not while dead." end
	if not ns.Wheel.Check() then return "Easy Controller changed or its wheels aren't there. Tell Claude." end
	return nil
end

function ns.Start(retried)
	local no = refusal()
	if no then return ns.Say(no) end
	if running then ns.Stop() end
	ns.db.log = {}
	heals = {}
	wipe(specials)
	wipe(usedUp)
	wipe(late)
	realHeal, unsure, curing = nil, nil, nil
	pretendAt = 0
	local ids = ns.Wheel.Spells()
	local mode = _G.EasyController_HealModeAPI
	for _, id in ipairs(mode and mode.Spells() or {}) do ids[#ids + 1] = id end
	local list, practise, waiting = {}, {}, readTalents()
	for _, id in ipairs(ids) do
		local spell, later = readSpell(id)
		waiting = waiting or later
		if spell then
			practise[id] = true
			spell.bonus = bonusOf(spell)
			list[#list + 1] = spell
		end
	end
	if waiting and not retried then
		C_Timer.After(1, function() ns.Start(true) end)
		return
	end
	if #list == 0 then
		return ns.Say(#ids == 0 and "put a heal on a button first: Easy Controller's Gamepad tab, the Party list."
			or "none of your party wheels holds a heal I can read (English client only).")
	end

	local max = open(pcall(UnitHealthMax, "player")) or 2000
	local manaMax = open(pcall(UnitPowerMax, "player", Enum.PowerType.Mana)) or 0
	local mana = open(pcall(UnitPower, "player", Enum.PowerType.Mana))
	local _, class = UnitClass("player")
	local capacity = ns.Capacity(list, manaMax, ns.FightLength(ns.db.fight))
	log("start", ns.db.fight, ns.db.difficulty, "health", max, "mana", manaMax, "capacity", math.floor(capacity))
	-- (only what your healing mode buttons can cure: the party wheels cast for real)
	local cures = {}
	for _, id in ipairs(mode and mode.Spells() or {}) do
		local what = specials[id]
		if what and what.kind == "cleanse" then for ill in pairs(what) do cures[ill] = true end end
	end
	local fight = ns.NewBossFight({ kind = ns.db.fight, cures = cures, fire = ns.db.fire, loot = ns.db.loot,
		you = { name = UnitName("player"), class = class, max = max },
		capacity = capacity, difficulty = ns.db.difficulty })
	if rollSoon then fight.nextLoot = 2 end
	rollSoon = false
	ns.fight = fight
	if not ns.Wheel.On(practise) then
		ns.fight = nil
		return ns.Say("the wheel isn't ready yet; try again.")
	end
	if mode then
		mode.Practice({
			isHeal = function(id) return ns.IsHeal(id) or readCure(id) ~= nil end,
			used = ns.PlaceUsed,
			member = function(i)
				local m = fight.members[i]
				m.note = fight:Note(i)
				m.oath = oath and m.role == "tank" and C_Spell.GetSpellTexture(OATH) or nil
				if m.blessing and fight.time >= m.safe then m.blessing = nil end
				return m
			end,
			can = function(id) return specials[id] ~= nil and not usedUp[id] end,
			pretend = pretend,
			window = ns.Loot.Focused,
			alert = function()
				if ns.Loot.Focused() then return "|cffff7060The loot window has your buttons|r" end
				if fight.fire and not fight.result then return "|cffff7060Fire under you: move!|r" end
				return ns.Loot.Waiting() and "|cffffd200Loot roll on the left: touchpad / View to choose|r" or nil
			end,
		})
	end
	used, countdown, running = nil, COUNTDOWN, true
	wipe(casts)
	ns.StartPanel()
	ns.SetPanelText("")
	if mana and manaMax > 0 and mana < 0.8 * manaMax then
		ns.Say("you're low on mana, and the fight counts on all of it: drink first for a fair one.")
	end
end

-- why: shown on the panel (nil when a finished fight has its own summary)
function ns.Stop(why)
	if not running then return end
	running = false
	log("stop", why)
	used = nil
	wipe(casts)
	wipe(late)
	realHeal, unsure = nil, nil
	ns.Loot.Hide()
	ns.MarkRow(nil)
	giveBack = not restore()
	ns.SetPanelText(why and ("Stopped: " .. why .. ".") or "")
end

local function finish()
	local fight = ns.fight
	local lines = fight:Summary()
	if fight.kind == "wipe" then
		local best = ns.db.best or {}
		ns.db.best = best
		local before = best[ns.db.difficulty]
		if before then lines[1] = lines[1] .. (fight.time > before and ", your best yet" or (", best %d s"):format(before)) end
		best[ns.db.difficulty] = math.max(before or 0, math.floor(fight.time))
	end
	log("result", unpack(lines))
	ns.Stop()
	ns.SetPanelText(table.concat(lines, "\n"))
end

local land, settle

-- What happened to the fight in this step
local function happened(e, mode)
	if e.kind == "end" then
		finish()
	elseif e.kind == "loot" then
		-- (its keys lie over healing mode's; without it the wheels would be under them)
		if mode and mode.On() then
			ns.Loot.Show(ns.fight.stats.loot, math.random)
			log("loot", ns.Loot.Where())
		elseif ns.fight.time < 3 then
			ns.Say("no loot roll: turn healing mode on first, its window needs it.")
		end
	elseif e.kind == "hit" and e.member == 1 and ns.db.delays then
		for _, cast in pairs(casts) do
			if cast.started and cast.spell.cast > 0 and math.random() * 100 >= keeps then
				cast.late = math.min(LATE_MOST, (cast.late or 0) + LATE)
			end
		end
	end
end

local function landLate()
	for i = #late, 1, -1 do
		if ns.fight.time >= late[i].at then land(table.remove(late, i).cast) end
	end
end

function ns.OnUpdate(elapsed)
	local fight, mode = ns.fight, _G.EasyController_HealModeAPI
	if not fight then return end
	if running then
		if countdown then
			countdown = countdown - elapsed
			ns.SetPanelText("Starts in " .. math.max(1, math.ceil(countdown)) .. "...")
			if countdown <= 0 then
				countdown = nil
				ns.SetPanelText((mode and "Heal with healing mode or your party wheels." or "Heal with your party wheels.")
					.. (oath and "\nOath of Light is on the tank." or ""))
			end
		else
			fight.moving = moving
			for _, e in ipairs(fight:Step(elapsed)) do happened(e, mode) end
			if running then
				if unsure and GetTime() - unsure.at > REAL_WAIT then settle(nil) end
				landLate()
				ns.Loot.Step(elapsed)
			end
		end
	end
	ns.DrawPanel(fight)
end

---------------------------------------------------------------------------
-- Casts
---------------------------------------------------------------------------
function ns.PlaceUsed(i)
	if not running then return end
	used = { place = i, at = GetTime() }
	curing = nil
	log("place", i)
end

function land(cast)
	local fight = ns.fight
	fight.stats.mana = fight.stats.mana + cast.spell.cost
	if cast.spell.cure then
		return log("cure", cast.place, fight:Cure(cast.place, cast.spell.cure) and "cured" or "nothing to cure")
	end
	fight.stats.casts = fight.stats.casts + 1
	local heal = cast.spell.heal
	-- (as the real cast was; rolled only when the game didn't tell)
	local critChance = open(pcall(GetSpellCritChance)) or 0
	local own = critChance
	if cast.crit ~= nil then own = cast.crit and 100 or 0 end
	if cast.spell.vigil then
		fight:Vigil(cast.place, cast.spell.vigil)
		return log("vigil", cast.place)
	end
	for i = 1, #fight.members do
		if i == cast.place or heal.group then
			local bonus = i == fight.tank and bonusOf(cast.spell) or 0
			local amount, crit = ns.RollHeal(heal, i == cast.place and own or critChance, math.random, bonus, critWorth)
			local healed, over = 0, 0
			if amount > 0 then
				healed, over = fight:Heal(i, amount)
				ns.ShowHeal(i, healed, crit)
			end
			if heal.hot then fight:AddHot(i, heal.hot.total, heal.hot.secs) end
			log("landed", i, amount, healed, over, crit and "critical" or "", cast.crit == nil and "rolled" or "real")
		end
	end
	-- Light's Vigil: Holy Shock heals them all as well, each with a chance of
	-- its own (whether Oath of Light adds to this part: its text doesn't say)
	local vigil = cast.spell.name:lower() == "holy shock" and fight:TakeVigil(cast.place)
	for i = 1, vigil and #fight.members or 0 do
		local amount, crit = ns.RollHeal(vigil, critChance, math.random, 0, critWorth)
		local healed, over = fight:Heal(i, amount)
		ns.ShowHeal(i, healed, crit)
		log("vigil heal", i, amount, healed, over)
	end
end

local function arrive(cast)
	if cast.late then
		log("late", cast.late)
		ns.fight.stats.delayed = ns.fight.stats.delayed + 1
		late[#late + 1] = { cast = cast, at = ns.fight.time + cast.late }
	else
		land(cast)
	end
end

-- The waiting cast lands. crit: true, false, or nil when the game didn't tell
function settle(crit)
	local cast = unsure.cast
	unsure, cast.crit = nil, crit
	arrive(cast)
end

-- A real heal on you. It comes just before the end of a cast with a cast time,
-- just after that of an instant one
local function onRealHeal(crit)
	if unsure then settle(crit) else realHeal = { at = GetTime(), crit = crit } end
end

local function onCast(event, guid, id)
	if event == "UNIT_SPELLCAST_START" then
		if casts[guid] then
			casts[guid].started = true
			ns.MarkRow(casts[guid].place)
		end
		return
	end
	local cast = casts[guid]
	if not cast then return end
	log(event, guid, id)
	-- (STOP comes before SUCCEEDED or a failure: those decide)
	if event == "UNIT_SPELLCAST_STOP" then return end
	casts[guid] = nil
	ns.MarkRow(nil)
	if event ~= "UNIT_SPELLCAST_SUCCEEDED" then return end
	curing = nil
	if unsure then settle(nil) end
	local real = realHeal
	realHeal = nil
	if cast.spell.vigil or cast.spell.cure then
		arrive(cast)
	elseif real and GetTime() - real.at < 0.2 then
		cast.crit = real.crit
		arrive(cast)
	else
		unsure = { cast = cast, at = GetTime() }
	end
end

-- The game may refuse a cure because nothing ails you (not known for Forever):
-- the member is cured all the same, only your mana stays
local function refused(text)
	if issecretvalue(text) or type(text) ~= "string" then return end
	log("refused", text)
	local cure = curing
	if cure and GetTime() - cure.at < USED_FOR and text:lower():find("nothing to", 1, true) then
		curing = nil
		pretend(cure.place, cure.id)
	end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("UI_ERROR_MESSAGE")
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "PLAYER_DEAD",
	"PLAYER_LEAVING_WORLD", "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING" }) do
	f:RegisterEvent(event)
end
for _, event in ipairs({ "SENT", "START", "STOP", "SUCCEEDED", "FAILED", "FAILED_QUIET", "INTERRUPTED" }) do
	f:RegisterUnitEvent("UNIT_SPELLCAST_" .. event, "player")
end
-- (tells whether a real heal was critical; its amount is hidden)
f:RegisterUnitEvent("UNIT_COMBAT", "player")
f:SetScript("OnEvent", function(self, event, ...)
	if event == "ADDON_LOADED" then
		if ... ~= ADDON then return end
		self:UnregisterEvent("ADDON_LOADED")
		EasyController_HealingPracticeDB = EasyController_HealingPracticeDB or {}
		ns.db = EasyController_HealingPracticeDB
		for key, value in pairs(defaults) do
			if ns.db[key] == nil then ns.db[key] = value end
		end
		ns.db.minimap = ns.db.minimap or { angle = 160, hide = false }
		ns.db.log = ns.db.log or {}
		ns.CreateMinimapButton()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if giveBack then giveBack = not restore() end
	elseif event == "PLAYER_STARTED_MOVING" or event == "PLAYER_STOPPED_MOVING" then
		moving = event == "PLAYER_STARTED_MOVING"
	elseif not running then
		return
	elseif event == "PLAYER_REGEN_DISABLED" then
		ns.Stop("a real fight started")
	elseif event == "GROUP_ROSTER_UPDATE" then
		if IsInGroup() then ns.Stop("you joined a group") end
	elseif event == "PLAYER_DEAD" then
		ns.Stop("you died for real")
	elseif event == "PLAYER_LEAVING_WORLD" then
		ns.Stop("loading screen")
	elseif event == "UNIT_COMBAT" then
		log(event, select(2, ...))
		local _, action, flag = ...
		if action == "HEAL" then onRealHeal(flag == "CRITICAL") end
	elseif event == "UI_ERROR_MESSAGE" then
		refused((select(2, ...)))
	elseif event == "UNIT_SPELLCAST_SENT" then
		local _, _, guid, id = ...
		if issecretvalue(guid) or issecretvalue(id) then return log("hidden cast") end
		log("SENT", guid, id)
		local spell = used and GetTime() - used.at < USED_FOR and (readSpell(id) or readCure(id))
		if spell and spell.cure then curing = { place = used.place, id = id, at = GetTime() } end
		if spell then casts[guid] = { place = used.place, spell = spell } end
		used = nil
	else
		local _, guid, id = ...
		-- (refused before it was even sent)
		if event == "UNIT_SPELLCAST_FAILED" and used and not issecretvalue(id) and readCure(id) then
			curing = { place = used.place, id = id, at = used.at }
			used = nil
		end
		if not issecretvalue(guid) then onCast(event, guid, id) end
	end
end)

SLASH_ECPRACTICE1 = "/ecpractice"
SlashCmdList.ECPRACTICE = function(msg)
	msg = strtrim(msg or ""):lower()
	if msg == "stop" then
		ns.Stop("by you")
	elseif ns.DIFFICULTY[msg] then
		ns.db.difficulty = msg
		ns.Start()
	elseif msg == "" then
		ns.TogglePanel()
	elseif msg == "boss" or msg == "adds" or msg == "pulls" or msg == "wipe" then
		ns.db.fight = msg
		ns.Start()
	elseif msg == "roll" then
		rollSoon = true
		ns.Start()
		if ns.Running() then ns.Say("a loot roll comes 2 seconds into the fight: left edge of the screen, halfway up.") end
	elseif msg == "minimap" then
		ns.db.minimap.hide = not ns.db.minimap.hide
		ns.UpdateMinimapButton()
	else
		ns.Say("/ecpractice (the panel) | boss | adds | pulls | wipe | easy | normal | hard | roll | stop | minimap")
	end
end
