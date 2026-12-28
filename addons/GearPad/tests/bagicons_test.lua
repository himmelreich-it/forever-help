-- The set icon on bag slots, against stand-ins for the game's bag frames.
local t = require("testlib")
local sets = { ["0:1"] = true }
local textures = 0
local function button(bag, slot)
	local b = { marks = {}, element = { kind = "slot", bag = bag, slot = slot } }
	function b:GetBagID() return bag end
	function b:GetID() return slot end
	function b:GetBankTabID() return bag end
	function b:GetContainerSlotID() return slot end
	function b:IsVisible() return true end
	function b:CreateTexture()
		textures = textures + 1
		local x = setmetatable({}, { __index = function() return function() end end })
		function x:SetShown(v) self.shown = v end
		self.marks[#self.marks + 1] = x
		return x
	end
	return b
end
local one, two, banked, padded = button(0, 1), button(0, 2), button(6, 1), button(7, 1)
local function frame(...)
	local list = { ... }
	return { UpdateItems = function() end, EnumerateValidItems = function() return ipairs(list) end }
end
_G.hooksecurefunc = function(o, n, fn) local old = o[n] o[n] = function(...) old(...) fn(...) end end
_G.NUM_BAG_SLOTS = 4
_G.C_Container = {
	GetContainerItemEquipmentSetInfo = function(b, s) return sets[b .. ":" .. s] or false, "Tank" end,
	GetContainerNumSlots = function() return 2 end,
}
_G.ContainerFrameCombinedBags = frame(one, two)
_G.ContainerFrameContainer = { ContainerFrames = { frame() } }
_G.BankPanel = { GenerateItemSlotsForSelectedTab = function() end, RefreshAllItemsForSelectedTab = function() end,
	EnumerateValidItems = function() return pairs({ [banked] = true }) end }
_G.BagPad = { BankWindow = { slots = { padded }, Render = function() end } }

local start, changed
local ns = { db = { bagIcons = true }, part = function(_, fn) start = fn end }
ns.on = function(event, fn) if event == "EQUIPMENT_SETS_CHANGED" then changed = fn end end
assert(loadfile("GearPad/BagIcons.lua"))("GearPad", ns)
start()
local function shown(b) return b.marks[1] and b.marks[1].shown and b.marks[2].shown or false end

ContainerFrameCombinedBags:UpdateItems()
t.eq({ shown(one), shown(two), textures }, { true, false, 2 }, "only the set's item marked")
ContainerFrameCombinedBags:UpdateItems()
t.eq({ textures, ns.BagIcons.count() }, { 2, 1 }, "marked once, counted")
sets = { ["0:2"] = true, ["6:1"] = true, ["7:1"] = true }
changed()
t.eq({ shown(one), shown(two) }, { false, true }, "the set changed")
BankPanel:RefreshAllItemsForSelectedTab()
BagPad.BankWindow:Render()
t.eq({ shown(banked), shown(padded) }, { true, true }, "the bank, BagPad's too")
padded.element = { kind = "add" }
BagPad.BankWindow:Render()
t.eq(shown(padded), false, "a slot of another kind")
ns.db.bagIcons = false
ns.BagIcons.refresh()
t.eq(shown(two), false, "turned off")
t.done()
