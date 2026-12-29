# Bullets that drop and slow (Joe, Dec 29)

Step 6b of WEAPONS.md, by itself on `claude/joe-bullets`. Alex said yes to the plan; it's built as it stands here. What came out
otherwise than planned is at the end.

**Today** a shot is a straight line that lands in the same moment: at 90 blocks as at 3. **After this** it is a round that flies: close by you
notice nothing, far off it takes a moment, falls a little, and has less behind it. You aim ahead of what runs, and a hand higher at what is far.

## The numbers

Every round falls at 14 blocks a second squared and loses speed to the air (`-k v v`). The sights are set so that
the round crosses the line you look along at one distance ("set for"); before that it is at most 0.05 of a block above it.

| | leaves at, blocks a second | set for | 20 blocks | 40 | 60 | 90 | 120 |
|---|---|---|---|---|---|---|---|
| Sidearm | 170 | 20 | 0.00, 0.13 s | -0.25, 0.27 s | -0.81, 0.43 s | -2.4, 0.70 s | |
| Repeater | 210 | 25 | +0.02, 0.10 s | -0.12, 0.21 s | -0.45, 0.33 s | -1.4, 0.54 s | |
| Revolver | 190 | 20 | 0.00, 0.11 s | -0.19, 0.23 s | -0.61, 0.37 s | -1.8, 0.60 s | |
| Scattergun | 150 | 15 | -0.04, 0.15 s | -0.49, 0.34 s | -1.6, 0.59 s | -5.5, 1.1 s | |
| Long rifle | 250 | 40 | +0.05, 0.08 s | 0.00, 0.17 s | -0.15, 0.26 s | -0.60, 0.39 s | -1.3, 0.54 s |

(How high the round is against where you look, in blocks, and when it gets there. Real rounds are two to three times as fast; at that speed
nobody would see any of this inside the distance the game shows on Medium.)

## The rules

- **Close fights stay as they are.** A round flies its first 0.05 s in the moment of the shot: 7 to 12 blocks. What is nearer is hit at once,
  as today, and that is where nearly all fights are.
- **Damage goes by how far it flew,** in place of the old step (all of it to 40 blocks, 0.7 past them): all of it to 30 blocks, 0.7 from
  50 on, evenly between. The long rifle keeps all of its damage all the way, as now. A head still counts double.
- **How far:** 90 blocks, the rifle 120, as today. Out of the loaded world a round is gone.
- **Water stops it** after about four blocks. (Today a bullet doesn't notice water at all.) Leaves, glass and ice as today.
- **Wind** doesn't move it: at these speeds it would be a hair. Arrows keep theirs.
- **The abilities** count when the round lands, not when it leaves: Focus, the Scattergun's throw (its pellets are counted as one shot, and only up
  close, so in the same moment), and the rifle's round that goes on through one creature into the next. Quick hand is as it is.
- **Where it went** can be seen: the crumbs where it lands, as today, with dust that is the bigger the further off, and a thin short
  streak of light on its way. With particles on "minimal" there's no streak.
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

## Settled with Alex

Water stops a round. The rifle's scope has three plain short lines, for 80, 100 and 120 blocks. A blow from a round in flight is noted where the
round is and the way it flies, not where you look by then (`MobManager._note_blow`, `BossTyrant.struck_at`: `bullets.landing`). The pellets of
one shot are told by the shot's number, not by landing within 8 ms. Your shot scares what's near as it goes off, not as it lands. A creature
that's gone before the round lands counts for nothing.

## Otherwise than planned

- **The rifle's and the Repeater's rounds are slower** (320 to 250, 230 to 210) and the rifle's sights are set for 40 blocks, not 60: with the
  first numbers the scope's three lines lay within ten pixels under the cross and hid what you aim at. Now they're 9, 15 and 20 pixels below it
  at 1280 by 720.
- **A Mossling's bag** within eight blocks is no target for a gun, and wasn't: the short pieces a round flies would have hit it, so
  `MobManager.raycast` can leave bags out.
- **What it costs** (cloud, no picture, 40 creatures about, each gun fired 80 times; the worst tick of a shot, middle and 95 in 100, before and after):
  Repeater 1.4 and 2.1 ms, now 1.1 and 2.3; Scattergun 4.2 and 6.4, now 3.9 and 6.3; long rifle 1.3 and 2.0, now 1.2 and 1.5. A round in the air costs
  0.02 ms a tick, nine pellets 0.15. Nothing in the air, nothing.
- **Fights** (Hard, iron armour, 8 of each, seconds to win before and after; ten zombies, four skeletons, six spiders): Sidearm 14.4 and 13.3, 5.2 and
  4.9 (30 of these), 7.8 and 7.4; Repeater 9.1 and 9.4, 2.6 and 2.8, 3.0 and 3.0; Scattergun 11.7 and 11.4, 3.7 and 3.7, 4.6 and 4.5; Revolver 14.4 and
  14.9, 5.3 and 4.6, 6.9 and 7.2; long rifle 18.8 and 19.2, 10.9 and 10.1, 6.6 and 5.5. All won, but one of the eight with the long rifle against four
  skeletons after it (none before; the least health left was 3 of 20 in both). Not in it: bosses, Normal, and fights further off than 25 blocks.
