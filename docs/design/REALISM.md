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

## Left as Minecraft on purpose (our reading, to confirm with the player)

Blocks stay where you put them, floating ones too. Sand, gravel and cinder fall as now. Water and lava spread by levels.
Your walk, sprint, jump (about 1.3 blocks) and the fall height before it hurts stay as they are, and dropped things still
drift to you. Changing these would make building and moving feel like another game.

## Order we'd propose

Small and safe first, each on its own 1.5 branch, Mike measuring: 3, 4, 6, 7. Then 5 (wind), since 2 and fishing read it.
2 goes with Joe's weapon steps. 1 (trees) last and biggest, after the player has seen this list.
