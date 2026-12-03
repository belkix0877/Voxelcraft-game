# Voxelcraft 4.0

A block-building survival sandbox that runs from a plain folder on Windows. Nothing to install, no admin rights, no internet connection.

## Play

1. Unzip the folder anywhere (Desktop, Documents, a USB stick).
2. Double-click **Play.bat**.
3. Optional: double-click **Create Desktop Shortcut.bat** to add a Voxelcraft icon to your desktop and Start menu.

The game opens in its own window with GPU acceleration, using Microsoft Edge (built into Windows 10 and 11) or Chrome. Your worlds are saved automatically under `%LocalAppData%\Voxelcraft`. To back up a world or move it to another PC (Mac included), use **Export world file** and **Import world file…** on the world list.

### Graphics (launcher.ini)

The game always renders through **OpenGL** for the widest compatibility. `launcher.ini` (open it in Notepad) has two options:

| Setting | What it does |
| --- | --- |
| `renderer=software` | Draws on the CPU instead, only for PCs without a working graphics card (slow) |
| `gpu=high` | Uses the dedicated graphics card on laptops that have two |

**Settings → Graphics** and **F3** show which GPU the game is using.

## Settings

**Graphics:**
- **Presets:** Low, Medium, High and Ultra. The first launch picks one automatically from your GPU.
- **Fine-tuning:** render distance (2–16 chunks), resolution scale, dynamic resolution (holds your FPS steady), FPS cap, and smooth lighting.
- **Detail options:** ambient occlusion, fancy or fast leaves, 3D, flat or no clouds, particles, mipmapping, anti-aliasing, waving plants, animated water, weather, brightness, field of view, view bobbing and vignette.

**Controls:** mouse sensitivity, invert Y, auto-jump, and every key and mouse button can be rebound. Click a binding, then press the new key or button. Picking a key that's already used swaps the two.

**Audio:** master, music, sound effects and ambience volumes. Every sound and the background music is synthesized live by the game, with no audio files. Footsteps and digging are built from dozens of tiny grains of noise per step, so gravel crunches and wood knocks. Caves echo, birds sing during the day and crickets chirp at night.

**Gameplay:** difficulty and keep-inventory for the current world, auto-collect for mined blocks, coordinates display and interface size.

## Default controls

