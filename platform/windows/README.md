# Voxelcraft 5.4

A block-building survival sandbox that runs from a plain folder on Windows. Nothing to install, no admin rights, no internet connection.

## Play

1. Unzip the folder anywhere (Desktop, Documents, a USB stick).
2. Double-click **Play.bat**.
3. Optional: double-click **Create Desktop Shortcut.bat** to add a Voxelcraft icon to your desktop and Start menu.
4. Optional: double-click **Play in Browser.bat** to open the game in a normal browser window (tabs and address bar) instead of its own window. Same worlds and settings.

The game opens in its own window with GPU acceleration, using Microsoft Edge (built into Windows 10 and 11) or Chrome. Your worlds are saved automatically under `%LocalAppData%\Voxelcraft`. To back up a world or move it to another PC (Mac included), use **Export world file** and **Import world file…** on the world list.

### Launcher options: graphics API and window or browser

Double-click **Launcher Options.bat** to choose, or edit `launcher.ini` in Notepad:

| Setting | What it does |
| --- | --- |
| `renderer=opengl` | OpenGL: works on most PCs (default) |
| `renderer=directx` | DirectX 11: often the fastest and smoothest on Windows |
| `renderer=vulkan` | Vulkan: for newer graphics cards with up-to-date drivers |
| `renderer=software` | Draws on the CPU, only for PCs without a working graphics card (slow) |
| `mode=window` | The game opens in its own window, like an app (default) |
| `mode=browser` | The game opens in a normal browser window with tabs and an address bar |
| `gpu=high` | Uses the dedicated graphics card on laptops that have two |

**Settings → Graphics** and **F3** show which GPU and graphics API the game is actually using. If your driver can't start the API you picked, the game falls back to another and says so there. If the game shows a graphics error, run **Launcher Options.bat** and pick OpenGL.

## Settings

**Graphics:**
- **Presets:** Low, Medium, High and Ultra. The first launch picks one automatically from your GPU.
- **Fine-tuning:** render distance (2–16 chunks), simulation distance (2–8 chunks), entity distance, resolution scale, dynamic resolution (holds your FPS steady), high-resolution screens (caps the pixels drawn on Retina and 4K screens), FPS cap, and smooth lighting.
- **Lighting:** shading (Fancy, or Fast for older and low-power GPUs), sun and moon shadows (Off, Low, High, Ultra), bloom and light shafts, and an FPS counter (Gameplay tab).
- **Detail options:** ambient occlusion, fancy or fast leaves, leaf detail, 3D, flat or no clouds, particles, mipmapping, anti-aliasing, waving plants, animated water, weather, brightness, field of view, view bobbing and vignette.

**Controls:** mouse sensitivity, invert Y, auto-jump, and every key and mouse button can be rebound. Click a binding, then press the new key or button. Picking a key that's already used swaps the two.

**Audio:** master, music, sound effects and ambience volumes. Footsteps, digging, doors, splashes, monsters and guns use real recordings (all CC0, listed in `data/SOUND_CREDITS.md`); the music, ambience and everything else is synthesized live by the game. Caves echo, birds sing during the day and crickets chirp at night.

**Gameplay:** difficulty and keep-inventory for the current world, auto-collect for mined blocks, coordinates display and interface size.

## Default controls

