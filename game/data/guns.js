// Voxelcraft data: guns. Plain data only (JSON-shaped) — no code.
// mag: rounds · dmg per pellet · rate: seconds between shots · reload: seconds
// spread/spreadAdd: radians (base, added per shot) · recoil: radians of kick · ammo: item name
VC.data('guns', {
  "SIDEARM":    { "kind": "sidearm",  "mag": 12, "dmg": 5,   "rate": 0.17,  "auto": false, "reload": 1.35, "spread": 0.008, "spreadAdd": 0.01,  "recoil": 0.035, "ammo": "ROUNDS", "pellets": 1, "twoHand": false },
  "REPEATER":   { "kind": "repeater", "mag": 30, "dmg": 4,   "rate": 0.095, "auto": true,  "reload": 2.1,  "spread": 0.01,  "spreadAdd": 0.006, "recoil": 0.018, "ammo": "ROUNDS", "pellets": 1, "twoHand": true },
  "SCATTERGUN": { "kind": "scatter",  "mag": 6,  "dmg": 2.6, "rate": 0.8,   "auto": false, "reload": 0.5,  "spread": 0.07,  "spreadAdd": 0,     "recoil": 0.09,  "ammo": "SHELLS", "pellets": 9, "twoHand": true, "shells": true, "pump": true }
});
