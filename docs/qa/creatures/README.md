# Creature sheets for the quality pass

Tools for the old/new check of each creature. Pictures stay out of the repo.

- `creature_sheet.gd`: every creature in each basic pose from the front, side and back, in the game's own light, plus
  what each model costs. `ONLY=zombie,spider` picks models; `OUT` is the folder. The picture's scale comes from
  mobs.json, so an old and a new model line up.
- `compare_sheets.py OLD NEW OUT model ...`: the two next to each other.
- `farm_life.gd`: a farm animal's small moves (grazing, cud, ears, tail, sniff, shake, run, swim), 8 frames each.
- `mossling_moods.gd`: the Mossling in each of its moods, 8 frames each.
- `stalker_moods.gd`: the stalker (storm heron) resting, wading, seeing you, striking, unfolding, hurt and dying, 8 frames each.
- `imp_moods.gd`: the ember imp hovering, scratching, flying, hunting, striking, hurt and dying, 8 frames each.
- `slime_moods.gd`: the bog slime still, hopping, hunting, biting, small, and melting (8 frames each)
- `player_moves.gd`: your own moves (pickaxe, shovel, sword, crouch, ride, swim, climb, eat, fall, hurt) and the zombie's strike; `ONLY=swim,climb` draws just those.
- `stalker_live.gd`: a live stalker: `ONLY=x` draws one gust frame by frame; anything else runs 25 s of it hunting you and prints its gusts and blows.
- `steps_heard.gd`: how many feet land a second in a pen, a village and a chase, and what the walk cycle does when paused.

## Before the quality pass (dcfe22b, the 1.1.0 candidate)

| Model | Triangles | Parts |
|---|---|---|
| player | 108 | 6 |
| skeleton | 156 | 6 |
| spider | 156 | 10 |
| villager_builder | 84 | 6 |
| villager_farmer | 96 | 6 |
| villager_shepherd | 96 | 6 |
| villager_smith | 72 | 6 |
| zombie | 72 | 6 |
| cow | 192 | 7 |
| imp | 144 | 9 |
| mossling | 168 | 7 |
| pig | 144 | 7 |
| sheep | 132 | 9 |
| slime | 12 | 1 |
| stalker | 72 | 6 |
| villager_butcher | 84 | 6 |
| knight | 168 | 6 |
| thornback | 360 | 8 |
| tyrant | 144 | 4 |
| warden | 240 | 7 |
| wyrm_head | 60 | 2 |
| wyrm_seg | 48 | 1 |
| wyrm_tail | 24 | 1 |

Feet landing, ten of a kind within 13 blocks of you: cows 13 a second, villagers 18, spiders 29, zombies 31. The
busiest single creature: 2.6 to 3.8 a second. While the game is paused, a zombie that was walking keeps walking on the
spot (7 steps in 2 seconds).

- `hear_it.gd`: records the game's sound to a .wav without a screen (night, fight, village or herd) and counts every sound.
- Frame rate per creature: `--bench=medium+creatures=zombie` (any kind in mobs.json), in godot/debug/bench.gd.
