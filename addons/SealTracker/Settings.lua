-- The settings, in the game's own Options > AddOns. Everything that changes
-- one (slash command, minimap button) goes through ns.Set, so the page and the
-- frames always agree.

local _, ns = ...

local category
local settings = {}

local function add(key, tbl, name, default, tooltip)
	local s = Settings.RegisterAddOnSetting(category, "SealTracker_" .. key, key, tbl, "boolean", name, default)
	s:SetValueChangedCallback(function() ns.Apply() end)
	settings[key] = s
	Settings.CreateCheckbox(category, s, tooltip)
end

function ns.CreateSettings()
	local db, defaults = SealTrackerDB, ns.defaults
	category = Settings.RegisterVerticalLayoutCategory("Seal Tracker")
	add("on", db, "Seal Tracker on", defaults.on, "Off: no warnings at all.")
	add("countdown", db, "Countdown", defaults.countdown,
		"In combat: counts down the last 5 seconds of your Seal, then flashes NO SEAL.")
	add("edge", db, "Golden frame", defaults.edge, "The screen's edge glows gold while you fight without a Seal.")
	add("locked", db, "Lock the countdown", defaults.locked, "Turn off to drag it to its place.")
	add("hide", db.minimap, "Hide the minimap button", defaults.minimap.hide, "/seal opens these settings too.")
	Settings.RegisterAddOnCategory(category)
end

function ns.Set(key, value) settings[key]:SetValue(value) end

function ns.OpenSettings()
	if InCombatLockdown() then
		print("Seal Tracker: the settings open out of combat only")
		return
	end
	Settings.OpenToCategory(category:GetID())
end
