-- Pure logic: the slots, the members' keys, what a slash command names. No
-- game API; offline tests load it.
local _, ns = ...

-- Easy Controller's button names (its icons follow your controller's style)
local FACE = { { "Y", "PAD4" }, { "B", "PAD2" }, { "A", "PAD1" }, { "X", "PAD3" } }

-- The twelve heals: 1 to 4 the button alone, 5 to 8 with L2 / LT held, 9 to 12
-- with R2 / RT
ns.LAYERS = { "", "L", "R" }
ns.SLOTS = {}
for layer, letter in ipairs(ns.LAYERS) do
	for face, at in ipairs(FACE) do
		ns.SLOTS[#ns.SLOTS + 1] = { id = letter .. at[1], glyph = at[1], key = at[2], layer = layer, face = face }
	end
end

-- You on L1 / LB (it targets friends otherwise, which this mode replaces), then
-- the party, each on its own direction
ns.MEMBERS = {
	{ unit = "player", key = "PADLSHOULDER", glyph = "LB" },
	{ unit = "party1", key = "PADDUP", glyph = "DPAD_UP" },
	{ unit = "party2", key = "PADDRIGHT", glyph = "DPAD_RIGHT" },
	{ unit = "party3", key = "PADDDOWN", glyph = "DPAD_DOWN" },
	{ unit = "party4", key = "PADDLEFT", glyph = "DPAD_LEFT" },
}

-- First ranks, for their names: a name casts the highest rank you know
ns.DEFAULTS = {
	PALADIN = { Y = 19750, B = 635, X = 1152, LY = 633, LB = 1022, LX = 1044, LA = 19752 },
}

local function set(...)
	local ids = {}
	for _, id in ipairs({ ... }) do ids[id] = true end
	return ids
end

-- The buffs shown on the party, by spell ID, every rank (this client's IDs)
ns.OATH = set(1328548)
ns.BLESSINGS = set(
	19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916, -- Might, Greater
	19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918, -- Wisdom, Greater
	20217, 25898, -- Kings, Greater
	19977, 19978, 19979, 25890, -- Light, Greater
	20911, 20912, 20913, 20914, 25899, -- Sanctuary, Greater
	1022, 5599, 10278, -- Protection
	1044, -- Freedom
	6940, 20729) -- Sacrifice

-- The keys to take. prefixes: layer -> what its trigger adds to a key
-- ("SHIFT-"), nil when nothing. filled: slot index -> true. Returns
-- slot index -> key, and { key, member }.
-- A face button is taken whole, or left to its normal job when it has no heal
-- on any layer: a press can come without the trigger's part of the key (seen
-- with L2 held in the game's gamepad mode), so its button looks at the
-- triggers itself.
function ns.Keys(prefixes, filled)
	local heals, picks = {}, {}
	for i, slot in ipairs(ns.SLOTS) do
		local prefix = slot.layer == 1 and "" or prefixes[slot.layer]
		if prefix and (filled[slot.face] or filled[slot.face + 4] or filled[slot.face + 8]) then
			heals[i] = prefix .. slot.key
		end
	end
	for i, member in ipairs(ns.MEMBERS) do
		-- (the same with a trigger held, not the action bar's button there)
		for layer = 1, #ns.LAYERS do
			local prefix = layer == 1 and "" or prefixes[layer]
			if prefix then picks[#picks + 1] = { prefix .. member.key, i } end
		end
	end
	return heals, picks
end

-- The display's place: its middle from the screen's middle, in the screen's
-- units, and its size. COVERS: how far it reaches from there at size 1.
ns.HOME = { x = 0, y = -170, scale = 1 }
ns.COVERS = { x = 334, up = 80, down = 187 }

-- Kept whole on a screen of this size
function ns.ClampPlace(x, y, scale, width, height)
	scale = math.max(0.5, math.min(2, scale))
	local mx = math.max(0, width / 2 - ns.COVERS.x * scale)
	local top = height / 2 - ns.COVERS.up * scale
	local bottom = math.min(top, ns.COVERS.down * scale - height / 2)
	return math.max(-mx, math.min(mx, x)), math.max(bottom, math.min(top, y)), scale
end

-- A name that fits under a small icon
function ns.ShortName(name) return (name:gsub("^Blessing of ", ""):gsub("^Hand of ", "")) end

-- A macro whose mouseover we make the chosen member (Snippets.SELECT)
function ns.Follows(body) return body:find("@mouseover", 1, true) or body:find("target=mouseover", 1, true) and true or false end

local WORDS = { triangle = "Y", circle = "B", cross = "A", square = "X", y = "Y", b = "B", a = "A", x = "X" }

-- "l2+circle Holy Light(Rank 3)" -> "LB", "Holy Light(Rank 3)"
function ns.ParseSlot(text)
	local word, rest = (text or ""):match("^%s*(%S+)%s*(.-)%s*$")
	if not word then return nil end
	word = word:lower()
	local trigger, button = word:match("^([lr])[2t]%+(%a+)$")
	local id = WORDS[button or word]
	if not id then return nil end
	return (trigger or ""):upper() .. id, rest ~= "" and rest or nil
end
