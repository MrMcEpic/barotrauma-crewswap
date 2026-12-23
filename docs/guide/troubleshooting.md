# Troubleshooting

Every message CrewSwap prints starts with `[CrewSwap]`, both in chat and in the server
console. When something looks wrong, check the **server console** first.

## Quick lookup

| You see | Go to |
|---|---|
| `CrewSwap is off: the server's Lua sandbox is on` (chat) or `OFF: the server's Lua sandbox is on` (console) | [Server Lua sandbox is on](#the-servers-lua-sandbox-is-on) |
| `CrewSwap is off until it's updated for this game version` | [Version mismatch](#crewswap-is-off-for-this-game-version) |
| `CrewSwap is off: the DLC <name> is not supported yet.` | [Unsupported DLC](#an-unsupported-dlc-is-enabled) |
| `CrewSwap is off: Home & Harbor is enabled but its code didn't load` | [Home & Harbor code didn't load](#home--harbor-is-enabled-but-its-code-didnt-load) |
| `CrewSwap is off: it couldn't tell whether Home & Harbor is enabled` or `... it could not check the enabled DLC` | [DLC check failed](#crewswap-couldnt-check-the-dlc) |
| `... can't be sent to the outpost ...` or `... stays in the crew ...` | [A crew member won't go to the outpost](#a-crew-member-wont-go-to-the-outpost) |
| `WARNING: built for Home & Harbor ...` (console) | [Different Home & Harbor version](#different-home--harbor-version) |
| `CrewSwap is off until an admin restarts the server` | [Switched itself off](#crewswap-switched-itself-off-fail) |
| `Integrity check failed (...)`, `Integrity check failed: ...` or `The round can't start: an integrity check failed` | [Integrity alarm](#integrity-alarm-and-lockdown) |
| `This server uses CrewSwap. To switch between crew, subscribe to and enable the "LuaCsForBarotrauma" ...` | [LuaCs missing on a player's game](#luacs-missing-on-a-players-game) |
| `Error saving gamesession` (red chat line, right after an integrity message) | [Integrity alarm](#integrity-alarm-and-lockdown) |
| `Your copy of CrewSwap is out of date ...` | [Out-of-date client](#out-of-date-client) |
| `CrewSwap is off in Ironman campaigns.` | [Ironman](#ironman) |
| `WARNING: built for LuaCs ...` (console) | [Different LuaCs version](#different-luacs-version) |
| Clicking rows does nothing | [Clicks do nothing](#clicking-a-row-does-nothing) |
| A crew member's row is missing from the crew list | [A crew row disappeared](#a-crew-row-disappeared) |
| An offline player's character isn't in the round, or `offline: ...` lines (console) | [Offline character didn't spawn](#an-offline-players-character-didnt-spawn) |

## The server's Lua sandbox is on

**Chat**, at every round start:

```text
[CrewSwap] CrewSwap is off: the server's Lua sandbox is on (an admin must set DisableLuaSandbox=true for LuaCsForBarotrauma on the server and restart it). Players don't need to change anything.
```

**Server console**, at start-up, after LuaCs's own `... Lua sandbox is enabled` line:

```text
[CrewSwap] OFF: the server's Lua sandbox is on. CrewSwap needs DisableLuaSandbox=true for LuaCsForBarotrauma on the SERVER (Data/Mods/LuaCsForBarotrauma/SettingsData.xml, then restart). Players don't need it.
```

LuaCsForBarotrauma runs Lua sandboxed by default, and CrewSwap's server half needs game types the
sandbox hides (see [Requirements](requirements.md#the-server-needs-the-lua-sandbox-off)). As with
a version mismatch, CrewSwap installs **no patches** and the campaign plays as vanilla.

**To fix it:** stop the server, create `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` in the
server's working folder with `DisableLuaSandbox` set to `true` (the snippet is in
[Server install](server-install.md#1-install-luacsforbarotrauma-and-turn-off-the-server-sandbox)),
and start it again. The LuaCs line must then say `Lua sandbox is disabled`. Common mistakes:

- The file is in the wrong folder. `Data/Mods/...` is relative to the folder the server is
  **started from**, not to `LocalMods`. On a hosting panel that runs the server in a container,
  that is the container's working folder.
- The setting was put in `LocalMods/LuaCsForBarotrauma/Config/SettingsShared.xml`. A LuaCs
  update resets that file; use `SettingsData.xml`.
- The server wasn't restarted. The setting can't change while LuaCs is running, and the console
  command for settings refuses it.

Players never need this setting.

## An unsupported DLC is enabled

**Chat**, at every round start:

```text
[CrewSwap] CrewSwap is off: the DLC <name> is not supported yet.
```

**Server console:** `[CrewSwap] OFF: an unsupported DLC content package is enabled (<name>)`.

CrewSwap supports the Home & Harbor DLC and no other. Any other DLC could change the crew in ways
CrewSwap has never been checked against, so it stays off (no patches, plain vanilla) while one is
enabled on the server. Disable that DLC package on the server and restart to use CrewSwap.

## Home & Harbor is enabled but its code didn't load

**Chat**, at every round start:

```text
[CrewSwap] CrewSwap is off: Home & Harbor is enabled but its code didn't load (see the server console).
```

**Server console:** `[CrewSwap] OFF: Home & Harbor is enabled but its code is not loaded`.

The Home & Harbor package is enabled, but the DLC's own code isn't running, so CrewSwap can't
guard its crew moves and stays off. Look earlier in the server console for the DLC's own
loading lines and any errors from it. The usual cause is an incomplete copy of the DLC on the
server: copy the whole `DLC/Home & Harbor` folder again from a game install that owns the DLC
(see [Server install](server-install.md#home--harbor-dlc)) and restart.

## CrewSwap couldn't check the DLC

**Chat**, at every round start, one of:

```text
[CrewSwap] CrewSwap is off: it couldn't tell whether Home & Harbor is enabled (see the server console).
[CrewSwap] CrewSwap is off: it could not check the enabled DLC (see the server console).
```

**Server console**, one of:

```text
[CrewSwap] OFF: the Home & Harbor code is loaded but no Home & Harbor package is enabled (detectors disagree)
[CrewSwap] OFF: could not classify an enabled content package (<name>): <error>
```

CrewSwap couldn't tell for certain whether Home & Harbor is enabled, so it stays off rather than
guess. The first line usually means the DLC package was renamed or moved. Check that the folder
is still `DLC/Home & Harbor` and restart. If it keeps happening, please
[report it](#reporting-a-problem) with the console lines.

## Different Home & Harbor version

**Server console**, at start-up, after `[CrewSwap] Home & Harbor DLC <version> enabled`:

```text
[CrewSwap] WARNING: built for Home & Harbor <expected>, running on <found>; continuing
```

CrewSwap was tested with one Home & Harbor version (listed in
[Requirements](requirements.md)). The DLC's code ships with the game build, so another version
only gets this warning. If a method CrewSwap patches in the DLC has changed, the patch check
still [switches CrewSwap off](#crewswap-switched-itself-off-fail).

## A crew member won't go to the outpost

With Home & Harbor, CrewSwap checks every move of a crew member to an outpost. A refused move is
announced in chat with the reason, and the console logs
`[CrewSwap] dlc: refused move of <name> (<reason>)` (or `refused convert of` for a DLC event):

| Chat line | Reason | What to do |
|---|---|---|
| `<name> can't be sent to the outpost: <player> is playing them.` | `driven` | The player switches to someone else first. Always refused. |
| `<name> can't be sent to the outpost: they're dead.` | `dead` | Always refused. |
| `<name> is <player>'s own character and stays in the crew.` | `player` | `owncharacters` is `refuse` (the default). See [Admin commands](admin.md#crewswap-owncharacters-refuseallow). |
| `<name> is <player>'s own character and stays in the crew while <player> is offline.` | `owneroffline` | Even with `owncharacters allow`, the player must be connected. |
| `<name> is <player>'s own character and stays in the crew while CrewSwap is locked down.` | `locked` | Clear the [integrity lockdown](#integrity-alarm-and-lockdown) first. |
| `<name> stays in the crew: their wallet still holds <amount> mk, ...` | `wallet` | `dwellerwallet` is `refuse`: empty the bot's wallet first. |
| `<name> stays in the crew: they belong to <player>, and only <player> or an admin can send them to the outpost.` | `claimed` | `claimedbots` is `claimant`. |

The DLC may post its own "moved to the outpost" line just before CrewSwap's; the character
still stays in the crew.

If the console says `[CrewSwap] dlc: guard error, move refused: ...` (or `conversion refused`),
CrewSwap's check itself failed and refused the move to stay safe. Please
[report it](#reporting-a-problem) with the console lines.

If the console says `[CrewSwap] home <name> is not crew (team <n>)`, a player's character has
ended up outside the crew, which the checks above should prevent. That player gets no body back
from it. Run `!crewswap check` and [report it](#reporting-a-problem).

## CrewSwap is off for this game version

**Chat**, at every round start:

```text
[CrewSwap] CrewSwap is off until it's updated for this game version (<reason>).
```

**Server console**, at start-up:

```text
[CrewSwap] OFF: version mismatch (<reason>)
```

There's no `patches installed` line after it. `<reason>` is one of:

| Reason | Meaning |
|---|---|
| `game 1.15.34.1` (for example) | The server runs a different Barotrauma version than this CrewSwap release was built for. A server still on 1.15.34 lands here: use CrewSwap 0.12.0 there (0.11.0 for 1.15.33, 0.10.0 for 1.13.5). |
| `version read failed: ...` | CrewSwap couldn't read the game version. (An unreadable LuaCs version only gives the warning in [Different LuaCs version](#different-luacs-version).) |

A different LuaCs version is **not** on this list: it only logs a warning (see
[Different LuaCs version](#different-luacs-version)). A sandboxed server and an unsupported DLC have
their own messages (above). If CrewSwap can't even list the enabled content packages, the
console says `[CrewSwap] OFF: cannot list the enabled content packages: ...` instead.

In this state CrewSwap's chat commands are not loaded either: `!crewswap` messages (including
`!crewswap status`) show in public chat and get no reply. Check the server console for the
`OFF: version mismatch` line instead.

**Your campaign is safe.** In this state CrewSwap installs **no patches at all**, so the game
runs pure vanilla code. Vanilla writes the saves without CrewSwap's extra data (owners, last
players, bot wallets). CrewSwap's recovery file next to the save is left alone, and when a
matching CrewSwap version runs again it re-matches its records from that file. Crew it can't
match unambiguously (for example, two with the same name) start fresh. If fewer than half of the
crew can be matched, CrewSwap treats the recovery file as belonging to another campaign and starts
everyone fresh.

**To fix it:** install the CrewSwap release made for your game version. If none exists yet,
wait for one.

> Don't just edit the expected versions in the mod's files to make the message go away. The
> version gate exists because each game update can change the code CrewSwap patches.
> [Contributing](../contributing.md) describes how a new version is checked properly.

## Different LuaCs version

**Server console**, at start-up:

```text
[CrewSwap] WARNING: built for LuaCs <expected>, running on <found>; continuing (patch audit and boot probes still guard)
```

`<expected>` and `<found>` are versions of the LuaCsForBarotrauma content package (as in its
`filelist.xml`). `<found>` is `unknown` if the package couldn't be found among the enabled
content packages. CrewSwap was tested against one LuaCs version (listed in
[Requirements](requirements.md)), but LuaCs updates itself through the Workshop, so a different
version doesn't switch CrewSwap off. It keeps going, and the other checks still protect the
campaign. CrewSwap [switches itself off](#crewswap-switched-itself-off-fail) as usual if:

- any patch fails to install;
- the start-up probe fails: CrewSwap checks that LuaCs really skips a method whose patch sets
  `PreventExecution`, because its save gate depends on that
  (`FAIL: this LuaCs build does not skip a method whose prefix sets PreventExecution ...`);
- one of the start-up or runtime checks fails (the live crew-list check on the first campaign
  round, the AI-body audit, the required game API checks).

The optional in-game selftest only reports problems in the console; it doesn't switch CrewSwap off.

**LuaCs older than 1.0.125.** Game 1.15.40 changed `Character.Create`. LuaCs builds before 1.0.125
still hook the old signature, so on game 1.15.40 and newer their own character events don't work
properly and CrewSwap's checks that depend on them can quietly stop running. CrewSwap only warns
about another LuaCs version, so don't rely on it switching off: update LuaCsForBarotrauma to
1.0.125 or newer on the server, and have players update it too.

Also look for LuaCs's own `[Lua] '<class>.<method>' has multiple overloads, assuming ...`
warnings naming a method CrewSwap patches. CrewSwap names the parameter types of every patch
it can, so such a line means something changed under it.

If you see the version warning and something misbehaves, include the warning line and the
`running on game` line when you [report it](#reporting-a-problem).

## CrewSwap switched itself off (FAIL)

**Chat**, when it happens and at every round start until the server restarts:

```text
[CrewSwap] CrewSwap is off until an admin restarts the server (see the server console).
```

**Server console:**

```text
[CrewSwap] FAIL: <reason>
```

`!crewswap status` also shows the reason (unless the failing module is CrewSwap's admin module
itself or one it depends on, in which case `!crewswap` gets no reply: read the `FAIL` line in
the console).

CrewSwap does this when it finds something it can't safely work around. Common reasons:

- `patch crewswap.<name> (...)`: a game method CrewSwap patches has changed. This usually means
  a game hotfix: the version gate accepts any 1.15.41.x revision, but a hotfix can still change
  a method. With Home & Harbor, the patch can also be a `crewswap.dlc.*` one, meaning the DLC's
  code changed. `untyped patch ...` means a CrewSwap patch has no parameter types, which CrewSwap
  refuses (only a damaged or edited copy can cause it).
- `loading crewswap.server.<module>: ...`: one of CrewSwap's files failed to load. A
  damaged or partial install is the usual cause.
- `non-AI body for <player>` (or `non-AI body (respawn) for <character>`): a player's body
  spawned, or respawned, without the AI it needs.
- `the crew list cannot be read: ...`: the first campaign round couldn't read the crew roster.
- `offline spawn put <name> in the bot roster`: spawning an offline player's character as a bot
  went wrong in a way that could have saved it as a bot. CrewSwap removed the body again before
  switching itself off, so the save stays vanilla.
- `this LuaCs build does not skip a method whose prefix sets PreventExecution`: the installed
  LuaCs behaves differently from the one CrewSwap was made for, in a way the save gate relies
  on. See [Different LuaCs version](#different-luacs-version).
- Other start-up checks, for example
  `could not raise SaveUtil.MaxBackupCount to 20 (is DisableLuaSandbox=true on the server?)`,
  `MultiPlayerCampaign.GameOver is not accessible` or
  ``ImmutableHashSet`1 could not be registered``: the game or LuaCs build has changed. Treat
  these like a patch failure.

**Your campaign is safe.** Switching stops, and saves still carry every bit of CrewSwap data it
already had. No new switches happen and the save keeps its vanilla shape (the one exception: a
crew member with no CrewSwap id yet may be given one when a save is loaded; see
[Persistence](../architecture/persistence.md)).

**`!crewswap check` can't lift this.** That command only clears integrity lockdowns. If an
integrity alarm and a FAIL are both in force, a passing check clears the integrity alarm but
replies `[CrewSwap] The integrity check passed, but CrewSwap is still locked down (see the server
console).`. The lobby hold is released, so rounds can start again, but CrewSwap stays off
(switching disabled) until the FAIL is fixed and the server restarted.

**To fix it:**

1. Read the `FAIL` line.
2. If it looks like a one-off (for example a spawn check during an unusual round), restart
   the server and check the console for `patches installed: N/N` and no `FAIL` lines.
3. If it comes back, reinstall CrewSwap. If it still fails, please
   [report it](#reporting-a-problem) with the console lines.

## Integrity alarm and lockdown

At every saved round end (a level transition or save-and-quit), CrewSwap checks the crew twice
before the save is written. It checks that:

- no crew member is stored twice (as both a player character and a bot, or twice in one place)
- every crew member from the start of the round is still there, unless they died permanently
  (Permadeath), were fired, were replaced on purpose (a vanilla "create new character", or a
  bot taking over as a Permadeath player's new character), or left the crew for an outpost
  (Home & Harbor)
- CrewSwap's own records only refer to crew members that exist

It also checks each save as it's loaded, for the same crew member appearing twice.

### What you see

Every failed save-time or manual check first posts this to everyone (`<when>` is `pre-save` or
`post-save`; a manual `!crewswap check` uses `manual`, and the optional selftest's integrity
check uses `selftest`):

```text
[CrewSwap] Integrity check failed (<when>): <N> problem(s), see the server console.
```

After a round end:

```text
[CrewSwap] Integrity check failed: the round was not saved and the campaign was reloaded from the last good save. Switching and new rounds are off until an admin runs !crewswap check.
```

After loading a save (this check doesn't post the count line above; the console shows
`[CrewSwap] INTEGRITY FAIL (load): duplicate ...` lines and an `INTEGRITY ALARM:` line instead):

```text
[CrewSwap] Integrity check failed: this save has the same crew member twice. Switching and new rounds are off until an admin runs !crewswap check or loads a backup.
```

If anyone tries to start a round while it's locked:

```text
[CrewSwap] The round can't start: an integrity check failed. An admin must run !crewswap check.
```

The server console lists each integrity problem:

```text
[CrewSwap] INTEGRITY FAIL (<when>): <problem> <id> (<name>)
```

| Problem | Meaning |
|---|---|
| `duplicate` | The same crew member is stored more than once. |
| `missing` | A crew member from the start of the round is gone, without a permanent death or firing to explain it. |
| `moved` | A bot ended up stored as a player character, or the other way round. |
| `unknown` | CrewSwap has a record of a crew member that no longer exists. |

If there are no `INTEGRITY FAIL` lines, look for a `[CrewSwap] roundend: ... error: ...` line
(for example `roundend: restore error: ...` or `roundend: pre-save hook 1 error: ...`) or
`[CrewSwap] roundend: save blocked: a bot wallet could not be read` just before the alarm. The
save was blocked for that reason instead. What happened and the recovery are the same.

Right after CrewSwap's message, players also see the game's own red `Error saving gamesession`
chat line with a stack trace, and the console logs the same. That is expected: it is how
CrewSwap stops the save on game 1.15 (it makes the game's save step throw before anything is
written). It is not a second problem.

### What happened

The check failed **before** anything reached the disk, so CrewSwap **didn't write the save**.
It reloaded the campaign from the last good save, the same way vanilla handles a failed round.
**The round that just ended is lost, but nothing bad was saved.**

If the console shows `[CrewSwap] safety: INTEGRITY: reload failed: ...`, the automatic reload
didn't work: load a backup from the lobby as in step 3 below.

The game backs up the old save before CrewSwap's gate stops the write, so each blocked save adds
one more backup, a copy of the last good save. Once a campaign has 20 backups, that copy
replaces the **oldest** backup. A lockdown that keeps coming back therefore pushes older restore
points out, one per blocked save. Before you clear a repeating lockdown, copy the campaign's
backups (the `.<save name>.save.*` and `.<save name>_CharacterData.xml.*` files next to the save)
somewhere safe.

While locked down:

- switching is off
- no round can start, so the server stays in the lobby (vanilla would start the next round
  straight away)
- saves still keep all of CrewSwap's data

### What to do

1. An admin types **`!crewswap check`** in chat.
2. If it says `[CrewSwap] The integrity check passed.`, the lockdown is lifted. Start the round
   from the lobby as usual.
3. If it keeps failing, **load a backup:**
   - CrewSwap raises the game's rolling save backups from 3 to **20 per campaign**.
   - In the lobby, open the campaign load list, find this campaign's backups and pick an
     earlier one.
   - Run `!crewswap check` again, then start the round.
4. Please [report it](#reporting-a-problem). An integrity failure always means a bug, in
   CrewSwap or in how it interacts with something else.

## LuaCs missing on a player's game

A player sees this once per connection, about 90 seconds after they first enter a round while
CrewSwap is active:

```text
[CrewSwap] This server uses CrewSwap. To switch between crew, subscribe to and enable the "LuaCsForBarotrauma" Workshop mod (2559634234), then rejoin.
```

The server console logs `[CrewSwap] switch: <player> sent no hello (no client-side LuaCs?)`.

Their game isn't running CrewSwap's client half, almost always because LuaCsForBarotrauma isn't
enabled. They can keep playing normally, without switching. To fix it, follow
[Client install](client-install.md) and rejoin. Checklist:

- Subscribed to [LuaCsForBarotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234)
  and **enabled** in the in-game mod list, with its default settings.
- No leftover launch option from the pre-1.15 LuaCs in Barotrauma's Steam launch options.
- After joining, the F3 console shows `[CrewSwap] client loaded build ...`.

## Out-of-date client

```text
[CrewSwap] Your copy of CrewSwap is out of date or didn't start properly — rejoin to update.
```

The player's copy of CrewSwap is a different build from the server's, or its crew-list hooks
couldn't be installed. Switching stays off for that player until it's fixed:

- **Rejoin.** The server sends its current version on joining.
- After a CrewSwap update, the **server must be restarted** before it sends the new version.
- If the F3 console shows `probes FAILED`, the player's LuaCs version likely differs from what
  CrewSwap expects. Update LuaCsForBarotrauma (unsubscribe and resubscribe if Steam doesn't).

## Ironman

```text
[CrewSwap] CrewSwap is off in Ironman campaigns.
```

This appears once per round. It's expected: CrewSwap doesn't support Ironman yet and stays off,
so Ironman plays exactly as vanilla, including every Home & Harbor crew move. Ironman support
may come in a later version.

## Clicking a row does nothing

- **Is CrewSwap active?** Type `!crewswap status`. It must say `active`.
- **Is it a campaign round?** CrewSwap is off in sandbox, mission and PvP modes.
- **Is your client running it?** Press F3 and look for `[CrewSwap] client loaded build` and
  `hello sent (...), probes ok`. The client leaves the crew list to vanilla until the server has
  answered that hello, and on a game version other than the one the build targets (the console
  then says `[CrewSwap] client: OFF: built for game ...`).
- **`That crew member is not in the list from the server yet.`** The row arrived before the
  server's crew list did. Your client has asked for the list again; click once more a moment
  later.
- **Is the row actually Free?** Greyed rows with a name are taken. A dimmed name means you
  can't take it, and clicking should tell you why.
- **Camera transition?** Clicks during a cinematic are ignored on purpose.

## Row colours look wrong

Row greying and labels are cosmetic. They come from the server's crew state, which is sent on
switches, deaths, round start, settings changes and when a bot is hired, fired or benched (not
when a bot goes unconscious or wakes up). If a row looks stale, it usually corrects itself on the next switch or death.
The server is always the one that decides whether a switch is allowed.

## A crew row disappeared

When someone joins or rejoins, or a bot is hired, fired, renamed or benched, the game sends its
crew list to every player again, and vanilla then drops the rows of crew it takes for bots. With
CrewSwap that includes a player's character while someone else plays it, offline players' bots
and, during the round-start camera pan, your own character. Since 0.13.0 the client puts such a
row back after about two seconds, and the client console (F3) logs
`[CrewSwap] client: row for <name> vanished, restored` once per character and round.

A row stays away when that crew member is dead, has left the crew (for example to a Home & Harbor
outpost), is on the reserve bench, or isn't in the server's crew list (a fired bot). If a row is
still missing after a few seconds, check that your client is running CrewSwap (see
[Clicking a row does nothing](#clicking-a-row-does-nothing)) and include your client console in
the report.

## The round won't end

If everyone is down but Free crew are left, CrewSwap holds the round open for up to 2 minutes
so someone can switch in. Watch chat for the countdown. See [Playing](playing.md#everyone-is-down).

## An offline player's character didn't spawn

With `offlinebots` on (see [Admin commands](admin.md#crewswap-offlinebots-onoff)), every round
start prints `[CrewSwap] offline: ...` lines in the server console:

| Console line | Meaning |
|---|---|
| `offline: <name> is offline: spawned as an AI bot` | It worked. |
| `offline: not spawning <name>: permanently dead` | The character died in Permadeath. |
| `offline: not spawning <name>: discarded` | The player has replaced it with a new character. |
| `offline: not spawning <name>: no job` | The character has no job. |
| `offline: not spawning <name>: waiting for the shuttle` | A new hire still waiting for the respawn shuttle. Vanilla brings it in. |
| `offline: not spawning <name>: has a body` | The character is already in the world. |
| `offline: not spawning <name>: over the cap (<n>)` | More offline characters than free player slots. Only `MaxPlayers` minus the connected players spawn, most recently connected first. Raise `MaxPlayers`, or accept it; nothing is deleted. |
| `offline: offline bots are off: no offline characters spawn` | The `offlinebots` setting is off. |
| `offline: CrewSwap is inactive (locked down or switched off by a FAIL): offline characters not spawned` | CrewSwap isn't running this round. See the `FAIL:` or integrity lines above it and `!crewswap status`. |
| `offline: WARNING: <name> is both a player character and in the bot roster: not spawned` | The save holds this character twice. Run `!crewswap check` before the next save and [report it](#reporting-a-problem). |
| `offline: could not spawn <name>: <error>` | The spawn failed and was rolled back. The character simply isn't in this round, as in vanilla. Please report the error. |

A player who was connected at round start but left before they ever spawned that round gets no
bot until the next round.

## Reporting a problem

Please open an issue on
[GitHub](https://github.com/MrMcEpic/barotrauma-crewswap/issues) and include:

- the CrewSwap version, the game version and the LuaCs version (from the
  `[CrewSwap] running on game ...` console line), and the server's LuaCs line
  (`LuaCs running state entered ... Lua sandbox is ...`)
- the respawn mode, and the CrewSwap settings (`!crewswap status`)
- whether the Home & Harbor DLC is enabled, and its version (the `[CrewSwap] Home & Harbor DLC ...`
  console line)
- every `[CrewSwap]` line from the server console around the problem
- from players, the `[CrewSwap]` lines from their F3 console
- what you did and what you expected

Before posting logs, remove anything personal: IP addresses, server passwords, and player
names if you'd rather keep them private.
