# Testing

CrewSwap is tested at three levels:

1. **Unit tests** (294 at 0.9.0, 378 with offline bots, 416 with the game 1.15 port, 476 with Home & Harbor, 491 with the game 1.15.41 port and the crew-row heal) run off-game with stock Lua 5.2 against the pure core modules
   and, with fake game globals, against the server and client adapters.
2. **An in-game selftest** (over 30 checks, plus two that run at the first round start) proves, on a real server, that every API
   the mod relies on exists and behaves as assumed.
3. **Manual play tests** with real clients, following the checklist table below.

At 0.9.0 the server-side logic has passed all unit tests, all selftests and an automated
18-scenario run against a real dedicated server (transitions, save-and-quit, unsaved ends, kept
dead crew, wallets through restarts and Lua reloads, Permadeath, Ironman, firing, lockdown and
recovery). **Live two-player switching has not yet been fully play-tested**, which is why the
release is labelled beta.

**Offline bots** (0.10.0) are covered by unit tests and a server-only harness run; they have not
yet been played through with real players.

**The game 1.15 port** (0.11.0) is covered by the unit tests, including a source scan that
every patch names its parameter types, and adds start-up selftests for what changed under it
(below). It has not yet been played through with real clients on 1.15; the port-specific rows of
the checklist below are the ones to run first.

**Game 1.15.34 and Home & Harbor** (0.12.0) are covered by the unit tests (the DLC classifier and
start-up gate, the guard's decisions and chat lines, the four settings, the `leftcrew` removal, the
roster-change broadcast, the Team1-only home lookup and the finale check) and by new start-up
selftests (`dlc-mode`, `dlc-dweller-guard`, `dlc-optional-hooks`, `roster-patches`). They have not
yet been run on a server with the DLC or played through with real players; the Home & Harbor row
of the checklist below is the one to run first.

**Game 1.15.41 and the crew-row heal** (0.13.0) are covered by the unit tests (the heal's grace,
fallbacks and skips, the bench info copy, the client's state and version gate, the unlisted-row
click, the roster watch, the 11-parameter `Character.Create` and the no-team outpost spawn points)
by the start-up selftests, and by a full automated test run on a 1.15.41 dedicated server with and
without Home & Harbor. They have not yet been played through
with real players; the crew-row checklist row below is the one to run first.

## Unit tests

### Running them

From the repository root:

```sh
lua5.2 tests/run.lua
```

On Debian or Ubuntu, `sudo apt install lua5.2`. The runner prints `PASS <name>` / `FAIL <name>: ...`
for every test, then `N passed, M failed`, and exits non-zero on any failure.

Why Lua 5.2: LuaCs runs MoonSharp, which implements Lua 5.2 semantics (all numbers are doubles, no
integer division operator, no `utf8` library, `goto` and `bit32` available). Testing against stock
5.2 catches the same syntax and semantics mistakes. Do not use 5.3+ features in mod code.

### How the runner works

`tests/run.lua` sets `package.path` to `mod/CrewSwap/Lua/?.lua;tests/?.lua;...`, so tests load the
real modules with the same `require('crewswap.core.rules')` names the game uses. It runs every
`tests/test_*.lua` in sorted order. Each file returns a table of named test functions; each function
gets a small assertion helper `T`. An illustrative test file (the test names are examples, not
real tests in the suite):

```lua
local rules = require('crewswap.core.rules')
local revive = require('crewswap.core.revive')
local F = require('fakes')

return {
  ['dead crew is not Free'] = function(T)
    T.eq(rules.isFree(F.view({ alive = false }), { pool = 'shared', protect = true }, 'acct:A'), false)
  end,
  ['revive.plan rejects an unknown cause'] = function(T)
    T.err(function() revive.plan({ cause = 'bogus' }, 'transition') end)
  end,
}
```

- `T.eq(actual, expected, msg)`, `T.ok(value, msg)`, `T.err(fn, msg)` (expects `fn` to raise).

### Pure core modules

