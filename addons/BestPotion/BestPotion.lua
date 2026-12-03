-- Best Potion: keeps two per-character macros, BestHeal and BestMana, pointed
-- at the strongest healing / mana potion in your bags. Drag them onto any
-- action bar (the gamepad bar too).
--
-- How it picks: every consumable whose tooltip says "Use: Restores X to Y
-- health" (or mana) counts, so Forever's own potions work without a list.
-- Restore-over-time items (food, drink) and items above your level are left
-- out. Strongest (average of X and Y) first.
--
-- Macros can't be edited in combat, so the macro is rewritten out of combat.
-- To cover running out mid-fight, it lists every potion of that kind,
-- strongest first: /use skips ones you no longer carry, and the shared
-- potion cooldown stops a second one from firing on the same press.

local _, ns = ...

local MACROS = {
	{ kind = "health", name = "BestHeal", empty = "No healing potion" },
	{ kind = "mana", name = "BestMana", empty = "No mana potion" },
}
local QUESTION_MARK = 134400
local MAX_BODY = 255

local CONSUMABLE = Enum.ItemClass.Consumable

local function numSlots(bag)
	return C_Container.GetContainerNumSlots(bag) or 0
end

local function itemAt(bag, slot)
	local info = C_Container.GetContainerItemInfo(bag, slot)
	return info and info.itemID
end

-- Tooltip lines of a bag item, as plain strings.
local function tooltipLines(bag, slot)
	local out = {}
	local data = C_TooltipInfo.GetBagItem(bag, slot)
	for _, line in ipairs(data and data.lines or {}) do
		if type(line.leftText) == "string" then out[#out + 1] = line.leftText end
	end
	return out
end

-- { health = amount, mana = amount } for a potion, or false. Cached by item.
-- At login item and spell data (the tooltip's "Use:" line, required level)
-- is often not loaded yet; such items are requested, left out of the cache,
-- and picked up again when GET_ITEM_INFO_RECEIVED / SPELL_DATA_LOAD_RESULT
-- arrives. Items whose data fails to load are listed in `failed`.
local cache = {}
local waiting = false -- some item's data was requested and hasn't arrived
local failed = {} -- itemID -> true when the client couldn't load it
local function restores(itemID, bag, slot)
	if cache[itemID] ~= nil then return cache[itemID] end
	if failed[itemID] then return false end
	if not C_Item.IsItemDataCachedByID(itemID) then
		C_Item.RequestLoadItemDataByID(itemID)
		waiting = true
		return false
	end
	local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
	if classID ~= CONSUMABLE then
		cache[itemID] = false
		return false
	end
	local lines = tooltipLines(bag, slot)
	local found = ns.ParseRestores(lines)
	if not found then
		local _, spellID = C_Item.GetItemSpell(itemID)
		if #lines == 0 then
			C_Item.RequestLoadItemDataByID(itemID)
			waiting = true
			return false
		elseif spellID and not C_Spell.IsSpellDataCached(spellID) then
			C_Spell.RequestLoadSpellData(spellID)
			waiting = true
			return false
		end
	end
	cache[itemID] = found or false
	return cache[itemID]
end

-- Every usable potion of a kind in your bags, strongest first.
local function ranked(kind)
	local seen, list = {}, {}
	local level = UnitLevel("player")
	for bag = 0, 4 do
		for slot = 1, numSlots(bag) do
			local id = itemAt(bag, slot)
			if id and not seen[id] then
				seen[id] = true
				local r = restores(id, bag, slot)
				local minLevel = select(5, C_Item.GetItemInfo(id)) or 0
				if r and r[kind] and minLevel <= level then
					list[#list + 1] = { id = id, amount = r[kind] }
				end
			end
		end
	end
	table.sort(list, function(a, b)
		if a.amount ~= b.amount then return a.amount > b.amount end
		return a.id < b.id
	end)
	return list
end

local function body(m)
	local list = ranked(m.kind)
	if #list == 0 then
		return "/run UIErrorsFrame:AddMessage(\"" .. m.empty .. "\",1,.2,.2)", nil
	end
	local text = "#showtooltip"
	local tail = "\n/run UIErrorsFrame:Clear()"
	for _, p in ipairs(list) do
		local line = "\n/use item:" .. p.id
		if #text + #line + #tail > MAX_BODY then break end
		text = text .. line
	end
	return text .. tail, list[1]
end

local dirty = true
local function update(verbose)
	if InCombatLockdown() then
		dirty = true
		return
	end
	dirty = false
	waiting = false
	for _, m in ipairs(MACROS) do
		local text, best = body(m)
		local index = GetMacroIndexByName(m.name)
		if index == 0 then
			local _, perChar = GetNumMacros()
			if perChar < (MAX_CHARACTER_MACROS or 18) then
				CreateMacro(m.name, QUESTION_MARK, text, true)
			elseif verbose then
				print("Best Potion: no free character macro slot for " .. m.name)
			end
		elseif GetMacroBody(index) ~= text then
			EditMacro(index, m.name, QUESTION_MARK, text)
		end
		if verbose then
			local name = best and (C_Item.GetItemInfo(best.id) or ("item " .. best.id)) or "none"
			print(("Best Potion: %s -> %s%s"):format(m.name, name, best and (" (" .. best.amount .. ")") or ""))
		end
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
ev:RegisterEvent("SPELL_DATA_LOAD_RESULT")

-- Events come in bursts (login, looting, item data arriving one by one), so
-- the first one schedules an update a second later and the rest of the burst
-- rides along. The delay also lets the macro list load after login before we
-- look for our macros.
local pending = false
local function schedule()
	if pending then return end
	pending = true
	C_Timer.After(1, function()
		pending = false
		update(false)
	end)
end

ev:SetScript("OnEvent", function(_, event, id, success)
	if event == "PLAYER_REGEN_ENABLED" and not dirty then return end
	if event == "GET_ITEM_INFO_RECEIVED" or event == "SPELL_DATA_LOAD_RESULT" then
		if not waiting then return end
		if success == false then
			if event == "GET_ITEM_INFO_RECEIVED" then failed[id] = true end
			return -- a failed spell load is retried on the next bag update
		end
	end
	schedule()
end)

SLASH_BESTPOTION1 = "/bestpotion"
SlashCmdList.BESTPOTION = function()
	wipe(cache)
	wipe(failed)
	if InCombatLockdown() then
		print("Best Potion: in combat, will update when it ends.")
		dirty = true
		return
	end
	update(true)
end
