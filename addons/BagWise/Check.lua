-- /bw check: the in-game checks from design 9 in one command, so the player runs one thing and
-- pastes or screenshots the output.

local _, ns = ...

local Check = {}
ns.Check = Check

local function yes(b) return b and "|cff00ff00yes|r" or "|cffff4040NO|r" end

-- A login counter: it must keep going up across full client restarts (SavedVariables survive).
ns.part("check", function()
	ns.db.check = ns.db.check or { logins = 0 }
	ns.db.check.logins = ns.db.check.logins + 1
	ns.db.check.lastLogin = time()
end)

function Check.run()
	local p = ns.print
	local D = ns.Deps
	p("--- check ---")
	p("1 saved data: logins recorded", ns.db.check and ns.db.check.logins or 0,
		"(quit the client fully, start again, /bw check: this number must go up)")
	local me, key = ns.Chars.me()
	p("  character key:", tostring(key), "faction:", me and tostring(me.faction), "ruleset:", me and tostring(me.ruleset))
	p("  ruleset enums present:", yes(Enum.GameRule and Enum.GameRule.PvPRuleset ~= nil),
		yes(Enum.GameRule and Enum.GameRule.HardcoreRuleset ~= nil), yes(Enum.GameRule and Enum.GameRule.RPRuleset ~= nil))
	local group = ns.Chars.group() or {}
	local names = {}
	for k in pairs(group) do names[#names + 1] = ns.Chars.displayName(k) end
	table.sort(names)
	p("  group:", table.concat(names, ", "))

	local base = C_TradeSkillUI.GetBaseProfessionInfo()
	if base and (base.maxSkillLevel or 0) > 0 then
		p("2 skill cap:", base.professionName, base.skillLevel, "/", base.maxSkillLevel)
	else
		p("2 skill cap: open a profession window and run /bw check again")
	end
	for sl, pr in pairs(me and me.professions or {}) do
		p(("  %s (%d): %d/%d, opened: %s"):format(pr.name or "?", sl, pr.rank or 0, pr.maxRank or 0, yes(pr.scannedAt)))
	end

	p("3 mail names: send a test mail to an alt by first name, then by name + surname; tell Claude which arrived")

	local bagnon = D.get("Bagnon.Item")
	p("4 bags:", D.bagAddon() or "Blizzard bags",
		"| Bagnon.Item.Update:", yes(type(bagnon) == "table" and type(bagnon.Update) == "function"),
		"| combined bags UpdateItems:", yes(ContainerFrameCombinedBags and ContainerFrameCombinedBags.UpdateItems ~= nil),
		"| BankPanel:", yes(BankPanel and BankPanel.RefreshAllItemsForSelectedTab ~= nil),
		"| BagPad bank window:", yes(type(D.get("BagPad.BankWindow.UpdateFocus")) == "function"))

	local plan = me and me.herbPlan
	p("5 AlchemyHerbs:", yes(D.hasAlchemyHerbs()), "plan:", plan and ("Alchemy %d -> %d"):format(plan.from, plan.to) or "none")
	p("  SkillUp (Craft only):", yes(D.hasSkillUp()), "recipes loaded:", ns.Recipes.count, "ready:", yes(ns.Recipes.ready),
		"chance bonus:", ns.Recipes.bonus)
	if me and key and ns.Recipes.ready then
		for sl, pr in pairs(me.professions) do
			for _, id in ipairs(ns.Recipes.forSkillLine(sl)) do
				local r = ns.Recipes.get(id)
				if r.skill and ns.Recipes.knows(key, id) and r.skill.grey > (pr.rank or 0) then
					p(("  %s at your %d: orange %d, yellow %d, green %d, grey %d. Does the window's colour match?"):format(
						ns.recipeName(id), pr.rank or 0, r.skill.orange, r.skill.yellow, r.skill.green, r.skill.grey))
					break
				end
			end
		end
	end

	local A = ns.Auctions
	p("6 own auctions: pending", A.pendingCount(), "| results logged", #ns.db.auctions.log,
		"| this session: owned lists read", A.counts.snapshots, "events", A.counts.events, "notifications", A.counts.notes)
	p("  open the AH: 'owned lists read' must go up. Post something, then /bw check again: pending goes up")
	p("  auction mail in the last inbox read:", #A.lastMails, #A.lastMails == 0 and "(open a mailbox first)" or "")
	for _, m in ipairs(A.lastMails) do
		p(("    %s: %d %s, arrived %s, %s"):format(m.kind, m.qty, m.name, date("%d %b %H:%M", m.at),
			m.matched and "recorded" or "no matching auction in the log"))
	end
	p("7 Auctionator:", yes(D.hasAuctionator()), "search from code:",
		yes(type(D.get("Auctionator.API.v1.MultiSearchExact")) == "function"))
	local lp = D.call("Auctionator.API.v1.GetAuctionPriceByItemID", "BagWise", 2589)
	local age = D.call("Auctionator.API.v1.GetAuctionAgeByItemID", "BagWise", 2589)
	p("  Linen Cloth:", lp and ns.money(lp) or "no price", "age (days):", tostring(age))
	local h = D.method("Auctionator.Database", "GetPriceHistory", "2589")
	p("  price history:", yes(D.hasAuctionatorHistory()), "Linen Cloth days:", type(h) == "table" and #h or "none")
	p("  demand ready:", yes(ns.Engine.demandReady), "| /bw log for errors")
end
