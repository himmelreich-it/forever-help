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

local MACROS = {
	{ kind = "health", name = "BestHeal", empty = "No healing potion" },
	{ kind = "mana", name = "BestMana", empty = "No mana potion" },
}
local QUESTION_MARK = 134400
local MAX_BODY = 255

local CONSUMABLE = (Enum and Enum.ItemClass and Enum.ItemClass.Consumable) or 0

-- Forever moved the item globals into C_Item; keep the old names as a fallback.
local ItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local ItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo

local function numSlots(bag)
	if C_Container and C_Container.GetContainerNumSlots then
		return C_Container.GetContainerNumSlots(bag) or 0
	end
	return GetContainerNumSlots(bag) or 0
end

local function itemAt(bag, slot)
	if C_Container and C_Container.GetContainerItemInfo then
		local info = C_Container.GetContainerItemInfo(bag, slot)
		return info and info.itemID
	end
	local _, _, _, _, _, _, link = GetContainerItemInfo(bag, slot)
	return link and tonumber(link:match("item:(%d+)"))
end

-- Tooltip lines of a bag item, as plain strings.
local scanner
local function tooltipLines(bag, slot)
	local out = {}
	if C_TooltipInfo and C_TooltipInfo.GetBagItem then
		local data = C_TooltipInfo.GetBagItem(bag, slot)
		for _, line in ipairs(data and data.lines or {}) do
			if type(line.leftText) == "string" then out[#out + 1] = line.leftText end
		end
		return out
	end
	if not scanner then
		scanner = CreateFrame("GameTooltip", "BestPotionScanner", nil, "GameTooltipTemplate")
		scanner:SetOwner(WorldFrame, "ANCHOR_NONE")
	end
	scanner:ClearLines()
	scanner:SetBagItem(bag, slot)
	for i = 1, scanner:NumLines() do
		local fs = _G["BestPotionScannerTextLeft" .. i]
		local text = fs and fs:GetText()
		if text then out[#out + 1] = text end
	end
	return out
end

-- { health = amount, mana = amount } for a potion, or false. Cached by item.
local cache = {}
local function restores(itemID, bag, slot)
	if cache[itemID] ~= nil then return cache[itemID] end
	local _, _, _, _, _, classID = ItemInfoInstant(itemID)
	if classID ~= CONSUMABLE then
		cache[itemID] = false
		return false
	end
	local found
	for _, text in ipairs(tooltipLines(bag, slot)) do
		local line = text:lower()
		if line:find("^use:") and line:find("restores") and not line:find(" over ") and not line:find("seated") then
			local lo, hi, what = line:match("restores (%d+) to (%d+) (.-)%.")
			if not lo then
				lo, what = line:match("restores (%d+) (.-)%.")
				hi = lo
			end
			if lo then
				local amount = (tonumber(lo) + tonumber(hi)) / 2
				found = found or {}
				if what:find("health") then found.health = amount end
				if what:find("mana") then found.mana = amount end
			end
		end
	end
	-- Item data not loaded yet: try again on the next bag update.
	if not found and #tooltipLines(bag, slot) == 0 then return false end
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
				local minLevel = select(5, ItemInfo(id)) or 0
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
			local name = best and (ItemInfo(best.id) or ("item " .. best.id)) or "none"
			print(("Best Potion: %s -> %s%s"):format(m.name, name, best and (" (" .. best.amount .. ")") or ""))
		end
	end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_LEVEL_UP")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" and not dirty then return end
	update(false)
end)

SLASH_BESTPOTION1 = "/bestpotion"
SlashCmdList.BESTPOTION = function()
	wipe(cache)
	if InCombatLockdown() then
		print("Best Potion: in combat, will update when it ends.")
		dirty = true
		return
	end
	update(true)
end
