# Project rules and architecture: Voxelcraft

## Tech stack
- **Engine:** Godot 4.3 (GDScript only, no plugins or native code). The project is in `godot/`.
- **Platforms:** Windows and macOS. Windows starts on Godot's default renderer, with DirectX 12, Vulkan and
  OpenGL to choose from. macOS starts on the Compatibility (OpenGL) renderer, with "Metal (via Vulkan)" as a
  choice. A new renderer choice is tried in a short test launch before it is kept (`Settings.try_graphics_api`).
- **Genre:** voxel sandbox / survival.
- **Coordinates:** right-handed, Y up, forward = −Z (yaw 0 looks toward −Z). 1 unit = 1 block = 1 metre.
  Chunks are 16 × 128 × 16, sea level 46. A block's index in a chunk is `x + z*16 + y*256`.
- **The old browser version** (JavaScript/WebGL) is kept, unmaintained, in `legacy-web/` with its own rules.

## Architecture rules
1. **Decoupled systems:** gameplay never reaches into the UI, audio or effects. It announces what happened on
   the event bus (`autoload/events.gd`: `Events.emit_event(name, data)` / `Events.on(name, fn)`) and the HUD
   (`ui/`), audio (`autoload/audio.gd`), controller rumble (`autoload/pad.gd`) and effects listen. A listener
   can set `data.stop = true` to keep later listeners from seeing an event.
2. **One state machine:** `autoload/game.gd` holds the game state (MENU → LOADING → PLAYING ⇄ PAUSED /
   INVENTORY → DEAD) and a table of allowed transitions; every change emits `state_changed`. The world
   simulates in PLAYING, INVENTORY and DEAD (`Game.simulating()`), so furnaces and mobs keep going behind a
   menu but not while paused.
3. **Fixed timestep:** gameplay runs in `_physics_process` at 60 Hz (at most 5 steps a frame,
   `project.godot`); mobs, arrows and projectiles are drawn interpolated between steps, and the camera's eye
   height is smoothed every frame.
4. **Physics vs visuals:** movement and collisions are axis-aligned boxes against the voxel grid
   (`physics/voxel_body.gd`; the player's own copy in `player/player.gd` adds sneaking, ladders and coyote
   time). Models, held items, particles and camera shake are visual only.
5. **Data-driven:** blocks, items, recipes, smelting, mobs, spawning, loot, trades, guns, audio, player
   tuning and world generation numbers live in `godot/assets/data/*.json` (exported once from the web
   version by `tools/export_for_godot.js`, edited by hand since), loaded by `autoload/data.gd`. Recipes and
   smelting use numeric ids; the other tables name items (`"PORK"`), and each system looks the name up in
   `Data.item_ids` / `Data.block_ids`. Graphics presets are the `PRESETS` table in `autoload/settings.gd`.
6. **Heavy work off the main thread:** chunk generation, meshing, map tiles and far terrain run on the
   `WorkerThreadPool`; the main thread only applies finished results within a per-frame time budget. A job
   must never outlive its world (`shutdown()` waits for them).
7. **Saves are atomic:** every save file (chunks, world data, `world.json`, `settings.cfg`) is written to a
   temporary name and renamed (`WorldSave.write_text_atomic` in `world/save.gd`), and loading checks sizes
   before trusting a file, so a crash or a damaged file can't corrupt or hang a world.
   A world's files are one save: `WorldSave.begin()`, write, `commit()`; they take their places together or not at
   all (a full disk, a crash). A new file of a world is written through `WorldSave`, inside `main._write_all()`.
8. **Tests for everything:** each system has headless tests in `godot/tests/` (`test_*.gd`, run by
   `tests/run_tests.gd`). `test_zz_*` files drive the real game end to end and run last.

