-- Pure logic for EasyController_PartyTarget: no game API, loaded by the
-- offline tests.
local _, ns = ...

-- Six fixed places: you, party1 to party4 (as Easy Controller has them), then
-- the target. The target's place stays taken even when empty, so the others
-- never move.
ns.SLOTS = 6
ns.TARGET_SLOT = 6

-- The places' directions, as Easy Controller computes them (x right, y up):
-- you at the bottom, then clockwise every `n`th of a turn
function ns.Dirs(n)
	local dirs = {}
	for i = 1, n do
		local a = math.pi + (i - 1) * 2 * math.pi / n
		dirs[i] = { math.sin(a), math.cos(a) }
	end
	return dirs
end

-- The target slot's macro: the spell on the target only when it can be
-- helped, so an enemy target casts nothing (a plain spell button with
-- unit "target" could fall back to a self-cast). `cast` is Easy
-- Controller's cast name ("Holy Light(Rank 3)"); it is the spell ID number
-- when the game has no name yet, and then there is no macro.
function ns.MacroText(cast)
	if type(cast) ~= "string" or cast == "" then return nil end
	return "/cast [@target,help] " .. cast
end

-- Easy Controller's right-stick release snippet (ConsumableWheel.lua LET_GO)
-- aims a party wheel at a fixed 5 places ("party and 5"), so a flick toward
-- the 6th went to the nearest of the five: you. Returns the snippet aiming
-- at `n` places, or nil when the text isn't there (Easy Controller changed).
local FIXED = "party and 5 or"
function ns.PatchLetGo(snippet, n)
	if type(snippet) ~= "string" then return nil end
	local at = snippet:find(FIXED, 1, true)
	if not at or snippet:find(FIXED, at + 1, true) then return nil end
	return snippet:sub(1, at - 1) .. "party and " .. n .. " or" .. snippet:sub(at + #FIXED)
end

-- Easy Controller's attribute key for a party spell wheel's slot (its one page)
function ns.SlotKey(spellID, slot)
	return "ck-p" .. spellID .. "-1-" .. slot
end

function ns.CountKey(spellID)
	return "ck-p" .. spellID .. "-1-n"
end
