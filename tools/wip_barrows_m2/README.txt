Barrows M2 (traps), work in progress, kept here so it survives a lost session.
Already in the game data: blocks 81 Pressure Plate, 82 Dart Wall, 83 Cracked Stone Bricks (blocks.json,
block_ids.json, atlas tiles 105-107 painted by legacy-web/game/js/10_textures.js and exported with
tools/export_atlas.js), and godot/world/traps.gd (not wired in yet).
To finish: run patch_barrows.py (adds Blocks constants, the trap hall room type, the pit slime in
BarrowManager, trap darts in arrow.gd/mob_manager.gd, Traps in main.gd and dimensions.gd), copy the two
tests into godot/tests/ without the .txt, run them, update GOLDEN2 in test_barrows.gd (the layout deal
changes), screenshot a trap hall, then the full suite.
