# 3D Game Project Rules & Architecture Plan: Voxelcraft

## Tech Stack
- **Engine / Framework:** plain JavaScript (classic `<script>` modules) and WebGL 2, no engine or libraries. World generation, lighting and meshing run in Web Workers. The game runs straight from `game/index.html` (`file://`), so there's no build step and nothing to install.
- **Target 3D Genre:** voxel sandbox / survival.
- **Coordinate Standard:** right-handed, Y-up, forward = −Z (yaw 0 looks toward −Z). 1 unit = 1 block = 1 metre. Chunks are 16 × 64 × 16; block index `x + z*16 + y*256`.

## Universal 3D Architecture Rules
1. **Decoupled Systems:** gameplay never touches the DOM, the HUD, audio or particles. It announces what happened on the event bus (`00_events.js`) through `sfx()`, `toast()`, `hud()`, `shake()` and `Events.emit()`; the HUD (`16_ui.js`), audio (`11_audio.js`), effects (`13_render.js`) and camera rig listen. `17_game.js` marks its gameplay section, and a test fails if code in it calls `UI`, `$()`, `Sound` or `document`.
2. **Physics vs. Visual Separation:** movement, collisions and raycasts use axis-aligned boxes (`09_physics.js`) and the voxel grid (`07_world.js`) inside the fixed 60 Hz step (`step()` in `17_game.js`, at most 5 steps per frame). Character models (`12_models.js`), held items and camera shake are visual only; entities are drawn interpolated between their last two steps.
3. **Data-Driven Configs:** stats and tuning live in `game/data/`: `player`, `presets`, `worldgen`, `mobs`, `guns`, `loot`, `trades`, `spawns`. They're JSON-shaped `.js` files (browsers block loading `.json` from `file://`) that only call `VC.data(name, {...})`; workers get them too. Items are named, not numbered: `"PORK"`, `"block:WHEAT"`, `"tool:pickaxe:3"`, `"armor:1:0"` (resolved by `itemRef`). Tests check every file is plain JSON and every name resolves.
4. **Greybox First:** done. The game is past Stage 5, so textures, shaders and models exist.
5. **Token Discipline:** edits stay scoped to the active stage, and unrelated scripts aren't refactored unless asked.

## Event Catalogue
| Event | Sent by | Heard by | Data |
|---|---|---|---|
| `state` | `GameState.set` | anyone | `{ from, to }` |
| `input:key` / `input:keyup` / `input:text` | `14_input.js` | menus (`16_ui.js`), game shell | `{ code, action, repeat, event }` |
| `input:button` / `input:buttonup` / `input:look` / `input:wheel` / `input:lock` / `input:blur` | `14_input.js` | game shell | button, mouse delta, wheel direction, pointer lock |
| `sfx` | gameplay | `11_audio.js` | `{ name, opts }` |
| `audio:ambient` | presentation | `11_audio.js` | `{ state, dt, listener }` |
| `toast` | gameplay | `16_ui.js` | `{ text, id, warn }` |
| `hud:vitals` `hud:hotbar` `hud:held` `hud:hurt` `hud:saved` `hud:biome` `hud:fade` `hud:hidden` `hud:debug` `hud:text` `hud:fps` `hud:furnace` | gameplay / presentation | `16_ui.js` | small payloads |
| `hud:frame` | presentation, every frame | `16_ui.js` | overlays, ammo, boss bar |
| `player:died` | gameplay | `16_ui.js` | `{ cause, at, kept }` |
| `vfx:burst` | gameplay | `13_render.js` | position, tile, count, options, light |
| `camera:shake` | gameplay | camera rig (`17_game.js`) | `{ amount }` (trauma 0–1) |
| `mob:spawned` | `17_spawn.js` | anyone | `{ mob, group }` |

A listener can set `data.stop = true` to keep later listeners from seeing an event (menus use this for Escape).

