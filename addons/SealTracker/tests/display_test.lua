-- The whole addon loaded and drawn against stand-ins for the game's frames.
local t = require("testlib")
local all, events, tick = {}, nil, nil
local clock, combat, dead, secret, buff = 100, false, false, false, nil
local META = { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end }
local function widget(kind)
	local w = { kind = kind, shown = true }
	function w:SetScript(n, fn) if n == "OnEvent" then events = fn elseif n == "OnUpdate" then tick = fn else self[n .. "_"] = fn end end
	function w:SetShown(s) assert(type(s) == "boolean", "SetShown wants a boolean") self.shown = s end
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:GetWidth() return 140 end
	function w:SetPoint(...) self.at = { ... } end
	function w:SetText(s) self.text = s end
	function w:EnableMouse(v) self.mouse = v end
	for _, k in ipairs({ "Texture", "FontString" }) do w["Create" .. k] = function() return widget(k) end end
	function w:CreateAnimationGroup()
		local g, a = widget("Group"), widget("Alpha")
		function g:CreateAnimation() return a end
		function g:GetAnimations() return a end
		function g:IsPlaying() return self.playing end
		function g:Play() self.playing = true end
		function g:Stop() self.playing = false end
		return g
	end
	all[#all + 1] = w
	return setmetatable(w, META)
end
_G.CreateFrame = widget
_G.UIParent, _G.Minimap, _G.GameTooltip, _G.SlashCmdList = widget(), widget(), widget(), {}
_G.print = function() end
_G.CopyTable = function(x) local c = {} for k, v in pairs(x) do c[k] = v end return c end
_G.issecretvalue = function() return false end
_G.GetTime = function() return clock end
_G.InCombatLockdown = function() return combat end
_G.UnitIsDeadOrGhost = function() return dead end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.C_Secrets = { ShouldAurasBeSecret = function() return secret end }
_G.C_UnitAuras = { GetAuraDataByIndex = function(_, i) return i == 1 and buff or nil end }
_G.C_SpellBook = { IsSpellKnown = function(id) return id == 20915 end }
_G.C_Spell = { GetSpellName = function() return "Seal of Command" end, GetSpellTexture = function() return 11 end }
local opened
_G.Settings = {
	RegisterVerticalLayoutCategory = function() return { GetID = function() return 9 end } end,
	RegisterAddOnSetting = function(_, _, key, tbl, kind, _, default)
		assert(type(tbl[key]) == kind and type(default) == kind, key)
		local s = {}
		function s:SetValueChangedCallback(fn) self.fn = fn end
		function s:SetValue(v) tbl[key] = v self.fn() end
		return s
	end,
	CreateCheckbox = function() end, RegisterAddOnCategory = function() end, OpenToCategory = function(id) opened = id end,
}
-- As saved by 0.1.3
_G.SealTrackerDB = { locked = true, durations = { [20915] = 30 }, minimap = { angle = 115, hide = false },
	positions = { flash = { "CENTER", "CENTER", -4, 148 }, note = { "CENTER", "CENTER", -4, -244 } } }

local ns = t.load("SealTracker", "Logic.lua", "SealTracker.lua", "Display.lua", "Settings.lua", "MinimapButton.lua")
local handler, db = events, SealTrackerDB
local function fire(...) handler(widget(), ...) end
fire("ADDON_LOADED", "SealTracker")
local flash, edge
for _, w in ipairs(all) do if w.dragBg then flash = w end end
for _, w in ipairs(all) do if w.kind == "Frame" and not w.shown and w ~= flash then edge = w end end
local function drawn(at) clock = at or clock tick(nil, 1) end
local function shows() return { flash.shown and flash.text.text or false, edge.shown } end

t.eq({ db.on, db.countdown, db.edge, db.positions.note }, { true, true, true }, "an old save: all on, the bar's place gone")
t.eq({ flash.at[3], flash.at[4], flash.at[5] }, { "CENTER", -4, 148 }, "the countdown where it was")
drawn()
t.eq(shows(), { false, false }, "no Seal, no fight: quiet")
buff = { name = "Seal of Command", icon = 22, duration = 30, expirationTime = 130, spellId = 20915 }
fire("UNIT_AURA")
combat, secret = true, true
drawn(120)
t.eq(shows(), { false, false }, "a Seal with time left: quiet")
drawn(127.5)
t.eq(shows(), { "SEAL 3", false }, "the last seconds")
drawn(131)
t.eq(shows(), { "NO SEAL", true }, "run out")
ns.Set("countdown", false)
t.eq(shows(), { false, true }, "countdown off, frame on")
ns.Set("countdown", true)
ns.Set("edge", false)
t.eq(shows(), { "NO SEAL", false }, "and the other way round")
ns.Set("edge", true)
SlashCmdList.SEALTRACKER("off")
t.eq({ db.on, shows() }, { false, { false, false } }, "all off")
SlashCmdList.SEALTRACKER("on")
t.eq(shows(), { "NO SEAL", true }, "and on again")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 20424)
t.eq(shows(), { "NO SEAL", true }, "a Seal's proc is no Seal")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 20915)
t.eq(shows(), { false, false }, "a new one, from your cast")
drawn(157)
t.eq(shows(), { "SEAL 4", false }, "which runs out in turn")
drawn(162)
dead = true
drawn()
t.eq(shows(), { false, false }, "dead: quiet")
dead, combat, secret, buff = false, false, false, nil

SlashCmdList.SEALTRACKER("test")
t.eq(shows(), { "SEAL 5", false }, "the test")
drawn(168)
t.eq(shows(), { "NO SEAL", true }, "its second half")
drawn(171)
t.eq(shows(), { false, false }, "over")
SlashCmdList.SEALTRACKER("unlock")
t.eq({ flash.shown, flash.mouse, flash.dragBg.shown }, { true, true, true }, "unlocked: to be dragged")
SlashCmdList.SEALTRACKER("off")
t.eq(shows(), { false, false }, "off while unlocked: nothing left on screen")
SlashCmdList.SEALTRACKER("on")
SlashCmdList.SEALTRACKER("lock")
t.eq({ flash.shown, flash.mouse }, { false, false }, "locked")
SlashCmdList.SEALTRACKER("")
t.eq(opened, 9, "the settings")
t.done()
