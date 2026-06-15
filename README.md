# Voxelcraft

A Minecraft-style voxel sandbox built with **Three.js**, shipping as **two builds from one codebase**:

1. **Browser** — runs in any modern browser (WebGL).
2. **Desktop** — a standalone **Windows 11** app in its own window (via Electron). Also runs on macOS/Linux.

Worlds are saved in a portable `.vcw` format so you can **export a world and import it into any version** of the game — your world travels with you across updates and between the browser and desktop builds.

![Voxelcraft gameplay](docs/screenshot.png)

## Features

- **Infinite procedural world** with multiple biomes: Plains, Forest, Desert, Mountains, Snowy Tundra, and Oceans.
- **37 block types** including ores (coal, iron, gold, diamond, redstone, emerald), wood, glass, wool, TNT, glowstone, obsidian and more — each with its own hand-made pixel-art texture.
- **Break & place blocks** with a DDA raycaster and a block highlight, just like Minecraft.
- **Inventory** (hotbar + 27-slot main inventory) with drag/stack/split mechanics.
- **Crafting** — 2×2 personal grid and full 3×3 crafting table, with shaped & shapeless recipes.
- **Tools** in 4 tiers (wood → stone → iron → diamond): pickaxes, axes, shovels, swords, each with mining-speed bonuses and durability.
- **Smelting** — working furnaces with fuel + cook timers (ore → ingots, sand → glass, etc.).
- **Mobs** — passive pigs, sheep, cows, chickens and hostile zombies that spawn at night, with wander/seek AI and combat.
- **Survival mechanics** — health, hunger, fall damage, cactus damage, drowning/void damage, regen, and respawn. Toggle **Creative** mode (flight, infinite blocks).
- **Day/night cycle** with dynamic sky, fog, and lighting.
- **Procedural textures & sounds** — all generated from scripts (no copyrighted assets).
- **Autosave every 5 minutes**, plus save-on-exit and manual save.
- **Save / load / import / export** worlds as `.vcw` files.

## Controls

| Action | Key |
| --- | --- |
| Move | `W` `A` `S` `D` |
| Jump / swim up | `Space` |
| Sprint | `Ctrl` |
| Look | Mouse (click the game to lock the cursor) |
| Break block / attack | Left mouse (hold to mine) |
| Place block / use / eat | Right mouse |
| Select hotbar slot | `1`–`9` or scroll wheel |
| Open inventory / crafting | `E` |
| Toggle fly (creative) | `F` |
| Toggle game mode | `G` |
| Pause / menu | `Esc` |
| Fullscreen (desktop) | `F11` |

## Running the browser version

No build step required — it's plain ES modules.

```bash
# from the project root, start the tiny static server
npm run web
# then open http://localhost:8080
```

Any static file server works (the game must be served over `http://`, not opened as a `file://` URL, because it loads ES modules and assets via `fetch`).

## Running the desktop version (Windows 11 / macOS / Linux)

```bash
npm install        # installs Electron
npm start          # launches Voxelcraft in its own window
```

### Building a Windows installer / portable .exe

```bash
npm run dist            # NSIS installer + portable .exe (assets/icon.png used as the icon)
npm run dist:portable   # portable .exe only
```

Output appears in `dist/`. The installer creates a desktop shortcut named **Voxelcraft**.

## Regenerating assets

Textures, item icons, and sounds are generated procedurally:

```bash
npm run assets
# = python3 tools/gen_textures.py && tools/gen_items.py && tools/gen_sounds.py
# (requires: pip install Pillow numpy)
```

## World save format (`.vcw`)

A `.vcw` file is JSON containing a `version`, the world `seed`, the list of player block `edits`, furnace contents, and the player + inventory state. The world is regenerated deterministically from the seed and the edits are replayed on top, which keeps save files tiny and **forward/backward compatible** — the loader fills in defaults for missing fields and ignores unknown ones, so old worlds keep working in newer versions.

## Project structure

```
index.html             Browser entry (also loaded by Electron)
vendor/three.module.js Vendored Three.js (offline-friendly)
src/
  main.js              Game orchestrator: loop, input, streaming, saving
  ui.js                All DOM overlays (HUD, inventory, furnace, menus)
  style.css
  engine/
    world.js           Chunks, terrain generation, meshing (+ ambient occlusion)
    blocks.js          Block registry & face/texture mapping
    items.js           Items, tools, materials
    crafting.js        Crafting + smelting recipes
    inventory.js       Inventory / stacking
    player.js          Movement, collision, physics, raycasting
    mobs.js            Mob models + AI + combat
    noise.js           Perlin/fBm noise
    biomes.js          Biome selection & parameters
    textures.js        Builds the texture atlas
    sounds.js          WebAudio sound manager
    save.js            Save/load/import/export + 5-minute autosave
electron/
  main.js              Desktop window
  preload.js
tools/
  gen_textures.py      Texture generator
  gen_items.py         Item-icon generator
  gen_sounds.py        Sound generator
  server.js            Static dev server for the browser build
  test_game.js         Headless smoke test (Puppeteer)
  test_gameplay.js     Headless gameplay logic test
  test_electron.js     Electron desktop boot test
```

## Testing

```bash
npm install --no-save puppeteer    # for the browser tests
node tools/test_game.js            # boots the game, checks rendering + core systems
node tools/test_gameplay.js        # mining, crafting, smelting, mobs, save/load
xvfb-run -a electron --no-sandbox tools/test_electron.js   # desktop boot test
```

## License

MIT. All textures and sounds are procedurally generated and contain no Mojang/Microsoft assets. Voxelcraft is an independent, educational clone and is not affiliated with Minecraft.
