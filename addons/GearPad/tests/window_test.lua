-- Opening the window: it takes the pad only when the game can give it back.
local t = require("testlib")
local function widget()
	local w = { shown = false }
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:SetShown(v) self.shown = v end
	function w:IsShown() return self.shown end
	return setmetatable(w, { __index = function(_, k)
		if k:match("^Create") then return function() return widget() end end
		if k:match("^%u") then return function() end end
	end })
end
local panels, said = 0, 0
_G.CreateFrame = function() return widget() end
_G.InCombatLockdown = function() return false end
_G.ShowUIPanel = function(f) panels = panels + 1 f:Show() end
_G.HideUIPanel = function(f) f:Hide() end
_G.SmartNavigation = widget()

local ns = { on = function() end, print = function() said = said + 1 end, isGamepadUI = function() return true end }
assert(loadfile("GearPad/Window.lua"))("GearPad", ns)
local Window = ns.Window
Window.register("list", { create = function() end, show = function() end })

Window.toggle()
t.eq({ Window.isShown(), panels, said }, { true, 1, 0 }, "normally the pad gets the window")
Window.toggle()
SmartNavigation.isCursorSuspended = true
Window.toggle()
t.eq({ Window.isShown(), panels, said }, { true, 1, 1 }, "stuck cursor: shown, pad left alone, told")
Window.toggle()
SmartNavigation.shown = true -- the map or another window has the pad
Window.toggle()
t.eq({ panels, said }, { 2, 1 }, "suspended by a window that is open is normal")
Window.toggle()
SmartNavigation.shown, SmartNavigation.isCursorSuspended = false, false
Window.toggle()
t.eq(panels, 3, "freed again")
t.done()
