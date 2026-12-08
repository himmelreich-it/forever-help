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
	"SLASH_HKHOVER1", "HealKit_HoverDB", "HealKit_HoverCharDB",
	"SLASH_ECMAXDPS1",
}

read_globals = {
	-- Lua extensions in the WoW client
	"wipe",
	-- Namespaced API (Blizzard_APIDocumentationGenerated)
	"C_Container", "C_Item", "C_SpellBook", "C_Timer", "C_Secrets", "C_Spell", "C_TooltipInfo", "C_UnitAuras",
	"C_InputInterfaceStyle", "C_ActionBar",
	"Enum",
	"issecretvalue",
	"InCombatLockdown", "GetTime", "IsLoggedIn",
	"GetCursorInfo", "ClearCursor", "Constants",
	-- Legacy globals: undocumented; used by Blizzard's UI code, except
	-- GetMacroIndexByName and GetMacroBody (confirm with /dump in game)
	"CreateFrame", "UIParent", "Minimap", "GameTooltip",
	"GetCursorPosition", "STANDARD_TEXT_FONT",
	"UnitClass", "UnitLevel", "UnitIsDeadOrGhost",
	"GetNumMacros", "GetMacroIndexByName", "GetMacroBody", "CreateMacro", "EditMacro",
	"MAX_CHARACTER_MACROS", "GetMacroInfo", "ShowMacroFrame", "PickupMacro",
	"Settings", "MenuUtil",
	"hooksecurefunc",
	"GetActionInfo", "GetMacroSpell", "GamepadMainActionBarFrame",
	-- Other addons
	"HealKit", "MaxDps",
}
