-- The secure snippets, run against stand-ins for the game's frames, and
-- Secure.lua's dealings with Easy Controller.
local t = require("testlib")
local combat, there = false, { player = true, party2 = true }
local bindings, frames = {}, {}
local fromSecure = false
local pad, shift = {}, false -- what is held
unpack = unpack or table.unpack

local function frame(_, name)
	local f = { attr = {}, hooks = {}, refs = {}, name = name }
	function f:GetAttribute(k) return self.attr[k] end
	function f:SetAttribute(k, v) assert(fromSecure or not combat, "locked: " .. k); self.attr[k] = v end
	function f:HookScript(n, fn) self.hooks[n] = fn end
	function f:GetFrameRef(n) return assert(self.refs[n], n) end
	function f:CallMethod(n, ...) self[n](self, ...) end
	function f:ClearBindings() bindings = {} end
	function f:SetBindingClick(priority, key, to, button)
		assert(priority == true and frames[to] and type(button) == "string")
		bindings[key] = "CLICK " .. to .. ":" .. button
	end
	function f:SetBinding(priority, key, command) assert(priority == true and command) bindings[key] = command end
	if name then frames[name] = f end
	return setmetatable(f, { __index = function(_, k) if k:match("^%u") then return function() end end end })
end
local function env(extra)
	return setmetatable(extra, { __index = { UnitExists = function(u) return there[u] or false end, tonumber = tonumber, gsub = string.gsub,
		GetGamePadState = function() return { buttons = pad } end, IsShiftKeyDown = function() return shift end,
		IsControlKeyDown = function() return false end, IsAltKeyDown = function() return false end } })
end
local function run(body, extra)
	fromSecure = true
	local chunk = setfenv(assert(loadstring(body)), env(extra))
	local a = chunk()
	fromSecure = false
	return a
end
local wraps = {}
_G.CreateFrame = frame
_G.UIParent = frame()
local driver
_G.RegisterStateDriver = function(_, state, values) assert(state == "healmode") driver = values end
_G.InCombatLockdown = function() return combat end
_G.SecureHandlerSetFrameRef = function(f, n, r) f.refs[n] = r end
_G.SecureHandlerWrapScript = function(f, script, header, body) assert(script == "OnClick"); wraps[f] = { header, body } end
_G.SecureHandlerExecute = function(f, body) assert(not combat); run(body, { self = f }) end
_G.C_CVar = { GetCVar = function(n) return n == "GamePadEmulateShift" and "PADLTRIGGER" or n == "GamePadEmulateAlt" and "PADRTRIGGER" or "" end }
_G.C_GamePad = { GetDeviceMappedState = function() return { buttons = pad } end,
	 ButtonBindingToIndex = function(b) return b == "PADLTRIGGER" and 8 or 9 end }
_G.GetBindingAction = function(k) return bindings[k] or "" end
_G.wipe = function(x) for k in pairs(x) do x[k] = nil end end
_G.hooksecurefunc = function(o, n, fn) local old = o[n]; o[n] = function(...) old(...) fn(...) end end

-- Pressing a button as the game does. Returns the unit a heal goes to, and
-- its spell. A number: that heal, its face button with L2 held or not.
local function click(name, button)
	local heal = tonumber(name:match("(%d)$"))
	if heal and heal > 4 then
		local trigger = heal > 8 and 10 or 9
		pad[trigger] = true
		local unit, spell = click((name:gsub("%d$", (heal - 1) % 4 + 1)), button)
		pad[trigger] = nil
		return unit, spell
	end
	local f = frames[name]
	local w = wraps[f]
	local got = run(w[2], { self = f, owner = w[1], button = button or "LeftButton", down = true })
	if got == false then return nil end
	local n = got == "MiddleButton" and "3" or got == "RightButton" and "2" or "1"
	return f.attr["*type" .. n] and f.attr["*spell" .. n] and f.attr.unit, f.attr["*spell" .. n]
