# The far north: what is only there

Two small things for whoever walks to a pole (Sam's proposals of 25 Dec, Alex's yes of 26 Dec). Only in worlds with poles
(generation 4). Nothing here is explained anywhere in the game: no tip, no quest, no words on a stone.

## The pole's ring (`world/pole_rings.gd`)
- A tall stone with twelve round it, eight blocks out, on level ground. One in each 400 blocks along the pole, so you come by one.
- **It's a clock that only runs in summer.** In midsummer the sun goes round the sky and never sets, and the tall stone's shadow goes
  round the twelve: one each two hours, midnight's being the tallest. In winter there is no sun, and it's a ring of stones.
- The stones stand where the game's own sun throws the shadow (`Seasons.on_sky`), and a test holds the two together. At the
  south pole the ring is the other way round.
- Plain blocks, laid with the land. The site keeps clear of villages, ruins, barrows and hollows, and trees keep clear of it.

## Skyglass (next)
- **The lights.** While the sun stays down for days, slow bands of green and violet go over the sky. Drawn in the sky's own
  shader; at any other time that is one comparison.
- **The panes.** Where the lights stand over you they leave thin panes on open snow and ice, only near the player, a few at a
  time. They glow. The first sunrise melts what nobody took.
- **The glass.** One new block. By night it gives back the light it had by day: a roof of it lets a field grow through a
  winter night with no torch (`world/farming.gd`, `Sim.grow`). A pane is the block itself: no second item.
