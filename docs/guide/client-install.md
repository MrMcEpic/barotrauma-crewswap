# Client install

To switch between crew members, you need the **LuaCsForBarotrauma** Workshop mod enabled.
CrewSwap itself downloads automatically when you join a server that runs it.

## 1. Enable LuaCsForBarotrauma

1. Subscribe to
   [LuaCsForBarotrauma on the Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=2559634234)
   (Workshop item 2559634234). This CrewSwap build needs game 1.15.41 and LuaCsForBarotrauma
   1.0.125 or newer; the Workshop keeps LuaCs up to date as long as you stay subscribed.
2. **Enable it in the in-game mod list**, like any other mod. Since game 1.15 LuaCs is a normal
   content package (a native plugin): there is no launch option, installer or replaced game
   executable any more. If you set up the old LuaCs launch option for game 1.13 or earlier, remove
   it from Barotrauma's launch options in Steam.
3. **Keep LuaCs's default settings.** Leave its Lua sandbox on and don't change `CsRunPolicy`.
   CrewSwap doesn't need either changed on your game. (The server is a different matter: its
   admin sets `DisableLuaSandbox=true` there. That never affects your game.)

If the server runs the **Home & Harbor** DLC, you must own it to join. That is the game's own rule
for every DLC, not CrewSwap's; CrewSwap needs nothing extra for it on your side.

The first time you enable LuaCs, the game may ask you to approve running a code mod. That prompt
is the game's own, for LuaCs.

### Do I need to enable C#?

**Not for CrewSwap.** CrewSwap's client half is pure sandboxed Lua and ships no C#. If the game asks you to enable C# for
the session, the request comes from a different mod on that server.

## 2. Get CrewSwap

You don't need to do anything. When you join a server that runs CrewSwap, the game offers to
download it like any other server mod. Accept the download.

You can also subscribe to CrewSwap on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3827463751) if you like. If your copy differs from
the server's, the game uses the server's version for that session.

## 3. Check that it's working

Join the server, then open the in-game console with **F3**. You should see:

```text
[CrewSwap] client loaded build <build>
[CrewSwap] client: hello sent (1), probes ok
```

- A second line like `hello sent (2)` a few seconds later is fine. The client retries until the
  server answers.
- `probes FAILED`, or a `[CrewSwap] client: patch ... failed`, `crewList access failed` or
  `missing <class>` line, means CrewSwap couldn't set
  up its crew-list hooks on your client. Usually your LuaCs version doesn't match the one this
  CrewSwap release was made for. See [Troubleshooting](troubleshooting.md).
- No `[CrewSwap]` lines at all means LuaCsForBarotrauma isn't enabled or isn't running.

If it isn't working, you'll get one of these chat messages: the first once per connection, about 90 seconds after you first enter a round while CrewSwap is active, the
second as soon as you join:

| Message | What to do |
|---|---|
| `[CrewSwap] This server uses CrewSwap. To switch between crew, subscribe to and enable the "LuaCsForBarotrauma" Workshop mod (2559634234), then rejoin.` | LuaCsForBarotrauma isn't enabled on your game. Go back to step 1, then rejoin. |
| `[CrewSwap] Your copy of CrewSwap is out of date or didn't start properly — rejoin to update.` | Your copy differs from the server's, or failed to start. Rejoin. If it keeps happening, update LuaCs and unsubscribe/resubscribe CrewSwap. |

You can keep playing
normally either way. You just can't switch until it's fixed.

Now read [Playing](playing.md).
