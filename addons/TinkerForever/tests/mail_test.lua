local t = require("testlib")
local ns = t.load("TinkerForever", "Mail.lua")
local pick = ns.Mail.pickStacks

local function counts(list)
	local out = {}
	for i, s in ipairs(list) do out[i] = s.count end
	return out
end

local p, short = pick({ { count = 20 }, { count = 15 }, { count = 5 } }, 22)
t.eq({ counts(p), short }, { { 20 }, 2 }, "a stack of 5 would be more than twice the gap of 2: left short")
p, short = pick({ { count = 20 }, { count = 15 }, { count = 5 } }, 25)
t.eq({ counts(p), short }, { { 20, 5 }, 0 }, "exact with two stacks")
p, short = pick({ { count = 35 } }, 20)
t.eq({ counts(p), short }, { { 35 }, 0 }, "one stack of 35 for 20 (under twice the gap)")
p, short = pick({ { count = 200 }, { count = 15 } }, 20)
t.eq({ counts(p), short }, { { 15 }, 5 }, "never a stack of 200 for 20")
p, short = pick({}, 10)
t.eq({ counts(p), short }, { {}, 10 }, "nothing in the bags")

t.done()
