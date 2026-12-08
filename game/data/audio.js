// Voxelcraft data: which recorded sound (data/sounds.js) plays for each game sound.
// Plain data only (JSON-shaped) — no code. Anything not listed keeps its synthesized sound.
// materials: block sound material -> recording, per kind of action
// names: game sound -> [recording, pitch (playback rate), volume]
// layer: game sounds that play the recording AND the synthesized version together
// voices: most copies of one recording playing at once (oldest stops)
VC.data('audio', {
  "materials": {
    "step":  { "stone": "step_stone", "metal": "step_stone", "glass": "step_stone", "wood": "step_wood", "grass": "step_grass", "gravel": "step_gravel", "sand": "step_sand", "snow": "step_snow" },
    "dig":   { "stone": "dig_stone", "metal": "dig_stone", "glass": "dig_stone", "wood": "dig_wood", "grass": "step_grass", "gravel": "step_gravel", "sand": "step_sand", "snow": "step_snow" },
    "break": { "stone": "break_stone", "metal": "metal", "glass": "break_glass", "wood": "break_wood", "grass": "step_grass", "gravel": "step_gravel", "sand": "step_sand", "snow": "step_snow" },
    "place": { "stone": "place_stone", "metal": "metal", "glass": "place_stone", "wood": "place_wood", "grass": "step_grass", "gravel": "step_gravel", "sand": "step_sand", "snow": "step_snow" }
  },
  "volume": { "step": 0.55, "dig": 0.8, "break": 1.0, "place": 0.85 },
  "names": {
    "splash": ["splash", 1, 0.8],
    "boom": ["boom", 1, 1],
    "hurt": ["hit", 0.9, 0.9],
    "hitmark": ["hit", 1.15, 0.45],
    "headshot": ["hit", 1.3, 0.6],
    "zombie": ["zombie", 0.95, 0.75],
    "stalker": ["zombie", 0.62, 0.6],
    "roar": ["zombie", 0.5, 1],
    "slime": ["slime", 1, 0.7],
    "sheep": ["sheep", 1, 0.8],
    "click": ["click", 1, 0.7],
    "cloth": ["cloth", 1, 0.8],
    "glass": ["break_glass", 1, 0.9],
    "metal": ["metal", 1, 0.8],
    "gun_sidearm": ["gun_sidearm", 1, 1],
    "gun_repeater": ["gun_repeater", 1, 0.95],
    "gun_scatter": ["gun_scatter", 1, 1],
    "pump": ["pump", 1, 0.9],
    "magout": ["magout", 1, 0.8],
    "magin": ["magin", 1, 0.8],
    "dryfire": ["dryfire", 1, 0.8]
  },
  "doors": { "open": "door_open", "close": "door_close" },
  "layer": ["hurt", "roar", "boom", "headshot", "break"],
  "voices": { "gun_repeater": 6, "step_stone": 3, "step_grass": 3, "step_sand": 3, "step_gravel": 3, "step_snow": 3, "step_wood": 3 },
  "pitchJitter": 0.07
});
