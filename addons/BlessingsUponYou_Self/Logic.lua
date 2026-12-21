-- Pure logic for BlessingsUponYou_Self: no game API, loaded by the offline tests.

local _, ns = ...

-- The blessings you can put on yourself, by key. Salvation is left out: it only
-- matters next to other players. Greater names count as the same blessing.
ns.BLESSINGS = {
	MIGHT = { name = "Blessing of Might", greater = "Greater Blessing of Might" },
	KINGS = { name = "Blessing of Kings", greater = "Greater Blessing of Kings" },
	WISDOM = { name = "Blessing of Wisdom", greater = "Greater Blessing of Wisdom" },
	LIGHT = { name = "Blessing of Light", greater = "Greater Blessing of Light" },
	SANCTUARY = { name = "Blessing of Sanctuary", greater = "Greater Blessing of Sanctuary" },
}

-- Might first: the most damage for a paladin who hits things. Change it with /bupself order.
ns.DEFAULT_ORDER = { "MIGHT", "KINGS", "WISDOM", "LIGHT" }

-- Same fading rule as Blessings Upon You: under 10% of the duration left, never under a minute.
local REFRESH_FRACTION, REFRESH_MIN = 0.10, 60

local byName = {}
for key, b in pairs(ns.BLESSINGS) do
	byName[b.name] = key
	byName[b.greater] = key
end

-- Blessing key for an aura name, or nil.
function ns.KeyOf(name)
	return byName[name]
end

function ns.IsFading(aura, now)
	local exp = aura.expirationTime
	if not exp or exp <= 0 then return false end -- permanent or unknown
	local threshold = math.max(REFRESH_MIN, (aura.duration or 0) * REFRESH_FRACTION)
	return exp - now <= threshold
end

--[[
	Which blessing to cast on yourself, or nil for none.
	  have   { [key] = { fromMe = bool, expirationTime = n, duration = n } }: blessings on you
	  order  list of keys, best first
	  known  { [key] = true } for blessings in your spellbook
	One blessing per paladin per target: if yours is on you, only a fading one
	is recast. Otherwise the first in order that you know and don't have yet.
]]
function ns.SelfPick(have, order, known, now)
	for key, h in pairs(have) do
		if h.fromMe then
			if ns.IsFading(h, now) and known[key] then return key end
			return nil
		end
	end
	for _, key in ipairs(order) do
		if known[key] and not have[key] then return key end
	end
	return nil
end

-- Parse "/bupself order might kings" into { "MIGHT", "KINGS" }; nil and the bad word when one isn't a blessing.
function ns.ParseOrder(text)
	local order, seen = {}, {}
	for word in text:gmatch("%a+") do
		local key = word:upper()
		if not ns.BLESSINGS[key] then return nil, word end
		if not seen[key] then
			seen[key] = true
			order[#order + 1] = key
		end
	end
	if #order == 0 then return nil, "" end
	return order
end

-- Runs in the secure environment before Blessings Upon You's own snippet (which still
-- blocks the key in combat and takes the mouseover first). With no target, or one you
-- can't help (an enemy, a neutral mob), it switches to the "-self" attributes, which
-- point at you. No braces and no f-word allowed in here (RestrictedExecution.lua).
ns.SNIPPET = [[
	if self:GetAttribute("spell-self") and SecureCmdOptionParse("[@target,noexists][@target,nohelp] self") then
		return "self"
	end
]]
