-- AlchemyHerbs: which herbs you still need to gather to take Alchemy from your current skill to
-- a target you set, after what is in your bags and bank. Left-click the minimap button shows or
-- hides a small see-through list, right-click opens the settings (target skill).
--
-- Forever notes behind the choices here:
--   * The bank is only readable while it is open, so it is counted then and saved per character
--     (tabs are bag IDs 6-14, Enum.BagIndex.CharacterBankTab_1..9). Bags are read live.
--   * GetProfessionInfo's skill-line IDs differ from the classic ones in Forever, so Alchemy and
--     Herbalism are found by name. enUS/enGB client names only.
--   * Recipe colours use effective skill (base + racial bonus); the target is base skill.

local ADDON, ns = ...

ns.title = "Alchemy Herbs"

local BAGS_FIRST, BAGS_LAST = 0, 5 -- backpack, four bags, reagent bag

local defaults = {
	minimap = { angle = 200, hide = false },
	safe = false, -- plan for 9 in 10 players instead of the average
	herbsOnly = true, -- Draught of Detect Demon to 300 instead of Major Discolored (Murloc Eyes)
	shown = true, -- the list is on (tracker section, or the panel without ForeverCore)
	dockQuestie = true, -- the panel hangs under Questie's quest tracker when that is shown
}
local charDefaults = {
	target = 150,
}

