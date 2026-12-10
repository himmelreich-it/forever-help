# WoW Forever helper

Open a Claude Code session in this repo and ask about your WoW Forever character in plain language. Claude does the work: it logs in to the Battle.net API, reads your live character data, researches quests and gear, and builds guides with routes and maps.

Examples:

- "Make me a quest guide for Blackfathom Deeps."
- "Which shields and one-handers are upgrades for me right now?"
- "What's left in my quest log for Redridge?"

## Getting started

1. **Create a Battle.net API client** (one time; Claude can't do this for you). Go to https://develop.battle.net/access/clients, create a client and add the redirect URI `http://localhost:8765/callback`.
2. **Start Claude Code in this folder** and say "set me up".

Claude takes it from there: it creates the config, asks for your region and main character, tells you where to put the client secret, logs you in through your browser and writes a personal notes file with your characters and plans. Logins last 24 hours; Claude renews them when needed.

## Your data stays local

`.env` (API credentials), `CLAUDE.local.md` (your characters and plans) and the token cache are git-ignored. Don't commit them.

## What's in the repo

- `CLAUDE.md`: how Claude works here (guide format, gear advice, API usage).
- `.claude/agents/`: the fact checkers and plan reviewer Claude spawns to check plans and guides before you see them.
- `bnet`: the Battle.net API helper Claude uses. You don't need to run it yourself. `./bnet questie` reads quest data offline from an installed Questie addon (`questie.py`, tests in `tests/`: `python3 -m unittest discover -s tests`).
- `.env.example`, `CLAUDE.local.md.example`: templates Claude fills in during setup.
- `addons/`: our own addons. `addons/install` copies them into the game (set `WOW_ADDONS_DIR` in `.env`). Claude develops them following `addons/CLAUDE.md`.
  - **Easy Controller - MaxDps** (gamepad mode, needs MaxDps and Easy Controller): keeps MaxDps's glow on the right gamepad button when you change gamepad page. `/ecmaxdps` for commands.
  - **RF Toggle**: one button that casts Righteous Fury or cancels it. Macro: `/click RFToggleButton`.
  - **Seal Tracker** (paladins): a small gold timer bar that always counts your Seal down (or says "No Seal"). In combat a big flash takes over for the last 5 seconds ("SEAL 5…1") and shows "NO SEAL" for as long as you fight without one. Minimap button: left-click locks/unlocks the frames for dragging, right-click tests. `/seal` for commands.
