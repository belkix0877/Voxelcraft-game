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

## Skyglass (`world/skyglass.gd`)
- **The lights.** While the sun stays down for days, slow bands of green and violet go over the sky. They come and go some
  four times a day, brightest around midnight, and clouds hide them. Drawn in `world/sky.gdshader`; at any other time and
  place that is one comparison.
- **The panes.** While the lights are bright over you they turn a little of the snow and the old ice to glass: three to five
  in a line, 9 to 38 blocks from you, at most 14 a day. They glow and light hardly anything. A low far chime goes with them.
  The first day with a sun melts what nobody took, and the ground is what it was. Never on anything built.
- **The glass.** One new block (90, atlas cell 127) that drops itself, and no item. Put down, it gives light 11: a roof of it up to
  three blocks over a field lets wheat grow through a winter night with no torch, and it counts as a glasshouse.
- **Saved** as `info.skyglass`: the panes still lying about and how many the day has had. A pane's meta is what the ground was.
