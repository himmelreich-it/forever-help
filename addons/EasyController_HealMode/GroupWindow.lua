-- What healing mode takes the place of, out of sight while it is on: the group
-- window (the game's and HealKit's) and the controller's action bar, which
-- still lit up on L1 / R1 as if the mode were off.
-- In a fight an addon may not hide those frames, and setting their alpha
-- taints the game's gamepad code (ImprovedForever found that out), so an
-- animation of ours draws them see-through: their own settings are untouched.
local _, ns = ...

local holder
local fades = {} -- frame -> its animation

local function fade(region)
	holder = holder or CreateFrame("Frame")
	local group = holder:CreateAnimationGroup()
	local alpha = group:CreateAnimation("Alpha")
	alpha:SetTarget(region)
	alpha:SetFromAlpha(0)
	alpha:SetToAlpha(0)
	alpha:SetDuration(3600)
	group:SetLooping("REPEAT")
	return group
end

local function hideFrame(region, hide)
	if not region or not (hide or fades[region]) then return end
	fades[region] = fades[region] or fade(region)
	local playing = fades[region]:IsPlaying()
	if hide and not playing then fades[region]:Play() elseif playing and not hide then fades[region]:Stop() end
end

function ns.HideGroupWindow(hide)
	hideFrame(_G.PartyFrame, hide)
	hideFrame(_G.HealKitParty, hide)
end

-- The game's bar and its list of button hints, and what Easy Controller draws
-- around the bar (the paddles) and over it (the held triggers' buttons). Those two
-- it makes when first needed, so they are looked up each time.
function ns.HideController(hide)
	local CK = ns.CK
	hideFrame(_G.GamepadMainActionBarFrame, hide)
	hideFrame(_G.GamepadPersistentInputLegend, hide)
	hideFrame(CK.Paddles and CK.Paddles.frame, hide)
	local view = CK.Toggle and CK.Toggle.view
	hideFrame(view, hide)
	-- (the glow at a held trigger's icon hangs on the screen, not on the view)
	for _, halo in ipairs(view and view.halos or {}) do
		hideFrame(halo.back, hide)
		hideFrame(halo.front, hide)
	end
end
