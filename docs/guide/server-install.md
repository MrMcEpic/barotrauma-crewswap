# Server install

This page covers a **dedicated server**, which is what CrewSwap is built and tested on. See
[Hosting from the game client](#hosting-from-the-game-client) at the end for the in-game
"Host server" button.

Before you start, **back up your server's multiplayer saves** (the `Multiplayer` folder in the
server's Barotrauma data folder). CrewSwap is beta software.

## 1. Install LuaCsForBarotrauma and turn off the server sandbox

CrewSwap needs [LuaCsForBarotrauma](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234)
(Workshop item 2559634234), version 1.0.125 or newer for this CrewSwap build (older builds can't
install CrewSwap's patches on game 1.15.41). Since game 1.15 it is a
normal content package (a native plugin), not a replacement game executable.

1. **Install the mod on the server.** Put the LuaCsForBarotrauma package in the server's
   `LocalMods` folder (for example, download Workshop item 2559634234 with SteamCMD
   for Barotrauma's app id 602960 and copy the folder in), or use your hosting panel's
   Workshop-mod option. Don't use an old "install LuaCs" panel option or patch zip that replaces
   the game executable: that is the archived pre-1.15 LuaCs and it breaks a 1.15 server.
2. **Turn the Lua sandbox off on the server.** With the server stopped, create
   `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` inside the server's **working folder** (the
   folder the server is started from, normally the one with the server executable):

   ```xml
   <?xml version="1.0" encoding="utf-8"?>
   <Configuration>
     <LuaCsForBarotrauma>
       <DisableLuaSandbox Value="true" />
     </LuaCsForBarotrauma>
   </Configuration>
   ```

   - Don't edit `LocalMods/LuaCsForBarotrauma/Config/SettingsShared.xml` instead. Those are the
     package's defaults, and every LuaCs update overwrites them.
   - The setting can't be changed from the server console (LuaCs protects it) and only takes
     effect after a restart.
   - CrewSwap ships no C#, so `CsRunPolicy` doesn't matter to it. Adding
     `<CsRunPolicy Value="Disabled" />` next to `DisableLuaSandbox` in the same file is optional
     hardening.
   - With the sandbox off, **every** server-side Lua mod runs unrestricted. Only run Lua mods you
     trust on this server. See [Requirements](requirements.md#the-server-needs-the-lua-sandbox-off).
3. **Keep the default save folder** (`savepath` empty in the server's `config_player.xml`). LuaCs
   only lets Lua write under the default save folder.

Only the server needs this. Players use LuaCsForBarotrauma with its default settings.

## 2. Put CrewSwap in `LocalMods`

Download the CrewSwap release and copy the `CrewSwap` folder into your server's `LocalMods`
folder, which sits next to the server executable. The result should look like this:

```text
<server folder>/
  LocalMods/
    CrewSwap/
      filelist.xml
      ModConfig.xml
      Content/crewswap_sync.xml
      Lua/crewswap/...
```

A few rules:

- The folder must be named `CrewSwap`, and `filelist.xml` must be directly inside it.
- Copy only the mod folder. Don't put the repository's `tests/` or `docs/` folders on the
  server. The server sends everything in the mod folder to every joining player.
- **Never put your own files in `LocalMods/CrewSwap`.** CrewSwap keeps its settings and
  runtime files in the server's save folder instead (see [Admin commands](admin.md#the-config-file)).

`Content/crewswap_sync.xml` is an empty item file. It is there on purpose: it makes CrewSwap a
*synced* content package, so the server requires it and sends it to players who don't have it.

## 3. Enable it

A dedicated server reads its enabled content packages from **`config_player.xml`** in the
server's working folder, not from `serversettings.xml`. **Stop the server first**, then add
LuaCsForBarotrauma and then CrewSwap under `<regularpackages>`, in that order:

```xml
<contentpackages>
  <corepackage path="Content/ContentPackages/Vanilla.xml" />
  <regularpackages>
    <package path="LocalMods/LuaCsForBarotrauma/filelist.xml" />
    <package path="LocalMods/CrewSwap/filelist.xml" />
    <!-- your other mods -->
  </regularpackages>
</contentpackages>
```

CrewSwap's `filelist.xml` declares LuaCsForBarotrauma as an optional dependency that CrewSwap
sorts below, so the game's automatic mod ordering keeps LuaCs first. It is optional on purpose:
players without LuaCs must still be able to join.

Keep the server setting that allows mod downloads switched on (it is on by default), so
players receive CrewSwap when they join.

If your hosting panel manages `config_player.xml` for you, enable the mod in the panel instead,
and check after the next restart that the line is still there.

## Home & Harbor DLC

This step is optional: CrewSwap runs with or without the Home & Harbor DLC. Skip it if you don't
use the DLC.

1. **Copy the DLC onto the server.** The dedicated server's install doesn't include DLC content.
   On a machine where the game owns Home & Harbor, find the `DLC/Home & Harbor` folder in the
   game's install folder and copy it, as is, to `DLC/Home & Harbor` in the server's game folder.
2. **Enable it** in the server's `config_player.xml` (server stopped), like any other content
   package. Every player who joins must own Home & Harbor: that is a vanilla rule for every
   enabled DLC.
3. **Restart to switch it on or off.** CrewSwap decides once, at start-up, whether it runs in Home
   & Harbor mode. Turning the DLC on or off always needs a server restart.

CrewSwap supports Home & Harbor only. With any other DLC enabled it stays off. Enabling Home &
Harbor in a running campaign is fine for CrewSwap; disabling it later drops the outposts' dwellers
and player-owned outposts, which is vanilla behaviour, not CrewSwap's. The crew, its CrewSwap ids
and wallets carry over either way.

## 4. Start the server and check the console

Start the server and look for these lines in the server console or log:

```text
LuaCs running state entered. Running under commit <game build>, CSharp is <enabled|disabled>, Lua sandbox is disabled
[CrewSwap] server loaded build <build>
[CrewSwap] running on game 1.15.41.<n> (rev <game build>), LuaCs 1.0.125
[CrewSwap] no DLC enabled
[CrewSwap] save folder: <path>
[CrewSwap] admin: config: pool=shared protect=on offlinebots=on owncharacters=refuse dwellerwallet=bank claimedbots=allow finalecheck=warn (defaults)
[CrewSwap] modules loaded: game, patch, selftest, spawn, identity, switch, offline, presence, roundend, death, crewdown, safety, admin, dlc
[CrewSwap] patches installed: N/N
[CrewSwap] active: false
```

- The first line is LuaCs's own. It must say `Lua sandbox is disabled`; if it says `enabled`,
  CrewSwap prints the sandbox `OFF` line from the table below instead of the rest.
- `LuaCs 1.0.125` is the LuaCsForBarotrauma package version. `rev` is the game's own build
  revision, printed for bug reports only.
- `patches installed: N/N`, with both numbers the same, means every patch went in.
- With Home & Harbor enabled, `no DLC enabled` reads `[CrewSwap] Home & Harbor DLC <version>
  enabled` instead. If that version isn't the tested one (1.29.6), a `[CrewSwap] WARNING: built for
  Home & Harbor 1.29.6, running on <version>; continuing` line follows. CrewSwap keeps running.
- If the LuaCs version isn't the tested one, a `[CrewSwap] WARNING: built for LuaCs ...` line
  appears soon after the `running on game` line. CrewSwap keeps running; see the warning signs below.
  If the LuaCsForBarotrauma package can't be found, the line says `LuaCs unknown` and the
  warning says `running on unknown`.
- `active: false` is normal at this point, because no campaign is loaded yet.
- Note the **save folder** path. CrewSwap's config file and in-game self-test switch live in
  a `CrewSwap` folder inside it.

Then load or start a multiplayer campaign and start a round. You should see:

```text
[CrewSwap] round start, active: true
```

**Warning signs:**

| Console line | Meaning |
|---|---|
| `[CrewSwap] OFF: the server's Lua sandbox is on. ...` | `DisableLuaSandbox` isn't `true` on the server. Do step 1 and restart. See [Troubleshooting](troubleshooting.md#the-servers-lua-sandbox-is-on). |
| `[CrewSwap] OFF: version mismatch (...)` and no `patches installed` line | Wrong game version (or the version couldn't be read): CrewSwap is off. See [Troubleshooting](troubleshooting.md#crewswap-is-off-for-this-game-version). |
| `[CrewSwap] OFF: an unsupported DLC content package is enabled (...)` | A DLC other than Home & Harbor is enabled on the server. CrewSwap doesn't support it yet. See [Troubleshooting](troubleshooting.md#an-unsupported-dlc-is-enabled). |
| `[CrewSwap] OFF: Home & Harbor is enabled but its code is not loaded` | The DLC package is enabled but its code didn't start. See [Troubleshooting](troubleshooting.md#home--harbor-is-enabled-but-its-code-didnt-load). |
| `[CrewSwap] WARNING: built for Home & Harbor <expected>, running on <found>; continuing` | A different Home & Harbor version than the one tested. CrewSwap keeps running; the patch check still switches it off if a method it guards changed. |
| `[CrewSwap] WARNING: built for LuaCs <expected>, running on <found>; ...` | A different LuaCs version than the one tested. CrewSwap keeps running; check that `patches installed` shows both numbers the same and that no `FAIL` line follows. See [Troubleshooting](troubleshooting.md#different-luacs-version). |
| `[CrewSwap] FAIL: <reason>` | CrewSwap switched itself off. See [Troubleshooting](troubleshooting.md#crewswap-switched-itself-off-fail). |
| `[Lua] '<class>.<method>' has multiple overloads, assuming ...` naming a CrewSwap target | LuaCs had to guess which method to patch. Report it: CrewSwap names the parameter types of every patch it can, so this means the game changed. |
| No `[CrewSwap]` lines at all | The mod isn't enabled, or LuaCsForBarotrauma isn't enabled or running on the server. |

## 5. Tell your players

Every player who wants to switch needs the **LuaCsForBarotrauma** Workshop mod enabled, with
its default settings. Point them to [Client install](client-install.md). Players without it can
still join and play, but they can't switch.

## Updating CrewSwap

1. Stop the server.
2. Replace `LocalMods/CrewSwap` with the new version. Your settings live in the save folder,
   so you lose nothing.
3. Start the server and check the console as in step 4.

The server packs the mod for download **once, at start-up**, so a new version only reaches
players after a restart. Players get it automatically when they next join. Anyone who is still
running an old copy is told in chat to rejoin.

## Removing CrewSwap

End the session on a **saved** round end (a level transition or save-and-quit). Before every
save, CrewSwap puts every player back in their own character, so the save is in vanilla shape.
Then stop the server and remove the `config_player.xml` line. The campaign keeps loading in
vanilla, which ignores CrewSwap's extra save data. From then on vanilla rules apply again:
dead bots are deleted, and bots' money isn't kept. See the [FAQ](faq.md).

## Hosting from the game client

CrewSwap is built and tested for **dedicated servers**. The server half needs LuaCsForBarotrauma
with `DisableLuaSandbox=true`. A server started with the in-game "Host server" button runs from
the host's game folder, so it reads the same `Data/Mods/LuaCsForBarotrauma/SettingsData.xml` as
the host's own game: turning the sandbox off for that server turns it off for the host's game
too, which then runs every Lua mod it loads, including ones from servers the host joins,
unrestricted. This setup hasn't been tested, and we recommend a dedicated server instead. If you
try it anyway, enable LuaCsForBarotrauma and CrewSwap in the host's mod list, and check the
host's console for the lines in step 4. If you see `[CrewSwap] round start, active: true`, it is
running.
