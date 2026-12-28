# Addon development

Personal addons for WoW Forever, written and maintained by agents. You can't run the game: the player does the in-game part, you do everything else. Keep the loop light: no CI, packager, formatter or release process.

## Tools

| Tool | Install | Used by |
|---|---|---|
| `luacheck` | `brew install luacheck` | `addons/check` |
| `luajit` (Lua 5.1, like the client) | `brew install luajit` | `addons/test` |
| Forever UI source | `addons/ui-source` | API lookups |

`addons/ui-source` clones or updates Blizzard's UI code for Forever (mirror `Gethe/wow-ui-source`, branch `forever`) into `WOW_UI_SOURCE` (default `~/.cache/wow-ui-source`, outside the repo) and prints the path and client version.

Left out on purpose: LuaLS with Ketho's WoW annotations (no Forever flavour, so it claims APIs Forever may lack), busted, stylua.

## The loop

Every change runs these steps in order.

1. **Look up every API before you use it** in the Forever UI source. Done when each new API name is found there and added to `read_globals` in `addons/.luacheckrc`.
   - `Interface/AddOns/Blizzard_APIDocumentationGenerated/` is the authority for namespaced APIs (`C_*`), events, enums and secret-value behaviour (`SecretArguments`, `C_Secrets`). Grep `Name = "<Function>"`.
   - Undocumented legacy globals (`CreateFrame`, `CreateMacro`, `wipe`, …) count as present when Blizzard's own UI code calls them. A few (`GetMacroIndexByName`, `GetMacroBody`) appear nowhere in the source; settle those with `/dump` in game.
   - When a `C_*` function is documented, use it over the bare global it replaced (`C_Spell.GetSpellName`, not `GetSpellInfo`). Some bare globals survive only as shims: `UnitBuff`/`UnitAura` live in `Blizzard_Deprecated/Classic`, which loads only when the CVar `loadDeprecationFallbacks` is on.
   - Classic or retail knowledge is a lead. Mark anything unconfirmed with `(verify)` in a comment.
   - Call the one API the source confirms. A chain of "new API, else old global" fallbacks is a sign the lookup was skipped.
2. **Write the code** following the rules below.
3. **Test pure logic offline** when the change touches parsing, timing, ranking or other logic that needs no game API (see "Offline tests"). Done when `addons/test` passes.
4. **Check.** Run `addons/check` (luacheck, plus TOC checks: interface number, listed files exist, every `.lua` is listed). Done when it prints `check: OK`. A new global flagged by luacheck means step 1 was skipped, or the global belongs in `globals`.
5. **Install and hand over.** Run `addons/install <Name>`, then tell the player:
   - whether they need a full client restart (new addon, or any `.toc` change such as a new file) or just `/reload`;
   - a short in-game test script: what to type, click or cast, and what they should see.
6. **Read the errors** after the player has tested and run `/reload` or logged out (BugGrabber writes on those). The file is `<WoW folder>/_forever_/WTF/Account/<ACCOUNT>/SavedVariables/!BugGrabber.lua`, i.e. `$WOW_ADDONS_DIR/../../WTF/Account/*/SavedVariables/`. Done when it holds no new error mentioning the addon, or each one is fixed and the loop rerun. Read only: never edit SavedVariables while the game runs.
7. **Review and commit.** Run `/code-review` on the diff, bump `## Version` in the `.toc`, and commit one addon change per commit.

## Coding rules

- **Namespace:** start each file with `local ADDON, ns = ...` (`local _, ns = ...` when the name is unused, or luacheck flags it) and keep everything `local` or on `ns`. Globals are only for SavedVariables, `SLASH_*` / `SlashCmdList`, and frame names a macro needs (`/click RFToggleButton`); list each one under `globals` in `.luacheckrc`.
- **Secret values:** Forever hides auras in combat; your own casts (`UNIT_SPELLCAST_SUCCEEDED`) stay readable. Read buffs out of combat and follow casts in combat. Wrap aura reads in `pcall`, test results with `issecretvalue`, and let a reader return "can't tell" (`nil`/`false`) distinct from "not there". `SealTracker/SealTracker.lua` is the reference.
- **Combat lockdown:** macros, secure attributes and protected frames can't change while `InCombatLockdown()` is true. Set a dirty flag and do the work on `PLAYER_REGEN_ENABLED` (`BestPotion`, `RFToggle`).
- **Secure snippets** (`WrapScript`, `Execute`, `SetAttribute("_onclick", ...)`): the client refuses the whole snippet if its text contains `{`, `}` or the word `function` anywhere, comments and strings included (`RestrictedExecution.lua`); it fails at run time with "Direct table creation is not permitted". Keep snippets in a pure file and test for this offline (`HealKit_Hover/Snippets.lua`).
- **Gamepad UI taint:** never change Blizzard's gamepad UI state from addon or `/run` code (e.g. `GamepadMainActionBarFrame:NextActionBarPage()`): the state becomes tainted (`ForceTaint_Strong`) and the game blocks its own actions (game menu, interact) until `/reload`. Trigger Blizzard's own named buttons with `/click` (`CycleActionBarPageButton`) instead. `EditMacro` takes an icon file ID; a texture path gives an empty icon. Read an icon's ID from a Blizzard frame showing it with `:GetTextureFileID()`.
- **No game menus in gamepad mode:** never open the game's menus (`MenuUtil`, dropdowns) from an addon. Closing one switches the gamepad action bar from the addon's code, and the game then blocks its interact key (`SetPreferredGamepadInteractTarget`) until `/reload`. Use plain buttons on your own frame (`EasyController_HealingPractice/Panel.lua`).
- **`CreateFrame` without a parent**, then `SetParent`: the gamepad navigation hooks `CreateFrame` and reacts to calls that pass a parent (`Blizzard_GamepadSmartNavigation/SmartNavigation.lua`), which can taint it.
- **SavedVariables:** initialise in `ADDON_LOADED` for your own addon name and fill missing keys from a `defaults` table, so old saves keep working.
- **Pure logic in its own file:** a file that only defines functions on `ns` and calls no game API (e.g. `BestPotion/Parse.lua`). That's what offline tests load.
- **TOC:** `## Interface` must include `16001` (client 1.60.1; `addons/check` enforces it, update `FOREVER_INTERFACE` there when the client version changes). Load order is the listed order. `## Category: Forever Help` on every addon, so the addon list groups ours together.
- **No third-party libraries** copied into the repo (licences); write small helpers instead.
- **Header comment** per main file: what the addon does, and the Forever quirk behind each non-obvious choice.

## Offline tests

Test pure logic only; frames, events and anything else that needs the game is checked in game (step 5). This is how WeakAuras does it: plain Lua 5.1 and stubs, no framework.

- Files: `addons/<Name>/tests/*_test.lua`, run by `addons/test [Name]` under LuaJIT. luacheck skips `tests/`, and the game never loads them (not in the `.toc`).
- Helpers in `addons/testlib.lua`: `t.load(addon, file, ...)` runs addon files with `(ADDON, ns)` like the client and returns `ns`; `t.eq(actual, expected, label)` compares tables deeply; end with `t.done()`.
- Use real strings from the game for parser tests (tooltip lines, chat messages). Mark made-up ones `(verify)`.
- Example: `BestPotion/tests/parse_test.lua`.
