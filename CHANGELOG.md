# Voxelcraft changelog

The game was rebuilt in Godot 4 as a Windows and macOS app (versions below 1.0 were play-test builds).
The history of the original browser version (1.0–5.4) is in `legacy-web/CHANGELOG.md`.

- **1.0.0:**
  - **Far terrain:** hills, coasts and seas now reach the horizon instead of fading into fog. A new
    Far terrain setting (Off, Near, Far) is set by each preset. It's drawn simply and costs little. Its seas reflect the sky
    like the real water does.
  - **Finding your way:** a compass along the top of the screen, a minimap (three sizes, zoom, optionally
    turning with you), a full-screen map of everywhere you've been (M), waypoints (B, or right-click the map)
    with names and colours, and a marker where you last died.
  - **Controllers:** Xbox, PlayStation and Switch Pro pads, with matching button prompts. Settings has
    sensitivity, response curve, deadzone, aim assist, vibration and button rebinding. Menus have a
    controller cursor.
  - **Faster on modest computers:** with shadows off, the terrain skips a whole lighting pass at no cost in
    looks. Low shadows draw the world twice instead of four times. The first launch picks a preset for
    your graphics: Low for Intel and software graphics, Medium otherwise.
  - **A controls card** shows the main keys (or controller buttons) the first time you enter a world.
    Settings → Interface brings it back.
  - **Tooltips** for tools, weapons, ammo and attachments, and a saving indicator.
  - **F1** (hide interface) now also hides your arm and held item, for clean screenshots.
  - **Fixes:** a furnace opened while empty could swallow what you put in it. Guns lost their magazine and
    attachments when moved into a full inventory, dropped or spilled from a broken chest. Number keys over
    a villager's trade icons could delete a hotbar item. Dying with a screen open kept the items on the
    cursor. The bow fired when a screen opened. The Cinder Tyrant could be summoned inside rock and called
    imps without limit. Arrows missed the Void Wyrm's body. Creatures and items that fell out of the world
    were never cleaned up. A damaged world file can no longer make the game run out of memory. The
    loading screen no longer shows through the portal swirl while travelling.
- **0.3.1:** fixed a crash at launch on Macs after the graphics API was switched. Macs start on OpenGL, and
  a new graphics API is tried in a test launch before it's kept. The app reports its real version.
- **0.3.0:** everything the browser version had: flowing water and lava, falling sand, leaf decay, farming,
  doors, ladders, beds, slabs, a visible arm and 3D held items, third-person views, the bow, guns and the
  skateboard, villages and villagers, ruins, towers, temples and dungeons, weather, real sounds, ambience
  and music, and the Emberdeep and the Skyreach with their creatures and bosses.
- **0.2.1:** performance: Retina-aware 3D resolution, dynamic resolution, a working Metal option, and the
  F3 frame-time breakdown.
- **0.2.0:** survival: health, hunger, breath, armor, inventory, crafting, the recipe book, furnaces, chests,
  dropped items, tools in tiers, animals and monsters, death and respawn, world saves.
- **0.1.0:** the core: terrain generation, lighting, chunk streaming, the player, menus and the HUD.
