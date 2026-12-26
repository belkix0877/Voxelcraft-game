# The skyship: how you reach the Skyreach (plan)

Plan only. Nothing is built from this page yet, and it is not part of 1.3. It comes from the player's call on
2026-12-26 (about 11:15 AM their time), written down by John on their "Sure." to "Want me to put this down as the
sky plan for the team?" Speech on a call can be misheard, so anything below that rests on one word gets checked
with the player before it is built.

## What the player chose

1. **Your town builds a skyship, fuelled by the Cinder Tyrant's heart**, instead of only stepping through the
   Rift Key's portal. (Pitch: "your town builds a skyship, fuelled by the Tyrant's Heart, instead of just stepping
   through the Rift Key portal. Old worlds would keep their portals." Player: "Sure.")
2. **The ship stays yours.** Asked whether it's a one-time ride or stays afterwards: "Probably something you can ride
   around out there."
3. **The sky's danger is storms.** Asked about dangers up there or a peaceful sky: "Probably like storms and stuff."
4. **Old worlds keep their portals.** Part of the pitch the player said yes to. A world that already has a Rift Key portal,
   or a Rift Key in a chest, keeps working as it does now.

## Ideas the player agreed to as a whole, not one by one

These were said on the call and the player answered "Sure." to the whole plan. Each is ours to shape, and any of them can
change if it plays badly.

- **Building it together.** You bring the heart home to a grown town. Its builders start on the ship, and it takes a
  few trips for parts, so the whole town pulls together. On launch day you sail up through the clouds into the sky.
- **How it flies.** Slow and heavy, like a real ship, not a fast mount.
- **Where it goes.** It docks at the Skyreach's floating islands.
- **It grows.** Upgrades over time: sails, an engine, maybe a small cabin with a bed and chests.
- **Storms up there.** The sky goes dark, lightning strikes near the mast, wind pushes the ship off course. You steer
  for the calm or tie down and ride it out. A big storm can leave rare things, such as charged crystals for upgrades. (The weapons plan's storm rifle leans on
  these crystals: docs/design/WEAPONS.md.)
- **Speed.** Flying over open sky needs land loaded ahead of the ship, which leans on the faster loading that is now on
  the work branch (several cores, 3f8c1df).

## How it fits what we have (our proposal, for review)

- **The heart.** Since 1.2.0 the Rift Key needs the Tyrant's heart. In new worlds the heart goes into the ship
  instead. The Rift Key recipe stays for old worlds and for anyone who already holds a key, so nothing is lost.
- **The town.** Building it uses what living blueprints and the builder already do (works.gd, a chest of materials,
  a scaffold that grows), on a slipway outside the town wall. A grown town is the faster way to the sky (see the open
  questions for going alone).
- **Parts.** A short list the journal shows, each from a place you've already been: timber and rope, iron fittings,
  something from the Emberdeep for the burner, cloth for the sails. A few trips, not a grind.
- **Launch day.** A scene, not a loading screen: the town gathers, the heart is set in the burner, and the ship lifts
  through the cloud layer while the land falls away. The Skyreach loads during the climb.
- **Flying.** Your own block-built ship would be the dream, but a fixed ship we model first is far safer to make
  feel good. Proposal: a fixed hull first, with upgrades that add parts to it; a ship you design yourself later, if
  ever.
- **Storms.** The weather system from 1.2 (gloom, wind, lightning) already exists; up here it gets a stronger wind
  and lightning that seeks the mast. Tying down is an action at the helm. Nothing lost to a storm but time and course,
  unless you leave the deck.
- **Falling off.** The void under the Skyreach already takes what falls. A rail and a rope ladder at the dock, and the
  ship comes back to its last dock if you fall, so a fall costs the trip, not the ship.
- **Saving.** The ship is one saved thing with its upgrades, cargo and last dock, in the world's save.

## Open questions for the player (with our picks)

- **Can you reach the sky without a town?** The player asked on the call: "What if you don't actually settle with a
  village and be able to do all that?" and "What if you're just more on your own?" Our pick, said on the call and
  answered "Sure.": yes. You gather every part yourself and craft a smaller, scrappier ship, more like a raft with a
  balloon. A town gets you a bigger ship faster; alone takes longer but still works, and feels earned. To be confirmed
  with the player before anyone builds it.
- **Can the ship fly over the Overworld too, or only in the Skyreach?** Our pick: only in the Skyreach at first; over
  the Overworld it's a big new load on land streaming.
- **Can you build or change the hull yourself?** Our pick: not in the first version; upgrades in fixed places.
- **Does the Void Wyrm come for the ship?** Our pick: yes, its fight can happen on deck and around it, with the old
  island fight kept for portal worlds.
- **Can more than one person ride?** Waits for multiplayer.

## Not on this page

Multiplayer and Highloam's look are still being talked through with the player, so they're left out here.
