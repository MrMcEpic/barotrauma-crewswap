# Lifecycle

This page follows a campaign from server start to save, in the order things happen. Method names
are the real patch targets; see [Patches](patches.md) for the full list.

## Load and boot

`ModConfig.xml` autoruns `server/main.lua` on the server and `client/main.lua` on each client.

On the server, `server/main.lua`:

1. Prints `[CrewSwap] server loaded build <BUILD>`.
2. Creates the global `CS` table. After a server Lua reload it carries over what the clients'
   hellos said, because the clients' Lua keeps running and would never resend on its own.
3. Defines `CS.fail` and a `roundStart` hook that repeats the failure notice while one is recorded.
4. **Start-up gate.** Requires `CSActive == true` (the LuaCsForBarotrauma plugin's sandbox off, from
   its `DisableLuaSandbox` setting) and otherwise prints `[CrewSwap] OFF: the server's Lua sandbox
   is on ...`. Then it lists the enabled content packages, reads `Barotrauma.GameMain.Version`, the
   `ModVersion` of the `LuaCsForBarotrauma` package and (for the log only) the game's
   `AssemblyInfo.GitRevision`, prints `[CrewSwap] running on game <v> (rev <rev>), LuaCs <version>`,
   and compares them with `core/version`. Last, it classifies every enabled DLC package and checks
   whether the Home & Harbor types resolve: Home & Harbor with its code loaded sets
   `CS.dlc.homeHarbor = true` and prints `[CrewSwap] Home & Harbor DLC <v> enabled`, no DLC prints
   `[CrewSwap] no DLC enabled`. On any failure (a sandboxed server, a game-version mismatch or
   unreadable version, any other DLC, a DLC package and code that disagree) it prints an `[CrewSwap] OFF: ...` line, registers a once-per-round chat notice and
   **returns**: no module is loaded and no patch is installed. A different (or unreadable) LuaCs
   version only prints `[CrewSwap] WARNING: built for LuaCs <expected>, running on <found>;
   continuing (patch audit and boot probes still guard)` and boot carries on; so does a Home &
   Harbor version other than the expected one, with its own warning.
5. Defines `CS.recomputeActive` and a `roundStart` hook that recomputes it.
6. Loads the server modules in dependency order. Each module installs its patches and hooks at
   load time and registers its selftest checks.
7. Prints `modules loaded: ...` and `patches installed: N/N` (42 on the current build, 44 with Home & Harbor), then
   computes `CS.active`.
8. If `<SaveFolder>/CrewSwap/selftest` exists, runs the in-game selftest one second later.

