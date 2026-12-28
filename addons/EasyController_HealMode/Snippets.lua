-- The secure code, run by the game in combat too. The game refuses a snippet
-- holding a brace or the word for a Lua routine, comments included; the
-- offline test looks for both. `owner` is the header (Secure.lua).
local _, ns = ...

-- Member `i` becomes the one every heal goes to
local SELECT = [[
	local practice = owner:GetAttribute("practice")
	local unit = owner:GetAttribute("unit" .. i)
	if practice or UnitExists(unit) then
		owner:SetAttribute("sel", i)
		for n = 1, 4 do
			local heal, to = owner:GetFrameRef("heal" .. n), practice and "player" or unit
			heal:SetAttribute("unit", to)
			-- (a macro's mouseover is the chosen member)
			for k = 1, 3 do
				local body = heal:GetAttribute("body" .. k)
				if body then
					body = gsub(gsub(body, "@mouseover", "@" .. to), "target=mouseover", "target=" .. to)
					heal:SetAttribute("*macrotext" .. k, body)
				end
			end
		end
	end
]]

-- The face buttons: a click of ours, or the game action on it, which only a key
-- binding can run. A press can come without the trigger's part of its key, so
-- while a trigger is held the plain key does what is on that layer.
local FACES = [[
	local layer = tonumber(owner:GetAttribute("layer")) or 1
	for n = 1, 12 do
		local key = owner:GetAttribute("healkey" .. n)
		if key then
			local command = owner:GetAttribute("command" .. (n > 4 and n or n + 4 * (layer - 1)))
			if command then
				owner:SetBinding(true, key, command)
			else
				owner:SetBindingClick(true, key, "EasyController_HealMode" .. ((n - 1) % 4 + 1), "LeftButton")
			end
		end
	end
]]

-- (owner is not named when the header itself runs it)
local BIND = "owner:ClearBindings()\n" .. FACES .. [[
	for n = 1, 15 do
		local key = owner:GetAttribute("pickkey" .. n)
		if key then
			owner:SetBindingClick(true, key, "EasyController_HealModePick", owner:GetAttribute("pickto" .. n))
		end
	end
]]

ns.Snippets = {
	-- The D-pad and L1: the member's number comes as the click's button
	PICK = [[
		local i = tonumber(button)
		if not i then return false end
		]] .. SELECT .. [[
		owner:CallMethod("Refresh")
		return false
	]],
	-- On and off
	TOGGLE = [[
		if owner:GetAttribute("on") then
			owner:SetAttribute("on", nil)
			owner:ClearBindings()
		else
			local i = owner:GetAttribute("sel") or 1
			if not owner:GetAttribute("practice") and not UnitExists(owner:GetAttribute("unit" .. i)) then i = 1 end
			]] .. SELECT .. BIND .. [[
			owner:SetAttribute("on", true)
		end
		owner:CallMethod("Refresh")
		return false
	]],
	-- A face button. Alone, with L2 or with R2: read from the pad, or from the
	-- modifier each adds; the click's button then says which of its spells. (The pad
	-- state lists its buttons from 1.) Only on somebody who is there (with nobody, the game could cast
	-- it on you), and in practice only what may be practised
	HEAL = [[
		local state = GetGamePadState()
		local pad = state and state.buttons
		local layer, how = 1, ""
		for n = 2, 3 do
			local index, mod = owner:GetAttribute("index" .. n), owner:GetAttribute("mod" .. n)
			local held = pad and index and pad[index]
			local shifted = (mod == "SHIFT-" and IsShiftKeyDown()) or (mod == "CTRL-" and IsControlKeyDown())
				or (mod == "ALT-" and IsAltKeyDown())
			if layer == 1 and (held or shifted) then
				layer = n
				how = held and "held" or "modifier"
			end
		end
		local i = self:GetAttribute("face") + 4 * (layer - 1)
		owner:CallMethod("Pressed", i, how)
		if not self:GetAttribute("filled" .. i) or self:GetAttribute("blocked" .. i) then return false end
		if self:GetAttribute("free" .. i) then
			-- a macro: its own conditions say who
		elseif not owner:GetAttribute("practice") and not UnitExists(self:GetAttribute("unit") or "none") then
			return false
		end
		return (layer == 2 and "RightButton") or (layer == 3 and "MiddleButton") or "LeftButton"
	]],
	-- A trigger pressed or let go, as the modifier it adds
	LAYER = [[
		local owner = self
		owner:SetAttribute("layer", newstate)
		if owner:GetAttribute("on") then
		]] .. FACES .. [[
		end
	]],
	-- Out of combat, run on the header: the keys, or the choice, once more
	REBIND = "local owner = self\n" .. BIND,
	RESELECT = [[
		local owner = self
		local i = owner:GetAttribute("sel") or 1
		if not owner:GetAttribute("practice") and not UnitExists(owner:GetAttribute("unit" .. i)) then i = 1 end
	]] .. SELECT,
}
