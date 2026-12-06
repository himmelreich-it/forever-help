-- Pure logic for HealKit Hover (slot lists, /hkhover arguments), kept apart from the
-- game API so tests/ can run it offline.
--
-- A slot holds { kind = "spell", name = "Holy Light" } (highest rank you
-- know), { kind = "spell", id = 639, name = "Holy Light", sub = "Rank 3" }
-- (that rank) or { kind = "macro", name = "Heal Tank" }. The slot table is
-- sparse (1..MAX_SLOTS, gaps allowed): never use # or ipairs on it.

local _, ns = ...

ns.MAX_SLOTS = 10

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The filled slots in order, gaps closed: what the bar shows left to right.
function ns.Compact(slots)
	local list = {}
	for i = 1, ns.MAX_SLOTS do
		if slots and slots[i] then list[#list + 1] = slots[i] end
	end
	return list
end

-- Swap slot i with its neighbour (dir -1 = left, 1 = right). Returns true
-- when something moved.
function ns.Move(slots, i, dir)
	local j = i + dir
	if j < 1 or j > ns.MAX_SLOTS or i < 1 or i > ns.MAX_SLOTS then return false end
	slots[i], slots[j] = slots[j], slots[i]
	return true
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
