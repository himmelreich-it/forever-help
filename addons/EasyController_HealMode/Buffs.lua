-- Your blessing and your Oath of Light on each party tile, as icons with a swirl
-- for the time left.
--
-- Which buffs somebody has is hidden from addons in a fight, so nothing is read
-- here: each tile gets one of the game's own aura containers, which finds the
-- buff by its spell ID, only yours, and draws it (Blizzard_AuraContainer).
-- They are set up once, at login: the game refuses changes to the icons while
-- buffs are hidden.
local _, ns = ...

local Buffs = {}
ns.Buffs = Buffs

local SIZE = 16
local OATH, BLESSING = 35, 54 -- how far from the tile's left edge
local boxes = {}

local function newFrame(kind, parent, template)
	-- (a parent given to CreateFrame wakes the gamepad's navigation)
	local f = CreateFrame(kind, nil, nil, template)
	f:SetParent(parent)
	return f
end

local function place(region, tile, x)
	region:SetSize(SIZE, SIZE)
	region:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", x, 2)
end

local function trim(texture) texture:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

-- One icon the game fills, in a slot of box
local function addSlot(box, key, ids, x)
	box:AddAuraSlot(key, "HELPFUL|PLAYER", {
		candidateFilters = { includeSpellIDs = ids },
		-- (two of yours at once: the one that ends first)
		sortMethod = AuraContainerSortMethod.Expiration,
		initializeFrame = function(button)
			place(button, box, x)
			button:EnableMouse(false)
			local icon = button:CreateTexture(nil, "ARTWORK")
			icon:SetAllPoints()
			trim(icon)
			button:SetIcon(icon)
			-- (born inside the button: the game refuses to move a frame into one.
			-- The navigation only looks for a panel above it, and there is none)
			local swirl = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
			swirl:SetAllPoints()
			swirl:SetReverse(true)
			swirl:SetDrawEdge(false)
			swirl:SetDrawBling(false)
			swirl:SetHideCountdownNumbers(true)
			button:SetDurationCooldown(swirl)
		end,
	})
end

-- The icons of unit on its tile
function Buffs.Attach(tile, unit)
	-- Practice's party has no real buffs: plain icons for it
	tile.oath, tile.blessing = tile:CreateTexture(nil, "OVERLAY"), tile:CreateTexture(nil, "OVERLAY")
	place(tile.oath, tile, OATH)
	place(tile.blessing, tile, BLESSING)
	trim(tile.oath)
	trim(tile.blessing)
	Buffs.Pretend(tile, nil)

	local _, class = UnitClass("player")
	if class ~= "PALADIN" then return end
	local ok, err = pcall(function()
		local box = newFrame("AuraContainer", tile, "CustomAuraContainerTemplate")
		box:SetAllPoints(tile)
		box:SetFrameLevel(tile:GetFrameLevel() + 1)
		box:EnableMouse(false)
		box:SetEditModePreviewEnabled(false)
		addSlot(box, "oath", ns.OATH, OATH)
		addSlot(box, "blessing", ns.BLESSINGS, BLESSING)
		box:SetUnit(unit)
		boxes[#boxes + 1] = box
	end)
	-- (the display works without them)
	if not ok then ns.Log("buff icons", unit, err) end
end

-- What a practice member has: { oath, blessing }, each an icon or nil
function Buffs.Pretend(tile, member)
	for _, key in ipairs({ "oath", "blessing" }) do
		local icon = member and member[key]
		tile[key]:SetTexture(icon)
		tile[key]:SetShown(icon ~= nil)
	end
end

-- on: the real ones shown; read again, somebody else may be in that place now
function Buffs.Refresh(on)
	for _, box in ipairs(boxes) do
		box:SetShown(on)
		if on then box:UpdateAllAuras() end
	end
end
