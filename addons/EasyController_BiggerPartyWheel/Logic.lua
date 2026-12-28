-- Pure logic for EasyController_BiggerPartyWheel: no game API, loaded by the
-- offline tests.
local _, ns = ...

ns.MIN_SCALE, ns.MAX_SCALE, ns.STEP = 1, 2.5, 0.1

-- Easy Controller's PARTY_MARGIN: how far the wheel reaches from its middle
-- at its own size (radius 62, half a 38 portrait, 16 for the name)
ns.MARGIN = 62 + 38 / 2 + 16

-- The wheel's middle along one axis, moved in just enough for a wheel
-- `scale` times as big to stay on a screen `size` long (as Easy Controller
-- does at its own size). A screen too small for it: left as it is.
function ns.Clamp(at, size, scale)
	local margin = ns.MARGIN * scale
	if size <= 2 * margin then return at end
	return math.floor(math.min(math.max(at, margin), size - margin) + 0.5)
end

-- "/ecwheel 1.8" or "/ecwheel 180" (percent) -> 1.8, kept within the limits
function ns.ParseScale(text)
	local n = tonumber((tostring(text or ""):gsub("%%", "")))
	if not n or n ~= n then return nil end
	if n >= 10 then n = n / 100 end
	n = math.min(math.max(n, ns.MIN_SCALE), ns.MAX_SCALE)
	return math.floor(n * 10 + 0.5) / 10
end
