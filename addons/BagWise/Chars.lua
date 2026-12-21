-- Records what each character has and can do, account-wide in BagWiseDB.chars:
-- professions with rank and when each was last opened, bags, and bank (design 3).
--
-- Forever notes:
--   * The key is SkillUp's ForeverCore.CharacterKey ("Name Surname-ServerID"), so SkillUp's
--     Knows(key, recipe) answers for the same character.
--   * Forever's character bank tabs are bag IDs 6-14 (Enum.BagIndex.CharacterBankTab_1..9);
--     they are only readable while the bank is open, so the bank is saved then.
--   * SkillUp's Knows() is false both for "doesn't know" and "never scanned", so we keep our own
--     scannedAt per profession.

local _, ns = ...

local Chars = {}
ns.Chars = Chars

local BAGS_FIRST, BAGS_LAST = 0, 5 -- backpack, four bags, reagent bag

-- Forever's profession APIs report other skill-line IDs than SkillUp's recipe data uses
-- (GetProfessionInfo gave 8167, 8175, ...), so professions are keyed by name, as SkillUp does
-- (its Data/Recipes.lua ProfessionSkillLines). enUS names only.
local SKILL_LINES = {
	["Alchemy"] = 171, ["Blacksmithing"] = 164, ["Cooking"] = 185, ["Enchanting"] = 333,
	["Engineering"] = 202, ["First Aid"] = 129, ["Fishing"] = 356, ["Herbalism"] = 182,
	["Leatherworking"] = 165, ["Mining"] = 186, ["Poisons"] = 40, ["Skinning"] = 393, ["Tailoring"] = 197,
}

function Chars.skillLine(name, reported)
	local id = name and SKILL_LINES[name]
	if not id then
		ns.Deps.note("profession " .. tostring(name), ("unknown profession %s (%s): not used"):format(tostring(name), tostring(reported)))
	end
	return id
end
local bankOpen = false

-- SkillUp's key when it is loaded, so Knows(key, recipe) answers for the same character.
-- Without it, the same format built here: "Name-Realm" on a named realm, else
-- "Name Surname-ServerID" from the player GUID (Forever realms have no name).
function Chars.key()
	if type(ns.Deps.get("ForeverCore.CharacterKey")) == "function" then
		return ns.Deps.call("ForeverCore.CharacterKey")
	end
	local name, surname = UnitName("player")
	local server = (UnitGUID("player") or ""):match("^Player%-(%d+)%-")
	if not name or name == "" or not server then return nil end
	local realm = GetNormalizedRealmName()
	if realm and realm ~= "" then return name .. "-" .. realm end
	if surname and surname ~= "" then name = name .. " " .. surname end
	return name .. "-" .. server
end

-- Ruleset as Bagnon and TSM read it (Enum.GameRule.*Ruleset; verify with /bw check).
local function rule(name)
	local id = Enum.GameRule and Enum.GameRule[name]
	if id == nil then return false end
	local ok, active = pcall(C_GameRules.IsGameRuleActive, id)
	return ok and active == true
end

function Chars.ruleset()
	if rule("HardcoreRuleset") then return "Hardcore" end
	local base = rule("PvPRuleset") and "PvP" or "PvE"
	return (rule("RPRuleset") and "RP-" or "") .. base
end

-- The current character's record, created on first use. nil until the key is known.
function Chars.me()
	local key = Chars.key()
	if not key then return nil end
	local c = ns.db.chars[key]
	if not c then
		c = { professions = {}, bags = {}, bank = {}, boundBags = {}, boundBank = {} }
		ns.db.chars[key] = c
	end
	return c, key
end

local function recordIdentity()
	local c = Chars.me()
	if not c then return end
	local name, surname = UnitName("player")
	c.name = name
	c.surname = surname
	c.faction = UnitFactionGroup("player")
	c.ruleset = Chars.ruleset()
	c.level = UnitLevel("player")
	c.seenAt = time()
end

local function recordProfessions()
	local c = Chars.me()
	if not c then return end
	local seen, changed = {}, false
	for _, index in pairs({ GetProfessions() }) do
		local name, _, rank, maxRank, _, _, reported, modifier = GetProfessionInfo(index)
		local skillLine = Chars.skillLine(name, reported)
		if skillLine then
			seen[skillLine] = true
			local p = c.professions[skillLine] or {}
			-- Recipe colours are in effective skill (base + racial bonus), as in SkillUp.
			local bonus = modifier or 0
			if p.rank ~= rank or p.bonus ~= bonus then changed = true end
			p.name, p.rank, p.maxRank, p.bonus = name, rank, maxRank, bonus
			c.professions[skillLine] = p
		end
	end
	-- Skill lines can arrive empty at login; that is not every profession dropped.
	if next(seen) then
		for skillLine in pairs(c.professions) do
			if not seen[skillLine] then
				c.professions[skillLine] = nil
				changed = true
			end
		end
	end
	-- SKILL_LINES_CHANGED also fires on weapon skill-ups: recompute only on a profession change.
	if changed then ns.Engine.changed("professions") end
