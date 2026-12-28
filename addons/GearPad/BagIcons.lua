-- A small armour icon in the top right corner of every bag and bank item that belongs to one of
-- your equipment sets, so you don't sell or destroy it. The game is asked per slot, so of two
-- copies of an item only the one saved in the set is marked.
--
-- Drawn as BagWise draws its icons (that one is bottom left; the game's junk coin and upgrade
-- arrow are top left): post-hooks only, textures only, no fields written onto Blizzard's frames.
-- BagPad restyles Blizzard's own bag slots, so those hooks cover it; its bank is a window of its own.

local _, ns = ...

local Bags = {}
ns.BagIcons = Bags

local SIZE = 16
local ICON = "Interface\\Icons\\INV_Chest_Plate06" -- GearPad's own
local marks = setmetatable({}, { __mode = "k" }) -- button -> { edge, icon }
local slotOf = setmetatable({}, { __mode = "k" }) -- button -> function returning its bag and slot

local function make(button)
	local edge = button:CreateTexture(nil, "OVERLAY", nil, 6)
	edge:SetSize(SIZE, SIZE)
	edge:SetPoint("TOPRIGHT", -1, -1)
	edge:SetColorTexture(1, 0.82, 0, 1)
	local icon = button:CreateTexture(nil, "OVERLAY", nil, 7)
	icon:SetPoint("TOPLEFT", edge, "TOPLEFT", 1, -1)
	icon:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", -1, 1)
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	return { edge, icon }
end

local function inSet(bag, slot)
	return bag and slot and C_Container.GetContainerItemEquipmentSetInfo(bag, slot) or false
end

local function draw(button)
	local show = ns.db.bagIcons and inSet(slotOf[button](button))
	if not show and not marks[button] then return end
	marks[button] = marks[button] or make(button)
	for _, texture in ipairs(marks[button]) do texture:SetShown(show) end
end

local function track(button, getter)
	slotOf[button] = getter
	draw(button)
end

local function bagSlot(button) return button:GetBagID(), button:GetID() end
local function bankSlot(button) return button:GetBankTabID(), button:GetContainerSlotID() end
local function bagPadSlot(slot)
	local e = slot.element
	if type(e) == "table" and e.kind == "slot" then return e.bag, e.slot end
end

-- After a set is made, saved over or deleted
function Bags.refresh()
	for button in pairs(slotOf) do
		if button:IsVisible() then draw(button) end
	end
end

-- For /gp status: how many items in your bags the game says are in a set
function Bags.count()
	local n = 0
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			if inSet(bag, slot) then n = n + 1 end
		end
	end
	return n
end

ns.part("bag icons", function()
	local function bags(frame)
		for _, button in frame:EnumerateValidItems() do track(button, bagSlot) end
	end
	hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", bags)
	for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do hooksecurefunc(frame, "UpdateItems", bags) end

	local function bank()
		for button in BankPanel:EnumerateValidItems() do track(button, bankSlot) end
	end
	hooksecurefunc(BankPanel, "GenerateItemSlotsForSelectedTab", bank)
	hooksecurefunc(BankPanel, "RefreshAllItemsForSelectedTab", bank)

	local window = type(BagPad) == "table" and BagPad.BankWindow
	if type(window) == "table" and window.Render then
		hooksecurefunc(window, "Render", function(self)
			for _, slot in ipairs(self.slots or {}) do track(slot, bagPadSlot) end
		end)
	end
	ns.on("EQUIPMENT_SETS_CHANGED", Bags.refresh)
	ns.on("EQUIPMENT_SWAP_FINISHED", Bags.refresh)
end)
