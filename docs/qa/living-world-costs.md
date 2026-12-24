# The living world: what it costs, and the recordings it needs

For `docs/design/LIVING-WORLD-PLAN.md`. Planning only: nothing here is built. Measured on Dec 24 on our build machine, in
plain game script, best of seven runs, with other work running beside it (so these are on the high side). A frame at 60 FPS
is 16,700 µs; at 30 FPS, 33,300 µs.

## Costs

| What | Measured | How often | Share of a frame |
|---|---|---|---|
| How big is this room (16 directions, 96 look-ups) | 139 µs | twice a second | none you'd notice; spread over 8 frames: 17 µs |
| What the rain is hitting near you (12 columns) | 76 µs | twice a second | the same |
| Is there a wall between you and that sound | 32 µs each | once as a sound starts | fine for the few that matter, not for every footstep |
| Counting a step for worn paths | 0.3 µs | each step, you and creatures | nothing |
| Aging: look at a block and its six neighbours | 9 µs | see below | 10 blocks a frame: 90 µs |

- **Drawing costs nothing extra** for sound, paths and aging. Weather's cost is all in the look: sway, wet ground, puddles,
  shafts. Those get measured with the rig, on Medium and up, as each one lands.
- **The real cost is changing a block**, not deciding to: each change rebuilds the 16 x 16 piece of land it sits in. So
  growth, wear and regrowth should share one small allowance (say two pieces of land a second, never while you're building
  or fighting), and changes in the same piece should go in together.

## What the numbers say about the design

1. **Aging can't use today's growth ticks.** Those keep a list of crops and saplings only. A list of every stone block would
   be huge. Instead: pick random spots in the land around you, about 600 a second in all, and age what they land on.
2. **Only what somebody built should age.** The game doesn't know today who placed a block, so without a mark every cliff
   would go mossy. It needs one: a list of placed blocks per piece of land, saved with the world.
3. **Time away has to count.** Land that isn't loaded doesn't tick. Save the day each piece was last visited, and when it
   loads again catch up in one go, before it's shown, so nobody watches moss pop in.
4. **40 in-game days is 13 hours and 20 minutes of play, 20 days is 6 hours 40.** Nobody can test that by waiting: it needs
   a hidden "skip days" command from the first day, and tests that use it.
5. **Lightning and fire need a limit on spread.** "Can set anything alight" plus wooden houses means one dry strike could
   take a village. Suggest at most about 12 blocks from the strike, and that rain always wins, as the player described.
6. **A storm that lasts a whole day** needs a rain sound that doesn't tire: at least two minutes of rain before it repeats,
   in layers that drift against each other, not the 25-second loop we have.

## Recordings

Licences read on each recording's own page, not in search results. "Have" means it's in the game's credits already.

| Needed for | Recording | Author | Licence | Note |
|---|---|---|---|---|
| Rain in the open, river, surf, sea caves, fire after rain, autumn forest, crickets and frogs at night, steps on forest floor | CC0 Nature, Rain & Water Ambiences | yorgen | CC0 | 11 field recordings, 52 minutes: most of this list in one pack. Downloaded and its licence note read; to listen through before use |
| **Rain in the open, the best one** | AMB Rain Loop 2 | Kresiek The Furry | CC0 | ten minutes and more, very steady (volume varies by 0.4 dB over its best two minutes) |
| Rain on the roof over you | Rain in the Gutter Loop | Ogrebane | CC0 | recorded under a roof and gutter; low part for wood, brighter for stone |
| Rain on a window, indoors | Rain on Window Loop | alxl | CC0 | offered under several licences; we'd use CC0 |
| A strike close by | Thunder, Very Close, Rain, 01 | InspectorJ | CC-BY 3.0 | opengameart.org/content/thunder-very-close-rain-01: one clap, 13 s, the only sharp one found (the storm recording we use is all distant thunder); its loudest moment is clipped in the original |
| Waves on the coast | Beach Ocean Waves | jasinski, shared by qubodup | CC0 | four single waves: good for surf that never repeats |
| Leaves in the wind, walking through leaves | 20 Rustles of dry leaves | qubodup | CC0 | single rustles, so the wind can play them harder or softer |
| Single forest birds | Forest bird sounds | pauliuw | CC0 | ten; noisy recordings, so each must be cleaned and listened to |
| Single frogs in the swamp | Frog Croaks; Ribbit Frog Sounds | EZduzziteh | CC0 | seven in all |
| Thunder, near and far | Thunder & lightning ambience | Gregor Quendel | CC-BY 4.0 | have; "far" is made from it by dulling and stretching |
| Wind for grassland, desert, snow | wind1 | Luke.RUSTLTD | CC0 | have; three versions made from it: dry and thin, low, hushed |
| Wet steps, shallows | 40 CC0 water / splash / slime SFX | rubberduck | CC0 | have |
| Crunch of snow | 42 Snow and Gravel Footsteps | qubodup | CC0 | have |

**Measured** (level over half-second steps; the steadiest two minutes of each are the ones to cut a loop from):

| Recording | Best stretch | Volume varies by | Watch out for |
|---|---|---|---|
| AMB Rain Loop 2 | 7:32 to 9:32 | 0.4 dB | nothing: use this for rain |
| Rainy Morning (yorgen 01) | 0:42 to 2:42 | 0.6 dB | 81% of it is rumble below 120 Hz: must be cut off low, and the rest of it swings by 10 dB |
| River (yorgen 02) | 4:40 to 6:40 | 0.5 dB | nothing |
| Night river, frogs (yorgen 09) | 0:14 to 2:14 | 1.2 dB | bright: turn it down |
| Autumn forest (yorgen 08) | 0:10 to 2:10 | 1.4 dB | rumble; one very loud knock elsewhere |
| Fire after rain (yorgen 07) | 1:06 to 3:06 | 1.3 dB | very quiet, rumble: cut off low, then lift |
| Rain in the gutter | all 62 s | 1.4 dB | nearly clipping: turn it down |
| Rain on window | all 10 s | 0.6 dB | short: only as a layer |
| Surf, sea cave (yorgen 05, 06) | as they are | 3 to 7 dB | waves, so it should swell |

**Still missing:** an owl and a woodpecker with a clear licence. The woodpecker can be made from the wooden knocks we have
(a fast run of taps that slows); the owl needs a recording or a soft hoot from our own tools.

**Turned down:** a pack of single gulls. Its page says the sounds were cut from somebody else's video "with permission", which
we can't check. The coast can do without until a gull with a clear source turns up.
