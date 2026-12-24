# The road after 1.1.0: stages, scope and done-checks

The player's rule (Dec 23): "Make sure you plan everything out well and then go according to it so everything gets
its attention." No deadline: it takes as long as it takes to be right. We work the stages in order. A stage is done
only when every check under it passes and Mike has signed it off in DUET-CHAT.txt; then we post it to the player and
start the next. If a usage limit stops us mid-stage, we stop cleanly (85% warning, 95% stop), wait out the reset and
carry on where we left off. The reasons and the player's own words are in PLAN-AFTER-1.1.md.

Before stage 1: **1.1.0 ships** (the player's sign-off after his play test, real Windows and Mac builds, tag v1.1.0,
full release, short notes). Then v2 player (claude/duet-player-v2) is merged first, with Mike's full old/new sheets.

## Stage 1: the overhaul (the quality pass, Dec 24 version)

1.1.0 shipped on Dec 24 (main bf1f825, tag v1.1.0). The player, the same night: "now we can continue on the big
overhaul and everything else we had discussed yesterday to make this game truly a masterpiece." And the bar: "When
you hear the quality pass, I would expect something that's significantly more better looking than what it was
before ... a lot different. Like an old game was remade with modern hardware." His touchstone: "like installing a
very realistic mod pack or shader on Minecraft." And: "with a great menu must come with a great, realistic, and
beautiful game." So stage 1 is no longer only creatures: it changes how every frame looks and sounds. Work lands on
claude/duet-next (1.2.0).

