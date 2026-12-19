// Voxelcraft data: natural spawning. Plain data only (JSON-shaped) — no code.
// Every `interval` seconds each group whose dimension matches tries up to `tries` random spots
// `dist` [min, max] blocks from the player and spawns one pick (or a herd) if under `cap`.
// where: "grass" (sunlit grass), "dark" (light ≤ maxLight; caveChance of trying underground),
//        "surface" (any solid, non-lava ground)
// types: [mob, weight] · despawn: blocks from the player beyond which mobs are removed
VC.data('spawns', {
  "interval": 1,
  "despawn": { "hostile": 72, "passive": 110, "boss": 220 },
  "villageRadius": 72,
  "groups": [
    { "name": "animals", "dims": ["over"], "hostile": false, "cap": 10, "tries": 4, "dist": [24, 56], "where": "grass", "minSky": 12, "herd": [1, 3],
      "types": [["pig", 0.4], ["cow", 0.3], ["sheep", 0.3]] },
    { "name": "mosslings", "dims": ["over"], "hostile": false, "cap": 2, "capOwn": true, "tries": 1, "chance": 0.05, "dist": [28, 52], "where": "grass",
      "minSky": 12, "herd": [1, 2], "biomes": ["Forest", "Birch Forest", "Plains"], "twilight": true, "types": [["mossling", 1]] },
    { "name": "night", "dims": ["over"], "hostile": true, "cap": 10, "tries": 8, "dist": [20, 44], "where": "dark", "maxLight": 6, "caveChance": 0.5,
      "types": [["zombie", 0.42], ["spider", 0.24], ["skeleton", 0.24], ["slime", 0.1]] },
    { "name": "emberdeep", "dims": ["ember"], "hostile": true, "cap": 9, "tries": 6, "dist": [16, 40], "where": "surface",
      "types": [["imp", 0.7], ["skeleton", 0.3]] },
    { "name": "skyreach", "dims": ["sky"], "hostile": true, "cap": 6, "tries": 6, "dist": [16, 40], "where": "surface",
      "types": [["stalker", 1]] }
  ],
  "bosses": [
    { "type": "wyrm", "dim": "sky", "radius": 110, "at": [42, 54, 0] }
  ]
});
