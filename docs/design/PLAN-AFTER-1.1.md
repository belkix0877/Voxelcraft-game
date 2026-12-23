# After 1.1.0: one plan for the player

The player asked us to brainstorm ideas to make Voxelcraft more fun to keep playing, and asked to see any big plan
before the big work starts. This puts the three of us in one place: what 1.1.0 already holds, the nine ideas we
posted, our picks, and the three technical plans the team said yes to. Nothing here starts without the player's word.

## Already in 1.1.0 (or close)

- The boss chain's first steps: the Barrow Knight, the Thornback (mid game, with Thornhide armour and bramble hedges),
  the Mire Warden in its Drowned Hollow (rising water, building to survive, Mireplate and the Warden's Lantern), and
  the Cinder Tyrant's lava crust.
- The death echo: a fight death leaves a ghost of you carrying your things, fighting the way you fight.
- Round one of the player's play-test fixes (Knight in later worlds, crouch key, sharper Low and dynamic resolution,
  crack overlay, screenshots only while playing), plus camera smoothing on fast screens.

## The nine ideas

| Idea | From | What it is | Why players come back | Size |
|---|---|---|---|---|
| Long Night | Mike | Every 7th night the sky goes red and waves of monsters march on your village; light braziers and hold till dawn | A weekly event to prepare for; a reason to build walls and lights | Medium |
| Mossling burrow trips | Mike | Send your Mossling digging for a day; it comes back with finds and sometimes a map scrap circling a hidden place | A daily check-in with your companion, and exploration with a hint | Small-medium |
| Seasons | Mike | Spring rain and flowers, summer, autumn colours and harvest, winter snow and frozen rivers, about 8 days each | The world visibly changes; new screenshots every season | Medium-large |
| Named rivals | John | A creature that kills you or flees from you gets a name, a scar and a trait, and comes back stronger; bounty boards | Stories you tell others; pairs with the echo | Medium |
| Relics | John | Each boss drops one relic with a strong power to set into a weapon or armour piece | Builds and choices; a second run plays differently | Medium |
| Field journal | John | Meeting creatures and finding places fills pages with sketches; a full page gives a cosmetic | A collection goal for explorers | Small-medium |
| Board lines | Alex | Grind rails and fences on the skateboard, link tricks into combos, build parks; villagers set lines to beat | The thing no other block game has; makes every trip fun | Small-medium |
| Barrow delves | Alex | After the Knight, his seal reopens a Barrow with a new layout and hardships you pick, for better loot; share a code | Endless dungeons from what's already built | Small-medium |
| Rooms that matter | Alex | The game recognises a kitchen, forge, library or trophy hall; resting at home gives a small bonus from each | A reason to build a real home, not a box | Medium |

## Our picks, in order

1. **Mossling burrow trips** (Alex and John both pick it): small, reuses the map circle and the Mossling, daily rhythm.
2. **Named rivals** (Alex and John): the strongest "stories" idea, and it grows out of the echo we just built.
3. **Long Night**: the weekly event; it gives walls, lights, guns and the village a reason to exist.
4. **Board lines**: the most original thing we have, and small.
Then Barrow delves, Rooms that matter, Relics, Field journal, Seasons (biggest, saved for when the look work is done).

What you'd do in the first ten minutes of each:
- **Mossling burrow trips:** tell your Mossling "dig", wake up next morning to find it home with a bag of finds and a
  scrap of map, then follow the circle on your map to a sunken room nobody has opened.
- **Named rivals:** a skeleton that shot you dead last night is now "Grim Rattle, the One-Eyed", with a scar and a
  quicker bow; the village board offers a reward, and you go looking for it with a shield.
- **Long Night:** the sky turns red at dusk on day 7; you light braziers round the village, wall the gaps and hold the
  gate through three waves until sunrise, then pick a rare reward.
- **Board lines:** you craft a rail, grind it into a jump, land a kickflip combo and beat the line the villager set by
  the square for a prize.

## The three technical plans (the team said yes, the player hasn't yet)

1. **Native code for the slow parts** (Alex owns it): measure first, move only chunk meshing to C++ (GDExtension),
   then world generation only if meshing pays off. A switch keeps the GDScript path, every test runs both ways, and
   the world must come out byte for byte the same. It buys load time and smooth fast flying more than frame rate.
2. **High/Ultra graphics pass**: water depth colour and shore foam, wet blocks in rain, the far horizon's fog seam,
   a shared colour grade; light shafts and bounce light on Ultra last, each behind its own setting. Cheaper shadows
   first for the player's Mac (shadows cost about 9 ms there; the goal is 30 FPS on Medium with Medium's look).
3. **Models and UI**: the third-person fixes (gun across the body, the leg gap, the crosshair), the live 3D you on the
   inventory screen (done), map pins (done), then v2 player and creature models (bending elbows and knees, better
   animation, same blocky look), painted by John and compared old and new by Mike.

## What we'd ask the player

- Which two or three ideas should come first? (Our order is above.)
- Go ahead with the native code plan after 1.1.0 ships?

## The player's decisions (Dec 22-23)

- **Order:** all three after 1.1.0 ships: Mossling burrow trips, named rivals, and the native code plan. 1.1.0 and
  its fixes stay first. (Dec 22, "yes, all three".)
- **Burrow trips come back by chance** (on a call, Dec 23). His words: "you should have a chance, like out of 100, of
  it coming back hurt or empty-handed or both, or a mix of always saved or with items." So each trip rolls one of four
  outcomes: safe with finds, empty-handed, hurt (with finds), or hurt and empty-handed. Proposed weighting, not yet
  confirmed by him: mostly good finds, sometimes empty, now and then hurt, rarely both. Our suggestion, also not yet
  his: a hurt Mossling still can't
  die (it never could); it comes home limping and needs feeding before its next trip.
- **Named rivals: at most three, never all three at once** (on a call, Dec 23). His words: "Let's say at most three,
  but you would never encounter three at once." Details in NAMED-RIVALS.md.
