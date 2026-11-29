# Changelog

All notable changes to CrewSwap are listed here. Versions follow the `modversion` of the content
package.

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
