-- Every call into another addon goes through Deps.call (design S9): it resolves the function by
-- its dotted global path, checks it exists and runs it in pcall. A missing function or an error
-- is logged once per session with the dependency's version; /tf log prints the log. So a
-- dependency update that breaks us shows up straight away instead of as a Lua error.
--
-- SkillUp's "not ready" answers (nil, "loading" / "none" / "invalid") are passed through
-- untouched: they are normal answers, not breakage.

local _, ns = ...

local Deps = {}
ns.Deps = Deps

local log, seen = {}, {}

-- Which installed addon a global path belongs to, for the version in log lines.
local OWNER = {
	SkillUpForever = "SkillUpForever",
	ForeverCore = "SkillUpForever",
	Auctionator = "Auctionator",
	TSM_API = "TradeSkillMaster",
	Bagnon = "Bagnon",
}

local function version(path)
	local owner = OWNER[path:match("^[^.]+")]
	if not owner then return "?" end
	local ok, v = pcall(C_AddOns.GetAddOnMetadata, owner, "Version")
	return ok and v or "?"
end

local function add(key, text)
	if seen[key] then return end
	seen[key] = true
	log[#log + 1] = ("%s %s"):format(date("%H:%M:%S"), text)
end

-- Resolve "A.B.C" from the global table without erroring on a missing link.
function Deps.get(path)
	local v = _G
	for part in path:gmatch("[^.]+") do
		if type(v) ~= "table" then return nil end
		v = rawget(v, part)
	end
	return v
end

local function pack(...)
	return { n = select("#", ...), ... }
end

function Deps.call(path, ...)
	local fn = Deps.get(path)
	if type(fn) ~= "function" then
		add("missing " .. path, ("%s is missing (%s %s)"):format(path, OWNER[path:match("^[^.]+")] or "?", version(path)))
		return nil, "missing"
	end
	local r = pack(pcall(fn, ...))
	if not r[1] then
		add("error " .. path, ("%s failed (%s): %s"):format(path, version(path), tostring(r[2])))
		return nil, "error"
	end
	return unpack(r, 2, r.n)
end

-- Our own errors (event handlers, hooks), logged once per place.
function Deps.fail(where, err)
	add("fail " .. where, ("%s: %s"):format(where, tostring(err)))
end

function Deps.note(key, text)
	add(key, text)
end

function Deps.printLog()
	if #log == 0 then
		ns.print("log is empty: no dependency errors this session")
		return
	end
	for _, line in ipairs(log) do ns.print(line) end
end

-- Feature checks ---------------------------------------------------------------

function Deps.hasSkillUp()
	return type(Deps.get("SkillUpForever.API.Recipes")) == "function"
		and type(Deps.get("ForeverCore.CharacterKey")) == "function"
end

function Deps.hasAuctionator()
	return type(Deps.get("Auctionator.API.v1.GetAuctionPriceByItemID")) == "function"
end

function Deps.hasTSM()
	return type(Deps.get("TSM_API.GetCustomPriceValue")) == "function"
end

-- TSM can be installed without the desktop app's region data; then every sold-per-day is empty.
-- Probe Linen Cloth (2589), sold on every region.
-- A yes is kept; a no is asked again at most every 30 s, in case TSM wasn't ready yet.
local tsmRegion, tsmAskedAt = false, -math.huge
function Deps.hasTSMRegion()
	if not tsmRegion and Deps.hasTSM() and GetTime() - tsmAskedAt > 30 then
		tsmAskedAt = GetTime()
		local v = Deps.call("TSM_API.GetCustomPriceValue", "DBRegionMarketAvg", "i:2589")
		tsmRegion = type(v) == "number" and v > 0
		if tsmRegion then ns.Engine.changed("prices") end
	end
	return tsmRegion
end

function Deps.bagAddon()
	if type(Deps.get("Bagnon.Item")) == "table" then return "Bagnon" end
	local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "BagPad")
	if ok and loaded then return "BagPad" end
	return nil
end

function Deps.report()
	local missing = {}
	if not Deps.hasSkillUp() then missing[#missing + 1] = "SkillUp Forever (no Level or Craft)" end
	if not Deps.hasAuctionator() then missing[#missing + 1] = "Auctionator (TSM prices only)" end
	if not Deps.hasTSM() then
		missing[#missing + 1] = "TradeSkillMaster (no sales per day)"
	elseif not Deps.hasTSMRegion() then
		missing[#missing + 1] = "TSM region data: install the TSM desktop app and AppHelper (no sales per day)"
	end
	if not Deps.bagAddon() then missing[#missing + 1] = "Bagnon or BagPad (icons on Blizzard bags only)" end
	if #missing > 0 then
		ns.print("missing: " .. table.concat(missing, "; "))
	end
end

ns.part("deps", function()
	-- Give the others a moment to finish loading their data before probing.
	C_Timer.After(5, Deps.report)
end)
