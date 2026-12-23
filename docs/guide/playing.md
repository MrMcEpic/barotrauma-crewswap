# Playing

This page is for players. It assumes the LuaCsForBarotrauma mod is enabled
([Client install](client-install.md)) and the server runs CrewSwap in a multiplayer campaign.

## A few words first

- Your **own character** (your *home*) is the one you created or were given for this campaign.
  It is still yours, and the save stores it as yours.
- Every other crew member is a **bot**. They are the crew in the crew list, including any
  you hire.
- A crew member is **Free** for you when it is alive, conscious, nobody is playing it, and the
  server's settings let you take it (see [pool and protect](#who-you-can-take)).

## Switching

Open the **crew list**, the vanilla list of crew portraits on the left side of the screen, and
**click a Free crew member's row**. The server checks the request. Within a moment you are
playing that character, and you see:

```text
[CrewSwap] Now playing <name>
```

The character you left becomes a bot again right away. It keeps its inventory and its orders,
pauses for a moment, and carries on with what it was doing.

CrewSwap tidies up after each switch the way singleplayer does: it closes the command wheel,
drops any item you were dragging, refreshes an open Talents tab, and updates the hints.

### What the rows mean

| Row looks like | Meaning | Clicking it |
|---|---|---|
| Normal colours | Free for you | Switches you into that character |
| **Greyed out**, with a player's name on the right | That player is playing it | Nothing from CrewSwap; the game's usual click behaviour |
| Normal row, **dimmed name** | A crew member you can't take right now | You get a chat line saying why (for example, it belongs to another player) |
| Your own current character | You | The game's usual click behaviour |

**Dragging rows to reorder them still works.** A drag doesn't count as a click, so it never
switches you. **The order (command) button** on each row works as usual too, so you can give
orders to bots without taking them over.