## Module Map
| File | Role | Stage |
|---|---|---|
| `00_core.js` | Module registry (shared modules also run inside workers), `VC.data` | 1 |
| `00_events.js` | Event bus (`on`, `once`, `off`, `emit`) | 1 |
| `00_state.js` | Game state machine: Menu → Loading → Playing ⇄ Paused / Inventory → GameOver, with an allowed-transition table | 1 |
| `data/*.js` | Data-driven configs | 1–6 |
| `01_util.js` | RNG, hashing, noise, RLE | 1 |
| `02_blocks.js` | Blocks, items, tools, armor, guns, `itemRef` | 4 |
| `03_worldgen.js`, `03_structures.js`, `03_dims.js` | Terrain, structures, villages, loot, trades, dimensions | 3 |
| `04_light.js`, `05_mesher.js`, `06_workers.js` | Lighting, chunk meshing, worker pool | 3 / 6 |
| `07_world.js` | Chunk storage and streaming, block updates, voxel raycasts | 3 |
| `08_items.js` | Inventory, recipes, smelting | 4 |
| `09_physics.js` | Collision boxes, mob stats and the mob AI state machine | 2 / 5 |
| `10_textures.js`, `12_models.js` | Procedural textures, character skins and animation | 5 |
| `11_audio.js` | Synthesized, positional audio (listens to `sfx`, `audio:ambient`) | 5 |
| `12_gl.js`, `13_render.js` | WebGL, shaders, shadows, post effects, pooled particles (listens to `vfx:burst`) | 5 / 6 |
| `14_input.js` | Input wrapper: DOM listeners, held keys, key → action mapping, rebinding capture | 1 |
| `14_settings.js`, `15_storage.js` | Settings, saves (IndexedDB) | 4 |
| `16_ui.js` | Menus and HUD (listens to `hud:*`, `toast`, `player:died`, menu keys) | 4 |
| `17_game.js` | Shell (boot, worlds, menus, input routing), gameplay systems, fixed-step loop, presentation and camera rig | 1–5 |
| `17_spawn.js` | Spawn manager: animals, monsters, villagers, boss guards, despawning (`data/spawns.js`) | 3 |

Mob AI states (`MOB_STATES`): `idle` ⇄ `wander` → `chase` (melee) or `kite` (archers keep their distance) when they sense you; struck animals `flee`; any → `dead`. Bosses run their own phase machines in `17_game.js`.

## 6-Stage 3D Build Roadmap (Current Stage: [6])
- **Stage 1 — Core 3D Architecture & Loop:** ✅ folder layout, state machine (`00_state.js`), fixed-timestep loop (60 Hz, at most 5 steps per frame, rendering interpolated), input wrapper (`14_input.js`) and event bus (`00_events.js`).
- **Stage 2 — 3D Controller & Core Mechanic:** ✅ player controller (gravity, step-up, ladders, swimming, coyote time 0.1 s, jump buffer 0.12 s), first-person and third-person camera with wall collision, block and mob raycasts, hitscan guns.
- **Stage 3 — 3D World, Spatial & Entity Systems:** ✅ chunk streaming in workers, voxel collision, spawn manager (`17_spawn.js`), portals and other triggers. Voxel grids stand in for a NavMesh.
- **Stage 4 — Progression, Inventory & HUD:** ✅ health, hunger and breath, inventory and equipment, save/load (IndexedDB, plus export/import), HUD driven by events.
- **Stage 5 — 3D AI, Rigging & Juice:** ✅ mob AI as explicit states, part-based animation, spatial audio, particles, camera shake.
- **Stage 6 — 3D Profiling & Optimization:** ✅ object pools (particles), frustum culling, one batched mesh per chunk layer, cached shadow maps, sky drawn after terrain, a fast shader path, a pixel budget and dynamic resolution, and an F3 profiling overlay. Not yet done: occlusion culling and LODs for distant chunks.

## Workflow Protocol
- Before writing code for a new stage, list the exact files you'll create or modify and wait for confirmation.
- Keep responses concise and code-focused; skip verbose tutorials unless asked.
- Every change: run `node game/tools/logic.test.js`, check it in the browser, then commit.
