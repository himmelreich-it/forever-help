-- Panel.lua run against stand-in widgets: it opens, draws and closes without
-- an error, and shows the right things at each point.
local t = require("testlib")

local function widget()
	local w = { shown = true, scripts = {} }
	function w:Show() self.shown = true end
	function w:Hide() self.shown = false end
	function w:SetShown(v) self.shown = v and true or false end
	function w:IsShown() return self.shown end
	function w:SetText(v) self.text = v end
	function w:GetText() return self.text end
	function w:GetStringHeight() return 14 end
	function w:SetHeight(v) self.height = v end
	function w:SetScript(name, fn) self.scripts[name] = fn end
	function w:CreateTexture() return widget() end
	function w:CreateFontString() return widget() end
	-- (methods are capitalised; any other field is unset, as in the game)
	return setmetatable(w, { __index = function(_, k) return k:find("^%u") and function() end or nil end })
end
local made = {}
_G.CreateFrame = function(kind, _, parent)
	assert(not parent, "CreateFrame with a parent taints the gamepad UI")
	made[#made + 1] = widget()
	made[#made].kind = kind
	return made[#made]
end
_G.UIParent = widget()
_G.GetTime = function() return 5 end
_G.RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })

local ns = t.load("EasyController_HealingPractice", "Heals.lua", "Fight.lua", "Panel.lua")
ns.db = { difficulty = "easy", point = { "LEFT", "LEFT", 0, 0 } }
local running = false
ns.Running = function() return running end
ns.Stop = function() running = false ns.SetPanelText("Stopped.") end
ns.OnUpdate = function() end

ns.TogglePanel()
local panel = made[1]
t.eq({ panel.shown, panel.boss.shown, panel.rows[1].shown, panel.levels[1].shown }, { true, false, false, true }, "choosing")
panel.levels[3].scripts.OnClick()
t.eq(ns.db.difficulty, "hard", "a level picked")
panel.fights[4].scripts.OnClick()
panel.extras[3].scripts.OnClick()
t.eq({ ns.db.fight, ns.db.loot }, { "wipe", true }, "a fight picked, an extra turned on")
ns.fight = ns.NewBossFight({ you = { name = "You", class = "PALADIN", max = 2000 }, capacity = 5000, difficulty = "hard" })
running = true
ns.StartPanel()
ns.SetPanelText("Heal")
ns.ShowHeal(2, 100, true)
ns.MarkRow(2)
for _ = 1, 120 do ns.fight:Step(0.1) end
ns.DrawPanel(ns.fight)
t.eq({ panel.boss.shown, panel.rows[5].shown, panel.levels[1].shown, panel.go.text }, { true, true, false, "Stop" }, "fighting")
panel.go.scripts.OnClick()
t.eq({ panel.levels[1].shown, panel.go.text }, { true, "Start the fight" }, "stopped: choose again")
ns.TogglePanel()
t.eq(panel.shown, false, "closed")

t.done()
