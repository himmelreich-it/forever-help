-- The herb list as a section of the objective tracker, like SkillUp Forever's "Profession reagents":
-- "Alchemy to 150", then "have/need Herb" per herb, missing ones first, done ones greyed below.
-- The tracker's own header button folds it.
--
-- Forever notes:
--   * Built with ForeverCore.TrackerSection.Create, the shared section API SkillUp Forever embeds
--     (global ForeverCore). It makes a Blizzard ObjectiveTrackerModuleTemplate section and attaches
--     it to the same column SkillUp's section sits in, so both look and behave alike.
--   * ForeverCore can appear after our PLAYER_LOGIN (it waits for combat to end), so we retry for
--     a minute; without it the small floating panel (Window.lua) is used instead, docked under
--     Questie's tracker. When SkillUp isn't loaded at all, the panel is used at once.
--   * An empty layout is how a section hides (SkillUp does the same), so hiding is "draw nothing".

local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local module
local RETRY_EVERY, RETRY_FOR = 2, 60

local ModuleMixin = { headerText = "Herbs" }

function ModuleMixin:LayoutContents()
	if not ns.db.shown then return end
	local complete = OBJECTIVE_TRACKER_COLOR.Complete
	local block = self:GetBlock("alchemy")
	local state, err = ns.compute()
	if not state then
		block:SetHeader("Alchemy herbs")
		block:AddObjective("error", err)
		return self:LayoutBlock(block)
	end
	block:SetHeader(("Alchemy to %d"):format(state.plan.to))
	if ns.bankStatus() then block:AddObjective("bank", "Bank not counted (/herbs check)") end
	if #state.plan.steps == 0 then
		block:AddObjective("reached", "Target reached", nil, nil, nil, complete)
		return self:LayoutBlock(block)
	end
	local done = {}
	for _, r in ipairs(state.rows) do
		if r.kind == "herb" then
			local text = ("%d/%d %s"):format(r.have, r.need, r.name)
			if r.missing > 0 then
				block:AddObjective(r.id, text)
			else
				done[#done + 1] = { r.id, text }
			end
		end
	end
	for _, d in ipairs(done) do block:AddObjective(d[1], d[2], nil, nil, nil, complete) end
	return self:LayoutBlock(block)
end

local function available()
	local core = ForeverCore
	return type(core) == "table" and type(core.TrackerSection) == "table"
		and type(core.TrackerSection.Create) == "function"
end

-- True when the tracker section exists; the floating panel is not used then.
function Tracker.active()
	return module ~= nil
end

function Tracker.refresh()
	if module then module:MarkDirty() end
end

local function create()
	module = ForeverCore.TrackerSection.Create("AlchemyHerbsObjectiveTracker", ModuleMixin, {
		header = ModuleMixin.headerText,
		onUnattached = function()
			ns.print("couldn't add the herb list to the objective tracker; using the small panel instead.")
			module = nil
			Tracker.gaveUp = true
			ns.applyShown()
		end,
	})
	if not module then Tracker.gaveUp = true end -- no objective tracker or host: the panel instead
	ns.applyShown()
end

ns.part("tracker", function()
	-- Without SkillUp there is no ForeverCore to wait for: use the panel straight away.
	if not C_AddOns.IsAddOnLoaded("SkillUpForever") then
		Tracker.gaveUp = true
		ns.applyShown()
		return
	end
	local waited = 0
	local function try()
		if available() then
			create()
		elseif waited < RETRY_FOR then
			waited = waited + RETRY_EVERY
			C_Timer.After(RETRY_EVERY, try)
		else
			Tracker.gaveUp = true
			ns.applyShown()
		end
	end
	try()
end)
