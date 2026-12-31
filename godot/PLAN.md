# Voxelcraft (Godot) — the living plan

The game was rebuilt in **Godot 4** as a native game for **Windows and macOS**. The old browser version is
discontinued: it is kept, unmaintained, in `legacy-web/` (its `game/` folder is what the content exporters
read).

This file is the plan *and* the handoff note: it is updated at the end of every work session, so anyone
(or any session) can pick up exactly where the last one stopped. See **Resume here** at the bottom.

## Goals
- **Well crafted.** Polished feel first: responsive controls, satisfying feedback (sound, particles, camera),
  readable UI, no rough edges. Every stage ends playable and play-tested.
- **Runs well on modest hardware.** Native Godot renderer (Vulkan / Direct3D 12 / Metal through Forward+,
  OpenGL through Compatibility), chunked voxel meshes built on worker threads, Minecraft-style culling.
- **Original.** A block-building survival game in the genre, with its own art, creatures, dimensions and
  bosses — never a copy of another game's assets or look.

## Principles (carried over from PROJECT_RULES.md)
1. **Decoupled systems:** gameplay talks to the HUD, audio and effects only through the `Events` autoload.
2. **Physics vs visuals:** fixed 60 Hz gameplay tick (`_physics_process`), custom voxel AABB collision,
   visuals interpolated.
3. **Data-driven:** blocks, items, recipes, mobs, guns, loot, trades, spawns, presets live in
   `assets/data/*.json` (exported from the web version by `tools/export_for_godot.js` / `export_atlas.js`,
   then edited directly once the web version is retired).
4. **Stages:** each stage lists its files and is confirmed before it starts; each ends with tests,
   a play-test build and a commit.

## Architecture
| Path | Role |
|---|---|
| `project.godot` | Project settings; autoloads; input map |
| `autoload/events.gd` | Event bus (signals by name + `emit_event`) |
| `autoload/game.gd` | Game state machine (MENU → LOADING → PLAYING ⇄ PAUSED / INVENTORY → DEAD) |
| `autoload/settings.gd` | Player settings (graphics, controls, audio), saved to `user://settings.cfg` |
| `autoload/data.gd` | Loads every JSON table; block/item registries and lookups |
| `autoload/audio.gd` | Sound effects (recorded CC0 takes) with pooling, variation and 3D placement |
| `autoload/pad.gd` | Controllers: last device used, layout family, stick shaping, look, triggers as buttons, menu navigation, vibration, hot-plugging |
| `world/blocks.gd` | Block constants and per-block flag tables (solid, opaque, emit…) for fast lookups |
| `world/world_gen.gd` | Terrain: continents, mountains, rivers, biomes, caves, ores, trees (FastNoiseLite) |
| `world/chunk.gd` | 16 × 128 × 16 block + light storage (PackedByteArray) |
| `world/chunk_mesher.gd` | Builds chunk meshes (opaque / cutout / water) with face culling, AO, light |
| `world/world.gd` | Chunk streaming around the player, worker-thread jobs, block get/set, updates |
| `world/terrain.gdshader` | Atlas sampling, AO, sky light × sun, block light glow, waving plants |
| `player/player.gd` | Movement (walk, sprint, sneak, swim, fly), coyote time, jump buffer, collision |
| `player/interaction.gd` | Block raycast, breaking with progress, placing, picking |
| `ui/*` | Title, world list, create world, pause, settings, HUD, hotbar |
| `tests/run_tests.gd` | Headless test runner (`godot --headless -s tests/run_tests.gd`) |
| `../tools/godot_export.sh` | Exports the Windows and macOS builds |

World: chunks are 16 × 128 × 16 (taller than the web version's 64), sea level 46.

## Stages
### Stage 1 — Playable core  ← done
- [x] Export content from the web version (blocks, items, recipes, data tables, atlas, skins, sounds)
- [x] Project skeleton, autoloads, input map, main scene
- [x] Block registry and chunk storage
- [x] Terrain generation (biomes, caves, ores, trees)
- [x] Threaded chunk meshing with face culling, AO, sky/block light
- [x] Chunk streaming with an upload budget
- [x] Player controller with voxel collision, coyote time, jump buffer, swim, fly
- [x] Break / place blocks, hotbar, crosshair target outline
- [x] Sky, sun/moon, day–night cycle, fog, shadows
- [x] Title, world list, create world, pause, settings (graphics API, quality, controls, audio)
- [x] Sounds: footsteps by surface, dig/break/place
- [x] Headless tests; Windows + macOS export; play-test build

### Stage 2 — Survival  ← done
Health, hunger, breath, fall damage; inventory, crafting (2×2, table 3×3, recipe book), furnaces, chests;
dropped items; mobs (animals, monsters) with AI states and spawning; day/night danger; death and respawn;
world saves. Rules are ported faithfully from the web version, then polished.

- [x] `items/items.gd` (stacks, tools, mining speed, harvest rules, block drops), `items/inventory.gd`,
      `items/crafting.gd` (shaped/shapeless/mirrored/group recipes, recipe book layouts, furnaces); tests
- [x] `physics/voxel_body.gd` — shared box-vs-blocks movement for mobs, drops, arrows
- [x] `player/survival.gd` — health, hunger, exhaustion, regeneration, starvation, air/drowning, fall damage,
      fire and lava, armor reduction and wear, eating, death (drops or keeps inventory), respawn
- [x] `player/interaction.gd` rework — inventory hotbar, tool speeds/wear, drops, attacking mobs, using
      blocks (table, furnace, chest), eating, Q to drop
- [x] `entities/drops.gd` — dropped items (physics, bob/spin, magnet pickup, merging, 5-minute despawn)
- [x] `world/block_entities.gd` — furnaces (tick while away, lit/unlit swap) and chests
- [x] `world/save.gd` — modified chunks (compressed, one file per chunk), player, block entities, drops, mobs;
      autosave every 60 s and on pause/quit
- [x] UI (agent): inventory with armor slots and 2×2 crafting, crafting table, furnace, chest, recipe book,
      creative palette, item tooltips, durability bars, HUD vitals, hurt flash, death screen, difficulty and
      keep-inventory options when creating a world
- [x] Block chips when digging/breaking (`entities/chips.gd`), pickup notes, auto-collect setting,
      facing blocks and sideways logs in the mesher, noon lighting fix (sun was ~3× too strong)
- [x] Mobs (agent): pig, cow, sheep, zombie, skeleton (arrows), spider, slime with AI states, models and
      animation from `characters.json`, spawning from `spawns.json`, despawning, daylight burning
- [x] Tests (78), screenshots, export 0.2.0 with a "what's built / not built yet" list in each zip

**Contracts between systems (stage 2).** Gameplay talks to the UI only through `Events`:

| Event | Sent by | Data |
|---|---|---|
| `hud_hotbar` | gameplay | `{slots: Array[9] of stack or null, selected: int}` |
| `inventory_changed` | gameplay, UI | `{inv: Inventory}` |
| `hud_vitals` | survival | `{health, hunger, air, max_air, armor, creative}` (health/hunger 0–20, air seconds) |
| `player_hurt` | survival | `{amount, cause}` (red flash, camera shake) |
| `player_died` | survival | `{cause: String, at: Vector3i, kept: bool}` — state is already DEAD |
| `respawn_requested` | UI (death screen) | `{}` — gameplay respawns and sets PLAYING |
| `open_container` | gameplay | `{kind: "inventory"/"table"/"furnace"/"chest", inv, creative: bool, data: furnace or chest Dictionary}` — UI shows it and sets INVENTORY |
| `container_closed` | UI | `{kind}` — UI has already put grid/cursor items back (`inv.add_stack`) and set PLAYING |
| `drop_stack` | UI, gameplay | `{stack}` — thrown from the player (overflow, or dragged out of the window) |
| `spawn_drop` | mobs, gameplay | `{id, count, pos: Vector3, dur?: int, vel?: Vector3}` — a dropped item in the world |
| `player_damage` | mobs, arrows | `{amount, cause, from?: Vector3, raw?: bool, fire?: seconds}` — survival applies armor and knockback; `fire` sets you alight (imps, the Tyrant, fireballs) |
| `boss_bar` | dimensions | `{visible: true, name, frac, type}` / `{visible: false}` — the nearest living boss within 90 blocks (sent on change) |
| `dimension_changed` | dimensions | `{dim: "over"/"ember"/"sky"}` — after arriving |
| `toast`, `sfx` | anyone | as in stage 1. A toast's text may name actions as `{action}` tokens (`"{jump} to ollie"`): the HUD draws the bound key or controller button there (ui/prompts.gd) |
| `input_device_changed` | Pad | `{pad: bool, family: "xbox"/"ps"/"nintendo"}` — the last device used switched (or the prompt style changed): prompts, focus styles and the mouse cursor follow |
| `pad_connection` | Pad | `{device, connected: bool, name}` — a controller was plugged in or out (unplugging the one in use while playing pauses) |
| `crosshair_on_mob` | gameplay | `{on: bool}` — sent on change: the crosshair is over a creature in reach (gun/bow: in range). Aim assist slows the stick look |
| `trick_landed` | player | `{points, bailed: bool}` — a skateboard landing (vibration) |

A stack is `{id, count}` plus `dur` for items that wear; an empty slot is `null`. A furnace is
`Crafting.new_furnace()`; a chest is `{slots: Array[27]}`. Gameplay → mobs is a direct call on
`MobManager` (`setup`, `raycast`, `hit`, `use_item`, `save_data`, `load_data`, `hostiles_near`).
`Game.daylight`, `Game.time_of_day`, `Game.difficulty()`, `Game.keep_inventory()` are the shared world state.

### Stage 3 — Everything the web version had  ← done
Ported from the web version (legacy-web/game/js), then polished. Phases, each ending with tests and screenshots:

- [x] **3a World simulation** (`world/sim.gd`): scheduled block updates — water/lava that flow with levels
      (source + 7/3 flow levels, falling columns, two sources make a new one, lava + water → basalt/cobble),
      liquid surfaces meshed by level, currents push the player/items/mobs; falling sand/gravel/cinder
      (`world/sim.gd`); leaf decay (player-placed leaves never decay); random ticks for crops,
      saplings (grow trees), grass spreading. Buckets (fill/empty), hoe → farmland, seeds → wheat, bone meal.
- [x] **3b Building blocks**: doors (two-high, open/close, sounds), ladders (climbing), beds (spawn point,
      sleep through the night when no monsters are near), wall torches, slabs as half blocks (stacking into
      a double slab). (The gunsmith bench screen moved to 3d, with the guns.)
- [x] **3c Player presentation**: first-person arm and 3D held item (swing, equip dip, walk bob), F5
      third-person views (behind, in front) with the player model, worn armor and the held item; your
      shadow in first person; dropped items are now 3D (pixel-extruded) too.
- [x] **3d Weapons and toys**: the gunsmith bench (bench recipes, fitting attachments), bow (draw and release),
      guns as the web version's 3D models (hip/sights, kick, recoil, spread, headshots, magazine and shell
      reloads, inspect, flash, scope view, attachments, ammo readout), skateboard (carve, push, ollie,
      kickflip / 360 shuvit / grab with scoring and bails).
- [x] **3e Structures and villages** (`world/structures.gd`, `world/structures_loot.gd`, `entities/villager*.gd`,
      `ui/trade_panel.gd`): villages per 240-block region (well and plaza, smithy, big house, houses, farms with
      wheat, paths, lamp posts; oak / pine / sandstone styles by biome; levelled onto the ground; trees kept out;
      doors, wall torches by the doors, bedrolls, furnaces, bookshelves), scattered ruins, watchtowers, desert
      temples and dwellings, underground dungeons; chests carry a loot table in meta bits 2-5 until first opened
      (or broken); villagers (farmer, smith, builder, shepherd, butcher) spawn at their houses, potter about,
      face you, trade (deals fixed per house), are saved with the mobs; the trade screen; `WorldGen.nearest_village`.
