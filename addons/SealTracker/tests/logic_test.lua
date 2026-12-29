local t = require("testlib")
local ns = t.load("SealTracker", "Logic.lua")
local function warn(...) return { ns.Warning(...) } end

t.eq(warn(false, false), {}, "no Seal out of combat: quiet")
t.eq(warn(false, true, 2), {}, "ending out of combat: quiet")
t.eq(warn(true, false), { "none" }, "fighting without one")
t.eq(warn(true, true, 5.1), {}, "more than 5 s left")
t.eq(warn(true, true, 5), { "soon", 5 }, "5 s left")
t.eq(warn(true, true, 0.2), { "soon", 1 }, "the last second")
t.eq(warn(true, true, nil), {}, "a Seal that never ends")
t.done()
