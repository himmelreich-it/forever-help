local t = require("testlib")
local ns = t.load("HealKit_Hover", "Parse.lua", "Snippets.lua")

-- the client refuses a snippet with braces or "function" anywhere in its text
for _, name in ipairs({ "ENTER", "HIDE", "CLICK" }) do
	local body = ns[name]
	t.eq(type(body), "string", name .. " exists")
	t.eq(body:match("[{}]"), nil, name .. " has no braces")
	t.eq(body:match("function"), nil, name .. " has no 'function'")
end
t.eq(ns.UNIT_MARK:match("[%p%s]"), nil, "mark is plain letters (safe as a gsub pattern)")
t.eq(ns.ENTER:find(ns.UNIT_MARK, 1, true) ~= nil, true, "ENTER swaps the mark")

t.done()
