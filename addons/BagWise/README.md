# BagWise

For every item in your bags and bank, BagWise says what to do with it:

- **Level**: a profession of yours or an alt's needs it in the next 75 skill points.
- **Craft**: it makes something that sells at a profit, now or after learning a recipe.
- **Sell**: post it on the AH; otherwise vendor or keep it.

It shows the answer as a small icon on the bag slot (green arrow, hammer, coin), as a few lines in the item tooltip, and on a to-do list: mail to alts, post on the AH, craft, and learn a recipe. At the mailbox, a click on an alt's line attaches the stacks; you type the name and press Send.

## Needs

SkillUp Forever (recipes and who knows what), Auctionator (AH prices and price history), and Bagnon or BagPad for bag icons. It loads without them and says once at login what is missing. TradeSkillMaster is not used: it breaks the gamepad UI, and its sales per day are region estimates that can't tell a sale from an expired auction.

## Your own sales

BagWise records what happens to every auction you post, on every character: sold, expired, cancelled, or unknown (it vanished after its end time while you were away, so it could be either). Sold and expired decide Craft and Sell, counted in units, so a stack of potions that sold half counts half. Each AH visit refreshes it; the sold and expired messages count while you're online anywhere. The records hold no character names, only item, units, unit price, times, outcome, faction and ruleset.

Alts take part once you have logged in on them. Open each profession window once per character so the addon knows which recipes it has; the to-do list reminds you.

## Commands

| Command | What it does |
|---|---|
| `/bw` | Toggle the to-do list (also the minimap button and a key binding) |
| `/bw check` | The in-game checks: saved data, skill cap, bag hooks, SkillUp, your auction log, Auctionator |
| `/bw log` | Errors from the addons it reads, with their versions |
| `/bw debug <itemID or shift-click>` | The full calculation for one item |
| `/bw reset` | Clear the caches and recompute |
| `/bw settings` | The settings panel (thresholds, icons, auto-open, alts, secondary professions) |

## How it decides

1. **Level first.** For each profession of each character in your group (same faction and ruleset), it plans the cheapest route over the next 75 skill points, using SkillUp's recipe colours. Items you already own count at their sell value, so your own materials win the route. Each character covers its own need first; the rest goes to the alts with the largest shortfall.
2. **Craft next.** A recipe counts when it makes at least 50 silver and 20 % per craft, valued at the lower of the output's latest price and its median low over the last week. How many: with fewer than 3 of your auctions of the output finished, a trial batch of 2 crafts; once there is history, none if under 50 % of its units sold, else what you sold in the last 7 days. What you have listed now counts against that. The rest falls through.
3. **Sell the rest** when AH proceeds beat the vendor, unless your own auctions of it sold under 25 %.

All numbers are settings. Two switches narrow it down: turn off **Suggest alts** to plan for the current character only (no alts' levelling, crafts or mail), and **Suggest secondary professions** to leave out Cooking, First Aid and Fishing. Licence: GPL-3.0-or-later (see `LICENSE`).
