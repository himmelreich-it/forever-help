-- Pure logic for Seal Tracker: no game API, loaded by the offline tests.
local _, ns = ...

ns.WARN_SECONDS = 5 -- warn this long before the Seal runs out

-- What to warn about: "soon" and the seconds to show, "none" (fighting
-- without a Seal), or nil. left: nil for a Seal that never ends.
function ns.Warning(inCombat, hasSeal, left)
	if not inCombat then return nil end
	if not hasSeal then return "none" end
	if left and left <= ns.WARN_SECONDS then return "soon", math.ceil(left) end
	return nil
end
