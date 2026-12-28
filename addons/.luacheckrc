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
	"BagWiseDB", "SLASH_BAGWISE1", "SLASH_BAGWISE2",
	"BINDING_HEADER_BAGWISE", "BINDING_NAME_BAGWISE_TOGGLE",
	"SLASH_HKHOVER1", "HealKit_HoverDB", "HealKit_HoverCharDB",
	"SLASH_ECMAXDPS1",
	"GearPadDB", "SLASH_GEARPAD1", "SLASH_GEARPAD2", "BINDING_HEADER_GEARPAD", "BINDING_NAME_GEARPAD_TOGGLE",
	"SLASH_PALLYASSIST1", "SLASH_PALLYASSIST2",
	"PallyAssistDB",
	"AlchemyHerbsDB", "AlchemyHerbsCharDB", "SLASH_ALCHEMYHERBS1", "AlchemyHerbsAPI",
	"BlessingsUponYou_SelfDB", "SLASH_BUPSELF1",
	"EasyController_BiggerPartyWheelDB", "SLASH_ECWHEEL1",
	"EasyController_HealingPracticeDB", "SLASH_ECPRACTICE1",
	"EasyController_HealModeDB", "EasyController_HealModeAPI", "SLASH_ECHEAL1",
}

read_globals = {
	-- Lua extensions in the WoW client
	"wipe",
	-- Namespaced API (Blizzard_APIDocumentationGenerated)
	"C_Container", "C_Item", "C_SpellBook", "C_Timer", "C_Secrets", "C_Spell", "C_TooltipInfo", "C_UnitAuras",
	"C_InputInterfaceStyle", "C_ActionBar", "C_AddOns", "C_GameRules", "C_TradeSkillUI", "C_AuctionHouse",
	"C_CurveUtil",
	"Enum",
	"issecretvalue",
	"InCombatLockdown", "GetTime", "IsLoggedIn",
	"GetCursorInfo", "ClearCursor", "Constants",
	-- PallyAssist
	"UnitHealthPercent", "UnitGroupRolesAssigned",
	-- EasyController_PartyTarget (Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua)
	"SecureHandlerWrapScript", "SecureHandlerUnwrapScript",
	-- EasyController_BiggerPartyWheel (ClassColors.lua, Blizzard_Settings_Shared, Blizzard_CombatAudioAlerts)
	"RAID_CLASS_COLORS", "MinimalSliderWithSteppersMixin", "UnitIsConnected", "CreateColor",
	-- EasyController_HealingPractice (UnitDocumentation.lua, PlayerScriptDocumentation.lua, SharedConstants.lua)
	"C_ClassTalents", "C_Traits", "ClearOverrideBindings", "SetOverrideBindingClick", "UnitHealthMax", "UnitPower", "UnitPowerMax", "GetSpellCritChance", "GetClassAtlas",
	-- EasyController_HealMode (SecureHandlers.lua, CVarScriptsDocumentation.lua, GamepadActionBars and others)
	"SecureHandlerExecute", "SecureHandlerSetFrameRef", "C_CVar", "C_GamePad", "GetBindingAction",
	"UnitGroupRolesAssignedEnum", "BagPad", "NUM_BAG_SLOTS", "PlaySound", "SOUNDKIT", "UnitPowerPercent", "IsInInstance", "C_ChatInfo", "AuraContainerSortMethod",
	"LE_PARTY_CATEGORY_INSTANCE", "LE_GAME_ERR_OUT_OF_MANA", "GetBinding", "GetNumBindings", "GetBindingName", "RegisterStateDriver", "GamepadGroupLootRollFrame",
	"IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown",
	-- BlessingsUponYou_Self (UnitIsUnit: called by Blizzard_Calendar and others)
	"UnitIsUnit",
	-- Legacy globals: undocumented; used by Blizzard's UI code, except
	-- GetMacroIndexByName and GetMacroBody (confirm with /dump in game)
	"CreateFrame", "UIParent", "Minimap", "GameTooltip",
	"GetCursorPosition", "STANDARD_TEXT_FONT",
	"UnitClass", "UnitLevel", "UnitIsDeadOrGhost", "UnitExists", "UnitCanAssist",
	"IsInGroup", "IsInRaid", "GetNumGroupMembers",
	"GetNumMacros", "GetMacroIndexByName", "GetMacroBody", "CreateMacro", "EditMacro",
	-- BagWise: all called by Blizzard's Forever UI code
	"time", "date", "hooksecurefunc", "UnitName", "UnitGUID", "UnitFactionGroup", "GetNormalizedRealmName",
	"GetProfessions", "GetProfessionInfo", "GetMerchantNumItems", "GetMerchantItemID",
	"TooltipDataProcessor", "Settings", "UISpecialFrames",
	"ContainerFrameCombinedBags", "ContainerFrameContainer", "BankPanel", "BankFrame", "AuctionHouseFrame", "EventRegistry",
	"MailFrame", "ClickSendMailItemButton", "HasSendMailItem", "ATTACHMENTS_MAX_SEND",
	"GetInboxNumItems", "GetInboxHeaderInfo", "GetInboxInvoiceInfo", "GetInboxItem", "HasInboxItem", "ATTACHMENTS_MAX_RECEIVE",
	"AUCTION_EXPIRED_MAIL_SUBJECT", -- a client string, not in the UI source; TSM's Forever build reads it
	"MAX_CHARACTER_MACROS", "GetMacroInfo", "ShowMacroFrame", "PickupMacro",
	"MenuUtil",
	"GetActionInfo", "GetMacroSpell", "GamepadMainActionBarFrame",
	-- GearPad: all called by Blizzard's Forever UI code
	"ShowUIPanel", "HideUIPanel", "GamepadMode", "SmartNavigation", "strtrim",
	"C_EquipmentSet", "C_PaperDollInfo", "GetInventoryItemTexture", "UnitCastingInfo",
	-- AlchemyHerbs (BankDocumentation.lua, PlayerScriptDocumentation.lua)
	"ReagentsFromBankAllowed",
	-- BagPad's public API (BagPad/Data/BrokerAPI.lua, version 2)
	"BagPadAPI",
	-- ForeverCore (embedded in SkillUp Forever, Libs/ForeverCore/Expose.lua) and the objective tracker
	-- colours it lays sections out with (Blizzard_ObjectiveTrackerShared.lua)
	"ForeverCore", "OBJECTIVE_TRACKER_COLOR",
	-- Other addons
	"HealKit", "MaxDps",
}