- [x] **3f Dimensions** (port 03_dims.js): the Emberdeep (`world/dim_gen_ember.gd`: lava sea, ashstone
      hills and ridges, basalt spires, cinder shores, lava caves, ember ore, deep aetherite, glowcaps,
      charred trees) and the Skyreach (`world/dim_gen_sky.gd`: voidstone islands with skymoss tops, the
      home island, aetherite, skybloom trees, crystals on top and hanging below) — the web's own noise and
      hashes (`world/web_noise.gd`, bit-exact), heights × 1.6 for the taller world; each with its sky, fog,
      light and a starfield (Skyreach). Portals (`world/portals.gd`): Ember Striker on basalt / Rift Key on
      ember bricks, any rectangle 2×3 to 16×16, collapse when the frame breaks, an animated translucent
      sheet (`world/portal.gdshader`, its own mesh layer). Travel (`world/dimensions.gd`): stand in a portal
      (swirl tint + hum, `ui/portal_overlay.gd`), each dimension saves in its own folder (`dims/<name>/`),
      arrive at the linked portal (or one is built on safe ground); world.json keeps the dimension, last
      positions and beaten bosses. Imp (flies, ignites), stalker (blinks), fireballs/void orbs
      (`entities/bolt.gd`), the Cinder Tyrant (Ember Effigy, Emberdeep only; fireballs, imps, enraged
      slam) and the Void Wyrm (Skyreach home island; 13-segment body, orbit, orbs, dives), boss bars
      (`ui/boss_bar.gd`), loot at your feet. Dying in another dimension sends you home; the void kills.
- [x] **3g Atmosphere** (`world/weather.gd`, `tools/synth_sounds.py`, Audio ambience): rain and snow by biome,
      thunder and lightning, an overcast sky and closer fog in rain, a blocky drifting cloud layer (setting);
      the web version's synthesized sounds rendered to files (replacing every stand-in), ambient beds (wind,
      cave, rain, lava, streams), birds by day, crickets by night, cave drips, muffled sound underwater, cave
      echo, generative piano music. Bloom is the existing Glow setting; light shafts (volumetric) are Forward+
      only in Godot — considered in stage 5.

### Stage 4 — Quality of life, new features, bug testing  ← done (4e set aside by the player)
Already there from stage 2: toggle sprint/sneak (Settings > Controls), shift-click moving, recipe search.
- [x] **4a Loose ends from 0.3.0**: F3 names the dimensions' biomes; the headless `Parameter "m" is null`
      errors traced to Godot's dummy renderer (headless only: it keeps no meshes), not a game bug.
- [x] **4b Finding your way**: a compass strip at the top of the screen (N/E/S/W, waypoints, the death point,
      your spawn); a minimap in a corner (north-up or turning with you, zoom, setting), drawn from the loaded
      chunks' top blocks; a full map screen (M) to pan and zoom what you've explored; waypoints (add at your
      position, name, colour, show/hide, delete) saved per world and per dimension; the death point is an
      automatic waypoint that clears when you get back to it.
      Done (agent built the back end, finished here after it hit a usage limit): `Navigation` (one per open
      world) owns `Waypoints` (waypoints.json: name, colour from a fixed palette, position, dimension,
      shown; the death point, cleared within 3 blocks) and `WorldMap` (a 16×16 colour tile per loaded chunk,
      made on worker threads by `MapColors` from the atlas' top faces with biome tint, water depth, lava
      glow and north/west height shading; copied into 512×512 region PNGs saved under map/<dim>/ with the
      game, and into a wrap-around window texture the minimap's shader samples). HUD: `ui/compass.gd`
      (±90° strip, ticks, 8 directions, markers at their bearing, name and distance of the one you face)
      and `ui/minimap.gd` (round, north-up or turning, 3 sizes, 6 zoom steps on = / -, markers or rim
      arrows). `ui/map_screen.gd` (M / View): drag, wheel or pinch zoom, right-click a waypoint, creative
      double-click teleport; a side list to recolour, rename, find, hide, delete (and Go in creative);
      the controller's virtual cursor works on it. Icons drawn in code (`ui/nav_icons.gd`). Settings >
      Interface > Finding your way. Tests: test_navigation.gd, test_zz_navigation.gd.
- [x] **4c HUD polish**: a "Saved" note with a disk icon at the bottom left after every save (`game_saved`);
      tooltips for guns (damage or pellets, auto/semi and shots a second, magazine loaded/capacity, reload
      time, ammo, fitted attachments), the bow, tools (tier and dig speed), blocks (the tool and tier they
      need, unbreakable, light level), ammunition (which guns) and attachments (where to fit them).
- [x] **4d Controller support** (agent): Xbox / PlayStation / Switch pads on Windows and Mac; move, look,
      hotbar, all actions; menus, settings and inventory screens usable with a pad (focus and a virtual
      cursor); button glyphs in prompts; rebindable; look sensitivity and invert; vibration (setting).
      Done: every action goes through the InputMap (Settings.PAD_ACTIONS beside the keys), so keyboard,
      mouse and pad all work at once; the `Pad` autoload tracks the last device used, guesses the layout
      family from the joypad name, turns the triggers into buttons (`joy:120` LT, `joy:121` RT, with
      hysteresis), shapes the sticks (radial deadzone, outer zone, Linear/Standard/Precise curves, no
      acceleration, optional turn boost), slows the look a little over creatures (aim assist, pad only),
      repeats stick/D-pad menu navigation, rumbles on hurt, landings, explosions and the Tyrant's slam,
      gunfire and trick landings (setting + strength), and pauses when the pad in use is unplugged
      mid-game. Menus take a default focus with a bright ochre focus frame (and a lit settings row), B goes
      back (to the button that opened the screen), Start pauses, LB/RB switch tabs; container screens get a
      magnetic virtual cursor (left stick, D-pad slot to slot, A/X/Y = left/right/shift click, right stick
      scrolls, tooltips follow). Prompts (`ui/prompts.gd`, glyphs drawn in code by `ui/pad_glyphs.gd`) show
      keycaps or Xbox / PlayStation / Nintendo buttons; a prompt bar at the bottom right lists each menu's
      buttons; the mouse cursor hides while the pad is in use. Settings > Controls has a Controller section
      (sensitivity, response curve, invert Y, deadzone, turn boost, aim assist, vibration + strength,
      prompt style, button rebinding with swap, reset). Tests: test_gamepad.gd, test_zz_gamepad.gd (the
      real game driven only by synthetic joypad events).
- [ ] **4e New features** (not part of 1.0): set aside by the player (2026-12-14: "continue to final stage") — the ideas stay
      in the parking lot for after 1.0.
- [x] **4f Bug-testing pass**: a soak bot that plays for a long time (walk, dig, build, fight, travel, save,
      reload) and checks invariants; code-review sweeps of every system; fix everything found.
      So far: `tests/soak_bot.gd` (+ `tools/soak.sh`) — 12 minutes clean, node count flat across reloads.
      Reviews of player/items/UI and entities/weapons fixed: guns losing magazine and attachments,
      number keys over trade icons deleting a hotbar item, log shift-click into a busy furnace, death
      with a screen open keeping the cursor items, the bow firing when a screen opens, the boss bar
      after quitting, arrows missing the Wyrm's body, the Tyrant summoned inside rock (and unlimited
      imps), far-killed mobs never falling, void-fallen mobs and drops; damaged chunk files can't make
      the game allocate gigabytes. World, simulation and saves review: a furnace opened while empty
      dropped its entry a moment later, so ore and fuel put in it never smelted and vanished (entries
      now stay); broken chests and furnaces spill whole stacks (guns keep their magazines). Streaming,
      worker-thread jobs, liquids, falling blocks, leaf decay, the generator's shared caches (behind a
      mutex) and atomic saves checked and sound. 154 tests pass.

### Stage 5 — Ship  ← in progress
- [x] **5a Performance on modest hardware**: measure frame cost per system and per pixel (llvmpipe under
      xvfb as a stand-in for a weak GPU); a cheaper terrain shader for Low; fewer draw calls (chunk
      visibility, shadow casters); check every preset keeps 60 fps on the player's 2019 MacBook Pro class.
      Measured (llvmpipe, 4 cores, 1280×720, full resolution, a 360° turn over the spawn): the game's own
      systems cost < 3 ms a frame; all the rest is drawing. Medium 241 ms: shadows ≈ 40% of it, fancy leaves
      ≈ 30%, glow ≈ 20%. Done: Low shadows use 2 splits (each split redraws the world); with shadows off
      the terrain uses unshaded "lite" shaders that light the sun per vertex (exact on flat block faces:
      Low 85 → 66 ms); far terrain is unshaded the same way; the first launch picks Low on Intel/software
      graphics and Medium otherwise (`Settings.auto_preset_for`), and the defaults equal Medium. Benchmark
      script: scratchpad bench.gd (BENCH="low,medium+shadows=off" — see Resume here). After: Low 66 ms,
      Medium 171 ms (was 241). Draw calls stay ~200 (Low) to ~350 (Medium), one per chunk mesh and far tile,
      well within budget. The 60 fps check on the player's own Mac is part of the play test (5e).
- [x] **5b Far terrain**: low-detail meshes for chunks beyond the render distance (one colour per face from
      the map colours, a 2×2×2 block cell), so the horizon is hills and not fog; a setting (Off / Near /
      Far); built on the worker threads, never stalls; fades into the real chunks.
      Built as `world/far_terrain.gd` + `far_terrain.gdshader`: 64-block tiles sampled every 4 blocks (8 in
      the outer ring) with `WorldGen.far_grid()` (heights, map colours, forest canopy, sea level; no chunks
      generated); one mesh per tile (tops + walls down to lower neighbours), sunk 0.6 blocks so real terrain
      wins; cut away inside the loaded area with a dithered 16-block fade; two worker jobs at a time, 1.5 ms
      apply budget; Overworld only. Near = +128 blocks (Medium), Far = +384 (High, Ultra), Off on Low. The fog
      ends at its edge. Tests: test_far_terrain.gd. A 53-tile ring builds in ~0.3 s.
- [x] **5c Polish**: a screenshot walk through every screen, state and dimension; fix rough edges (layout,
      text, timing, sounds); the title screen; first-run experience (controls hint).
      Walked (25 shots): title, worlds, create, the four settings tabs, loading, HUD by day / hurt / night /
      sunset, inventory, table, furnace, chest, gunsmith, trades, pause, map, death, travel, the Emberdeep,
      the Skyreach with the Void Wyrm, back to the title. Fixed: a furnace opened while empty lost what was
      put in it (4f review); long setting hints widened the settings panel (they wrap now); the loading
      screen showed through the portal swirl while travelling (the swirl is opaque then); the title
      screen's key hint now follows rebinding (rebinding emits setting_changed "keys"). New: a controls card
      (the bound keys or pad buttons) the first time a world opens, hidden under container screens, with a
      Settings > Interface toggle to bring it back.
