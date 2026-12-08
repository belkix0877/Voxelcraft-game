// Voxelcraft data: chest loot by structure. Plain data only (JSON-shaped) — no code.
// rolls: [min, max] picks · items: [item, min count, max count, weight]
// item names: I.* / B.* names, "tool:<type>:<tier>", "armor:<material 0-3>:<piece 0-3>"
VC.data('loot', {
  "1": { "name": "house", "rolls": [3, 6], "items": [["BREAD", 1, 3, 4], ["APPLE", 1, 3, 4], ["WHEAT", 2, 6, 3], ["SEEDS", 2, 5, 3], ["TORCH", 2, 6, 3], ["STICK", 2, 8, 2], ["AMBER", 1, 2, 1], ["OAK_SAPLING", 1, 2, 2]] },
  "2": { "name": "smith", "rolls": [3, 6], "items": [["IRON", 1, 4, 5], ["COAL", 2, 8, 4], ["BREAD", 1, 3, 2], ["tool:pickaxe:3", 1, 1, 1], ["tool:sword:3", 1, 1, 1], ["armor:1:0", 1, 1, 1], ["GOLD", 1, 3, 2], ["AMBER", 1, 3, 2], ["DIAMOND", 1, 1, 0.4]] },
  "3": { "name": "ruin", "rolls": [2, 5], "items": [["COAL", 1, 5, 4], ["IRON", 1, 3, 3], ["GOLD", 1, 2, 2], ["STRING", 1, 4, 2], ["FLESH", 1, 4, 3], ["tool:pickaxe:2", 1, 1, 1], ["AMBER", 1, 3, 2], ["BUCKET", 1, 1, 1]] },
  "4": { "name": "temple", "rolls": [4, 7], "items": [["GOLD", 2, 6, 4], ["DIAMOND", 1, 3, 2], ["IRON", 2, 5, 3], ["AMBER", 2, 6, 3], ["FLESH", 2, 6, 3], ["GOLD_BLOCK", 1, 1, 0.5], ["armor:2:0", 1, 1, 0.4], ["tool:sword:4", 1, 1, 0.4]] },
  "5": { "name": "dungeon", "rolls": [3, 7], "items": [["IRON", 1, 5, 4], ["GOLD", 1, 4, 3], ["DIAMOND", 1, 2, 1.2], ["STRING", 2, 6, 3], ["FLESH", 2, 6, 3], ["BUCKET", 1, 1, 1], ["AMBER", 2, 5, 2], ["armor:1:1", 1, 1, 0.6], ["BREAD", 1, 3, 2]] }
});
