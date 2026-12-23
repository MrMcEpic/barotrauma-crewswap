# Networking

The client half of CrewSwap is small: it shows which crew members are taken, turns a click on a
Free row into a request, and tidies up after the player's own control changes. Everything else is
decided on the server. The two halves talk through LuaCs `Networking` messages.

## How the mod reaches clients

The whole `mod/CrewSwap/` folder is a content package that the server requires and sends to every
joining client (or that players subscribe to on the Workshop). Lua files do not count as
multiplayer-synced content, so the package contains one synced file,
`Content/crewswap_sync.xml`, an empty `<Items></Items>` item file. That is enough for the game to
treat the package as required and to offer the download.

The package hash covers content files, the name and `modversion`, **not** the Lua. A code change
without a `modversion` change would let clients keep a cached copy with stale scripts. That is why
every release gets a new `modversion` (stamped by `tools/package.sh`) and why the client and server
also compare `BUILD` in the hello.

A client without LuaCsForBarotrauma enabled still receives the package (LuaCs is only an optional
dependency, and the server never sends LuaCs itself) but never runs its Lua. It can play
the campaign as vanilla; it just cannot switch.

## Messages

All messages are reliable LuaCs net messages. Characters are identified by **entity id**
(`Character.ID`, a `UInt16`). Account ids and stable ids are never sent to clients; the only
player-identifying data that goes out is the controller's display name, which every client can see
in the crew list anyway.

| Name | Direction | Payload | Meaning |
|---|---|---|---|
| `crewswap.hello` | client → server | `String` BUILD, `Boolean` probesOk | "My CrewSwap Lua is running, this is my build, and my patches installed." |
| `crewswap.hello?` | server → client | (empty) | "I have no hello from you, please send one." |
| `crewswap.state` | server → client | `UInt16` count, then per crew member: `UInt16` entity id, `String` controller name (`''` if none), `Boolean` free | The crew as this client should see it. |
| `crewswap.request` | client → server | `UInt16` entity id | "I want to drive this character." |
| `crewswap.denied` | server → client | `String` reason, `Single` extra | A request was refused; `extra` is the seconds left for `cooldown`, otherwise 0. |

The `crewswap.state` layout is implemented once, in `core/statecodec.lua`, and used by both sides.

## Hello and state sync

LuaCs drops a server-to-client message that arrives before the client's Lua has registered a
handler for it, and a client message sent before the server lists the sender as connected is lost.
The handshake is shaped around both:

```text
 client                                       server
 ------                                       ------
 load: register crewswap.state / denied
       handlers FIRST
 probe-install patches (sets probesOk)
 register crewswap.hello? handler
 +2 s: crewswap.hello(BUILD, probesOk)  -->   clientBuild[key] = BUILD
       (resent every 5 s, up to 12 times,     BUILD ~= server BUILD or not probesOk:
        until the first crewswap.state)         clientBad[key] = true, tell "out of date"
                                         <--  crewswap.state (this client's view)
 applyState: gotState = true, stop resending
```

- **Why resend.** A hello that lands before the client is in the server's connected list (a slow
  join, a mod download) is lost. The client resends every `HELLO_RETRY_MS = 5000` ms, at most
  `HELLO_TRIES = 12` times, until any `crewswap.state` answers.
- **Why the server asks.** A server Lua reload forgets every hello, while the clients' Lua keeps
  running and would never resend. So the server's `think` watchdog sends `crewswap.hello?` to any
  in-game client it has no hello from, every `HELLO_ASK_EVERY = 5` s, at most `HELLO_ASKS = 12`
  times; the client answers with a fresh hello. The hello tables also survive a server Lua reload
  (`server/main.lua` copies them), and any carried-over hello from a different build is marked bad.
- **No LuaCs on the client.** If a client has been in game for `NO_HELLO_AFTER = 90` s with no hello
  while the mod is active, it is told once:
  `[CrewSwap] This server uses CrewSwap. To switch between crew, subscribe to and enable the "LuaCsForBarotrauma" Workshop mod (2559634234), then rejoin.`
  It is not kicked.
