# Tinker Forever

For every item in your bags and bank, Tinker Forever says what to do with it:

- **Level**: a profession of yours or an alt's needs it in the next 75 skill points.
- **Craft**: it makes something that sells at a profit, now or after learning a recipe.
- **Sell**: post it on the AH; otherwise vendor or keep it.

It shows the answer as a small icon on the bag slot (green arrow, hammer, coin), as a few lines in the item tooltip, and on a to-do list: mail to alts, post on the AH, craft, and learn a recipe. At the mailbox, a click on an alt's line attaches the stacks; you type the name and press Send.

## Needs

SkillUp Forever (recipes and who knows what), Auctionator (AH prices), TradeSkillMaster with its desktop app and AppHelper (region sales per day), and Bagnon or BagPad for bag icons. It loads without them and says once at login what is missing.

Alts take part once you have logged in on them. Open each profession window once per character so the addon knows which recipes it has; the to-do list reminds you.

## Commands

| Command | What it does |
|---|---|
| `/tf` | Toggle the to-do list (also the minimap button and a key binding) |
| `/tf check` | The in-game checks: saved data, skill cap, bag hooks, SkillUp, TSM, Auctionator |
| `/tf log` | Errors from the addons it reads, with their versions |
| `/tf debug <itemID or shift-click>` | The full calculation for one item |
| `/tf reset` | Clear the caches and recompute |
| `/tf settings` | The settings panel (thresholds, icons, auto-open, alts, secondary professions) |

## How it decides

1. **Level first.** For each profession of each character in your group (same faction and ruleset), it plans the cheapest route over the next 75 skill points, using SkillUp's recipe colours. Items you already own count at their sell value, so your own materials win the route. Each character covers its own need first; the rest goes to the alts with the largest shortfall.
2. **Craft next.** A recipe counts when it makes at least 50 silver and 20 % per craft and its output sells at least once a day. It takes at most three days of the output's sales; the rest falls through.
3. **Sell the rest** when AH proceeds beat the vendor and it sells at least once every five days.

All numbers are settings. Two switches narrow it down: turn off **Suggest alts** to plan for the current character only (no alts' levelling, crafts or mail), and **Suggest secondary professions** to leave out Cooking, First Aid and Fishing. Licence: GPL-3.0-or-later (see `LICENSE`).
