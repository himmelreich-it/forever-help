-- Pure parsing for /kitbar, kept apart from the game API so tests/ can run it
-- offline.

local _, ns = ...

ns.MAX_SPELLS = 6

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- "Lay on Hands, Holy Light" -> { "Lay on Hands", "Holy Light" } (left to
-- right). Returns nil and a message when the list is empty or too long.
function ns.ParseSpells(text)
	local list = {}
	for part in (text or ""):gmatch("[^,]+") do
		local name = trim(part)
		if name ~= "" then list[#list + 1] = name end
	end
	if #list == 0 then return nil, "no spell names given" end
	if #list > ns.MAX_SPELLS then return nil, "at most " .. ns.MAX_SPELLS .. " spells" end
	return list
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