end

local function scanBags(first, last, into, bound)
	wipe(into)
	wipe(bound)
	for bag = first, last do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID then
				into[info.itemID] = (into[info.itemID] or 0) + info.stackCount
				if info.isBound then bound[info.itemID] = true end
			end
		end
	end
end

local function recordBags()
	local c = Chars.me()
	if not c then return end
	c.boundBags = c.boundBags or {}
	scanBags(BAGS_FIRST, BAGS_LAST, c.bags, c.boundBags)
	ns.Engine.changed("bags")
end

local function recordBank()
	local c = Chars.me()
	if not c or not bankOpen then return end
	c.boundBank = c.boundBank or {}
	scanBags(Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9, c.bank, c.boundBank)
	c.bankSeenAt = time()
	ns.Engine.changed("bags")
end

local function recordScan()
	local c = Chars.me()
	if not c then return end
	-- Skip another player's linked window: it is not ours.
	if C_TradeSkillUI.IsTradeSkillLinked() or C_TradeSkillUI.IsTradeSkillGuild() then return end
	local info = C_TradeSkillUI.GetBaseProfessionInfo()
	local sl = info and SKILL_LINES[info.professionName]
	local p = sl and c.professions[sl]
	if p then
		local first = not p.scannedAt
		p.scannedAt = time()
		if first then ns.Engine.changed("professions") end
	end
end

-- Where the current character's items are: bags slot list, for the mailbox helper.
function Chars.bagStacks(itemID)
	local out = {}
	for bag = BAGS_FIRST, BAGS_LAST do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID == itemID and not info.isBound and not info.isLocked then
				out[#out + 1] = { bag = bag, slot = slot, count = info.stackCount }
			end
		end
	end
	return out
end

function Chars.holdings(c)
	local h = {}
	for id, n in pairs(c.bags or {}) do h[id] = n end
	for id, n in pairs(c.bank or {}) do h[id] = (h[id] or 0) + n end
	return h
end

-- The characters that take part: same faction and ruleset as the current one (S6), then the
-- alts and secondary-profession settings (Group.lua). Read-only: the records may be copies.
function Chars.group()
	local me, myKey = Chars.me()
	if not me then return nil end
	local candidates = {}
	for key, c in pairs(ns.db.chars) do
		if key == myKey or (c.faction == me.faction and c.ruleset == me.ruleset) then
			candidates[key] = c
		end
	end
	return ns.Group.filter(candidates, myKey, ns.settings), myKey
end

-- The current character's Alchemy plan from AlchemyHerbs ({ from, to, need }), saved so alts'
-- verdicts can keep herbs for it. Cleared when the character has no Alchemy or no AlchemyHerbs.
local function recordHerbPlan()
	local c = Chars.me()
	if not c then return end
	c.herbPlan = ns.Deps.hasAlchemyHerbs() and ns.Deps.call("AlchemyHerbsAPI.GetPlan") or nil
	ns.Engine.changed("professions")
end

function Chars.displayName(key)
	local c = ns.db.chars[key]
	return c and c.name or key:match("^[^ -]+") or key
end

ns.part("chars", function()
	recordIdentity()
	recordProfessions()
	recordBags()
	recordHerbPlan()
	-- AlchemyHerbs calls back when its plan changes (skill-up, target, settings).
	if ns.Deps.hasAlchemyHerbs() then ns.Deps.call("AlchemyHerbsAPI.RegisterCallback", ns.name, recordHerbPlan) end
	ns.on("SKILL_LINES_CHANGED", recordProfessions)
	ns.on("PLAYER_LEVEL_UP", recordIdentity)
	ns.on("BAG_UPDATE_DELAYED", function()
		recordBags()
		recordBank()
	end)
	ns.on("TRADE_SKILL_SHOW", function()
		recordScan()
		-- SkillUp records the known recipes from the open window; recompute after it has.
		C_Timer.After(2, function() ns.Engine.changed("professions") end)
	end)
	ns.on("NEW_RECIPE_LEARNED", function() ns.Engine.changed("professions") end)
	ns.on("TRADE_SKILL_LIST_UPDATE", recordScan)
	ns.on("BANKFRAME_OPENED", function()
		bankOpen = true
		recordBank()
	end)
	ns.on("BANKFRAME_CLOSED", function() bankOpen = false end)
	ns.on("PLAYERBANKSLOTS_CHANGED", recordBank)
	ns.on("BANK_TABS_CHANGED", recordBank)
end)
