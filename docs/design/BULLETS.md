# Bullets that drop and slow (plan, Joe, Dec 29)

Step 6b of WEAPONS.md, by itself on `claude/joe-bullets`. Nothing is built yet.

**Today** a shot is a straight line that lands in the same moment: at 90 blocks as at 3. **After this** it is a round that flies: close by you
notice nothing, far off it takes a moment, falls a little, and has less behind it. You aim ahead of what runs, and a hand higher at what is far.

## The numbers

Worked out, not yet played. Every round falls at 14 blocks a second squared and loses speed to the air (`-k v v`). The sights are set so that
the round crosses the line you look along at one distance ("set for"); before that it is at most 0.07 of a block above it.

| | leaves at, blocks a second | set for | 20 blocks | 40 | 60 | 90 | 120 |
|---|---|---|---|---|---|---|---|
| Sidearm | 170 | 20 | 0.00, 0.13 s | -0.25, 0.27 s | -0.81, 0.43 s | -2.4, 0.70 s | |
| Repeater | 230 | 25 | +0.02, 0.09 s | -0.10, 0.19 s | -0.37, 0.30 s | -1.2, 0.49 s | |
| Revolver | 190 | 20 | 0.00, 0.11 s | -0.19, 0.23 s | -0.61, 0.37 s | -1.8, 0.60 s | |
| Scattergun | 150 | 15 | -0.04, 0.15 s | -0.49, 0.34 s | -1.6, 0.59 s | -5.5, 1.1 s | |
| Long rifle | 320 | 60 | +0.06, 0.06 s | +0.06, 0.13 s | 0.00, 0.20 s | -0.23, 0.31 s | -0.65, 0.43 s |

(How high the round is against where you look, in blocks, and when it gets there. Real rounds are two to three times as fast; at that speed
nobody would see any of this inside the distance the game shows on Medium.)

## The rules

- **Close fights stay as they are.** A round flies its first 0.05 s in the moment of the shot: 7 to 16 blocks. What is nearer is hit at once,
  as today, and that is where nearly all fights are.
- **Damage goes by the speed that is left,** in place of today's step (all of it to 40 blocks, 0.7 past them): all of it to 30 blocks, 0.7 from
  50 on, evenly between. The long rifle keeps all of its damage all the way, as now. A head still counts double.
- **How far:** 90 blocks, the rifle 120, as today. Out of the loaded world a round is gone.
- **Water stops it** after about four blocks. (Today a bullet doesn't notice water at all.) Leaves, glass and ice as today.
- **Wind** doesn't move it: at these speeds it would be a hair. Arrows keep theirs.
- **The abilities** count when the round lands, not when it leaves: Focus, the Scattergun's throw (its pellets are counted as one shot, and only up
  close, so in the same moment), and the rifle's round that goes on through one creature into the next. Quick hand is as it is.
- **Where it went** can be seen: the crumbs where it lands, as today, and a thin short streak of light on its way from about eight blocks out.
  Low goes without the streak.
- **Nothing is saved.** A round is in the air for a second or so at most; leaving the game drops it. While the game is paused it hangs still.

## How it's built

- `entities/bullets.gd` (new): one node, all rounds in plain arrays, moved once a physics tick; each looks along the short piece it flies in
  that tick with the same `world.raycast` and `mobs.raycast` as now. No node and no object for each round. The streaks are one MultiMesh:
  one thing to draw, whatever is in the air.
- `weapons.gd`: `fire()` hands its rounds over; `hitscan`, `_hits_mob`, `_hits_block` and `_give` become what happens on landing.
- `guns.json`: "speed", "air" and "set_for" for each gun; `items/guns.gd` reads them and works out the tilt once.
- **What it may cost:** the pieces a round flies add up to the one long line it looks along today, spread over up to 70 ticks. At most 64 rounds
  in the air; one more, and the oldest is finished at once. Limit: 0.1 ms a tick with the Repeater held down, 0.2 for the two ticks after a
  Scattergun shot, nothing with no round in the air. Measured before and after on Medium, with 40 creatures about.

## How it's tested

- Tests: each gun's fall and time at 20, 60 and 90 blocks against the table, at 20, 60 and 144 pictures a second; nothing between two ticks is
  jumped over (a one block wall, a creature running across); at 5 blocks the same tick as today; the abilities; water; the edge of the world;
  a round in the air when you die, travel through a portal or leave.
- The fights of WEAPONS.md before and after, Normal and Hard: at the usual distances no more than a tenth apart.
- A film: a target at 20, 60 and 120 blocks, and a zombie walking across at 60.

## For Alex to say

1. Water stops a round: yes or no? I'd say yes.
2. The long rifle's scope: three small marks under the cross, for 80, 100 and 120 blocks. I'd put them in, or nobody learns to hold over.
3. Does anything else rely on a shot landing in the same tick? I know of `test_zz_gun_gifts.gd` and the fight harness.
