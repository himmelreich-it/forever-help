-- What a button can hold, and the lists to pick it from. In db.spells:
--   a spell's name (its highest rank), "Name(Rank 2)" or a spell ID;
--   "macro:<name>"; "cmd:<binding>", one of the game's key bindings.
local _, ns = ...

local COMMAND_ICON = 134400 -- the question mark

-- The kind and the rest: "macro", "Name" / "cmd", "JUMP" / "spell", the spell
function ns.Kind(value)
	if type(value) == "string" then
		local kind, rest = value:match("^(%a+):(.+)$")
		if kind == "macro" or kind == "cmd" then return kind, rest end
	end
	return "spell", value
end

local function commandName(command)
	local name = GetBindingName(command)
	return name ~= "" and name ~= command and name or _G["BINDING_NAME_" .. command] or command
end

local function commandIcon(command)
	local M = ns.CK.Mapping
	return M.ActionIcon and M:ActionIcon("cmd:" .. command) or COMMAND_ICON
end

-- What to show and run for a button's content: { name, icon, rank } with id
-- (a spell), macro (its text) or command; nil when it isn't there (now)
function ns.Resolve(value)
	local kind, rest = ns.Kind(value)
	if kind == "macro" then
		local name, icon, body = GetMacroInfo(rest)
		return name and { name = name, icon = icon, macro = body or "" } or nil
	elseif kind == "cmd" then
		return { name = commandName(rest), icon = commandIcon(rest), command = rest }
	end
	local info = value and C_Spell.GetSpellInfo(value)
	if not info then return nil end
	local ranked = type(value) == "number" or value:find("(", 1, true)
	local subtext = ranked and C_Spell.GetSpellSubtext(info.spellID)
	return { id = info.spellID, name = info.name, icon = info.iconID, rank = subtext and subtext:match("%d+"), spell = value }
end

---------------------------------------------------------------------------
-- The lists: { header = text } and { value, name, icon, note }
---------------------------------------------------------------------------
-- Those for an ally first: what this mode is for
local function spells()
	local allies, others = {}, {}
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
			local item = C_SpellBook.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Player)
			if item and item.spellID and item.itemType == Enum.SpellBookItemType.Spell and not item.isPassive and not item.isOffSpec
				and not info.shouldHide then
				local spell = C_Spell.GetSpellInfo(item.spellID)
				local rank = C_Spell.GetSpellSubtext(item.spellID)
				if rank == "" then rank = nil end
				-- (by name: the next rank you learn takes over by itself)
				local best = spell and C_Spell.GetSpellInfo(spell.name)
				local value = item.spellID
				if best and best.spellID == item.spellID then value = spell.name end
				local ally = C_Spell.IsSpellHelpful(item.spellID) and spell and spell.maxRange ~= 0
				local list = ally and allies or others
				list[#list + 1] = { value = value, name = item.name, icon = item.iconID, note = rank }
			end
		end
	end
	return { { "For the party", allies }, { "Your other spells", others } }
end

local function macros()
	local account, own = GetNumMacros()
	local mine, all = {}, {}
	local function add(list, i)
		local name, icon, body = GetMacroInfo(i)
		if not name then return end
		local follows = body and ns.Follows(body)
		list[#list + 1] = { value = "macro:" .. name, name = name, icon = icon, note = follows and "on the chosen member" or nil }
	end
	for i = 1, own do add(mine, Constants.MacroConsts.MAX_ACCOUNT_MACROS + i) end
	for i = 1, account do add(all, i) end
	return { { "This character's", mine }, { "All characters'", all } }
end

local function actions()
	local groups, at = {}, {}
	for i = 1, GetNumBindings() do
		local command, category = GetBinding(i)
		if command and command ~= "" and not command:find("^HEADER_") and not command:find("^CLICK ") then
			local title = category and _G[category]
			title = type(title) == "string" and title or category or "Other"
			if not at[title] then
				at[title] = {}
				groups[#groups + 1] = { title, at[title] }
			end
			local list = at[title]
			list[#list + 1] = { value = "cmd:" .. command, name = commandName(command), icon = commandIcon(command) }
		end
	end
	return groups
end

ns.TABS = { { "Spells", spells }, { "Macros", macros }, { "Game actions", actions } }

function ns.List(tab)
	local list = {}
	for _, group in ipairs(ns.TABS[tab][2]()) do
		if #group[2] > 0 then
			list[#list + 1] = { header = group[1] }
			for _, entry in ipairs(group[2]) do list[#list + 1] = entry end
		end
	end
	return list
end
