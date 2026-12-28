-- The game's group window (and HealKit's) out of sight while healing mode is
-- on. In a fight an addon may not hide those frames, and setting their alpha
-- taints the game's gamepad code (ImprovedForever found that out), so an
-- animation of ours draws them see-through: their own settings are untouched.
local _, ns = ...

local FRAMES = { "PartyFrame", "HealKitParty" }
local holder
local fades = {}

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

function ns.HideGroupWindow(hide)
	for _, name in ipairs(FRAMES) do
		local region = _G[name]
		if region and (hide or fades[name]) then
			fades[name] = fades[name] or fade(region)
			local playing = fades[name]:IsPlaying()
			if hide and not playing then fades[name]:Play() elseif playing and not hide then fades[name]:Stop() end
		end
	end
end
