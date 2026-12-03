-- Pure tooltip parsing, kept apart from the game API so tests/ can run it
-- offline.

local _, ns = ...

-- Reads "Use: Restores X to Y health/mana." lines. Returns
-- { health = avg, mana = avg } (either may be missing), or nil when no line
-- matches. Restore-over-time lines (food, drink) don't count.
function ns.ParseRestores(lines)
	local found
	for _, text in ipairs(lines) do
		local line = text:lower()
		if line:find("^use:") and line:find("restores") and not line:find(" over ") and not line:find("seated") then
			local lo, hi, what = line:match("restores (%d+) to (%d+) (.-)%.")
			if not lo then
				lo, what = line:match("restores (%d+) (.-)%.")
				hi = lo
			end
			if lo then
				local amount = (tonumber(lo) + tonumber(hi)) / 2
				found = found or {}
				if what:find("health") then found.health = amount end
				if what:find("mana") then found.mana = amount end
			end
		end
	end
	return found
end
