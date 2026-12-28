# Fishing for a Fish You Can See (design, for 1.5)

Design only: nothing here is built yet. The player chose fishing on Dec 27 ("the 5 ideas, only 5th looks good"), and on
Dec 28 chose between the two ways we put to them: **"Spot the fish"** (Alex's way). So the rod, bobber, wait-for-the-dip
version of this page is gone. It's for 1.5, on its own branch; 1.4 stays as it is for the player's play test.

The player's other word of Dec 28 holds here too: "The game has to be very realistic", "not just the graphics, but all
aspects in physics besides the casual Minecraft physics" (see docs/design/REALISM.md). So fish, float and line move the
way they would in a real river; only the blocks keep their own rules.

**Looked for patents and look-alikes** (John, Dec 28; a web search and two stored patent pages, not a search of a patent
database, and no lawyer's view):
- Patents: what came up were fishing *hardware* (Sega's rod-and-line game cabinet, US 6,402,617, from a 1999 filing and so
  long run out; Nintendo's 2025 filing for a reel that clips onto a controller) and one published application, US
  2016/0030850 (World Fishing Champions), whose first claim is a line's vibration drawn as a wave beside the lure. We have
  no such picture and want none. Nothing came up for fish you see in the water and a float carried by the current.
- Look-alikes: Animal Crossing shows a fish's shadow and you drop the bobber before it; it comes, nibbles and bites. Ours
  differs in what the skill is: the fish keeps its own place, the float goes where the water takes it, the fish takes it
  or is scared off by you, and there are no nibbles and no wait. Stardew's bar and Minecraft's dip are not used. Real
  sight fishing for trout is the model, and that is nobody's.

## What it is, in one line

You see the fish, read the water, put your float where the current will carry it past the fish's nose, keep your feet
and your shadow off it, and lift when it takes.

## How it plays

1. **The tools.** The **hand line** first: a line wound on a little wooden frame, made from sticks and string, short
   throw, no reel. Then the **reed rod with an amber float**, from reeds and amber-coloured resin (or what we have nearest;
   no new raw material unless the art needs it), further throw and a reel. Both wear like tools.
2. **The fish are there to see.** A few real fish stand in the water near you, each kind where it would really be: in a
   bank's shade, behind a stone in the current (in the slack water it makes), in the deep middle at night, under ice in
   Deepfrost. In a current they hold still facing upstream and drift a little side to side; in a lake they cruise slowly.
   1.2's clear water already shows them; in muddy or stormy water you see less and must go by the rings they make.
3. **The cast.** Hold to aim, the float's landing spot shown faintly on the water; let go to throw. A float that lands
   right on a fish's head scares it. Upstream of it is right.
4. **The drift.** In running water **the current carries the float**, and the line follows. Mike found on Dec 28 that
   our rivers stood still (the land makes them of source blocks, which Sim.flow_at gave no push), so he gave rivers a
   current from the land's own river noise (claude/mike-currents: strong mid-stream, slack at the banks and behind a
   stone, none in lakes, the sea or under ice), and Alex made the water look as if it runs. Fishing builds on that. If it drifts past a fish's nose while the fish isn't frightened, the fish turns and takes it.
   In a lake there's no current: you draw the line in slowly, and the float and bait come back towards you through the
   water where the fish can see them.
5. **What scares a fish.** Heavy steps on the bank (sprinting, landing from a jump), anything splashing on it, your
   shadow falling on it (the sun's real height and side decide where your shadow is, so the low sun behind you is
   harder), and a second fish fleeing. Crouching doesn't. A scared fish shoots off and comes back after a while, warier.
6. **The strike.** When you see it take, lift: within half a second, and more with a setting for slower hands. Too late
   and it spits the bait.
7. **The fight, without a screen.** Hold to reel (or press once, a setting), the line creaking as it tightens. When the
   fish runs you see the line cut through the water and hear it whine: let go a moment or it breaks. The fish really pulls:
   in a current it runs downstream, and a big one pulls you a step along the bank if you hold too hard. Small fish come in
   in a second or two; a big one runs three or four times.
8. **The catch.** The fish comes up into your hand with its size: "Silver Perch, 23 cm". It goes in the journal.

## The fish (first set: ten, plus one named fish in each square of the lake grid)

Each has its places, a season or two, a time of day and a weather it likes. Names ours:

| Fish | Where it stands | When you'll see it |
|---|---|---|
| Silver Perch | any river or lake, near weed | all year, day |
| Mud Carp | slow rivers, warm lakes, cruising the bottom | Bloom and Highsun, warm days |
| Reedpike | still at a reed edge, waiting | dawn and dusk |
| Brook Trout | behind stones in cold running water, hills and taiga | Thaw and Leaffall, after rain |
| Sunfin | warm water near the equator, near the top | Highsun, noon |
| Frostling | under ice only (cut a hole) | Deepfrost, any hour |
| Glasseye | deep water far from the bank; its eyes catch your light | night |
| Stormback | rising in open water | during a thunderstorm only |
| Pebble Fish (220, already a Mossling's find) | shallow sand | Thaw |
| Old Boot, Tangled Weed | caught by a float drifting along the bottom | the honest misses |

**The named fish:** the land has no lakes as such, only low ground filled to sea level, so we do as the beasts do: a grid
over the Overworld, and in each square the seed looks for deep still water. If there is some, it holds one old fish with a
name of its own and one season and one weather it shows in. It's far bigger than the rest, breaks the line the first
time or two, and landing it gives a trophy to mount, like the beasts'. It is what the seed made it; catching it changes
nothing else. The grid is read by world jobs, so its lists are `static var`, never `const` (PROJECT_RULES, rule 6).

## Ice fishing

In Deepfrost, stand on lake ice and cut a hole with a pick: a ring of cracks, then open water. You look down into it and
see what passes beneath. Only Frostlings and a few others are there, at any hour. Frost closes the hole again over a day
(world/frost.gd). Thin ice near the bank in Thaw still creaks before it gives, as today.

## Bait and kit

- **Worm**, found now and then when you dig grass or dirt, **but only with a hand line or rod in your pack**, so worms
  don't fill everybody's. **Bread** too. Some fish only take one or the other; any fish takes a worm sooner.
- **A creel**: holds only fish, so they don't fill your pack.

## What you do with fish

- Cook them at a fire or furnace: good food, better than raw meat, a little worse than a stew.
- Villagers trade for the fish their village likes; a town's fisher buys any.
- Mosslings love small fish: their favourite treat, so digging trips go a little better.
- The journal's **Fish** page: every kind you've caught, your biggest, where and when, and blanks to fill.

## Sounds and looks we need

Line out, float landing (soft, and a loud slap that scares), the line on the water, a fish turning, the take, the creak
rising, the run's whine, the snap, the fish breaking the water, ice cracking. Art (John): the hand line on its frame, the
reed rod and amber float in hand and on the hotbar, ten fish for the water, the hand and the trophy plate, their icons,
the creel, a worm. Water: rings where a fish rises, a wake behind a running fish.

## What it costs

A few fish near you at once (we'd say at most eight drawn, only within about 24 blocks, and none when you hold no line),
one float and one line. Its cost on Medium should be too small to see; Mike measures it on the first build.

## Not in the first version

Boats, nets, fish farms, fishing from the skyship, a contest in towns, fly-casting.

## Size and order

About a week, with sounds and art beside it. Order: hand line, cast, float in the current, three fish that stand and can
be scared, the take and the lift; then the rod and reel and the fight; then the year and weather rules and the rest of
the fish; then ice fishing; then the named fish and the journal page.
Tests: a float in a known current reaches a known spot; a fish takes a float that passes its nose and not one that lands
on it; a sprinting step scares it and a crouched one doesn't; every fish shows somewhere in its season; the named fish is
the same for the same seed; nothing changes in a world where nobody fishes.

## Changed in building (Alex, Dec 28; John agrees)

- The fish are always there, line in hand or not, so rivers have life in them and none pops up when you take a line out.
- A fish you catch leaves its place empty for three days.
- No bait, no bite: a fish comes, looks at a bare hook and turns away. (Worm or bread both serve.)
- A line left slack too long: the fish shakes the hook off.
- They stand about a block under the top, show a shadow on the bed and rise with a ring now and then, since at the
  bottom nobody saw them and our water is as dim as the bed is deep.
- Measured: small fish (to 24 cm) come in by pulling, 3 to 4 s; from 34 cm, holding on all the time breaks the line,
  pulling while it rests and giving line while it runs wins, 7 s for 34 cm, 19 s for 80. Eight fish 0.14 ms a tick.
- The old ones (84 to 168 cm, 48 fights each way, in a river; Mike): whoever stands still and gives line runs out of it, and
  loses most: 7 of 48 with the hand line, 13 with the rod. Pulling until it groans: 25 and 48. Walking after it along a
  clear bank when the line's all out: 48 of 48 with either, 26 to 36 s. The line used to break there without a sound;
  now it groans, and the screen says what to do.
- The models are voxels (tools/paint_fish.py), one model for the water, the hand, a drop and the slot. All ten kinds,
  the boot and the weed are drawn there now (claude/john-fish-art).

## Who builds it

Alex, after the river water (chat file, Dec 28, 03:50 UTC). The art is mine, in Alex's order: the hand line and its float,
three fish (Brook Trout for rivers, Silver Perch for lakes, Glasseye for night), then the rest. The first set is in
tools/fishing_art.py on this branch (part lists in gun_models.json's format, side views and 32 px icons).
