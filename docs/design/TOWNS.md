# Towns

The third step of a village (docs/design/NEXT-UPDATE.md, section 2): hamlet, village, **town**. As before, it comes from what
you do, and what a place has become it stays.

## What it takes

A village becomes a town when, all at once:

1. **Twelve people live there**, and at least four more than lived there before you came.
2. **There's a wall round its middle.** Anything that nothing can walk or jump over counts: two blocks of stone, a palisade of
   logs, a Bramble Hedge, the wall of a house, a cliff or a bank more than one block high. A door is the gate in it. The game
   walks in from the edge of the village the way a creature would, and if it can reach the well, the wall has a gap; the Journal
   then says where ("a gap to the north-east, 18 blocks from the well"). It has to be 14 by 14 blocks or so at least, so a
   box round the well won't do.
3. **A map maker lives there.** A map maker wants to see far: a home with a window six blocks or more above its door draws one,
   once the place is a village. So every town gets a tower, and it's yours. A tower is a home like any other: closed, a door,
   a light, a bed.

The Journal's "Good Neighbours" chapter ticks these off, as it did for the village.

## What it gives

- **The map maker charts places.** Talk to them in a town: for amber they draw one of the places they know of onto your map. The
  land round it appears on the map as it lies, before you've been there, with a pin on it (a waypoint like any other: rename it,
  hide it, take it off). They know the nearest of each kind you haven't had from them yet: a **Drowned Hollow**, a **Barrow**,
  **another village**, a **ruin, tower or temple**. The price goes by how far it is.
- **The Drowned Hollow is found through them.** When the Thornback falls you hear that a green light has woken under a marsh,
  and that a map maker would know where. You can still come upon the marsh yourself. In a world from before this, where the
  Thornback has already fallen or the horn already worked, everything stays as it was.
- **Blueprints up to 32 blocks** each way, once one of your villages is a town.
- One more thing to trade for each of its people, and no monster comes up within 56 blocks of its well (a village: 36).
- Its name stands larger on the map.

## In the code

- `world/towns.gd`: rank 3, `needs()`, the map maker's home, `near_wall()`.
- `world/town_wall.gd` (Ring): the walk from the well outward, against the way a creature would come in; on a
  worker, only near a village that could become a town, and only again when something was built or taken away there.
- `world/charts.gd` (Charts): what the map maker knows (looked up on a worker), what you had from them, the drawing of the land.
- `ui/trade_panel.gd`: the charts stand above the other offers.
- Saved with the towns in world.json. Nothing of it asks who "the" player is beyond where they stand and what they hold, so it
  can move to a host later.
