# CrewSwap

**Switch between your crew in Barotrauma multiplayer campaigns, the way you can in singleplayer.**

CrewSwap is a Lua mod for [Barotrauma](https://barotraumagame.com/) that lets players in a multiplayer
campaign take control of any free bot crew member by clicking their row in the crew list. Hand a bot
back, hop into the medic when someone needs patching up, or jump into another crew member when your
character goes down.

- Website: <https://mrmcepic.github.io/barotrauma-crewswap/>
- Documentation: <https://mrmcepic.github.io/barotrauma-crewswap/book/>
- Download: [GitHub Releases](https://github.com/MrMcEpic/barotrauma-crewswap/releases)
- [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3827463751)

> [!IMPORTANT]
> **Game 1.15.41:** CrewSwap 0.13.0 targets Barotrauma **1.15.41** with the **LuaCsForBarotrauma**
> plugin 1.0.125 or newer, and supports the optional **Home & Harbor** DLC. The dedicated server
> needs LuaCs's `DisableLuaSandbox=true` setting (players don't). CrewSwap 0.12.0 (game 1.15.34)
> switches itself off on 1.15.41, 0.11.0 was built for game 1.15.33, and 0.10.0 and older for game
> 1.13.5. See the [changelog](CHANGELOG.md).

> [!WARNING]
> **CrewSwap is a beta.** All of the server-side logic is covered by unit tests and passed an
> 18-scenario automated test run on a real dedicated server, but live switching with two or more human
> players has **not** been fully play-tested yet. Expect rough edges, keep backups of campaigns you care
> about, and please [open an issue](https://github.com/MrMcEpic/barotrauma-crewswap/issues) if something
> behaves oddly.

## A note on how this was made

CrewSwap was built with AI assistance (Claude), under the direction and review of a real software
engineer. It started as a mod for personal use with friends and is shared here in case others enjoy
it too. If you're not comfortable using AI-assisted mods, no hard feelings at all; you don't have to
use it.

## Features

- **Click to switch.** Click a crew member's row in the crew list to take control of them. Rows
  that someone else is playing are greyed out and labelled with that player's name. Dragging rows
  and the order buttons work as usual.
- **Shared pool or own crew.** In `shared` mode any free crew member can be taken. In `own` mode
  you can take your own character, crew you own (hired in `own` mode, claimed by playing them
  first, or assigned by an admin), and crew nobody has claimed yet.
- **Home protection** (on by default). Each player's own character stays theirs: while you are
  playing someone else, other players cannot take your home character.
- **Keep playing after death.** When the character you are driving dies, pick another free crew
  member from the crew list instead of spectating.
- **Per-character wallets.** Money belongs to the character, not the player; round-end pay goes
  to the character you were driving, on a level transition and on save-and-quit alike.
- **Dead crew come back.** Outside Permadeath, crew members who aren't anyone's own character are
  no longer deleted when they die; they return as bots at the start of the next round (with
  vanilla's death penalty after a saved round).
- **Safety first.** Version check on start-up (the mod switches itself off on a game version it
  was not built for, and warns on a different LuaCs version), a patch-install audit, an end-of-round integrity check that
  refuses to write a broken save, a lockdown mode, and 20 kept campaign backups instead of 3.
- **Home & Harbor DLC support.** Crew members can move to and from your outpost as usual, but
  nobody's body is pulled out from under them: a character someone is playing and a dead crew
  member never go to the outpost, players' own characters stay in the crew unless the admin
  allows it, and a dweller who joins the crew can be switched into straight away. Four admin
  settings decide the rest (see [Admin commands](#admin-commands)).
- **Ironman-aware.** CrewSwap stays off in Ironman campaigns.
- **Pure Lua, no C#.** The package ships no C#, so nobody gets a "this mod wants to run code"
  prompt because of CrewSwap, and players keep LuaCs's default sandbox. The server half needs the
  server's Lua sandbox off (`DisableLuaSandbox=true`), because its save safety net uses game types
  the sandbox refuses.

See [Differences from vanilla](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/vanilla-differences.html)
for every behaviour change while the mod is active.

## Requirements

| | Needs |
|---|---|
| Game | Barotrauma **1.15.41.x** (tested on 1.15.41.0) |
| Server | [LuaCsForBarotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234) (Workshop 2559634234, **1.0.125 or newer**, tested with 1.0.125; other versions get a start-up warning, see [Requirements](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/requirements.html)) with **`DisableLuaSandbox=true`** set in the server's `Data/Mods/LuaCsForBarotrauma/SettingsData.xml`, plus CrewSwap |
| Every player | LuaCsForBarotrauma enabled with its **default** settings, plus CrewSwap (downloaded automatically from the server, or subscribed on the Workshop) |
| Home & Harbor DLC (optional) | Supported (tested with 1.29.6; another version only gets a start-up warning). As in vanilla, **every player who joins must own the DLC**. A dedicated server doesn't come with it: copy the `DLC/Home & Harbor` folder from a game install that owns the DLC into the server's game folder and enable it there. |

Since game 1.15, LuaCs is a normal Workshop mod (a native plugin); it no longer replaces the
game executable and needs no launch option. CrewSwap reads the LuaCsForBarotrauma version at
start-up. LuaCs updates through the Workshop, so on any other version CrewSwap logs a
`[CrewSwap] WARNING: built for LuaCs ...` line and keeps going; its patch-install audit, boot
probes and runtime checks still switch it off if something breaks. A different **game** version
does switch it off (`OFF: version mismatch`) until an updated release is out, and so does a
server with the Lua sandbox on (`OFF: the server's Lua sandbox is on`) or with any DLC other than
Home & Harbor enabled (`OFF: an unsupported DLC content package is enabled`).

CrewSwap decides at server start whether Home & Harbor is on, so **turning the DLC on or off
needs a server restart**.

**Turning the sandbox off affects every Lua mod on that server**: they all run unrestricted.
Only run server-side Lua mods you trust alongside CrewSwap.

Players without LuaCsForBarotrauma can still join and play normally; they just can't switch, and
CrewSwap tells them in chat which mod to enable.

## Quick install

Full instructions: [Server installation](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/server-install.html)
and [Client installation](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/client-install.html).

### Server (dedicated)

1. Put [LuaCsForBarotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234) in
   the server's `LocalMods` folder (Workshop item 2559634234) and, with the server stopped, create
   `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` in the server's working folder:

   ```xml
   <?xml version="1.0" encoding="utf-8"?>
   <Configuration>
     <LuaCsForBarotrauma>
       <DisableLuaSandbox Value="true" />
     </LuaCsForBarotrauma>
   </Configuration>
   ```

   Don't use an old "install LuaCs" option that replaces the game executable; that is the
   pre-1.15 LuaCs.
2. Download the CrewSwap zip from [Releases](https://github.com/MrMcEpic/barotrauma-crewswap/releases)
   (a release made for game 1.15) and unzip it into the server's `LocalMods` folder, so you end up
   with `LocalMods/CrewSwap/filelist.xml`.
3. Enable both packages, LuaCs first: add `<package path="LocalMods/LuaCsForBarotrauma/filelist.xml"/>`
   and then `<package path="LocalMods/CrewSwap/filelist.xml"/>` under `<regularpackages>` in the
   server's `config_player.xml` (or enable them in your hosting panel, if it manages that file).
4. Start the server and look for these lines in the console (the two numbers after
   `patches installed` must match, and there must be no `[CrewSwap] FAIL` or `OFF` line):

   ```text
   LuaCs running state entered. Running under commit ..., CSharp is ..., Lua sandbox is disabled
   [CrewSwap] server loaded build <version>
   [CrewSwap] running on game 1.15.41.x (rev ...), LuaCs 1.0.125
   [CrewSwap] no DLC enabled
   [CrewSwap] save folder: ...
   [CrewSwap] admin: config: pool=shared protect=on offlinebots=on owncharacters=refuse dwellerwallet=bank claimedbots=allow finalecheck=warn (defaults)
   [CrewSwap] modules loaded: ...
   [CrewSwap] patches installed: N/N
   [CrewSwap] active: false
   ```

   With Home & Harbor enabled, `[CrewSwap] Home & Harbor DLC <version> enabled` replaces
   `no DLC enabled`. `active: false` is normal here: no campaign is loaded yet. After you load a multiplayer campaign
   and start a round, the console should show `[CrewSwap] round start, active: true`.

### Players

1. Subscribe to [LuaCsForBarotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234)
   and **enable** it in your mod list, with its default settings. (If you still have the old
   pre-1.15 LuaCs launch option in Steam, remove it.)
2. Join a CrewSwap server; the mod downloads automatically. (Or subscribe to CrewSwap on the Workshop.)
3. Optional check: press F3 in game to open the console and look for
   `[CrewSwap] client loaded build <version>`.

## Quick usage

- Open the crew list and **click a crew member's row** to take control of them.
- Greyed rows with a name label are being played by someone else. A dimmed name is a crew member
  you can't take right now, such as another player's home character while home protection is on.
- There's a 3 second cooldown between switches.
- New players can switch once they have spawned in the campaign for the first time.
- Disconnecting hands your current body back to the AI; it isn't killed by the disconnect timer.
- While you're offline, your own character keeps playing as an AI bot each round (unless the admin
  turns `offlinebots` off). You get it back when you rejoin.

More in [Playing with CrewSwap](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/playing.html).

## Admin commands

Type these in chat. They are hidden from public chat (except when CrewSwap is off at start-up, for example for a version mismatch; see [Troubleshooting](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/troubleshooting.html)). `status` works for everyone; the rest
need an admin.

| Command | What it does |
|---|---|
| `!crewswap` or `!crewswap status` | Shows whether CrewSwap is active, the crew pool mode, home protection and the offline-bots setting (plus the Home & Harbor settings when the DLC is on). |
| `!crewswap pool shared` | Any free crew member can be taken (default). |
| `!crewswap pool own` | Players can only switch into their own character, crew they own (hired in `own` mode, claimed by playing them first, or assigned by an admin) and crew nobody has claimed. |
| `!crewswap protect on` | Players' own characters cannot be taken by others (default). |
| `!crewswap protect off` | Players' own characters can be taken while they are free. |
| `!crewswap offlinebots on` | Offline players' characters play as AI bots each round, from the next round (default). |
| `!crewswap offlinebots off` | Offline players' characters don't spawn (vanilla behaviour), from the next round. |
| `!crewswap owncharacters refuse\|allow` | Home & Harbor: whether players' own characters may be sent to the outpost. `refuse` (default): never. `allow`: only when nobody is playing them and their player is connected; that player then gets a new character. |
| `!crewswap dwellerwallet bank\|mover\|refuse` | Home & Harbor: the money of a bot sent to the outpost. `bank` (default): to the campaign bank. `mover`: to the player who sent it (the bank when that's unknown). `refuse`: only bots with an empty wallet can go. |
| `!crewswap claimedbots allow\|claimant` | Home & Harbor, `own` pool: `allow` (default): any manager can send a claimed bot to the outpost and the claimant is told. `claimant`: only the claimant or an admin can. |
| `!crewswap finalecheck warn\|block` | Home & Harbor: a failed integrity check before the DLC's finale. `warn` (default): admins are told and the finale is saved. `block`: the save is blocked and the campaign reloads, like any other failed save. |
| `!crewswap owner "<character>" "<player>"` | Makes a connected player the owner of a crew member (names match case-insensitively, a unique prefix is enough). |
| `!crewswap check` | Re-runs the integrity check and lifts an integrity lockdown if it passes (it can't turn CrewSwap back on after a FAIL). |

The four Home & Harbor settings can be set at any time but only take effect while the DLC is
enabled. Settings are saved per server in `<save folder>/CrewSwap/config.txt`. Details in
[Admin commands and settings](https://mrmcepic.github.io/barotrauma-crewswap/book/guide/admin.html).

## Building from source

```sh
lua5.2 tests/run.lua           # run the unit tests (from the repository root)
tools/package.sh 0.13.0 beta   # writes dist/CrewSwap-0.13.0.zip with BUILD 0.13.0-beta
mdbook serve                   # preview the documentation (book.toml is at the root)
```

Server and clients compare their build string, so everyone must run a copy made from the same
package. See [Contributing](https://mrmcepic.github.io/barotrauma-crewswap/book/contributing.html) and the
[Architecture](https://mrmcepic.github.io/barotrauma-crewswap/book/architecture/overview.html) section.

## Licence

CrewSwap is free software, licensed under the
[GNU Affero General Public License v3.0 only](LICENSE) (AGPL-3.0-only).

## Credits

- [Barotrauma](https://barotraumagame.com/) by FakeFish and Undertow Games, published by Daedalic
  Entertainment. CrewSwap is an unofficial fan mod and is not affiliated with or endorsed by them.
- [LuaCsForBarotrauma](https://github.com/evilfactory/LuaCsForBarotrauma) by evilfactory and
  contributors, which makes Lua mods like this possible.
- Inspired by **Multiplayer Crew Manager** by oiltanker, prior art for multiplayer crew control.
  No code was ported from it; CrewSwap is a separate implementation.