The `core/` modules take and return plain tables, so their tests are direct: build an input, call
the function, compare the output. They cover, for example, the order of denial reasons, own-pool
claiming, placement with competing claims, the mirror's two-pass match with ambiguous keys, every
integrity problem kind with and without legitimate removals, and every revive path.

### `tests/fakes.lua`

Shared doubles:

- `F.view(o)`: a Free, eligible crew view; override any field with `o`.
- `F.requester(o)`: an eligible switch requester.
- `F.info(o)` and `F.ccd(o)`: a `CharacterInfo` and a `CharacterCampaignData` double for the
  offline-bots code. The CCD's `MatchesClient` compares its `acct` with `client.AccountId`, and it
  records the order of its `Apply*` / `SpawnInventoryItems` calls (`itemsThrow` makes
  `SpawnInventoryItems` raise).
- `F.buffer()`: a network message double with `Write*`/`Read*` for `UInt16`, `String`, `Boolean` and
  `Single`. A read of the wrong type, or past the end, raises, so codec mismatches fail loudly.

### Adapter tests with fake game globals

The server and client modules call game globals (`Game`, `Hook`, `LuaUserData`, `Networking`,
`Character`, `Client`, ...). Their tests (`test_switch.lua`, `test_roundend.lua`, `test_death.lua`,
`test_safety.lua`, `test_offline_server.lua`, `test_presence.lua`, `test_client.lua` and others) build a small fake world in `_G` per test:

- clear the module from `package.loaded` and re-require it, so each test starts clean;
- install fakes that record what the module did (`Hook.Add` and `Hook.Patch` capture the callbacks,
  `SetClientCharacter` records calls, `Networking.Send` records messages);
- call the captured callbacks directly, the way the game would, and assert on the recorded effects.

`LuaUserData.IsTargetType` is faked by giving fake objects a `types` set, so code that checks
`IsTargetType(ch, 'Barotrauma.AICharacter')` works unchanged. These tests cover the call sequences
that matter: the two-step `SetClientCharacter`, the restore order, keep-dead and revive on each save
path, wallet staging and commit, the kill redirect, the block-reload-lock sequence, the offline-bot
spawn and its rollback, the offline save hooks, the rejoin hand-back and eviction, and the client's
click guards.

What unit tests cannot prove: that a patch target resolves in the real game, that a CLR type
converts the way the fake assumes, or how vanilla code reacts. That is the selftest's job.

## In-game selftest

### Enabling it

Create an empty file named `selftest` in the `CrewSwap` folder of the server's save folder
(`Game.SaveFolder`, the folder that contains `Multiplayer/`):

```sh
touch "<SaveFolder>/CrewSwap/selftest"
```

Restart the server. One second after load, the server console shows a line per check and a summary:

```text
[CrewSwap] SELFTEST PASS timing
[CrewSwap] SELFTEST PASS enum-numbers
...
[CrewSwap] SELFTEST done: <N> passed, 0 failed, <M> skipped
```

Delete the file to turn it off. The selftest runs before any campaign is loaded; it creates
throwaway `CharacterInfo` objects and temporary files and cleans up after itself, but
`config-roundtrip` briefly rewrites `config.txt` (and puts the real settings back), so run it on a
test server or between sessions.

### The checks

Each module registers its own checks with `ST.add(name, fn)`. A check returns `true` (PASS),
`'skip', why` (SKIP), or anything else / raises (FAIL).

