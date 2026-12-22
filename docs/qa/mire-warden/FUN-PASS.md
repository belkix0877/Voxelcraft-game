# Mire Warden: fun pass on the design (220fac4)

The setting, the drowned giant and the marsh turning to meadow are great. One thing breaks the core idea, and it's cheap to
fix now. "Measured" means I tried it with the real player in a 29-wide test room (`tide.gd`); the rest is my opinion.

## 1. The big one: rising water is a lift, not a threat

Measured: one layer every 2 s, 9 layers.

| You | Result |
|---|---|
| hold jump the whole time | float up all 9 blocks, health 20 of 20, air never below 9.8 of 10 |
| do nothing at all | stand on the floor, run out of air, down to 10 of 20 health by the end |

The tide rises 0.5 blocks a second, you swim up at 3.4, and an empty breath refills in 2.5 s. So nobody needs to build.
The water needs to be the Warden's, so that being in it is the danger:

**New move, the Lantern Pulse.** It dips its lantern and light races through all the water in the chamber. Anyone touching
water takes 5 damage and loses 3 air; anyone standing dry is safe. Tell: for 1.2 s the whole pool brightens from the lantern
outwards. Every 9 s or so from the first tide on, more often each stage. You see it coming, you know what would have saved
you, and what saves you is a platform.

## 2. Give building a reward as well as a reason

A safe platform mustn't become a place to wait, so make it the bait. When you're dry and it's below you, it **lunges**: an
arm and the lantern come over the edge (0.8 s tell), breaking the blocks where they land. Sidestep it and it hangs there
for 3 s with the lantern in reach, taking double damage. The loop is then: build, bait, dodge, punish, lose part of your
platform, rebuild before the next pulse. That also answers question 3: it never climbs up, only its arm and lantern do.

## 3. The moves as written

- **Grab:** 4 s under costs 4 of 10 air and no health (measured), so it's scary once and then harmless. Drain air at twice
  the speed while held: 8 of 10 from a full breath, a real problem if you were already short.
- **Tidal sweep, pillar smash:** good. Pillar smash should also hit player towers from the first tide on.
- **Lures and eels:** good, and the right thing to build last. Never start a lure during a pulse's tell.
- Only one big tell at a time. Pulse, lunge, grab and sweep share one timer.

## 4. The five questions

1. **Structure or carve:** A, the structure. Finding a ring of dead trees round a black pool is half the fun.
2. **Is 9 deep too much?** No. From the floor you're back at the surface in 2.0 s (measured), and 9 of air is room to build.
3. **Can it climb up?** No, see the lunge.
4. **Walls:** sealed. Digging out or draining the room would skip the fight. Your own blocks always break.
5. **Second time:** a Flood version that starts at the second tide with faster pulses, and your best time in the Journal.

## 5. Practical points

- **The way in will leak.** Our water flows down, so a flooded shaft opening into a dry chamber pours into it. Make it a
  U-bend: swim down, along and up into a small pool at the chamber's edge.
- **How deep:** you sink 9 blocks in 3.1 s (measured) and hold 10 s of air. Keep the whole swim under about 6 s.
- **Rubble:** about 32 cobble at the start and 8 more after each tide. That's enough for a small platform each stage.
- **When you die:** the tide drains and the Warden heals. Put the echo at the entry pool, outside the arena, as with the Knight.
- **Cost of a tide layer:** 665 blocks set in one frame took 28 to 84 ms here (a cloud CPU, no drawing), a visible hitch.
  Spread each layer over many frames, from the walls inwards. It'll look better too.
- **Not tested:** draining, leaks round player-built blocks, and drawing cost on a real graphics card.
