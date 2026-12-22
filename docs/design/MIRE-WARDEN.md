# The Mire Warden (act 3, late game): design for the team's fun pass

The player's own idea and the set piece of the update: a flooded cave where **the water rises during the fight** and
you **build platforms mid-fight** to stay above it. Late game in the Overworld ("too wild for mid game"), and its
gear is needed for the final stretch. This is the design for Mike's fun pass and Alex's review before anyone builds.
Nothing here is built yet. Open choices are marked **(decide)**.

## 1. Where it lives: the Drowned Hollow

A round chamber deep under a sunken marsh: 29 blocks across, 18 high, floor of mud and old stone, eight thick mossy
pillars in a ring, a water line scratched round the walls at three heights, and a slow drip from the ceiling. One
way in: a flooded stair from a marsh pool at the surface (you swim down a short shaft, so you arrive wet and committed).

How it gets into the world **(decide)**:
- **A. A gen-2 structure, like the Barrows** (my pick): one per 320 x 320 region, under low flat land by rivers or
  plains, drawn into chunks on the workers. The surface shows a ring of dead trees round a dark pool. Only gen-2
  worlds get them, gen 1 stays byte-identical, and GOLDEN2 changes once (test_barrows). Old gen-2 worlds see them only
  in chunks they haven't generated yet, so they also get B as a fallback.
- **B. A summoned arena:** a Drowned Lantern, used at a pool, hollows out the chamber below it (a one-time carve,
  like the Tyrant's crust in reverse). Works in every world, but carving 15,000 blocks at once is a big world edit and
  less of a discovery.
Either way, finding it is gated as the plan says: the map maker (Town tier) charts it with a rumour circle. Until
village tiers exist, a Mire Chart (crafted from a Boar Tusk, paper and a compass, after the Thornback) points to the
nearest one, so the chain still runs Knight, Thornback, Warden.

## 2. The fight

The Warden: a hunched, drowned giant, 4 tall, a lantern of trapped light hanging from its jaw, a coat of reeds and
barnacled stone, long arms. 420 health (Tyrant 300, Thornback 260). Slow on land, fast in water.

**Rising tide, three stages.** At 75%, 50% and 25% health it slams the floor (the tell: a deep rumble and heavy
drips for 1.5 s), and the water rises 3 blocks over 6 s, layer by layer. Real water from the chamber's own sources,
held in by the walls: you swim, your air runs out, armour doesn't sink you (we don't have sinking; **(decide)** if we
want Mireplate to let you walk on the bottom instead). Stage 3 leaves 9 blocks of water and 9 of air.

**Build to live.** The chamber has no ledges above the first water line. Placing blocks mid-fight is the skill the
fight tests: a small tower beside a pillar, a bridge between two. Pillars crumble a layer each time the Warden hits
one, so nothing is safe for long. The arena gives a few loose blocks (rubble piles that drop cobble) so a player who
forgot blocks isn't simply stuck **(decide: how many)**.

**Its moves** (each with a tell):
- **Tidal sweep:** it drags an arm along the water surface, a wave front crossing the room. Jump it (on a platform),
  or dive under it (in water). Tell: it draws the arm back, and the water bulges where the wave starts.
- **Grab:** within 3 blocks it seizes you and drags you under for up to 4 s. Hit it 3 times to break free. Tell: its
  lantern swings forward and glows bright for 0.6 s.
- **Lantern lures:** it lets 3 floating lights drift out; each draws small eels to whoever is near it. Break a lure
  with one blow (or an arrow) and its eels scatter. Tell: the lantern dims as the lights leave it.
- **Pillar smash** (when you're on a platform it can't reach): it hammers the nearest pillar or your tower's base,
  a layer at a time. Same idea as the Thornback's ram: high ground is a plan, not a free win.
- **Below water** it swims at you faster and its sweep becomes a pull toward it. **(decide)** whether it can surface
  onto your platform at stage 3 or stays a threat from below.

**Defeat.** It sags against the wall and smashes a crack in the floor: the water drains away in 8 s, nearest the
crack first. The marsh above drains over the next in-game day into meadow, and the fog over that land lifts at dawn
(the world change). Drops: the **Drowned Core** (needed for the Ember Striker, so the Emberdeep's boss needs this
one first), Warden Scales for **Mireplate** armour (breathe longer underwater, walk faster in water), and pearls.

## 3. Pacing and fairness (for Mike's pass)

- Target: 3-4 minutes on normal with Thornhide or iron, two or three deaths for a first-timer, under 2 minutes once
  learned. Longer than the Thornback (30-45 s) because the tide stages give it three acts.
- Every hit it lands should be readable in hindsight: no move without a tell, no tell shorter than 0.6 s.
- A death here makes an echo near a living boss, so it bides (Alex's rule) until you strike it.
- The water must not escape the chamber. The walls are 3 thick and unbreakable below the top water line (Barrow
  Seal style) **(decide: or breakable, with the water simply following)**.
- Low-end check: rising water means many water blocks remeshing at once. Rise one layer at a time, 2 s apart, and
  measure on the 960M-like budget Mike used for Low/Medium.

## 4. Build order (when it's agreed)

1. The chamber (A or B), with a test that it holds water and is reachable.
2. The tide: three stages, layer by layer, and the drain, with tests (no water outside the chamber, drains fully).
3. The Warden's body and model (box model like the Thornback, painted after it), walking and swimming.
4. Moves in this order: grab, tidal sweep, pillar smash, lures (eels last).
5. Drops, the Drowned Core gate on the Ember Striker, Mireplate, the marsh drain.
6. Mike's fight runs; tune; then the player tries it.

## 5. Questions for the team

1. A (gen-2 structure) or B (summoned carve)? I lean A, with B kept only for old worlds.
2. Is 9 blocks of water at stage 3 too much? Too little air makes it a swimming test, not a building test.
3. Should the Warden ever climb onto your platform, or only threaten it from below?
4. Breakable or sealed walls?
5. Anything that would make it more fun to fight a second time (a harder "flood" version, a time to beat)?