**A row can briefly disappear.** When someone joins or rejoins, or a bot is hired, fired or
benched, the game sends its crew list again and drops some rows for a moment. CrewSwap puts them
back after about two seconds. If you click a row CrewSwap doesn't know about yet, you get
`That crew member is not in the list from the server yet. Refreshing it; try again in a moment.`;
click again shortly. See [A crew row disappeared](troubleshooting.md#a-crew-row-disappeared).

### Cooldown

You can switch once every **3 seconds**. Click too soon and you get:

```text
[CrewSwap] Too fast, wait 2 more second(s) before switching again.
```

### When you can't switch

| Message | Why |
|---|---|
| `[CrewSwap] Finish the conversation before switching characters.` | You're in a conversation dialogue. |
| `[CrewSwap] You can only switch characters while a round is running.` | The round is ending, or hasn't started. |
| `[CrewSwap] Hold on, you are still joining the round.` | You haven't finished joining or syncing yet. |
| `[CrewSwap] You can switch once your own character has joined the crew (after you first spawn).` | You're new to this campaign and haven't spawned yet. |
| `[CrewSwap] You cannot switch characters while spectating.` | You chose to spectate in the lobby. |
| `[CrewSwap] Traitors cannot switch characters.` | You're the traitor this round. |
| `[CrewSwap] Someone else is already playing that character.` | Another player took it first, possibly in the same instant. |
| `[CrewSwap] That character is dead, unconscious or otherwise unavailable.` | It isn't in a state you can take. |
| `[CrewSwap] That character belongs to another player.` | Pool or protect settings stop you taking it. |
| `[CrewSwap] That is not a crew member you can switch to.` | It isn't part of your crew (for example, an outpost NPC). |
| `[CrewSwap] CrewSwap is off right now.` | CrewSwap is inactive (type `!crewswap status` to see why), or your copy is out of date or failed to start. In that case you'll also have seen "Your copy of CrewSwap is out of date..."; update it and rejoin. |

A click during a camera transition (for example, the end-of-level cinematic) is quietly
ignored, because the transition would undo the switch.

**A downed character doesn't stop you.** You can switch out of a body that is unconscious or
dying, just like in singleplayer.

## Who you can take

The server admin sets two options (see [Admin commands](admin.md)). `!crewswap status` shows
them to anyone.

**Home protection on** (the default): other players can't take your own character, and you
can't take theirs. Bots are fair game.

**Home protection off:** while you're playing someone else, your own character is Free for
the others, and theirs are Free for you. A player who leaves mid-round leaves their body as a
bot, and with protection off others can take it for the rest of that round. From the next
round, an offline player's character still plays as a bot (unless the admin has turned
`offlinebots` off; see [Offline players](#offline-players)), and with protection off it is Free
like any other bot.

**Pool `shared`** (the default): any Free crew member can be taken, apart from protected homes.

**Pool `own`:** each bot belongs to a player.

- A bot you **hire** while the pool is `own` is yours.
- A bot nobody owns yet (the starting crew, or anything hired before `own` mode was turned on)
  belongs to **the first player who plays it while the pool is `own`**.
- You can always take your own character.
- In `own` mode, another player's own character is off limits. The only exception: with
  protection off, an admin has made you its owner with `!crewswap owner`.
- Admins can reassign a bot with `!crewswap owner`.

Changing these settings never kicks anyone out of the character they're playing. It only
affects new switches.

## When your character dies

When the character you're playing dies, the crew list updates and you can **click any Free
crew member** to keep playing straight away.

- The death counts against **the character that died**, not you. Any death penalty or
  permanent death applies to that character. Being the one who drove it doesn't make you a
  spectator.
- The **body stays where it died**, so you can go back for the gear.
- **Nobody Free?** (MidRound respawn) Then the usual vanilla respawn brings back your own
  character. If your own character is still alive but someone else is playing it (protection
  off), you wait until somebody Free turns up.

### Everyone is down

Normally the round ends soon after every player's character is dead or down. With CrewSwap, if
there are still Free crew members, the round is held open for **2 minutes** so someone can
switch in:

```text
[CrewSwap] Everyone is down. Pick a crew member from the crew list within 2 minutes or the round ends.
[CrewSwap] 30 seconds left to pick a crew member.
[CrewSwap] Nobody switched in — the round will end.
```

Switching into anyone cancels the countdown. If nobody does, the round ends as vanilla would.

### Bots who die come back

Outside Permadeath, a crew member who dies is **not** gone for good, unlike vanilla bots. They
come back as a bot at the start of the next round:

- after a **saved** round end, with vanilla's usual death penalty to their skills
- after an **unsaved** round end (a failed round, or a vote to end), with no penalty, because
  the round is rolled back anyway

Characters you **fire** are still removed, as in vanilla.

### Permadeath

With Permadeath on (and Ironman off):

- Every crew death is permanent: bots, your own character, or another player's character,
  whoever was playing it.
- If **your own character** dies for good, the next crew member you take who isn't another
  player's character becomes **your new character**. It is stored as yours from then on.
- The game's "take over a bot" prompt after death still works. CrewSwap handles it as a
  normal switch. Hiring a new character from that prompt is allowed only once your own
  character is permanently dead (or when you have no character in this campaign yet). Otherwise you get
  `[CrewSwap] You can only take on a new crew member once your own character is permanently dead.`

## Joining, leaving and rejoining

- **New to the campaign?** You spawn as your own character as usual. Once you've spawned, you
  can switch.
- **Leaving mid-round:** the character you were playing goes back to being a bot straight away
  and keeps working. Vanilla wouldn't do that: it would leave the body frozen and kill it after
  a while. This also means disconnecting is no escape from a fight.
- **Rejoining:**
  - with protection **off**: you go back into the character you last played, if it's still Free
  - otherwise: you get **your own character** back, as long as it's alive, even if it's
    unconscious. If another player is playing it, they're moved to their own character and told
    `[CrewSwap] <your name> is back and has taken their character back.` (with
    `You have no character now: pick a Free crew member from the crew list.` added when their own
    character isn't Free). CrewSwap doesn't pull anyone out mid-conversation or while they're the
    active traitor; it waits and tries again.
  - This happens as soon as you have finished loading into the round (CrewSwap keeps trying for
    up to 3 minutes, and never moves anyone while the round is ending). If it doesn't, click a
    Free row to switch.
  - If your own character died while you were away, the usual vanilla respawn rules apply.

## Offline players

By default, a player who isn't connected doesn't vanish from the crew. At the start of every
round, **each offline player's own character spawns as an AI bot** and works like any other bot
for the whole round. The server admin can turn this off with `!crewswap offlinebots off` (see
[Admin commands](admin.md#crewswap-offlinebots-onoff)); `!crewswap status` shows the setting.

- **It's still their character.** The save keeps it as that player's own character, exactly as
  vanilla saves a player who left mid-round. When they come back mid-round they get it back as
  described under [Rejoining](#joining-leaving-and-rejoining). When they're connected at the
  next round start, it spawns for them as normal.
- **Who else can take it** follows home protection: with protection **on** (the default) nobody
  else can, so it stays a bot. With protection **off** it is Free like any other bot, except that
  in `own` pool mode only a player an admin made its owner with `!crewswap owner` can take it.
- **Deaths count as usual.** Outside Permadeath, an offline player's character that dies comes
  back next round with vanilla's usual death penalty, and keeps its money. In
  Permadeath its death is permanent, just like anyone else's. (Admins who don't want that can turn
  `offlinebots` off.)
- **Not every offline character spawns.** At most the server's maximum player count minus the
  players currently connected spawn, most recently connected first. A character that is
  permanently dead, has been replaced by a new character, or is a new hire still waiting for the
  respawn shuttle never spawns this way.
- **Offline bots don't count as players** for vanilla's crew-down check: if every connected
  player is down, the round still ends as usual (after the
  [2-minute window](#everyone-is-down) when there's a Free crew member to switch into).

## Home & Harbor outposts

On a server with the Home & Harbor DLC, crew members can move to and from your outposts:

- **A dweller who joins the crew** shows up in the crew list within about a second, as an
  ordinary Free bot you can switch into. A bot that went to an outpost and comes back counts as a
  new, unclaimed crew member.
- **Some moves to an outpost are refused**, and chat says why: a character someone is playing,
  a dead crew member, and (unless the admin allows it) a player's own character always stay in
  the crew. Depending on the server's settings, a bot with money or a bot another player claimed
  may stay too. See [Differences from vanilla](vanilla-differences.md#home--harbor).
- **A bot's money** goes to the campaign bank when it moves to an outpost (or to the character of
  the player who sent it, if the admin set that).
- Every player on such a server must own the DLC; that is a vanilla rule, not a CrewSwap one.

## Round start

- **Protection on:** everyone starts the round in their own character.
- **Protection off:** everyone starts in the character they last played, if it is Free.
  Otherwise they start in their own character.

## Round end, money and XP

- **Mission pay and round-end rewards** go to the character you're playing when the round
  ends, whether the round ends with a level transition or a save-and-quit. Crew nobody was
  playing get what vanilla bots get.
- Just before the game saves, CrewSwap puts every player back in their own character, and the
  bots stay bots. This is what keeps the save clean.
- **Money belongs to the character.** Each crew member has their own wallet and salary
  setting, and switching never moves money. A bot's wallet is kept through saves. If the round
  ends without saving, everyone's wallets go back to the last save, bots' included.
- **XP and skills belong to the character too.** Your own character only gets XP from what
  it does. While you play someone else, your own character is idle crew and gets mission XP and
  round-end talent effects like a bot does.

For the full list of changes from vanilla, see [Differences from vanilla](vanilla-differences.md).