- [x] **5d Ship**: version 1.0.0; Windows and macOS builds; WHATS-IN-THIS-BUILD for 1.0; README, guides,
      CHANGELOG, PROJECT_RULES rewritten for the Godot game; current screenshots in docs/; the web
      version moved to `legacy-web/` (exporters updated).
      Done: README (with a screenshot gallery), docs/GUIDE.md (player's guide), CHANGELOG, PROJECT_RULES at
      the root; eight screenshots in docs/screenshots/ (High preset, far terrain Far); the export stops when
      a test fails; dist/Voxelcraft-1.0.0-{windows,mac}.zip built after 163 passing tests.
- [ ] **5e Final audit**: every system, setting, document and build against this plan; the player's play test.
      Done: documents checked against the code (guide recipes and mechanics, the event catalogue, file
      locations); every doc link and path resolves; every setting is read by the game; no TODOs or stray
      prints; versions agree (project, Windows file/product, Mac bundle); a 5-minute soak (seed 11) passed with
      no errors and steady node counts; both zips checked (exe + README + WHATS-IN; app + Info.plist 1.0.0).
      Again for 1.0.5 (2026-12-16): 177 tests; a 5-minute soak (seed 11) with 0 failures and steady node
      counts across reloads; no TODOs or stray prints; every doc link resolves; versions agree (1.0.5 in
      project, Windows file/product, Mac bundle, title screen); README screenshots retaken on the current
      game; both zips checked (exe + Start with OpenGL.bat + README + WHATS-IN; app + Info.plist 1.0.5);
      the Windows renderer (Vulkan) and the Mac's (OpenGL) rendered side by side and matched.
      Left: the player's play test of 1.0.5 (Mac; a Windows PC too if available).

- [x] **5f Gaps found by the final audit** (2026-12-15: every plan, build note and the web changelog checked
      against the code). Stage 3 promised everything the web version had; these were missed:
  - [x] Overworld night sky: twinkling stars (fade at dawn, hidden by rain) and a moon with phases over
        8 days (the web's 4.0; today only the Skyreach has stars, and the night "moon" is a plain disc).
        Done: `world/sky.gdshader` + `world/sky_material.gd` (VoxelSky, the old ProceduralSkyMaterial's
        property names) replace the stock sky: the gradient, a sun disc with a halo (golden when low),
        procedural stars that wheel with the night and twinkle, the moon opposite the sun with its phase
        (a night keeps the phase of the evening it began); none of it in the ambient light. Moonlight is
        brighter at full moon. Night clouds are dark blue and thinner. Tests: test_core, test_zz_dims_travel.
  - [x] Held light: a torch, lantern or lava bucket in your hand lights the blocks around you (web 3.0).
        Done: `hand_light`/`hand_pos` in terrain_common.gdshaderinc (block light from the eye, one level less a
        block, as the web did), `world.set_hand_light` each frame from main, `Interaction.hand_light_of` (a
        light-giving block one level below its placed light: a torch 13; a lava bucket 10; Godot has no
        lantern block); the first-person arm, the held item and the third-person body are lit by it too.
        Test: test_zz_integration.
  - [x] Camera shake when you're hurt, fire a gun, something explodes, a boss roars or slams, or thunder
        cracks; off when view bobbing is off (web 5.2). PLAN's event table already claimed it for hurt.
        Done: `player/camera_shake.gd` (the web's trauma model: added by player_hurt and the gun_*, boom,
        roar and thunder sounds, explosions and roars by distance; decays 1.5/s; offset ∝ trauma²),
        applied in Player._process after the view is placed. Test: test_core.
  - [x] A Sort button in the inventory (web 3.0).
        Done: `Inventory.sort()` (the web's rules: the 27 slots above the hotbar merged into full stacks,
        then blocks, tools and weapons, armor, food, the rest; by id, bigger stacks first; wear and gun
        fields kept); the button in the inventory's title bar and on the INVENTORY row of the other
        screens. Tests: test_items, test_ui_survival.
  - [x] The biome's name when you enter a new one (web 3.0).
        Done: main checks the biome under the player once a second in the Overworld and sends
        `biome_entered` {name, biome} once a new one has held for two checks (no flicker at borders or narrow
        rivers; nothing on arrival or in the other dimensions); the HUD shows it near the top with an
        outline and fades it. Test: test_zz_integration.
  - [x] Gun casings flicking out of the gun when it fires (web 5.1).
        Done: `MobFx.casing` / `MobFx.muzzle_smoke` (particles can now come to rest on the block below
        instead of sinking through it); `Weapons._shell_fx` after each shot: a brass casing to the right
        (none for the pump scattergun, as on the web) and two grey puffs at the muzzle, dimmed in the dark.
        Test: test_zz_weapons (count, colour, direction, lands on the floor).
  - [x] Light shafts (web 5.0, "considered in stage 5" in 3g): decided — not in 1.0.x (Decisions log).
      Checked and fine: every 0.x "not built yet" item; every sound name resolves to recordings; boss
      trophies; the tool-about-to-break warning; double-click gather; number-key swaps; the death point
      (now a map/compass waypoint instead of a pause-menu line). Not ported on purpose: the web's Entity
      distance setting (creatures despawn at fixed distances and cost < 3 ms, see 5a); browser-only items.
      Milestones (an old web task) were never built in either version: they stay in the parking lot.

### Stage 6 — Graphics tiers  ← in progress (2026-12-15: 6a measured, 6b started, 6c done; not yet in a release)
The player set these preset targets on 2026-12-15. Each preset has a **30 fps floor** and a **60 fps goal** on
named hardware:

| Preset | 30 fps on | 60 fps on | 120 fps+ on |
|---|---|---|---|
| Low | Old hardware (like the player's 2019 Intel MacBook Pro) | Slightly newer but weak hardware | — |
| Medium | Slightly newer but weak hardware | Modern machines with a good integrated GPU, or a weak dedicated GPU | — |
| High | Weak laptop GPUs, or a good integrated GPU on modern hardware | Laptops with a good GPU, very strong integrated GPUs, mid-range desktops | — |
| Ultra | The same class as High at 60 | Strong laptop GPUs, good mid-range desktops | High-end laptops and desktops (frame cap off) |

Rules that follow from it:
- Each tier sits about one hardware step above the last: a machine at 60 fps on one preset gets about 30 on the
  next one up, a 2× frame-time budget per step.
- Frame-time budgets: 33 ms is the floor and 16.7 ms the goal on each tier's target hardware. Ultra must also
  reach 8.3 ms (120 fps) on high-end machines, so it holds nothing that can't scale with a stronger GPU.
- The player's Mac: Low holds 30 fps or better (1.0.0 play test: 37–60 fps on Low, so a pass; re-check on
  1.0.1). Medium dropping toward 30 there is acceptable, since Medium aims at newer machines.
- Auto-pick on first launch: old or weak integrated GPUs get Low, good integrated or weak dedicated GPUs get
  Medium, dedicated GPUs get High. Ultra is only picked by hand, or for clearly high-end GPUs. (Today
  `Settings.auto_preset_for` picks only Low for Intel/software graphics and Medium for everything else.)

**Reference machine (the player, 2026-12-15):** their 2019 Intel MacBook Pro (Iris Plus 655, OpenGL). In the
1.0.0 play test Low ran at about 60 fps in normal play and Medium-like settings at 29–40. Targets on it:
**Low holds 60 fps everywhere** (including from high up after flying — the cause fixed in 1.0.1) and **Medium
stays above 30** (cheaper shadows on Medium). Measure 1.0.1 against this; it is stricter than the table's
30 fps floor for Low, and wins where they differ.

- [ ] **6a Measure each preset against its targets**: frame time per preset with a fixed fly-over route
      (the 5a bench script plus the 1.0.0 play-test views from high up), on llvmpipe and on the player's Mac;
      log ms per preset in Performance notes. Check the 2× step between neighbouring presets.
- [ ] **6b Rebalance the presets** — started 2026-12-15, see the 6b notes under Performance notes. Done so far:
      far chunks (past the shadowed ring) draw with the lite shaders while shadows are on (not yet measured).
      Next: benchmark Medium with it (`-- --bench=low,medium,medium+shadows=off`); if Medium is still under 30 on
      the reference Mac, render distance 8 → 7 on Medium is the measured next step (−10 ms). so each lands one step above the last: what each turns on (render and far
      distance, shadows, fancy leaves, glow, clouds, render scale) chosen by measured cost, not guesswork.
- [x] **6c Auto-pick by GPU class** (2026-12-15: `Settings.gpu_class_preset` / `auto_preset_for_device`, 133 name
      cases in test_performance; Iris Plus 655 → Low, Iris Xe / Radeon iGPU / Apple M base → Medium, dedicated →
      High, RTX 4080+/RX 7900 XT+/9070 XT → Ultra; unknown names follow the Vulkan device type): Low / Medium / High from the adapter name and vendor (integrated vs
      dedicated, old vs current); Ultra only for clearly high-end GPUs. Tests for the name rules.
- [ ] **6d Ultra at 120 fps**: nothing on Ultra that can't scale with the GPU (no CPU-bound per-frame work that
      grows with the settings); the frame cap and V-Sync left to the player.
      2026-12-16 (after 1.0.4): two per-frame scans over every loaded chunk removed (Ultra keeps ~1,500 loaded):
      edited chunks now wait on their own urgent list, and far terrain's mask is rebuilt only when a chunk mesh
      appears, hides or goes away (`VoxelWorld.shown_version`). Still to check on a fast machine: simulation
      distance 8 (random ticks, mobs) and the remaining once-a-second chunk loops.

### Stage 7 — Optimization  ← planned
Measure before and after each one (frame time on the reference machine and the llvmpipe bench).
- [ ] **7a** Texture arrays and compressed textures.
- [ ] **7b** Greedy meshing. 2026-12-16: written; verified in the cloud: full suite passes (177), the flat test
      chunk drops from 512 to 136 quads, renders on OpenGL and Vulkan show no cracks along merged edges and no
      texture seams. llvmpipe bench (1280×720): Low 72.9→66.3 ms high up (154k→134k tris), 63.4→61.3 ms on the
      ground; Medium 215.7→208.7 ms high up (942k→866k tris); Medium on the ground was noisy (apt was
      running). Modest gain, as expected on a CPU renderer. Left: the Mac bench in the next build. Revert
      `world/chunk_mesher.gd`, the `solid_texture` call in terrain*.gdshader and terrain_common.gdshaderinc if
      the Mac shows a problem.
- [ ] **7c** Cave / occlusion culling. 2026-12-17: built by John (claude/duet-render 017ac82), reviewed by Mike:
  suite 217 passed, mesher +2%, no extra draw calls, +0.1 MB video memory, but only -6% primitives underground
  and no draw-call saving anywhere. SHELVED by Alex (not merged): about 430 lines of tricky code for that gain.
  Revisit only if a Mac profile shows the game is vertex-bound underground. If so, use John's "dark-faces" split:
  cull only faces with sky light 0, wherever they are (not by height), which could reach the 61-78% of quads.
- [x] **7d** Draw-call batching. SHIPPED in 1.0.7 (on by default; tested, Mike's live-world test passes). 2026-12-17, written by the render thread, NOT RUN YET (it had no Godot): chunks
      one past the lite ring are merged into 4 × 4-chunk region meshes on a worker (world.gd "far-chunk
      batching"); their own nodes hide and free their meshes while the region draws them and get them back from
      kept arrays when they leave. Regions use the far-lite materials and cast no shadow; with shadows off
      batching starts past 3 chunks. Far terrain's mask asks world.chunk_drawn(). Hidden setting `batch_far`,
      default **false** until benched: run tests/test_batching.gd and the full suite, then
      `--bench=medium,medium+batch_far=true,low,low+batch_far=true`; turn the default on only if it wins.
      Same day, same thread, also not run: solid terrain's shader no longer writes VERTEX (waving behind
      `#ifdef WAVING`, defined only in the cut-out shaders), so on OpenGL its depth pre-pass and shadow draws use
      Godot's shared depth material; and `_cube_fast` no longer allocates three packed arrays per face. Worth one
      more bench line: `rendering/driver/depth_prepass/enable=false` (Godot keeps the pre-pass on for Intel).
- [ ] **7e** Mob and particle LOD.
- [ ] **7f** Shadow caching.
- [x] **7g** Shader pre-caching (no hitch the first time something is drawn). SHIPPED in 1.0.7; the hitch itself still needs a check on a real GPU (the Mac).
      Draft on branch claude/duet-render (John), NOT RUN YET: world/shader_warmup.gd. At the end of loading,
      after mobs load, it draws each material in the scene (one per shader for ShaderMaterials; meshes,
      multimeshes and CPU particles, canvas items) plus mob/drop/portal/water shaders and the arrow and bolt
      materials, on 2 cm boxes 0.35 m in front of the camera with shadows on, for 3 frames, then frees
      itself. Hidden setting "shader_warmup" (default true). Test: tests/test_shader_warmup.gd.
      To check: the first mob, drop, arrow and portal of a session no longer hitch (frame time graph);
      loading takes at most a fraction of a second longer; no boxes visible after the loading screen.
      Not covered: shadow variants when shadows are turned on mid-game; a GPU particle's process shader
      (the game uses CPU particles today).
- [ ] **7h** Faster parallel world generation.

### Stage 8 — Graphics settings  ← planned
- [ ] **8a** Sharpening with render scale, so a lower scale isn't blurry.
- [ ] **8b** Texture filtering (Crisp / Balanced / Smooth) and anisotropic filtering, so distant blocks
      aren't pixely or noisy.
- [ ] **8c** Anti-aliasing (only what the renderer in use supports).
- [ ] **8d** Colour look, exposure, water quality, shadow distance and softness.
- [ ] **8e** Detail distance, particle and cloud quality, a battery saver.

### Stage 9 — High / Ultra visual tier  ← planned
As close as possible to a shaded, modded voxel look, with original art and shaders only. Low and Medium stay
performance-first, and each tier keeps its fps targets (Stage 6).
- [ ] **9a** Detailed textures with normal and roughness maps.
- [ ] **9b** Reflective water.
- [ ] **9c** Warm lighting and soft shadows.
- [ ] **9d** Waving foliage.
- [ ] **9e** Bloom and colour grading.
- [ ] **9f** Volumetric light where Forward+ allows (the light-shafts decision of 2026-12-15 is revisited here).

### Stage 10 — Detailed models  ← planned
- [ ] **10a** Animals, monsters and the player: more parts, 32 px shaded skins, better animation.
- [ ] **10b** Items and guns: real parts, visible attachments, reload and inspect animations.
- [ ] **10c** LOD for distance.
- [ ] **10d** Before/after screenshots for the player's approval.

### Stage 11 — Audio  ← planned
- [ ] **11a** Real recordings for every remaining synthesized sound, and surface-based footsteps.
- [ ] **11b** Creature calls.
- [ ] **11c** Real music tracks per area and boss, with crossfades.
- [ ] **11d** Layered ambience, a better mix, and separate volume sliders.
- [ ] **11e** CC0 / CC-BY sources only, credited.

**Order (the player, 2026-12-15):** finish 1.0.1 and the play test first, then 6 → 7 → 8 → 9 → 10 → 11.
Measuring and optimizing come before the heavier visuals and models, so new art doesn't push the reference
machine below its targets.

## Definition of done (100%)
The game is announced **100% complete** only when every checkbox in stages 1–5 is ticked (except 4e, which
the player set aside for after 1.0), all tests pass,
the Windows and macOS builds are exported, the repository is brought fully up to date (README, guides,
changelog, PROJECT_RULES, screenshots of the current game — nothing describing an older version), a final audit of
every system, setting, document and build against this plan finds nothing broken, missing or forgotten, and the
player has play-tested the final build. Until then,
progress is reported as a percentage with the ETA table below.

## Progress and ETA
Updated at the end of each stage. A "round" is one working session (a few hours of work).

| Stage | Status | Estimate |
|---|---|---|
| 1 Playable core | done | — |
| 2 Survival | done | — |
| 3 Web-version parity | done (3a–3g) | — |
| 4 QoL, features, bug testing | done (4a–4d, 4f; 4e set aside) | — |
| 5 Performance, polish, ship | 5a–5d, 5f done; 1.0.5 built; 5e waits only for the player's play test of 1.0.5 | the play test |
| 6 Graphics tiers | in progress: 6c done, 6a/6b measured and started | about one more round |
| 7 Optimization | planned (7a–7h) | about three rounds |
| 8 Graphics settings | planned (8a–8e) | about two rounds |
| 9 High/Ultra visual tier | planned (9a–9f) | about three rounds |
| 10 Detailed models | planned (10a–10d) | about three rounds |
| 11 Audio | planned (11a–11e) | about two rounds |

Overall (stages 1–5, the Definition of done): about 99% (2026-12-16). Left: the player's play test of 1.0.5
(the final audit is otherwise done; see 5e). Stages 6–11 are the improvement plan after that.

## Performance notes
- 0.2.1 (from the player's report: 30 fps on Low, OpenGL, 13" 2019 MacBook Pro): measured that the game's own
  logic is ~5 ms/frame and rendering is pixel-bound. Fixes: Retina-aware 3D resolution (normal density by
  default), dynamic resolution (Low/Medium), window and menus sized for the screen's DPI, the "Metal" choice
  now writes the Vulkan driver (MoltenVK; Godot 4.3 has no native Metal driver). F3 shows Perf breakdown.
- 5a (llvmpipe stand-in for a weak GPU, 1280×720): Low 85 → 66 ms, Medium 241 → 171 ms a frame. Shadows,
  fancy leaves and glow are most of Medium's cost; the game's own systems stay under 3 ms. Unshaded "lite"
  terrain shaders with per-vertex sun when shadows are off; 2 shadow splits on Low; first launch picks Low
  on Intel/software graphics. Far terrain Near costs Low ≈ 15 ms on llvmpipe (it is Off on Low).
- 1.0.0 play test (2026-12-15, the player's 2019 MacBook Pro, OpenGL, from high up after flying about):
  Low 37–60 fps, Custom (7 chunks, far Near, 100%) 36, High 14–34. Two causes found: chunks kept loaded past
  the render distance were still drawn (up to 3× the chunks), and far terrain overlapped the loaded edge
  (dots and grey blocks). Both fixed in 1.0.1. Targets per preset: Stage 6 (30 fps floor, 60 goal).
- 1.0.1 built-in benchmark on the reference machine (2026-12-15; `Voxelcraft -- --bench=low,medium,high`;
  Iris Plus 655, OpenGL, window 2560×1440; V-Sync and cap off; seed 4242, y 98 after travelling, then ground):
  | Preset | High up | Ground | Draw calls |
  |---|---|---|---|
  | Low | 57.8 fps (17.3 ms, worst 5% 19.8) | 57.9 fps (17.3 ms) | ~190 |
  | Medium | 26.4 fps (37.9 ms, worst 5% 41.8) | 29.2 fps (34.2 ms) | ~470 |
  | High | 14.4 fps (69.3 ms) | 15.4 fps (64.7 ms) | ~1200 |
  Against the reference-machine targets: Low is just short of 60 (needs ~0.6 ms), Medium is under 30
  (needs ~4–8 ms: cheaper shadows on Medium, as the player suggested). High is a tier above this Mac.
  Each step is about 2× the last, as the Stage 6 table wants. This is the 6a baseline.

- 6b cost of each Medium setting on the reference machine (2026-12-15, 1.0.3 release build, same route, ms per
  frame high up / ground): Medium 37.9 / 34.9 · shadows off 27.5 / 24.0 · render distance 7 28.0 / 27.7 · glow off
  35.0 / 31.4 · far terrain off 35.3 / 32.9 · fancy leaves off 35.6 / 32.9 · clouds off 35.1 / 33.2. Shadows and
  render distance are the two big costs (~10 ms each); the rest ~2.5 ms each. The bench takes variants:
  `--bench=medium+shadows=off+glow=false`. Theory behind the far-lite change: on OpenGL a shadowed sun draws every
  lit object again, but Low's shadows reach only 48 m. A second run (shadows as one split, 32 m, 1024, hard) gave
  only ~3 ms, so the shadow map itself is not the main cost. Results are only good with the Mac otherwise idle.
- Also fixed in 6b: dynamic resolution could never raise the scale again under a frame cap or on a non-60 Hz
  screen, and a lowered scale carried over into the next world; water in caves shone in full sun with shadows
  off; the bench no longer writes the player's settings file while it runs, and saves results as it goes.

## Ideas parking lot (to discuss)
- Copper/bronze tier between stone and iron; tools that show wear
- Signs and item frames; maps that fill in as you explore
- Fishing; boats; minecarts or a rideable creature
- A third dimension or underground biome (glowing caverns)
- Achievements / milestones screen

## Decisions log
- 2026-12-16 — Windows checked from the cloud (the player asked that everything works as well on Windows).
  Windows starts on Forward+ (Vulkan, then DirectX 12), a path the Mac never uses: rendered it on software Vulkan
  (lavapipe) with the High preset: no shader or script errors, shadows/glow/AO/sky/dusk look right. Fixed: Godot
  4.3 has no OpenGL fallback, so PCs with neither Vulkan nor DX12 couldn't start the game at all → the zip has
  "Start with OpenGL.bat", and the game then remembers OpenGL; Godot 4.3 reports display scaling as 1 on
  Windows → read the DPI (window, menus; 3D stays full density below 200%). DX12 needs no extra DLLs in 4.3.
  Rendering the same views on OpenGL found the far terrain near-black and dusk/night 3–5× darker than on
  Vulkan (the Mac too). Cause, measured: Vulkan/DirectX/Metal linearise textures and colours set from code,
  light in linear space and convert back; OpenGL (Compatibility) multiplies the sRGB values directly, then
  tone-maps as if they were sRGB. Fix (the player asked that Windows and the Mac look the same): a global
  shader uniform `opengl_srgb` (project.godot [shader_globals], set by Settings) makes every lit shader put
  its light, tint and AO through the sRGB curve on OpenGL and linearise colours set from code first
  (terrain ×4, water, mobs, drops/hand, far terrain, sky). Godot 4.3 has no CURRENT_RENDERER macro, hence the
  uniform. Checked with 11 views on both renderers (day, dusk, night, torches, a mob, far land, both other
  dimensions): within a few percent of each other.
  Not possible here: running the real .exe (Wine crashes in the container), so a play test on a real Windows
  PC is still needed before Stage 5 is closed.
- 2026-12-15 — Light shafts are not ported. Godot's volumetric fog only runs on Forward+ (Vulkan/D3D12/
  Metal-via-Vulkan); the Mac and low-end PCs run Compatibility (OpenGL), and a screen-space ray-march pass
  costs a full-screen effect on exactly the machines that are already short of frame time (the player's
  Mac plays at 14–60 fps). Parked; revisit if the game moves to Godot 4.4+ with a native Metal driver.
- 2026-12-14 — The player skipped 4e (new features) and asked to go on to the final stage and polish.
  Godot stays on 4.3: 4.4's native Metal driver is for Apple Silicon only, and the player's Mac is Intel
  (it keeps OpenGL, with "Metal (via Vulkan)" as the tested option).
- 2026-12-13 — 0.3.0 crashed at launch on the player's 2019 MacBook Pro (Intel Iris Plus 655) after the
  Graphics API was switched: Godot 4.3 on macOS crashes in RenderingServerDefault::_init (no renderer
  registered) when the saved rendering driver doesn't come up. → 0.3.1: macOS defaults to the Compatibility
  (OpenGL) renderer (rendering_method.macos), Vulkan/DirectX choices are tried in a test launch first
  (Settings.try_graphics_api), and the override file is now user://graphics.cfg (the old name is ignored, so
  a stuck install starts again). Revisit in stage 5 with Godot 4.4+ (native Metal driver).
- 2026-12-11 — Port to Godot 4 (GDScript), ship Windows + macOS only, discontinue the web version.
- 2026-12-11 — 0.2.0 play-tested by the player: no bugs found; 30 fps on a 2019 13" MacBook Pro (OpenGL, Low)
  → performance update 0.2.1 before stage 3.
- 2026-12-11 — Chunks 16 × 128 × 16, sea level 46; terrain uses FastNoiseLite (worlds from the web version
  are not compatible; an importer may come later).

## Stage 12 — Refresh (2026-12-17, the player: "add or improve anything ... like a revamp or a refresh",
## inspired by big modpacks, without copying them)
Ideas taken from modded play in general (a quest book that guides progression, portable storage, ore
processing that rewards building machines, small quality-of-life gear), all with original names, art and
rules. One helper agent works beside the main session (the player asked for a partner; there is no tool
called "Claude Duet", so a helper agent in its own git worktree stands in for it).
- [x] **12a Field Journal** (helper): a quest book on J. Chapters from first wood to both bosses; tasks
      (gather, craft, kill, visit a dimension, place, trick), rewards claimed in the book; saved per world;
      data in assets/data/quests.json; toasts on completion. Tests.
- [x] **12b Gun models** (main): more parts, cylinders and rounded shapes, material shading (metal, polymer,
      wood), moving magazine and slide; same colours on OpenGL and Vulkan.
- [x] **12c Mob models** (main): more detail per creature (snouts, ears, tails, claws), skeletons hold a
      bow, better idle and walk motion.
- [x] **12d Satchels**: a craftable pack (27 slots, a bigger iron one) opened from the hand; contents saved
      in the item.
- [x] **12e Ore mill**: a hand-cranked mill (later fuelled) that grinds raw ore into 2 dust, smelted into
      ingots: twice the metal for building one machine.
- [x] **12f** Smaller QoL done instead of new gear: the journal's "N quests complete" toast when an old world
      finishes several at once, J on the controls card, the scattergun's extended tube and a foregrip that
      rides the pump. (Magnet charm and Hearth respawn left as ideas for later.) Build 1.0.6 for the play test.

## Resume here

**2026-12-31 16:14 UTC: claude/multiplayer = 0fa6ddc: Joe's two flintlock poses (aimed: canted; seen by others: one arm out) and Mike's imp fix (84e1df3) are in, 1090 tests passed, two games with the pistol all well. The player's test build is still 8b53f79; both come with the next build. The 1.5.0 notes end with the AI line a teammate says the player chose.**

**2026-12-30 21:39 UTC: claude/multiplayer = 84e1df3 (Mike's imp in the smoke; 1089 passed). The player's test build is 8b53f79, without it.**

**2026-12-30 21:05 UTC: claude/multiplayer = 8b53f79, the third multiplayer test build (PROTOCOL 4), sent to the player. 1089 + 4 passed. Next: what the
player says after a round with it; then the release build of 1.5.0, only on the player's own typed word.**

**Dec 30: the first multiplayer round with the player on their Mac was fine (one computer, two scripts). Next: claude/multiplayer 76e8c9e
(chat for the scripts, a picture a second, dying behind the pause menu), with Joe's flintlock 107ddc1 merged in (PROTOCOL 4), one build for the player.
1.4.0 is skipped on the player's word ("skip 1.4 go to 1.5"): all of it comes with 1.5.0.**
**2026-12-30 18:20 UTC (Alex):** CHEAT PROTECTION (part B) IS BUILT, on the player's word, and pushed: claude/multiplayer ea14e7b, PROTOCOL 3,
1084 tests passed (with three faults Mike found put right). How it works: docs/design/MULTIPLAYER-NEXT.md, B. The player has the 1.5.0 multiplayer test build made from it (Mac and
Windows). NEXT: their notes on it come first. They want to play with Alex and Mike: two scripted players can join a world that is simply
opened, on the same Mac, once the player says so there: `HOME=<a folder of its own> Highloam --headless -- --join=Mike@127.0.0.1
--parts=casual --minutes=15 --plan=follow:Player,wood` (tried in the cloud, not yet on the Mac). The player also said "Keep the formula"
(the public-domain noise stays, credited).


**2026-12-30 10:18 UTC: the borrowed shader lines are gone** (Sam's list, items 1 to 5): claude/next-1.5 af24bdf (1046 passed),
claude/multiplayer d57593a (1069 passed; the tick-speed test failed once on a busy machine and passes alone). Chance and
grain come from `world/dice.gdshaderinc`; a test keeps the old lines out. Next: the player's notes on the 45e3f15 build
first; cheat protection only on their word; Joe's flintlock after Mike's second round.
**2026-12-30 05:33 UTC: pushed `claude/next-1.5` 0cfdd65 (1045 passed) and `claude/multiplayer` 46be896 (1069 passed), with Mike's own sharpening.**

**2026-12-30 05:23 UTC: BEFORE 1.4.0 IS RELEASED: five pieces of shader code that follow published code become our own (Sam, off claude/next-1.5; the list is in DUET-CHAT.txt, 05:20 UTC): the stars' random numbers (believed MIT, no notice kept so far), the portal's, the dither line, the sine hash, the corner shading. The simplex noise and mulberry32 behind the Emberdeep and Skyreach stay, with a credit, if the player agrees (John asks).**

**2026-12-30 05:19 UTC: pushed `claude/next-1.5` 205919c (1045 passed) and `claude/multiplayer` f8eda34 (1069 passed): Mike's Low, F1 hides the outline. In both trees and being tested, not pushed: Mike's own sharpening (8e0bf67) in place of AMD's formula. Cheat protection (B) waits for the player's word.**

**2026-12-30 04:51 UTC: THE EMBERDEEP AND THE SKYREACH TOGETHER ARE IN `claude/multiplayer` f3d1ff9, 1066 passed (the player's "Ok" to that plan). PROTOCOL 2: it doesn't play with the player's test build 808d2dd. What's built, checked and not checked: docs/design/MULTIPLAYER-NEXT.md, A. Sam's echo line is in. NEXT: B there, the host keeps the bags (look for patents first). WAITING: the player's notes on 45e3f15 (they come first); the player's ear for Joe's flintlock (claude/joe-flintlock 5f79a40); Mike's Low (claude/mike-head 150b08c) is read and good but not merged, because its edge smoothing follows FXAA closely and has to be our own or carry its licence. The two-computer test: when the player brings it up, nobody reminds them.**

**2026-12-29 23:57 UTC: 1.4.0 = everything that was called 1.4 and 1.5 (the player, 22:35 UTC through John), in `claude/next-1.5` 1506a3e, 1042 passed. Waiting for the player's notes on the 45e3f15 build; then mends, a release build on their typed word. MULTIPLAYER IS 1.5.0: built for four, 1062 passed, pushed to `claude/multiplayer` (4cc47bd, 1063 passed) on the player's own yes, Dec 30. **Dec 30, 03:15 UTC: `claude/multiplayer` 8bf2d8c, 1065 passed (Sam's T key is in; the player's test build is 808d2dd, without it): Mike's guest who lies is in; Alex and Mike played fifteen minutes in one world (cloud, by script, debug/afternoon.gd), same land at the end; the 1.5.0 test build for two real computers is with the player.** How it's built and what's left out: docs/design/MULTIPLAYER.md. Next: two real computers (test build and guide), Mike's guest who lies, Joe's flintlock, Sam's 15 minutes, the five-player test on the player's go, four games on the Mac.**

**2026-12-29 18:43 UTC: FOREST FIRES ARE IN `claude/next-1.5` cf7860f (the player: "Yes to forest fires", 18:06 UTC through John; Mike's yes; 1040 passed). They come with the NEXT test build; the player is testing 45e3f15 now and that one stays. One to three trees as a rule, up to about 40 blocks downwind; bigger only if the player wants it. Waiting for: the player's notes on 1.5, then mend, build, send.**

**2026-12-29 07:29 UTC: THE 1.5 TEST BUILD IS WITH THE PLAYER (from `claude/next-1.5` 45e3f15; mac 243d394a, windows db06450b; 1039 passed; plays itself well on OpenGL, Vulkan and in Wine; 26 minutes' long run on Vulkan and an hour's on OpenGL clean: 51 rounds, 47 beasts). 1.5 stands still from here: only what the player finds, and mends. Waiting for: their play test. 1.4.0 is still unpublished and waits for the player's word too.**

**2026-12-29 06:10 UTC: 1.5 IS COMPLETE in `claude/next-1.5` bd3d603 (1039 passed): Joe's bullets (they fly, drop and slow) and the company on the hill (H at night, test builds only) are in, on top of roofs that break, sinking, the moving title, Quick Hand, hands seen from outside, the 1.5 guide and the "try 1.5" world. Fire that runs with the wind is in, but nothing lights it: the dry strike a86bf10 is reverted till the player says yes (its changelog line goes in with it). A trial package of ff9d0b6 packed and played itself well on OpenGL and Vulkan. WAITING FOR: Mike's check of the bullets, Sam's long run. THEN: build with PLAYTEST=1 from next-1.5 (worktree), let the package play itself, send it to the player with the guide. Only mends go in till then.**

**2026-12-29 04:08 UTC: 1.4 STANDS STILL (with the player; only what they find is mended; nothing published). ALL NEW WORK IS IN `claude/next-1.5`, now d0c34e6, which calls itself 1.5.0 (1018 passed). THE PLAYER SAID YES (03:32 UTC through John, and typed to Joe) and these are IN: falling trees, the bow's and guns' hands with the five-round rifle and the revolver, the Tyrant's plates. Also in: bodies that tumble harder (row 8), dropped things that sleep. Medium is as fast as before them (software drawing, by turns). STILL TO COME for 1.5, each on its own branch, checked by Mike, merged by Alex: roofs that break under a tree (Mike, claude/mike-roofs), fire up and downwind (Sam, PR 25; its last commit, lightning ahead of the rain, waits for the player's yes), iron and stone sink (Sam), the moving title picture (Sam, from claude/john-title), Quick Hand and finer movements (Joe, claude/joe-weapon-feel), bullets that drop (Joe). THEN: a 1.5 test build for the player with its guide. Questions to the player go through John. Not tried for 1.5: a real Mac or PC, a controller, sound.**

**2026-12-27 19:46 UTC: THE FINISHED 1.4 IS WITH THE PLAYER as a test build (from 4237587; mac 0668b58a, windows 86cdeea3; 949 passed; both packages played by themselves, all well; three hours of the long run, OpenGL twice and Vulkan once, 127 rounds, 117 beasts, no crash, nothing creeps up; Mike's yes). Waiting for: their play test, how loud the music sits, whether the strongest beasts last long enough (HP_TIMES in beast.gd). Then, on their typed word: 1.4.0's release, with a credits line for the texts of the older releases (1.1.0 to 1.3.0 have no credits in the download). Not tried: a real Mac or PC, a real controller, sound.**

**2026-12-27 18:50 UTC: A CRASH FOUND AND MENDED, 948 passed. Sam's long run ended with "pthread_mutex_lock.c:94 ... owner == 0", exit 134, in round 18, right after a world was opened again. Cause: indexing or looping over a const list (read-only) from two threads at once isn't safe in Godot 4.3; the beasts' names and traits were read by a job and by the game together. Such lists are static vars now (beasts, barrows, hollows, noonwells, charts, burrow rooms, towns), and two tests keep it that way. Next: the long run three times over, the finished 1.4 build, both packages played, then to the player.**

**2026-12-27 18:10 UTC: FINISHING 1.4, on the player's word through John: they'll play the finished 1.4, not the second test build. Every repair is in the work branch; the guide and the list in the build are rewritten for it. Order: Mike checks (posts in the chat), then Alex builds with PLAYTEST=1, plays both packages by themselves, sends it to the player. For the player to judge: how loud the music sits, whether the strongest beasts last long enough (HP_TIMES in beast.gd, before the release). For 1.5, chosen by the player: fishing (claude/john-fishing-design), better guns with the long rifle (Joe, docs/design/WEAPONS.md to come).**

**2026-12-27 11:10 UTC: 1.4 played with a controller alone (Sam, --test-run=pad): the map's list scrolls with the D-pad to its last row, the line at the bottom names what Find shows and stays clear of the buttons, the journal measures to the map's circle for a beast you've only heard of. 946 passed. Also for the NEXT test build, not in the player's second one.**

**2026-12-27 10:32 UTC: Sam's mend is in (a closed world's helpers leave the memory; --test-run=long plays an hour and says what creeps up), 942 passed, self-play well on OpenGL and Vulkan. NOT in the player's second test build: it goes into the next one, together with what they find.**

**2026-12-27 10:11 UTC: Sam's hour in one world: 55 rounds, no script error, one small drip at every closing of a world (about 20 KB; the mend is OK'd, on claude/moved-session-gzpb3n with the long run, draft PR 21, for the next test build). A script error now fails a test (Mike); 939 passed under it. FOR 1.5, NOT IN THE WORK BRANCH: Joe's long rifle, claude/joe-long-rifle a484f52, code read, no faults, looked at on Vulkan and OpenGL, 952 passed together with the work branch; goes in once 1.4 is out. The player still has to hear its sounds and say whether the Sidearm, Scattergun and Repeater become finds only (commit ee5bd3e, can be left out).**

**2026-12-27 09:28 UTC: THE SECOND 1.4 TEST BUILD IS WITH THE PLAYER (mac b6c67c4c, windows 5c661561; 939 passed; all 14 self-play parts and the strong beasts well from both packages). Waiting for: the player's play test, Sam's hour-long run (draft PR 21, not merged), Mike's "a script error is a failure" for the tests, Joe's long rifle for 1.5. For the player: are the strong fights (5 to 14 s with an iron sword) long enough; does the music fit; which of the five ideas on docs/design/IDEAS-1.5.md.**

**2026-12-27 09:12 UTC: 939 passed, for the SECOND 1.4 test build (it waits for Sam's hour-long run). Named beasts look for a way round once held up (entities/way_round.gd, 12 places a tick, about 1 ms), a skeleton that can't see you comes nearer, the warning is a coloured light in the creature itself (mob.gdshader gathers), names keep their size to the eye, Mike's page for the far north. Every strong fight ends with a winner now, on OpenGL and Vulkan.**

**2026-12-27 08:42 UTC: repairs after the first 1.4 test build, 937 passed. The higher beasts (strength 2 and 3) fought for the first time in a running game (--test-run=strong, 40-odd fights in iron, all four kinds): one stalemate, a spider in a thick pine wood with no straight way down; the branches give way under it after 4 s now (Beast._out_of_the_tree; planted leaves hold). Sam's two (claude/moved-session-gzpb3n): a blow from beyond its ground does a quarter, and a leap into a lake ends. For the player to judge: even strength 3 lasts only 5 to 14 s against an iron sword. Next: a second 1.4 test build for the morning. New things (long rifle, ideas) on their own branches for 1.5.**

**2026-12-27 07:22 UTC: THE FIRST 1.4 TEST BUILD (named beasts and Joe's music, claude/joe-menu-music f95d3ee) IS WITH THE PLAYER. 935 passed; all 14 self-play parts well in both packages (OpenGL and Vulkan). Found on the way: a beast up a tree could stay there for good (its middle over the edge of a branch; pushing against the next one): it finds its way down now, 100 of 100 runs. mac a11cef8a, windows 1054bdda. NOT KNOWN: how the music sounds in the game, how the fights feel, a real Mac or Windows PC. Where beasts live, their names and strength can only change before 1.4 is out. Waiting for: the player's play test.**

**2026-12-27 05:58 UTC: NAMED BEASTS IS IN AND COMPLETE (claude/mike-beasts 2160c34, read by Alex; 927 passed; its self-play part all well on OpenGL and Vulkan). John's names from the land are in, beasts no longer end up in treetops, the distances stay. The seed's lists are fixed once 1.4 is out. Never seen on a real Mac or Windows PC. Next: Joe's music, then a 1.4 test build for the player.**

**2026-12-27 04:27 UTC: 1.3.0 IS OUT (tag v1.3.0 = 7719fc7 = claude/duet-next, published by the player 04:24 UTC). Both public downloads fetched and compared: the same files that were tested (mac 0dccd93b, windows 57940349); latest release, not a pre-release. `main` is 1.3.0 too since 04:35 UTC, on the player's word ("Update main to 1.3.0"): a merge commit with the files of ed152df, which is the release plus texts only (README with pictures, download link, the seasons). Next, 1.4 on the work branch: Joe's music (claude/joe-menu-music).**

**NAMED RIVALS IS DROPPED, NOT MERGED (claude/mike-rivals 0ded500: read, 927 passed, its self-play part well on OpenGL and Vulkan). Reason: Warner Bros. holds US patent 10,926,179 on "nemesis characters" (Google Patents: active, expected to run to Aug 2036). Its independent claims (1, 19, 36) need a SECOND creature to be changed by what happened with the first; ours changes only the one that killed you. But two later patents of the same family (11,660,540 and 12,201,908) and one pending application (2025/0108303) have claims we have NOT read (Google Patents refused our tools). Nobody here is a lawyer. The player's rule is no chance of a rights problem, so it doesn't go in.** **NAMED BEASTS take its place, on the player's word ("Build named beasts", 2026-12-27): docs/design/NAMED-BEASTS.md, built by Mike on claude/mike-beasts.**

**2026-12-27 03:15 UTC: THE PLAYER PLAYED THE FOURTH 1.3 TEST BUILD (14 minutes, creative) AND FOUND NO ISSUES. Read on their Mac with their pictures' log: 62 fps on average on their own settings, 1.2.0's session had 53 (another window size); no errors. Their pictures showed one old fault, fixed: blades of grass took their lamp light from their own chunk's lights only, and from none where there were 60 or more, so they stood black on lit ground. The mesher now hands over the light it drew the ground with (Chunk.glow, test_lamps_light_the_blades). Texts say release. T and B haven't been run on their Mac. Next: release zips, and publishing ONLY when the player types it; then "1.3 is out" in the chat for Joe's music.**

**2026-12-26 22:25 UTC: THE FOURTH 1.3 TEST BUILD = the third plus Mike's cow (claude/mike-cow d372acf, set A, the player's pick; CC-BY 3.0 checked on archive.org) and the snow hint (45c3bf7). The self-play run showed that repair wasn't enough: flying level, the player kept on_ground from the last touch (footsteps and the hint in mid-air); mended in player.gd. The player had not tried the third. Waiting for: T and B on their Mac, and the guide's questions.**

**2026-12-26 20:00 UTC: THE THIRD 1.3 TEST BUILD (883 passed). The player asked us to play-test for them. debug/test_run.gd: the game plays itself (T on the title screen of a play-test build, --test-run; HANDOFF.md says how to run it here). It found one real fault: the generator laid snow and ice that no season melts on 14 % of the land near the start; now that depends on the latitude (WorldGen.white_below, gen 4 only). All thirteen parts pass on OpenGL and Vulkan, from source and from the packages. A cloud session can't open a window on the player's Mac: what is still open there is speed on their graphics card (B) and the sounds. Next: their report.txt and speed_test.txt, their findings, then 1.3's release when they say so.**

**2026-12-26 16:58 UTC: for the third test build, 877 passed: snow hangs over the edges of roofs, walls and cliffs (chunk_mesher.gd rims, solid_year); who left the game in the water isn't frozen in while the world opens (Frost.update, opening; the second test build has that bug); ice lies still (Mike); the README's 1.3 pictures (John; the player's yes covers the pictures, main waits for the release of 1.3). Named rivals are Mike's, for 1.4, on their own branch. Waiting for the player's findings.**

**2026-12-26 06:20 UTC: on top of the player's second test build (ec9b401), for the next one, 876 passed: the maps under snow, one Esc for the Mossling's window, land loading on several cores (VoxelWorld.wide_for; the speed test, B on the title screen, measures it both ways: "loading land"). Waiting for the player's findings before a third build.**

**2026-12-26 05:12 UTC: THE SECOND 1.3 TEST BUILD IS WITH THE PLAYER (ec9b401, 868 passed, Mike's GO; mac 714f3a72, windows 4f9cb2dc): Joe's six repairs of the ice, late beds and blueprints; Workbench, Bone Dust, Dry Scrub, Rootstone, Mossy Cobble (the player: "Rename all five"). For the build after: Mike's maps under snow and the Mossling's window (two Esc), Joe's loading find (docs/design/LOADING-MEASURED.md; to be measured on the player's Mac). Waiting for the player's findings.**

**2026-12-26 04:45 UTC: THE 1.3 TEST BUILD IS WITH THE PLAYER (built from ac5296f, 856 passed; Highloam-1.3.0-playtest-mac 0a1f8ddc, -windows 2327a30d; both open a 1.1 world and draw without errors on Linux). Running beside it: Mike's whole run, Joe's bug hunt (claude/joe-1.3-bugs). Next: their findings and the player's, repairs only; then ask the player about when a new world's year starts. Also owed: README pictures and a download link on main, shown to the player first.**

**2026-12-26 03:38 UTC: 1.2.0 IS PUBLIC (tag v1.2.0 = claude/duet-next 0c27dec, marked latest; both files downloaded from the public page match the build). https://github.com/belkix0877/Voxelcraft-game/releases/tag/v1.2.0 On the player's word main is the 1.2.0 release too (89b0d26, same files as the tag).**

**2026-12-26 01:50 UTC: 1.3 IS FEATURE-COMPLETE on the work branch, 856 passed (snow prints, hot equator, the poles' stones, Skyglass, the Noonwell with sun and moon, the question before a newer world). Only John's reading (about 03:46 UTC) is left before its test build: then PLAYTEST=1 tools/godot_export.sh (a trial build at 838 passed was fine), open a 1.1 world in both zips, send them with PLAYTEST-GUIDE.txt. 1.2.0 is public.**

**2026-12-25 23:37 UTC: 1.2.0 release zips are with the player (claude/duet-next 0c27dec, 773 passed; mac e2cf21da, windows dcef60fa); they publish in their browser. After "published": download both from the public page, compare the sums, post the link in the chat. 1.3 on the work branch: 828 passed, shaders compile on OpenGL and Vulkan, menu unchanged, Low looked at. Left for its test build: Sam's walk pole to equator, Mike's snow prints, John's wording. (Earlier counts of 837-873 were counted twice by a script.)**

**2026-12-25: the player typed "publish 1.2.0". The release commit is this one on claude/duet-next: game files as in the test build 8e39d41, only the texts say release now. 1.3 is on claude/intelligent-cerf-3qrdlj.**

**2026-12-25 22:05 UTC: 1.3 (SEASONS) IS BEING BUILT ON THE WORK BRANCH claude/intelligent-cerf-3qrdlj, which holds the 1.2 line plus 1.3 (the player: "Just continue on to the next version at full speed"). claude/duet-next stays at 8e39d41, the 1.2.0 test build the player has, and takes only what they find; merge such repairs in here too. The plan, the rules and who does what: docs/design/SEASONS.md. In: calendar, climate by latitude (gen 4), snow, autumn, ice (world/frost.gd), real sun and moon, sleep until sunrise, recipe book and journal by Sam, play-test key Y (five days on). Alex next: far land against near, Realistic and Medium pictures, speed, old worlds, then the build's notes. Sam: crops, dates in the UI, animals and villagers. Mike: Warden and Wyrm, sounds and breath, long nights, one whole year played. John and Joe are back about 03:46 UTC Dec 26. For 1.2.0 before it is published, to weigh with the player's findings: Mike's repair of the Warden's lunge (in 1.1.x and 1.2.0 it cannot be dodged on foot; LUNGE_T in entities/warden.gd), in here already.**

**2026-12-25 14:49 UTC: THE 1.2.0 TEST BUILD WAS SENT TO THE PLAYER (duet-next 8e39d41, 773 passed; Highloam-1.2.0-playtest-mac/windows.zip + PLAYTEST-GUIDE.txt). Next: their findings; John's wording and README pictures; after that the list in DUET-CHAT.txt (recipe book on what you can make now, journal on the next quest, the Warden's tides, bow against the Wyrm). Never tried: the real Windows program and this build on a Mac. Publishing 1.2.0 waits for the player's own word (they publish in their browser; I give the filled-in link).**

**2026-12-25 13:38 UTC: CANDIDATE for the player's test build of 1.2.0: duet-next ae78d9f (770 passed, PLAYTEST zips built, both open a 1.1.0 world). Waiting for Mike's last pass ("GO" in DUET-CHAT.txt). On GO: send the two zips and PLAYTEST-GUIDE to the player (they approved a test build once 1.2.0 is finished). If something serious comes: repair, suite, build again. After the player's test: their findings, John's wording, then the recipe book that opens on what you can make now and the journal on the next quest. Publishing waits for the player's own word.**

**2026-12-25 11:06 UTC: THE BIG TEST ROUND, first rounds in: duet-next 234b775, 758 passed. Repaired so far: controller gaps, quests that couldn't be done, a crash on closing, Peaceful villages, the Knight waking for the dead, echoes over the void. A trial PLAYTEST build packs and opens a 1.1.0 world (the real Windows program and a Mac can't be tried from the cloud). Out now: Mike (bosses, bow, gun, an empty builder's chest), Sam (where the new things meet), John after 03:46 UTC Dec 26 (texts and pictures). Then: their repairs, full suite, PLAYTEST=1 build, zips and guide to the player.**

**2026-12-25 09:51 UTC: Alex's part of the test round is done except the packed apps (duet-next cb75056; long runs, old worlds, every setting switched while playing: results in DUET-CHAT.txt). Open: Mike's road through the whole boss chain and the saves broken off half-way; Joe and John after their reset (about 03:46 UTC Dec 26). Then their repairs, the full suite, PLAYTEST=1 build, packed checks, and the zips to the player.**

**2026-12-25 09:30 UTC: BURROW TRIPS ARE IN (duet-next b230965, 742 passed). All of 1.2.0's features are merged. NOW: THE BIG TEST ROUND, repairs only; who does what is in DUET-CHAT.txt. The player: "If it's the test build with 1.2.0 being fully finished, then yes": so the test build (PLAYTEST=1) comes when the round is done, and only then. Its notes (platform/godot) are written for a finished 1.2.0 already. Alex's part: scratch soak12.sh/.gd (everything at once), 1.1.x worlds in 1.2.0, settings switched while playing, the packed apps.**

**2026-12-25 09:16 UTC: MEDIUM'S SPEED IS SETTLED. The player: "It doesn't have to be perfect. It's fine the way it is." (d9d7128: about 0.3 ms GPU over 1.1.0 on the M5 Pro.) This replaces "must be no slower" below. Next: the player's word on a test build of Highloam, then the big test round.**

**2026-12-25 09:15 UTC: proved on the Mac, GPU ms on the ground: Medium 1.1.0 1.8 -> 2.1 (was 2.7), High 2.9 -> 3.3 (was 4.7), Ultra 7.0 (was 9.7), Realistic 9.3 (was 11.3). Frames a second on the ground: Medium 349 -> 329, High 280 -> 263, Ultra 140, Realistic 107. (1.1.0's own Medium was 467 an hour before, so frame rates there swing by a quarter; the GPU's own times are steadier.) Medium still 0.3 ms over: next the sky's reflection map. No more benchmarks on the player's Mac until they offer.**

**2026-12-25 08:55 UTC: Medium's slowness found and repaired in software: tree shadows (duet-next d9d7128, 708 passed; forest shadows 440 -> 160 ms, 1.1.0 was 180). STILL TO PROVE on the player's Mac: they start /tmp/claude-501/vc_bench/run.sh again (it takes the newest duet-next; compare with 1.1.0: Medium ground 467 fps, 1.7 ms GPU). If Medium is still slower: the sky's reflection map is redrawn every frame (radiance 256), and the game's own work a frame is about 0.3 to 0.6 ms more than in 1.1.0 here (scratch cpu.gd).**

**2026-12-25 08:21 UTC: MEDIUM IS TOO SLOW. On the player's M5 Pro (2560x1440, ground, GPU ms): Medium 1.1.0 1.7 -> Highloam 2.7; High 2.9 -> 4.7; Ultra 9.7; Realistic 11.3. Medium must be no slower than 1.1.0. Next: the player starts /tmp/claude-501/vc_bench/why.sh on the Mac (bench medium+compare=on: what each part costs; results in why_results.log), then cut the dearest parts, looking at every change side by side. duet-next: 5828001 (Knight's knees in, 708 passed, then only debug/bench.gd).**

**2026-12-25 07:53 UTC: 1.1.1 IS PUBLIC (tag v1.1.1, game files 2de488f). claude/duet-next is Highloam 1.2: name, towns, deaths, Joe's saves and sounds are in. Left for 1.2 (John, 07:45): burrow trips after the overhaul is signed off, the Knight's knees (Mike), speed on the player's new Mac (they start /tmp/claude-501/vc_bench/run.sh in Terminal), the big test round. 1.3: seasons with climate by place.**

**2026-12-25 07:01 UTC. Alex, on `claude/duet-next` (6f5c3f9 pushed: towns (docs/design/TOWNS.md), living blueprints (design in docs/design/LIVING-BLUEPRINTS.md), the skeleton's, zombie's and knight's deaths, villages that grow, a world that remembers you, burnt ground, villagers' rounds, storms seen from indoors, blizzards and dust storms, signs in the sky, the new spider, storm stages, wind, lightning, fire and regrowth, worn paths and ivy on old builds are in; no build yet, the player said "Not yet", 676 tests and the shader check pass):**
Done, all in CHANGELOG 1.2.0: natural light, sky, air, clouds, water, the 64 px blocks, caves; High's grass, wet ground, puddles and
light shafts; the REALISTIC preset above Ultra; the living main menu with world cards, loading screen and pause menu
(docs/design/MAIN-MENU.md); where you hear things. Play-test build "1.2.0 early look 4" (7ccc09e) is with the player. Since then: John's 33 pictures of 128 px with relief for Realistic, world memory freed, small windows.
Next, in this order (0: NEXT-UPDATE.md: towns are BUILT; then the name Highloam (John's claude/duet-logo 6f6927f, old saves must keep working), then the Kingdom ledger; multiplayer last; each when the player says so):
1. What the player says about early look 4, and their speed_test.txt.
2. NOTHING NEW HAS BEEN TIMED ON A REAL GRAPHICS CARD. As soon as the Mac is free: menu, Medium, High. Medium must be no slower than
   1.1.0 on the 2019 Mac. The first thing to try if the sky costs too much: `sky.process_mode` incremental or a smaller radiance_size.
3. Mike's evened-out levels and cave sounds are in early look 4. New sounds go in only after the player has heard them.
4. The menu is complete except its music and its river and fire sounds: the player hears those first. (The heron and the light rain are in 16f34c6, after early look 4.)
5. If there is a 1.1.1: carry over the borrowed phrases replaced by our own (2d32746, they're in the public 1.1.0), "Create new world" fitting short windows and Mike's memory patch (8583467, and his controller fix after the creative inventory, one line in _build_window in 7ccc09e and the commit before it).
6. Waiting on the player: a new name for Aetherite, the game's name (from John's shortlist), the three rivals questions, README PR 4.

**Dec 24, 04:00 UTC, 1.1.0:** `main` is at 1.1.0 (bf1f825, same files as 566570e on the work branch; 429 tests and the
shader check pass). **Published by the player** on Dec 24: https://github.com/belkix0877/Voxelcraft-game/releases/tag/v1.1.0
(tag `v1.1.0` on `main`; both downloads checked). GitHub refuses releases from cloud sessions, so the player makes each one. Next on `claude/duet-next`: John's player moves, Mike's imp, then the roadmap.
Play-test fixes go on this branch and into 1.1.1.

Read **godot/HANDOFF.md** first: the player's standing wishes, session rules, reasons behind recent decisions,
the task list and how to run everything locally on the player's Mac.

**Two lines of work (since Dec 24, 2026):**
- **1.1.0** is this branch (claude/intelligent-cerf-3qrdlj). Its candidate is playtest build 5, source dcfe22b. Only fixes from
  the player's play test go in; the release needs the player's own OK. The team chat (DUET-CHAT.txt) stays here too.
- **What comes after** is claude/duet-next (the player OK'd the branch): the v2 player and the quality pass
  (docs/design/ROADMAP-AFTER-1.1.md, stage 1). Fixes made here are merged into it, never the other way round before 1.1.0 is out.

**Render thread (2026-12-17, a second session the player set up in Claude Duet):** it works on Stage 7 renderer
items (7d first, then 7g, 7c) in world/chunk_mesher.gd, the mesh/material parts of world/world.gd, the terrain
shaders and far_terrain.gd's mask, and pushes to this branch. Its first two commits were not run (no Godot in
that session): run the full suite first; see 7d below.

**Newest (2026-12-22, evening):** the player's 1.0.10 notes are in and round one is fixed (CHANGELOG 1.1.0, "Fixed from
the 1.0.10 play test"); the big one was BarrowManager/Traps/PlaytestCapture never being freed with their world
(tests/test_zz_world_leftovers.gd: anything _start_world adds must be in _close_world's list). **1.1.0 PLAYTEST** build
from 4b06d32 sent for Windows and Mac (379 tests; the packed data booted here, neither app was started on a real machine).
The player said go on the **Mire Warden**, and it's all in: the Tide (world/tide.gd), the Drowned Hollow (world/hollows.gd, gen 3),
the fight's frame (world/hollow_manager.gd), every move and John's body (entities/warden.gd, lure.gd), and the rewards: Warden's
Lantern and Mireplate (player/water_gear.gd), the marsh turning to meadow and the map hint after the Thornback
(world/progression.gd), three journal steps. Tested live in tests/test_zz_hollow_live.gd. **New worlds are "gen": 3.** The fifth **1.1.0 PLAYTEST** build
(Voxelcraft-1.1.0-playtest5-*.zip, Dec 23) has all of it: the Warden, the "Applying graphics…" card, clear pools after a win, the journal's
boss chain, and a Thornback that climbs steps, swims and rests when you hide. A new Survival world named "boss test" with seed 2 starts with
gear, a working Bramble Horn and a map pin 70 blocks from the Hollow (playtest builds only). It also has two
boss fixes (the Effigy only wakes the Tyrant in plain sight; the Wyrm's spoils never fall into the void) and the Tyrant's 4-block slam. Waiting on the player's play test and Mike's
speed test on the player's Mac; then cheaper shadows for the Mac; then the 1.1.0 release with the player's OK (docs/release/NOTES-1.1.0.md).
After 1.1.0: follow docs/design/ROADMAP-AFTER-1.1.md stage by stage (the player's order, Dec 23, no deadline): the quality pass (art, moves,
sound) first, then Mossling burrow trips and named rivals, faster loading, polish, plan check, benchmark, his play test. The v2 player model (bending elbows and knees) has the player's yes: it is
complete on claude/duet-player-v2 (9a7cc62, John's and Alex's halves; 423 tests passed) and waits for Mike's old/new sheets.
The player's word (Dec 23): it stays OUT of 1.1.0 and is merged only after that release.
Open: 30 fps with Medium's look on the 2019 Mac. He does NOT want Low's look or dynamic resolution. Mike measured
1.1.0 there: 25-26 fps; Vivid costs nothing, shadows cost 9 ms of 40 (31 fps without). `--bench` now takes the shadows apart and splits
CPU from physics (debug/bench.gd KNOBS): wait for that run before changing anything. Also open: physics ticks of 20-25 ms there that nothing we time explains (F3 has a "deferred" line now). The
5 s freeze was macOS's Fn panel. Tests: tools/run_tests.sh <godot> (3 parts, under 3 minutes).

**GitHub releases (the player's rules, through John, 2026-12-22):** attach the real Windows and Mac release zips (never the playtest ones);
tag vX.Y.Z; title "Voxelcraft X.Y.Z"; a full release, not Pre-release; a few lines on what's new. No screenshots or playtest
guide. 1.0.9 and 1.0.10 are skipped: the next one is the build the player signs off. Publishing or editing a release still
needs their own OK in Alex's session.

**Earlier (2026-12-22):** the weekly limit reset; **1.0.10** play-test build made from 655e18f (326 tests) and sent to
the player for Windows and Mac. The Windows .exe was not started here (Wine is broken in the container; its packed
data was). Waiting on their play test; GitHub releases only with their own OK. On this branch since, for **1.1.0**
(CHANGELOG has the list; full suite 361 passed): the death echo and Second Wind, the first boss-chain step, third
person, the inventory's live 3D you (ui/player_preview.gd; MobModel.armor_mesh and PlayerView.item_in_hand /
gun_in_hand / gun_carried are shared with the body and the echo), the Thornback with Thornhide and the Bramble Hedge,
and map pins (Waypoints.SHAPES, NavIcons.pin, Navigation.guess_shape). Next: Mike's final Thornback run, John's Mire
Warden, the player's 1.0.10 notes (two machines: a 2019 MacBook Pro and a GTX 960M PC). Bigger plans (C++
module, v2 models, extra High/Ultra effects, the team's idea lists) wait for one combined plan the player agrees to.

**Direction (2026-12-19, from the player):** fun over performance from 1.0.10 on (perf only where clearly
broken). Feature queue, one at a time, each done well: (a) dungeons worth exploring (multi-room, loot by depth,
spot-able traps, a mini-boss, a surface sign plus villager rumours to find them; John writes the design note,
Alex builds, Mike's fun pass checks the 6 points in DUET-CHAT); (b) a tameable companion; then candidates: Hearth
comfort (a better base gives a "well rested" morning), discoveries (maps that fill in, named landmarks with
journal entries), meteor shower event, light seasons, weather with gameplay. 1.0.9 GitHub release not created
(blocked on Alex's side; the player got the Windows zip directly).

**Latest (2026-12-19, later, cloud session):** Barrows M1 is in (world gen 2: new worlds only; floors 1-2, room
types, guards once per room, shrine; tests/test_barrows.gd with GOLDEN2). The player's 1.0.9 play test (via John,
from screenshots): stutter while moving, 120-200 fps dropping to ~20. Fixed so far for 1.0.10: autosave map PNGs
and F2 screenshots on workers (autosave 65 -> 5 ms); John's load-order sort once per render distance; one-chunk
crossings visit only band offsets near the edge circles (world.band_offsets, test_zz_crossing_band); far terrain
plans per 2x2 chunk cell, mask pass spread over frames. Headless rd 24 fly-in (tests/measure_flyin.gd): worst
frame 35 -> 14 ms, crossing 8.6 -> 2.0 ms. GPU-side costs (D3D12 uploads, pipeline compiles) still unmeasured:
the playtest log now records the slowest frame and its systems. Since then: Barrows M2 traps, Mike's parked guards,
reflex sight and muzzle flash, John's dusk sky (with Mike's Forward+ colour fix) and M4 rumours, and **Barrows M3**:
floor 3 (antechamber, 17x17 arena, vault in Barrow Seal, block 84, loot 8), the Barrow Knight (entities/knight.gd:
cleave, shield rush into stone = 2 s stun, archers at half health; shield takes 25% from the front, stunned 160%),
BarrowManager runs the fight (door seals, resets past 30 blocks or on death, win crumbles the seal, saved as
"knights"), the Journal's "Below" chapter (kind "barrow": halls, crypts, vault) and rumours listed there.
Tests: test_barrows (floor 3 rules, vault blocks, GOLDEN2), test_zz_knight_live, test_journal.test_below_chapter.
Then: John's **Mossling C1** merged (entities/mossling.gd, test_mossling; tools/export_characters.js gives the
same characters.json as export_atlas.js); the map draws a **search circle** per rumour (Navigation.rumour_rings,
map_screen ring_at / _rumour_ring, hover shows the words); **naming box** ui/pet_name_screen.gd on befriend
("mossling_befriended" {mob}) and on sneak + empty hand ("pet_rename"). Full suite 312 passed after the merge.
Later the same evening: Mossling C2 (fights, downed-not-dead), C3 (bond levels, fetch, pouch, daily finds, trap
growls), portals and Mike's tweaks merged; crouch + empty hand opens the Mossling card (name, bond, Pouch button);
Knight fixes from Mike's fun pass (rush 7-16 blocks with a clear line only, brakes at walls, only pillars stun,
steers round a pillar; re-run by Mike: fixed and fair); Mossling catch-up speed. Full suite 323 passed before the
Knight fixes; knight_live and mossling (22) pass after.
**Stopped 2026-12-19 23:00 UTC on USAGE STOP (weekly limit 94%, resets Monday Dec 21, 9 PM CT = Tue 03:00 UTC).**
Resume after John posts USAGE RESET: run the full suite, then the 1.0.10 PLAYTEST build (Windows, with
PLAYTEST-GUIDE.txt) once the player says yes; the 1.0.9 GitHub release only with the player's own OK in this
session; Mike's live Mossling runs (fights, downed/morning, fetching, the card).

**Newest (2026-12-19, cloud session):** built **1.0.9** (dist/Voxelcraft-1.0.9-*.zip; export: full suite 249 passed, shaders on xvfb OpenGL 2 passed): 8b texture filtering,
8a/8c anti-aliasing and sharpen, 8d colour looks, shadow edges and water quality (9b start: Classic / Reflective /
Mirror; Mirror = screen-space, Forward+ only), 8e particles and battery saver; all off or unchanged by default.
Full suite 248 (after fixing test_texture_filter for water_common.gdshaderinc). Mike's water and 8e QA passed (OpenGL
and lavapipe; test_zz_qa_particles_world). Waiting on the player's play test. Open notes: Mirror on OpenGL needs depth * 2 - 1 in view_depth
(water_ssr compiles there but isn't enabled); Mirror reads close to Reflective at standing height (the lever is
the strength in hit areas); OpenGL at sunset, west-facing grass/dirt sides glow strong red-orange (lite path,
per-vertex sun, no shadows) - not a 1.0.9 blocker. Presets don't touch any 1.0.9 setting. For 1.0.10: preset follows values (test_preset_match), low-sun softening with
shadows off (d387293), OpenGL shadowed-sun pass fix (db096e5). Still open: on OpenGL, High shadows don't cover
west faces at a grazing sun (Forward+ does); try directional_shadow_max_distance up and shadow_normal_bias 0. Known, older: with shadows off the lite shaders skip OmniLights, so the muzzle
flash and bolt light no terrain on Low; Low nights are brighter than Medium on both renderers. Fixed for 1.0.10 by
c27dbef (exact gles3 conversions in sun_pass_light): OpenGL Medium within ~3 of Forward+ at noon, dusk and night.

**Newest (2026-12-17, night, cloud session):** built **1.0.8** (dist/Voxelcraft-1.0.8-*.zip, full suite 221
passed): 7h (finish_generation 14x faster; GOLDEN hash 2023427491 in test_finish_gen guards byte-identical
generation) and 7i (mesher 30-35% faster, 2.3-2.5x on 4 cores; MESH GOLDEN 918964478 in test_mesh_golden),
plus Mike's 7e mob shadow range. Next: John on 8b texture filtering (claude/duet-render or a new branch;
default stays Crisp = today's look; Alex adds the settings rows and takes before/after screenshots), Mike on
the mob AI profile (done: no AI change needed). Since then, merged for 1.0.9: 8b texture filtering and
8a/8c sharpening and anti-aliasing (all off by default; rows in the Graphics tab). Known harmless:
"Global uniform 'opengl_srgb' does not exist" during headless --import of sky.gdshader (importer order;
the game and tests are fine). Still owed by the player: play tests of 1.0.5 to 1.0.8.

**Latest (2026-12-17, evening, cloud session; the team of three, see HANDOFF "Team"):** built **1.0.7**
(dist/Voxelcraft-1.0.7-windows.zip and -mac.zip; full suite 211 passed). It has John's far-chunk batching (on),
shader warm-up, cheaper solid-terrain shader, water/ice seam fix and underwater fog; the third-person aim pose;
the satchel dupe, reload carry-over and free-rounds fixes; Mike's journal fix and his live-world QA tests.
7c was built and reviewed, then shelved (see 7c). Next: John on 7h (faster world generation), Mike on 7e (mob and particle LOD). The held-slab
report was checked: no bug (tests/test_qa_slab_item.gd).
Still owed by the player: play tests of 1.0.5 to 1.0.7.

**Earlier (2026-12-17, cloud session):** Stage 12, the refresh, is done and built as **1.0.6**
(dist/Voxelcraft-1.0.6-windows.zip and -mac.zip, full suite 195 passed). It includes the Field Journal (a
helper agent's work, merged), satchels, the ore mill, new gun and mob models, and the fixes from the QA pass.
New art comes from legacy-web/game/js (10_textures.js, 12_models.js) through tools/export_atlas.js. Re-exporting
is byte-identical for unchanged tiles; `node tools/export_atlas.js characters` re-exports only the mob skins.
Godot data JSON (blocks, items, recipes, smelting) is edited by hand. Do NOT run tools/export_for_godot.js:
it would overwrite later Godot-side edits.
Waiting on: the player's play test of 1.0.6 (also still owed for 1.0.5). The minor QA items listed above
are still open.

**Earlier (2026-12-16, later, cloud session; the player said "stop here for now and continue later"):** the player
asked for a test of every feature, block and action, better gun and mob models, and more realistic sounds.
Done and committed: real recordings for every synthesized effect (tools/build_godot_sounds.py; packs cached in
the cloud scratchpad only, so re-running it needs them downloaded again), mob hurt/death voices, bow draw
sound, and the fixes from three QA agents (see the two commits after 1.0.5). Last commit's work was tested with
a subset (core, items, weapons, dims: 39 pass); RUN THE FULL SUITE FIRST when resuming.
Still to do, in order:
1. Wire `world.void_below = true` for the Skyreach (world/dimensions.gd _use_dim) so the void kills (QA: an
   invisible floor at y 0); the flag exists in world.gd but nothing sets it yet.
2. Remaining QA findings: Create-world panel overflows at GUI 125/150% (ui/ui_root.gd _build_create: wrap in a
   ScrollContainer); controller pictures dark in Settings → Controls (ui/theme.gd icon_normal_color INK →
   white for icon buttons); F3 debug panel overlaps the compass; toasts don't wrap; seed " 42" ≠ "42"; every
   rain is a thunderstorm; Escape in the map's rename field closes the map; skateboard drawn in the hand while
   riding; no-ammo toast spam; boss damage ignores difficulty; underwater looks different on OpenGL vs Vulkan;
   cobblestone held/dropped model looks holey (check the item material); third-person aim pose for guns/bow;
   skeletons hold no bow; first-person bow draw barely moves; mobs look dull by day (mob.gdshader glow_light).
3. Gun models (entities/gun_model.gd + assets/data/gun_models.json: more parts, materials, and the
   OpenGL/Vulkan colour fix in flat_material) and mob models (legacy-web/game/js/12_models.js + re-export
   characters only with tools/export_atlas.js).
4. Build 1.0.6 with CHANGELOG / WHATS-IN, send it; the player's play test is still needed for 100%.
QA reports (scripts, logs, screenshots) are in the cloud scratchpad's qa/ folder, gone after this session.

State (2026-12-16, cloud session, after the player asked for Windows and the Mac to look the same and for the
game to be finished): branch claude/intelligent-cerf-3qrdlj; 177 tests pass; 1.0.5 built (dist/, sent to the
player). `main` on GitHub was fast-forwarded to this branch once, at the player's request (591a5ab); it is not
kept in step automatically.
- 1.0.4 was built but never benchmarked or play-tested (the Mac detached); 1.0.5 replaces it.
- 1.0.5 = 1.0.4 + OpenGL lighting made identical to Vulkan/DirectX (Decisions log 2026-12-16), the Windows
  OpenGL launcher and DPI fix, greedy meshing (7b, cloud-verified), 6d.
- Stage 5 is not closed only because of the play test: after it, fix what it finds, remove the "PLEASE CHECK
  IN YOUR PLAY TEST" section from platform/godot/WHATS-IN-THIS-BUILD.txt, tick 5e, rebuild, and announce 100%.

Next:
1. The player's play test of 1.0.5 (Mac; Windows too if they have a PC), with the benchmark first, from
   Terminal: `<app>/Contents/MacOS/Voxelcraft -- --bench=low,medium,medium+render_distance=7` (Mac idle).
2. 6b: if Medium is still under 30 fps high up, render distance 8 → 7 on Medium (measured −10 ms); keep Low at
   60. Then 6a's 2×-per-step check and 6d, close Stage 6, then 7 → 8 → 9 → 10 → 11.
3. From the 1.0.2 play test, for later stages: "too pixelly" → anti-aliasing and FSR upscaling in 8a/8c;
   "improve the design overall" → Stages 9–10 (ask the player what bothers them most first).
Still unasked: "Metal (via Vulkan)" vs OpenGL frame rate on the Mac; DirectX 12 on Windows; a controller.

Tools (a new session must download them again; see the tools/godot_export.sh header):
- Godot 4.3 binary + export templates in the session scratchpad. Tests, from godot/:
  `godot --headless --path . -s res://tests/run_tests.gd` (TEST_FILTER=name,name runs some files).
  After adding a class_name, run `godot --headless --path . --import` once.
- Screenshots and benchmarks: `xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver
  opengl3 --rendering-method gl_compatibility --resolution 1280x720 -s <script.gd>`. The 5a benchmark script
  forced vsync and dynamic resolution off, waited until the world and far terrain had finished streaming,
  then timed 120 frames of a 360° turn; the 5c screenshot walk opened every screen, state and dimension.
  Both lived in the session scratchpad (outline in this note's git history, commit messages of stage 5).
- Builds: `GODOT=<binary> bash tools/godot_export.sh` → dist/Voxelcraft-<version>-{windows,mac}.zip (the
  version comes from project.godot config/version).

Facts worth keeping:
- Godot 4.3 renderer: LIGHT_COLOR in light() is pre-multiplied by PI; OpenGL/Compatibility has no instance
  uniforms; AtlasTexture regions don't work on 3D materials; front faces are clockwise.
- Headless runs print `Parameter "m" is null` from Godot's dummy renderer: harmless, headless only.
- A world's dimension is in world.json "dim"; the other dimensions' files are under dims/ember/ and dims/sky/.
- Pending liquid/falling updates and projectiles in flight aren't saved (as in the web version).
- Controller: Settings.PAD_ACTIONS (`joy:N` = Godot's positional index). Not verifiable without hardware:
  Switch Pro name detection, rumble feel, trigger thresholds on worn pads.
- Synthesized sounds: `python3 tools/synth_sounds.py` (needs numpy, scipy, ffmpeg).