| Key | Action |
| --- | --- |
| W A S D | Move (double-tap W to sprint; arrow keys turn) |
| Space | Jump · swim up · fly up |
| Left Shift | Sprint · fly down |
| C | Sneak (you won't walk off edges) |
| Left click | Hold to break · click to attack |
| Right click | Place · eat · use hoe, bucket, shears, bow or bone meal · open table, furnace or chest · sleep in a bedroll · trade with a villager · light a portal frame |
| Middle click | Pick the block you're looking at |
| 1–9 / wheel | Hotbar |
| E | Inventory (2×2 crafting, armor, recipe book) |
| 1–9 while hovering a slot | Swap that slot with the hotbar (in the inventory) |
| Double-click | Gather all of the held item into one stack (in the inventory) |
| Q | Drop one item (Ctrl+Q drops the stack) |
| Z | Zoom |
| F | Fly on/off (Creative) |
| F1 / F2 / F3 | Hide HUD / screenshot / debug info |
| F5 | Camera: first person, behind you, in front of you |
| R / V | Reload / inspect the gun you're holding (right-click aims down the sights) |
| Esc | Menu |

## What's in the world

- **Villages:** look for clusters of houses with a well, farms and lamp posts. Right-click a villager to trade: they buy wheat, coal, cobblestone, wool or meat for Amber, and sell food, tools, armor, glass, lanterns and more.
- **Structures:** mossy ruins, desert wells and pyramids, cobblestone watchtowers and dungeons hidden underground, many with loot chests.
- **The Emberdeep:** build a basalt frame with a 2×3 (or larger) opening and light it with an **Ember Striker** (iron + coal). Stand in the portal to travel. It's a scorched land of ashstone, lava seas, basalt spires and glowing glowcaps. Mine ember ore for ember shards, and smelt ashstone into ember bricks. Water boils away there.
- **The Skyreach:** build a frame of **ember bricks** and open it with a **Rift Key** (four ember shards around a diamond). Floating islands of voidstone and skymoss drift in a starlit void, with skybloom trees, crystals and void stalkers. Don't fall off the edge.
- **Guns:** build a **Gunsmith Bench** at a crafting table (iron, a crafting table and planks), then craft guns, ammo and attachments there. Put a gun and an attachment in the bench grid to fit it.
- **Bosses:** summon the **Cinder Tyrant** in the Emberdeep with an **Ember Effigy**; the **Void Wyrm** guards the Skyreach's home island. They drop **aetherite** (also mined deep in both dimensions with a diamond pickaxe) for the strongest tools and armor.
- **Skateboard:** right-click to ride, jump to ollie, click or right-click in the air for tricks.
- **Combat:** craft a **bow** (sticks and string) and **arrows** (bone and stick). Skeletons drop bones; **bone meal** ripens crops and grows saplings instantly.
- **Living world:** water and lava flow and dry up, sand and gravel fall, and leaves decay when their tree is cut down.
- **Terrain:** 10 biomes (plains, forest, birch forest, taiga, snowy tundra, desert, mountains, beaches, oceans and rivers), with caves, lava pools deep underground, frozen lakes and clay beds.
- **Textures:** detailed 32×32 procedural textures for every natural block, with seamless shading, wood grain, bark, rounded cobbles and ore crystals.
- **Lighting:** caves are dark. Torches and lanterns light them warmly, and holding one lights your surroundings as you walk. Nights are moonlit blue, and sunsets glow.
- **Weather:** rain, snow in cold biomes, and thunderstorms.
- **Animals:** pigs, cows and sheep (shear them for wool).
- **Monsters:** shamblers, skeleton archers, spiders and bog slimes come out in the dark. Shamblers and skeletons burn in sunlight; spiders only attack in darkness unless you hit them; slimes split in two. Ember imps and void stalkers roam the other dimensions.
- **Farming:** till grass with a hoe, plant seeds from tall grass, harvest wheat, and bake bread. Saplings grow into trees.
- **Survival:** health, hunger, breath and fall damage. Armor (leather, iron, diamond) reduces damage, and four difficulty levels change how hard it all hits.
- **Storage and sleep:** chests hold 27 stacks. Bedrolls set your spawn point and let you sleep through the night.
- **Smelting:** the furnace glows while it's burning. Ores become ingots, sand becomes glass, clay becomes bricks, and meat cooks.
- **Building:** over 75 blocks, including ladders, doors, dirt paths, bookshelves, ember bricks and crystals. Logs placed against a wall lie sideways, including slabs (placing a slab on a matching slab makes a full block), colored wool, bricks, mossy cobblestone and metal blocks.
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
| `js/03_worldgen.js` | Terrain generators (v1 for old worlds, v2 for new), biomes, rivers, caves, ores, trees |
| `js/03_structures.js` | Villages, ruins, temples, towers, dungeons, loot and trades |
| `js/03_dims.js` | The Emberdeep and Skyreach generators, portal rules |
| `js/04_light.js` | Sunlight and block-light flood fill |
| `js/05_mesher.js` | Chunk meshing: culling, AO, smooth light, block models |
| `js/06_workers.js` | Worker pool with main-thread fallback |
| `js/07_world.js` | Chunk storage, edits, raycasting, block updates (liquids, falling blocks, leaf decay) |
| `js/08_items.js` | Inventory, recipes, smelting |
| `js/09_physics.js` | Collision with block shapes, step-up, mob AI, dropped items |
| `js/10_textures.js` | Procedural pixel textures and icons |
| `js/11_audio.js` | Synthesized sound effects, ambience and music |
| `js/12_gl.js` / `js/13_render.js` | WebGL toolkit, lighting and shadow shaders, renderer, post effects |
| `js/12_models.js` | Painted character skins, mob and player models, animation |
| `js/14_settings.js` / `js/15_storage.js` | Settings and keybinds, IndexedDB world saves |
| `js/16_ui.js` / `js/17_game.js` | Interface and game loop |

Run the engine tests with `node tools/logic.test.js`.

## Version history

Major updates bump the first number (2.0, 3.0); fixes and small additions bump the second (2.1, 2.2).

- **5.4:**
  - **Faster rendering, the way Minecraft does it:** the world is drawn in 16-block sections, and sections hidden behind solid ground (caves you can't see into, the rock under hills) are skipped. Block faces pointing away from you aren't drawn, and terrain data is packed into less than half the memory. In our tests the game draws 25–60% fewer triangles for the same view.
  - **New settings:** Simulation distance (how far around you mobs move, crops grow and water flows; further land is still drawn) and Entity distance (how far away creatures are drawn and animated). Both are set by each preset.
  - **Smoother loading and building:** finished chunks reach the screen a few at a time instead of all at once, block updates no longer scan the whole world, and placing a torch or breaking a block rebuilds less of the world around it.
  - **Choose your graphics API:** OpenGL, DirectX 11 or Vulkan on Windows (**Launcher Options.bat**), Metal or OpenGL on a Mac (hold **Option** while opening the game). **Settings → Graphics** shows what's running and warns if your driver had to fall back.
  - **Own window or browser:** the game can open in its own window (default) or in a normal browser window: **Play in Browser.bat** or `mode=browser` on Windows, the Option-key menu on a Mac.
- **5.3:**
  - **Real sound effects:** footsteps now sound different on stone, grass, sand, gravel, snow and wood, and so do digging, breaking and placing. Doors creak, water splashes, explosions boom, shamblers growl, sheep bleat, and guns use real gunshot recordings (muffled when suppressed). Landing from a jump makes a footstep, and menu buttons click. Every recording is CC0 (public domain); see `data/SOUND_CREDITS.md`. Music and ambience are still made live by the game.
  - **More detailed blocks:** crafting tables, furnaces (with a glowing firebox), chests, beds, ladders, doors and glass are repainted at double resolution, as are flowers, tall grass and saplings. Grass, snow and sand have more natural detail.
  - **Nights are easier to see:** moonlight and the night sky give a little more light, and rain no longer blacks out the moon completely.
  - **Fixes:** quick clicks and taps are no longer missed when the frame rate is low.
- **5.2:**
  - **Runs faster on Macs and low-end PCs:** the sky no longer redraws behind the whole world, shadows are reused between frames instead of redrawn every frame, and particles are recycled. Medium and High run about 25–30% faster, and Low now draws a sharper picture at the same speed.
  - **Retina and 4K screens:** a new High-resolution screens setting (Full sharpness, Balanced, Performance) caps how many pixels are drawn before scaling up, a big speed-up on laptops. Dynamic resolution now adjusts more smoothly.
  - **New settings:** Shading (Fast skips shadows, water reflections and light through leaves for older or low-power GPUs) and Leaf detail. The first launch picks a better preset from your graphics card, processor and memory.
  - **Mac:** the game now draws through Metal, Apple's graphics system, which runs faster on Apple Silicon. If you see glitches, create a file named `use-opengl` in `~/Library/Application Support/Voxelcraft/` to switch back to OpenGL.
  - **Smoother, steadier movement:** the game now simulates at a fixed 60 steps a second whatever your frame rate, and draws movement between steps, so jumps, mobs and timers behave the same at 30 or 144 FPS. Below 20 FPS the game no longer slows to a crawl.
  - **Easier jumps:** you can still jump for a split second after running off a ledge, and a jump pressed just before landing is remembered.
  - **Camera shake** when you're hit, fire a gun, a boss roars or thunder cracks. Turning off view bobbing turns it off too.
  - **F3 overlay** shows frame time, draw calls, render resolution and shadow reuse.
- **5.1:**
  - **Held items:** tools, swords, bows and other items are now gripped properly in the hand in first and third person, instead of floating beside it.
  - **Aetherite:** a rare glowing ore deep in the Emberdeep and inside Skyreach islands (diamond pickaxe). Smelt it into ingots for a fifth tier of tools and armor.
  - **Bosses:** the Cinder Tyrant (summon it in the Emberdeep with an Ember Effigy) hurls fireballs, calls imps and slams down when enraged. The Void Wyrm circles the Skyreach's home island, spitting void orbs and diving at you. Both have health bars and drop aetherite and trophies.
  - **Skateboard:** craft from planks and iron, right-click to ride. Push with W, ollie with jump, and in the air click to kickflip, right-click to 360 shuvit and sneak to grab. Clean landings score combos; landing mid-trick bails.
  - **Guns:** a sidearm, a repeater (needs aetherite) and a scattergun, with magazines, recoil, spread, headshots, muzzle flash and casings. Right-click aims down the sights, R reloads and V inspects. An ammo counter shows on screen.
  - **Gunsmith Bench:** made at a crafting table. Guns, rounds, shells and attachments are crafted there. Put a gun and an attachment in its grid to fit a scope, extended magazine, suppressor or foregrip.
- **5.0:**
  - **Lighting and shaders:** per-pixel sunlight and moonlight with soft shadows from terrain, trees, mobs and you (new Shadows setting). Warm torchlight, sky reflections and sun glints on rippling water, light glowing through leaves, filmic tone mapping, and haze that brightens toward the sun. Optional bloom and light shafts.
  - **New terrain:** realistic continents, ridged mountains with snowy peaks, cliffs of bare rock and winding river valleys, generated 2.6× faster. New tree shapes: branching oaks, big oaks, tall birches, layered and tall spruces, bushes and fallen logs. Boulders, ore veins and softer, bushier leaves. Worlds made before 5.0 keep their original terrain.
  - **Villages:** wells, houses, smithies, farms, paths and lamp posts in oak, pine or sandstone styles. Farmers, smiths, builders, shepherds and butchers live there. Right-click one to trade for Amber.
  - **Structures:** ruins, desert wells and temples, watchtowers and hidden dungeons, with loot chests.
  - **Two new dimensions:** the Emberdeep (ashstone, lava seas, ember ore, glowcaps, ember imps), reached through a basalt frame lit with an Ember Striker; and the Skyreach (floating islands, skymoss, crystals, skybloom trees, void stalkers), reached through an ember brick frame opened with a Rift Key.
  - **Enemies:** skeleton archers that shoot from range, bog slimes that split when beaten, ember imps that set you alight, and teleporting void stalkers. The zombie is now the shambler.
  - **Characters:** painted skins and smoother animation for every mob, a player character (teal tunic, red scarf), F5 third-person views, and a character preview beside your armor slots.
  - **Items:** 3D held and dropped items with a visible arm. Also new: bow and arrows, bone meal, amber, ember shards, void pearls, crystal shards, skyfruit, dirt paths, bookshelves, sideways logs and more. Richer item art.
  - **Settings:** Shadows, Bloom and light shafts, and Show FPS counter.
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
