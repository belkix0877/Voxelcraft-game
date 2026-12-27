# Fishing That Knows the Year (design, for after 1.4)

Design only: nothing here is built, and nobody builds it before 1.4 is out. The player chose it on Dec 27 ("the 5 ideas,
only 5th looks good", the fifth being this one, from docs/design/IDEAS-1.5.md). Everything below the first line of each
part is ours to shape and to put to the player where it changes what they'd see.

**Looked for patents and look-alikes** (John, Dec 27; a web search, not a search of a patent database, and no lawyer's view):
- Patents: what came up were fishing *hardware* (a 1990s simulated fishing reel, and Nintendo's 2025 filing for a reel
  that clips onto a controller). Nothing came up for fishing rules in a game. A patent search proper has not been done.
- Look-alikes: fishing is in a great many games. The well-known ones are Stardew Valley (a bar you keep over a darting
  fish; seasonal fish; one legendary fish per place), Minecraft (cast, wait for the bobber to dip, reel), and Animal
  Crossing (a fish's shadow nears the bobber). Fishing itself is free to use; we copy none of their screens or names.
  So: **no bar-keeping minigame** (that is Stardew's own), and the one named fish of a lake is ours in look and words.

## What it is, in one line

A rod, a bobber and a bite you feel, with fish that follow the year, the weather and the place, so the same lake fishes
differently in Thaw and Deepfrost, at dawn and at noon, in rain and in sun.

## Why players will love it

- A calm thing to do between adventures, that pays you in food, a little money's worth and stories.
- It uses what 1.3 made: seasons, ice on the lakes, poles and equator, rain and storms, the sun's real height.
- One thing to chase per lake: its old fish with a name, which you may see once and not land for weeks.

## How it plays (our proposal)

1. **The rod.** Crafted from sticks and string (no new raw material). Right-click to cast; how far it flies depends on
   how long you hold. It wears like a tool.
2. **The wait.** The bobber floats. Fish come by in their own time; the wait is shorter at dawn and dusk, in rain, and
   with bait. You see a ripple near the bobber, then a nibble or two (small dips, a soft sound), then the **bite**: the
   bobber goes under with a clear sound and, on a controller, a short rumble.
3. **The strike.** Click within about half a second of the bite to hook it. Too early (on a nibble) and it swims off.
4. **The fight, without a minigame screen.** Hold to reel; the line makes a rising creak as it tightens. When the fish
   runs (you see the line swing and hear it whine), let go for a moment or the line snaps. Small fish come in in a
   second or two; a big one runs three or four times. All in the world view, nothing over it, which is what keeps it
   our own and calm.
5. **The catch.** The fish comes up into your hand with its size: "Silver Perch, 23 cm". A record goes in the journal.

## The fish (first set: ten, plus one named fish per large lake)

Each has places, a season or two, a time of day and a weather it likes. Starting list, names ours:

| Fish | Where | When it bites best |
|---|---|---|
| Silver Perch | any river or lake | all year, day |
| Mud Carp | slow rivers, warm lakes | Bloom and Highsun, warm days |
| Reedpike | lakes with reeds or tall grass at the shore | dawn and dusk |
| Brook Trout | cold, running water in hills and taiga | Thaw and Leaffall, rain |
| Sunfin | warm water near the equator | Highsun, noon |
| Frostling | under ice only (cut a hole) | Deepfrost, any hour |
| Glasseye | deep water, far from shore | night |
| Stormback | any open water | during a thunderstorm only |
| Old Boot, Tangled Weed | anywhere | when you're unlucky: the honest misses |
| Pebble shell | shallow sand | Thaw, a small find (Mosslings like it) |

**The named fish of a lake:** every large lake (seed-made, like the named beasts) has one old fish with a name of its own,
"the Grey Matron of Cold Water" style but ours, with one season and one weather it can be caught in. It breaks the line
the first time or two; its size is far beyond the others. Landing it gives a trophy to mount, like the beasts' trophies,
and the lake's page in the journal is complete. It is what the seed made it: catching it changes nothing else.

## Ice fishing

In Deepfrost, stand on lake ice and use a pick (or the rod's butt) on it to cut a hole: a ring of cracks, then open
water. Only Frostlings and a few others bite there, and they bite at any hour. The hole freezes over again in a day.
Thin ice near the shore in Thaw still creaks before it gives, as today.

## Bait and kit (small)

- **Worm** (from digging grass or dirt, now and then) and **bread** as bait: a shorter wait, and some fish want one.
- **A creel** to carry fish: holds only fish, so they don't fill your pack.
- **Fishing hat?** Not in the first version.

## What you do with fish

- Cook them at a fire or furnace: good food, better than raw meat, a little worse than a stew.
- Villagers trade for fish they like (each village names one); the fisher in a town buys any.
- Mosslings love small fish: one is their favourite treat, which makes digging trips a little luckier (it already
  reads "favourite food" in the trip rules).
- The journal's **Fish** page: every kind you've caught, your biggest, where and when, and a row of blanks to fill.

## Sounds and looks we need

Cast whoosh, line out, bobber plop, nibble ticks, the bite's splash, the line's creak rising, the run's whine, the snap,
the fish coming out of the water, ice cracking. Bobber, rod (in hand and on the hotbar), ten fish icons and 3D fish
for the hand and the trophy plate, the creel, a ripple and a splash in the water shader.

## Not in the first version

Boats, nets, fish farms, fishing from the skyship, a fishing contest in towns. Each is a later idea.

## Open points for the player

- Is the fight right without a minigame screen (our pick, calmer and our own), or do they want a little more to it?
- Should the named fish of a lake count as a trophy beside the beasts' trophies (our pick: yes)?

## Size and order

About a week for one of us, with sounds and art beside it. Order: rod, cast, bobber, bite and strike first, with three
fish; then the year and weather rules and the rest of the fish; then ice fishing; then the named fish and the journal page.
Tests: bite timing, that every fish can be caught somewhere in its season, that the named fish is the same for the same
seed, and that nothing of it changes a world that never fishes.
