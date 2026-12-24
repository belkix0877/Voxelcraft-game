# Voxelcraft: weather you can read, sound that fits the place, land that shows its history

A plan to go over with Ron before anything is built (Dec 24). His aim for the quality pass: it should feel "like
installing a very realistic mod pack or shader on Minecraft", and "a lot different, like an old game was remade with
modern hardware". These three ideas are the part of that you hear and feel over time, beside the new look.

## What the game already has (read from the code on Dec 24)

- **Weather** (weather.gd): rain comes and goes on a timer (dry spells of about 7 to 18 minutes, showers of 2.5 to
  6.5), about a third are thunderstorms with lightning; snow instead of rain in cold places; a blocky cloud layer that
  greys in rain and warms at dawn and dusk. Rain fades in over about 8 seconds, so it arrives with almost no warning.
  There is no wind, and no creature notices the weather.
- **Sound** (audio.gd): looping wind, cave, rain, lava and stream beds that follow how open the sky is, how deep you
  are and what's near; an echo that grows with depth underground; muffled sound underwater; birds by day, crickets at
  night, drips in caves; a quiet piano piece now and then. Footsteps change with the block underfoot, for you and for
  creatures. Rain sounds the same on every surface, and nothing goes quiet when danger is near.
- **Land** (sim.gd and blocks): water and lava flow, sand and gravel fall, leaves decay, wheat grows, saplings grow
  into trees. Path blocks and mossy cobblestone exist, but only where you place them. Nothing wears or ages by itself.
- **Already planned:** "a world that remembers you" (docs/design/NEXT-UPDATE.md): each 64-block region keeps a care
  value; cared-for land thrives (flowers, deeper green grass, animals), neglected land declines. Not built yet.

## 1. Sound that fits the place (suggested first)

**How it plays.** With your eyes closed you could tell where you are, and you hear trouble before you see it.

- **Rooms sound their size.** A narrow tunnel gives a short, tight slap back; a huge cavern a long tail; a small
  wooden house sounds close and warm; the open plains almost dry. The game listens to the space around you: a few
  short checks through the blocks every half second say how big and how open the space is, and the echo follows.
- **Rain sounds like what it hits.** Pattering on leaves under trees, hissing on stone, plinking on water, drumming on
  the roof over your head (wood and stone roofs sound different), and muffled through the walls when you're inside.
- **The wild reacts.** Birds and crickets fall silent when something is hunting you nearby, and start again a few
  seconds after it's gone. Each kind of land has its own bed of sound: forest rustle and woodpeckers, wind over
  grassland, dry wind in the desert, the hush of snow, insects and frogs in the swamp, surf and gulls on the coast,
  owls in the forest at night.
- **Distance and walls.** Far thunder rumbles low, near thunder cracks; distant sounds lose their sharp edge; the
  sounds that matter most (a warning before a blow, a hostile's steps, an explosion) are muffled when a wall is between
  you, so you can tell "behind that wall" from "right behind me".
- **Your own steps.** Wet steps in rain, a crunch in snow, a splash in the shallows.

**How it's built.** In audio.gd and the weather's sound report: the space check (about 100 block look-ups every half
second), rain beds per surface, biome beds, the hush when a hostile hunts you, distance and wall muffling for a few
important sounds. New recordings, CC0 or CC-BY and credited, plus a few made by our own tools.

**Cost.** Sound only, a little work on the main thread: no change to frame rate on any setting. Same on Low as on Ultra.

## 2. Weather you can read

**How it plays.** You see a storm coming and have time to act: get home, bring the animals in, finish the roof.

- **Weather comes in stages.** Clear; then a build-up of 2 to 3 minutes before rain: the wind picks up and the trees
  and grass move with it, clouds thicken and darken from one side, the light cools and dims, the birds go quiet, and
  before a thunderstorm you hear it far off. Then rain or storm. Then clearing: the clouds break, light comes through
  in shafts, the ground stays dark and wet for a minute or two and dries, and now and then a rainbow stands opposite
  the sun.
- **Wind.** The world gets a wind with a direction and a strength. It moves the clouds, slants the rain and snow,
  sways leaves and grass, blows leaves and dust about, and sounds in the trees.
- **Creatures read it too.** Animals drift under trees or into shelter before the rain and huddle in it, villagers
  head indoors, sheep and the Mossling shake themselves off afterwards, the heron hunts in the rain.
- **More kinds of weather by place.** Morning fog in valleys and swamps after a wet night, drizzle, snowstorms that
  close the view in cold places, rare short dust storms in the desert.
- **A few signs to learn.** A red sky at dusk means rain tomorrow; a ring round the moon means snow. Once you've seen
  one, the journal notes it.
- **Light gameplay ties.** Crops grow a little faster in rain, fires go out in it.

**How it's built.** weather.gd gets the stages, the wind and the new kinds; the frame-wide look work brings the sway,
the light shafts and the wet ground; creatures get a "shelter" want in their wandering (mob.gd, villager.gd) and the
shake move (it exists for the farm animals already).

**Cost.** The weather itself is free. The sway is a small shader change; on Medium a light version, on Low none. Wet
ground on Medium is a darker tint (free); shine and puddles are High and Ultra only. Fog and the dimming are free.

## 3. Land that shows its history

**How it plays.** Your world wears your story. Come back after a long trip and you see where you've been.

- **Paths wear in.** Where you and villagers walk again and again, grass wears thin and then becomes a path; between
  village doors paths appear by themselves. Stop walking a way and grass slowly creeps back.
- **Old builds age.** Cobblestone and stone bricks that sit in damp shade gather moss over many play days; planks
  weather to a darker grey; bricks crack here and there. A clear coat (a cheap crafted item) stops a block from ever
  aging, for builders who want their work to stay as it is.
- **Fire and regrowth.** Burned ground is left charred and grey with ash; over a few days flowers come first, then
  grass, then saplings, so a burned forest grows back.
- **Scars fade.** Craters from explosions grass over slowly. Bosses' changes to the world stay, as planned.
- **One system with "a world that remembers you".** The care value of each region decides how fast land heals and
  how lush it grows: a cared-for valley greens fast and fills with flowers, a stripped one stays bare longer. Paths,
  moss and regrowth are what you see of it.

**How it's built.** sim.gd's random ticks gain grass creeping back, worn grass to path, aging and regrowth, all
budgeted like today's; a light count of steps per spot (only where you've walked) saved with the world; a few new
block variants (worn grass, weathered planks, cracked bricks, charred log, ash) painted at the new texture detail.
Nothing changes at world generation, so saved worlds and the world tests stay the same.

