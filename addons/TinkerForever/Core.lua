-- Tinker Forever: for every item in your bags and bank, says whether to level a profession with
-- it (yours or an alt's), craft it into something that sells, or sell it on the AH.
--
-- Forever notes behind the choices here:
--   * Forever has no realms: characters are keyed by SkillUp's ForeverCore.CharacterKey
--     ("Name Surname-ServerID"), and alts are grouped by faction + ruleset, as Bagnon and TSM do.
--   * Every call into another addon goes through ns.Deps.call (Deps.lua), so an update that
--     breaks us shows up in /tf log instead of as a Lua error.
--   * Each part starts in its own pcall at login, so one broken hook can't take the rest down.

local ADDON, ns = ...

ns.name = ADDON
ns.title = "Tinker Forever"

local defaults = {
	version = 1,
	settings = {
		lookahead = 75, -- skill points of levelling demand (S10)
		craftMinPct = 20, -- S12
		craftMinProfit = 5000, -- S12, copper per craft
		craftMinSoldPerDay = 1, -- S12
		learnPaybackCrafts = 10, -- learn cost spread over this many crafts
		sellMinSoldPerDay = 0.2, -- below this, AH loses to vendor
		ahCut = 0.05,
		auctionatorMaxAgeDays = 3,
		icons = true,
		autoOpen = true,
		minimap = { angle = 200, hide = false },
	},
	chars = {},
	todo = {}, -- window position
}

local function fill(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			fill(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

function ns.print(...)
	print("|cff66ccffTinker Forever|r:", ...)
end

-- Events: several handlers per event, each in pcall so one failure doesn't stop the others.
local frame = CreateFrame("Frame")
local handlers = {}
function ns.on(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		local ok, err = pcall(fn, ...)
		if not ok then ns.Deps.fail("event " .. event, err) end
	end
end)

-- Parts register a start function; they run at PLAYER_LOGIN in order, each in its own pcall.
local parts = {}
function ns.part(name, start)
	parts[#parts + 1] = { name = name, start = start }
end

ns.on("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	TinkerForeverDB = TinkerForeverDB or {}
	fill(TinkerForeverDB, defaults)
	ns.db = TinkerForeverDB
	ns.settings = ns.db.settings
end)

ns.on("PLAYER_LOGIN", function()
	for _, p in ipairs(parts) do
		local ok, err = pcall(p.start)
		if not ok then ns.Deps.fail("start " .. p.name, err) end
	end
end)

-- Formatting -----------------------------------------------------------------

function ns.money(copper)
	if not copper then return "?" end
	local neg = copper < 0
	copper = math.floor(math.abs(copper) + 0.5)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local out
	if g > 0 then
		out = s > 0 and ("%dg%02d"):format(g, s) or ("%dg"):format(g)
	elseif s > 0 then
		out = c > 0 and ("%ds%02d"):format(s, c) or ("%ds"):format(s)
	else
		out = ("%dc"):format(c)
	end
	return (neg and "-" or "") .. out
end

function ns.itemName(id)
	return C_Item.GetItemNameByID(id) or ("item " .. id)
end

function ns.recipeName(id)
	return C_Spell.GetSpellName(id) or ("recipe " .. id)
end

-- Slash commands ---------------------------------------------------------------

SLASH_TINKERFOREVER1 = "/tf"
SLASH_TINKERFOREVER2 = "/tinker"
SlashCmdList.TINKERFOREVER = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	if cmd == "" then
		ns.Todo.toggle()
	elseif cmd == "log" then
		ns.Deps.printLog()
	elseif cmd == "check" then
		ns.Check.run()
	elseif cmd == "debug" then
		ns.Engine.debug(tonumber(rest:match("item:(%d+)") or rest:match("^%d+") or ""))
	elseif cmd == "reset" then
		ns.Engine.reset()
		ns.print("caches cleared, recomputing")
	elseif cmd == "settings" then
		ns.Settings.open()
	else
		ns.print("/tf: to-do list · /tf check · /tf log · /tf debug <itemID or link> · /tf reset · /tf settings")
	end
end

BINDING_HEADER_TINKERFOREVER = ns.title
BINDING_NAME_TINKERFOREVER_TOGGLE = "Toggle Tinker Forever"
