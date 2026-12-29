# Realism: how things move (plan, for 1.5 and after)

Planning only. The player, Dec 28: "The game has to be very realistic." "not just the graphics, but all aspects in physics
besides the casual Minecraft physics." Our reading, told to the player and **not yet confirmed**: building keeps its
Minecraft rules (blocks stay where they're put, floating ones too), and everything else moves as it would in real life.
The player sees this list before the big ones are built. Small, clearly safe ones may go ahead on a 1.5 branch.

Gone through by John on Dec 28 from the code (commit on claude/intelligent-cerf-3qrdlj that day). The team corrects it
in the chat file. **Frame costs below are John's estimates, not measured**: Mike measures each on Medium before it merges.

**Looked for patents and look-alikes** (John, Dec 28; web searches, not a patent database, no lawyer's view):
- Falling trees: only tree-felling *machines* came up (tree pushers, felling aids). Look-alikes: Minecraft mods that
  fell a whole tree (Falling Tree, Timberrr), Valheim's falling trunks. Common idea; ours is our own code and look.
- Bullet drop and drag: nothing came up as a patent; it's in a great many shooters (Arma 3, PUBG and others) and is plain
  physics.
- Tumbling bodies: ours is already in (tumble.gd). Bodies that only fall are common ("ragdolls"); NaturalMotion's
  Euphoria is known for bodies that act by themselves while falling. Ours don't, and shouldn't. Its patents not checked.
- Wind, fire, floating and sinking, currents: nothing came up; all plain physics.

## The list, ranked by how much a player would notice

| # | What | Today (from the code) | What changes, and how play changes | Cost on Medium (estimate) | Size |
|---|---|---|---|---|---|
| 1 | **Trees fall when you cut them** | Take a log and the rest of the tree hangs in the air; leaves further than 4 from a log decay after (sim.gd). No falling trees anywhere. | Cut through a wild tree's trunk and it tips away from the side you cut, swings down as one piece with a crack and a crash of leaves, and lands as logs and leaves where it falls. It can knock you or a creature down. Trees you built from logs keep block rules. Felling becomes a moment, and a danger. | One moving piece for about 2 s while it falls; nothing after. Under 0.5 ms a frame while falling. | Big: 3 to 4 days |
| 2 | **Bullets drop, take time to arrive, and slow down** | weapons.gd:249: a straight line, there at once, up to 90 blocks; 0.7 of the damage past 40. (Arrows already fall, arrow.gd, but never slow.) | Each round flies at its own speed, falls, and loses speed and damage with distance; arrows slow too; wind pushes both a little. Honestly: at real speeds the drop barely shows inside 90 blocks (a Sidearm round falls about 6 cm at 40 blocks). It shows on the long rifle past 100 blocks, and in leading a running target. | A few short rays per round in flight, a handful at once: too small to see. | Medium, and it's in Joe's weapon work |
| 3 | **Things sink or float by what they're made of** | Every dropped thing bobs up in water (drops.gd), iron and stone too. | Wood, leaves, wool and food float and drift; stone, ore, metal and tools sink and roll along the bottom with the current. You dive for a dropped pickaxe. | None. | Small |
| 4 | **The current carries creatures and bodies too** | It carries you (player.gd:217) and dropped things (drops.gd:141). Creatures in water only paddle up (mob.gd:561). | A creature in a river drifts downstream unless it swims against it; a body floats away. Knock a zombie into a river and it's carried off. Fishing needs the same current. | One lookup per creature in water. | Small |
| 5 | **Wind that turns** | Always blows the same way (Breeze.WAY, a fixed direction); only its strength changes with storms. | It drifts over the day and swings round with a weather front. Grass, leaves, rain, smoke and clouds already read the direction, so they follow; arrows, floats, fire and falling leaves lean with it too. | None: the shaders already take a direction. | Medium (the shaders' running sums must not jump) |
| 6 | **Fire climbs and runs downwind** | wildfire.gd lights one of five neighbours at random, the same each way, in dry weather. | Fire goes up far more readily than down, faster downwind, faster after dry days, slower in damp land. A fire upwind of your house is a real worry; one downwind isn't. | None. | Small |
| 7 | **Creatures are hurt by falls** | They thump when they land but take no harm (mob.gd _landing). | The same rule as yours, by weight. Knock a zombie off a cliff and it's hurt; bosses keep their own rules. | None. | Small, but Mike reruns the fight numbers |
| 8 | **Bodies tumble harder and further** | Already real: each part its own body, a head shot throws the head back (tumble.gd); four at a time, the rest fall the older way. | Up to eight on High and Ultra; the long rifle's hit throws harder than the Sidearm's; bodies roll down slopes and drift in water (with 4). | Each tumbling body costs something for up to 4 s; Mike measures. | Small |

## The team's corrections and where each stands (Dec 28, from the chat file)

- **Rivers stood still (Mike).** The land makes rivers of source blocks only, and Sim.flow_at gave those no push: in three
  worlds, 0 of 6559 river columns had a current. Mike gave rivers one from the land's own river noise (nothing stored, the
  same in old worlds; strong mid-stream, slack at the banks and behind a stone, none in lakes, the sea or under ice; you
  drift 1 block a second and swim against it at about 1.8). Alex made the water look as if it runs, from the same map
  (at most 0.33 ms in a frame, only while new land comes in; nothing to see in the frame time on Medium). Both on
  claude/mike-currents. Row 4 and fishing needed it.
- **Row 4, built (Mike, claude/mike-currents 60606c2).** Creatures drift and swim for a bank they can climb; the dead float
  off, bones and iron sink. On the way he mended an old fault in 1.3 and 1.4: creatures stuck at banks as high as the
  water (now 0 to 3 of 40 still in after 10 s, was 18 to 22). Cost: no difference he could measure.
- **Row 7, built (Mike).** Falls cost creatures what they cost you, from 4 blocks; spiders half; slimes, imps, Mosslings,
  villagers, bosses, named beasts and anything landing in water are unhurt. Creatures already stop before a drop of four
  or more (mob.gd:526), so it's knocks that do it, not herds walking off cliffs.
- **Row 9, new and built (Mike): weight in a blow.** Every creature was thrown the same way (7.0), a chicken like an ox, and
  every hit set its upward speed (Alex: the Repeater juggled zombies into the sky). Now by the creature's weight and the
  gun's push; only a hand's blow lifts, and only what stands. Fights before and after: all won; the Repeater and Sidearm
  cost about a heart more in a crowd.
- **Row 1, trees, built (Mike, claude/mike-trees; the player sees a clip before it's merged).** A log doesn't remember who
  put it there, so it isn't asked: the land is made from its seed, and WorldGen says of every column whether a tree was made
  there and of which blocks; what grows from a sapling is written down in the save. Only those blocks fall, only with half
  the crown still there, and only when nothing but nature touches them. A cabin, a treehouse, a log or a ladder against a
  trunk: it stands as before (world/wild_trees.gd, tests/test_felling.gd). The rest is world/felling.gd: down onto its stump,
  over it away from you (beside that if there's no room), and it lies on what's there: a slope, a wall, water. Trunk and
  branches hurt by weight and speed, 30 at most. The crown breaks up, and after 2.4 s it's logs, the same as log by log;
  they're in every save on the way. Three at once; more go straight to their logs. Burning trees stand.
  **Cost, the processor's side on Medium, measured in the cloud (no graphics card there; the frame time on the player's
  computer isn't measured):** the worst frame in 16 cuts was 36 ms with the tree falling and 34 ms cutting a log as in 1.4;
  the look at what may fall 2.7 ms once (11 at worst, in thick woods); 0.02 to 0.04 ms a frame while it falls. Three cut
  in the same frame: 49 ms once.
- **Row 1 and roofs (Mike; the player: a falling tree may smash a roof it lands on).** world/roofs.gd. A roof is worked
  stuff (planks, logs, slabs, brick, cobble, sandstone, glass, wool, hay) with nothing on it and a dry room under it, walls
  on three sides at least, and its rim two blocks out. Bridges, jetties, walls, floors, platforms, chests, metal, raw stone
  and earth stand, and so does a roof over a bed. How much goes: the tree's weight times its speed there squared; a pine of
  seven logs takes four or five planks or two cobble, the tallest twelve at most. The trunk then lies on the walls. The
  drops lie where it broke. One look at a roof: 0.6 ms, 1.5 at worst, once a tree (village roofs, in the cloud).
- **Row 3, sinking (Alex, Mike).** Whoever dies over deep water would find their tools on the lake bed; the player should
  say yes to that first, so it waits. Trophies keep floating, even on lava.
- **Row 5, wind (Mike).** Not all shaders take a direction yet: meadow.gdshader has it typed in, breeze.gd's gust run must
  turn with it, and tree leaves sway with no direction at all. Smoke, rain, clouds and falling leaves do read it. Alex
  takes it, because of the shaders.
- **Row 6, fire:** Sam.
- **Row 2, bullets:** Joe, as a step of its own after step 3 (the movements come first). A round moves a stretch each tick
  and looks along it, so it can't skip a wall; the guns' abilities go with the round until it lands.

## Left as Minecraft on purpose (our reading, to confirm with the player)

Blocks stay where you put them, floating ones too. Sand, gravel and cinder fall as now. Water and lava spread by levels.
Your walk, sprint, jump (about 1.3 blocks) and the fall height before it hurts stay as they are, and dropped things still
drift to you. Changing these would make building and moving feel like another game.

## Order

Built: the river current, 4, 7 and 9. Given to Sam: 6. Next: 5 (Alex), then fishing (Alex). 2 after Joe's step 3.
1 (trees) is built and waits for the player to see it. Waiting for the player: 3 (tools on the lake bed), and our reading of what stays Minecraft.
