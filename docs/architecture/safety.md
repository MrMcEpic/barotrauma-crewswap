# Safety

CrewSwap touches save-critical code paths: who is stored where, which dead are kept, whose wallet
holds what. This page describes the layers that stop a bug from reaching the disk, and how an admin
recovers if something does go wrong. The admin-facing version is in
[Troubleshooting](../guide/troubleshooting.md).

The layers, from the outside in:

1. **Start-up gate**: sandboxed server Lua, a wrong game version or an unsupported DLC means no
   patches at all; a different LuaCs or Home & Harbor version only logs a warning.
2. **Patch-install audit and boot probe**: any patch that fails to resolve, or a LuaCs build
   that doesn't skip a method when a patch sets `PreventExecution`, switches the mod off.
3. **Runtime audits**: wrong-shaped bodies or an unreadable crew list switch the mod off.
4. **Every callback is guarded**: errors are caught, logged and, on save paths, block the save.
5. **Integrity check**: storage is verified before and after vanilla's `SavePlayers`; a failure
   blocks the write, reloads the last good save and locks the mod down.
6. **Backups**: vanilla keeps 20 rolling backups instead of 3.

With the Home & Harbor DLC, a guard in front of the DLC's crew-to-outpost moves keeps players'
characters in the crew; see [Home & Harbor](#home--harbor).

## 1. Start-up gate

Harmony patches on internal methods break when the game or LuaCs changes. CrewSwap is built and
tested against one game version, one LuaCsForBarotrauma version and one Home & Harbor version,
recorded in `shared/build.lua`. Only the game version is enforced; the other two are advisory:

```lua
EXPECT_GAME = '1.15.41',    -- any 1.15.41.x revision
EXPECT_LUACS = '1.0.125',   -- the LuaCsForBarotrauma package modversion, compared exactly
EXPECT_HH = '1.29.6',       -- the Home & Harbor package modversion, dotted-prefix match
```

At load, `server/main.lua` checks, in this order:

1. **`CSActive == true`.** The LuaCsForBarotrauma plugin sets `CSActive` to the opposite of its
   Lua sandbox flag, which comes from its `DisableLuaSandbox` setting. CrewSwap's server half needs
   the sandbox off: the safety net's backup count lives on `SaveUtil`, a type the sandbox refuses,
   and the gate itself reads .NET types the sandbox hides. A sandboxed server gets its own message,
   `[CrewSwap] OFF: the server's Lua sandbox is on. CrewSwap needs DisableLuaSandbox=true ...`,
   with a matching chat line each round.
2. **The game version.** `Barotrauma.GameMain.Version` (after registering `System.Version`), compared
   with `core/version.compare`. Since 1.15 LuaCs no longer replaces the game, so this is vanilla's
   own version.
3. **The LuaCs version.** The `ModVersion` of the enabled content package named
   `LuaCsForBarotrauma` (from `Game.GetEnabledContentPackages()`). `AssemblyInfo.GitRevision` is
   now the *game's* build revision; it is only printed (`rev ...`) for bug reports.
4. **DLC packages.** Every enabled content package that is a DLC (it declares Steam app ownership
   or lives under the game's DLC folder) is classified by `core/version.classify`: Home & Harbor
   (its Steam app id 3714450, or the name `Home & Harbor Expansion` in a `Home & Harbor` folder) or
   an unknown DLC. Separately, the gate checks whether the DLC's types
   (`HomeAndHarbor.Plugin`, `HomeAndHarbor.OutpostDwellerManager`) resolve. The mod stays off when:
   - any other DLC is enabled:
     `[CrewSwap] OFF: an unsupported DLC content package is enabled (<name>)`;
   - Home & Harbor is enabled but its types don't resolve:
     `[CrewSwap] OFF: Home & Harbor is enabled but its code is not loaded`;
   - the types resolve but no Home & Harbor package is enabled:
     `[CrewSwap] OFF: the Home & Harbor code is loaded but no Home & Harbor package is enabled (detectors disagree)`;
   - a package can't be classified:
     `[CrewSwap] OFF: could not classify an enabled content package (<name>): <error>`.

   Otherwise it sets `CS.dlc` and prints `[CrewSwap] Home & Harbor DLC <v> enabled` or
   `[CrewSwap] no DLC enabled`. A Home & Harbor version other than `EXPECT_HH` only adds
   `[CrewSwap] WARNING: built for Home & Harbor <expected>, running on <v>; continuing`: the DLC's
   code ships with the game build, and the patch audit still fails closed on a changed method. The
   mode is fixed until the server restarts. Vanilla requires every joining player to own an
   enabled DLC, and the DLC's code can't be loaded or unloaded at runtime without leaving stale
   patches behind.

On a game-version mismatch the console shows `[CrewSwap] OFF: version mismatch (game <v>)` (or
`(version read failed: ...)`), and players get one chat line per round:
`[CrewSwap] CrewSwap is off until it's updated for this game version (...)`. In every OFF case
**no patch is installed and no module is loaded**, so the game runs vanilla code, saves are
written by vanilla, and CrewSwap's data in the save is simply ignored (and kept by the mirror; see
[Persistence](persistence.md#the-mirror-file)).

A different LuaCs version, or one that can't be read (no package named `LuaCsForBarotrauma`), does
**not** turn the mod off. The console shows

```text
[CrewSwap] WARNING: built for LuaCs <expected>, running on <found>; continuing (patch audit and boot probes still guard)
```

and boot carries on. LuaCs updates itself through the Workshop far more often than the game does,
and most of its updates don't touch anything CrewSwap patches. The layers below are what catch a
LuaCs change that does matter: every patch must install, the nil-argument boot probe must pass
([section 2](#2-patch-install-audit-and-boot-probe)), and the start-up and runtime checks must pass
(the live crew-list check on the first campaign round, the AI-body audits, the required game API
checks), or `CS.fail` turns the mod off. The opt-in in-game selftest only prints `SELFTEST` lines;
it never calls `CS.fail`.

**Design decision: the sandbox off, on the server only.** Working inside the default sandbox was
the first choice, and most of what CrewSwap does is available there (the plugin even lets
sandboxed Lua patch game methods). The blocker is the backup count: `SaveUtil` is refused by the
sandbox, and copying save files from Lua instead isn't possible either (sandboxed file access only
reads and writes text). The 20 backups are a safety guarantee, so CrewSwap requires
`DisableLuaSandbox=true` on the server and fails closed, with its own message, without it. Clients
need nothing unsafe: the crew-list hooks work in the default sandbox. The cost, documented for
admins, is that every Lua mod on that server runs unrestricted.

Clients run a smaller gate of their own. The game handshake already refuses a client whose game
version differs from the server's, and sandboxed client Lua can't reach most of what the server
reads, so the client only compares `GameMain.Version` with `EXPECT_GAME` (`core/version`
`gameMatches`) and, on a mismatch, leaves the crew list to vanilla. If the sandbox refuses to
read the version, the client relies on the server's gate. The client also does nothing to the crew
list until the server has answered its hello with a `crewswap.state`. Besides that, the client
feature-probes its patches and reports the result together with its `BUILD` in its hello (see
[Networking](networking.md)).

**Design decision.** A server pinned to an old game version would stop players whose clients
auto-update from joining. So the server updates with everyone, and on a new game version the mod
turns itself off until a release for that version is made. The cost is that, while off, vanilla
rules apply (for example a dead bot is lost). A LuaCs update gets a warning instead of the same
treatment: switching the mod off for every LuaCs version would break it every time LuaCs updates,
while a LuaCs change that does break a patch is already caught by the patch-install audit.

## 2. Patch-install audit and boot probe

Every server `Hook.Patch` goes through `P.patch` in `server/patch.lua`, which wraps it in `pcall`.
A patch that does not resolve (a renamed method or changed signature, typically from a game hotfix,
since the gate accepts any 1.15.41.x revision; in Home & Harbor mode also a changed DLC method,
`crewswap.dlc.*`) calls `CS.fail('patch <id> (<class>.<method>): ...')`.
The console prints `patches installed: N/N` at load; anything less than all of them means the mod
is off.

Every patch names its parameter types. The LuaCs plugin resolves an untyped patch on an
overloaded method by picking the overload with the most parameters and only logging a warning, so
a game update that adds an overload would silently move an untyped patch to a different method.
`P.patch` refuses an untyped patch (`untyped patch (name the parameter types)`) except for the
few listed in `P.UNTYPED_OK`, whose targets take an interface parameter the plugin's type
resolver can't name (`GameServer.EndGame` and `GameServer.ReadTakeOverBotMessage`). For those,
the selftest's `patch-overloads` check counts the methods of that name by reflection, and a unit
test scans the source so a new untyped patch can't slip in.

Likewise a module that throws while loading, `MakePropertyAccessible(MultiPlayerCampaign, 'GameOver')`
failing, ``ImmutableHashSet`1`` not registering or `SaveUtil.MaxBackupCount` not being settable all
call `CS.fail`.

**Boot probe.** The save gate ([section 5](#what-a-failure-does)) depends on LuaCs skipping a
method whose prefix sets `PreventExecution`. At load, `safety.lua` patches
`PriceInfo.HasSoldDefined(XElement)`, a method only the client's debug console uses, and calls it
with `<p sold="true"/>`: unarmed it must return `true`; with the probe armed (the prefix only sets
`PreventExecution`) it must return `false`, the default a skipped `bool` method returns. A plugin
build that runs the method anyway fails closed with
`FAIL: this LuaCs build does not skip a method whose prefix sets PreventExecution (...)`.

## 3. Runtime audits

- **AI bodies.** At round start and on `character.created`, any player body in a multiplayer
  campaign that is not an `AICharacter` with a `HumanAIController` is a `CS.fail`. The `hasAi` prefix
  on `Character.Create` could fail open (a Lua error in a prefix lets the original run), so the
  result is checked rather than trusted.
- **Offline-bot roster check.** After spawning an offline player's character as a bot,
  `OB.spawnOne` checks that its info still has a CCD and is not in the `CrewManager` roster. If it
  is, the body is removed and the mod calls `CS.fail('offline spawn put <name> in the bot
  roster')`, before the save could file the character as a bot. Further offline spawns that round
  stop at once.
- **Live crew list.** On the first campaign round, `G.checkLiveList()` converts
  `CrewManager:GetCharacterInfos(true)` and checks every element is a `CharacterInfo`. The selftests
  run before any campaign is loaded, so this is the first proof that the real list converts.

### What `CS.fail` means

`CS.fail(reason)` sets `CS.active = false` and `CS.lockdown = true`, prints `[CrewSwap] FAIL: <reason>`
and announces `[CrewSwap] CrewSwap is off until an admin restarts the server (see the server console).`
now and at every round start. `!crewswap status` shows `CrewSwap is off: <reason>`.

The campaign stays safe: switching stops, and the identity layer keeps writing every id and record
it already holds (new ids are minted only by the load-time integrity snapshot and a manual check; see
[Persistence](persistence.md)). **`!crewswap check` does not lift a failure**; it
only lifts integrity lockdowns. A broken build must stay off until it is fixed and the server
restarted.

An integrity lock can be raised *after* a failure (a load-time duplicate or a revert while
`CS.failReason` is already set), which marks the lockdown as an integrity lock too. A passing
`!crewswap check` then lifts the lockdown only when `CS.failReason == nil`; with a failure on record
it clears `CS.integrityLock` alone, leaves `CS.lockdown` set and replies that CrewSwap is still
locked down. A load during that lock still lifts the lockdown for the duration of the load (so the
save-on-load carries the ids) and puts it back in the postfix. `!crewswap status` keeps showing
the failure reason.

## 4. Guarded callbacks

Most callbacks are wrapped in `pcall` (the modules' `safe(...)` and `guard(...)` helpers, or an
inline `pcall`). The few trivial flag-setting prefixes (`crewswap.retainxp.save`,
`crewswap.safety.save`, `crewswap.safety.load.pre`) are unwrapped, and `crewswap.retainxp.get` and
`crewswap.safety.lobby` return values deliberately. Errors are logged with the module name (for example `[CrewSwap] roundend: restore error: ...`; the
exact prefix varies by module). The round-end, death, safety and admin modules also count them in
an `errors` table (the crew-set-postfix selftest reads roundend's); the `*-patches` selftests read
`P.errors`, the patch-install failures. On save-critical paths an error sets `CS.blockSave`:

- the `SavePlayers` restore;
- any `onSavePlayersPre` / `onSavePlayersPost` hook (keep-dead decisions, revival, integrity checks);
- a bot wallet that cannot be read at `CampaignMode.End` or at the save itself.

Where failing *open* would be dangerous, the code fails *closed* instead. The `TAKEOVERBOT` prefix,
for example, prevents vanilla from running if its own routing throws, because vanilla's takeover
can discard a living home.

## 5. Integrity check

### What is checked

`core/integrity.lua` works on plain lists of sids, produced by `S.stores(campaign)` in
`server/safety.lua`:

- `ccd`: every CCD's info (`MultiPlayerCampaign.characterData`, made accessible with
  `MakeFieldAccessible`);
- `roster`: every `CrewManager` info, active crew plus bench;
- `table`: every sid the registry holds a record for.

`integrity.check(snapshot, now, legit)` compares the stores now with a **snapshot** taken at round
start and after every campaign load, and reports:

| Problem | Meaning |
|---|---|
| `duplicate <sid>` | The same character is in more than one place (two CCDs, a CCD and the roster, or twice in one). |
| `missing <sid>` | A character present at the snapshot has vanished. |
| `moved <sid>` | A character moved between CCD and roster (a bot stored as a player character, or the reverse). |
| `unknown <sid>` | The registry has a record for a character that exists in neither store. |

The snapshot also records **stale** sids: records whose character was already gone at the snapshot
(fired or permanently dead in an earlier round). Records are kept for the session, so stale sids
are not reported as `unknown` forever after.

An offline player's character playing as a bot needs no special case: it stays in its CCD and never
enters the roster, so it is in the `ccd` store at the snapshot and at both checks. Were it ever to
show up in the roster as well, that is reported as `duplicate <sid>` like any other.

### Legitimate changes

Vanilla (and the mod) remove or move characters on purpose. Those are noted by `CS.noteLegit(kind,
infoId)` during the round:

| Kind | Noted by |
|---|---|
| `permadead` | A crew death in Permadeath (postfix on `Character.KillProjSpecific`), or a home already permanently dead at the snapshot (it keeps its CCD until replaced). |
| `fired` | Prefix on `CrewManager.FireCharacter`. |
| `discarded` | Prefix on `MultiPlayerCampaign.DiscardClientCharacterData` (vanilla "create new character", and the CCD drop inside `TryTakeOverBot`). |
| `leftcrew` | Prefix on `CrewManager.RemoveCharacter` (`crewswap.safety.leftcrew`, in both modes), when `removeInfo` is true, a campaign is loaded and the character is a living roster member: Home & Harbor's move of a crew bot to the outpost, and vanilla's `removefromcrew` event action (used only by tutorial content). The DLC guard also notes it before an allowed move. A prefix, because the info is already gone in a postfix. It is noted during a lockdown too. |
| `adopted` | Permadeath adoption of a new home in `SW.switch`, and the Permadeath takeover fall-through. Allows exactly one roster-to-CCD move, including the moment vanilla briefly has it in both. |

### When it runs

`CS.runCheck(label)` runs:

- **`pre-save`**: after the restore, in the `SavePlayers` prefix (only while `CS.active`, so it
  is skipped during a lockdown even though the restore still runs);
- **`post-save`**: after vanilla's `SavePlayers` (and after kept crew are put back), also only
  while `CS.active`;
- **`manual`**: when an admin types `!crewswap check`;
- **`selftest`**: the in-game selftest's `safety-runcheck` check;
- **`pre-finale`**: in Home & Harbor mode, when the DLC's ending starts (quietly: a failure is
  logged and told to the admins only).

**The Home & Harbor finale.** The DLC's ending saves the campaign itself about 14 s after it
starts (save first, then the round ends). From its start to that `EndGame`, `CS.finalePending` is
set. With `finalecheck=warn` (the default), `S.finaleWarnOnly()` makes a failed `pre-save` or
`post-save` check log `finale save NOT blocked (finalecheck=warn)` and tell the admins in chat,
and the finale is saved. With `finalecheck=block` it behaves like any other save: blocked,
reloaded and locked down. If the finale hook didn't install, every finale save is checked as
usual (the `block` behaviour).

Each problem is printed as `[CrewSwap] INTEGRITY FAIL (<label>): <problem> <sid> (<name>)`, and chat
gets a one-line summary: `[CrewSwap] Integrity check failed (<label>): <N> problem(s), see the server
console.`

### What a failure does

```text
 SavePlayers prefix/postfix      check fails -> CS.blockSave = true
 SaveUtil.SaveGame (vanilla)     backs up the old save, then calls GameSession.Save in a try/catch
 GameSession.Save prefixes       blockSave -> filePath gets a ".crewswap-blocked.exe" suffix
                                 CS.saveBlocked = true
 MultiPlayerCampaign.Save prefix saveBlocked -> PreventExecution: the method is skipped, so
                                 <save>_CharacterData.xml is never written
 GameSession.Save (vanilla)      SaveSafe refuses the .exe path and throws
 SaveUtil.SaveGame catch         "Error saving gamesession", returns before compressing the save
 GameServer.EndGame postfix      saveBlocked ->
                                   lock(ALARM)          lockdown + integrityLock
                                   MultiPlayerCampaign.LoadCampaign(DataPath, nil)
                                   IncrementAllLastUpdateIds()
 TryStartGame prefix             while locked -> refuse, return GameAlreadyStarted
```

1. **Don't write.** LuaCs refuses patches on `Barotrauma.SaveUtil` (in any sandbox mode), and an
   error thrown from a Lua prefix can't abort a method (the plugin catches it), so the gate holds
   the write back in two layers:
   - The `MultiPlayerCampaign.Save` prefix sets `PreventExecution`, so the method never writes
     `<save>_CharacterData.xml`. The game still runs its postfixes; CrewSwap's mirror postfix
     returns early for a blocked save. The prefix never writes an argument: LuaCs throws when it
     writes a nil back into one (after the Lua prefix has returned), logs the error and runs the
     method with its original arguments.
   - The `GameSession.Save` prefixes (safety's and the wallet commit's, in either order) give the
     save path a `.crewswap-blocked.exe` suffix. The game's `SaveSafe` refuses to write `.exe` files
     outside mod folders and throws, so no `gamesession.xml` is written either.

   `SaveUtil.SaveGame` catches the exception, logs `Error saving gamesession` (also sent to
   players as a red chat line) and returns before it builds the `.save`. `PreventExecution` on
   `GameSession.Save` is deliberately not used: `SaveGame` would then go on and compress an
   incomplete save over the real one. Side effect: vanilla backs up the old save before calling
   `GameSession.Save`, so each blocked save adds a backup that is a copy of the last good save,
   and at 20 backups that copy replaces the oldest one. The save-on-load (`isSavingOnLoading`) is
   never blocked: it only rewrites what was just loaded.
2. **Reload.** Memory already holds what `SavePlayers` did (folded CCDs, deleted inventories), so
   continuing from memory is not an option. The `GameServer.EndGame` postfix reloads the last good
   save the way vanilla's failed-round branch does, then bumps every net update id so clients
   resync.
3. **Lock before reloading.** On the server, `LoadCampaign` starts the next round itself before it
   returns. The lock is therefore set *before* the reload, or it would never reach the lobby refusal.
4. **Hold the lobby.** While an integrity lock is in force, a prefix on `GameServer.TryStartGame`
   refuses to start a round (it returns `TryStartGameResult.GameAlreadyStarted` and announces
   `The round can't start: an integrity check failed. An admin must run !crewswap check.`).
   Switching is off too (`CS.active` is false).
5. **Load-time duplicates.** If a save being loaded already holds one sid on two crew members
   (`CS.dupes`, found by the `MultiPlayerCampaign.Load` postfix), the `LoadCampaign` postfix locks
   down at once with its own alarm, and `TryStartGame` is refused even inside that load.

### Lifting a lockdown

`!crewswap check` runs the check against the current state. If it passes and the lockdown came from
an integrity failure (`CS.integrityLock`) and no failure is on record (`CS.failReason == nil`), the
lock is lifted and `CS.active` recomputed. If the mod is also off for another reason (a failed patch
or another `CS.fail`), only `CS.integrityLock` is cleared, the lockdown stays, and the reply says it
is still locked down. Because `S.holdsLobby()` needs `CS.integrityLock`, the lobby hold is
released, so rounds can start again, but CrewSwap stays off (switching disabled) until the FAIL
is fixed and the server restarted. On a game-version mismatch no `!crewswap` command is handled at all, because
no module is loaded.

A load during a lockdown (an admin loading a backup from the lobby) re-saves straight away. The
`LoadCampaign` prefix lifts the integrity lock for the duration of the load so that save-on-load
carries the ids, and the postfix puts it back. The admin then runs `!crewswap check` against the
loaded backup.

### Ordering between modules

`roundend.lua` and `safety.lua` both have prefixes on `GameSession.Save` and postfixes on
`GameServer.EndGame`, and Harmony does not promise an order between them. The code is written to
be order-independent: the wallet prefix blocks the write itself (through the same path poisoning)
if its commit fails, and `CS.lastSaveBlocked` (set by safety's `GameSession.Save` prefix, cleared
only at round start) survives
safety's `EndGame` postfix clearing `CS.saveBlocked`, so roundend's `EndGame` postfix can tell that
the save was blocked whichever runs first.

The plugin runs all prefixes of one method inside a single try/catch, and an error in a later
prefix also drops the parameter changes of earlier ones. Every CrewSwap gate callback is
therefore wrapped in `pcall`. Another server-side Lua mod with a throwing prefix on
`GameSession.Save` could still undo the path change; the nil layer on `MultiPlayerCampaign.Save`
is independent of it.

### Testing the alarm

The development-only marker `<SaveFolder>/CrewSwap/force-integrity-fail` makes every check fail with
`forced by /CrewSwap/force-integrity-fail`. Use it on a throwaway campaign to see the whole
block-reload-lock-check sequence, then delete it.

## 6. Backups

At load, `server/safety.lua` sets `SaveUtil.MaxBackupCount = 20` (vanilla keeps 3). These are
vanilla's own rolling backups, so they appear in the lobby's load list for the campaign, and an
admin can load one when the check keeps failing.

**Design decision.** Copying save files to a separate dated backup folder at every round start
was considered. Raising vanilla's count gives the same protection with no new file handling and a restore
path admins already know.

## Home & Harbor

The DLC can turn a crew member into an outpost dweller mid-round: from the outpost management UI,
from events, and from its `crewtooutpostdweller` console command (which skips vanilla's "is a
player" check). Unguarded, that could take a player's undriven home or an offline player's bot out
of the crew while the player's campaign data still points at it, or take a body someone is
playing. In Home & Harbor mode `server/dlc.lua` patches the two DLC methods every such move goes
through (`OutpostDwellerManager.MoveCrewMemberToDweller` and `ConvertNPCToDweller`), and
`core/dweller.decide` makes the call:

- **Always refused:** a body someone is playing (crew or not) and a dead crew member.
- **A player's own character** (an undriven home or an offline player's bot): refused by default
  (`owncharacters=refuse`). With `allow` it may go when nobody is playing it, its player is
  connected and CrewSwap is active; CrewSwap then drops that player's campaign data the way
  vanilla's "new character" does (noted as `discarded`) and the player gets a fresh character. An
  offline player's own bot is still refused, by design: its campaign data can only be dropped
  through a connected client.
- **A bot:** allowed, noted as `leftcrew`. Its wallet follows `dwellerwallet` (`bank`, `mover`, or
  `refuse` while it isn't empty); a bot claimed in the `own` pool follows `claimedbots`.
- **Anything else** (an outpost NPC, a non-crew character) is left to vanilla.

A refusal skips the DLC's method and posts a `[CrewSwap]` chat line saying why; the console shows
`dlc: refused move of <name> (<reason>)`. The guard **fails closed**: an error inside it refuses
the move (`dlc: guard error, move refused: ...`), because a broken guard must not let a player's
character end up both in the crew and in the outpost. It holds whenever a campaign is ours,
including during a lockdown; in an Ironman campaign CrewSwap is off and leaves every move to
vanilla.

Two more defences: with the DLC on, a living body that is not on the crew team is never treated
as a player's home (`G.homeBodyOf`), and the crew-down roster only takes crew-team bodies. The
save gate needs no change: the DLC writes its data inside the campaign save, so a blocked save
holds it back too, and the reload after an integrity alarm rebuilds it.

## Recovery summary

| Symptom | Cause | What lifts it |
|---|---|---|
| `OFF: the server's Lua sandbox is on` | `DisableLuaSandbox` isn't `true` on the server | Set it in the server's `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` and restart. |
| `OFF: version mismatch` | The game version differs from the build, or couldn't be read | A CrewSwap release for that version. |
| `OFF: an unsupported DLC content package is enabled` | A DLC other than Home & Harbor is enabled on the server | Disable it and restart. |
| `OFF: Home & Harbor is enabled but its code is not loaded` / `... (detectors disagree)` / `OFF: could not classify ...` | The DLC package and its code don't match, or a package couldn't be read | Check the boot log for the DLC's own errors; restart. Report the "detectors disagree" case. |
| `WARNING: built for Home & Harbor ...` | The DLC version differs from the one tested | Nothing needed; the patch audit still guards. |
| `WARNING: built for LuaCs ...` | The LuaCs version differs from the one tested | Nothing needed; the mod keeps running. Report it if something misbehaves. |
| `FAIL: <reason>` | Patch, module, audit or live-list failure | Fix the cause, restart the server (`!crewswap check` can't lift it). |
| `Integrity check failed: the round was not saved ...` | A check failed at save time | `!crewswap check`; if it keeps failing, load a backup, then `!crewswap check`. |
| `... this save has the same crew member twice ...` | The loaded save has a duplicate id | Load an older backup, then `!crewswap check`. |