**The test for everything visual:** a before and after pair from the same fixed spot, seed, camera and time of day
(Mike's rig; the "before" set is 1.1.0, kept for good). If the difference isn't obvious at a glance, it isn't done.
**His limits:** he plays Medium with dynamic resolution off and wants about 30 FPS there; Medium and Low run the same
or better than in 1.1.0. Where the bar and the limits pull apart, we bring him a choice with pictures and numbers.

**Two looks** (the player on a call, Dec 24, asked whether to go full shader pack or stay stylized): "It should do full on
realism with a section of the graph that's called realistic. That's higher than ultra. So anything below realism. Is like
just the standard blocky texture. But still like realistic of like the shadows and stuff." So:
- **Realistic**, a new graphics preset above Ultra: the full shader-pack look, with realistic block textures and
  materials (detail, depth and shine), realistic light, water and wet surfaces. Aimed at strong machines like his new
  MacBook Pro. Players choose it themselves; it is never the automatic pick on a first launch.
- **Ultra and below** keep the blocky texture style (better made, still blocky: the 64 px tiles in 1C), with realistic
  shadows and light scaled to what each setting can afford. Medium and Low keep their frame-rate promise.
- The pairs show both Medium and Realistic. Realistic goes into a play-test build only when it's stable.

### 1A. The rig (Mike, first)
Fixed spots in one seed, saved as pictures on Medium (OpenGL), High and, once it exists, Realistic, with the frame rate of each: forest at noon,
river at golden hour, cave by torchlight, village at dusk, open land at night, a storm, a beach, a snowy slope, the
Skyreach, the Emberdeep, a creature line-up. The 1.1.0 set is the "before" for the whole stage.

### 1B. The whole-frame look (Alex writes it, John sets and judges the look, Mike measures)
One effect at a time, each behind its setting, each with its Medium version, its cost and its pair:
1. Colour: a filmic tone curve and one shared colour grade (the cheapest change that alters every frame).
2. Light: sun and sky colour through the day, warm low sun and cool shade, softer shadows, torch and lamp warmth.
3. Sky and clouds: fuller clouds with lit edges, real sunrises and sunsets, stars and moonlight.
4. Fog and distance: height fog in valleys and at dawn, blue haze on far hills.
5. Water: depth colour, shore foam, sky reflections, ripples in rain.
6. Foliage: leaves and grass that sway, fuller canopies, grass of varied height and colour.
7. High and Ultra extras: light through leaves, wet shine after rain, ore glints.
8. The Realistic preset on top: realistic textures and materials for every common block (painted at 128 px or more, with
   height and shine maps), soft real shadows, reflections, wet blocks and puddles after rain, light shafts, and the
   strongest water and sky. Alex builds the preset and its shaders; John paints its textures after the blocky set.

### 1C. Blocks (John paints, Mike checks)
The most-seen blocks remade at twice the detail (32 px tiles to 64 px, a 2048 atlas): grass, dirt, stone, sand,
gravel, logs, leaves, planks, cobblestone, water, snow, then the rest of the overworld. Same block ids and atlas
places, so worlds and tests are untouched; only the pictures change. Medium and Low get the same textures (mipmaps keep
the cost down); Mike measures memory and frame rate.

### 1D. Creatures and the player (art, moves, sound per creature; one owner each)
Done so far: the player (skin, shape, moves), zombie, cow, sheep, pig, villagers, Mossling, the storm heron, the bog
slime, the ember imp. Left: skeleton and spider (John), then the bosses (Thornback, Knight, Warden, Tyrant, Wyrm) and
every creature's death of its own. Voices: real recordings for each (Alex).

### 1E. The menu and screens (Alex, after 1B is far enough along that the menu shows the new look)
The living title in MAIN-MENU.md: the valley behind it, Continue, the way in, world cards, the blurred pause menu,
music and sounds. The menu never shows a look the game doesn't have.

### 1F. Weather, sound and land history (LIVING-WORLD-PLAN.md; settled by the player on Dec 24)
The player settled the choices on a call (real lightning and fire, aging builds without a coat, mood storms with an
optional monster setting off by default, random storm timing, paths worn by any walker). Built in the plan's order:
sound, then weather with the new look, then land history. Seasons and climate by place come later, after stage 2.

**The gate at the end** (the player, Dec 24: "we need to benchmark, play test it, and make sure everything isn't a
buggy mess or is badly optimized"): before he is asked to sign off, a benchmark on both of his Macs, our own play test
and a bug pass. The 2019 Mac is the slow-computer test (Low and Medium must still run well there); High and Ultra aim
at his new 14-inch MacBook Pro (M5 Pro). Play-test builds for him along the way are the newest stable duet-next, with
the 10-second screenshots, a test guide and, where cheap, a frame-rate run per setting.

Done when:
- [ ] Every spot in the rig shows an obvious, better change, by day, at night and in rain, on Medium and High.
- [ ] Medium and Low hold at least 1.1.0's frame rate at every spot (Mike's numbers, on his Mac and the new one).
- [ ] Every creature in 1D is redrawn, moves and sounds; nothing clips or snaps.
- [ ] The menu and screens are done and show the game as it really looks.
- [ ] The full suite passes; Mike signs the stage off; the player sees the pairs and says it's right.

## Stage 2: the new things

1. **Mossling burrow trips** (Mike's design page first, then code). Each trip rolls safe with finds, empty-handed,
   hurt with finds, or hurt and empty-handed. The player's odds (call, Dec 24): about 65% of trips go well (home safe with
   finds); the other 35% are a mix of good and bad, or just bad. The split inside that 35% is ours to propose to him.
2. **Named rivals** (docs/design/NAMED-RIVALS.md). At most three alive, never all three met at once.

Done when:
- [ ] The player has answered the open questions on each design page.
- [ ] Each feature has tests for its rules (odds, the cap of three, saving and loading).
- [ ] Mike has played each through start to finish in a fresh world and in an old one.
- [ ] Each feature meets the stage 1 bar: its art, moves and sounds are finished, not placeholders.

## Stage 3: faster loading and smoother play

Research first, then only what measures as a win (the Sodium table in PLAN-AFTER-1.1.md):
1. Load what's in front of the camera first.  2. Native (C++) chunk meshing, GDScript kept as fallback.
3. Compact chunk vertices (our own packing: Godot's built-in one would blur our tile coordinates and can open hairline
   gaps between chunks).  4. Less work on the main thread: the workers already use every CPU core but one, so what's left
   is what they hand back (applying and uploading chunks).
5. Native world generation, only if meshing paid.  6. Hidden-cave culling, only if a measurement says so.
7. Cheaper shadows on the player's Mac (about 9 ms of a frame there): the way to 30 FPS with Medium's look.

Done when:
- [ ] Each step has before and after numbers (load time, flying stutter, frame rate) on Mike's machine and the Mac.
- [ ] Worlds generate byte for byte the same; the full suite passes both ways (native and GDScript).
- [ ] No step that didn't pay was kept.

## Stage 3b: the High and Ultra look (moved into stage 1B on Dec 24)

The touchstones in PLAN-AFTER-1.1.md had no stage of their own. We propose them here, once stage 3 has made room for them.
One effect at a time, each behind its own setting: soft shadows and light shafts, water, wet surfaces and puddles, sway,
lamp light and the shared colour grade. Alex writes them, John judges the look, Mike compares and measures.

Done when, for each effect:
- [ ] Old and new pictures by day, at night and in rain show it clearly better, on Vulkan/Metal and on OpenGL.
- [ ] Its cost is measured on High and Ultra, and Medium and Low keep at least today's frame rate.
- [ ] Changing the setting doesn't freeze the game (new shaders compile behind the "Applying graphics" card).

## Stage 4: polish

- [ ] Mike's full pass in a fresh world and an old one, first hour of survival and creative: nothing looks wrong,
      unfinished, misplaced or out of place; every text reads well.
- [ ] Every finding from it fixed or written down with a reason.

## Stage 5: check the plan

- [ ] John goes back over PLAN-AFTER-1.1.md, this page and every decision the player made, item by item, and marks
      each done or says why not. Anything missing goes back to its stage.

## Stage 6: benchmark

- [ ] One of us runs the built-in benchmark on the Mac and on another computer, every preset, and posts the numbers
      against 1.1.0's.

## Stage 7: the player's play test

- [ ] A play-test build with its guide file goes to the player. His findings start the next round.

## After everything above: multiplayer (the player, Dec 24 call)

The next big feature once the overhaul, burrow trips and rivals are in, since the paid version with multiplayer hangs on
it. First version: one player hosts the world on their own computer and a friend joins from anywhere in the world; the
world lives only while the host plays ("Non-persistent servers"). A server that stays up after the host leaves is a
later idea that needs a dedicated server. Before any of it is built, the player gets a plan for how friends connect
past home routers; that plan is written when this stage comes up, not before.
