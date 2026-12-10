-- The only file that talks to C_EquipmentSet: reading, saving, wearing and deleting sets.
--
-- Saving: which slots a set leaves alone is client-wide state (IgnoreSlotForSave) that
-- CreateEquipmentSet and SaveEquipmentSet read, so it is set right before and cleared right after,
-- as Blizzard's own window does. A save always stores the gear worn now.

local _, ns = ...

local Sets = {}
ns.Sets = Sets

local Logic = ns.Logic

function Sets.get(id)
	local name, icon, setID, equipped, numItems, numEquipped, _, lost = C_EquipmentSet.GetEquipmentSetInfo(id)
	if not name then return nil end
	return {
		id = setID, name = name, icon = icon, equipped = equipped,
		numItems = numItems or 0, numEquipped = numEquipped or 0, lost = lost or 0,
	}
end

function Sets.list()
	local out = {}
	for _, id in ipairs(C_EquipmentSet.GetEquipmentSetIDs()) do
		out[#out + 1] = Sets.get(id)
	end
	return out
end

function Sets.names()
	local out = {}
	for _, set in ipairs(Sets.list()) do out[#out + 1] = set.name end
	return out
end

function Sets.find(name)
	for _, set in ipairs(Sets.list()) do
		if set.name:lower() == name:lower() then return set end
	end
	return nil
end

-- Icons of the items worn now, by slot id.
function Sets.wornIcons()
	local out = {}
	for _, slot in ipairs(Logic.SLOTS) do
		out[slot.id] = GetInventoryItemTexture("player", slot.id)
	end
	return out
end

function Sets.ignoredSlots(id)
	local out = {}
	for slot, ignored in pairs(C_EquipmentSet.GetIgnoredSlots(id) or {}) do
		if ignored then out[slot] = true end
	end
	return out
end

local function withIgnored(ignored, save)
	C_EquipmentSet.ClearIgnoredSlotsForSave()
	for _, slot in ipairs(Logic.SLOTS) do
		if ignored[slot.id] then C_EquipmentSet.IgnoreSlotForSave(slot.id) end
	end
	local ok, err = pcall(save)
	C_EquipmentSet.ClearIgnoredSlotsForSave()
	if not ok then ns.print("could not save the set: " .. tostring(err)) end
	return ok
end

function Sets.create(name, ignored)
	local icon = Logic.pickIcon(Sets.wornIcons())
	return withIgnored(ignored, function() C_EquipmentSet.CreateEquipmentSet(name, icon) end)
end

function Sets.save(id, ignored)
	return withIgnored(ignored, function() C_EquipmentSet.SaveEquipmentSet(id) end)
end

-- icon nil keeps the current one.
function Sets.modify(id, name, icon)
	C_EquipmentSet.ModifyEquipmentSet(id, name, icon)
end

function Sets.delete(id)
	C_EquipmentSet.DeleteEquipmentSet(id)
end

-- Returns true when the swap started, else false and why not.
function Sets.wear(id)
	local casting = UnitCastingInfo("player")
	if C_EquipmentSet.EquipmentSetContainsLockedItems(id) or (not issecretvalue(casting) and casting) then
		return false, "Busy: try again in a moment."
	end
	if not C_EquipmentSet.UseEquipmentSet(id) then
		return false, InCombatLockdown() and "Only weapons can change in combat." or "Could not change gear."
	end
	return true
end