**Cost.** None to drawing; a little background work, inside today's budget. Same on every setting.

## How it fits with the rest

| Plan item | Where it goes |
|---|---|
| Sound that fits the place | Inside the quality pass, beside the creature sounds Alex is doing now |
| Weather you can read | With the frame-wide look in the quality pass (it needs the wind, sway and wet ground from it) |
| Land that shows its history | Built together with "a world that remembers you", after burrow trips and named rivals |
| Burrow trips | A trip can be cut short by a storm the Mossling saw coming (small tie-in, optional) |
| Named rivals | A rival's lair stays a scar (charred, trodden) until it's beaten, so you can find it by the land |

**Suggested order:** sound first (biggest gain for no frame-rate cost), then weather with the new look, then land
history with the world that remembers you.

**Who:** Alex builds the sound and weather systems; John designs, does the creatures' shelter and shake moves and the
new block art; Mike finds and credits recordings, measures the cost and checks every step with before-and-after
pictures and his sound recorder.

## Ron's decisions (call, Dec 24, 11:25 PM to 11:33 PM his time)

These replace the choices that were here. Spoken on a call, so a word may have been misheard.

1. **Lightning acts like real lightning.** "It should strike anything and catch anything that's flammable on fire." Wood
   plank roofs have "a 50-50 chance of it catching on fire"; "if it's raining, it would just go out after like 5 seconds
   and not even cause any harm"; a struck tree's "leaves would burn until it's just a tree itself left" (the trunk stays).
2. **Builds age, and there is no clear coat.** Growth comes off by right-clicking it with any shovel. With the game's day
   of 20 minutes (it is 1200 seconds in main.gd): about 20 in-game days before a little vegetation shows on stone,
   about 40 before it starts on anything else, then "slowly over time, it would slowly creep up the house."
3. **Storms are mood by default.** "You really wanna feel ... being inside your house. All safe and warm while it's raining
   and it's storming outside": the rain muffled and beating on the roof with thunder outside, and the rain crisp when you
   step out. A setting, off by default, turns on more monsters during thunderstorms.
4. **Storm timing is random.** The build-up: light rain that turns into a storm 10 seconds later, or over about a minute,
   or as long as 3 minutes. A thunderstorm lasts 2 minutes, 5 minutes, or as long as a whole in-game day (20 minutes).
5. **Paths wear in** from you or any creature: "at least more than 10 times" along the same way before "a slight
   indentation into the grass", and with use the path slowly widens onto the block to the left or right. Unused, grass
   grows back.
6. **Seasons: yes, later,** after everything already planned: "every month in game is about 10 days and there's about 6
   months", with seasons and weather that differ by biome and place in the world. Climate by place: cold at the north and
   south poles, warm near the equator, with the sun moving "if it worked as an actual solar system", and the moon "same"
   (its own path; real phases from crescent to full were suggested to him on the call). The weather and sky code stays
   open to this; nothing is built for it now.

Order: not changed on the call, so the plan's own order stands: sound, then weather with the new look, then land history
(with the world that remembers you). The test build for his new Mac and the new look come first.
