# Voxelcraft (web version)

> **Discontinued.** This is the old browser version of Voxelcraft (its last release was 5.4), kept for reference and as the source the content exporters in `../tools/` read. The game now lives in [`../godot/`](../godot/) as a native Windows and macOS game; see the [main README](../README.md).

A block-building survival game in plain JavaScript and WebGL 2. It runs straight from `index.html`, with no install, server or libraries. World generation, lighting and meshing run in Web Workers.

## Play from source

Open `game/index.html` in Chrome, Edge or Brave. Firefox and Safari also work.

## Repository layout

| Path | What's in it |
| --- | --- |
| `game/` | The game itself: `index.html`, `css/`, `js/` (modules `00_core.js`–`17_spawn.js`), `data/` and `tools/logic.test.js` |
| `game/data/*.js` | Tuning as plain data: player movement, graphics presets, world generation, mobs, guns, loot, trades, spawning, and the recorded sound effects (`sounds.js`, credits in `SOUND_CREDITS.md`) |
| `tools/build_sounds.py` | Rebuilds `game/data/sounds.js` from the CC0 sound packs (needs Python 3, NumPy and ffmpeg) |
| `game/js/03_*.js` | World generation: terrain, structures and villages, the two extra dimensions |
| `game/js/12_*.js`, `13_render.js` | Rendering: WebGL, lighting and shadow shaders, character models, post effects |
| `platform/windows/` | `Play.bat`, the desktop shortcut installer, `launcher.ini`, the icon and the Windows README |
| `platform/mac/` | `Voxelcraft.app` (launcher script, Info.plist, icon), the Mac README and the full guide |
| `desktop/` | Optional Electron wrapper (`npm install && npm start`) |
| `build.sh` | Builds both downloads from this one source tree |
| `CHANGELOG.md` | Version history |
| `PROJECT_RULES.md` | Architecture rules: event bus, state machine, fixed timestep, data files, module map, event catalogue |

The game code is shared by both platforms. Only the launchers differ.

## Build the downloads

```bash
./build.sh
```

This runs the engine tests and then writes `dist/Voxelcraft-<version>-windows.zip` and `dist/Voxelcraft-<version>-mac.zip`. The version comes from `game/js/00_core.js`. Use `./build.sh --no-test` to skip the tests.

## Tests

```bash
node game/tools/logic.test.js
```

These cover world generation (both terrain versions, villages, structures and dimensions), lighting, meshing, saves, recipes, trades, physics, mobs and the block-update simulation (liquids, falling blocks, leaf decay), plus the architecture: event bus, state machine, game data, spawn manager, mob AI states, and a check that gameplay code never calls the UI directly.
