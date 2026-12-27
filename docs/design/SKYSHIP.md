# The skyship and the Overworld's sky (plan)

Plan only. Nothing is built from this page yet, and it is not part of 1.3. It comes from the player's call on
2026-12-26 (about 11:15 to 11:45 AM their time), written down by John. Speech on a call can be misheard, so anything
below that rests on one word gets checked with the player before it is built. Rewritten at 11:47 AM: the ship no longer
sails to the Skyreach.


**Looked for patents and look-alikes:** the name Wyrmvoid only (web, Steam, itch.io, App Store, Google Play, Epic; Dec 26): no game, place or product by that name. Patents for a ship you build and sail, a sky layer joined by clouds, or the places in the sky: not looked yet. Look-alike games: not looked yet.

## What the player chose

1. **Your town builds a skyship, and it burns ember shards.** First pitched with the Tyrant's heart as fuel ("Sure."),
   then changed on the same call: asked whether it runs on ember shards or still needs the Tyrant's heart, the player:
   "Sure. On the Ember Shards." So the Cinder Tyrant's heart stays with the Rift Key and the portal to the Wyrmvoid,
   and you can sail before beating the Tyrant.
2. **The ship stays yours.** Asked whether it's a one-time ride or stays afterwards: "Probably something you can ride
   around out there."
3. **The sky's danger is storms.** Asked about dangers up there or a peaceful sky: "Probably like storms and stuff."
4. **The ship sails to a sky that is part of the Overworld, and today's Skyreach stays a portal world with a new name.**
   Asked whether to add new places to the Skyreach for the ship: "No, let it be a different portal that you can get into.
   Just rename it to something else and let the actual thing that's in the sky in the overworld be a different part of
   the overworld just above it. They get a ship too." Read back to the player on the call as:
   - today's Skyreach stays its own dimension, reached by the Rift Key's portal, and gets a new name (choice 5);
   - the sky you sail to is part of the Overworld, directly above the land;
   - the ship is how you get up there.
5. **The portal world's new name is the Wyrmvoid.** Asked whether "the Wyrmvoid" works as the new name for today's
   Skyreach: "Sure." Planning only: nothing is renamed in the game yet. A rename touches the dimension's name in
   world/dims.gd (NAMES) and its biome name in world_gen.gd; the journal's chapter and quest in quests.json; the guide
   (docs/GUIDE.md), README, changelog and build notes; and the design pages that say Skyreach. Saves keep the dimension's
   id ("sky"), so old worlds open as they are and only the name they show changes. Older changelog entries keep the old
   name. Name check (Dec 26, web and the big stores): no game, place or product is called Wyrmvoid; the nearest
   are creatures, ARK's "Voidwyrm" and D&D's "Void Greatwyrm". Trademarks not checked.