| Module | Checks |
|---|---|
| `selftest` | `timing` (`Timing.TotalTime` is a number), `enum-numbers` (`CauseOfDeathType.Disconnected` is a number), `version-gate` (the LuaCs package version was read and server Lua is unsandboxed), `patch-zeroarg` (every `{}` type list resolved as a zero-parameter method), `patch-overloads` (each untyped patch target still has exactly one method of that name, by reflection), `savefolder` (`Game.SaveFolder` is inside the default save folder, the only place LuaCs lets Lua write), `dlc-mode` (the start-up gate set the DLC mode, and the Home & Harbor types resolve exactly when it says the DLC is on; passes in both modes) |
| `game` | `list-convert` (`G.list` on `Character.CharacterList` and a plain table) |
| `spawn` | `create-sig-resolves` |
| `identity` | `ci-save-attr` (`CharacterInfo.Save` writes `crewswap_*`), `ci-ctor-read` (the XML constructor reads them back), `ci-ctor-tuple` (the typed XML constructor patch resolved, and with which tuple spelling, and fires), `mirror-io` (mirror write/read round trip, no `.tmp` left) |
| `switch` | `state-encode`, `ccd-api` (`SetClientCharacterData`, `GetClientCharacterData`, `RemoveCharacterInfo` exist), `roster-patches` (the two roster-change postfixes installed), `crew-views` |
| `offline` | `offline-patches` (the unsaved-end postfix installed), `offline-api` (every member the offline-bot spawn and save hooks touch exists, `SpawnType.Human` and `MaxPlayers` are numbers) |
| `presence` | `join-patch-resolves` |
| `roundend` | `roundend-patches`, `crew-set-add` (immutable set `Add`/`Contains`/`Count` behave), `crew-set-postfix` (the flag enum arrives as a usable number), `revive-apply` (the revive on a real `CharacterInfo`) |
| `death` | `death-patches`, `death-api` (`ApplyPermadeath`, `Bank`, `IncrementLastUpdateIdForFlag`, wallet and `IReadMessage` members) |
| `safety` | `safety-patches`, `safety-savegate` (the three save-gate prefixes resolved, and the game's own write check accepts the normal save path and refuses the blocked one), `safety-skip` (re-runs the boot probe: a prefix that sets `PreventExecution` skips the method), `safety-backups` (`MaxBackupCount` is 20), `safety-api`, `safety-runcheck` |
| `admin` | `config-roundtrip` (including the Home & Harbor settings), `hire-signature` |
| `dlc` | `dlc-dweller-guard` (DLC on: both guard patches installed and `OutpostDwellerManager` has both methods; DLC off: `SKIP`), `dlc-optional-hooks` (`SKIP` when the requester or finale hook didn't install; the mod still works, with the fallbacks described in [Patches](patches.md#home--harbor-dlc-mode-only)) |

Separately, on the first round of any campaign, `G.checkLiveList()` prints
`SELFTEST PASS live-crew-list` or `SELFTEST FAIL live-crew-list` (which also switches the mod off).
This one always runs, with or without the marker file. With the marker file, the first round
start also prints `SELFTEST PASS|FAIL offline-spawnpoints` (the 1.15.40+ outpost spawn-point calls,
with two arguments and with none, bind on a live level).

### Other console lines worth checking after a change

- `[CrewSwap] patches installed: 42/42` (`44/44` with Home & Harbor)
- `[CrewSwap] no DLC enabled` or `[CrewSwap] Home & Harbor DLC <v> enabled`, as expected; after
  turning the DLC on or off, run the selftest once in the new mode
- LuaCs's `Lua sandbox is disabled`, and no LuaCs `has multiple overloads` or `Hooks into the
  modding environment are prohibited` line naming a CrewSwap target
- `[CrewSwap] round start, active: true` in a campaign round
- no `[CrewSwap] FAIL` lines and no `... error:` lines
- `identity: save: minted 0 new ids for N crew` on saves after a restart (non-zero only right after
  new hires)

## Manual test checklist

The behaviours that need real players are tested by hand on a throwaway campaign. The table below
*is* the checklist: each row is an area to play through, with the chat and console lines described
on the guide pages ([Playing](../guide/playing.md), [Admin commands](../guide/admin.md),
[Troubleshooting](../guide/troubleshooting.md)) as the expected results.

| Area | What is checked |
|---|---|
| Install and handshake | The client downloads the mod and logs the same build as the server; `hello sent ... probes ok`; a client without LuaCsForBarotrauma is not refused by the game (the dependency is optional), plays vanilla, gets the 90 s notice and is not kicked; enabling LuaCs for the first time with default settings is enough. |
| Game 1.15 start-up | A sandboxed server (`DisableLuaSandbox` off) shows the sandbox `OFF` line and chat notice; with it on, `running on game 1.15.41...` and `no DLC enabled` or `Home & Harbor DLC <v> enabled`; another DLC package shows the unsupported-DLC notice. |
| Home & Harbor | With the DLC on (every player owns it): `!crewswap status` lists the four settings. Sending a bot to the outpost from the outpost UI works, raises no integrity alarm at the next save, and its money goes to the bank (`dwellerwallet bank`), to the sender (`mover`) or the move is refused (`refuse`); a played body, a dead crew member, an undriven home and an offline player's bot are refused with a `[CrewSwap]` line; `owncharacters allow` lets a connected player's undriven home go and gives that player a new character; `claimedbots claimant` in the `own` pool; a dweller who joins the crew is switchable at once and spawns as a crew bot next round; the finale saves with `finalecheck warn` (and with `block` after a forced integrity failure); a save made with the DLC on still loads after turning it off. |
| Activity | Active in a normal multiplayer campaign; inactive (with the notice) in Ironman; inactive in sandbox and mission rounds, including a sandbox round right after a campaign; the version-mismatch and FAIL notices. |
| Crew rows | Each client keeps a row for every living crew member through a join, a rejoin, a hire, a fire, a rename and a bench move: a player's home while someone else drives it, an offline player's bot and your own body after the round-start camera pan come back within a few seconds (`row for <name> vanished, restored` in the client console) and can be clicked; a fired bot's row stays gone; a bot back from the reserve bench mid-round is listed once; a click on a row the server hasn't listed yet shows the refreshing message; the same in an Ironman campaign. |
| Switching | Click a bot to take it (and, after its row is rebuilt, it stays clickable); "Now playing"; taken rows greyed and labelled; the body you left resumes its orders; 3 s cooldown; dragging rows and order buttons do not switch; two players clicking the same bot at once; no switching during the round-end summary; first-time joiners must spawn once. |
| Presence | Disconnect hands the body to the AI (and it is not killed later); rejoin with protect on and off; round-start placement with protect on (everyone home) and off (last played). |
| Offline bots | An offline player's character spawns as a bot at round start and is in the save exactly once; protect on, protect off and `own` pool rules for taking it; mid-round rejoin into the bot (idle, unconscious, driven by another player, that player in a conversation); its death while the owner is away in MidRound, BetweenRounds and Permadeath; `!crewswap offlinebots off` and `on`; removing CrewSwap afterwards leaves the character intact; a lockdown with a living offline bot. |
| Round end | Level transition and save-and-quit (at a friendly outpost) with players in borrowed bodies: everyone stored once, items and skills kept; idle homes get mission XP; on 1.15 save-and-quit pays the driven bodies. |
| Dead crew | A dead bot comes back next round with the skill penalty (transition) or without (unsaved end); items in a duffel bag after a transition. |
| Wallets | A bot's money survives a transition and a restart; an unsaved end reverts it with the player characters'. |
| Death | Death in a borrowed body: corpse stays, switch on at once; vanilla respawn of the home; Permadeath: the dead character is permanently dead, the driver is not made a spectator, homes' money banked, a new home adopted; undriven permadeath. |
| Crew down | The 120 s grace window with its three messages; switching in cancels it; nobody switching ends the round as vanilla. |
| Safety | The forced integrity failure: nothing written (the `.save` and `_CharacterData.xml` unchanged; players see CrewSwap's message, then the game's `Error saving gamesession`), reload, lobby held, `!crewswap check` lifts it; data kept through a lockdown; firing and permadeath across two rounds produce no false alarm; vanilla "create new character" produces no false alarm. |
| Admin | Commands never appear in chat; non-admins refused; settings persist across a restart; own pool: hiring, first-play claims, `owner` reassignment, hires made before own mode. |
| Restarts | A server restart and a Lua reload mid-campaign keep every character's id, level and money. |

If you run any of these rows on your own server, an issue per row describing what you saw (with the relevant
`[CrewSwap]` console lines) is extremely helpful, especially for the two-player items.