| Key | Action |
| --- | --- |
| W A S D | Move (double-tap W to sprint; arrow keys turn) |
| Space | Jump · swim up · fly up |
| Left Shift | Sprint · fly down |
| C | Sneak (you won't walk off edges) |
| Left click | Hold to break · click to attack |
| Right click | Place · eat · use hoe, bucket or shears · open table, furnace or chest · sleep in a bedroll |
| Middle click | Pick the block you're looking at |
| 1–9 / wheel | Hotbar |
| E | Inventory (2×2 crafting, armor, recipe book) |
| 1–9 while hovering a slot | Swap that slot with the hotbar (in the inventory) |
| Double-click | Gather all of the held item into one stack (in the inventory) |
| Q | Drop one item (Ctrl+Q drops the stack) |
| Z | Zoom |
| F | Fly on/off (Creative) |
| F1 / F2 / F3 | Hide HUD / screenshot / debug info |
| Esc | Menu |

## What's in the world

- **Living world:** water and lava flow and dry up, sand and gravel fall, and leaves decay when their tree is cut down.
- **Terrain:** 10 biomes (plains, forest, birch forest, taiga, snowy tundra, desert, mountains, beaches, oceans and rivers), with caves, lava pools deep underground, frozen lakes and clay beds.
- **Textures:** detailed 32×32 procedural textures for every natural block, with seamless shading, wood grain, bark, rounded cobbles and ore crystals.
- **Lighting:** caves are dark. Torches and lanterns light them warmly, and holding one lights your surroundings as you walk. Nights are moonlit blue, and sunsets glow.
- **Weather:** rain, snow in cold biomes, and thunderstorms.
- **Animals:** pigs, cows and sheep (shear them for wool).
- **Monsters:** zombies and spiders appear in the dark. Zombies burn in sunlight; spiders only attack in darkness unless you hit them.
- **Farming:** till grass with a hoe, plant seeds from tall grass, harvest wheat, and bake bread. Saplings grow into trees.
- **Survival:** health, hunger, breath and fall damage. Armor (leather, iron, diamond) reduces damage, and four difficulty levels change how hard it all hits.
- **Storage and sleep:** chests hold 27 stacks. Bedrolls set your spawn point and let you sleep through the night.
- **Smelting:** the furnace glows while it's burning. Ores become ingots, sand becomes glass, clay becomes bricks, and meat cooks.
- **Building:** 62 blocks, including ladders and doors, including slabs (placing a slab on a matching slab makes a full block), colored wool, bricks, mossy cobblestone and metal blocks.
- **Recipe book:** click **Recipes** in the inventory. Hover a recipe to see its pattern; click it to fill the grid when you have the ingredients.
- **Creative mode:** flying, instant breaking, and a searchable palette of everything in the game.

## Optional: desktop app with Electron

With Node.js (a portable copy works): `cd desktop`, then `npm install`, then `npm start`.

## For developers

The code is plain JavaScript loaded with classic `<script>` tags, so it runs straight from `file://`. There are no libraries; the renderer is a small WebGL 2 layer. World generation, lighting and meshing run in Web Workers, and fall back to the main thread if workers aren't available.

| File | Purpose |
| --- | --- |
| `js/00_core.js` | Module registry (shared modules also run inside workers) |
| `js/01_util.js` | RNG, hashing, simplex noise, RLE save compression |
| `js/02_blocks.js` | Blocks, items, tools, armor, break times and drops |
| `js/03_worldgen.js` | Biomes, rivers, caves, ores, trees, plants |
| `js/04_light.js` | Sunlight and block-light flood fill |
| `js/05_mesher.js` | Chunk meshing: culling, AO, smooth light, block models |
| `js/06_workers.js` | Worker pool with main-thread fallback |
| `js/07_world.js` | Chunk storage, edits, raycasting, block updates (liquids, falling blocks, leaf decay) |
| `js/08_items.js` | Inventory, recipes, smelting |
| `js/09_physics.js` | Collision with block shapes, step-up, mob AI, dropped items |
| `js/10_textures.js` | Procedural pixel textures and icons |
| `js/11_audio.js` | Synthesized sound effects, ambience and music |
| `js/12_gl.js` / `js/13_render.js` | WebGL toolkit and renderer |
| `js/14_settings.js` / `js/15_storage.js` | Settings and keybinds, IndexedDB world saves |
| `js/16_ui.js` / `js/17_game.js` | Interface and game loop |

Run the engine tests with `node tools/logic.test.js`.

## Version history

Major updates bump the first number (2.0, 3.0); fixes and small additions bump the second (2.1, 2.2).

- **4.0:**
  - **Flowing liquids:** water spreads up to 7 blocks and lava up to 3, with sloped surfaces, and both dry up when their source is removed. Water carries you, mobs and dropped items along. Two water sources side by side make a new infinite source.
  - **Lava meets water:** a lava source touching water turns to basalt, and flowing lava turns to cobblestone, with a hiss and steam.
  - **Gravity:** sand and gravel fall when nothing holds them up. Flowing water washes away flowers, grass, crops and torches and drops them as items.
  - **Leaf decay:** leaves cut off from their tree slowly fall apart and drop saplings and sticks. Leaves you place yourself never decay.
  - **New blocks:** ladders (7 sticks make 3; climb by walking into them, hold Sneak to stay put), doors (6 planks make 3; right-click to open and close) and basalt.
  - **Sky and water:** a round sun with a soft glow, a moon that goes through its phases over 8 days, twinkling stars, sky reflections and sun glints on water, and gently flickering torchlight.
  - **Sound:** running water near you makes a stream sound, lava pops and bubbles, and doors creak.
  - **Mobs:** animals and monsters avoid cliffs and lava, and spiders climb walls.
  - **Fixes:** lava ambience now plays (it was always silent), and the Mac launcher opens the game from folders whose names have spaces or accents.
- **3.1:**
  - **Spawning:** new worlds always start you in the open, never inside a tree.
  - **Icon:** the game window and taskbar show the Voxelcraft icon, and there's a desktop and Start menu shortcut installer.
  - **Stability:** unexpected errors show a panel that saves your world first and lets you keep playing.
  - **Polish:** the game pauses when the window loses focus in arrow-key mode, the loading screen shows the world's name, and held items are slightly smaller.
- **3.0:**
  - **Textures:** 32×32 HD textures for all natural blocks.
  - **Sound:** realistic footsteps, digging and breaking sounds, formant-based animal voices, cave echo, birds and crickets.
  - **Held light:** a torch, lantern or lava bucket in your hand lights the area around you.
  - **Inventory:** a Sort button, double-click to gather a stack, and number keys to swap the hovered slot with the hotbar.
  - **Interface:** biome names appear when you enter a new area, tools warn you before they break, a save indicator appears, and your last death location shows on the death screen and in the pause menu.
- **2.1:**
  - **Rendering:** always uses OpenGL. Fixed half-drawn frames that made parts of the world flicker out. Leaves and plants no longer fade in the distance.
  - **Settings:** removed anisotropic filtering, which blurred textures on Windows. "Restart to apply" now only appears after you change anti-aliasing.
  - **Held items:** tools now face the right way in your hand.
- **2.0:**
  - **Engine:** a new multi-threaded engine with real lighting, graphics presets and options, and GPU and graphics-API selection.
  - **Settings:** rebindable controls and synthesized audio.
  - **Content:** about 40 new blocks and 35 new items, farming, chests, beds, armor, buckets, three new animals, spiders, weather, particles, a recipe book and multiple world saves.
  - **Compatibility:** v1 worlds are imported automatically.
- **1.1:** macOS build, Ctrl-click as right-click.
- **1.0:** first release.