local function fill(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			fill(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

function ns.print(...)
	print("|cff66ccffAlchemy Herbs|r:", ...)
end

-- Events: several handlers per event, each in pcall so one failure doesn't stop the others.
local frame = CreateFrame("Frame")
local handlers = {}
function ns.on(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		local ok, err = pcall(fn, ...)
		if not ok then ns.print("error in " .. event .. ": " .. tostring(err)) end
	end
end)

local parts = {}
function ns.part(name, start)
	parts[#parts + 1] = { name = name, start = start }
end

-- What the character has and knows ------------------------------------------------------

local bags = {}

local function scan(first, last, into)
	wipe(into)
	for bag = first, last do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID then
				into[info.itemID] = (into[info.itemID] or 0) + info.stackCount
			end
		end
	end
end

-- Saves the bank while it is open. Its slots can read as empty tabs before the client has them:
-- no slots although tabs are bought means "not ready", so the last count stays.
local bankOpen = false
local function saveBank()
	if not bankOpen then return end
	local count, slots = {}, 0
	for bag = Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9 do
		slots = slots + C_Container.GetContainerNumSlots(bag)
	end
	if slots == 0 and C_Bank.FetchNumPurchasedBankTabs(Enum.BankType.Character) > 0 then return end
	scan(Enum.BagIndex.CharacterBankTab_1, Enum.BagIndex.CharacterBankTab_9, count)
	ns.char.bank = count
end

-- Nil when the bank is counted, else a reason to show.
function ns.bankStatus()
	if not ns.char.bank then return "open your bank once on this character, then it is counted." end
end

-- Live bags plus the bank as last seen.
function ns.holdings()
	local have = {}
	for id, n in pairs(bags) do have[id] = n end
	for id, n in pairs(ns.char.bank or {}) do have[id] = (have[id] or 0) + n end
	return have
end

-- { rank, maxRank, bonus } for a profession by its English name, or nil if not learned.
function ns.profession(wanted)
	for _, index in pairs({ GetProfessions() }) do
		local name, _, rank, maxRank, _, _, _, modifier = GetProfessionInfo(index)
		if name == wanted then return { rank = rank, maxRank = maxRank, bonus = modifier or 0 } end
	end
end

-- The plan alone (no bags or bank): plan, alchemy, or nil and a reason.
local function planNow()
	local alchemy = ns.profession("Alchemy")
	if not alchemy then return nil, "This character has not learned Alchemy." end
	local route = ns.Route
	local plan, err = ns.Logic.plan(route, {
		rank = alchemy.rank, bonus = alchemy.bonus, target = ns.char.target,
		safe = ns.db.safe, steps = route.steps(ns.db.herbsOnly),
	})
	if not plan then return nil, err end
	return plan, alchemy
end

-- The plan for the current state: { alchemy, herbalism, plan, rows, training } or nil, reason.
function ns.compute()
	local plan, alchemy = planNow()
	if not plan then return nil, alchemy end
	local herb = ns.profession("Herbalism")
	local route = ns.Route
	return {
		alchemy = alchemy,
		herbalism = herb and herb.rank or 0,
		plan = plan,
		rows = ns.Logic.rows(route, plan, ns.holdings()),
		training = ns.Logic.training(route, alchemy.maxRank, plan.to),
	}
end

-- Public API ----------------------------------------------------------------------------
-- AlchemyHerbsAPI (version 1), for BagWise: what the current character's route to its target
-- still uses, so those items are kept instead of sold.
--   GetPlan() -> { from, to, need = { [itemID] = count } }, or nil and a reason.
--     need is the whole route from the current skill, before bags and bank.
--   RegisterCallback(owner, fn): fn() runs when the plan changes (skill, target, settings);
--     not on bag changes. One callback per owner.
local callbacks = {}
local lastPlan

local function planKey()
	local plan, why = planNow()
	if not plan then return "none:" .. tostring(why) end
	local fields = { plan.from, plan.to }
	for _, id in ipairs(plan.order) do fields[#fields + 1] = id .. "=" .. plan.need[id] end
	return table.concat(fields, ",")
end

AlchemyHerbsAPI = {
	version = 1,
	GetPlan = function()
		local plan, why = planNow()
		if not plan then return nil, why end
		local need = {}
		for id, n in pairs(plan.need) do need[id] = n end
		return { from = plan.from, to = plan.to, need = need }
	end,
	RegisterCallback = function(owner, fn)
		callbacks[owner] = fn
	end,
}

local function notifyPlan()
	if not ns.char then return end
	local key = planKey()
	if key == lastPlan then return end
	lastPlan = key
	for owner, fn in pairs(callbacks) do
		local ok, err = pcall(fn)
		if not ok then ns.print("callback " .. tostring(owner) .. " failed: " .. tostring(err)) end
	end
end

function ns.changed()
	ns.Tracker.refresh()
	ns.Window.refresh()
	notifyPlan()
end

-- Shows the list where it lives: the tracker section when ForeverCore gave us one, else the
-- floating panel once we stopped waiting for ForeverCore.
function ns.applyShown()
	ns.Tracker.refresh()
	ns.Window.setShown(ns.db.shown and not ns.Tracker.active() and ns.Tracker.gaveUp == true)
end

function ns.toggle()
	ns.db.shown = not ns.db.shown
	ns.applyShown()
end

-- For the in-game check of how bank counts behave in Forever. If crafting may take reagents from
-- the closed bank, our saved count goes stale after crafting until the bank is opened again.
local function check()
	ns.print("crafting from bank allowed: " .. tostring(ReagentsFromBankAllowed()))
	ns.print("bank: " .. (ns.bankStatus() or "counted"))
	for id, item in pairs(ns.Route.ITEMS) do
		local bag, bank = bags[id] or 0, ns.char.bank and ns.char.bank[id] or 0
		if bag + bank > 0 then
			ns.print(("%s: bags %d, bank %d, GetItemCount %d, with bank %d"):format(item.name, bag, bank,
				C_Item.GetItemCount(id), C_Item.GetItemCount(id, true)))
		end
	end
end

function ns.setTarget(n)
	n = math.floor(tonumber(n) or 0)
	if n < 1 or n > ns.Route.MAX then return false end
	ns.char.target = n
	ns.changed()
	return true
end

-- Start ------------------------------------------------------------------------------------

ns.on("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	AlchemyHerbsDB = AlchemyHerbsDB or {}
	fill(AlchemyHerbsDB, defaults)
	ns.db = AlchemyHerbsDB
	AlchemyHerbsCharDB = AlchemyHerbsCharDB or {}
	fill(AlchemyHerbsCharDB, charDefaults)
	ns.char = AlchemyHerbsCharDB
end)

ns.on("PLAYER_LOGIN", function()
	scan(BAGS_FIRST, BAGS_LAST, bags)
	for _, p in ipairs(parts) do
		local ok, err = pcall(p.start)
		if not ok then ns.print("could not start " .. p.name .. ": " .. tostring(err)) end
	end
	ns.on("BAG_UPDATE_DELAYED", function()
		scan(BAGS_FIRST, BAGS_LAST, bags)
		saveBank()
		ns.changed()
	end)
	local function bankChanged()
		saveBank()
		ns.changed()
	end
	ns.on("BANKFRAME_OPENED", function()
		bankOpen = true
		bankChanged()
	end)
	ns.on("PLAYERBANKSLOTS_CHANGED", bankChanged)
	ns.on("BANKFRAME_CLOSED", function() bankOpen = false end)
	ns.on("SKILL_LINES_CHANGED", ns.changed)
end)

SLASH_ALCHEMYHERBS1 = "/herbs"
SlashCmdList.ALCHEMYHERBS = function(msg)
	local command, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	command = command:lower()
	if command == "" then
		ns.toggle()
	elseif command == "options" or command == "settings" then
		ns.Settings.open()
	elseif command == "target" then
		if ns.setTarget(rest) then
			ns.print("target Alchemy skill: " .. ns.char.target)
		else
			ns.print("give a skill from 1 to " .. ns.Route.MAX .. ", e.g. /herbs target 150")
		end
	elseif command == "check" then
		check()
	elseif command == "minimap" then
		ns.db.minimap.hide = not ns.db.minimap.hide
		ns.UpdateMinimapButton()
	else
		ns.print("/herbs opens the list, /herbs target 150 sets the target, /herbs options, /herbs minimap, /herbs check")
	end
end
