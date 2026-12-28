-- The pretend loot roll: who has the buttons, and when they go back.
local t = require("testlib")
local bindings, catcher = {}, nil
local function widget(_, name)
	local w = { shown = true, scripts = {} }
	function w:SetShown(v) self.shown = v end
	function w:SetScript(n, fn) self.scripts[n] = fn end
	function w:CreateTexture() return widget() end
	function w:CreateFontString() return widget() end
	if name then catcher = w end
	return setmetatable(w, { __index = function(_, k) if k:match("^%u") then return function() end end end })
end
_G.CreateFrame, _G.UIParent = widget, widget()
_G.ControllerKeyboard = { SetGlyph = function() end }
_G.InCombatLockdown = function() return false end
local sounds = 0
_G.SOUNDKIT = {}
_G.PlaySound = function() sounds = sounds + 1 end
_G.wipe = function(x) for k in pairs(x) do x[k] = nil end end
_G.ClearOverrideBindings = function() bindings = {} end
_G.SetOverrideBindingClick = function(_, priority, key, _, action) assert(priority) bindings[key] = action end
local Loot = t.load("EasyController_HealingPractice", "Loot.lua").Loot
local function key(k) catcher.scripts.OnClick(catcher, bindings[k]) end

local stats = { rolled = {}, missed = 0, away = 0 }
Loot.Hide()
Loot.Show(stats, function() return 2 end)
t.eq({ Loot.Waiting(), Loot.Focused(), bindings }, { true, false, { PADBACK = "toggle" } }, "shown: your buttons stay yours")
key("PADBACK")
t.eq({ Loot.Focused(), bindings.PAD1, bindings["SHIFT-PAD1"], bindings.PADLSHOULDER }, { true, "need", "nothing", "nothing" }, "touchpad: they are its")
Loot.Step(2)
key("PADBACK")
t.eq({ Loot.Focused(), bindings }, { false, { PADBACK = "toggle" } }, "and back, undecided")
key("PADBACK")
key("PADDDOWN")
key("PAD1")
t.eq({ Loot.Waiting(), Loot.Focused(), #stats.rolled }, { true, true, 1 }, "one rolled, the other still there")
key("PAD2")
t.eq({ Loot.Waiting(), Loot.Focused(), bindings, stats.rolled, stats.away }, { false, false, {}, { 2, 2 }, 2 }, "the last: all given back")
Loot.Show(stats, function() return 1 end)
key("PADBACK")
Loot.Step(31)
t.eq({ stats.missed, Loot.Focused(), bindings }, { 1, false, {} }, "too late: missed, given back")
Loot.Show(stats, function() return 1 end)
Loot.Hide()
t.eq({ Loot.Waiting(), bindings }, { false, {} }, "stopped: given back")
Loot.Show(stats, function() return 1 end)
t.eq(sounds, 4, "each one is heard")
t.done()
