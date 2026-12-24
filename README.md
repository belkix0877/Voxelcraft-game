# Voxelcraft

A block-building survival game for Windows and macOS, made with Godot 4. Explore a generated world of
continents, mountains and rivers, dig and build, craft tools and armor, trade in villages, open portals to
two other dimensions and face their bosses.

![A view over the hills toward the sea](docs/screenshots/overworld.png)

## Play

Download `Voxelcraft-<version>-windows.zip` or `Voxelcraft-<version>-mac.zip`, unzip it and open
**Voxelcraft.exe** or **Voxelcraft.app**. Nothing to install. Each zip has a README and
`WHATS-IN-THIS-BUILD.txt` with the controls and what the game has. Worlds are saved in `%APPDATA%\Voxelcraft`
on Windows and `~/Library/Application Support/Voxelcraft` on a Mac.

New to the game? The **[player's guide](docs/GUIDE.md)** covers your first day, crafting, villages, the
other dimensions and their bosses, settings for slower computers, and what to do if something goes wrong.

### Controls (all rebindable in Settings → Controls)
| | Keyboard and mouse | Controller |
|---|---|---|
| Move, look | W A S D, mouse | left stick, right stick |
| Jump / swim up, sneak, sprint | Space, C, Shift | A, B, left stick click |
| Break / attack, place / use | left click, right click | right trigger, left trigger |
| Inventory, drop, pick block | E, Q, middle click | Y, D-pad down, D-pad left |
| Hotbar | 1–9, mouse wheel | bumpers |
| Map, add a waypoint | M, B | Back / View, right stick click |
| Reload / inspect a gun | R, V | X, D-pad right |
| Change view, hide interface, screenshot, debug | F5, F1, F2, F3 | D-pad up (view) |
| Fly (creative) | F (or double-tap jump) | double-tap A |

## What's in it
- **Survival:** health, hunger, breath, armor, fall damage, fire and lava; difficulties from Peaceful to Hard;
  keep-inventory as a world option. **Creative** with every block and flying.
- **Crafting:** inventory, crafting table, recipe book, furnaces, chests, tools in five tiers, a gunsmith bench.
- **A living world:** flowing water and lava, falling sand, leaf decay, farming, growing trees, weather and
  day and night; villages with villagers to trade with, ruins, towers, temples and dungeons with loot.
- **Creatures:** animals, monsters with distinct behaviours, imps and stalkers, and the Mossling, a shy burrower you
  can befriend.
- **Five bosses**, each leading to the next: the Barrow Knight, the Thornback, the Mire Warden, the Cinder Tyrant and
  the Void Wyrm. When a fight kills you, your own echo rises with your gear: beat it to get everything back.
- **Places to find:** Barrows with traps, guards and a vault, and the Drowned Hollow under its marsh.
- **Dimensions:** the Emberdeep (lava seas and ember ore) and the Skyreach (floating islands).
- **Weapons and toys:** the bow, guns with attachments, a skateboard with tricks.
- **Finding your way:** compass, minimap, a full map of everywhere you've been, waypoints and your last death point.
- **Controllers:** Xbox, PlayStation and Switch pads, with matching button prompts.
- **Graphics:** shadows, glow, fog, smooth lighting, far terrain to the horizon, four presets (the first launch
  picks one for your computer) and dynamic resolution.

## Screenshots
| | |
|---|---|
| ![A village by the sea](docs/screenshots/village.png) | ![The same village at dusk, with the minimap and compass](docs/screenshots/dusk.png) |
| ![The Emberdeep: a lava sea and basalt spires](docs/screenshots/emberdeep.png) | ![The Skyreach, with the Void Wyrm's health bar](docs/screenshots/skyreach.png) |
| ![The creative inventory](docs/screenshots/inventory.png) | ![The map, with the village and the spawn point](docs/screenshots/map.png) |

![The title screen](docs/screenshots/title.png)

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

This runs the tests (and stops if any fail), then writes `dist/Voxelcraft-<version>-windows.zip` and `dist/Voxelcraft-<version>-mac.zip`.
It needs the Godot 4.3 export templates. The version comes from `godot/project.godot`.
