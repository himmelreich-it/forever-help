-- Small verdict icon on item slots (design 6.1): Level (green arrow), Craft (hammer), Sell (coin).
--
-- Bagnon: a post-hook on Bagnon.Item.Update covers its bags, bank and offline characters.
-- Blizzard bags and bank (what BagPad builds on): post-hooks on the container frames'
-- UpdateItems and on BankPanel's slot refresh. BagPad replaces the bank with a window of its own,
-- hooked separately below.
-- Taint rules from BagPad's notes: post-hooks only, no fields written onto Blizzard frames (our
-- state lives in weak tables keyed by button), and textures only, no frames created in bag frames.

local _, ns = ...

local Icons = {}
ns.Icons = Icons

local SIZE = 14
local overlay = setmetatable({}, { __mode = "k" }) -- button -> texture
local itemOf = setmetatable({}, { __mode = "k" }) -- button -> function returning its item ID

local function setIcon(tex, icon)
	if icon == "level" then
		tex:SetAtlas("bags-greenarrow")
	else
		tex:SetTexture(icon == "craft" and "Interface\\Icons\\Trade_BlackSmithing" or "Interface\\Icons\\INV_Misc_Coin_01")
		-- An earlier SetAtlas leaves its coordinates; reset them (and trim the icon border).
		tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
end

local function apply(button, itemID)
	local v = ns.settings.icons and itemID and ns.Engine.verdict(itemID)
	local icon = v and v.icon
	local tex = overlay[button]
	if not icon then
		if tex then tex:Hide() end
		return
	end
	if not tex then
		tex = button:CreateTexture(nil, "OVERLAY", nil, 7)
		tex:SetSize(SIZE, SIZE)
		tex:SetPoint("BOTTOMLEFT", 1, 1)
		overlay[button] = tex
	end
	setIcon(tex, icon)
	tex:Show()
end

local function track(button, getter)
	itemOf[button] = getter
	local ok, err = pcall(apply, button, getter(button))
	if not ok then ns.Deps.fail("icon", err) end
end

-- Bagnon --------------------------------------------------------------------------------

local function bagnonItem(button)
	return button.info and button.info.itemID
end

local function hookBagnon()
	local Item = ns.Deps.get("Bagnon.Item")
	if type(Item) ~= "table" or type(Item.Update) ~= "function" then return false end
	hooksecurefunc(Item, "Update", function(button) track(button, bagnonItem) end)
	return true
end

-- Blizzard bags and bank ----------------------------------------------------------------

local function containerItem(button)
	local info = C_Container.GetContainerItemInfo(button:GetBagID(), button:GetID())
	return info and info.itemID
end

local function bankItem(button)
	local info = C_Container.GetContainerItemInfo(button:GetBankTabID(), button:GetContainerSlotID())
	return info and info.itemID
end

local function refreshContainer(frame)
	for _, button in frame:EnumerateValidItems() do
		track(button, containerItem)
	end
end

local function refreshBank()
	for button in BankPanel:EnumerateValidItems() do
		track(button, bankItem)
		ns.Tooltip.watchBankButton(button)
	end
end

local function hookBlizzard()
	-- Combined bags and every separate bag frame, whichever the player's setting uses.
	local frames = { ContainerFrameCombinedBags }
	for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do frames[#frames + 1] = frame end
	for _, frame in ipairs(frames) do
		if frame.UpdateItems then hooksecurefunc(frame, "UpdateItems", refreshContainer) end
	end
	if BankPanel then
		hooksecurefunc(BankPanel, "GenerateItemSlotsForSelectedTab", refreshBank)
		hooksecurefunc(BankPanel, "RefreshAllItemsForSelectedTab", refreshBank)
	end
end

-- BagPad's bank window ------------------------------------------------------------------
-- BagPad hides Blizzard's bank and draws its own (BagPadBankWindow): slots are plain frames with
-- .element = { kind = "slot", bag, slot }, refreshed by BankWindow:Render. Post-hooks on that
-- addon table only; BagPad is an addon, so no taint concern.

local function bagpadSlotItem(slot)
	local e = slot.element
	if type(e) ~= "table" or e.kind ~= "slot" then return nil end
	local info = C_Container.GetContainerItemInfo(e.bag, e.slot)
	return info and info.itemID
end

local function hookBagPadBank()
	local win = ns.Deps.get("BagPad.BankWindow")
	if type(win) ~= "table" or type(win.Render) ~= "function" or type(win.UpdateFocus) ~= "function"
		or type(win.SelectElement) ~= "function" or type(win.HasFocus) ~= "function"
		or type(win.Hovered) ~= "function" then
		ns.Deps.note("bagpad bank", "BagPad.BankWindow not found: no icons or box on BagPad's bank window")
		return
	end
	hooksecurefunc(win, "Render", function(self)
		local ok, err = pcall(function()
			for _, slot in ipairs(self.slots or {}) do
				if type(slot.element) == "table" then track(slot, bagpadSlotItem) end
			end
		end)
		if not ok then ns.Deps.fail("BagPad bank icons", err) end
	end)
	ns.Tooltip.watchBagPadBank(win)
end

-- Redraw every button we've seen when verdicts change.
function Icons.refresh()
	for button, getter in pairs(itemOf) do
		if button:IsVisible() then
			local ok, err = pcall(apply, button, getter(button))
			if not ok then ns.Deps.fail("icon", err) end
		end
	end
end

ns.part("icons", function()
	if not hookBagnon() then
		hookBlizzard()
		if ns.Deps.bagAddon() == "BagPad" then hookBagPadBank() end
	end
	ns.Engine.onUpdate(Icons.refresh)
end)
