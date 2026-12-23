# Modules

Every Lua file in the mod, what it is responsible for, and the functions other code relies on.
Paths are relative to `mod/CrewSwap/`.

## Package files

| File | Purpose |
|---|---|
| `filelist.xml` | The content package: `name="CrewSwap"`, `modversion`, `gameversion="1.15.41.0"`, `corepackage="false"`, an optional `<Dependency>` on LuaCsForBarotrauma (Workshop 2559634234, `order="Below"` so CrewSwap sorts after it), and one `<Item>` entry for the sync file. `modversion` is stamped by `tools/package.sh`. |
| `ModConfig.xml` | Two autoruns: `Lua/crewswap/server/main.lua` with `Target="Server"` and `Lua/crewswap/client/main.lua` with `Target="Client"`. Because a `ModConfig.xml` exists, LuaCs skips the legacy `Lua/Autorun` folder scan. Everything else is reached through `require`. |
| `Content/crewswap_sync.xml` | An empty `<Items></Items>` file. Lua files do not count as multiplayer-synced content, so without at least one synced file the server would neither send the mod to clients nor require it. An item file is synced, and an empty `items` root creates no prefabs and logs no errors. |

All modules are namespaced `crewswap.*` because the `require` cache is shared by every mod.

## `shared/`

### `shared/build.lua`

Returns `{ BUILD, MODVERSION, EXPECT_GAME, EXPECT_LUACS, EXPECT_HH }`.

- `BUILD` is the exact build string. The client sends it in its hello and the server compares it
  for equality, so server and clients must run copies from the same package.
- `MODVERSION` is written into the save's `<CrewSwap>` element.
- `EXPECT_GAME` (`'1.15.41'`) and `EXPECT_LUACS` (`'1.0.125'`, the LuaCsForBarotrauma package
  modversion) are what the version gate compares against. A game mismatch turns the mod off; a
  LuaCs mismatch only logs a warning.
- `EXPECT_HH` (`'1.29.6'`) is the Home & Harbor DLC package modversion, a dotted-prefix match like
  the game. A mismatch only logs a warning: the DLC's code ships with the game build, and the
  patch audit still fails closed on a changed method.

In the repository, `BUILD` and `MODVERSION` hold the current release values (`'0.9.0-beta'` /
`'0.9.0'`). `tools/package.sh <version> [suffix]` re-stamps both, plus `modversion` in
`filelist.xml`, in a staged copy, so the zip always carries the version you pass.

## `core/`: pure decision modules

No game globals, no side effects beyond their own tables. Each has a matching `tests/test_*.lua`.

### `core/version.lua`

- `compare(found, expect)` → `ok, reason, warning`. The game matches when it equals `EXPECT_GAME`
  or starts with `EXPECT_GAME .. '.'` (so `1.15.41.0` matches but `1.15.410` does not); a game
  mismatch returns `false, 'game <found>'`, and takes precedence (no warning). The LuaCs package
  version is compared exactly: a different, empty or unreadable version returns
  `true, nil, warning`, where `warning` is the line
  `[CrewSwap] WARNING: built for LuaCs <EXPECT_LUACS>, running on <found or 'unknown'>; continuing (patch audit and boot probes still guard)`.
  A full match returns `true, nil, nil`.
- `gameMatches(found, want)`: the dotted-prefix game check on its own, also used by the client's
  version gate.
- `SANDBOX_OFF` / `SANDBOX_CHAT`: the console and chat lines for a sandboxed server.
- `isDlcPackage(pkg, dlcDir)`: a package is a DLC when it checks Steam app ownership or lives
  under the game's DLC folder.
- `classify(pkg, dlcDir)` → `'none'` (not a DLC), `'homeharbor'` or `'unknown-dlc'`. Home & Harbor
  is a DLC package whose `SteamDlcAppId` is `HH_APP_ID` (`'3714450'`), or, as a fallback, one named
  `HH_NAME` (`'Home & Harbor Expansion'`) in a folder called `Home & Harbor`.
- `HH_TYPES`: the DLC types (`HomeAndHarbor.Plugin`, `HomeAndHarbor.OutpostDwellerManager`) that
  resolve only while its code is loaded.
- `compareDlc(found, want)` → `nil` or the line
  `[CrewSwap] WARNING: built for Home & Harbor <want>, running on <found or 'unknown'>; continuing`.
