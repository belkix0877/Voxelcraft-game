// Voxelcraft data: creatures. Plain data only (JSON-shaped) — no code.
// w/h: hitbox in blocks · hp · speed: blocks/s · dmg: hearts×2 per hit
// drops: [item, min, max, chance (default 1), condition ("unsheared" | "small")]
VC.data('mobs', {
  "pig":      { "w": 0.9, "h": 0.9,  "hp": 10,  "speed": 1.4, "hostile": false, "drops": [["PORK", 1, 3]] },
  "cow":      { "w": 0.9, "h": 1.4,  "hp": 10,  "speed": 1.3, "hostile": false, "drops": [["BEEF", 1, 3], ["LEATHER", 0, 2]] },
  "sheep":    { "w": 0.9, "h": 1.3,  "hp": 8,   "speed": 1.3, "hostile": false, "drops": [["MUTTON", 1, 2], ["WOOL", 1, 1, 1, "unsheared"]] },
  "zombie":   { "w": 0.6, "h": 1.95, "hp": 20,  "speed": 2.4, "hostile": true, "dmg": 3, "drops": [["FLESH", 0, 2]] },
  "skeleton": { "w": 0.6, "h": 1.9,  "hp": 20,  "speed": 2.3, "hostile": true, "dmg": 3, "ranged": true, "burns": true, "drops": [["BONE", 0, 2], ["ARROW", 0, 2]] },
  "slime":    { "w": 0.9, "h": 0.9,  "hp": 8,   "speed": 2.6, "hostile": true, "dmg": 2, "hops": true, "drops": [["SLIMEBALL", 0, 2, 1, "small"]] },
  "imp":      { "w": 0.6, "h": 0.95, "hp": 10,  "speed": 3.6, "hostile": true, "dmg": 3, "flies": true, "ignites": true, "drops": [["EMBER_SHARD", 1, 1, 0.5]] },
  "stalker":  { "w": 0.6, "h": 2.6,  "hp": 30,  "speed": 3.2, "hostile": true, "dmg": 5, "teleports": true, "drops": [["STORM_PLUME", 1, 1, 0.6]] },
  "tyrant":   { "w": 1.8, "h": 3.4,  "hp": 300, "speed": 2.6, "hostile": true, "dmg": 8, "boss": true, "name": "The Cinder Tyrant",
                "drops": [["TYRANT_HEART", 1, 1], ["AETHER_INGOT", 3, 5], ["EMBER_SHARD", 8, 14], ["AMBER", 6, 11]] },
  "wyrm":     { "w": 1.6, "h": 1.6,  "hp": 400, "speed": 11,  "hostile": true, "dmg": 9, "boss": true, "name": "The Void Wyrm",
                "drops": [["WYRM_SCALE", 6, 10], ["AETHER_INGOT", 4, 7], ["STORM_PLUME", 4, 7], ["AMBER", 8, 15]] },
  "villager": { "w": 0.6, "h": 1.8,  "hp": 20,  "speed": 1.3, "hostile": false, "dmg": 0, "drops": [] },
  "spider":   { "w": 1.3, "h": 0.85, "hp": 16,  "speed": 3.1, "hostile": true, "dmg": 2, "drops": [["STRING", 0, 2]] },
  "mossling": { "w": 0.62, "h": 0.7, "hp": 30,  "speed": 1.5, "hostile": false, "dmg": 0, "drops": [] }
});
