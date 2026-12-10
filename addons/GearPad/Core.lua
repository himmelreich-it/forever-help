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

local function isGamepadUI()
	return C_InputInterfaceStyle.GetCurrentStyle() == Enum.InputDeviceInterfaceType.Gamepad
end

-- What the test build needs to know when navigation misbehaves.
local function status()
	local yes = function(b) return b and "yes" or "no" end
	local manager = GamepadMode and GamepadMode.FrameControlsManager
	ns.print("gamepad UI: " .. yes(isGamepadUI()) .. ", in combat: " .. yes(InCombatLockdown()))
	ns.print("window shown: " .. yes(ns.Window.isShown())
		.. ", pad focus on window: " .. yes(manager and manager.focusedFrame == ns.Window.frame())
		.. ", pad cursor active: " .. yes(SmartNavigation and SmartNavigation:IsShown()))
end

SLASH_GEARPAD1 = "/gp"
SLASH_GEARPAD2 = "/gearpad"
SlashCmdList.GEARPAD = function(msg)
	msg = strtrim(msg or ""):lower()
	if msg == "status" then
		status()
	elseif msg == "minimap" then
		ns.db.minimap.hide = not ns.db.minimap.hide
		ns.UpdateMinimapButton()
	elseif msg == "" then
		ns.Window.toggle()
	else
		ns.print("/gp opens the window, /gp status shows the pad state, /gp minimap shows or hides the button")
	end
end

BINDING_HEADER_GEARPAD = "GearPad"
BINDING_NAME_GEARPAD_TOGGLE = "Open or close GearPad"
