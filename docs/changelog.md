# Changelog

All notable changes to CrewSwap are listed here. Versions follow the `modversion` of the content
package.

## 0.13.0 (beta)

**Game version.** CrewSwap now targets Barotrauma **1.15.41.x** (tested on 1.15.41.0) with
**LuaCsForBarotrauma 1.0.125** (Workshop 2559634234) and, optionally, the **Home & Harbor** DLC
1.29.6. Use LuaCs 1.0.125 or newer: older LuaCs builds still hook the old `Character.Create` on game
1.15.40 and later, so their character events don't work properly there. Game 1.15.34 is no
longer supported; stay on 0.12.0 for it (see
[Requirements](guide/requirements.md)). The server still needs `DisableLuaSandbox=true`, and Home
& Harbor stays optional.

### Fixed

- **Crew rows no longer vanish on clients.** Whenever the game sent its crew list to the players
  again (a player joining or rejoining, a bot hired, fired, renamed or moved to the reserve bench),
  each client dropped the row of every crew member it took for a bot and didn't find in that list.
  CrewSwap hands every crew body nobody is playing to the AI, so this hit a player's own character
  while someone else drove it, offline players' bots, and your own character during the
  round-start camera pan. The row was gone and couldn't be clicked, so there was no way to switch
  back until the next round (see [Troubleshooting](guide/troubleshooting.md)). The client now puts a missing row back after two seconds, for every
  crew member CrewSwap's crew list still names (alive, on the crew team and not on the reserve
  bench), and logs `[CrewSwap] client: row for <name> vanished, restored` once per character per
  round. A bot brought back from the reserve bench mid-round keeps a single entry.
- **The crew list follows firing, hiring and benching.** The server now sends CrewSwap's crew list
  to the players again whenever the bot roster changes, so a fired bot's row doesn't come back.
  This runs whenever a campaign exists, also while CrewSwap is off in it (Ironman, a lockdown),
  because clients still read that list.
- **A click on a crew row CrewSwap doesn't know yet** (one that arrived before the server's crew
  list) asks the server for the list again and says `That crew member is not in the list from the
  server yet. Refreshing it; try again in a moment.`, instead of doing nothing.
- A row rebuild that fails part-way no longer loses the row; it is restored like any other.

### Changed

- **Port to game 1.15.41.** `Character.Create` gained an `isLoadedFromSave` parameter in 1.15.40:
  the AI patch now targets the 11-parameter overload, and offline players' bots are created with
  that flag set the way vanilla's own player spawn sets it (the character has saved items or has
  already had its starting items). `CrewManager.GetOutpostSpawnpoints()` no longer takes a team;
  when it finds no outpost spawn point (it skips flooded rooms), the bot spawns on the main sub, as
  vanilla does. The `offline-spawnpoints` selftest checks the new calls.
- **The client waits for the server and checks the game version.** Until the server has answered
  its hello, and on any game version other than the one the build targets, the client leaves the
  crew list to vanilla: no restyling, rebuilds, row restores or intercepted clicks. If the client
  can't read the game version (the default Lua sandbox may refuse it), it relies on the server's
  version check.
- `filelist.xml` targets `gameversion="1.15.41.0"`; `EXPECT_GAME = '1.15.41'`,
  `EXPECT_LUACS = '1.0.125'` and `EXPECT_HH = '1.29.6'`.

### Testing

- The port and the crew-row fixes are covered by unit tests, start-up self-tests and a full
  automated test run on a 1.15.41 dedicated server, with and without Home & Harbor. They have not
  been played through with real clients yet.

## 0.12.0 (beta)

**Game version.** CrewSwap now targets Barotrauma **1.15.34.x** (tested on 1.15.34.1) with
**LuaCsForBarotrauma 1.0.122** (Workshop 2559634234), and supports the **Home & Harbor** DLC.
Game 1.15.33 is no longer supported; stay on 0.11.0 for it. The server still needs
`DisableLuaSandbox=true`.

### Added

- **Home & Harbor DLC support** (tested with DLC 1.28.1). CrewSwap decides at server start whether
  the DLC is on (`[CrewSwap] Home & Harbor DLC <version> enabled` or `[CrewSwap] no DLC enabled`).
  As in vanilla, every player on a Home & Harbor server must own the DLC. A dedicated server
  doesn't come with it: copy the `DLC/Home & Harbor` folder from a game install that owns the DLC (see
  [Server installation](guide/server-install.md)).
