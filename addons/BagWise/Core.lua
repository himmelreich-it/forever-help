-- BagWise: for every item in your bags and bank, says whether to level a profession with
-- it (yours or an alt's), craft it into something that sells, or sell it on the AH.
--
-- Forever notes behind the choices here:
--   * Forever has no realms: characters are keyed by SkillUp's ForeverCore.CharacterKey
--     ("Name Surname-ServerID"), and alts are grouped by faction + ruleset, as Bagnon does.
--   * Every call into another addon goes through ns.Deps.call (Deps.lua), so an update that
--     breaks us shows up in /bw log instead of as a Lua error.
--   * Each part starts in its own pcall at login, so one broken hook can't take the rest down.

local ADDON, ns = ...

ns.name = ADDON
ns.title = "BagWise"

local defaults = {
	version = 1,
	settings = {
		lookahead = 75, -- skill points of levelling demand (S10)
		craftMinPct = 20, -- S12
		craftMinProfit = 5000, -- S12, copper per craft
		learnPaybackCrafts = 10, -- learn cost spread over this many crafts
		-- Our own auctions (Auctions.lua): history counts once this many auctions have a result.
		historyMinAuctions = 3,
		outcomeDays = 30, -- auctions ended this many days back count for the sold share
		craftRecentDays = 7, -- a craft may make what we sold in this many days
		craftMinSoldPct = 50, -- below this share of units sold, don't craft it
		craftTrialCrafts = 2, -- crafts to try when there is no history yet
		sellMinSoldPct = 25, -- below this share of units sold, vendor or keep instead
		sellMinTotal = 5000, -- copper; a lot worth less on the AH isn't worth posting
		ahCut = 0.05,
		auctionatorMaxAgeDays = 3, -- an older output price doesn't drive a craft
		icons = true,
		autoOpen = true,
		useAlts = true, -- off: the current character only, no alts' needs, crafts or mail
		useSecondary = true, -- off: Cooking, First Aid and Fishing don't count
		minimap = { angle = 200, hide = false },
	},
	chars = {},
	auctions = {}, -- own auctions and their results (Outcomes.lua)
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
	print("|cff66ccffBagWise|r:", ...)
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
	BagWiseDB = BagWiseDB or {}
	fill(BagWiseDB, defaults)
	-- Settings of the TSM era (sales per day), gone in 0.3.0.
	BagWiseDB.settings.craftMinSoldPerDay = nil
	BagWiseDB.settings.sellMinSoldPerDay = nil
	ns.db = BagWiseDB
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

-- What /bw debug looks at: an item link or ID; else part of the name of something in your bags or
-- bank; with nothing typed, the last item whose tooltip or box was shown. Shift-clicking an item
-- into chat is awkward with a controller, hence the last two.
function ns.debugTarget(rest)
	local id = tonumber(rest:match("item:(%d+)") or rest:match("^%d+$") or "")
	if id then return id end
	if rest == "" then return ns.Tooltip.lastItemID end
	local c = ns.Chars.me()
	local want = rest:lower()
	local hits = {}
	for itemID in pairs(c and ns.Chars.holdings(c) or {}) do
		local name = C_Item.GetItemNameByID(itemID)
		if name and name:lower():find(want, 1, true) then
			if name:lower() == want then return itemID end
			hits[#hits + 1] = { id = itemID, name = name }
		end
	end
	-- Shortest name first, then item ID, so the pick doesn't depend on table order.
	table.sort(hits, function(a, b)
		if #a.name ~= #b.name then return #a.name < #b.name end
		return a.id < b.id
	end)
	if #hits > 1 then
		local others = {}
		for i = 2, math.min(4, #hits) do others[#others + 1] = hits[i].name end
		ns.print(("also matches: %s%s"):format(table.concat(others, ", "), #hits > 4 and ", ..." or ""))
	end
	return hits[1] and hits[1].id
end

SLASH_BAGWISE1 = "/bw"
SLASH_BAGWISE2 = "/bagwise"
SlashCmdList.BAGWISE = function(msg)
	local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd = cmd:lower()
	if cmd == "" then
		ns.Todo.toggle()
	elseif cmd == "log" then
		ns.Deps.printLog()
	elseif cmd == "check" then
		ns.Check.run()
	elseif cmd == "debug" then
		local id = ns.debugTarget(rest)
		if not id and rest ~= "" then
			ns.print(("nothing in your bags or bank matches \"%s\""):format(rest))
		else
			ns.Engine.debug(id)
		end
	elseif cmd == "reset" then
		ns.Engine.reset()
		ns.print("caches cleared, recomputing")
	elseif cmd == "settings" then
		ns.Settings.open()
	else
		ns.print("/bw: to-do list · /bw check · /bw log · /bw debug [item name, link or ID; empty = last hovered] · /bw reset · /bw settings")
	end
end

BINDING_HEADER_BAGWISE = ns.title
BINDING_NAME_BAGWISE_TOGGLE = "Toggle BagWise"
