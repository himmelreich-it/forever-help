-- Pure logic, no game API: slots, set names, and the text shown for a set.
-- Offline tests: tests/logic_test.lua.

local _, ns = ...

local Logic = {}
ns.Logic = Logic

-- Blizzard's limit (MAX_EQUIPMENT_SETS_PER_PLAYER in Blizzard_FrameXMLBase/Constants.lua).
Logic.MAX_SETS = 10
-- Same as the name box in Blizzard's own set window (IconSelectorEditBox, letters="16").
Logic.MAX_NAME = 16

-- Slot ids are the INVSLOT numbers; key is the name C_PaperDollInfo.GetInventorySlotInfo takes.
-- Ammo (0) isn't part of an equipment set.
Logic.SLOTS = {
	{ id = 1, key = "HeadSlot", label = "Head" },
	{ id = 2, key = "NeckSlot", label = "Neck" },
	{ id = 3, key = "ShoulderSlot", label = "Shoulders" },
	{ id = 15, key = "BackSlot", label = "Back" },
	{ id = 5, key = "ChestSlot", label = "Chest" },
	{ id = 9, key = "WristSlot", label = "Wrists" },
	{ id = 10, key = "HandsSlot", label = "Hands" },
	{ id = 6, key = "WaistSlot", label = "Waist" },
	{ id = 7, key = "LegsSlot", label = "Legs" },
	{ id = 8, key = "FeetSlot", label = "Feet" },
	{ id = 11, key = "Finger0Slot", label = "Ring 1" },
	{ id = 12, key = "Finger1Slot", label = "Ring 2" },
	{ id = 13, key = "Trinket0Slot", label = "Trinket 1" },
	{ id = 14, key = "Trinket1Slot", label = "Trinket 2" },
	{ id = 16, key = "MainHandSlot", label = "Main hand" },
	{ id = 17, key = "SecondaryHandSlot", label = "Off hand" },
	{ id = 18, key = "RangedSlot", label = "Ranged" },
	{ id = 4, key = "ShirtSlot", label = "Shirt" },
	{ id = 19, key = "TabardSlot", label = "Tabard" },
}

-- Ready-made names, so a set can be made without a keyboard.
Logic.NAMES = { "Tank", "Healing", "Damage", "PvP", "Solo", "Dungeon", "Raid", "Fishing", "Town", "Spare" }

local function taken(name, existing)
	for _, other in ipairs(existing) do
		if other:lower() == name:lower() then return true end
	end
	return false
end

-- Up to n ready-made names that no set uses yet.
function Logic.suggestNames(existing, n)
	local out = {}
	for _, name in ipairs(Logic.NAMES) do
		if #out < n and not taken(name, existing) then out[#out + 1] = name end
	end
	return out
end

-- Returns the trimmed name, or nil and what is wrong with it. own is the set's current name
-- when renaming, so a set may keep its name or change only its capitals.
function Logic.checkName(name, existing, own)
	name = (name or ""):match("^%s*(.-)%s*$")
	if name == "" then return nil, "Type a name first." end
	if #name > Logic.MAX_NAME then return nil, "That name is too long." end
	if own and name:lower() == own:lower() then return name end
	if taken(name, existing) then return nil, "You already have a set called " .. name .. "." end
	return name
end

-- Which slots a new set leaves alone. worn maps slot id to anything truthy when an item is
-- there. Empty slots are left alone because saving one makes the set take that item off.
function Logic.defaultIgnored(worn)
	local ignored = {}
	for _, slot in ipairs(Logic.SLOTS) do
		if slot.id == 4 or slot.id == 19 or not worn[slot.id] then ignored[slot.id] = true end
	end
	return ignored
end

function Logic.countSaved(ignored)
	local n = 0
	for _, slot in ipairs(Logic.SLOTS) do
		if not ignored[slot.id] then n = n + 1 end
	end
	return n
end

-- A set's icon: the weapon, else the chest, else the first item worn.
function Logic.pickIcon(textures)
	if textures[16] then return textures[16] end
	if textures[5] then return textures[5] end
	for _, slot in ipairs(Logic.SLOTS) do
		if textures[slot.id] then return textures[slot.id] end
	end
	return nil
end

-- Short state of a set: text and kind ("worn", "missing" or "ready").
function Logic.describe(set)
	if set.equipped then return "Wearing", "worn" end
	if set.lost > 0 then return set.lost .. " missing", "missing" end
	return set.numEquipped .. " of " .. set.numItems .. " worn", "ready"
end
