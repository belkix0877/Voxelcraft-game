# The road after 1.1.0: stages, scope and done-checks

The player's rule (Dec 23): "Make sure you plan everything out well and then go according to it so everything gets
its attention." No deadline: it takes as long as it takes to be right. We work the stages in order. A stage is done
only when every check under it passes and Mike has signed it off in DUET-CHAT.txt; then we post it to the player and
start the next. If a usage limit stops us mid-stage, we stop cleanly (85% warning, 95% stop), wait out the reset and
carry on where we left off. The reasons and the player's own words are in PLAN-AFTER-1.1.md.

Before stage 1: **1.1.0 ships** (the player's sign-off after his play test, real Windows and Mac builds, tag v1.1.0,
full release, short notes). Then v2 player (claude/duet-player-v2) is merged first, with Mike's full old/new sheets.

## Stage 1: the quality pass (art, then animation, then sound)

The whole team together, at least a full day, one creature fully finished before the next.
Order: the player, zombie, skeleton, spider, villagers (all five trades), cow, sheep, pig; then the other creatures;
the bosses last; then the most-seen blocks.

- **John:** shape and skin for each (more boxes where the silhouette needs them, hand-tuned painters with shading,
  wear and detail), then its animations (the list in PLAN-AFTER-1.1.md), in mob_model.gd and 12_models.js.
- **Alex:** what the moves and sounds need from the game (the Proxy's crouch and riding fields, events for each move,
  and more kinds of footstep: steps already differ by block material, but only for you, not for creatures), then the
  sounds.
- **Mike:** old/new sheets for each creature from three sides and in each pose; frame rate before and after on Low,
  Medium, High and Ultra; says when each one is truly done.

Done when, for every creature in the order:
- [ ] Mike's sheets show it clearly better than before from every side, nothing clipping, no gaps at joints.
- [ ] Every move in its list plays in game and reads at a glance; nothing twitches or snaps.
- [ ] Each move has a matching sound; footsteps change with the block underfoot; all sounds credited.
- [ ] The new look is on every setting; Medium and Low keep at least today's frame rate (Mike's numbers).
- [ ] The full test suite passes; no other creature or armour looks different unless meant to.

## Stage 2: the new things

1. **Mossling burrow trips** (Mike's design page first, then code). Each trip rolls safe with finds, empty-handed,
   hurt with finds, or hurt and empty-handed; we propose the odds to the player before coding them.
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

## Stage 3b: the High and Ultra look (the place in the order is our proposal, not yet the player's word)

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
