-- Your talents: { { name, rank, text } }, those with a point in them, from the
-- game's talent tables. Empty when it doesn't say.
local _, ns = ...

-- The text as the talent window shows it, at your rank: the spell's own
-- description is always the first rank's (Spiritual Focus 5/5 said 14%)
local function textAt(entryID, rank, spell)
	local data = C_TooltipInfo.GetTraitEntry(entryID, rank)
	local parts = {}
	for _, line in ipairs(data and data.lines or {}) do
		if line.leftText and not issecretvalue(line.leftText) then parts[#parts + 1] = line.leftText end
	end
	local text = table.concat(parts, " ")
	return text ~= "" and text or C_Spell.GetSpellDescription(spell)
end

local function ranked(config, node)
	local info = C_Traits.GetNodeInfo(config, node)
	if not info or (info.currentRank or 0) < 1 or not info.activeEntry then return nil end
	local entry = C_Traits.GetEntryInfo(config, info.activeEntry.entryID)
	local definition = entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
	local spell = definition and definition.spellID
	if not spell then return nil end
	return { name = C_Spell.GetSpellName(spell), rank = info.currentRank,
		text = textAt(info.activeEntry.entryID, info.currentRank, spell), id = spell }
end

function ns.ReadTalents()
	local list = {}
	local config = C_ClassTalents.GetActiveConfigID()
	local info = config and C_Traits.GetConfigInfo(config)
	for _, tree in ipairs(info and info.treeIDs or {}) do
		for _, node in ipairs(C_Traits.GetTreeNodes(tree)) do
			list[#list + 1] = ranked(config, node)
		end
	end
	return list
end
