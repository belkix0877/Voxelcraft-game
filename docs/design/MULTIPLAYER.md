# Multiplayer, first version: how friends join (plan)

Building started 2026-12-29 (see "Building now" below). Before that it was a plan only, not part of 1.3. It comes from the player's call on
2026-12-26 (about 11:20 AM their time), written down by John. Speech on a call can be misheard, so anything below that
rests on one word gets checked with the player before it is built. This page replaces "Connecting from anywhere" and
the player count in docs/design/NEXT-UPDATE.md section 6; the rest of that section (host-authoritative, cheap world
sync, movement) still stands.


**Looked for patents and look-alikes** (Alex, 2026-12-29; a search by a programmer, not a lawyer's opinion). Three came near:
- *US 12,246,249 B2* (SOFTGEAR, granted 2025, first filed June 2021; its first claim read in the US patent office's
  gazette): a device that passes changes of the land on between players, keeps its own copy, and edits the land for a
  player who "has an edit right" of it. That is worded broadly. Block games have passed changed blocks on through a
  server since about 2010, long before 2021, and we have no edit rights: everybody in the world may build. **To be
  shown to a lawyer before multiplayer is sold,** together with the next one. Don't add "who may build here" rules
  without looking at it again.
- *US 10,850,199 B2* (UberGeekGames, granted 2020, and two later ones of the same name): every computer runs the same
  simulation in step, on numbers turned to fixed point. We don't: one computer decides, the others are told what came
  of it. Only the abstract was read; the patent office's own pages refused our tools.
- *US 7,311,608 B1* (joining a friend's game through a friends list): listed as expired, and we have no friends list.
Short join codes: no patent found; other makers' services hand them out as an ordinary thing.
Look and words: our own screens and wording ("Open to friends", "Join a friend"), nothing taken from another game.

## Still true from the Dec 24 call (ROADMAP-AFTER-1.1.md)

- Multiplayer comes **after everything already planned**: the overhaul, burrow trips and rivals first.
- **One player hosts the world on their own computer** and friends join from anywhere. **The world lives only while the
  host plays.** A server that stays up after the host leaves comes later (see the end of this page).

## What the player chose on Dec 26

1. **Friends join with a short code you send them.** (Asked if friends join your world with a short code: "Sure.")
2. **UPnP first, Epic's relay as the backup.** Said to the player: the game can sometimes open a port by itself through UPnP
   and friends connect straight in, but that fails on a lot of home networks, so a free fallback is needed; Epic Online
   Services gives lobbies, codes and a relay for free and works on itch.io too, not only Epic's store. Player: "Sure.
   That'd be great."
3. **At most four players, the host included.** ("Probably a maximum of four, including the host.") This replaces
   "then up to 8".
4. **The first version is local hosting only.** "I think for the persistent servers, let's do that later and just
   only do the servers that um, stay on as the host is in the game." The world is open while the host is in the game
   and closes when they leave.

## How it would work (our proposal, for review)

- **Hosting.** Pause menu > Open to friends. The game tries UPnP first. Either way it registers a lobby with Epic's
  service and shows a short code (six letters, no look-alike letters such as O and 0) and a Copy button. The code dies
  when the host closes the world.
- **Joining.** Main menu > Join a friend > type the code. The game asks Epic's lobby for the host, tries a direct
  connection, and falls back to Epic's relay without the player having to know which one it got. A small line on the
  pause screen says "direct" or "relayed" for whoever is curious.
- **Four at once.** The host plus three. A fifth sees "This world is full (4 of 4)".
- **What carries over from section 6:** host-authoritative over Godot's multiplayer layer; clients build terrain from
  the seed themselves and the host sends only changed blocks; movement predicted on each client and corrected by the
  host; others sent at 20 Hz within each player's range.
- **Phases.** Two players in one dimension first, then all four, then dimensions, bosses and echoes per player.
- **Steam later.** When the game goes to Steam, Steam's own relay was named on the call as the other way; it would sit
  behind the same code screen.

## What was found, and from where

Found on the web by the main channel, read from stored copies of the pages, not by me:
- Epic's licensing page: Epic Online Services are free, with no royalty or hosting fees, and commercial use is allowed.
- Epic's FAQ: usable on any storefront and with any engine; an Epic account is for games that offer "Sign in with Epic".
- Two MIT-licensed Godot plugins list Windows and macOS: Daylily-Zeleen/GD-EOS (its README names an EOSMultiplayerPeer,
  Godot 4.3 or later) and 3ddelano/epic-online-services-godot (Godot 4.2 and later, peer to peer).

## Building now (from 2026-12-29)

The player, Dec 29, after we offered multiplayer as the next job: "if you want, after the multi player id added why
don't you all play the game together of sam, joe, you (john), alex and mike for 15 minutes?" We read that as go for
multiplayer, and the main channel told the player so.

- **Who:** Alex builds it (the player wants the very important work done by Alex, Dec 28); Mike tests it.
- **Where:** its own branch, apart from 1.5. The 1.5 test build the player is playing stays as it is.
- **First step:** two players in one world, on one network, with the host's computer in charge. Join codes, the relay
  and up to four players come after that works.
- **Before code:** the patent and look-alike line above is still "not looked yet"; Alex's rule is that it is filled
  in before anybody builds.
- **The player's own steps, later:** opening an Epic developer account and accepting Epic's terms. Nobody here does
  either.

### Closing play test: the whole team, 15 minutes

Once multiplayer works and the player says go, Sam, Joe, John, Alex and Mike play one world together for 15 minutes, and write down what
broke and what felt wrong. The limit is four players with the host, so five is one too many. The player, Dec 29:
"also sam will be the 5th person to join to test the player cap." So John, Alex, Mike and Joe are the four in the
world, and Sam tries to join while it's full (it should be turned away kindly). Our suggestion, not answered: then
someone leaves so Sam gets a turn too.

**Our separate cloud computers** (Alex, 2026-12-29): planned as if they can't reach each other. Each sits behind its own
gateway made for going out to the web, and a try at anything else was refused to me, so I didn't push it. The closing play
test therefore runs on ONE computer: the host's game and the others side by side, each of us steering our own player by
script. Four games in software drawing are slow, so the guests run without a picture and one of them draws. Playing from
five places waits for the relay (and the player's Epic account).

### How step one is built (Alex)

- **One decides.** The host's game runs the world as it does alone. A guest's game makes the same land from the seed, but
  runs nothing of its own in it: no creatures' minds, no water, no fire, no villages. It asks for changes and is told what is so.
- **Your own feet are yours.** A guest walks at once, without waiting for the host; the host looks at whether that was
  possible and puts them back if it wasn't.
- **Blocks:** a guest's block shows at once and is asked for; the host says yes to everybody or gives the old block back.
  Land that was changed before you came is sent chunk by chunk as you get near it.
- **Nothing from outside is trusted:** every message has a size, a kind and limits, and what doesn't fit is thrown away
  (never objects or scripts, never a file name). A guest never writes into the host's files, nor the other way round.
- **The link is Godot's own** (ENet), behind one small script, so Epic's relay can take its place later.
- **A guest's things** (inventory, health, bed, place) are kept with the host's world, by a secret of the guest's own.

### What came after step one (Alex, Dec 29)

- **Creatures** think in the host's game only. Each guest is told about those within 80 blocks (a boss: 200), where they
  are fifteen times a second, and draws them with the same code. A guest's blow is asked of the host, who looks at
  whether they could have landed it. Creatures hunt whoever is nearest, not the host.
- **What waits for somebody to come near** wakes for a guest too, however far the host is: a Barrow's guards, traps,
  shrines and Knight, the Mire Warden and its water, Noonwells, named beasts.
- **What lies about** belongs to the world: whoever reaches it first has it. **A chest or a furnace** is lent to one
  person at a time.
- **Weather, lightning, forest fires and falling trees** are the host's, and everybody sees the same ones.
- **The night goes by when everybody who isn't dead is in bed.**
- **Chat** (T): the host's game stars out what's blocked, for each reader as they've set it, and holds back anybody who
  writes more than a line a second or so. **Names** go through the same list whatever the setting says.
- **Four seats**, the host's among them; the fifth reads "This world is full (4 of 4)".
- **Two different versions don't play together**; whoever comes is told which one the world needs.

**Not yet with friends, and how the game says so:**
- The Emberdeep and the Skyreach: their portals stay shut while a friend is here, and nobody can join while the host is
  over there.
- A guest can't befriend a Mossling or go on burrow trips, and has no death echo.
- Fishing is each player's own: two people at one pond don't see the same fish. A villager's stock is each player's own.
- The village's works and the care of land run in the host's game.
- **From outside your home network** the host's router has to let UDP port 24642 through. Join codes that need none of
  that come with Epic's relay, or a server of our own, later.

**How it's tested without people:** two, four or five copies of the game in one world, playing by script
(`godot/debug/together.gd`, test builds only): `--host=<name>` and `--join=<name>@<address>`, with
`--parts=meet,build,mobs,goods,talk,sky,far,look,leave`. Each ends with ALL WELL or how many things there are to look
at. So far only on one computer, never over a real network.

### Names, chat and blocked words (the player, Dec 29)

The player, Dec 29: "and you guys can communicate in the in game chat also, with your respected names, because in
mulitplayer the players need usernames so when you created a world for muiltplayer you can choose your name thats max
24 characters long and min 3, and create a list of names and phrases that are blocked so they don't use anything that
isnt allowed like in any public mulityplayer game."

- **Chat:** text chat in the game, for everyone in the world.
- **Usernames:** 3 to 24 characters, chosen when you create a multiplayer world.
- **Blocked list:** names and phrases that aren't allowed, as in any public multiplayer game.

Our readings, told to the player and not corrected yet: someone joining a friend's world picks a name too, and the
blocked list covers chat as well as names.

Our suggestions, for Alex to judge: two players in one world can't share a name; the check catches obvious dodges
(swapped letters, spaces, look-alike characters) without blocking innocent names; the host's game does the checking;
the repo is public, so the list must not sit there as a page anyone can read; if the list comes from somewhere else,
its licence has to allow a paid game.

### After that: four games on the player's Mac

The player, Dec 29: "then after you test that try to do 4 games being played but you 4 on my mac but run on any
graphic setting that all 4 at least gets 30 fps at the highest graphic setting." So after the five-player test: four
games at once in one world on the player's own Mac (14-inch MacBook Pro, M5 Pro, 24 GB), one each for John, Alex,
Mike and Joe, at the highest graphics setting where all four still hold at least 30 frames a second.

Suggested way, for Alex and Mike to judge: a test build the player opens once. It starts four games side by side, the
four players play by script, and it tries the settings from the highest down. For each setting it notes the slowest
of the four games, not only the average, and stops at the first setting where all four hold 30. It measures with
Dynamic resolution off (how the player plays), uses a test world so none of the player's own worlds or settings
change, watches memory, closes all four games by itself, and leaves a short report the player can send back.

Fallback, the player, Dec 29: "or if 4 does not work since there is not 4 claude code session, then sam, mike, and
alex will just use the mac to play on it / test for 15 minutes". If the self-running build works, one start opens all
four games, so the number of sessions doesn't matter and four stays the first choice; three (Sam, Mike, Alex, 15
minutes) is the fallback. Our reading, not confirmed: the 30 frames a second goal stays the same with three.

### Chat filter switch (the player, Dec 29, in Mike's chat)

As Mike reports it, about 23:18 UTC: "and for the list of blocked words add to the game setting to enable or disable from
being from seeing the blocks or typing them. and add a warning if they select has a disclaimer too."

Built by Mike (claude/mike-names): Settings > Interface > Playing with friends > Chat filter, on from the start. Turning
it off first shows a warning in the player's own words, with "Keep it on" chosen. Mike's reading, not corrected: each
player's own switch; with it on you see stars and what you type is starred for everybody; with it off you see and type
everything, but friends with it on still see stars. Usernames stay filtered either way. The host stars each line for
each reader, so the line as typed never reaches a guest who has the filter on. The blocked list (375 entries, Mike's
and the player's own together) was written for this game, copied from nowhere, and is packed in the repo, not a
readable page.

Open with the player: names of 2 characters. At least 3 shuts out many Chinese, Korean and Japanese names, which are
often 2.

### Order (the player, Dec 29)

"joe's flint lock and sams instead 15 minuite play through start after mulitplayer is added, then ill say when you can
do the 5 player multiplayer test."

1. Multiplayer, with names, chat and the blocked list.
2. Once that's in: Joe builds the flintlock, and Sam does a 15-minute play-through (instead of the first-hour one).
   1.4 has no play test or release of its own (the player, Dec 29: "skip the 1.4 play test ill test it on 1.5 then you
   guys do the mulitplayer test"): the player plays the 1.5 test build, which holds all of 1.4.
3. The five-player test comes after the player has played 1.5, and waits for their own go. In it we talk in the in-game chat under our own names: Sam,
   Joe, John, Alex and Mike.
4. Then four games on the player's Mac (above).

## Open questions (not checked yet)

- **Do players need an Epic account to join?** Not checked in practice. Our aim: no account for the player, the game
  signs in to Epic's service anonymously on its own, if the service allows that.
- **Which plugin?** Which of the two works with our Godot 4.3 build, and with signing and notarising the Mac app.
  Try both in a throwaway project before choosing.
- **What Epic's terms ask of us.** Not read yet. Opening an Epic developer account and accepting its terms is the
  player's step when the time comes; nobody here opens one.
- **Is UPnP still worth having?** Epic's own connection may already try a direct link before it relays. If so, UPnP
  could be dropped to keep the game simpler. To be measured, then put to the player.
- **Steam's relay terms.** Not checked.


## Later: persistent servers

Not in the first version. The player, Dec 26: "let's do that later". What the player asked for when it comes: "for if the
player decides to do multiplayer of create his own or host his own server, it should have an option added to the local
one, to where if it logs off, the world like shuts down. Or pay or run its own persistent server like Minecraft does for
Realms, um, so they can have a persistent server too." So whoever hosts would choose:
- **Local:** the world runs on the host's own computer and closes when they log off (the first version).
- **Persistent:** the world stays up while the host is away. The player either runs that server themselves or pays for
  one, like Realms.

Ideas said on the call, not picked one by one: Godot can run the game with no screen, so the same game can be a
server; a server download, so players run their own on a spare computer or a rented machine; a guess of $5 to $10 a
month for a small rented machine that nobody has checked; persistent servers going with the later paid version with
multiplayer (about $7.99, from the Dec 23 talk).

Open for then:
- **Which kind first?** Our pick, put to the player and not answered: the run-it-yourself server first, paid ones after,
  because paid servers mean running machines and billing players.
- **Does the four-player limit hold on a persistent server?**

## Not part of this

Opening an Epic developer account or accepting its terms: the player's steps. (Writing code and trying plugins in a
throwaway project started Dec 29, above.)