- The DLC `OFF:` lines and their chat notices: `UNKNOWN_DLC_OFF` / `unknownDlcChat(name)` (any
  other DLC), `DLC_ERROR_OFF` / `DLC_ERROR_CHAT` (a package could not be classified),
  `HH_NOT_LOADED` / `HH_NOT_LOADED_CHAT` (Home & Harbor is enabled but its types don't resolve)
  and `HH_NO_PACKAGE` / `HH_NO_PACKAGE_CHAT` (the types resolve but no Home & Harbor package is
  enabled: the two detectors disagree).

### `core/rules.lua`

The switching rules.

- `COOLDOWN = 3` (seconds between switches per player).
- `allowedByToggles(view, toggles, requesterKey)`: protect on hides other players' homes; `own`
  pool allows only bodies the requester owns, their own home, or bodies that nobody owns and that
  are nobody's home (the first player to take one claims it).
- `isFree(view, toggles, key)`: crew, an AI body, alive, conscious, not removed, no controller, and
  allowed by the toggles.
- `validate(req, view, toggles, ctx)` → `ok, reason`. Reasons in fixed order: `inactive`, `round`
  (not running or ending), `joining` (not in game or not synced), `nohome` (no campaign character
  yet), `spectating`, `traitor`, `dialogue`, `cooldown`, `invalid` (not crew), `taken`,
  `unavailable`, `not-yours`. The requester's own body state is deliberately ignored, so a downed
  player may still switch out.
- `message(reason, extra)`: the player-facing `[CrewSwap] ...` text for a reason (also used on the
  client, so both sides word denials identically). It also words the `takeover` denial, which is
  not a `validate` reason: the `TAKEOVERBOT` routing in `server/death.lua` sends it for a hire or
  bench id outside the Permadeath case.

### `core/registry.lua`

Session-to-stable-id bindings and per-character records.

- `new()` → registry with `bySession` (`CharacterInfo.ID` → sid) and `chars` (sid → record).
- `R:bind(sessionId, sid)`, `R:sidOf(sessionId)`, `R:record(sid)` (creates on demand),
  `R:prune(liveSessionIds)` (drops stale bindings, keeps records).
- `FIELDS` maps record fields to XML attributes: `last`, `owner`, `home`, `wbal`, `wrd`, `lastAt`,
  `seenAt` → `crewswap_last`, `crewswap_owner`, `crewswap_home`, `crewswap_wbal`, `crewswap_wrd`,
  `crewswap_lastat`, `crewswap_seenat`. `NUMERIC` marks `wbal`, `wrd`, `lastAt` and `seenAt`.
  `ID_ATTR = 'crewswap_id'`.
- `encodeAttrs(rec)` / `decodeAttrs(map)`: record ↔ attribute strings.
- `campaignElement(state)` / `parseCampaignElement(map)`: the `<CrewSwap campaignguid modversion>`
  element.

### `core/mirror.lua`

Re-matching after a Lua reload or a period with the mod off.

- `rowAttrs(row)` / `parseRow(get)`: one `<c>` row of the mirror file (`id`, `on` = original name,
  `h` = `GetIdentifierUsingOriginalName()` hash, `job`, plus the record's `crewswap_*` fields).
- `match(entries, live)` → `{ [sessionId] = sid }`. Pass 1 pairs entries and live infos that share
  a unique hash; pass 2 does the same on original name for what is left. Anything ambiguous stays
  unmatched, so every sid is claimed at most once and the result does not depend on list order.

### `core/placement.lua`

Where a player goes at round start or on rejoin.

- `lastPlayed(chars, key)`: the sid whose record has `last == key` and the greatest `lastAt`.
- `roundStart(players, views, toggles)` → list of `{ key, targetId }` moves. With protect on,
  nobody moves. With protect off, each player goes to the character they last played if it is
  Free for them, is not their home, and nobody earlier in the list claimed it.
- `rejoin(player, views, toggles)`: the same rule for one rejoining player.
- `homeReturnTarget(player, views, toggles)` → `targetId, evictKey` or nil: the owner's way back
  into their own living home body (a released home or an offline bot). It needn't be conscious,
  only crew, alive, not removed and an AI body. When another player drives it, `evictKey` is their
  account key; a body still bound to a client that is gone (`'remote:?'`) is not taken.
- `rejoinTarget(...)` → `targetId, evictKey`: `rejoin`, falling back to `homeReturnTarget` (a
  rejoiner whose body was handed back to the AI otherwise has no character).

### `core/grace.lua`

The crew-down grace timer: `GRACE = 120`, `WARN_AT = 90`, and three chat lines (start, 30 s left,
end). `grace.new()` returns a state with `step(dt, vanillaDown, anyFree)` → `mask, announce`.
While vanilla would end the round and Free crew exists, `mask` is true for up to 120 s.

### `core/integrity.lua`

The storage check over plain lists of sids.

- `snapshot(stores)`: copies the CCD and roster lists and records `stale` sids (registry records
  for characters already gone at the snapshot, i.e. removals an earlier round accepted).
- `check(startSnap, nowStores, legit)` → `ok, problems`. Problems are sorted strings:
  `duplicate <sid>`, `missing <sid>`, `moved <sid>`, `unknown <sid>`. `legit` lists removals made on
  purpose this round (`permadead`, `fired`, `discarded`, `leftcrew`) and `adopted` bots that legitimately moved
  from roster to CCD. See [Safety](safety.md).

### `core/revive.lua`

What happens to a dead crew member at round end.

- `plan(info, path)`: `info = { cause = 'none'|'disconnected'|'other', permadeath, inCCD, inRoster }`,
  `path = 'transition'|'saveandquit'|'unsaved'`. Returns flags `keep`, `penalty`, `clearHealth`,
  `clearInventory`, `clearOrders`, `pendingSpawn`. Only non-home roster members outside Permadeath
  that actually died are kept. The skill penalty applies only when the round saves and the death
  was not a disconnect. The inventory is cleared only on a level transition.
- `dropsAtSave(body)`: whether vanilla `SavePlayers` itself removes this body's info (a dead bot
  with an inventory that did not die of a disconnect).

### `core/offline.lua`

The decisions behind offline players' characters playing as bots. Facts are plain tables, one per
CCD, built by `server/offline.lua` (the field list is in `tests/test_offline.lua`).

- `plan(facts, ctx)` with `ctx = { campaignOk, active, enabled, cap }` → `{ spawn, clearStale,
  skipped = { { fact, why } } }`. Nothing at all unless `campaignOk`; stale round flags (an offline
  owner with no living body still marked spawned, or with a non-permanent cause of death) are
  listed even when inactive or the toggle is off; spawns only when both are on. The first skip
  reason wins, in this order: `online`, `no character`, `discarded`, `permanently dead`, `no job`,
  `waiting for the shuttle`, `has a body`, `in the bot roster`; then the candidates are sorted
  most recently seen first (`seenAt`, else `lastAt`, then sid, then id) and those past the cap are
  skipped as `over the cap`.
- `itemMode(hasItemData, startItemsGiven)` → `'items'` (saved inventory) or `'job'` (job items).
- `stash(facts)`: which tracked bodies' wallets to keep before `SavePlayers` resets their CCDs
  (offline, spawned, the body dead or removed, not a disconnect death, not permanently dead).
- `afterSave(facts)` → `{ restoreWallet, clearStartItems }`.
- `permadeathApplies(ctx)`: undriven permadeath applies when the campaign is ours, in Permadeath,
  not a disconnect, and either active or the body is tracked in `CS.absent` (after a lockdown).
- `corpses(facts)`: absent owners whose dead bodies must be despawned before `SavePlayers` because
  a living body with the same info exists.
- `unsaved(facts)` → `{ clearSpawned, clearCause }` for an end without a save.

### `core/dweller.lua`

What CrewSwap does when Home & Harbor moves a crew member to the outpost, and the chat lines that
go with it. `server/dlc.lua` gathers the facts and acts on the answer.

- `decide(f, s, via)`: `f` is a plain fact table about the character and the request (alive,
  driven, crew, a player's own character or an offline player's bot, owner online, `CS.active`,
  wallet, own-pool claimant, requester and whether they are an admin or have a living character,
  and for conversions whether it is in vanilla's session crew set); `s` the settings
  (`owncharacters`, `dwellerwallet`, `claimedbots`); `via` is `'move'` or `'convert'`. Returns
  `{ ok, reason, ignore, dropCcd, wallet = 'bank'|'mover', notifyClaimant }`. In order: a body
  someone is playing is refused (`driven`), crew or not; a body that is neither crew nor a player's
  character is left to vanilla (`ignore`); a dead one is refused (`dead`). A player's own character
  is refused unless `owncharacters=allow` (`player`), and even then while CrewSwap is locked down
  (`locked`), while its owner is offline (`owneroffline`) or for a conversion outside the crew set;
  allowed, it sets `dropCcd`. A bot claimed by someone other than the requester is refused under
  `claimedbots=claimant` when the requester is known and not an admin (`claimed`), otherwise
  allowed with `notifyClaimant`. A non-empty wallet is refused under `dwellerwallet=refuse`
  (`wallet`), goes to the requester under `mover` when they are known and have a living character,
  and to the bank otherwise.
- `refusal(reason, t)`, `walletNote(how, t)`, `claimNote(t)`, `dropNote(t)`: the `[CrewSwap] ...`
  chat lines.

### `core/commands.lua`

The admin chat command and config file.

- `PREFIX = '!crewswap'`, `DEFAULTS = { pool = 'shared', protect = true, offlinebots = true,
  owncharacters = 'refuse', dwellerwallet = 'bank', claimedbots = 'allow', finalecheck = 'warn' }`.
- `DLC_KEYS` (the four Home & Harbor settings) and `CHOICES` (their words, the first one the
  default): `owncharacters refuse|allow`, `dwellerwallet bank|mover|refuse`,
  `claimedbots allow|claimant`, `finalecheck warn|block`. They parse, persist and show in both
  modes, but only take effect while the DLC is enabled.
- `parse(text)` → `nil` (not ours) or `{ op = 'status'|'check'|'pool'|'protect'|'offlinebots'|'owner'|<DLC key>|'error', ... }`.
  Tokens split on whitespace with `"double quoted"` parts kept whole; `!crewswapper` is not a match.
- `choice(t, key)`: a Home & Harbor setting's value, the default when missing or unknown.
- `configEncode(t)` / `configDecode(s)`: the `pool=...` / `protect=on|off` / `offlinebots=on|off`
  lines plus one `<key>=<word>` line per Home & Harbor setting; missing and unknown lines and bad
  values fall back to defaults, so an older file without `offlinebots` reads as on and one from
  before the Home & Harbor settings reads as their defaults. `defaults()` returns a fresh copy.
- `statusText(t, info)` (with `info.dlc` it adds the Home & Harbor settings, worded by
  `DLC_STATUS`), `FAIL_NOTICE`, and `findByName(list, name)` (case-insensitive exact
  match, then a unique prefix; `'none'` or `'ambiguous'` otherwise).

### `core/statecodec.lua`

The `crewswap.state` payload: `encode(writer, entries)` and `decode(reader)`. Layout: `UInt16`
count, then per entry `UInt16` entity id, `String` controller name, `Boolean` free. See
[Networking](networking.md).

## `server/`: adapters

Loaded by `server/main.lua` in this order: `game`, `patch`, `selftest`, `spawn`, `identity`,
`switch`, `offline`, `presence`, `roundend`, `death`, `crewdown`, `safety`, `admin`, `dlc`. The order
matters in a few places (noted below), because modules append to shared hook lists and patch the
same methods.

### `server/main.lua` (autorun)

- Creates `CS`, carrying over the client hello tables (`clientBuild`, `clientBad`, `joinedAt`,
  `noHelloTold`) across a server Lua reload, since every client's Lua keeps running.
- `CS.fail(reason)`: switch the mod off for the rest of the session (sets `lockdown`, records
  `failReason`, prints `[CrewSwap] FAIL: <reason>`, announces `FAIL_NOTICE` now and every round
  start).
- The start-up gate (`checkStart`, see [Safety](safety.md#1-start-up-gate)): sandboxed server Lua,
  then the game version, then the LuaCs package version, then DLC packages. Each enabled package
  goes through `version.classify`, and `hhTypesLoaded()` checks that the Home & Harbor types
  resolve (`LuaUserData.RegisterType` throws for an unknown type). Home & Harbor enabled with its
  types loaded sets `CS.dlc = { homeHarbor = true, version, name }` and prints
  `[CrewSwap] Home & Harbor DLC <v> enabled` (plus a warning when `version.compareDlc` finds
  another version); no DLC sets `CS.dlc = { homeHarbor = false }` and prints
  `[CrewSwap] no DLC enabled`. The mode is decided once, here: it holds until the server restarts.
  On a sandboxed server, a game-version mismatch, any other DLC, a package that can't be
  classified, or package and types that disagree it prints an `OFF:` line, registers a single
  `roundStart` chat notice and returns before any module loads. A different or unreadable LuaCs
  version prints a `[CrewSwap] WARNING: built for LuaCs ...` line and boot continues.
- `CS.recomputeActive(campaign)`: computes `CS.campaignOk` and `CS.active`, and sends the Ironman
  notice once per round.
- Loads the server modules (a missing module is skipped; any other load error is a `CS.fail`),
  prints `patches installed: N/N`, and schedules the in-game selftest when its marker file exists.

### `server/game.lua` (`G`)

The game adapter everything else uses.

- `G.list(x)` / `G.iterate(x)`: converts any CLR collection (a copied table, an iterator function or
  a userdata enumerable such as a LINQ result) into a plain Lua array.
- `G.accountKey(client)`: `AccountId.StringRepresentation`, or `'addr:<address>'` when there is no
  account id (matching how vanilla keys CCDs).
- `G.clients()`, `G.campaign()` (the `MultiPlayerCampaign` or nil), `G.isCrew(ch)`,
  `G.controllerOf(ch)`, `G.homeOf(ch)`, `G.homeBodyOf(client)` (the body of the client's CCD
  info, searched each time so it survives respawns and mid-round joins; a living body wins over a
  corpse of the same info, because a vanilla respawn reuses the info without despawning the old
  corpse; in Home & Harbor mode a living body that is not Team1, an outpost dweller, is nobody's
  home, so the client then has no home body, and the console says
  `home <name> is not crew (team N)` once per character).
- `G.view(ch)` and `G.crewViews()`: plain views `{ id, sid, alive, conscious, removed, crew, isAI,
  controller, controllerName, homeOf, owner, name }` for the core modules. Crew means a Team1 human
  whose info is a CCD info (a home) or is in `CrewManager:GetCharacterInfos(true)` (bots and the
  bench). Stable ids are only minted while `CS.active`.
- `G.tell(client, text)`, `G.announce(text)`, `G.tellAdmins(text)` (connected admins only), `G.isAdmin(client)` (`ClientPermissions.ManageSettings`),
  `G.now()` (`Timing.TotalTime`), `G.isPermadeath()`, `G.toggles()` (readers test
  `toggles.offlinebots ~= false`, so a table without the key means on).
- `G.checkLiveList()`: on the first campaign round, proves the real crew list converts; on failure
  the mod switches itself off (`SELFTEST FAIL live-crew-list`).

### `server/patch.lua` (`P`)

`P.patch(id, class, method, types, fn, when)` wraps every server `Hook.Patch` in `pcall`. A patch
that does not resolve means the game is not what the build was made for, so it calls `CS.fail`.
`types` is required: `nil` is refused (`CS.fail`) unless the id is in `P.UNTYPED_OK`, the methods
with an interface parameter the plugin can't name. `{}` means no parameters. `P.SIG` holds the
signatures several modules share (`kill`, `gameSessionSave`). `P.patchFirst(id, class, method,
alternatives, fn, when)` tries several type lists in turn and fails closed only if none resolves.
`P.errors[id]`, `P.targets[id]` and `P.summary()` feed the selftest and the `patches installed`
line.

### `server/selftest.lua`

`M.add(name, fn)` registers an in-game check (among them `dlc-mode`: the start-up gate set
`CS.dlc`, and the Home & Harbor types resolve exactly when it says the DLC is on); `M.run()` prints `SELFTEST PASS|FAIL|SKIP` lines and a
summary. See [Testing](testing.md).

### `server/spawn.lua`

- Prefix on `Character.Create` (`crewswap.forceai`, the 11-parameter overload that game 1.15.40
  gave an `isLoadedFromSave` flag): sets `hasAi = true` for remote-player spawns with an info, in a
  campaign.
- `S.isAIBody(ch)`: an `AICharacter` with a `HumanAIController`.
- Audits on `roundStart` and `character.created`: a player body without AI in a multiplayer
  campaign is a `CS.fail`.

### `server/identity.lua`

Stable ids and campaign state. See [Persistence](persistence.md).

- `CS.sidOfInfo(info)`: the sid for an info, taken from the binding, from an id just read from XML
  (`CS.pending`), or freshly minted (`CS.newGuid()`).
- `CS.liveCrewInfos(campaign)`: bots and bench, every CCD info, and Ironman's backup list.
- `M.writeMirror`, `M.readMirror`, `M.bindMissing(infos, allowMint)`.
- Patches on `CharacterInfo.Save`, the `CharacterInfo` XML constructor, `MultiPlayerCampaign.Load`
  and `MultiPlayerCampaign.Save` (prefix and postfix), plus a reload-recovery block that runs at
  load time.

### `server/switch.lua` (`SW`)

- `SW.request(client, ch, source)`: build the requester and context, `rules.validate`, then
  `SW.switch`; on denial `SW.deny`.
- `SW.switch(client, target)`: the switch routine (see [Lifecycle](lifecycle.md#switch)).
- `SW.release(client)`: hand the client's body back to the AI.
- `SW.isTraitor(client)`: whether the client's character is an active traitor.
- `SW.sendState(client)`, `SW.broadcastState()`: per-client `crewswap.state`.
- Postfixes on `CrewManager.AddCharacter` and `CrewManager.RemoveCharacter`
  (`crewswap.roster.add` / `crewswap.roster.remove`), installed in both modes: in Home & Harbor
  mode a mid-round roster change (a dweller joining the crew, a bot leaving for the outpost, an
  event adding someone) sets `CS.stateDirty`, and the `think` hook `SW.flushState` broadcasts the
  state once on the next tick. Selftest `roster-patches`.
- `SW.watchRoster()` (`think` hook `crewswap.state.roster`) with `SW.rosterKey()`: every
  `SW.ROSTER_POLL = 0.5` s, whenever a campaign exists (not only while active), compares the sorted
  roster info ids plus reserve-bench marks with the last poll and broadcasts the state once per
  change, so a fire, hire or bench reaches the clients' crew-row heal. A roster that can't be read
  is logged once. No patch is used: `RemoveCharacterInfo` is inlined at some call sites.
- `CS.isVoluntarySpectator(c)`: a lobby spectator, as opposed to one a permadeath kill set.
- The `crewswap.hello` and `crewswap.request` receivers, the hello watchdog, and the
  "no LuaCs" notice. See [Networking](networking.md).

### `server/offline.lua` (`OB`)

Offline players' characters as AI bots. See [Lifecycle](lifecycle.md#offline-players-characters).
Loads before `presence` (which calls it) and before `roundend` (which keeps the hook lists it
appends to).

- `OB.roundStart()`: resets `CS.absent`, stamps `seenAt` for everyone connected (while active), runs
  `core/offline.plan`, clears stale flags, logs each skip and spawns the rest. Called first by
  `presence.lua`'s `roundStart` handler.
- `OB.spawnOne(campaign, cd)` → body, or `nil, why`: the spawn itself, rolled back on any error.
- `OB.facts(campaign)`, `OB.noteSeen(campaign, client)`, `OB.trackLeaver(client)` (called by
  `presence.lua`'s leave handler before it releases the body).
- `CS.absent[info.ID] = { cd, body }`: offline owners' bodies this round, spawned here or released
  by `presence.lua`.
- Postfix on `GameServer.EndGame` (`crewswap.offline.endgame`): clear round flags on an unsaved end.
- `CS.onSavePlayersPre` / `CS.onSavePlayersPost` entries: despawn old corpses and stash wallets;
  restore wallets and clear `StartItemsGiven`. Errors are logged and never block the save.
- `OB.FORCE_FILE`: the development-only `force-offline-spawn-fail` marker.
- Selftests `offline-patches` and `offline-api`.

### `server/presence.lua`

- `client.disconnected` (a prefix on vanilla's disconnect, so `client.Character` is still set):
  `OB.trackLeaver`, record the client as last controller, then `SW.release` so the body reverts to
  AI instead of freezing.
- Postfix on `GameServer.OnInitializationComplete` queues a joining client; a `think` poll (every
  0.5 s, for up to `JOIN_WINDOW = 180` s) places them with `placement.rejoinTarget` once they are in
  game and synced and the round is not ending. It takes a home back from another driver (not one
  in a conversation or an active traitor), and retries while the client has a living home but no
  body. During a lockdown it only returns a client to their own undriven home.
- `roundStart`: `OB.roundStart()` first, then `placement.roundStart` moves for everyone present.

### `server/roundend.lua`

The round-end restore, kept dead crew and per-character wallets.

- `CS.restoreAll()`: everyone out of borrowed bodies, then everyone back into their home body.
- In Home & Harbor mode the crew-down roster (the `GameSession.GetSessionCrewCharacters` postfix)
  only adds Team1 bodies, so a player's character that somehow became an outpost dweller is never
  offered as crew again.
- Patches on `GameSession.EndRound`, `MultiPlayerCampaign.SavePlayers` (prefix and postfix),
  `MultiPlayerCampaign.End`, `GameSession.GetSessionCrewCharacters`,
  `CrewManager.RemoveCharacterInfo`, `CampaignMode.End` (prefix and postfix), `GameServer.EndGame`,
  `GameSession.Save` (the wallet commit) and `CrewManager.InitRound`.
- `CS.onSavePlayersPre` / `CS.onSavePlayersPost`: hook lists other modules append to; any error in
  them blocks the save. Because `roundend` loads before `safety`, its post-save hook (putting kept
  crew back) runs before the post-save integrity check.
- `CS.reviveKept(path)`, `R.applyRevive(info, actions)`, `CS.snapshotWallets()`,
  `CS.commitWallets()`.

### `server/death.lua`

- The kill redirect: prefix and postfix on `Character.KillProjSpecific`, plus a `think` safety net
  that gives the driver back if vanilla threw between them.
- Undriven permadeath for a home the AI was running (decided by `core/offline.permadeathApplies`,
  so it also holds after a lockdown for bodies tracked in `CS.absent`).
- `RespawnManager.RespawnCharacters` prefix: let go of a dead borrowed corpse before respawn.
- `RetainExperienceForNewCharacter` off (`SaveExperiencePoints` skipped,
  `GetSavedExperiencePoints` returns 0).
- `TAKEOVERBOT` routing (`GameServer.ReadTakeOverBotMessage`) and the `Client.TryTakeOverBot`
  postfix.
- `CS.onDriverDeath(client, body, disconnected)`.

### `server/crewdown.lua`

Holds the round open while Free crew exists, using `core/grace`. A prefix on `GameServer.Update`
sets `UsingFreeCam` on every client so vanilla's crew-down test sees "someone is up"; a postfix and
a `think` hook clear it again. Details in [Lifecycle](lifecycle.md#crew-down-grace).

### `server/safety.lua`

The integrity safety net. See [Safety](safety.md).

- `CS.runCheck(label, quiet)`, `CS.noteLegit(kind, infoId)`, `S.stores(campaign)`, `S.holdsLobby()`.
- `S.finaleWarnOnly()`: true during the Home & Harbor finale (`CS.finalePending`) with
  `finalecheck=warn`; the pre- and post-save checks then only log and tell the admins
  (`G.tellAdmins`) instead of blocking the save.
- Raises `SaveUtil.MaxBackupCount` to 20.
- `CS.poisonSave(p)`: the shared save block used by both `GameSession.Save` prefixes (the path
  gets a `.crewswap-blocked.exe` suffix the game's `SaveSafe` refuses).
- `S.probeSkip()`: the boot probe that a prefix setting `PreventExecution` skips the method;
  a failure is a `CS.fail`.
- Patches on `Character.KillProjSpecific`, `CrewManager.FireCharacter`,
  `MultiPlayerCampaign.DiscardClientCharacterData`, `CrewManager.RemoveCharacter`
  (`crewswap.safety.leftcrew`, a prefix in both modes: a living roster member removed together
  with its info is noted as a legitimate `leftcrew` removal), `GameSession.Save`, `MultiPlayerCampaign.Save`,
  `PriceInfo.HasSoldDefined` (the probe), `GameServer.EndGame`,
  `MultiPlayerCampaign.LoadCampaign` (prefix and postfix) and `GameServer.TryStartGame`.

### `server/admin.lua` (`A`)

- `A.load()` / `A.save()`: `config.txt` in `<SaveFolder>/CrewSwap/`, written via a `.tmp` file and
  a move.
- `A.onChat(text, client)` on the `chatMessage` hook: parses with `commands.parse`, runs the
  command, and returns `true` so the message never shows in public chat (for every sender).
- `A.run(client, cmd)`: `status` for everyone; `pool`, `protect`, `offlinebots`, the four Home &
  Harbor settings, `owner` and `check` for admins. `A.DLC_LABELS` holds the announcement for each
  Home & Harbor setting and value; without the DLC it adds `A.DLC_ONLY_NOTE`
  (`(Takes effect only while the Home & Harbor DLC is enabled.)`). Changing one of them does not
  rebroadcast the crew state (it doesn't change who is Free).
- Postfix on `CampaignMode.TryHireCharacter`: in `own` pool mode the hirer owns the new hire.

### `server/dlc.lua` (`D`)

The Home & Harbor guard. Loaded in both modes; without the DLC it only registers the
`dlc-dweller-guard` selftest (which then says `SKIP`) and nothing else, because the
`HomeAndHarbor.*` types don't exist and `P.patch` would switch the mod off.

- `D.guard(ch, via, act)`: builds the facts (`D.facts`), asks `core/dweller.decide`, and on a
  refusal logs `dlc: refused <via> of <name> (<reason>)` and posts the chat line. On an allowed
  move it notes the character as `leftcrew`, moves a non-empty wallet (`D.moveWallet`, to the bank
  or the requester's character), drops a player's own character's campaign data like vanilla's
  "new character" (`D.dropOwnCharacter`, which also gives the client a fresh info), posts the
  wallet, drop and claim notes and marks the crew state dirty. The guard holds whenever
  `CS.campaignOk`, so also during a lockdown; in an Ironman campaign it leaves every move to
  vanilla. Chat lines are sent 250 ms later, after the DLC's own "moved to the outpost" line.
- Fail-closed patches (`P.patch`), DLC mode only: prefixes on
  `OutpostDwellerManager.MoveCrewMemberToDweller(Character)` (`crewswap.dlc.tooutpost`: the UI,
  the DLC's `crewtooutpostdweller` console command and the crew branch of event conversions) and
  `OutpostDwellerManager.ConvertNPCToDweller(Character, bool)` (`crewswap.dlc.convert`: events,
  which also turn non-crew characters into dwellers). A refusal or a guard error sets
  `PreventExecution` (and makes `ConvertNPCToDweller` return false).
- Optional hooks (plain `Hook.Patch` in `pcall`; a failure only logs): the requester, a prefix and
  postfix on `PluginData.ServerRead` that remember the client whose message is being handled
  (forgotten on the next tick, at round start, and after one move), and the finale, a prefix on
  `DlcEndingManager.TriggerEndingSlideshow` that sets `CS.finalePending`, logs
  `dlc: the Home & Harbor finale is starting (finalecheck=<v>)` and runs a quiet integrity check
  that tells the admins if it fails. Without the requester hook `mover` pays the bank and
  `claimant` allows the move; without the finale hook the finale save is checked like any other.
- Selftests `dlc-dweller-guard` (both guard patches installed and their methods exist; `SKIP`
  without the DLC) and `dlc-optional-hooks` (`SKIP` when either optional hook didn't install).

## `client/main.lua` (autorun)

Runs on clients only (`if not CLIENT then return end`) and keeps its state in `CSC`.

- `CSC.onClick(cm, p)`: prefix on `CrewManager.CharacterClicked`. Sends a switch request for a Free
  row and suppresses vanilla's click; see [Networking](networking.md#click-handling). A click on
  a character that is not on the player team (for example a row left over for a crew member who
  just became a Home & Harbor outpost dweller) is left to vanilla, which ignores it too.
- `CSC.onRowAdded(cm, p)` (postfix on `CrewManager.AddCharacterToCrewList`), `CSC.styleRow(c)`,
  `CSC.styleAll()`: greys taken rows and labels them with the controller's name, dims crew that are
  not Free for this player, and restores the original colours otherwise.
- `CSC.isActive()`: true once the server has answered the hello (`CSC.gotState`) and the game
  version matches `EXPECT_GAME` (`CSC.versionOk`, read once at load through
  `core/version.gameMatches`; an unreadable version counts as a match and is left to the server).
  Every patch and tick below leaves the crew list to vanilla until then.
- `CSC.rebuildRow(cm, c)`: rebuilds a row whose `IsPlayer` flag flipped since it was built (vanilla
  only builds objective icons for rows that were bots at creation); never mid-drag. The remove and
  every add are wrapped, and a rebuild that loses the row leaves it to the heal.
- `CSC.heal(cm)` and `CSC.shouldHaveRow(cm, c)`: put back, after `CSC.HEAL_GRACE = 2` s, the row of
  every crew member the current state lists (alive, `Team1`, not on the reserve bench) that
  vanilla dropped on a CREW packet; see [Networking](networking.md#crew-row-heal).
- A click on a human row the state doesn't list re-sends the hello (`CSC.helloMessage`, at most
  every `CSC.CLICK_HELLO_EVERY = 5` s) and shows `CSC.TEXT_UNLISTED`.
- `roundEnd` clears the rows, the state and the heal bookkeeping.
- `CSC.think()`: detects the client's own control change through `Game.Client.Character`, then
  `CSC.afterOwnControlChange(newChar)` does the housekeeping singleplayer's character selection does
  and multiplayer skips: close the command UI, clear inventory drag state, `HintManager.OnChangeCharacter`,
  refresh an open Talents tab, and reset or auto-hide the crew list and chat box.
- `CSC.applyState(entries)`, `CSC.notify(text, isError)`, `CSC.sendHello()`.
- Probe-installs both patches and `MakeFieldAccessible(CrewManager, 'crewList')`, and looks up seven
  static classes (`Timing`, `CoroutineManager`, `ConversationAction`, `HintManager`, `TabMenu`,
  `GameSession`, `ChatBox`); any failure sets `CSC.probesOk = false`, which the hello reports to
  the server.
