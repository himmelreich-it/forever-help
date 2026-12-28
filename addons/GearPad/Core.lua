-- GearPad: a controller-first equipment manager built on Blizzard's own equipment
-- sets (C_EquipmentSet), so sets stay shared with the character pane.
--
-- Forever notes behind the choices here:
--   * Gamepad navigation is Blizzard's SmartNavigation. Our window joins it through
--     ShowUIPanel / HideUIPanel: those broadcast UIParentPanelManager.ShowUIPanel /
--     HideUIPanel, and GamepadMode.FrameControlsManager picks the frame up. The window
--     has no UIPanelWindows entry, so ShowUIPanel only shows it and broadcasts; it never
--     goes through the secure panel layout (UIParentPanelManager.lua, ShowUIPanel).
--   * The frame controls manager accepts addon calls out of combat only
--     (SecureHelper:WrapFunction), so the window doesn't open in combat.
--   * Never hide the window with frame:Hide() or UISpecialFrames: the manager only
--     hears about HideUIPanel, and a silent hide leaves its focus on a hidden frame.

local ADDON, ns = ...

ns.name = ADDON
ns.title = "GearPad"

local defaults = {
	version = 1,
	bagIcons = true,
	minimap = { angle = 225, hide = false },
}

local function fill(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			fill(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

function ns.print(...)
	print("|cff66ccffGearPad|r:", ...)
end

-- Events: several handlers per event, each in pcall so one failure doesn't stop the others.
local frame = CreateFrame("Frame")
local handlers = {}
function ns.on(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		local ok, err = pcall(fn, ...)
		if not ok then ns.print("error in " .. event .. ": " .. tostring(err)) end
	end
end)

-- Parts register a start function; they run at PLAYER_LOGIN in order, each in its own pcall.
local parts = {}
function ns.part(name, start)
	parts[#parts + 1] = { name = name, start = start }
end

ns.on("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	GearPadDB = GearPadDB or {}
	fill(GearPadDB, defaults)
	ns.db = GearPadDB
end)

ns.on("PLAYER_LOGIN", function()
	for _, p in ipairs(parts) do
		local ok, err = pcall(p.start)
		if not ok then ns.print("could not start " .. p.name .. ": " .. tostring(err)) end
	end
end)

function ns.isGamepadUI()
	return C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

-- What to ask for when navigation misbehaves.
local function status()
	local yes = function(b) return b and "yes" or "no" end
	local manager = GamepadMode and GamepadMode.FrameControlsManager
	ns.print("gamepad UI: " .. yes(ns.isGamepadUI()) .. ", in combat: " .. yes(InCombatLockdown()))
	ns.print("items of your sets in your bags: " .. ns.BagIcons.count() .. ", icons on them: " .. yes(ns.db.bagIcons))
	ns.print("window shown: " .. yes(ns.Window.isShown())
		.. ", pad focus on window: " .. yes(manager and manager.focusedFrame == ns.Window.frame())
		.. ", pad cursor active: " .. yes(SmartNavigation and SmartNavigation:IsShown()))
	if ns.Window.padStuck() then ns.print(ns.Window.PAD_STUCK) end
end

SLASH_GEARPAD1 = "/gp"
SLASH_GEARPAD2 = "/gearpad"
SlashCmdList.GEARPAD = function(msg)
	msg = strtrim(msg or "")
	local command, rest = msg:match("^(%S*)%s*(.-)$")
	command = command:lower()
	if command == "status" then
		status()
	elseif command == "bags" then
		ns.db.bagIcons = not ns.db.bagIcons
		ns.BagIcons.refresh()
		ns.print("icons on set items in your bags: " .. (ns.db.bagIcons and "on" or "off"))
	elseif command == "minimap" then
		ns.db.minimap.hide = not ns.db.minimap.hide
		ns.UpdateMinimapButton()
	elseif command == "wear" then
		local set = ns.Sets.find(rest)
		if not set then
			ns.print("no set called \"" .. rest .. "\".")
			return
		end
		local ok, why = ns.Sets.wear(set.id)
		if not ok then ns.print(why) end
	elseif command == "" then
		ns.Window.toggle()
	else
		ns.print("/gp opens the window, /gp wear NAME wears a set, /gp status shows the pad state, "
			.. "/gp bags turns the set icons in your bags on or off, /gp minimap shows or hides the button")
	end
end

BINDING_HEADER_GEARPAD = "GearPad"
BINDING_NAME_GEARPAD_TOGGLE = "Open or close GearPad"