- **Stale or broken copies.** A hello whose `BUILD` differs from the server's, or whose probes
  failed, marks the client bad. It is told
  `[CrewSwap] Your copy of CrewSwap is out of date or didn't start properly — rejoin to update.`,
  and every request it sends is denied as `inactive`.
- **Rejoining starts over.** `client.disconnected` forgets the client's hello state; the new
  session sends a fresh hello.

### When state is sent

`SW.broadcastState()` sends every client that has said hello its own view of the crew: after every
switch and release, on every round start, on any crew death (`character.death`), after a driver
dies, around the round-end restore, after a vanilla bot takeover, after a switch that failed, and when an
admin changes `pool`, `protect` or an owner. With Home & Harbor, a mid-round roster change (a bot
leaving for the outpost, a dweller joining the crew, an event adding someone) marks the state
dirty, and it is broadcast once on the next tick (`SW.flushState`), so a new crew member is
switchable at once. Outside those moves, vanilla fires, hires and benches bots by editing the
crew manager's info lists and sending a CREW packet, with no hook to catch it, so the `think` hook
`SW.watchRoster` reads the roster every `SW.ROSTER_POLL = 0.5` s (the sorted info ids, each marked
if it is on the reserve bench) and broadcasts the state once whenever that changes. A change of
order alone is not a change. The roster watch runs whenever a campaign exists, not only while the
mod is active: the hello is answered while the mod is off too (Ironman, a lockdown), and a client
holding that state restores rows from it (see [Crew-row heal](#crew-row-heal)), so the state must
follow the roster. A roster that can't be read is logged once, not on every poll. The Home &
Harbor settings don't change who is Free, so changing one sends nothing.
`SW.sendState(client)` answers a hello. Clients that never said hello get nothing (nothing would
read it).

The state is **per client** because Free depends on who is asking: under protect, another player's
home is not Free for you; in `own` mode, someone else's character is not Free for you. The server
computes `rules.isFree(view, toggles, requesterKey)` for each recipient. When the mod is inactive,
nothing is Free.

## Click handling

`CSC.onClick` is a prefix on `Barotrauma.CrewManager.CharacterClicked`, the method the crew-list
row's own click path calls (the per-row order button and right-click menus use other paths, so
they stay vanilla).

```text
 click on a row
   not multiplayer, no client, client inactive?  -> vanilla
   not a Character?                              -> vanilla
   not on the player team (e.g. a new dweller)?  -> vanilla (which ignores it too)
   my own current character?                     -> vanilla
   no state for it (not crew / mod not running)? -> vanilla; for a human, also re-send the
                                                    hello (at most every 5 s) and say the
                                                    list is refreshing
   not Free for me:
     nobody drives it and no dialogue/camera
     transition?   -> send request (the server's denial says why), vanilla click still runs
     otherwise     -> vanilla (the row already shows who has it)
   Free:
     PreventExecution
     conversation open?        -> local "Finish the conversation..." message
     camera transition?        -> ignore silently
     within 3 s of last switch -> local "Too fast, wait N more second(s)..." message
     otherwise                 -> crewswap.request(id)
```

Design decisions in the click path:

- **Ask anyway for dimmed rows.** A crew member that is not Free for this player (another player's
  protected home, someone else's in `own` mode, unconscious) still sends a request so the server's
  denial tells the player *why*. The cost is a denial message per click while the mod is inactive,
  which is accepted as useful feedback.
- **No switch during a camera transition.** `CameraTransition` restores its previous character when
  it ends, which would undo the switch and desync input. The client checks
  `CoroutineManager.IsCoroutineRunning('CameraTransition')` and the end-of-round cinematic.
- **Dragging is safe.** Rows can be reordered by dragging. Vanilla's list treats a drag as a
  reorder and only reports a click for a press and release in the same position, so a drag never
  sends a request. Row rebuilds are also
  skipped while a row is being dragged.
- **The client cooldown is a courtesy.** It saves a round trip; the server enforces the same 3 s.
- **The client waits for the server.** `CSC.isActive()` is true only once the server has answered
  the hello (`gotState`) and the game version matches `EXPECT_GAME` (an unreadable version is left
  to the server's gate). Until then clicks, row styling, rebuilds and the heal all leave the crew
  list to vanilla.
- **An unlisted row asks again.** A human crew row with no state entry usually arrived before the
  state that lists it. Instead of doing nothing, the click re-sends the hello (at most every
  `CLICK_HELLO_EVERY = 5` s) and shows `That crew member is not in the list from the server yet.
  Refreshing it; try again in a moment.`

## Row styling

`CSC.onRowAdded` (postfix on `CrewManager.AddCharacterToCrewList`, whose return value is the new
row, or nil if the row already existed) records the row and its original colours. `CSC.styleRow`
then:

- **taken** (state has a controller name): row, hover and name greyed, plus a right-aligned label
  with the controller's name;
- **not Free for this player**: name dimmed;
- otherwise: the original colours.

Vanilla only builds objective icons for rows that were bots when created, so every 0.5 s
`checkFlips` rebuilds (remove and re-add at the same index) any row whose character's `IsPlayer`
changed since it was built. Each step of a rebuild is wrapped, and a rebuild that loses the row
leaves it to the heal below. Rows built before the client's Lua started (for example after a client
`reloadlua`) are adopted from the state on the next restyle.

## Crew-row heal

Vanilla's client `CrewManager.UpdateCrewManagerIfNecessary`, run on every CREW packet (a join or
rejoin, a hire, fire, rename or bench move), removes the row and info of every `IsBot` character
missing from the packet's list, which names real bots only. Every undriven CrewSwap body is an AI
character (see [Overview](overview.md#why-every-crew-body-is-spawned-ai-capable)), so a player's
home while someone else drives it, an offline player's bot, or the player's own body while
`Controlled` is still nil during the round-start camera pan all lost their rows, and nothing could
be clicked to switch back until the next round.

`CSC.heal(cm)` runs after every state and with `checkFlips` every 0.5 s. For each id in the current
state whose character should have a row (`CSC.shouldHaveRow`: alive, not removed, on `Team1`, not
on the reserve bench) but has none, it notes when the row went missing. After `HEAL_GRACE = 2` s,
and never mid-drag, it puts the row back: first `AddCharacter(c, false, false)`, then
`AddCharacter(c)`, then the row-only `AddCharacterToCrewList(c)`, each in `pcall`, stopping at the
first that leaves a row. `AddCharacter` skips characters and infos it already holds, so nothing is
duplicated; it compares infos by reference, though, so a same-id info copy that is not `c.Info`
(the copy vanilla reads for a bot back from the reserve bench mid-round) is removed first, as
vanilla's own spawn path does. Each restore is logged once per character and round
(`row for <name> vanished, restored`).

The grace covers a fired bot: its row goes with the CREW packet a moment before the server's
roster watch sends a state without it, so restoring at once could bring it back. `checkFlips`
keeps the entry of a live listed crew member whose row is gone, so the heal can bring it back, and
`roundEnd` clears the state and the heal bookkeeping (the next round's state lists the new bodies).

**Design decision: heal afterwards, not a prefix.** A prefix on `UpdateCrewManagerIfNecessary`
could add CrewSwap's infos to its list argument instead. But the LuaCs plugin hands a `List<T>` argument to Lua as a copied table, so an in-place
append isn't guaranteed to reach the list, and writing a table back would fail the cast to
`List<CharacterInfo>`. The heal doesn't depend on it.

## Own control change

`CSC.think` watches `Game.Client.Character`. When it changes from one non-nil character to another,
the client sets its local cooldown, shows `[CrewSwap] Now playing <name>` and runs the housekeeping
that singleplayer's character selection does and multiplayer skips: close the command UI, clear the
inventory drag slot, `HintManager.OnChangeCharacter()`, refresh an open Talents tab, and reset or
auto-hide the crew list and chat box depending on whether the new body is operating something. Each
step is wrapped separately, so one failing call cannot block the others or re-fire every frame.

## Denials

Server-side denials use `crewswap.denied` for clients that said hello (shown on screen and in chat,
in red) and a private server chat line for clients that did not. The wording comes from
`core/rules.message`, shared by both sides, so the client never needs its own copy of the text.
