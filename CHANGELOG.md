# Changelog

All notable changes to CrewSwap are listed here. Versions follow the `modversion` of the content
package. The full, more detailed changelog lives in the
[documentation](https://mrmcepic.github.io/barotrauma-crewswap/book/changelog.html).

## [0.11.0] - beta

**Game version.** CrewSwap now targets Barotrauma **1.15.33.x** (the DLC Companion Update) with
the **LuaCsForBarotrauma** plugin (Workshop 2559634234, tested with 1.0.121). Game 1.13.5 and the
old executable-replacing LuaCs are no longer supported; stay on 0.10.0 for those.

### Changed

- **Server setup:** the dedicated server needs `DisableLuaSandbox=true` for LuaCsForBarotrauma, set
  in `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` in the server's working folder (then restart).
  CrewSwap's save safety net raises the game's backups to 20 through `SaveUtil`, which the default
  Lua sandbox refuses. With the sandbox on, CrewSwap stays off and says why in the console and in
  chat. Turning the sandbox off lets every Lua mod on that server run unrestricted. Players keep
  LuaCs's default settings and need no C#.
- **Players** now just subscribe to and enable LuaCsForBarotrauma like any mod (no launch option).
  The no-LuaCs chat notice names the Workshop mod to enable.
- The LuaCs version check now compares the LuaCsForBarotrauma package version (`EXPECT_LUACS =
  '1.0.121'`) instead of a commit, and still only warns. The start-up line reads `running on game
  <v> (rev <game build>), LuaCs <version>`.
- `filelist.xml` targets `gameversion="1.15.33.2"` and declares LuaCsForBarotrauma as an
  **optional** dependency with CrewSwap sorted below it, so a player without LuaCs can still join.
- **The save gate moved.** LuaCs no longer allows patches on `SaveUtil`, so a blocked save is now
  stopped inside `GameSession.Save` and `MultiPlayerCampaign.Save`: CrewSwap skips the campaign
  save and makes the game's own save step throw before anything is written. Players see the game's red `Error saving gamesession`
  line right after CrewSwap's integrity message; that is expected. Each blocked save also adds a
  backup that is a copy of the last good save.
- The wallet commit moved to `GameSession.Save` too.
- **Save-and-quit now pays the driven bodies.** Game 1.15 ends the round before it saves on
  save-and-quit, like a level transition, so mission pay goes to the character each player is
  playing and dead kept bots leave their items in a duffel bag. The old save-before-end handling
  is kept for the DLC ending.
- Every patch now names its parameter types. The LuaCs plugin resolves an untyped patch on an
  overloaded method by silently picking the widest overload, so CrewSwap refuses untyped patches
  except for the two methods whose interface parameter the plugin can't name.
- Offline bots use the 1.15 spawn-point calls, take their spawn job from the saved job (not a
  temporary job override), and get their health applied before their items, as vanilla does.

### Added

- New start-up checks: a sandboxed server gets its own `OFF` message; an enabled **Home & Harbor
  DLC** package switches CrewSwap off (not supported yet); a boot probe checks that LuaCs skips a
  method whose patch sets `PreventExecution`, which the save gate relies on, and fails closed if not.
- New selftests: `version-gate`, `patch-zeroarg`, `patch-overloads`, `savefolder`,
  `safety-savegate`, `safety-skip`, `ci-ctor-tuple`, and `offline-spawnpoints` at the first round
  start.

### Not yet tested

- The port is covered by unit tests and start-up self-tests. It has not been played through with
  real clients on 1.15 yet.

## [0.10.0] - beta

**Game version.** This release targets Barotrauma **1.13.5.x** with the last LuaCs build of the old
repository (`c6e8829`). Barotrauma **1.15** (the DLC Companion Update) and the new LuaCs plugin are
**not supported yet**: on 1.15 CrewSwap switches itself off and the campaign runs as vanilla. A
1.15 port is next.

### Changed

- Targets Barotrauma **1.13.5.x** (the November 2026 security hotfix) and LuaCs commit `c6e8829`.
  None of the game code CrewSwap patches changed in 1.13.5. On 1.13.4 the mod now switches itself
  off with the usual version-mismatch notice, so update the game and LuaCs together.

### Added

- **Offline players' characters play as AI bots.** From the next round on, vanilla spawns no
  character for a player who isn't connected. CrewSwap now spawns each offline player's own
  character as an AI bot at every round start, and the player gets it back when they rejoin
  (mid-round they take over the living bot, even if it's unconscious; at the next round start they
  spawn as it as usual). The save still files it as that player's character, exactly as vanilla
  files a player who left mid-round, so the campaign stays vanilla-loadable.
- New admin setting `!crewswap offlinebots on|off` (on by default, saved in `config.txt`, shown in
  `!crewswap status`). It takes effect at the next round start. A `config.txt` from 0.9.0 reads as
  on.
- Whether other players can take an offline player's bot follows home protection and the pool
  rules, exactly as for any player's own character.
- At most `MaxPlayers` minus the connected players spawn, most recently connected first.
- A rejoining player takes their own character back from another player who is playing it (not
  mid-conversation or while that player is the active traitor).

### Changed

- An offline player's character that dies keeps its money (outside Permadeath). In Permadeath its
  death is permanent, also after a mid-round lockdown.
- A round that ends without saving clears offline players' round flags, so the next save doesn't
  penalize a character that never played that round.

### Testing status

Offline bots are covered by unit tests only so far; they have not yet run on a real dedicated
server or with real players.

## [0.9.0] - beta

First public release.

**Beta status.** All server-side logic is covered by unit tests and the in-game self-test, and the
server side passed an automated 18-scenario run against a real dedicated server. **Live switching
between two or more players has not yet been fully play-tested.** Please use it on campaigns you can
afford to restore from a backup, and report what you find.

Targets Barotrauma **1.13.4.x** and was built against **Lua for Barotrauma** (Workshop item
2559634234) at the commit recorded in `shared/build.lua`. Every player who wants to switch needs
client-side LuaCs; the server needs LuaCs installed server-side.

### Added

- Switch between crew members in a multiplayer campaign by clicking a row in the crew list,
  singleplayer-style. The body you leave becomes a working bot again and resumes its orders.
- Taken crew members are greyed out and labelled with the name of the player driving them.
- Admin settings, saved across restarts: **crew pool** (`shared` or `own`) and **home protection**
  (on by default).
- Keep playing after death by jumping into another free crew member; the round is held open for up
  to 2 minutes when every player is down but free crew remain.
- Non-home crew who die outside Permadeath come back next round instead of being deleted.
- Per-character wallets and salary; mission pay goes to the character each player is driving.
- Admin chat commands: `!crewswap status`, `pool`, `protect`, `owner` and `check`.

### Safety

- Game version gate: on any game version other than 1.13.4.x (or with sandboxed server Lua) the mod
  installs nothing and the campaign runs as vanilla. A different LuaCs build only logs a warning; the patch-install audit and
  runtime checks still guard it.
- The mod switches itself off if any patch fails to install or a required game API can't be read.
- End-of-round integrity check: a broken crew save is never written, and switching stays locked
  down until an admin runs `!crewswap check`.
- Vanilla's rolling save backups raised from 3 to 20.

### Known limitations

- Off in Ironman campaigns and in non-campaign game modes.
- See [Differences from vanilla](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/vanilla-differences.html)
  for the complete list.
