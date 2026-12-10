-- Which characters and professions take part, from the settings (pure: no game API).
-- Chars.group() passes every candidate through here, so Level, Craft, the mail list and the
-- "open X once" reminders all follow the same two toggles.

local _, ns = ...

local Group = {}
ns.Group = Group

-- Secondary professions by skill line: Cooking, First Aid, Fishing. Poisons (40) is a rogue
-- class skill, not a secondary profession, so it stays.
Group.SECONDARY = { [185] = true, [129] = true, [356] = true }

-- candidates: [key] = saved character record (same faction and ruleset, me included).
-- Returns [key] = record, or a shallow copy with the secondary professions left out. The saved
-- records are never changed, so turning a toggle back on restores everything.
function Group.filter(candidates, myKey, settings)
	local out = {}
	for key, c in pairs(candidates) do
		if key == myKey or settings.useAlts ~= false then
			if settings.useSecondary == false then
				local copy = {}
				for k, v in pairs(c) do copy[k] = v end
				copy.professions = {}
				for sl, p in pairs(c.professions or {}) do
					if not Group.SECONDARY[sl] then copy.professions[sl] = p end
				end
				c = copy
			end
			out[key] = c
		end
	end
	return out
end
