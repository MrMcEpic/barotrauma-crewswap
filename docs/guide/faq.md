# FAQ

### Does every player need LuaCs?

Every player who wants to **switch** needs the LuaCsForBarotrauma Workshop mod enabled, with
its default settings. Players without it can still join and play their own character as normal.
They just can't switch, and they get one chat message naming the mod to enable. The server needs
LuaCsForBarotrauma too, with its Lua sandbox turned off. See [Requirements](requirements.md).

### Why does the server need the Lua sandbox off?

CrewSwap's safety net raises the game's rolling save backups to 20 and relies on game types the
LuaCs sandbox hides (the sandbox refuses `SaveUtil`, where the backup count lives). Rather than
run without those guarantees, CrewSwap stays off on a sandboxed server and says so. Only the
server needs `DisableLuaSandbox=true`; players keep the default. The trade-off is that every Lua
mod on that server runs unrestricted, so only run server Lua mods you trust there. See
[Requirements](requirements.md#the-server-needs-the-lua-sandbox-off).

### Does CrewSwap work on Barotrauma 1.13.5, 1.15.33, 1.15.34 or with the old LuaCs?

Not this version. It is built for game 1.15.41 with the LuaCsForBarotrauma plugin (1.0.125 or
newer). CrewSwap 0.12.0-beta was the last release for game 1.15.34, 0.11.0-beta the last for game
1.15.33, and 0.10.0-beta the last for game
1.13.5 with the old executable-replacing LuaCs. On any other game version this release switches
itself off with a version mismatch.

### Does it work with the Home & Harbor DLC?

Yes, since 0.12.0. CrewSwap guards the DLC's moves between the crew and the outposts: a
character someone is playing, a dead crew member and (by default) a player's own character are
never sent to an outpost, a bot's money goes to the campaign bank, and a dweller who joins the crew
can be switched into straight away. Admins can tune this with four settings (see
[Admin commands](admin.md#home--harbor-settings)).

Some things to know:

- Every player who joins a server with the DLC enabled must own it. That is a vanilla rule.
- The dedicated server needs the `DLC/Home & Harbor` folder copied from a game install that owns
  the DLC (see [Server install](server-install.md#home--harbor-dlc)).
- Turning the DLC on or off needs a server restart.
- Other DLCs aren't supported yet: with one enabled, CrewSwap stays off and says so in chat.
- In Ironman campaigns CrewSwap is off, so the DLC works exactly as in vanilla.

### Do I have to subscribe to CrewSwap on the Workshop?

No. The server sends CrewSwap to you when you join. Subscribing on the [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3827463751) is optional.

### Will it ask me to enable C#?

Not because of CrewSwap. It's pure Lua and ships no C# code; its client half runs sandboxed.
The game may ask once, the first time you enable LuaCsForBarotrauma, whether to allow that code
mod; that prompt is for LuaCs itself.

### Can I add CrewSwap to a campaign that's already running?

Yes. CrewSwap gives every crew member a stable id the first time it saves the campaign, then
carries on from there. Before that point, vanilla rules applied. For example, bots that died
earlier are already gone.

### Can I remove it again?

Yes. Finish on a saved round end (a level transition or save-and-quit), stop the server and
disable the mod. Before every save, CrewSwap puts every player back in their own character, so
the save is in vanilla shape and vanilla loads it normally. Vanilla ignores CrewSwap's extra
data. From then on vanilla rules apply again: dead bots are deleted, and bots' wallets aren't
kept. See [Server install](server-install.md#removing-crewswap).

### What happens when Barotrauma or LuaCs updates?

**Barotrauma:** CrewSwap notices the new game version at server start and **switches itself
off**. Nothing is patched, and the campaign plays as vanilla until a matching CrewSwap release is
out. Saves made meanwhile are plain vanilla saves; when CrewSwap is back it restores its records
from its recovery file next to the save, apart from any crew it can't match unambiguously. See
[Troubleshooting](troubleshooting.md#crewswap-is-off-for-this-game-version).

**LuaCs:** a different LuaCsForBarotrauma version only gets a warning in the server console, and
CrewSwap keeps running. If the update breaks something CrewSwap relies on, a patch fails to
install or a start-up probe or runtime check fails, and CrewSwap
[switches itself off](troubleshooting.md#crewswap-switched-itself-off-fail).
See [Different LuaCs version](troubleshooting.md#different-luacs-version).

### Does it work with Ironman?

Not yet. CrewSwap stays off in Ironman campaigns and says so in chat once per round.

### Does it work in sandbox, mission or PvP mode?

No. CrewSwap is for the multiplayer campaign only.

### Can I control outpost NPCs, escorts, monsters or the other team?

No. Only your own crew. Home & Harbor's outpost dwellers aren't crew either, but a dweller who
joins the crew becomes a crew member you can switch into.

### Can I use a key to cycle through characters?

Not in this version. Switching is by clicking the crew list.

### Can I get a free rename or move money by switching?

No. Switching gives no rename, and money stays in each character's own wallet.

### Who gets the mission pay?

The character each player is playing when the round ends, on a level transition and on
save-and-quit alike. See [Playing](playing.md#round-end-money-and-xp).

### My own character was idle all round. Does it fall behind?

Your idle character is crew like any bot. It gets mission XP and round-end talent effects the
way bots do.

### A bot died. Is it gone?

Outside Permadeath, no. It comes back as a bot at the start of the next round, with vanilla's
usual death penalty if the round was saved. In Permadeath, every death is permanent.

### What if I disconnect while playing a bot?

The bot goes back to the AI straight away and keeps working. When you rejoin, you go back into
your own character (or, with home protection off, into the character you last played if it's
Free). You get your own character back even if it's unconscious or another player is playing
it; see [Rejoining](playing.md#joining-leaving-and-rejoining).

### What happens to my character while I'm offline?

By default it keeps playing as an AI bot, every round, until you're back. It is still your
character: the save keeps it as yours, and you get it back when you rejoin (mid-round, you take
over the bot; at the next round start, you spawn as it as usual). With home protection on
(the default), nobody else can take it. See [Offline players](playing.md#offline-players).

The admin can turn this off with `!crewswap offlinebots off`, and then an offline player's
character doesn't spawn at all, as in vanilla.

### Can my character die while I'm offline?

Yes, like any other crew member. Outside Permadeath it comes back next round with vanilla's
usual death penalty and keeps its money. In Permadeath the death is permanent, so if your group
doesn't want offline players to take that risk, ask the admin to turn `offlinebots` off.

### Is it safe to remove CrewSwap after offline players' characters have played as bots?

Yes. An offline player's bot is saved exactly the way vanilla saves a player who left mid-round
while their character was still alive, so vanilla loads it as that player's own character. It is
never moved into the bot roster, and never saved twice.

### Can two players grab the same bot at once?

The server decides, and the first request wins. The other player gets
`[CrewSwap] Someone else is already playing that character.`

### Is it compatible with other mods?

Most content mods (items, subs, creatures) should be fine. Be careful with mods that also
change the crew list, character control, or how the campaign saves its crew. Don't combine
CrewSwap with another crew-switching mod such as *Multiplayer Crew Manager*: the two would
fight over the same save data.

### Does it need cheats or disable achievements?

No. CrewSwap doesn't use the `control` command or turn on cheats.

### Is it safe for my campaign?

CrewSwap is built around not losing or duplicating characters. It checks the crew before every
save, refuses to write a save that fails the check, and keeps 20 backups. That said, it is
**beta**: live switching with several real players hasn't been fully tested yet. Back up your
`Multiplayer` saves before you start, and read [Troubleshooting](troubleshooting.md) so you
know how to recover.

### Why is the server stuck in the lobby?

CrewSwap probably locked down after a failed integrity check. An admin should run
`!crewswap check`. See [Integrity alarm](troubleshooting.md#integrity-alarm-and-lockdown).

### Can I host from the game instead of a dedicated server?

CrewSwap is built and tested for dedicated servers. In-game hosting hasn't been tested. See
[Server install](server-install.md#hosting-from-the-game-client).

### Was this made with AI?

Yes. CrewSwap was built with AI assistance (Claude), directed and reviewed by a real software
engineer. It was made for playing with friends and is shared in case others enjoy it. If you'd
rather not use AI-assisted mods, that's completely fine. You don't have to use it.

### Where do I report bugs?

On [GitHub](https://github.com/MrMcEpic/barotrauma-crewswap/issues). See
[Reporting a problem](troubleshooting.md#reporting-a-problem) for what to include.
