-- EasyController_PartyTarget: adds your current target to Easy Controller's
-- party spell wheel ("wheel:party:<spell>"), as a sixth fixed place.
--
-- Easy Controller keeps the wheel's members in file locals
-- (ConsumableWheel.lua: PARTY_UNITS, five units), so this hooks what it
-- exposes on ControllerKeyboard.ConsumableWheel:
-- * PARTY_DIRS is the same table its Build() reads at PLAYER_LOGIN for the
--   portraits and the secure aim ("ck-pdx-<i>"). We rewrite it in place to
--   six directions at load time, before that build.
-- * StoreParty(id) writes the wheel's slots as attributes. After it, we add
--   slot 6 the same way: kind "cmd" (its secure code turns that into a macro
--   button) with "/cast [@target,help] <spell>", unit "target" (its secure
--   code shows the button only when UnitExists(unit)).
-- * Target changes while the wheel is open: redrawn (its buttons too, out of
--   combat; in combat the game freezes them until the wheel opens again).
-- * An enemy target: its portrait greyed, and the macro casts nothing.
-- * The right stick's release: Easy Controller aims it at 5 places; its
--   snippet is re-wrapped to aim at 6 (else a flick at the target hit you).
-- Relies on Easy Controller 1.29.x internals: an update may break it; the
-- checks below then turn this addon off with a chat message.
local _, ns = ...

local PREFIX = "|cff33ff99EC PartyTarget|r: "
local function say(text) print(PREFIX .. text) end

local CK = _G.ControllerKeyboard
local W = CK and CK.ConsumableWheel
if not (W and type(W.PARTY_DIRS) == "table" and #W.PARTY_DIRS == 5 and W.StoreParty and W.PaintParty
	and W.ApplyPage and W.isParty and W.Build and CK.Mapping and CK.Mapping.SpellCast) then
	say("Easy Controller changed; target slot off. Tell Claude.")
	return
end
if W.frame then
	say("loaded after Easy Controller built its wheels: /reload to add the target slot.")
	return
end

for i, d in ipairs(ns.Dirs(ns.SLOTS)) do W.PARTY_DIRS[i] = d end

-- The right stick's release (ControllerKeyboardWheelLetGo) aims at a fixed 5
-- places in Easy Controller's secure code, so a flick at the target cast on
-- you. Its wrapped snippet is taken off and put back aiming at all six, once
-- Build() has made it (out of combat: Build only runs then).
local function patchLetGo()
	local button = _G.ControllerKeyboardWheelLetGo
	if not button or InCombatLockdown() then
		say("couldn't fix the stick's aim; the target place works with A only. Tell Claude.")
		return
	end
	local header, pre, post = SecureHandlerUnwrapScript(button, "OnClick")
	local patched = ns.PatchLetGo(pre, ns.SLOTS)
	if not patched then
		say("Easy Controller's stick code changed; the target place works with A only. Tell Claude.")
	end
	SecureHandlerWrapScript(button, "OnClick", header, patched or pre, post)
end

local build = W.Build
function W:Build(...)
	local had = self.frame
	build(self, ...)
	if not had and self.frame then patchLetGo() end
end

local storeParty = W.StoreParty
function W:StoreParty(id)
	storeParty(self, id)
	local wheel = self.frame
	local pages = self.lists and self.lists["p" .. id]
	local list = pages and pages[1]
	if not (wheel and list) or InCombatLockdown() then return end
	local text = ns.MacroText(CK.Mapping.SpellCast(id))
	if not text then return end
	-- Lua side (tooltip, range, health, name): a spell on the target
	list[ns.TARGET_SLOT] = { kind = "spell", id = id, unit = "target", party = true }
	local key = ns.SlotKey(id, ns.TARGET_SLOT)
	wheel:SetAttribute(key .. "-t", "cmd")
	wheel:SetAttribute(key, text)
	wheel:SetAttribute(key .. "-u", "target")
	wheel:SetAttribute(ns.CountKey(id), ns.SLOTS)
end

-- After Easy Controller's drawing: the target's portrait hidden when its
-- button is (target changed in combat), greyed when it can't be helped
local function fixTarget(self)
	local seg = self.pview and self.pview.members and self.pview.members[ns.TARGET_SLOT]
	local button = self.buttons and self.buttons[ns.TARGET_SLOT]
	if not (seg and button and seg.slot:IsShown()) then return end
	if not button:IsShown() then
		seg.slot:Hide()
		seg.label:Hide()
		seg.hp:Hide()
		if seg.ring then seg.ring:Hide() end
		return
	end
	if UnitExists("target") and not UnitCanAssist("player", "target") then
		seg.slot.icon:SetDesaturated(true)
	end
end

local paintParty = W.PaintParty
function W:PaintParty(...)
	paintParty(self, ...)
	pcall(fixTarget, self)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:SetScript("OnEvent", function()
	local wheel = W.frame
	if not (wheel and wheel:IsShown() and W.isParty(wheel:GetAttribute("wheel"))) then return end
	if not InCombatLockdown() then W:ApplyPage() end
	W:Paint()
end)
