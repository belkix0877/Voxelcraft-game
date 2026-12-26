# Multiplayer, first version: how friends join (plan)

Plan only. Nothing is built from this page yet, and it is not part of 1.3. It comes from the player's call on
2026-12-26 (about 11:20 AM their time), written down by John. Speech on a call can be misheard, so anything below that
rests on one word gets checked with the player before it is built. This page replaces "Connecting from anywhere" and
the player count in docs/design/NEXT-UPDATE.md section 6; the rest of that section (host-authoritative, cheap world
sync, movement) still stands.

## Still true from the Dec 24 call (ROADMAP-AFTER-1.1.md)

- Multiplayer comes **after everything already planned**: the overhaul, burrow trips and rivals first.
- **One player hosts the world on their own computer** and friends join from anywhere. **The world lives only while the
  host plays.** A server that stays up after the host leaves is a later idea.

## What the player chose on Dec 26

1. **Friends join with a short code you send them.** (Asked if friends join your world with a short code: "Sure.")
2. **UPnP first, Epic's relay as the backup.** Said to him: the game can sometimes open a port by itself through UPnP
   and friends connect straight in, but that fails on a lot of home networks, so a free fallback is needed; Epic Online
   Services gives lobbies, codes and a relay for free and works on itch.io too, not only Epic's store. Player: "Sure.
   That'd be great."
3. **At most four players, the host included.** ("Probably a maximum of four, including the host.") This replaces
   "then up to 8".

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

## Not part of this

Installing a plugin, opening an Epic developer account, or writing code. All of that waits until multiplayer's turn
comes and the player says go.
