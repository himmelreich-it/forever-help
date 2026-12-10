-- Pure logic for EasyController_MaxDps: no game API, loaded by the offline tests.
local _, ns = ...

-- The buttons of a gamepad action bar (GamepadActionBarTemplate in
-- Blizzard_GamepadActionBars/ActionBarTemplates.xml): two groups of four,
-- with parentKeys ActionButton1-4 in each group.
ns.BUTTON_KEYS = {}
for _, group in ipairs({ "Left", "Right" }) do
	for i = 1, 4 do
		ns.BUTTON_KEYS[#ns.BUTTON_KEYS + 1] = { group = group, button = "ActionButton" .. i }
	end
end

-- Bars we never list: the possess bar shows pet actions, not action-bar slots.
ns.SKIP_BARS = { possessBar = true }

-- What an action slot holds, as MaxDps needs it.
-- actionType, id: GetActionInfo(slot). getMacroSpell: GetMacroSpell.
-- Returns "spell", spellID; "item"; or nil (nothing MaxDps can glow).
function ns.SpellForAction(actionType, id, getMacroSpell)
	if id == nil then return nil end
	if actionType == "spell" then
		return "spell", id
	elseif actionType == "macro" then
		local spellID = getMacroSpell(id)
		if spellID then return "spell", spellID end
	elseif actionType == "item" then
		return "item"
	end
	return nil
end

-- "/ecmaxdps test Sinister Strike" -> "test", "Sinister Strike"
function ns.ParseCommand(msg)
	msg = (msg or ""):match("^%s*(.-)%s*$")
	local cmd, rest = msg:match("^(%S+)%s*(.*)$")
	if not cmd then return "", "" end
	return cmd:lower(), rest
end