If the server Lua is reloaded mid-campaign, `server/identity.lua` notices a loaded campaign it has
not seen and re-matches every crew member to its stable id from the mirror file, minting nothing
(see [Persistence](persistence.md#recovery-after-a-lua-reload-or-a-mod-off-gap)).

On a client, `client/main.lua` registers its `crewswap.state` / `crewswap.denied` handlers first (a
server message that arrives before its handler is registered is dropped), probe-installs its two
patches, registers the `crewswap.hello?` handler, and sends its hello two seconds later (all
handlers are in place before the first hello goes out). See [Networking](networking.md).

## Campaign load

`MultiPlayerCampaign.Load` runs whenever a campaign is loaded: a fresh load from the lobby, the
reload vanilla does after a failed round, or a backup an admin picks.

- While vanilla builds each `CharacterInfo` from XML, the postfix on the
  `CharacterInfo(ContentXElement, Identifier)` constructor reads `crewswap_id` and the `crewswap_*`
  record fields into `CS.pending[info.ID]`.
- The `MultiPlayerCampaign.Load` postfix reads `<CrewSwap campaignguid>`, builds a fresh registry,
  binds every live crew info to its pending sid, records duplicate sids in `CS.dupes`, and fills
  any gaps from the mirror. It logs `identity: load bound N of M crew, campaign <guid>`.
- The `MultiPlayerCampaign.LoadCampaign` postfix (in `safety.lua`) takes the integrity baseline
  and, if the save holds the same sid on two crew members, locks down at once.

## Round start and spawning

As vanilla spawns bodies:

- `Character.Create` prefix (`spawn.lua`): for a remote-player spawn with an info in a campaign,
  `p['hasAi'] = true`. Every campaign crew body is therefore an `AICharacter`.
- `CrewManager.InitRound` postfix and the `character.created` hook (`roundend.lua`): each roster
  bot's wallet balance and salary are restored from its record. `character.created` covers bots
  created inline (the first round of a campaign) and bench spawns, which never pass through
  `InitRound`.

Then the `roundStart` hooks run:

- `CS.recomputeActive()`; the console shows `[CrewSwap] round start, active: true|false`.
- On the first campaign round, `G.checkLiveList()` proves the real crew list converts.
- The spawn audit: any connected client whose body is not an AI body is a `CS.fail`.
- Round-end flags are reset; kept dead crew and staged wallets from the last round are cleared.
- `safety.lua` clears the save-block flags, resets the list of legitimate removals and takes the
  round-start integrity snapshot.
- **Offline bots** (`offline.lua`, called first by `presence.lua`'s `roundStart` handler, so
  placement already sees them): stale round flags are cleared, then every offline owner's
  character is spawned as an AI bot. See [Offline players' characters](#offline-players-characters).
- **Placement** (`presence.lua`): with protect **on**, everyone stays in their home body. With
  protect **off**, each player is moved into the character they last played (the record with
  their account key in `last` and the latest `lastAt`), if it is Free for them.
- `SW.broadcastState()` sends every client running CrewSwap's client half its view of the crew.

## Switch

```text
 client                                   server
 ------                                   ------
 click a Free crew row
 CharacterClicked prefix
   PreventExecution
   guards: dialogue? camera transition?
           3 s cooldown (local)
   crewswap.request(UInt16 entity id)  -->
                                          SW.request
                                            stale/bad client? -> 'inactive'
                                            rules.validate(req, G.view(ch), toggles, ctx)
                                          SW.switch(client, target)
                                            SetClientCharacter(client, nil)
                                            old:ClearInputs(); old.AIController:Reset()
                                            SetClientCharacter(client, target)
                                            record.last / lastAt; own-pool claim
                                            Permadeath: adopt as new home?
                                          SW.broadcastState()
                                      <-- crewswap.state (to every client that said hello)
 think: Game.Client.Character changed
   housekeeping, "Now playing <name>",
   restyle rows
```

Points worth knowing:

- **Two `SetClientCharacter` calls.** Vanilla sends `ControlEventData(null)` for the body being left
  only when a client is set to `nil`; a direct body-to-body switch skips it and leaves a stale
  "is a player" flag on other clients (breaking crew-list markers and the death prompt's bot list).
  Releasing first and then binding avoids that.
- **`ClearInputs()` and `AIController:Reset()`** on the old body make it pause briefly and then
  pick up its orders again, the way singleplayer does.
- **Never `TryTakeOverBot`, never `RenamingEnabled`.** Vanilla's takeover discards the client's CCD,
  moves salary and allows a free rename.
- **Validation is entirely server-side.** The client's guards only spare a round trip.
  `rules.validate` checks, in order: the mod is active, a round is running and not ending, the
  requester is in game and synced, they have a campaign character (`nohome` otherwise), they are
  not a voluntary spectator, not a traitor, not in a conversation, and off cooldown; and that the
  target is crew, has no controller, is alive, conscious, not removed, an AI body, and allowed by
  the toggles.
- **First come, first served.** Requests are handled one at a time on the server's main thread;
  the second request for the same body finds a controller and is denied with `taken`.
- **A permadeath-set spectator is un-spectated.** A Permadeath kill sets `SpectateOnly` on the
  driver in vanilla, and vanilla's ownership loop would kill the new body at once. `SW.switch`
  clears it, but a player who *chose* to spectate in the lobby cannot switch in.
- **No home yet, no switch.** A first-time joiner has no CCD until they spawn once.
  `SetClientCharacter` points `client.CharacterInfo` at the target, and only a CCD ever points it
  back, so switching now would lose their character. Both `rules.validate` and `SW.switch` refuse.
- **Own-pool claim.** In `own` mode, the first player to take a character with no owner (and that
  is nobody's home) becomes its owner.
- **Permadeath adoption.** If the switching player's home is permanently dead and the target is
  nobody's home, `adoptHome` makes it their new home: `SetClientCharacterData` builds a CCD from the
  target's info, the info is removed from the `CrewManager` roster (so it lives in exactly one
  store), and the integrity check is told this move is legitimate (`adopted`).

On the client, `CSC.think()` notices that `Game.Client.Character` changed. It records the new id
*before* any side effect (so a throwing UI call cannot re-fire every frame), sets the local
cooldown, runs the housekeeping listed in [Modules](modules.md#clientmainlua-autorun), shows
`[CrewSwap] Now playing <name>` and restyles the rows.

## Death

Vanilla's `Character.KillProjSpecific` finds "the player who died" by looking for the client whose
`c.Character` is the dying body, and applies every death effect to *that client's* CCD:
`ApplyPermadeath`, `SpectateOnly = true`, `SaveExperiencePoints` for RetainExperience, the Ironman
disk write and the traitor message. After a switch, that is the wrong character.

CrewSwap redirects it:

1. **Prefix** (`crewswap.kill.pre`): if the body is crew and driven, remember
   `{ driver, body, cause, balance }` in `CS.deathCtx[ch.ID]` and set `driver.Character = nil`, which
   hides the driver from all three of vanilla's lookups.
2. Vanilla kills the body with nobody to blame.
3. **Postfix** (`crewswap.kill.post`): give the driver their body back (they stay attached to the
   corpse until they switch or respawn) and apply the effects to the character that died:
   - re-point `driver.CharacterInfo` at their home info with a raw assignment, so vanilla's
     mid-round respawn spawns their home and not a second copy of the borrowed character;
   - in Permadeath, unless the death was a disconnect: if the dead info has a CCD (it is someone's home), call `ApplyPermadeath` on
     that CCD and pay the body's wallet into the campaign bank, because `ApplyPermadeath` drops the
     CCD wallet; a bot just gets `PermanentlyDead = true`; then bump the `CharacterInfo` net flag;
   - send the traitor notice to the driver if a traitor did it;
   - broadcast state so the dead player sees which crew are Free.
4. A `think` hook restores the driver if vanilla threw inside `KillProjSpecific` and the postfix
   never ran.

Related pieces:

- **Undriven permadeath.** Vanilla only makes a death permanent through a driving client. When the
  AI was running a player's home (its owner was playing someone else, or is offline), the postfix
  applies permadeath itself (again skipped when the cause of death is a disconnect), so "the
  character who died is permanently dead" holds for everyone. It does so while CrewSwap is
  active, and after a mid-round lockdown also for the bodies CrewSwap spawned or released this
  round (`CS.absent`), so an offline player's bot that dies after a lockdown still dies for good.
- **Respawn keeps the corpse.** `RespawnManager.RespawnCharacters` despawns each client's current
  body. Outside Permadeath, a prefix first detaches a client from a dead *borrowed* body, so the
  corpse stays in the world (with its items) instead of being despawned.
- **The vanilla takeover request.** The Permadeath death prompt offers "take over a bot", which
  sends `TAKEOVERBOT`. A prefix on `GameServer.ReadTakeOverBotMessage` peeks the info id. For a
  crew member already in the world it becomes a normal CrewSwap switch request. For a hire or bench
  id, vanilla runs only in Permadeath and only when the player has no CCD or their home is
  permanently dead (and with `client.CharacterInfo` pointed back at the home first); otherwise it
  is refused. If the routing itself errors, vanilla is still prevented, because failing open here
  could discard a living home. A postfix on `Client.TryTakeOverBot` records the result as the
  player's new home.
- **RetainExperienceForNewCharacter** is off while active: the prefix on
  `MultiPlayerCampaign.SaveExperiencePoints` skips it and `GetSavedExperiencePoints` returns 0.

## Crew-down grace

Vanilla's `GameServer.Update` ends the round when every connected client is
`!UsingFreeCam and (no character, dead, or incapacitated)`. With switching, that is too early:
there may be Free crew to jump into.

`server/crewdown.lua` reproduces vanilla's test term for term (`vanillaWouldBeDown`). When vanilla
would end the round **and** at least one in-game client could take a Free crew member, the
`core/grace` timer runs for up to 120 s with three chat lines (start, 30 seconds left, nobody
switched in). While it is open, the `GameServer.Update` prefix sets `UsingFreeCam = true` on every
client for the duration of that one `Update` call, so vanilla sees "someone is up" and resets its
own timers. The postfix clears the flag again, and a `think` hook clears it too in case `Update`
threw and Harmony skipped the postfix.

Masking the input of vanilla's check, rather than reimplementing its several crew-down branches,
keeps every branch (Permadeath, AutoRestart, the campaign's 2 s / 120 s timers) unchanged. When the
grace ends without a switch, the round ends exactly as vanilla would have. A real admin free-cam is
respected, because a client that was already in free-cam counts as "up" in vanilla too.

## Disconnect and rejoin

- **Disconnect.** LuaCs's `client.disconnected` fires as a prefix on vanilla's disconnect, while
  `client.Character` is still set. CrewSwap stamps the owner's `seenAt`, tracks the leaver's home
  body (and any home body they were driving) in `CS.absent` for the wallet stash, records the
  client as the body's last controller and releases it. Because the client no longer owns a body,
  vanilla never marks it disconnected, so the body reverts to a working bot instead of freezing
  and being killed after `KillDisconnectedTime`. It also stops "disconnect to dodge death".
- **Rejoin.** A postfix on `GameServer.OnInitializationComplete` queues the client (LuaCs's
  `client.connected` reports the last connected client, which can be the wrong one when two join
  together). A `think` poll waits until the client is in game, synced and the round is not ending,
  then applies `placement.rejoinTarget`: the character they last played if protect is off and it is
  Free; otherwise `placement.homeReturnTarget`, their own living home body (a released home or an
  offline bot), **even when it is unconscious** (vanilla also gives an owner control of an
  incapacitated body; it only refuses a dead one, `GameServer.cs:426-470` in game 1.15).
  - If another player drives that body, it is taken back from them: they are released, moved into
    their own home if it is Free for them, and told so (with a hint to pick a Free crew member when
    they are left with no character). Not while they are in a conversation or are an active
    traitor, which would break the dialogue or the mission; the owner waits instead.
  - The poll **retries** (for up to `JOIN_WINDOW = 180` s) while the owner still has a living home
    and no body. Vanilla never respawns a player whose home is alive (`RespawnManager.cs:30-35`), so
    giving up would leave them spectating for the whole round.
  - **During a lockdown** (`CS.lockdown` without `CS.active`) the poll still runs, but only does a
    plain home return: a raw `SetClientCharacter` into the client's own undriven living home, with
    no registry write, no adoption and no eviction.
- **New players** spawn through vanilla. Until they have spawned once they have no CCD, and switch
  requests are refused with `nohome`.

## Round end and save

On a level transition, `GameSession.EndRound` runs mission pay, round-end talents and
`GameMode.End` (`MultiPlayerCampaign.End` sets `GameOver`, then calls `CampaignMode.End`). After it
returns, the transition calls `MultiPlayerCampaign.SavePlayers` and then `SaveUtil.SaveGame`, which
calls `GameSession.Save`. Since game 1.15, save-and-quit (`GameServer.SaveAndQuitRound`) uses the
same order: it pays out the save-and-quit mission state, ends the round, then runs `SavePlayers`,
`SaveGame` and `GameServer.EndGame`. Only an older save-before-End order (now used only by the
Home & Harbor DLC's ending) differs; see
[the old save-before-End order](#the-old-save-before-end-order). CrewSwap hooks each step:

| Step | Patch | What CrewSwap does |
|---|---|---|
| `GameSession.EndRound` | prefix `crewswap.endround` | `CS.roundEnding = true` (no switches or rejoin moves from now on); snapshot each client's home body, because `CampaignMode.End` despawns dead bodies before `SavePlayers`. |
| Mission pay, talents | postfix `crewswap.crewset` on `GameSession.GetSessionCrewCharacters` | Add released home bodies (alive bots with a CCD) to the crew set wherever bots are included, so an idle home gets mission XP and round-end talents like any bot. Pay itself goes to whoever each player is driving. |
| `CampaignMode.End` | prefix/postfix `crewswap.endguard` | Raise the keep-dead guard and **stage** a snapshot of every bot wallet. |
| (inside `End`) | prefix `crewswap.keepdead` on `CrewManager.RemoveCharacterInfo` | While the guard is up, skip vanilla's removal of a dead non-home crew member and record it in `CS.keptDead`. |
| `MultiPlayerCampaign.End` | postfix `crewswap.gameover` | Correct `GameOver` when the save came before `End` (the old order, below); a no-op otherwise. |
| `SavePlayers` | prefix `crewswap.restore` | **Restore** (below), then the pre-save hooks: offline characters' old corpses and wallet stash (`offline.lua`), keep-dead decisions for the bodies `SavePlayers` will drop, and the pre-save integrity check. |
| `SavePlayers` | postfix `crewswap.restore.post` | Restore stashed offline wallets and clear `StartItemsGiven` where needed (`offline.lua`), put kept crew back in the roster, revive them, run the post-save integrity check. |
| `GameSession.Save` | prefixes | Commit staged wallets into records; block the write if a check failed (the path gets a suffix the game refuses). |
| `MultiPlayerCampaign.Save` | prefix/postfix | Mint ids for new crew, write `<CrewSwap>`, write the mirror; on a blocked save, a gate prefix makes it throw before it writes anything. |
| `CharacterInfo.Save` | postfix | Write `crewswap_*` attributes on each `<Character>`. |
| `GameServer.EndGame` | postfixes | Clear offline characters' round flags on an unsaved end; revive kept crew on an unsaved end; reload the last good save if a write was blocked. |

### The restore

`CS.restoreAll()` runs in the `SavePlayers` prefix:

1. Everyone leaves any body that is not their home. A live borrowed body is released with
   `SW.release` (it must not still be a client's character, because `SavePlayers` snapshots items
   only for bots and then deletes every inventory); a dead or removed one is just let go.
2. A living home goes back to its owner with `SetClientCharacter` (releasing whoever was driving
   it first).
3. A dead home is bound raw (`c.Character = h; c.CharacterInfo = h.Info`), never left nil, because
   vanilla builds a dead player's CCD item data from `client.Character`.
4. A client with no home body (never spawned, or benched) keeps no character.

If the restore throws, `CS.blockSave` is set and the save will not be written.

### Why the restore is in `SavePlayers` and not at round end

The restore must run **after** mission pay and round-end talent effects (so they reach the body
each player was actually driving), must cover every path that saves (including an order that
calls `SavePlayers` before the round has ended), and must be a no-op on a failed-round reload (LuaCs's
`roundEnd` hook also fires as a prefix on `GameSession.LoadPreviousSave`). A prefix on
`MultiPlayerCampaign.SavePlayers` meets all three.

### Kept dead crew and revival

Outside Permadeath, a dead non-home crew member is kept rather than deleted (`core/revive.plan`
decides). There are two removal sites:

- `CampaignMode.End`'s dead-body loop calls `CrewManager.RemoveCharacterInfo`, which the
  `crewswap.keepdead` prefix can skip.
- `SavePlayers` removes dead bots too, but no patch on `RemoveCharacterInfo` fires for that call
  site at runtime on a dedicated server (the tiny method is inlined into `SavePlayers`' patched replacement). So
  the `SavePlayers` prefix decides up front, using `revive.dropsAtSave`, which bodies vanilla will
  drop, and the postfix puts any kept info vanilla removed back with `CrewManager.AddCharacterInfo`.

Each kept info is then revived with `R.applyRevive`: the vanilla skill penalty
(`ApplyDeathEffects`) when the round saves and the death was not a disconnect, otherwise just
clearing the cause of death; health data cleared; orders cleared; the dead `Character` reference
dropped; and `PendingSpawnToActiveService = true` so they spawn alive next round. A revive failure
blocks the save, since `CrewManager.SaveMultiplayer` would otherwise drop the unrevived info.

### The save-and-quit path

On game 1.15, save-and-quit ends the round before it saves, exactly like a level transition. So
mission pay reaches the bodies players were driving, `CampaignMode.End` despawns the dead (a kept
bot's items are in a duffel bag in the world, as on a transition) and the revive takes the
`transition` path. (Up to game 1.13, save-and-quit saved first and paid the home bodies; that no
longer happens.)

### The old save-before-End order

CrewSwap still handles an order where `SavePlayers` and `SaveGame` run *before*
`MultiPlayerCampaign.End`. The game used it for save-and-quit up to 1.13, and the Home & Harbor
DLC's campaign ending still does: about 14 s after the ending starts it runs `SavePlayers`, then
the save, then ends the round. CrewSwap's usual handling covers it: players switched into bots
are restored before the save, and kept-dead bots revive on the next load. The integrity check
around this save follows `finalecheck` (see [Safety](safety.md#when-it-runs)). It differs in three
ways:

- **Order.** `SavePlayers` runs while `GameSession.IsRunning` is still true. `End` sets `GameOver`
  from "no in-game client has a living character"; after the restore, a player whose home is dead
  or benched has no living character, which would skew it. The restore records
  `CS.restoredBeforeEnd` and whether anyone was alive *before* restoring, and the
  `MultiPlayerCampaign.End` postfix puts back that pre-restore value. It never recomputes
  `GameOver` from a Free-crew rule. The revive takes the `saveandquit` path.
- **Pay.** Mission pay is distributed after the restore, so the wallets that receive it are the
  home bodies'.
- **Corpse inventory.** `End` has not despawned the dead yet, so vanilla saves a dead
  character's inventory from the corpse and deletes the world items. A kept bot revived on this
  path keeps the inventory vanilla saved from its corpse. Nothing is duplicated either way.

### Unsaved round ends

A vote to end, a crew-down failure or an admin end without saving never reaches `SavePlayers`.
The `GameServer.EndGame` postfix revives kept crew on the `unsaved` path (no skill penalty, since
vanilla only penalizes deaths when the round saves) unless a save was just blocked (the campaign is
about to be reloaded anyway), then drops the staged wallets, so bot wallets revert together with
the player characters' CCD wallets.

## Offline players' characters

From the next round on, vanilla spawns no character for a player whose client is not connected:
their CCD just sits in the save. With the `offlinebots` toggle on (the default), `server/offline.lua`
spawns each of them as an AI bot instead.

### Who spawns

`OB.roundStart()` runs first in `presence.lua`'s `roundStart` handler. It builds one fact per CCD
(`OB.facts`) and lets the pure `core/offline.plan` decide. A CCD is skipped, with its reason in the
console, when its owner is connected (`online`, not logged), it has no info, the info is discarded,
permanently dead or has no job, the CCD is waiting for the respawn shuttle
(`ChosenNewBotViaShuttle`), the character already has a living body, or the info is also in the
`CrewManager` roster (logged as a warning: it is a store mix-up). The rest are sorted most recently
seen first (`seenAt`, falling back to `lastAt` for records saved before `seenAt` existed, then sid,
then id) and capped at `MaxPlayers` minus the connected clients, since vanilla never deletes CCDs and
a public server would otherwise spawn every past visitor. Nothing spawns unless `CS.active` and the
toggle are both on.

### The spawn

`OB.spawnOne` mirrors vanilla's own player spawn (`GameServer.cs:3128-3160` in game 1.15.41) and
mid-round respawn (`RespawnManager.RespawnCharacters`) minus `SetOwnerClient`:

1. `info.TeamID = Team1` (before `Character.Create`, whose constructor copies it), a spawn point
   for the job on the main sub (or an outpost spawn point when the crew starts in the outpost:
   `Level.ShouldSpawnCrewInsideOutpost(team, true)` and `CrewManager.GetOutpostSpawnpoints()`,
   which takes no team since game 1.15.40, as `GameServer.cs:3128-3133` does; it skips flooded
   rooms and can come back empty, and then the main-sub point stands, as in vanilla), and a cleared
   cause of death unless permanently dead. The job is
   the saved `ActualJob`, not a temporary job override.
2. `Character.Create(info, pos, name, 0, false, true, nil, true, fromSave)`: not a remote player,
   with AI, so the body is a plain bot with no owner. `fromSave` is the `isLoadedFromSave` flag game
   1.15.40 added, set the way vanilla's player spawn sets it: true when the CCD has item data or
   the info has already had its starting items.
3. Health first, then saved inventory when the CCD has item data, otherwise job items; then
   orders, wallet, salary, ID card tags and talents (the order vanilla uses in 1.15).
4. **`cd.HasSpawned = true` last.** From here on `SavePlayers` refreshes the CCD from this body.
5. The body is recorded in `CS.absent[info.ID]`.

On any error the body goes into the remove queue and `HasSpawned` stays false: the character simply
is not in this round, as in vanilla. If the info turns out to be in the roster, or no longer has a
CCD, after the spawn, the body is removed and the mod switches itself off with
`CS.fail('offline spawn put <name> in the bot roster')`.

The info is **never** added to the `CrewManager` roster (no `AddCharacterInfo`, no
`InitializeCharacter`). An undriven body with `HasSpawned` set and its owner absent is exactly the
state vanilla already saves for a player who left mid-round while their body lived on
(`MultiPlayerCampaign.SavePlayers`' absent branch, `MultiPlayerCampaign.cs:312-334`): alive, the
CCD is refreshed from the body; dead, vanilla applies the death penalty and resets the CCD. Nothing
new is persisted, so the campaign stays vanilla-loadable, and the integrity check sees the
character in the CCD store only, where it always was.

### Who may take one

An offline bot is a home (`G.homeOf` returns the absent owner) driven by nobody, so the ordinary
toggle rules apply unchanged: protect on hides it from everyone else; protect off makes it Free in
the `shared` pool, and in the `own` pool only for an admin-assigned owner.

### Around the save

Vanilla's absent branch was written for a leaver's body, and a few of its side effects would be
wrong for a character that played a whole round as a bot. CrewSwap's save hooks
(`CS.onSavePlayersPre` / `CS.onSavePlayersPost`) handle them; each logs and falls back to vanilla's
own outcome on an error instead of blocking the save:

- **Old corpses.** The branch takes the *first* non-husk body with the CCD's info
  (`MultiPlayerCampaign.cs:318`). If an offline bot died, its owner rejoined, was respawned (the
  corpse was not their `c.Character`, so `RespawnManager.cs:355` left it) and then left again, the
  corpse would come first and the living character would be penalized and reset. The pre-save hook
  despawns such corpses (as `CampaignMode.End` does before a normal save; the old save-before-End
  order saves mid-round and does not).
- **Money.** On a death, `Reset()` nulls `WalletData` (`CharacterCampaignData.cs:142-147`). The
  pre-save hook saves the dead body's wallet (`Wallet:Save()`) from the Lua reference held in
  `CS.absent`, and the post-save hook puts it back when vanilla reset it, so an offline character
  keeps its money like a connected player's does. Not in Permadeath, and not after a disconnect
  death.
- **`StartItemsGiven`.** Vanilla spawns saved items when `HasItemData || StartItemsGiven` and throws
  on missing item data (`GameServer.cs:3136-3140`, `CharacterCampaignData.cs:163-166`). The
  post-save hook clears `StartItemsGiven` on an offline owner's CCD that has no item data, so their
  next spawn gets job items instead of an exception.

### Unsaved round ends

`SavePlayers` is what clears every CCD's `HasSpawned`. A round that ends without a save (a vote, a
crew-down failure, an admin end without saving) leaves it set, and a death's `CauseOfDeath` with it;
if the campaign then carries on from memory, the next `SavePlayers` would penalize and reset an
absent owner who never played that round (`MultiPlayerCampaign.cs:325-333`). The
`crewswap.offline.endgame` postfix on `GameServer.EndGame` clears both on every absent owner's CCD
when `wasSaved` is false, and the round-start pass clears any that are still left. Both run whenever
`CS.campaignOk` holds, lockdowns included.

### Known limits

- A player who was connected at round start but left before they ever spawned that round gets no
  bot until the next round.
- Clients see an offline bot as an ordinary crew row; there is no "away" label.
- After a server Lua reload mid-round, `CS.absent` is empty, so that round's offline deaths fall
  back to vanilla (money lost, logged).

## Home & Harbor: crew changes mid-round

With the DLC on, the crew can change in the middle of a round.

- **Crew to the outpost.** Before the DLC's `MoveCrewMemberToDweller` or `ConvertNPCToDweller`
  runs, the guard in `server/dlc.lua` decides (see [Safety](safety.md#home--harbor)). An allowed
  bot leaves the roster through `CrewManager.RemoveCharacter(removeInfo: true)`; the safety prefix
  notes it as `leftcrew`, so the next save's integrity check passes, and its wallet goes to the
  bank or to the player who sent it. If a player asked from the outpost UI, the requester hook on
  `PluginData.ServerRead` names them for that one move.
- **Outpost to the crew.** A dweller who joins the crew is added through `CrewManager.AddCharacter`
  and is an ordinary Free bot at once. It gets a new stable id: a bot that went to the outpost and
  comes back is a new, unclaimed crew member (its old claim and last placement are not kept).
- **The crew list.** The `crewswap.roster.add` / `crewswap.roster.remove` postfixes mark the crew
  state dirty; the DLC finishes its team and list changes after those calls, so the `think` hook
  sends `crewswap.state` to every client once, on the next tick. Fires, hires and bench moves
  outside the DLC are caught by the roster watch instead (see
  [Networking](networking.md#when-state-is-sent)).
- **Not crew.** A living body that is not on the crew team (a dweller, an outpost NPC) is never a
  player's home, even if it carries a player character's info, and is never offered in the
  crew-down roster. On the client, clicks on such characters are left to vanilla.
- **Crew counts.** Offline players' bots count in the DLC's crew-size display and its "last crew
  member" rule, as vanilla counts every crew-team body. That is harmless: the guard refuses to
  send those bodies away.

## After the round

The next `roundStart` resets `CS.roundEnding`, the kept-dead list, staged wallets and the
save-block flags, and the cycle starts again. On the client, the `roundEnd` hook forgets the
crew-list rows (they are rebuilt before the next `roundStart` fires) and the control tracker.
