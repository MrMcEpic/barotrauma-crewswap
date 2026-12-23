# Requirements

## Versions

| Component | Version this CrewSwap build was made for |
|---|---|
| Barotrauma | **1.15.41.x** (any 1.15.41 revision; tested on 1.15.41.0). 1.15.34 and other older games are refused. |
| LuaCsForBarotrauma | **1.0.125 or newer** (tested with 1.0.125), the Workshop mod ([Workshop item 2559634234](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234)); other versions get a warning, and 1.0.124 and older can't install CrewSwap's patches on game 1.15.41 |
| Home & Harbor DLC (optional) | **1.29.6** (tested); other versions get a warning. See [Home & Harbor](#home--harbor) |

Since game 1.15 ("DLC Companion Update"), Barotrauma supports code mods natively and LuaCs is an
ordinary Workshop mod (a native plugin content package called **LuaCsForBarotrauma**). It no
longer replaces the game's executable, and the old executable-replacing LuaCs is archived.
CrewSwap 0.10.0 and older were built for game 1.13.5 with that old LuaCs; they don't run on 1.15.
CrewSwap 0.11.0 was built for 1.15.33, and 0.12.0 for 1.15.34; both switch themselves off on
1.15.41. Game 1.15.40 changed `Character.Create`, and LuaCs builds before 1.0.125 still hook the
old signature, so their character events don't work properly there; players and the server need **LuaCsForBarotrauma 1.0.125
or newer**.

CrewSwap reaches deep into the campaign's save code, so it is strict about the game version.
When the server starts, CrewSwap checks, in this order:

- **The server's Lua sandbox.** The server needs `DisableLuaSandbox=true` for LuaCsForBarotrauma
  (see [below](#the-server-needs-the-lua-sandbox-off)). If the sandbox is on, CrewSwap **turns
  itself off**, says why in the console and in chat, and the campaign carries on as plain vanilla.
  See [Server Lua sandbox is on](troubleshooting.md#the-servers-lua-sandbox-is-on).
- **Game version.** If it doesn't match, CrewSwap **turns itself off completely**. It installs
  nothing and tells players in chat, and the campaign carries on as plain vanilla. Each client
  checks the game version too and leaves its crew list to vanilla on another version (the game
  doesn't let players join a server on a different version anyway). See
  [Version mismatch](troubleshooting.md#crewswap-is-off-for-this-game-version).
- **LuaCs version.** LuaCsForBarotrauma updates itself through the Workshop, so a different
  version doesn't turn CrewSwap off. It logs a warning in the server console and keeps going. Its
  other checks still guard the campaign: if any patch fails to install, if LuaCs fails a start-up
  probe the save gate depends on, or if one of the start-up or runtime checks fails (the live
  crew-list check on the first campaign round, the AI-body audit, the required game API checks),
  CrewSwap switches itself off (the optional in-game selftest only reports problems in the console
  and doesn't switch it off). See [Different LuaCs version](troubleshooting.md#different-luacs-version).
- **DLC.** Each enabled content package that is a DLC is checked once, at server start. Home &
  Harbor is supported and switches on CrewSwap's Home & Harbor mode (a different Home & Harbor
  version only gets a console warning). **Any other DLC keeps CrewSwap off**, because it has never
  been checked against it. See [Unsupported DLC](troubleshooting.md#an-unsupported-dlc-is-enabled).

> When Barotrauma updates, CrewSwap stays off until a matching CrewSwap release comes out. This
> is on purpose: a mod that patches save code should never guess. If something misbehaves after a
> LuaCs update, include the console's `running on game ..., LuaCs ...` line when you report it.

## The server needs the Lua sandbox off

LuaCsForBarotrauma runs Lua in a **sandbox** by default. The sandbox hides most game and .NET
types from Lua. CrewSwap's client half works fine inside it, but its server half doesn't: the
safety net raises the game's rolling save backups to 20 (`SaveUtil.MaxBackupCount`), and the
sandbox refuses the `SaveUtil` type outright. CrewSwap won't run without those backups, so the
**dedicated server** needs the LuaCs setting `DisableLuaSandbox=true`.
[Server install](server-install.md#1-install-luacsforbarotrauma-and-turn-off-the-server-sandbox)
shows how to set it.

- **Only the server.** Players keep LuaCs's default settings. Nothing about the sandbox, C# or
  `CsRunPolicy` changes on a player's game.
- **It affects every Lua mod on that server.** With the sandbox off, any server-side Lua mod can
  reach the file system, reflection and every game type. Only run Lua mods you trust on a server
  set up this way.
- **CrewSwap ships no C#.** It doesn't need LuaCs's `CsRunPolicy`; on the server you can leave it
  at its default or set it to `Disabled`.

## Game modes

| Mode | CrewSwap |
|---|---|
| Multiplayer campaign: respawn modes MidRound, BetweenRounds, None | Active |
| Multiplayer campaign: Permadeath (Ironman off) | Active |
| Multiplayer campaign: Ironman | **Off** (vanilla Ironman rules apply) |
| Sandbox, mission and PvP rounds | Off |
| Any of the above with the Home & Harbor DLC enabled on the server | Same as without it (supported since 0.12.0) |
| Any mode with another DLC enabled on the server | **Off** (not supported yet) |
| Singleplayer | Not applicable (the game already lets you switch) |

MidRound and Permadeath get the most testing. BetweenRounds and None are supported, but they get
lighter testing.

## Home & Harbor

CrewSwap 0.12.0 and later support the **Home & Harbor** DLC. Without the DLC nothing changes.

- **Every player needs to own it.** This is a vanilla rule: when a DLC is enabled on a server,
  every player who joins must own that DLC. CrewSwap adds nothing to it.
- **The server needs the DLC files.** The dedicated server's install doesn't include the DLC.
  Copy the `DLC/Home & Harbor` folder from a game install that owns Home & Harbor into the
  server's game folder (same relative path), then enable the package on the server. See
  [Server install](server-install.md#home--harbor-dlc).
- **Turning the DLC on or off needs a server restart.** CrewSwap decides at start-up whether
  it runs in Home & Harbor mode and keeps that until the server restarts. The console says
  which: `[CrewSwap] Home & Harbor DLC <version> enabled` or `[CrewSwap] no DLC enabled`.
- **Ironman.** CrewSwap stays off in Ironman campaigns, with or without the DLC, and leaves the
  DLC's crew moves entirely to vanilla.

What CrewSwap changes when the DLC moves crew members to and from an outpost is described in
[Differences from vanilla](vanilla-differences.md#home--harbor), and the four settings for it are
in [Admin commands](admin.md#home--harbor-settings).

## Who needs what

| | LuaCsForBarotrauma | CrewSwap |
|---|---|---|
| **Dedicated server** | Installed and enabled, with `DisableLuaSandbox=true` ([Server install](server-install.md)) | In the server's `LocalMods` folder and enabled, listed after LuaCsForBarotrauma |
| **Every player who wants to switch** | Subscribed and enabled, default settings ([Client install](client-install.md)) | Downloaded automatically from the server on joining (subscribing on the Workshop is optional) |
| **Players without LuaCsForBarotrauma** | none | Can still join and play normally; they just can't switch |

Some more detail:

- **Clients run sandboxed Lua.** CrewSwap's client half is pure sandboxed Lua and ships no C#.
  Players never need to accept a "run C# code" prompt or change a sandbox setting for CrewSwap.
- **CrewSwap's LuaCs dependency is optional.** Its `filelist.xml` names LuaCsForBarotrauma as an
  *optional* dependency, ordered so CrewSwap sits below it in the mod list. A hard dependency would
  make the game refuse to enable CrewSwap for a player without LuaCs, and since the server never
  sends LuaCs to players, that player could be kept out of the server.
- **Players without LuaCsForBarotrauma are never kicked.** Once per connection, about 90
  seconds after they first enter a round while CrewSwap is active, they get one chat line
  naming the Workshop mod to enable. They get no notice in a non-campaign round, under Ironman
  or while CrewSwap is off.
- **Mod downloads must be allowed** on the server (the vanilla server setting, on by default),
  so joining players receive CrewSwap automatically.
- **Keep the default save folder** on the server. LuaCs only lets Lua write files under the
  game's default save folder, so a custom save path (`savepath` in `config_player.xml`) would make
  CrewSwap's recovery file and config writes fail.

## Platforms

- **Server:** any platform the Barotrauma dedicated server and LuaCsForBarotrauma support
  (Windows or Linux). CrewSwap itself is plain Lua and has no platform-specific parts.
- **Clients:** any platform LuaCsForBarotrauma supports. It is a normal Workshop mod now, so no
  launch option or installer is involved; check its Workshop page for platform notes.
