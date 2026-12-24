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

The stages we follow, with what each covers and how we know it's done, are in ROADMAP-AFTER-1.1.md.

- **The whole road after 1.1.0, in his order** (on a call, Dec 23). No deadline: "I don't expect this to be done on
  in like a couple of days. I expect it to take as long as you would need to feel like it's done right."
  1. The quality pass (art, animation, sound), then the new things: burrow trips and named rivals.
  2. Research and add further optimisation: "how to make the game slightly better or load better or utilize maybe a
     different CPU threads or chunk loading or anything like Minecraft does on the actual rendering of the world".
     This is the native code plan and the Sodium lessons below, plus spreading more work across CPU threads.
  3. Polish "so nothing looks wrong or not finished".
  4. Go over this plan to make sure everything is done right.
  5. A benchmark by one of us on the Mac or another computer.
  6. Then his play test.
- **The quality pass comes first** (on a call, Dec 23, and this overrides the order below it). His words: "I think you
  just spend either an entire day of the entire team working and contributing together on the big quality pass
  because I want it to be spot on and not rushed or barely worked on." So right after 1.1.0 ships, all three of us
  work on the art, animation and sound pass together, for at least a full day, and it's done when it looks right, not
  when the day ends. Then Mossling burrow trips, named rivals and the native code work.
  If we hit the daily or five-hour limit partway, we stop cleanly (the usual 85% warning and 95% stop), wait for the
  reset, and carry on until it's spot on. His words: "even if you run out for the day or the 5 hour, wait until it's
  up, then continue until it is spot on."
- **Medium and Low get the new feel too** (same call). His words: "even though a lot of this is going to look best on
  high and ultra, you want to have some good lookingness on the medium and potentially low. So even end hardware can
  experience somewhat of the new feel or quality of the game. While still at least trying to sustain the same FPS or
  if you can more." So the better models, skins, animations and sounds are on every setting; Medium and Low get
  lighter versions of the new effects (sway, wet look, warmer light) where they cost little, and every setting keeps
  at least today's frame rate, measured before and after.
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
- **The native code plan covers loading and anything worthwhile, informed by Sodium** (on a call, Dec 23). His words:
  "Anything worthwhile or necessary to probably optimize anything about the world loading ... there is a Minecraft mod
  ... called Sodium ... look into that and see how they do it. And if it's necessary, then you can implement it."
  Lessons below. He also asked before not to keep chasing frame rate over fun and looks, so this stays on loading,
  streaming and clear wins.
- **More animation of creatures and of you interacting with the world** (on a call, Dec 23). His words: "I also like
  more animations of mobs or villagers or monsters or just the character interacting with the world." Plan below.

## What Sodium does, and what it means for Voxelcraft

Sodium is the best-known Minecraft speed mod. Its main ideas, and where we stand:

| Sodium's idea | Voxelcraft today | Worth it after 1.1.0? |
|---|---|---|
| Build chunk meshes on background threads, never on the frame | Done: generation and meshing run on worker threads, and finished jobs are applied within a time budget | Already ours. Native (C++) meshing makes each job cheaper: that is the native code plan |
| Merge faces and never draw faces between solid blocks | Done: greedy meshing, hidden faces never generated | Already ours |
| Pack chunk vertices tightly (small numbers, less memory to upload) | Full-size floats per vertex | **Yes, measure first.** Godot can store positions, normals and UVs in 16 bits. Checked (Alex): Godot's own 16-bit option doesn't fit. Our tile-coded UVs run to about 4,000, so its steps would be about a tenth of a block, and it scales positions per chunk, which can open hairline gaps. It needs our own packing, so more work than it looks. Less to upload means chunks appear sooner, and less memory on the Mac |
| Load the chunks you're looking at first | Nearest first, all round | **Yes, small and clear.** Order the queue by distance and by whether the chunk is in front of the camera, so the view fills before what's behind you |
| Skip chunks you can't see (caves under you, behind hills) | Godot culls whole 16 x 128 columns outside the view; nothing hidden behind terrain is skipped | **Maybe later.** Sodium splits chunks into 16-high sections and walks which ones the camera can see. That means splitting our columns into sections, which adds draw calls (costly on OpenGL), so only if a measurement shows the hidden caves cost real time |
| One draw for many chunks (multi-draw) | Done in our own way: far chunks are merged into regions | Already ours, as far as Godot allows (it has no multi-draw for scripts) |
| Sort see-through faces (water, glass) back to front | Water and glass drawn as they come | Small, only if see-through layers show glitches |
| Skip faces turned away from you, per direction | The GPU drops them after the vertex step | No: it would split every chunk into six draws |

