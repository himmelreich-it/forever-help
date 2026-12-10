-- Mailbox helper (design 6.4): on the Send tab, one click attaches whole stacks for one alt, up
-- to the 12 attachment slots. You type the recipient and press Send yourself.
--
-- Forever notes:
--   * The recipient isn't filled in: the To-field format for Forever names with surnames is not
--     verified yet (/bw check, design 9), and a wrong guess could send items to a stranger.
--   * Whole stacks only: splitting a stack from code needs a free slot and waits on item locks.
--   * Attaching is PickupContainerItem + ClickSendMailItemButton, as TSM's Forever build does.

local _, ns = ...

local Mail = {}
ns.Mail = Mail

local SEND_TAB = 2

local function freeSlots()
	local n = 0
	for i = 1, ATTACHMENTS_MAX_SEND do
		if not HasSendMailItem(i) then n = n + 1 end
	end
	return n
end

-- Picks whole stacks for `want` units: stacks that fit, largest first; if that leaves a gap,
-- the smallest stack that covers it, but only when it is at most twice the gap, so a need of
-- 20 never sends a stack of 200.
function Mail.pickStacks(stacks, want)
	table.sort(stacks, function(a, b) return a.count > b.count end)
	local picked, left, used = {}, want, {}
	for i, s in ipairs(stacks) do
		if s.count <= left then
			picked[#picked + 1] = s
			used[i] = true
			left = left - s.count
		end
		if left <= 0 then break end
	end
	if left > 0 then
		for i = #stacks, 1, -1 do
			if not used[i] and stacks[i].count >= left and stacks[i].count <= 2 * left then
				picked[#picked + 1] = stacks[i]
				left = left - stacks[i].count
				break
			end
		end
	end
	return picked, math.max(left, 0)
end

function Mail.fill(key, items)
	if not MailFrame or not MailFrame:IsShown() then
		ns.print("open a mailbox first")
		return
	end
	-- Switching tabs from code runs Blizzard's gamepad focus code from addon context; the player
	-- clicks the Send tab instead.
	if MailFrame.selectedTab ~= SEND_TAB then
		ns.print("click the Send tab first, then the line again")
		return
	end
	local slots = freeSlots()
	local notes, attached = {}, 0
	for _, it in ipairs(items) do
		local picked, short = Mail.pickStacks(ns.Chars.bagStacks(it.itemID), it.count)
		local sent = 0
		for _, s in ipairs(picked) do
			if slots <= 0 then break end
			C_Container.PickupContainerItem(s.bag, s.slot)
			ClickSendMailItemButton()
			slots = slots - 1
			attached = attached + 1
			sent = sent + s.count
		end
		local name = ns.itemName(it.itemID)
		if sent ~= it.count then
			notes[#notes + 1] = ("%s: %d of %d%s"):format(name, sent, it.count,
				short > 0 and " (rest is in the bank or needs a stack split)" or (sent > it.count and " (whole stacks)" or ""))
		end
	end
	ns.print(("attached %d stack(s) for %s. Type the recipient and press Send."):format(attached, ns.Chars.displayName(key)))
	for _, n in ipairs(notes) do ns.print("  " .. n) end
	if slots <= 0 then ns.print("  mail is full: send it, then click the line again for the rest") end
end