6. **Three places to sail to in the Overworld's sky: a ruined sky city, a giant nest and a storm peak.** Asked whether
   the sky above the Overworld should have those as places to sail to: "Sure." The details that came with the pitch are
   ours to shape: vaults in the ruined city, and the charged crystals forming on the storm peak (which makes the peak the
   storm rifle's crystal source, docs/design/WEAPONS.md).
7. **Going alone works too** (said on the call, to confirm before it's built). The player asked: "What if you don't
   actually settle with a village and be able to do all that?" and "What if you're just more on your own?" Answered
   "Sure." to: you gather every part yourself and craft a smaller, scrappier ship, more like a raft with a balloon. A
   town gets you a bigger ship faster; alone takes longer but works.

## Ideas the player agreed to as a whole, not one by one

Said on the call; the player answered "Sure." to the plan as a whole. Each is ours to shape.

- **Building it together.** You bring what it takes home to a grown town. Its builders start on the ship, and it takes a few
  trips for parts, so the whole town pulls together. On launch day you sail up through the clouds.
- **How it flies.** Slow and heavy, like a real ship, not a fast mount.
- **It grows.** Upgrades over time: sails, an engine, maybe a small cabin with a bed and chests.
- **Storms up there.** The sky goes dark, lightning strikes near the mast, wind pushes the ship off course. You steer for
  the calm or tie down and ride it out. A big storm can leave rare things, such as charged crystals for upgrades; the
  crystals form on the storm peak (choice 6).

## An idea for the Overworld's sky (said by the assistant on the call, not asked about)

- A bigger storm boss.

## Our proposals, for review (with Alex's notes of Dec 26)

- **The small ship first.** The raft with a balloon is also the safest way to build it: one seat at the helm, lift off,
  fly, come down, come home. If that feels good, the town's big ship is the same thing with a slipway, a crew and
  upgrades. (Alex.)
- **A ship is a model, not blocks.** Walking about on a deck that moves is the hard part and comes first. Bed, chest and
  helm are fixed places on it, not blocks you put down, and nothing can be built on it in the first version. (Alex.)
- **The town.** Building it uses what living blueprints and the builder already do (works.gd, a chest of materials, a
  scaffold that grows), on a slipway outside the town wall. A grown town is the faster way up, not the only one.
- **Launch day.** A scene, not a loading screen: the town gathers, the first ember shards go into the burner, and the
  ship lifts through the cloud layer while the land falls away.
- **The way home and a ship left behind.** It sails down to where it lifted off; a ship you leave at a far place waits,
  and a horn calls it. A setting stills the rocking for anyone who gets seasick. (Alex.)
- **Falling off.** The game's rule stands: what falls is lost unless keep inventory is on. "It costs the trip, not the
  ship" holds for the ship, but your things are gone. Falls come more often on a ship, so a line you can tie yourself to
  at the helm is worth asking the player about. (Alex.) Over the Overworld a fall lands on the ground below, so this is
  softer than the void.
- **Storms.** Weather runs in the Overworld already (gloom, thunder, rain). Wind that pushes a ship and lightning that
  seeks a mast are new, and come after flying works. (Alex.)
- **Order, if the player says go one day:** the Overworld's sky, the raft, docking and home, then storms, then the
  town's ship and its upgrades. The biggest thing since the towns, a version of its own. (Alex.)
- **Saving.** The ship is one saved thing with its upgrades, cargo and where it was left.

## Open questions

- **How much fuel a flight burns.** Enough that fuel is a reason to go back to the Emberdeep now and then, never a
  chore. Our pick: a handful of shards lifts the ship, and a full burner lasts a long trip; Mike balances the numbers.
- **Where the Void Wyrm fights, and where the ship sits in the boss chain.** Our pick: the Wyrm stays in the Wyrmvoid,
  fought on its islands as now. It burns ember shards, so it comes after the first trips to the Emberdeep and
  before the Tyrant. It leads to the Overworld sky's own danger (storms, and later perhaps the
  storm boss above), beside the Wyrm, not instead of it.
- **Room in the sky: sized by Alex (Dec 26, read from the code, nothing built or tried).** His pick: **a layer of its
  own**, not a taller world.
  - A taller world (128 to 256 or more) would double every chunk's memory, also for players who never sail, load land
    under an island two or three times slower, stop rain, snow, ice and plants under every island, touch about 37 files
    and need old saves converted.
  - A layer of its own: the same x and z, clock, season and weather, its own 128 blocks of height and its own saves,
    joined in the clouds. You climb into the cloud deck, white all round for a few seconds, and come out above it; the
    change happens inside the cloud, so there's no loading screen. From the ship the land below is drawn the way the far
    land at the horizon already is, soft through the haze; from the ground you can SEE the sky's islands, the ruined city
    among them, long before you have a ship. A fall drops you through the cloud onto real ground at the same place.
    Old worlds get the sky too, with not one block of their land changed. The three places sit among groups of small
    islands with 100 to 300 blocks of open air between them, which is cheap to load.
  - **What it can't do (notes for the player):** you can't build a tower from the ground up to an island, and while
    you're up there your farm and village stand still, as they do today when you're in the Emberdeep; what needs
    catching up catches up.
  - **How big:** the layer, the cloud passage and the two far views are about as much work as one of the portal worlds
    was, with the ship on top. First to try, before anything is promised: whether the cloud hides the change on the
    player's Mac without a hitch.
- **The Emberdeep comes before any sky (a note for the player).** The ship, the raft included, burns ember shards, so
  whoever sails has been through the Emberdeep portal first, alone or with a town. (Alex's point; we think it's right.)
- **A line to tie yourself to at the helm?** See falling off.

## Not on this page

Multiplayer (docs/design/MULTIPLAYER.md) and the main menu's look (docs/design/MAIN-MENU.md).
