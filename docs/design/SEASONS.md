# Highloam 1.3: seasons, with the climate by place

The player settled the frame on a call (24 Dec): "every month in game is about 10 days and there's about 6 months", seasons
and weather that differ by place, cold at the north and south poles, warm near the equator, the sun moving "if it worked as
an actual solar system", and the moon "same". On 25 Dec: "Just continue on to the next version at full speed." Everything
marked **(our call)** is ours and can be changed by one word from them.

## What you see and feel
- **A year is 60 days**: Thaw, Bloom, Highsun, Harvest, Leaffall, Deepfrost, ten days each. A season is a month and a half,
  and it is the other way round south of the equator. A world begins on the 8th of Thaw, in spring (our call). Old worlds
  open in spring too, whatever their day.
- **Spring** fresh green, flowers, showers. **Summer** long days, deep green, thunder. **Autumn** birches gold, oaks from gold to deep
  red, every tree in its own time; grass fades; the leaves fall. **Winter** bare trees, snow on the ground, roofs and pines, lakes you can walk on, long nights.
- **By place.** In new worlds the land gets colder to the north and warmer to the south: 100 blocks a degree, worlds begin at
  35 degrees north, the equator is 3,500 blocks south and the north pole 5,500 north (our call). At the equator there is no winter; at
  the poles the sun stays down for days in midwinter and doesn't set in midsummer. High ground is colder. Worlds made
  before 1.3 keep their land exactly, and have the seasons of 35 degrees everywhere.
- **The sun** climbs high in summer (14 and a half hours of day) and stays low in winter (nine and a half), rises in the east,
  stands in the south at noon. **The moon** goes round once a month: full on the 1st, new on the 6th, rises later every day and is
  often up in daylight; its lit side always faces the sun. A night without a moon is dark.

## Rules
- Winter is never a wall. Nobody freezes to death, and nothing you built is lost (our call).
- It must be readable: everything is told by what you see. The date is in the journal and said in the morning.
- Snow is drawn, not placed: no blocks change, nothing is saved but one number a hemisphere. Ice is real blocks, but the
  save keeps the water.

## How it is built
`world/seasons.gd` knows it all: `Seasons.current` is the open world's (null in the menu).

| Ask | Get |
|---|---|
| `date()`, `season()`, `year()`, `NAMES` | the calendar |
| `warmth_now(x, y, z)`, `freezing(x, y, z)` | how warm it is there now; below -0.5 it freezes |
| `snow_at(x, y, z)` | how much snow lies in the open there, 0 .. 1. Whether it is in the open is yours to check |
| `growth(x, y, z)` | how well things grow outdoors there, 0 .. 1.25 |
| `leaves(x, y, z)` | how far the leaves have turned, and how many are down |
| `sunrise()`, `sun_time(t)`, `Game.sun_time` | 0.25 is always sunrise and 0.75 sunset: use it for dusk, dawn and night |

The shaders' part is `world/seasons.gdshaderinc` and the functions `solid_year`, `cutout_year`, `bough`, `snow_lies` in
`terrain_common.gdshaderinc`.

## Who does what
| Part | Who |
|---|---|
| Land, snow, leaves, sun, moon, climate of new worlds, ice, far land, map colours | Alex |
| What the year does to play: crops and harvest, animals, villagers, Mosslings, the date in the journal and on the map, tips | Sam |
| How the year sounds and moves: steps in snow, breath, falling leaves, quiet winter, long nights and monsters in balance; a whole year played | Mike |
| Words, pictures, the month names, art for anything new | John |
| Free hand: whatever turns up in tests | Joe |