- **Moving crew to the outpost is guarded.** A body someone is playing, or a dead crew member, can
  never be sent to the outpost, whichever way the move comes (outpost management, events or the
  DLC's console command). A refused move gets a `[CrewSwap]` chat line saying why.
- New admin settings (see [Admin commands and settings](guide/admin.md)), saved in `config.txt` and shown in `!crewswap status` while the DLC is on.
  They can be set without the DLC but only take effect with it.
  - `!crewswap owncharacters refuse|allow` (default `refuse`): whether a player's own character may
    be sent to the outpost. With `allow` it may when nobody is playing it and its player is
    connected; that player then gets a new character.
  - `!crewswap dwellerwallet bank|mover|refuse` (default `bank`): a bot sent to the outpost leaves
    its money in the campaign bank, gives it to the player who sent it, or must have an empty
    wallet to go.
  - `!crewswap claimedbots allow|claimant` (default `allow`): in the `own` pool, any manager may send
    a claimed bot to the outpost (the claimant is told), or only its claimant or an admin.
  - `!crewswap finalecheck warn|block` (default `warn`): a failed integrity check before the DLC's
    finale only warns the admins and the finale is saved, or blocks the save like any other.
- New selftests: `dlc-mode`, `dlc-dweller-guard`, `dlc-optional-hooks` and `roster-patches`.

### Changed

- **A bot sent to the outpost is a legitimate crew removal**, so the integrity check at the next
  save doesn't raise an alarm for it.
- **A dweller who joins the crew is switchable immediately.** Any mid-round crew change now sends
  the crew list to the players again. The returning bot counts as a new, unclaimed crew member.
- **Other DLCs still switch CrewSwap off** (`OFF: an unsupported DLC content package is enabled`).
- **The Home & Harbor version check only warns**, like the LuaCs one; the patch-install audit still
  switches CrewSwap off if a DLC method it patches has changed.
- **Turning the DLC on or off needs a server restart.**
- CrewSwap stays out of Ironman campaigns, Home & Harbor or not: moves there are left to vanilla.
- Clicks on characters who aren't on the player team (outpost dwellers) are left to vanilla.

### Known limitations

- With `owncharacters allow`, an offline player's own bot is still refused: their campaign data can
  only be dropped through their connected client. This is by design.

### Testing

- The port and the Home & Harbor support are covered by unit tests and start-up self-tests. They
  have not been played through with real clients yet.

## 0.11.0 (beta)

**Game version.** CrewSwap now targets Barotrauma **1.15.33.x** (the DLC Companion Update) with
the **LuaCsForBarotrauma** plugin (Workshop 2559634234, tested with 1.0.121). Since 1.15, LuaCs is
a native plugin content package instead of a replaced game executable. Game 1.13.5 and the old
LuaCs are no longer supported; stay on 0.10.0 for those.

### Changed

- **The server needs `DisableLuaSandbox=true`.** Set it for LuaCsForBarotrauma in
  `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` in the server's working folder, then restart (see
  [Server install](guide/server-install.md#1-install-luacsforbarotrauma-and-turn-off-the-server-sandbox)).
  CrewSwap's safety net raises the game's rolling backups to 20 through `SaveUtil`, a type the
  default Lua sandbox refuses, and copying saves from sandboxed Lua isn't possible either. With the
  sandbox on, CrewSwap stays off and says why in the console and at every round start. With it off,
  every Lua mod on that server runs unrestricted, so only run server Lua mods you trust there.
- **Players need nothing unsafe.** They subscribe to and enable LuaCsForBarotrauma with its
  default settings (no launch option, no sandbox or C# change). The no-LuaCs notice now reads
  `To switch between crew, subscribe to and enable the "LuaCsForBarotrauma" Workshop mod
  (2559634234), then rejoin.`
- **Version check.** `EXPECT_GAME` is `1.15.33` (any 1.15.33.x). `EXPECT_LUACS` is now the
  LuaCsForBarotrauma package version, `1.0.121`, compared exactly; a different version still only
  warns (`continuing (patch audit and boot probes still guard)`). The start-up line is
  `running on game <v> (rev <game build>), LuaCs <version>`.
- **`filelist.xml`** targets `gameversion="1.15.33.2"` and declares LuaCsForBarotrauma as an
  *optional* dependency with `order="Below"`, so the game sorts CrewSwap below LuaCs. A hard
  dependency would make the game refuse CrewSwap, and so the server, for a player without LuaCs.
- **The save gate moved** (see [Safety](architecture/safety.md#what-a-failure-does)). LuaCs now
  refuses patches on `SaveUtil`, so a save that failed the integrity check is stopped one level
  down, in two layers: `MultiPlayerCampaign.Save` is skipped, so it never writes
  `<save>_CharacterData.xml`, and `GameSession.Save` gets a path the game's `SaveSafe` refuses.
  The game catches the error and writes nothing. Players see its red `Error saving gamesession`
  line after CrewSwap's integrity message; that is expected. Because the game backs up the old save
  first, each blocked save adds one backup (a copy of the last good save), and at 20 backups that
  pushes out the oldest; copy the backups away before clearing a lockdown that keeps coming back.
- **The wallet commit** moved from `SaveUtil.SaveGame` to `GameSession.Save`, still before the
  records are written.
- **Save-and-quit pays the driven bodies.** In game 1.15, save-and-quit ends the round before it
  saves, in the same order as a level transition. Mission pay now goes to the character each
  player is playing, dead kept bots leave their items in a duffel bag, and the revive takes the
  transition path. The handling for the old save-before-end order stays for the DLC ending.
- **Typed patches.** The plugin resolves an untyped patch on an overloaded method by picking the
  overload with the most parameters and only logging a warning, so a new overload could silently
  move a patch. Every patch now names its parameter types (`{}` for none); `P.patch` refuses an
  untyped patch except for `GameServer.EndGame` and `GameServer.ReadTakeOverBotMessage`, whose
  interface parameters the plugin can't name, and the selftest checks those still have one
  overload. A unit test scans the source for untyped patches.
- **1.15 signatures** for `CharacterInfo.Save` (four parameters), the `CharacterInfo` XML
  constructor (a `(Identifier, Identifier)` tuple, tried in two spellings), `GameSession.EndRound`,
  `CampaignMode.TryHireCharacter` and the others.
- **Offline bots** use the 1.15 spawn-point calls (`Level.ShouldSpawnCrewInsideOutpost`,
  `CrewManager.GetOutpostSpawnpoints`), pick the spawn from the saved job rather than a temporary
  job override, and get health applied before items, matching vanilla's 1.15 spawn.
- The client passes `AddCharacter`'s new optional arguments explicitly when it rebuilds a crew
  row, with a one-argument fallback.
- The config folder is created with LuaCs's own `File.CreateDirectory`.

### Added

- **Sandbox message.** A sandboxed server now gets its own explanation instead of
  `version mismatch (server Lua is sandboxed)`.
- **Home & Harbor DLC guard.** With any DLC content package enabled, CrewSwap stays off and says
  so. The DLC can turn crew members into outpost dwellers mid-round, which CrewSwap doesn't handle
  yet.
- **Boot probe.** At load, CrewSwap checks that LuaCs really skips a method whose patch sets
  `PreventExecution` (the save gate depends on it), and switches itself off if not.
- **Selftests:** `version-gate`, `patch-zeroarg`, `patch-overloads`, `savefolder`,
  `safety-savegate`, `safety-skip`, `ci-ctor-tuple`, and `offline-spawnpoints` at the first round
  start of a selftest boot.

### Testing

- 416 unit tests pass. The port has not yet been played through with real clients on 1.15.

## 0.10.0 (beta)

**Game version.** This release targets Barotrauma **1.13.5.x** with the last LuaCs build of the old
repository (`c6e8829`). Barotrauma **1.15** (the DLC Companion Update) and the new LuaCs plugin are
**not supported yet**: on 1.15 CrewSwap switches itself off and the campaign runs as vanilla. A
1.15 port is next.

### Changed

- Targets Barotrauma **1.13.5.x** (the November 2026 security hotfix) and LuaCs commit `c6e8829`.
  None of the game code CrewSwap patches changed in 1.13.5. On 1.13.4 the mod now switches itself
  off with the usual version-mismatch notice, so update the game and LuaCs together.

### Features

- **Offline players' characters play as AI bots.** From the next round on, vanilla spawns no
  character for a player who isn't connected; their character just sits in the save. CrewSwap now
  spawns each offline player's own character as an AI bot at every round start. It works through
  the round like any other bot, and the player gets it back when they rejoin: mid-round they take
  over the living bot, even if it's unconscious, and at the next round start they spawn as it as
  usual. See [Offline players](guide/playing.md#offline-players).
- **`!crewswap offlinebots on|off`**: a new admin setting, on by default, saved in `config.txt` as
  `offlinebots=` and shown in `!crewswap status` (`Offline players: AI bots` or `not spawned`). It
  takes effect at the next round start; bots already in a round stay until it ends. A `config.txt`
  written by 0.9.0 has no `offlinebots` line and reads as on.
- **Who may take an offline player's bot** follows home protection: with protection on (the
  default) nobody else can; with protection off it is Free like any other bot, and in the `own`
  pool only for a player an admin made its owner.
- **A cap:** at most `MaxPlayers` minus the connected players spawn, most recently connected
  first, so a public server doesn't spawn every past visitor. Skipped characters are listed in the
  server console with the reason (`over the cap`, `permanently dead`, `discarded`, ...).
- **Rejoining players get their own character back**, also when it is unconscious. If another
  player is playing it they are moved to their own character and told why. CrewSwap doesn't pull
  anyone out of a conversation or out of an active traitor's body; it waits and keeps trying for
  up to 3 minutes. During a lockdown a returning player still gets their own undriven character
  back.

### Fixes and safety

- An offline player's character that dies keeps its money, as a connected player's does (vanilla
  would wipe the wallet). Skills take vanilla's usual death penalty. In Permadeath the death is
  permanent, including after a mid-round lockdown.
- A round that ends without saving clears offline players' `HasSpawned` and cause of death, so the
  next save doesn't penalize a character that never played that round.
- `StartItemsGiven` is cleared on an offline player's character that has no saved items, so their
  next vanilla spawn gets job items instead of failing.
- An old corpse of an absent player's character is despawned before the save, so the save keeps
  the living body.
- A player's home body lookup now prefers a living body over an older corpse of the same character.
- The save never files an offline player's character as a bot: if a spawn ever put one in the bot
  roster, the body is removed and CrewSwap switches itself off. The integrity check needs no change
  (the character stays in its own CCD).
- Two new self-test checks, `offline-patches` and `offline-api` (25 in all), and one new patch
  (37 in all).

### Testing status

Offline bots are covered by unit tests (378 in all) only so far. The spawn, the save hooks and the
rejoin hand-back have **not** yet run on a real dedicated server or with real players.

## 0.9.0 (beta)

First public release.

**Beta status.** All server-side logic is covered by unit tests and the in-game selftest
(23 checks), and the server side passed an automated 18-scenario run against a real dedicated
server. **Live switching between two or more players has not yet been fully play-tested.** Please
use it on campaigns you can afford to restore from a backup, and report what you find.

Targets Barotrauma **1.13.4.x** and was tested against **LuaCsForBarotrauma** (Workshop id
2559634234) at the commit recorded in `shared/build.lua`. Every player needs client-side LuaCs to
switch; the server needs LuaCs installed server-side.

### Features

- Switch between crew members in a multiplayer campaign by clicking a row in the crew list,
  singleplayer-style. The body you leave becomes a working bot again and resumes its orders.
- Taken crew members are greyed out and labelled with the name of the player driving them; crew you
  cannot take are dimmed.
- Two settings, changed in game by admins and saved across restarts:
  - **Crew pool**: `shared` (anyone can take any Free crew member) or `own` (you can take your own
    character, crew you hired while the pool was `own`, crew you claimed by playing them first,
    crew an admin gave you, and crew nobody has claimed yet).
  - **Home protection** (on by default): your own character can only be driven by you.
- When the character you are driving dies, jump straight into another Free crew member.
- The round is held open for up to 2 minutes when every player is down but Free crew remain.
- Non-home crew members who die outside Permadeath come back next round (with the vanilla skill
  penalty when the round saves) instead of being deleted.
- Money belongs to each character: bots keep their own wallets and salary through saves, restarts
  and switches. Mission pay at round end goes to the character each player is driving.
- Death effects (Permadeath, skill loss) apply to the character that died, not to whoever was
  driving it. In Permadeath, a player whose own character is permanently dead makes the next crew
  member they take their new character.
- Disconnecting hands your body to the AI; rejoining puts you back in the character you last played
  (protect off) or your own character.
- Admin chat commands: `!crewswap status`, `!crewswap pool shared|own`,
  `!crewswap protect on|off`, `!crewswap owner "<character>" "<player>"`, `!crewswap check`.
  Command messages never show in public chat (except when CrewSwap is off because of a version
  mismatch).

### Safety

- Version gate: on any other game version (or with sandboxed server Lua) the mod installs nothing
  and the campaign runs as vanilla. A different LuaCs build only logs a warning; the patch-install
  audit and runtime checks below still guard it.
- The mod switches itself off if any patch fails to install, a module fails to load, a player
  body spawns without AI, or the crew list or another required game API can't be read.
- Integrity check before and after vanilla saves the crew: on a failure the save is not written, the
  campaign is reloaded from the last good save, and switching and new rounds stay off until an admin
  runs `!crewswap check`.
- Vanilla's rolling save backups raised from 3 to 20.
- All CrewSwap data is stored inside the vanilla save (plus a recovery mirror file next to it), so a
  save always loads with the mod off.

### Known limitations

- CrewSwap is off in **Ironman** campaigns and in non-campaign game modes.
- `RetainExperienceForNewCharacter` is disabled while CrewSwap is active.
- Player bodies are AI characters, so player attacks are not written to the server's attack log.
- On **save-and-quit**, mission pay goes to the players' own characters, and a bot that died that
  round keeps the inventory saved from its corpse.
- The camera snaps on a switch (as with vanilla bot takeover); there is no transition.
- See [Differences from vanilla](guide/vanilla-differences.md) for the complete list.