## Event catalogue
| Event | Sent by | Heard by | Data |
|---|---|---|---|
| `state_changed` | `Game.set_state` | UI, `main.gd` | `{from, to}` |
| `play_world` / `quit_to_menu` | `Game` | `main.gd` | world info |
| `loading_progress` | `main.gd` | UI | `{done, total, text}` |
| `setting_changed` | `Settings.set_value`, `bind` / `reset_keys` (key `"keys"`) | `main.gd`, UI, audio, pad, player, minimap | `{key, value}` |
| `block_changed` | `VoxelWorld.set_block` / `set_meta_at` | simulation, block entities, map, dimensions | `{pos, old, id}` |
| `block_broken` | interaction | (nothing yet: for stats and achievements) | `{pos, id}` |
| `spawn_drop` / `drop_stack` | world, mobs, survival, interaction, UI | `entities/drops.gd` | `{id, count, pos, dur?, vel?}` / `{stack}` |
| `item_picked_up` | drops, interaction | UI | `{id, count}` |
| `inventory_changed` | `Inventory` | UI, player view, interaction | `{}` |
| `open_container` / `container_closed` | interaction / UI | UI / (nothing yet) | `{kind, inv, creative, data}` / `{kind}` |
| `open_map` / `nav_ready` / `waypoints_changed` / `teleport_requested` | navigation, map screen | UI, compass, minimap, navigation | `{nav}`, `{pos}` |
| `player_damage` | mobs, bosses, bolts | `player/survival.gd` | `{amount, cause, ...}` |
| `player_hurt` / `player_died` / `respawn_requested` | survival / UI | UI, pad, player view, camera shake, navigation | `{amount}`, `{cause, at, kept}` |
| `player_landed` / `player_swing` / `trick_landed` | player, interaction, weapons | survival, pad, player view | small payloads |
| `crosshair_on_mob` | interaction | pad (aim assist) | `{on}` |
| `mob_killed` | mob manager | dimensions (bosses), journal | `{type, pos, by_player}` |
| `item_crafted` / `block_placed` / `villager_trade` | `ui/slot_logic.gd` / interaction / trade panel | `world/journal.gd` | `{id, count}` / `{id, pos}` / `{count}` |
| `open_journal` / `journal_changed` | journal (J) | UI (the Field Journal screen) | `{journal}` / `{}` |
| `boss_bar` | dimensions | boss bar | `{visible, name, frac}` |
| `boss_awakened` / `dimension_changed` | dimensions | (nothing yet) | `{type}` / `{dim}` |
| `hud_vitals` `hud_hotbar` `hud_ammo` `hud_info` `hud_debug` `hud_fade` `hud_hidden` | gameplay / `main.gd` | UI | small payloads |
| `toast` | anyone | UI | `{text, kind?: "warn", icon?}` |
| `biome_entered` | main (once a second, Overworld) | UI (the name near the top) | `{name, biome}` |
| `sfx` / `audio_ambient` | gameplay, UI, weather | audio, pad, camera shake (guns, boom, roar, thunder) | `{name, pos?, vol?, pitch?, mat?, far?}` / `{outdoor, depth, rain, snow, wild, lava, water, damp, underwater, daylight, height, space: {open, size, hard, leaves, stone, water, roof_wood, roof_stone, through}, walls_to: Callable}` |
| `vfx_burst` | interaction, weapons | `entities/chips.gd` | position, tile, count |
| `sleep_requested` / `game_saved` | interaction / `main.gd` | `main.gd` / UI | `{pos}` / `{chunks, ms}` |
| `input_device_changed` / `pad_connection` | pad | UI | `{pad, family}` / `{device, connected, name}` |

## Module map (`godot/`)
| Path | Role |
|---|---|
| `autoload/` | `events` (bus), `game` (state machine, world list), `settings` (settings, presets, key and pad bindings, graphics API), `data` (game data), `audio`, `pad` (controller); also `perf.gd`, the static `Perf` frame-time breakdown for F3 (a class, not an autoload) |
| `main.gd` | Builds and tears down a world: creates every system, sky, sun, fog, saves, settings, dynamic resolution |
| `world/` | Blocks, chunks, generation (`world_gen.gd`, `structures*.gd`, `dim_gen_*.gd`), lighting and meshing (`light.gd`, `chunk_mesher.gd`), streaming (`world.gd`), far terrain, the simulation (liquids, falling blocks, growth), block entities (furnaces, chests), saves, dimensions and portals, weather, the space around you (`soundscape.gd`: what the echo is made from), navigation (waypoints, map tiles, map colours), shaders |
| `player/` | The player body and camera, survival (health, hunger, breath, armor), interaction (dig, place, use), weapons (bow, guns), the first/third-person view |
| `items/` | Items and tools, inventory, crafting and smelting, guns |
| `entities/` | Mobs and their models, AI states, spawning, bosses, villagers, dropped items, arrows and projectiles, particles |
| `physics/` | `voxel_body.gd`, box movement against the voxel grid |
| `ui/` | Every screen and the HUD (`ui_root.gd` owns them), compass, minimap, map screen, controller glyphs and the virtual cursor |
| `assets/` | Game data (JSON), the texture atlas, sounds |
| `tests/` | Headless tests, the soak bot (`soak_bot.gd`, `tools/soak.sh`) |
| `debug/` | `bench.gd`: the built-in benchmark (`-- --bench=low,medium,medium+shadows=off`), a fixed fly-over route per preset; results in `user://bench.txt` |

Mob AI states: `idle` ⇄ `wander` → `chase` (melee) or `kite` (archers keep their distance) when they sense
you; struck animals `flee`; any → `dead`. Bosses run their own phase machines (`entities/boss_*.gd`).

## Performance rules
- No per-frame scans of the whole world: block updates come off a time-ordered heap, random ticks only touch
  chunks within the simulation distance, and the chunk load order is recomputed only when the player crosses
  a chunk border.
- Finished chunk meshes are applied within a per-frame budget (edits first); far terrain tiles likewise.
- Render, simulation and entity distances are separate. Far terrain draws the land past the render distance
  from the generator's height and colour alone, without generating chunks.
- Every frame's cost is measured per system (`Perf.start()` / `Perf.add()`, shown with F3).
- Graphics presets (Low, Medium, High, Ultra) and the first-launch choice live in `autoload/settings.gd`. With
  shadows off the terrain uses unshaded "lite" shaders that light the sun per vertex.

## Workflow
- Plan in `godot/PLAN.md` (stages, decisions, notes for the next session).
- Every change: run the tests, look at the game (screenshots under xvfb with the OpenGL renderer), commit.
- Builds: `tools/godot_export.sh` writes `dist/Voxelcraft-<version>-windows.zip` and `-mac.zip`, each with
  `WHATS-IN-THIS-BUILD.txt`.
