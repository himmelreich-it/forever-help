-- RF Toggle: a hidden secure button that casts Righteous Fury when it is off
-- and cancels it when it is on. Macro: /click RFToggleButton
-- Secure attributes can't change in combat, so the button flips mode only
-- out of combat (it catches up as soon as combat ends).

local SPELL = "Righteous Fury"
local btn = CreateFrame("Button", "RFToggleButton", UIParent, "SecureActionButtonTemplate")
btn:Hide()

-- /click from a macro sends a single click (key up unless told otherwise), so
-- accept both; one /click is still one action.
btn:RegisterForClicks("AnyUp", "AnyDown")
-- Default action until the first buff check succeeds.
btn:SetAttribute("type", "spell")
btn:SetAttribute("spell", SPELL)
btn:SetAttribute("unit", "player")
-- Modern clients drop clicks whose up/down state doesn't match
-- ActionButtonUseKeyDown; /click sends key up, so act on key up.
btn:SetAttribute("useOnKeyDown", false)

local function isSecret(v)
	return issecretvalue and issecretvalue(v)
end

-- true / false, or nil when the client won't tell us (secret auras).
local function hasRF()
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if get then
		for i = 1, 80 do
			local ok, aura = pcall(get, "player", i, "HELPFUL")
			if not ok or isSecret(aura) then return nil end
			if type(aura) ~= "table" then return false end
			if isSecret(aura.name) then return nil end
			if aura.name == SPELL then return true end
		end
		return false
	end
	for i = 1, 40 do
		local name = UnitBuff("player", i)
		if not name then return false end
		if name == SPELL then return true end
	end
	return false
end

local mode = "spell"
local function update()
	if InCombatLockdown() then return end
	local on = hasRF()
	if on == nil then return end
	local want = on and "cancelaura" or "spell"
	if want == mode then return end
	btn:SetAttribute("type", want)
	btn:SetAttribute("spell", SPELL)
	mode = want
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterUnitEvent("UNIT_AURA", "player")
ev:SetScript("OnEvent", update)

btn:HookScript("OnClick", function(_, button, isDown)
	if RFToggleDebug then
		print("RF Toggle: clicked", button, isDown, "type=" .. tostring(btn:GetAttribute("type")), "buff seen=" .. tostring(hasRF()))
	end
end)

SLASH_RFTOGGLE1 = "/rft"
SlashCmdList.RFTOGGLE = function(msg)
	if msg == "debug" then
		RFToggleDebug = not RFToggleDebug
		print("RF Toggle: click debug " .. (RFToggleDebug and "on" or "off"))
		return
	end
	update()
	print("RF Toggle: buff seen=" .. tostring(hasRF()) .. ", type=" .. tostring(btn:GetAttribute("type"))
		.. ", spell=" .. tostring(btn:GetAttribute("spell"))
		.. ", combat=" .. tostring(InCombatLockdown()))
end
