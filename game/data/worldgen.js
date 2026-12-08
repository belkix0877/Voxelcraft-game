// Voxelcraft data: world generation (v2 worlds). Plain data only (JSON-shaped) — no code.
// Changing these changes newly generated chunks of every v2 world.
// oreVeins: [block, veins per chunk, min y, max y, min size, max size]
VC.data('worldgen', {
  "oreVeins": [["COAL_ORE", 13, 6, 56, 6, 14], ["IRON_ORE", 9, 3, 42, 4, 9], ["GOLD_ORE", 2.4, 3, 26, 3, 7], ["DIAMOND_ORE", 1.1, 2, 15, 2, 5],
               ["GRAVEL", 2.5, 6, 50, 12, 24], ["DIRT", 2.5, 20, 56, 12, 24], ["CLAY", 0.6, 10, 30, 8, 14]],
  "treeGrid": 4,
  "treeMargin": 7
});