end
local H = "EasyController_HealMode"

local ns = t.load(H, "Logic.lua", "Snippets.lua", "Secure.lua")
for name, body in pairs(ns.Snippets) do
	t.eq(body:find("[{}]") or body:find("function"), nil, name .. ": nothing the game refuses")
end

local active = true
local M = { Apply = function() bindings.PAD4 = "CLICK EC:LeftButton" end, CoreActive = function() return active end }
local W = { PlaceHolds = function(_, combo) return combo == "PAD9" end }
ns.CK = { Mapping = M, ConsumableWheel = W }
local pressed, refreshed = {}, 0
local header
ns.Secure.Build(function() refreshed = refreshed + 1 end, function(i) pressed[#pressed + 1] = i end)
ns.Secure.Apply({ "Flash of Light", "Holy Light", nil, "Purify", 633, [9] = 1022 })
header = frames[H .. "Header"]
t.eq({ bindings, ns.Secure.On(), W:PlaceHolds("PAD4") }, { {}, false, false }, "off: no key taken")

click(H .. "Toggle")
t.eq({ ns.Secure.On(), bindings.PAD4, bindings["SHIFT-PAD4"], bindings.PAD1 },
	{ true, "CLICK " .. H .. "1:LeftButton", "CLICK " .. H .. "1:LeftButton" }, "on: the filled buttons taken")
t.eq({ bindings.PADDRIGHT, bindings["SHIFT-PADDRIGHT"], bindings.PADLSHOULDER, bindings["SHIFT-PADDLEFT"] },
	{ "CLICK " .. H .. "Pick:3", "CLICK " .. H .. "Pick:3", "CLICK " .. H .. "Pick:1", "CLICK " .. H .. "Pick:5" }, "directions and L1")
t.eq({ click(H .. 1), refreshed }, { "player", 1 }, "you first, drawn")
t.eq({ W:PlaceHolds("PAD4"), W:PlaceHolds("PAD9"), W:PlaceHolds("PAD8") }, { true, true, false }, "Easy Controller told")
M:Apply()
t.eq(bindings.PAD4, "CLICK " .. H .. "1:LeftButton", "ours over Easy Controller's again")

-- L2 as the pad says, or as its modifier; the key itself may come without it
t.eq({ click(H .. 1) }, { "player", "Flash of Light" }, "alone")
t.eq({ click(H .. 5) }, { "player", 633 }, "L2 held, the key plain")
shift = true
t.eq({ click(H .. 1) }, { "player", 633 }, "its modifier only")
shift = false
t.eq({ click(H .. 9) }, { "player", 1022 }, "R2 held")
t.eq({ bindings["ALT-PAD4"], bindings["ALT-PADDUP"] }, { "CLICK " .. H .. "1:LeftButton", "CLICK " .. H .. "Pick:2" }, "R2 keys")
t.eq({ click(H .. 6) }, {}, "nothing on L2 + it: not the heal of the button alone")
t.eq(pressed[#pressed], 6, "the right one shown pressed")

pad[9] = true
t.eq(ns.Secure.Layer(), 2, "the L2 side lit")
pad[9] = nil
t.eq(ns.Secure.Layer(), 1, "let go")

-- All of it in a fight
combat = true
click(H .. "Pick", "3")
t.eq({ click(H .. 1), click(H .. 5), ns.Secure.Selected() }, { "party2", "party2", 3 }, "every heal follows, and stays")
click(H .. "Pick", "1")
t.eq(click(H .. 1), "player", "yourself")
click(H .. "Pick", "3")
click(H .. "Pick", "2")
t.eq({ click(H .. 1), ns.Secure.Selected() }, { "party2", 3 }, "nobody there: the choice stays")
there.party2 = nil
t.eq(click(H .. 1), nil, "the chosen one left: no cast")
click(H .. "Toggle")
t.eq({ bindings, ns.Secure.On() }, { {}, false }, "off: every key back")
click(H .. "Toggle")
t.eq({ ns.Secure.On(), ns.Secure.Selected(), (click(H .. 2)) }, { true, 1, "player" }, "on again: you, the other left")
bindings.PAD4 = "CLICK Game:LeftButton"
ns.Secure.Check()
t.eq(bindings.PAD4, "CLICK Game:LeftButton", "nothing changed in a fight")
combat = false
active = false
ns.Secure.Check()
M:Apply()
bindings.PAD4 = "CLICK Game:LeftButton"
ns.Secure.Apply({ "Flash of Light" })
t.eq(bindings.PAD4, "CLICK Game:LeftButton", "a window (a loot roll) has the pad: left alone")
ns.Secure.Apply({ "Flash of Light", "Holy Light", nil, "Purify", 633, [9] = 1022 })
active = true
ns.Secure.Check()
t.eq(bindings.PAD4, "CLICK " .. H .. "1:LeftButton", "taken again")

-- Macros and game actions
there.party2 = true
ns.Secure.Apply({ "Flash of Light", { command = "JUMP" }, { macro = "/cast [@mouseover,help] Purify; [target=mouseover] X" },
	[5] = { command = "INTERACTTARGET" }, [6] = "Holy Light" })
t.eq(driver, "[mod:shift] 2; [mod:alt] 3; 1", "the triggers watched")
t.eq({ bindings.PAD4, bindings.PAD2, bindings["SHIFT-PAD4"], bindings["SHIFT-PAD2"] },
	{ "CLICK " .. H .. "1:LeftButton", "JUMP", "INTERACTTARGET", "CLICK " .. H .. "2:LeftButton" }, "actions on their keys")
ns.Secure.Check()
combat = true
local function layer(n) run(ns.Snippets.LAYER, { self = header, newstate = n }) end
layer("2")
t.eq({ bindings.PAD4, bindings.PAD2 }, { "INTERACTTARGET", "CLICK " .. H .. "2:LeftButton" }, "L2 held: the plain keys are its layer's")
layer("3")
t.eq({ bindings.PAD4, bindings.PAD2 }, { "CLICK " .. H .. "1:LeftButton", "CLICK " .. H .. "2:LeftButton" }, "R2: nothing there, no jump")
layer("1")
t.eq(bindings.PAD2, "JUMP", "let go")
click(H .. "Pick", "3")
t.eq({ frames[H .. 3].attr["*type1"], frames[H .. 3].attr["*macrotext1"] },
	{ "macro", "/cast [@party2,help] Purify; [target=party2] X" }, "the macro's mouseover is the chosen member")
combat = false
ns.Secure.Apply({ "Flash of Light", "Holy Light", nil, "Purify", 633, [9] = 1022 })
t.eq({ bindings.PAD2, frames[H .. 3].attr["*type1"], frames[H .. 3].attr["*macrotext1"] }, { "CLICK " .. H .. "2:LeftButton" }, "gone again")
ns.Settings = { IsShown = function() return true end }
t.eq({ W:PlaceHolds("PAD1"), ns.Secure.Lent() }, { true, true }, "the settings have the buttons")
ns.Settings = nil
click(H .. "Pick", "1")

-- Practice
t.eq(ns.Secure.Practice({ true, true }), true, "practice on")
click(H .. "Pick", "5")
t.eq({ ns.Secure.Selected(), click(H .. 1), click(H .. 5) }, { 5, "player" }, "anyone chosen, cast on you, Lay on Hands refused")
combat = true
t.eq(ns.Secure.Practice(nil), false, "locked")
combat = false
t.eq(ns.Secure.Practice(nil), true, "over")
there.party2 = nil
t.eq({ ns.Secure.Selected(), (click(H .. 5)) }, { 1, "player" }, "back to who is there, nothing refused")
t.done()
