-- luacheck config for the addons in this folder. Run via addons/check.
-- read_globals is the allow-list of game API we use. Add a name only after
-- checking it exists in the Forever UI source (addons/ui-source); see
-- addons/CLAUDE.md.

std = "lua51"
max_line_length = 140
exclude_files = { "*/tests/**" }

-- Our own globals: SavedVariables, slash commands, secure button names.
globals = {
	"SlashCmdList",
	"SLASH_BESTPOTION1",
	"SLASH_RFTOGGLE1",
	"SLASH_SEALTRACKER1", "SLASH_SEALTRACKER2",
	"SealTrackerDB",
	"SLASH_PALLYASSIST1", "SLASH_PALLYASSIST2",
	"PallyAssistDB",
}

read_globals = {
	-- Lua extensions in the WoW client
	"wipe",
	-- Namespaced API (Blizzard_APIDocumentationGenerated)
	"C_Container", "C_CurveUtil", "C_Item", "C_Timer", "C_Secrets", "C_Spell", "C_TooltipInfo", "C_UnitAuras",
	"Enum",
	"issecretvalue",
	"InCombatLockdown", "GetTime",
	"UnitHealthPercent", "UnitGroupRolesAssigned", "UnitName", "UnitExists",
	-- Legacy globals: undocumented; used by Blizzard's UI code, except
	-- GetMacroIndexByName and GetMacroBody (confirm with /dump in game)
	"CreateFrame", "UIParent", "Minimap", "GameTooltip",
	"GetCursorPosition", "STANDARD_TEXT_FONT",
	"UnitClass", "UnitLevel", "UnitIsDeadOrGhost",
	"IsInGroup", "IsInRaid", "GetNumGroupMembers",
	"GetNumMacros", "GetMacroIndexByName", "GetMacroBody", "CreateMacro", "EditMacro",
	"MAX_CHARACTER_MACROS",
}
