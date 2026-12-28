-- Opening the to-do window: it takes the pad only when the game can give it back.
local t = require("testlib")
local function widget()
	local w = { shown = false }
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:IsShown() return self.shown end
	return setmetatable(w, { __index = function(_, k)
		if k:match("^Create") then return function() return widget() end end
		if k:match("^%u") then return function() end end
	end })
end
local panels, said = 0, 0
_G.CreateFrame = function() return widget() end
_G.UISpecialFrames = {}
_G.InCombatLockdown = function() return false end
_G.ShowUIPanel = function(f) panels = panels + 1 f:Show() end
_G.HideUIPanel = function(f) f:Hide() end
_G.SmartNavigation = widget()
_G.Enum = { InputDeviceInterfaceType = { Gamepad = 1 } }
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }

local ns = { db = { todo = {} }, settings = {}, part = function() end, on = function() end,
	print = function() said = said + 1 end }
assert(loadfile("BagWise/Todo.lua"))("BagWise", ns)
ns.Todo.render = function() end

ns.Todo.toggle()
t.eq({ panels, said }, { 1, 0 }, "normally the pad gets the window")
ns.Todo.toggle()
SmartNavigation.isCursorSuspended = true
ns.Todo.toggle()
t.eq({ panels, said }, { 1, 1 }, "stuck cursor: pad left alone, told")
ns.Todo.toggle()
SmartNavigation.shown = true
ns.Todo.toggle()
t.eq({ panels, said }, { 2, 1 }, "suspended by a window that is open is normal")
t.done()
