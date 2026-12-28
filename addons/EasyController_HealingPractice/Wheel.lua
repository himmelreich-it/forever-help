-- The practice side of Easy Controller's party spell wheel.
--
-- Why it is built this way:
-- - Easy Controller's secure code hides a member whose unit doesn't exist, so
--   while practising every place of a healing spell's wheel is given the unit
--   "player": all five show, and every heal really goes to you. Attributes on
--   the wheel only, changed out of combat; its secure code is left alone.
-- - Which place was used is read in the slot button's PreClick, before the
--   cast starts (UNIT_SPELLCAST_SENT comes from within the click).
-- - A party spell that isn't a heal of a known amount (Lay on Hands, Blessing
--   of Protection, Divine Intervention...) must not be spent on practice: its
--   wheel doesn't open ("-total" 0, which Easy Controller reads as empty).
-- - Easy Controller skips writing an attribute it believes unchanged, so
--   giving the wheel back can't be left to its StoreParty: every value is
--   kept here before it is changed, and put back.
-- - PLAYER_REGEN_DISABLED comes just before the game locks attributes, so the
--   wheel is given back in time when a real fight starts (Core.lua).
-- - The drawing (rings, health, names) is painted over after Easy
--   Controller's own, and after EasyController_BiggerPartyWheel's.
local _, ns = ...

local PLACES = 5
local Wheel = {}
ns.Wheel = Wheel

local W -- Easy Controller's wheels, once checked
local saved = {} -- attribute -> { value } while practising
local spells -- spell ID -> true (a heal) / false (blocked), while practising
local touched = {} -- spell IDs whose wheel is still to be given back

-- Whether Easy Controller still has the parts we use
function Wheel.Check()
	local CK = _G.ControllerKeyboard
	W = CK and CK.ConsumableWheel
	return W and W.isParty and W.StoreParty and W.PaintParty and W.RangeParty and W.TrackParty and W.ApplyPage
		and W.PageItems and W.Paint and true or false
end

-- The party spells on your buttons: { spell ID, ... }
function Wheel.Spells()
	local list, seen = {}, {}
	for _, toggle in pairs(W and W.partyToggles or {}) do
		local id = toggle.ckSpell
		if id and not seen[id] then
			seen[id] = true
			list[#list + 1] = id
		end
	end
	return list
end

local function change(name, value)
	if not saved[name] then saved[name] = { value = W.frame:GetAttribute(name) } end
	W.frame:SetAttribute(name, value)
end

local function redirect(id)
	if InCombatLockdown() then return end
	touched[id] = true
	if not spells[id] then
		change("ck-p" .. id .. "-total", 0)
		return
	end
	local key = "ck-p" .. id .. "-1-"
	for i = 1, PLACES do change(key .. i .. "-u", "player") end
	-- (EasyController_PartyTarget's sixth place: your real target)
	change(key .. (PLACES + 1) .. "-t", nil)
	local list = {}
	for i = 1, PLACES do list[i] = { kind = "spell", id = id, unit = "player", party = true } end
	W.lists["p" .. id] = { list }
end

-- An open wheel's buttons and drawing follow at once
local function refresh()
	if W.frame:IsShown() and W.isParty(W.frame:GetAttribute("wheel")) then
		if not InCombatLockdown() then W:ApplyPage() end
		W:Paint()
	end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local HP_GREEN, HP_YELLOW, HP_RED = { 0.2, 1, 0.2 }, { 1, 0.85, 0.1 }, { 1, 0.15, 0.15 }
function ns.HealthColor(share)
	local from, to, t
	if share >= 0.5 then
		from, to, t = HP_YELLOW, HP_GREEN, (share - 0.5) * 2
	else
		from, to, t = HP_RED, HP_YELLOW, share * 2
	end
	return from[1] + (to[1] - from[1]) * t, from[2] + (to[2] - from[2]) * t, from[3] + (to[3] - from[3]) * t
end

local function paintMember(seg, member)
	local share = member.hp / member.max
	local color = RAID_CLASS_COLORS[member.class]
	local hr, hg, hb = ns.HealthColor(share)
	local look = _G.EasyController_BiggerPartyWheelDB
	local r, g, b = hr, hg, hb
	if look and look.classRing then r, g, b = color.r, color.g, color.b end

	seg.label:SetText(member.name)
	if member.dead then seg.label:SetTextColor(0.5, 0.5, 0.5) else seg.label:SetTextColor(color.r, color.g, color.b) end
	seg.hp:SetText(member.dead and "Dead" or math.ceil(share * 100) .. "%")
	if member.dead then seg.hp:SetTextColor(0.6, 0.6, 0.6) else seg.hp:SetTextColor(hr, hg, hb) end
	seg.hp:Show()
	if seg.slot.icon:IsShown() then
		seg.slot.icon:SetAtlas(GetClassAtlas(member.class:lower()))
		seg.slot.icon:SetDesaturated(member.dead and true or false)
	end
	local ring = seg.ring
	if ring and ring:IsShown() then
		for n, arc in ipairs(ring.arcs) do
			arc:SetVertexColor(r, g, b, share > (n - 1) / #ring.arcs and 1 or 0)
		end
	end
	-- EasyController_BiggerPartyWheel's health fill
	local fill = seg.bpwFill
	if fill and fill:IsShown() then
		fill:SetValue(share)
		fill:GetStatusBarTexture():SetVertexColor(r, g, b)
	end
end

local drawnAt, drawnVersion
local function paint(self, now)
	local fight = ns.fight
	if not (spells and fight and self.pview) then return end
	if not now and self.rangedAt == drawnAt and fight.version == drawnVersion then return end
	drawnAt, drawnVersion = self.rangedAt, fight.version
	for i, seg in ipairs(self.pview.members) do
		if fight.members[i] and seg.slot:IsShown() then paintMember(seg, fight.members[i]) end
	end
end

local function nameAimed(self)
	local member = spells and ns.fight and self.aimed and ns.fight.members[self.aimed]
	if member then self.pview.count:SetText(member.name .. (member.role == "tank" and " (tank)" or "")) end
end

---------------------------------------------------------------------------
-- On and off
---------------------------------------------------------------------------
local hooked = false
local function hook()
	if hooked then return end
	hooked = true
	hooksecurefunc(W, "StoreParty", function(_, id)
		if not spells then return end
		-- (a spell put on a button meanwhile: judged now)
		if spells[id] == nil then spells[id] = ns.IsHeal(id) end
		redirect(id)
	end)
	hooksecurefunc(W, "RangeParty", paint)
	hooksecurefunc(W, "TrackParty", nameAimed)
	for i = 1, PLACES do
		W.buttons[i]:HookScript("PreClick", function()
			if spells and W.isParty(W.frame:GetAttribute("wheel")) then ns.PlaceUsed(i) end
		end)
	end
end

-- heals: spell ID -> true for each party spell to practise with; every other
-- one doesn't open. Out of combat only.
function Wheel.On(heals)
	if InCombatLockdown() or not W.frame then return false end
	hook()
	spells = {}
	for _, id in ipairs(Wheel.Spells()) do
		spells[id] = heals[id] and true or false
		redirect(id)
	end
	refresh()
	return true
end

-- The wheel as it was. False when the game has it locked: call it again.
function Wheel.Off()
	if not spells and not next(saved) then return true end
	spells = nil
	if InCombatLockdown() then
		refresh()
		return false
	end
	for name, was in pairs(saved) do W.frame:SetAttribute(name, was.value) end
	wipe(saved)
	-- Its Lua side again: the real members
	for id in pairs(touched) do W:StoreParty(id) end
	wipe(touched)
	refresh()
	return true
end
