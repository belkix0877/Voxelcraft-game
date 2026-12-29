# Multiplayer, first version: how friends join (plan)

Building started 2026-12-29 (see "Building now" below). Before that it was a plan only, not part of 1.3. It comes from the player's call on
2026-12-26 (about 11:20 AM their time), written down by John. Speech on a call can be misheard, so anything below that
rests on one word gets checked with the player before it is built. This page replaces "Connecting from anywhere" and
the player count in docs/design/NEXT-UPDATE.md section 6; the rest of that section (host-authoritative, cheap world
sync, movement) still stands.


**Looked for patents and look-alikes:** not looked yet. (Epic's licence and FAQ pages were read by the main channel for cost and storefronts only, not for patents.)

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

Once multiplayer works, Sam, Joe, John, Alex and Mike play one world together for 15 minutes, and write down what
broke and what felt wrong. The limit is four players with the host, so five is one too many. Our suggestion, told to
the player: the fifth tries to join the full world (it should be turned away kindly), and then we swap someone out.

Not known yet, to find out early (Alex or Mike): whether our separate cloud computers can reach each other at all. If
they can't, ways to run it anyway: one computer runs the host and the other games side by side, each of us steering
our own player by script; or it waits for the relay, which needs the player's Epic account.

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
