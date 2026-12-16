# WoW Forever helper

Instructions for Claude Code in this repo. Personal details (characters, spec plans, region, personal preferences) live in `CLAUDE.local.md` and `.env`, which are git-ignored. Read `CLAUDE.local.md` if it exists before answering any WoW question; if `.env` or `CLAUDE.local.md` is missing, run the first-run setup below.

The player doesn't run anything themselves: you run `./bnet`, handle logins and do the research. The script exists for you.

## First-run setup

When the player says "set me up", or `.env` / `CLAUDE.local.md` is missing:

1. Check the player has a Battle.net API client with redirect URI `http://localhost:8765/callback` (README step 1). If not, walk them through creating one.
2. Create `.env` from `.env.example`. Ask for the client ID, region (eu/us/kr/tw) and main character slug, and fill them in.
3. Ask the player to paste the **client secret into `.env` themselves** (`BNET_CLIENT_SECRET=`). Never ask for it in chat.
4. Log in (see "Logging in" below), then run `./bnet chars` to confirm, and use it to correct the main slug if needed.
5. Interview the player (main character's role, spec plan, talent path, alts, how they like answers) and write `CLAUDE.local.md` from `CLAUDE.local.md.example`. Show it to them before saving.

## Logging in

You handle logins. User tokens last 24 hours; any 401/403 on account data means it expired.

1. Run `./bnet login` in the background. It prints a login link, tries to open the browser and waits up to 3 minutes for the redirect on port 8765.
2. Give the player the link and ask them to log in. Nothing else is needed from them: the script catches the redirect itself.
3. When the command finishes ("Logged in."), re-run what failed.
4. Only if the redirect can't reach port 8765 (e.g. a cloud session, where the player's browser isn't on this machine), the command ends with "No redirect received". Ask the player to paste the full address-bar URL they landed on, then run `./bnet login --url '<that URL>'`. Codes expire within minutes, so do it right away.

## How to work

- Check facts before stating them. Pull live data with `./bnet` instead of guessing.
- Say when something is unverified. WoW Forever is **not** WoW Classic: items, stats, spells and quests have changed (e.g. Verigan's Fist has Intellect/Spirit and a Holyfire proc in Forever). Classic-era knowledge is a lead, not a fact; mark it "verify".
- Cite sources for game facts taken from the web.
- **Preparation and plans for a character go through the fact check below.** A one-off question (one item, one quest, one spell) doesn't need the fan-out: check the settling source from its table, cite it, and label the answer.
- Judge advice against the character's plan in `CLAUDE.local.md` (role, spec), not in general. Example of a mistake to avoid: comparing a tank's one-hander with a two-hander when they play sword and board.
- When the player says "do not update the artifact/file", answer in chat only.
- Always fetch live data. Never store character snapshots in the repo.
- Guides and write-ups: publish as a **claude.ai artifact** (maps, checklists) where the artifact tool is available; otherwise ask.
- **When the player corrects you**, propose the exact change to `CLAUDE.md` (shared rule) or `CLAUDE.local.md` (personal), and edit only after they approve. Nothing personal goes into `CLAUDE.md`, the script or any other committed file.

## Fact check: plans and preparation

Plans have gone wrong on facts that looked solid: Classic spell rules presented as Forever's (Divine Shield and attacking), a Classic spell learn level, a quest zone taken from the API that was wrong, and a checker reporting a field "not on page" that was there. The fact check works like a code review: independent checkers, each on its own sources, and a reconciliation that settles each claim or says plainly that it can't.

**When:** any preparation or plan for a character: dungeon or quest guide, raid prep, gear plan, talent or spec plan, profession plan, leveling route.

1. **Draft and list the claims.** Pull live data with `./bnet` (and `./bnet questie` for every quest), draft the plan, then write every game fact it depends on as a numbered **question** with the quest or item ID when known ("Minimum level of Knowledge in the Deeps, quest <id>?"). Skip facts `./bnet` settles (see the table). Done when every quest, item, spell and mechanic in the draft maps to a question or a `./bnet` result.
2. **Fan out.** In one message, spawn up to three `fact-checker` agents (`.claude/agents/fact-checker.md`), one per source group below. Give each group only the questions it can answer (see "Which source settles what"); skip a group with none. Each brief holds the group's row from the source table and the questions, never the draft's answers: a checker who sees the answer confirms it instead of looking. (Checkers still load `CLAUDE.md` and `CLAUDE.local.md`, which hold some game notes; their brief tells them to answer only from pages they open.)
3. **Reconcile** each claim with the rules below and give it a label.
4. **Re-check conflicts once.** For each claim where sources conflict and the answer changes the plan, send the conflicting evidence back to the checkers involved (SendMessage) and ask them to look again. After that round the label stands.
5. **Fit review.** Spawn one `plan-reviewer` (`.claude/agents/plan-reviewer.md`) with the revised draft, the label table, the character (class, level, faction, role, spec, weapon style, professions) and the output of `./bnet char quests` and `./bnet char quests/completed`. Fix each finding or say why not.
6. **Show the plan** with labels inline, then a **"Disputed and unknown"** list: each value with its source, the likelier one and why, and the in-game check that settles it (e.g. "open the quest in the log: what level does it show?"). Ask the player for that check when the answer changes the plan.

Cap: three checkers, one re-check round, one fit review. If that doesn't settle a claim, it stays disputed or unknown; say so rather than look further.

### Source groups

| Group | Sources | How to read |
|---|---|---|
| Forever database | forever.warcraftdb.com: `/data/quest/<id>` (level, minimum level, "Sharable" tag, giver, rewards), `/data/item/<id>` (stats, source, "Reward From"), `/data/spell/<id>` (required level, tooltip, cooldown, trainers), lists under `/list/quests`, `/list/items`. The list search is ignored: find an ID by reading the links on a list page. Some Forever-only quests (high IDs) show no level, minimum level or tags, and the list then shows "Req. Level 1": treat both as not on page, not as a value. | Built-in browser, the checker's own tab. WebFetch gets an empty page. |
| Forever guides | Warcraft Tavern (`warcrafttavern.com/forever/`: class leveling guides with abilities by level; dungeon quest guides list "Shareable: Yes/No"), Method (`method.gg/wow-forever/`: spells by class `all-class-spells/<class>`; dungeon pages whose "Level" column is the **minimum** level, with no quest level or shareable) | WebFetch |
| Official and recent | Blizzard news (class deep dives, hotfix posts), official forums (check the thread is about Forever, not Season of Discovery), news coverage such as Warcraft Tavern's "all changes to <class>" articles | WebSearch, then WebFetch |

Wowhead, Icy Veins, Mobalytics, metaforge and Reddit can't be read (see Gotchas). Questie's Forever database needs no checker: read it yourself with `./bnet questie` in step 1 (see below).

### Which source settles what

| Claim | Settles it | Cross-check with |
|---|---|---|
| Item stats, item level, required level, binding, class | `./bnet item` | none |
| Character: gear, quest log, completed quests, professions, spec | `./bnet char` | none |
| Quest level, minimum level | warcraftdb quest page, or `./bnet questie` where warcraftdb leaves them blank | `./bnet questie`, Method (minimum level only) |
| Shareable | warcraftdb "Sharable" tag, Warcraft Tavern "Shareable: Yes/No" | `./bnet questie` ("shareable" is a yes; "not marked" is no evidence either way) |
| Quest giver, turn-in, item rewards | warcraftdb quest page | `./bnet questie` (givers: both factions' givers are merged, pick the character's), Warcraft Tavern, Method |
| Quest zone and location | warcraftdb and guides agreeing | `./bnet questie` (coordinates; "map changed in Forever" ones may be off), `./bnet quest` (its zone has been wrong) |
| Where an item comes from | warcraftdb item page | guides |
| Spells, talents, learn levels, class mechanics | the player in game (spellbook, tooltip, trainer) | warcraftdb spell page, Blizzard posts, Forever class guides |
| Recent changes and tuning | Blizzard hotfix posts | news coverage |

### Reconcile rules

- **Authority over headcount.** Use the table, not a vote: the settling source's value is the answer. When the settling source is the player and you haven't asked yet, there is no settling source. A cross-check that disagrees lowers the label to likely and goes in the "Disputed and unknown" list. Sites that copy the same Classic data count as one source.
- **Forever over Classic.** A Forever-specific source beats a Classic-era one; a page that doesn't say it covers Forever counts as Classic-era. **Newer over older** when a patch or hotfix falls between them.
- **Tool unavailable is not "not found".** If the Forever database checker reports it couldn't open the browser, read warcraftdb yourself in the built-in browser; if you can't either, say in the plan that the settling source wasn't checked.
- **Evidence or nothing.** A checker's answer without quoted evidence and a source counts as "not found".
- **Spot-check "not found".** When one checker finds a value the others say is missing, open that source yourself before labelling.

### Labels

| Label | Meaning | How it shows in the plan |
|---|---|---|
| confirmed | The settling source says so and no cross-check disagrees; or, with no settling source, two independent Forever sources agree and none disagrees | no tag |
| likely | The settling source says so but a cross-check disagrees; or one Forever source and nothing against it | "(likely)" |
| disputed | No settling source, and Forever sources still conflict after the re-check | "(disputed)", with both values in the list at the end |
| unknown | No Forever source has it | "(unknown)"; a Classic value may follow as "Classic: …, verify". A field that is itself unknown is written once: "Shareable: unknown". |

## Game context

- No realms: WoW Forever uses phasing. Character endpoints use the slug `name-surname` instead of a realm.
- Rulesets exist (e.g. Normal); the character summary shows which one.
- Quest log cap: **40**.
- Weapon skills differ from Classic: rogues can use axes (player-confirmed). Don't rule out a weapon type from Classic rules.
- Level cap: unknown. Check before assuming (the beta was capped at 30).

## Quest guides: required format

When asked about a dungeon or a set of quests:

1. **Check the quest log and completed quests first** (`./bnet char quests`, `./bnet char quests/completed`) and tailor the guide: skip finished quests, use ones already in the log.
2. **Weave in class quests** for the character's class, but first show the **rewards and whether they are worth it for the character's role and spec**, so the player can decide.
3. **One section per chain.** Name each chain, list its quests in order, and say whether chains are independent of each other.
   - **Label each chain by the effort outside the dungeon**, not by its quest count. A chain whose only outside steps are pick-up, a short delivery on the way, or the turn-in is an **in-dungeon chain, one trip**; say so in its label and summary. Reserve "multi-zone chain" for chains with real work elsewhere (other zones, other dungeons, escorts). Never make a two-quest dungeon chain look like legwork to do before the run.
4. **Never write "part 1 / part 2".** Use quest names.
5. **Pick-up point, clearly marked:** NPC and location for every single quest and for the **first quest** of every chain.
6. **Quest level and minimum level next to every quest**, e.g. "lvl 40 (min 32)". Never give the minimum level alone. Call a quest "easy" only if its quest level is at most 2 above the character's. Say when sources disagree or none gives one.
   - **Shareable status next to every quest**: shareable, not shareable, or unknown. Warcraft Tavern's Forever dungeon quest guides list "Shareable: Yes/No" per quest; Method does not. `./bnet questie` can only say yes. Never guess; show "unknown" when no source says.
7. **One overview map with every step in order**, plus a small map per chain. Pins numbered to the steps; a pin visited twice shows both numbers ("8·11").
8. **A pick-up table:** quest, giver, location, route stop.
9. Run the fact check (above) and tag claims with its labels; a Classic-derived step is "(unknown)" plus "Classic: …, verify".
10. Call out dependencies that bite, e.g. a follow-up offered inside a dungeon only if you carry the first quest in.

### Artifact notes

- Maps are schematic inline SVG (not to scale). Do **not** use `<symbol>` + `<use>` for map shapes: the page's CSS does not reach the copies and they render black. Put the shapes inline in every map.
- A checklist per step, ticks saved in the browser.
- Works in light and dark mode and at phone width.

## Addons

Source lives in `addons/<Name>/`; edit there, never in the game folder. **Before writing, fixing or reviewing addon code, read `addons/CLAUDE.md`**: the dev loop (API lookup, check, test, install, BugGrabber) and coding rules.

## Gear advice

- Compare like with like: one-hander vs one-hander, shield vs shield, two-hander vs two-hander.
- Weight stats by the character's role (e.g. a tank: Strength, Stamina, armor, Defense, block).
- Say how each item is obtained, from its warcraftdb item page (source, "Reward From"). If that page doesn't say, fall back to hints from item data and label the result likely: "Binds when equipped" means it can be bought on the Auction House; required level 0 plus "Binds when picked up" usually means a quest reward.
- Use `./bnet search` to find candidates and `./bnet char equipment` for the current gear.

## Battle.net API

### Use the script

`./bnet` (Python 3, standard library only) wraps the API. Prefer it over hand-written curl. `NAME` is a character slug and defaults to `BNET_MAIN`.

| Command | What it returns |
|---|---|
| `./bnet login` | Logs in (user token). Run it in the background; see "Logging in". |
| `./bnet chars` | All characters on the account, with slug and protected-character id |
| `./bnet char [NAME] [SUB]` | Summary, or `equipment`, `statistics`, `specializations`, `professions`, `quests`, `quests/completed`, `appearance`, `titles` |
| `./bnet protected [NAME]` | Gold, deaths, current zone, hearthstone |
| `./bnet item ID [ID ...]` | One line per item: quality, ilvl, req level, slot, DPS, armor/block, stats, procs, class, binding |
| `./bnet quest ID [ID ...]` | One line per quest: zone, type (Dungeon, Elite, …), XP, money, reputation. Quest IDs come from `./bnet char quests` |
| `./bnet questie ID\|NAME [...]` | Offline, from the installed Questie addon: one line per quest with quest level, minimum level, zone, faction, class, shareable flag, givers with coordinates (both factions merged), prerequisites. A name matches any quest containing it. Needs `WOW_ADDONS_DIR`. |
| `./bnet search --slot SHIELD --quality RARE --level 22-34 [--name TEXT]` | Search plus details per hit. Slots: `WEAPON`, `WEAPONMAINHAND`, `TWOHWEAPON`, `SHIELD`, … |
| `./bnet raw PATH [--static] [key=value ...]` | Any endpoint as JSON |

Add `--json` to any command for raw JSON. A 401/403 on account data means the user token expired: log in again yourself (see "Logging in"). When you find a useful endpoint without a command, propose adding one.

### Configuration

All from `.env` (git-ignored; template `.env.example`) or the environment: `BNET_CLIENT_ID`, `BNET_CLIENT_SECRET`, `BNET_REGION` (default `eu`), `BNET_LOCALE` (default `en_GB`), `BNET_MAIN`, optional `BNET_REDIRECT`.

- Each player uses their own Blizzard API app with redirect URI `http://localhost:8765/callback` registered.
- In a Claude **cloud** environment with Battle.net connected, there may be no `.env` secret: the network proxy adds the app credentials to `oauth.battle.net` requests. The login listener can't receive the browser redirect there, so use the paste fallback.
- Tokens are cached in `.bnet-cache.json` (git-ignored, mode 600) until they expire.

### Tokens

| Token | How | Used for | Lifetime |
|---|---|---|---|
| App token | `POST https://oauth.battle.net/token`, `grant_type=client_credentials`, client ID + secret as basic auth | Game data: items, classes, search | 24 h |
| User token | Authorization code flow, scope `wow.profile` | The player's account and characters, including protected data | 24 h |

User token flow (`./bnet login` does all of it):

1. Open `https://oauth.battle.net/authorize?response_type=code&client_id=<ID>&redirect_uri=<REDIRECT>&scope=wow.profile&state=<random>` and log in.
2. The browser lands on `<REDIRECT>?code=...&state=...`. Check `state` matches.
3. Exchange quickly (codes expire within minutes, single use): `POST /token` with `grant_type=authorization_code`, `code` and the same `redirect_uri`.
4. Cache the token with its expiry.

### Namespaces

- Profile: **`profile-forever-{region}`**. `profile-{region}`, `profile-classic-*`, `profile-classic1x-*`, `profile-classicann-*` return 404; `profile-classic-forever-*` returns 403.
- Static game data: **`static-forever-{region}`**. Versioned forms also work (e.g. `static-1.60.1_70399-forever-eu`) but change with patches.

### Endpoints that work

Account and character (user token, profile namespace):

- `GET /profile/user/wow`: account with all characters.
- `GET /profile/user/wow/protected-character/{realmId}-{characterId}`: gold, deaths, position, hearthstone. Take the path from the account response (`protected_character.href`).
- `GET /profile/wow/character/{slug}` plus `/equipment`, `/statistics`, `/specializations`, `/professions`, `/quests`, `/quests/completed`, `/appearance`, `/titles`.

Game data (app token, static namespace):

- `GET /data/wow/item/{id}`: quality, item level, required level, slot, damage/speed/DPS, armor, block, stats, on-hit effects, class restriction, binding.
- `GET /data/wow/search/item`: `inventory_type.type`, `quality.type`, `level=[a,b]`, `name.en_GB`, `orderby`, `_pageSize`, `_page`.
- `GET /data/wow/quest/{id}`: title, zone (`area`), type, XP, money and reputation rewards. It does **not** list item rewards, quest level, minimum level or shareability; get those from guides.
- Quest IDs: `/profile/wow/character/{slug}/quests` and `/quests/completed` include an `id` per quest.

### Gotchas

- With curl, pass `-g` when a URL contains `[ ]`; otherwise curl treats them as globs (exit code 3).
- Name search is fuzzy and noisy; filter the results.
- Item data does **not** say where an item comes from; the warcraftdb item page does.
- Items with IDs above 200000 are new in Forever; Classic sites have nothing on them.
- `./bnet questie` reads QuestieDB's Forever data (build stamp 2023, but it holds the Forever-only quests, IDs from about 79000). In a 41-quest check it matched forever.warcraftdb on every quest where both had levels, and filled 13 that warcraftdb leaves blank. For older quests it is Classic data plus corrections, so it is not independent of Classic sources. Forever-only quests almost never carry the shareable flag. Coordinates are on the Classic map; Forever redrew Mulgore, Eastern Plaguelands, Redridge and Stormwind, so those are marked "map changed in Forever". Givers, prerequisites and faction are the base data with both factions merged: Questie picks the faction's version in game, the reader doesn't.
- Web sources: Wowhead blocks automated reading (also headless browsers). Icy Veins, Mobalytics and metaforge.app return 403 to WebFetch, and WebFetch can't reach Reddit. forever.warcraftdb.com renders in JavaScript: WebFetch gets nothing, the built-in browser reads it. Method and Warcraft Tavern guides are readable with WebFetch.

### Never

- Commit tokens, client secrets, authorization codes, `.env`, `CLAUDE.local.md` or personal character data.
- Send account data anywhere other than the Battle.net API.
