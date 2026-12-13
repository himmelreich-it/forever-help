-- Pure logic for HealKit Hover (slot lists, /hkhover arguments), kept apart from the
-- game API so tests/ can run it offline.
--
-- A slot holds { kind = "spell", name = "Holy Light" } (highest rank you
-- know), { kind = "spell", id = 639, name = "Holy Light", sub = "Rank 3" }
-- (that rank) or { kind = "macro", name = "Heal Tank" }. The slot table is
-- sparse (1..MAX_SLOTS, gaps allowed): never use # or ipairs on it.
-- Slots 1..ROW are the top bar, ROW+1..MAX_SLOTS the bottom bar; a slot keeps
-- its place on the bar, so an empty one leaves a gap.

local _, ns = ...

ns.ROW = 6 -- icons per bar
ns.MAX_SLOTS = 2 * ns.ROW

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The filled slots in order, gaps closed. Saves from before the two bars
-- (0.6 and older, ten slots shown gaps closed) go through this once, so the
-- icons keep the order they had.
function ns.Compact(slots)
	local list = {}
	for i = 1, ns.MAX_SLOTS do
		if slots and slots[i] then list[#list + 1] = slots[i] end
	end
	return list
end

-- Swap slot i with slot i + dir (-1 = left, 1 = right, -ROW = up to the top
-- bar, ROW = down to the bottom bar). Returns true when something moved.
function ns.Move(slots, i, dir)
	local j = i + dir
	if j < 1 or j > ns.MAX_SLOTS or i < 1 or i > ns.MAX_SLOTS then return false end
	slots[i], slots[j] = slots[j], slots[i]
	return true
end

-- The spells a macro's cooldown may follow, best guess first: the name
-- after "#showtooltip", then the first spell of each /cast or /use line
-- (conditions, "!" and a rank in brackets stripped, first non-empty option:
-- "/cast [@focus] !Holy Light(Rank 3)" -> "Holy Light"). Numbers (gear
-- slots, "/use 13") are skipped. The caller takes the first one that is a
-- spell, so an item named by #showtooltip falls through to the /cast.
-- English commands only. With keepRank the rank stays, as "Holy Light(Rank 3)"
-- (the form C_Spell.GetSpellInfo takes), for the tooltip of that rank.
local function firstOption(args, keepRank)
	for part in (args .. ";"):gmatch("(.-);") do
		local name = trim((part:gsub("%[.-%]", ""))):gsub("^!", "")
		name = keepRank and name:gsub("%s*(%(.-%))$", "%1") or name:gsub("%s*%(.-%)$", "")
		if name ~= "" and not name:match("^%d+$") then return name end
	end
end

function ns.MacroSpells(body, keepRank)
	local tip, casts = nil, {}
	for line in ((body or "") .. "\n"):gmatch("(.-)\r?\n") do
		line = trim(line)
		local t = line:match("^#showtooltip%s+(.+)$")
		if t and not tip then tip = firstOption(t, keepRank) end
		local word, args = line:match("^(/%S+)%s*(.*)$")
		word = word and word:lower()
		if word == "/cast" or word == "/spell" or word == "/use" then
			casts[#casts + 1] = firstOption(args, keepRank)
		end
	end
	if tip then table.insert(casts, 1, tip) end
	return casts
end

-- Icon size: "auto" -> 0, 0 (fill the frame's width, square icons);
-- "30" -> 30, 30; "30 24" -> 30, 24. Returns nil for anything else.
function ns.ParseSize(text)
	text = trim(text or ""):lower()
	if text == "auto" then return 0, 0 end
	local w, h = text:match("^(%d+%.?%d*)%s+(%d+%.?%d*)$")
	if not w then
		w = text:match("^(%d+%.?%d*)$")
		h = w
	end
	w, h = tonumber(w), tonumber(h)
	if not w or w <= 0 or h <= 0 then return nil end
	return w, h
end

-- A signed number, e.g. the bar's offset above the frame's bottom edge.
function ns.ParseNumber(text)
	local n = tonumber(trim(text or ""))
	return n
end