So the native code plan becomes, in order, each step measured before and after and kept only if it pays:
1. Load what's in front of you first.
2. Native (C++) chunk meshing, with the GDScript path kept and byte-identical worlds (Alex owns it).
3. Compact vertices.
4. Native world generation, only if meshing paid off.
5. Section culling for caves, only if a measurement says so.

## More animation: creatures and you, doing things in the world

Builds on the v2 player (bending elbows and knees) and the joints every model can now use. Each item is small on its
own; Mike checks each in pictures.

- **You:** a proper swing per tool (pickaxe chips, axe chops, shovel scoops, hoe tills), a reach-and-place for blocks,
  climbing ladders hand over hand, eating and drinking, a flinch when hit and a stagger on a big hit, crouch, glide and
  skate poses with bent knees, a look round when idle.
- **Villagers:** farmers hoe and harvest, smiths hammer at the anvil, villagers turn to talk to each other and to you,
  wave when you trade, sit at night, run from monsters with their arms up.
- **Animals:** cows and sheep graze with jaws moving, pigs root, dogs and the Mossling sniff and dig, all shake off water.
- **Monsters:** zombies shuffle and reach, skeletons nock arrows, spiders crouch before a leap, slimes gather before a
  jump, all sniff the air when they lose you and stagger when hit hard.
- **Bosses:** each gets a roar or tell you can read, a hit reaction, and a death you remember.

Order: you first (it's the most seen), then villagers and monsters, then animals and bosses.

## Alive, not bland: art first, then animation, then sound (the player's call, Dec 23)

His words: "You gotta make the game feel alive and you're immersed into it. Than rather a pretty bland voxel game."
And: "animations only go great if the actual textures and detail of the game and characters and mobs are spot on
also ... you can't just have ... very simply made mobs or characters that look like they've done in like 5 minutes
... Along with the sounds, because good, crisp, and nice sounds that go with the animations would deliver that final
point."

So the animation pass above becomes one quality pass, done creature by creature in this order:
1. **Art:** each creature and the player get a careful look at shape and skin: more boxes where the silhouette needs
   them (snouts, ears, tails, claws, hair, clothes), hand-tuned painters with real shading, wear and detail, and the
   same care for the most-seen blocks. Our own art only, never copied from any other game; Mike compares old and new.
2. **Animation:** then the moves listed above, on the new joints.
3. **Sound:** then sounds matched to each move: footsteps per block type, each tool's hit and break, every creature's
   own calls, hurt and death sounds, villagers' murmurs, water and weather. Original or CC0/CC-BY, credited in
   docs/SOUND_CREDITS.md.

Start with the player and the creatures you meet most (zombie, skeleton, spider, villagers, cow, sheep, pig), then
the rest, then the bosses. One creature fully finished (art, moves, sound) before the next, so each one shows the
standard.

## The High and Ultra look: touchstones (the player's call, Dec 23)

His words: "if you just look at like really realistic Minecraft of shaders, you can really see how each and every
small detail of the game really contributes big time to the overall feel and gameplay."

We take the effects those shader packs are loved for as touchstones for the High/Ultra graphics pass (technical plan
2 above), written as our own shaders, each behind its own setting and measured on the player's Mac:
- soft shadows that sharpen near what casts them, and sunlight coming through leaves in shafts;
- water that reflects the sky and shore, darkens with depth and foams at the edge;
- surfaces that turn wet and glossy in rain and dry off after, with puddles in hollows;
- grass, leaves and flowers that sway with the wind, harder in a storm;
- warm light from torches and lamps that spills and flickers, and a shared colour grade with a little bloom.
Medium keeps its look at about 30 FPS on his 2019 Mac: these sit on High and Ultra, never at Medium's expense.
