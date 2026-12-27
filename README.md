# Highloam

*(Called Voxelcraft up to version 1.1. Worlds and settings carry over.)*

A block-building survival game for Windows and macOS, made with Godot 4. Explore a generated world of
continents, mountains and rivers, dig and build, craft tools and armor, trade in villages, open portals to
two other dimensions and face their bosses.

![Terraced hills and a lake in the evening light](docs/screenshots/valley.jpg)

## Play

**[Download the latest version](https://github.com/belkix0877/Voxelcraft-game/releases/latest)**: take the
`windows` or the `mac` zip under Assets, unzip it and open **Highloam.exe** or **Highloam.app**. Nothing to
install. Each zip has a README and `WHATS-IN-THIS-BUILD.txt` with the controls and what the game has. Worlds are
saved in `%APPDATA%\Voxelcraft` on Windows and `~/Library/Application Support/Voxelcraft` on a Mac.

New to the game? The **[player's guide](docs/GUIDE.md)** covers your first day, crafting, villages, the
other dimensions and their bosses, settings for slower computers, and what to do if something goes wrong.

### Controls (all rebindable in Settings → Controls)
| | Keyboard and mouse | Controller |
|---|---|---|
| Move, look | W A S D, mouse | left stick, right stick |
| Jump / swim up, crouch, sprint | Space, C (or Ctrl; Option on a Mac), Shift | A, B, left stick click |
| Break / attack, place / use | left click, right click | right trigger, left trigger |
| Inventory, drop, pick block | E, Q, middle click | Y, D-pad down, D-pad left |
| Hotbar | 1–9, mouse wheel | bumpers |
| Map, add a waypoint | M, B | Back / View, right stick click |
| Field Journal | J | Share (Xbox), microphone (PS5), Capture (Switch), or the pause menu |
| Reload / inspect a gun | R, V | X, D-pad right |
| Change view, hide interface, screenshot, debug | F5, F1, F2, F3 | D-pad up (view) |
| Fly (creative) | F (or double-tap jump) | double-tap A |

## What's in it
- **Survival:** health, hunger, breath, armor, fall damage, fire and lava; difficulties from Peaceful to Hard;
  keep-inventory as a world option. **Creative** with every block and flying.
- **Crafting:** inventory, workbench, recipe book, furnaces, chests, tools in five tiers, a gunsmith bench.
- **A living world:** flowing water and lava, falling sand, leaf decay, farming, growing trees, weather and
  day and night; villages with villagers to trade with, ruins, towers, temples and dungeons with loot.
- **A year:** four seasons with snow, ice and turning leaves, cold poles and a warm equator, and a sun and moon
  that rise and set by the season and by where you stand.
- **Creatures:** animals, monsters with distinct behaviours, imps and stalkers; five bosses, from the Barrow
  Knight to the Void Wyrm.
- **Dimensions:** the Emberdeep (lava seas and ember ore) and the Skyreach (floating islands).
- **Weapons and toys:** the bow, guns with attachments, a skateboard with tricks.
- **Finding your way:** compass, minimap, a full map of everywhere you've been, waypoints and your last death point.
- **Controllers:** Xbox, PlayStation and Switch pads, with matching button prompts.
- **Graphics:** shadows, glow, fog, smooth lighting, far terrain to the horizon, five presets (the first launch
  picks one for your computer) and dynamic resolution.

## Screenshots
All drawn on the High preset.

| | |
|---|---|
| ![A village by the sea at sunset](docs/screenshots/village-evening.jpg) | ![An oak and birch wood turning gold and red in autumn](docs/screenshots/autumn-wood.jpg) |
| ![A village by a lake in autumn](docs/screenshots/lake-autumn.jpg) | ![The same lake frozen over in winter, the village under snow](docs/screenshots/lake-winter.jpg) |

![The Emberdeep: a sea of cracked, glowing lava and basalt spires](docs/screenshots/emberdeep.jpg)

## Repository layout
| Path | What's in it |
|---|---|
| `godot/` | The game: a Godot 4.3 project (`project.godot`). See `godot/PLAN.md` for how it was built and what's next |
| `godot/assets/data/` | Game data as JSON: blocks, items, recipes, smelting, mobs, spawning, loot, trades, guns, audio, player tuning, world generation |
| `godot/tests/` | Headless tests and the soak bot |
| `platform/godot/` | The READMEs and `WHATS-IN-THIS-BUILD.txt` that ship in the downloads |
| `tools/godot_export.sh` | Builds both downloads |
| `tools/soak.sh` | Runs the soak bot (a long, randomised play session that checks for errors and leaks) |
| `tools/synth_sounds.py` | Renders the synthesized sounds (ambience, piano, effects) to `godot/assets/sounds/` (needs NumPy, SciPy, ffmpeg) |
| `tools/export_for_godot.js`, `export_atlas.js` | Exported the content and textures from the browser version once. The JSON has been edited by hand since, so re-running them overwrites those changes |
| `docs/GUIDE.md` | The player's guide |
| `docs/screenshots/` | Screenshots of the current game |
| `legacy-web/` | The original browser version (JavaScript/WebGL), kept for reference and no longer maintained |
| `CHANGELOG.md` | Version history |
| `PROJECT_RULES.md` | Architecture: event bus, state machine, fixed timestep, data files, module map, event catalogue |

## Run from source
Open `godot/project.godot` in Godot 4.3 and press Play, or:

```bash
godot --path godot
```

## Tests
```bash
godot --headless --path godot -s res://tests/run_tests.gd
```

`TEST_FILTER=far_terrain,navigation` runs only the files whose names contain those words.

## Benchmark
```bash
godot --path godot -- --bench=low,medium,high
```

Flies a fixed route in a test world for each preset and prints the frame times (also saved to `bench.txt` in
the game's user folder). Variants change single settings: `medium+shadows=off`, `medium+render_distance=7`.
Run it on an exported build for real numbers (the same arguments after `--`), with the computer otherwise idle.

## Build the downloads
```bash
GODOT=/path/to/godot tools/godot_export.sh
```

This runs the tests (and stops if any fail), then writes `dist/Highloam-<version>-windows.zip` and `dist/Highloam-<version>-mac.zip`.
It needs the Godot 4.3 export templates. The version comes from `godot/project.godot`.
