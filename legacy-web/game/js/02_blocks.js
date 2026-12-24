VC.module('blocks', function () {
// ───────────────────────── blocks, items, tools, armor ─────────────────────────
const CS = 16, CH = 64, SEA = 24, VOL = CS * CS * CH;

const TILE_NAMES = [
  'grass_top', 'grass_side', 'dirt', 'stone', 'cobble', 'sand', 'water', 'oak_log', 'oak_log_top', 'oak_leaves',
  'oak_leaves_o', 'oak_planks', 'bedrock', 'coal_ore', 'iron_ore', 'gold_ore', 'diamond_ore', 'snow', 'snow_side', 'cactus_side',
  'cactus_top', 'gravel', 'table_top', 'table_side', 'table_front', 'furnace_front', 'furnace_side', 'furnace_top', 'furnace_lit', 'glass',
  'sandstone_top', 'sandstone_side', 'stonebrick', 'birch_log', 'birch_log_top', 'birch_leaves', 'birch_leaves_o', 'birch_planks', 'pine_log', 'pine_log_top',
  'pine_leaves', 'pine_leaves_o', 'pine_planks', 'tall_grass', 'red_flower', 'yellow_flower', 'blue_flower', 'dead_bush', 'oak_sapling', 'birch_sapling',
  'pine_sapling', 'torch', 'lantern', 'chest_top', 'chest_side', 'chest_front', 'bed_top', 'bed_side', 'clay', 'bricks',
  'wool_white', 'wool_red', 'wool_yellow', 'wool_blue', 'farmland', 'wheat0', 'wheat1', 'wheat2', 'wheat3', 'hay_top',
  'hay_side', 'lava', 'ice', 'mossy_cobble', 'iron_block', 'gold_block', 'diamond_block', 'basalt_top', 'basalt_side', 'ladder',
  'door_bottom', 'door_top', 'path_top', 'bookshelf',
  'ashstone', 'cinder', 'ember_ore', 'glowcap', 'charwood', 'charwood_top', 'ember_bricks', 'ember_portal',
  'voidstone', 'skymoss_top', 'skymoss_side', 'crystal', 'bloom_leaves', 'bloom_leaves_o', 'sky_portal', 'aether_ore',
  'gunsmith_top', 'gunsmith_side', 'gunsmith_front',
  'mill_top', 'mill_side',
  'pressure_plate', 'dart_wall', 'stonebrick_cracked', 'barrow_seal',
];
const TILE = {};
TILE_NAMES.forEach((n, i) => (TILE[n] = i));
const ATLAS_COLS = 16, CRACK_BASE = 128, ITEM_TILE_BASE = 144;

const B = {
  AIR: 0, GRASS: 1, DIRT: 2, STONE: 3, COBBLE: 4, SAND: 5, WATER: 6, LOG: 7, LEAVES: 8, PLANKS: 9, BEDROCK: 10,
  COAL_ORE: 11, IRON_ORE: 12, GOLD_ORE: 13, DIAMOND_ORE: 14, SNOW_GRASS: 15, CACTUS: 16, GRAVEL: 17,
  TABLE: 18, FURNACE: 19, GLASS: 20, SANDSTONE: 21, STONEBRICK: 22, FURNACE_LIT: 23,
  BIRCH_LOG: 24, BIRCH_LEAVES: 25, BIRCH_PLANKS: 26, PINE_LOG: 27, PINE_LEAVES: 28, PINE_PLANKS: 29,
  TALL_GRASS: 30, RED_FLOWER: 31, YELLOW_FLOWER: 32, BLUE_FLOWER: 33, DEAD_BUSH: 34,
  OAK_SAPLING: 35, BIRCH_SAPLING: 36, PINE_SAPLING: 37, TORCH: 38, LANTERN: 39, CHEST: 40, BEDROLL: 41,
  CLAY: 42, BRICKS: 43, WOOL: 44, WOOL_RED: 45, WOOL_YELLOW: 46, WOOL_BLUE: 47, FARMLAND: 48, WHEAT: 49, HAY: 50,
  LAVA: 51, ICE: 52, MOSSY_COBBLE: 53, COBBLE_SLAB: 54, PLANK_SLAB: 55, BRICK_SLAB: 56, SANDSTONE_SLAB: 57,
  IRON_BLOCK: 58, GOLD_BLOCK: 59, DIAMOND_BLOCK: 60, BASALT: 61, LADDER: 62, DOOR: 63, PATH: 64, BOOKSHELF: 65,
  // the Emberdeep
  ASHSTONE: 66, CINDER: 67, EMBER_ORE: 68, GLOWCAP: 69, CHARWOOD: 70, EMBER_BRICKS: 71, EMBER_PORTAL: 72,
  // the Skyreach
  VOIDSTONE: 73, SKYMOSS: 74, CRYSTAL: 75, BLOOM_LEAVES: 76, SKY_PORTAL: 77,
  // found in both
  AETHER_ORE: 78, GUNSMITH: 79, ORE_MILL: 80, PRESSURE_PLATE: 81, DART_WALL: 82, CRACKED_BRICK: 83, BARROW_SEAL: 84,
};
const I = {
  STICK: 100, COAL: 101, IRON: 102, GOLD: 103, DIAMOND: 104, CLAY_BALL: 105, BRICK: 106, SEEDS: 107, WHEAT: 108, BREAD: 109,
  PORK: 130, COOKED_PORK: 131, FLESH: 132, APPLE: 133, BEEF: 134, STEAK: 135, MUTTON: 136, COOKED_MUTTON: 137,
  LEATHER: 138, STRING: 139, BUCKET: 140, WATER_BUCKET: 141, LAVA_BUCKET: 142, SHEARS: 143,
  RED_DYE: 144, YELLOW_DYE: 145, BLUE_DYE: 146, DOOR: 147, AMBER: 148,
  // 150-161 are armor
  BONE: 162, BONE_MEAL: 163, ARROW: 164, BOW: 165, SLIMEBALL: 166,
  EMBER_SHARD: 167, EMBER_STRIKER: 168, RIFT_KEY: 169, STORM_PLUME: 170, CRYSTAL_SHARD: 171, SKYFRUIT: 172, ROASTED_GLOWCAP: 173,
  RAW_AETHER: 174, AETHER_INGOT: 175, // 176-180 aetherite tools, 181-184 aetherite armor
  EMBER_EFFIGY: 185, TYRANT_HEART: 186, WYRM_SCALE: 187, SKATEBOARD: 188,
  SIDEARM: 189, REPEATER: 190, SCATTERGUN: 191, ROUNDS: 192, SHELLS: 193,
  SCOPE: 194, EXT_MAG: 195, SUPPRESSOR: 196, FOREGRIP: 197,
  SATCHEL: 198, IRON_SATCHEL: 199, IRON_DUST: 200, GOLD_DUST: 201,
};
const LOGS = [B.LOG, B.BIRCH_LOG, B.PINE_LOG, B.CHARWOOD], PLANKS = [B.PLANKS, B.BIRCH_PLANKS, B.PINE_PLANKS];
const LEAVES = [B.LEAVES, B.BIRCH_LEAVES, B.PINE_LEAVES, B.BLOOM_LEAVES], WOOLS = [B.WOOL, B.WOOL_RED, B.WOOL_YELLOW, B.WOOL_BLUE];

// model boxes in block units
const BOX = {
  full: [0, 0, 0, 1, 1, 1], slab: [0, 0, 0, 1, 0.5, 1], farmland: [0, 0, 0, 1, 15 / 16, 1],
  chest: [1 / 16, 0, 1 / 16, 15 / 16, 14 / 16, 15 / 16], bed: [0, 0, 0, 1, 9 / 16, 1],
  torch: [7 / 16, 0, 7 / 16, 9 / 16, 10 / 16, 9 / 16], lantern: [5 / 16, 0, 5 / 16, 11 / 16, 9 / 16, 11 / 16],
  plant: [0.18, 0, 0.18, 0.82, 0.8, 0.82], crop: [0, 0, 0, 1, 0.35, 1], liquid: [0, 0, 0, 1, 0.875, 1],
};

// thin plate against one side of the cell; s is the direction the plate faces (FACING order)
const PLATE = (t) => [[0, 0, 0, 1, 1, t], [1 - t, 0, 0, 1, 1, 1], [0, 0, 1 - t, 1, 1, 1], [0, 0, 0, t, 1, 1]];
const LADDER_BOX = PLATE(2 / 16), DOOR_BOX = PLATE(3 / 16);
// portal sheets: meta 0 spans x (thin in z), meta 1 spans z
const PORTAL_BOX_X = [0, 0, 6 / 16, 1, 1, 10 / 16], PORTAL_BOX_Z = [6 / 16, 0, 0, 10 / 16, 1, 1];
// door meta: bits 0-1 facing, bit 2 open, bit 3 top half
const DOOR_OPEN = 4, DOOR_TOP = 8;

const BLOCKS = [];
function defBlock(id, name, o) {
  const t = o.tex;
  let tex;
  if (typeof t === 'string') tex = [TILE[t], TILE[t], TILE[t], TILE[t]];
  else { tex = [TILE[t[0]], TILE[t[1]], TILE[t[2]], TILE[t[3] || t[1]]]; } // top, side, bottom, front
  if (tex.some((v) => v === undefined)) throw new Error('missing tile for ' + name);
  const model = o.model || 'cube';
  const cubeLike = model === 'cube';
  BLOCKS[id] = {
    id, name, tex, model,
    hard: o.hard ?? 1, tool: o.tool || null, tier: o.tier || 0,
    drop: o.drop === undefined ? id : o.drop,
    solid: o.solid ?? !['cross', 'crop', 'torch', 'liquid', 'ladder'].includes(model),
    opaque: o.opaque ?? (cubeLike && (o.layer || 0) === 0),
    layer: o.layer ?? (['cross', 'crop', 'torch', 'ladder', 'door'].includes(model) ? 1 : 0),
    box: o.box || (model === 'ladder' ? LADDER_BOX[0] : model === 'door' ? DOOR_BOX[0] : null) || BOX[{ slab: 'slab', farmland: 'farmland', chest: 'chest', bed: 'bed', torch: 'torch', lantern: 'lantern', cross: 'plant', crop: 'crop', liquid: 'liquid' }[model]] || BOX.full,
    emit: o.emit || 0, atten: o.atten || 0, tint: o.tint || null, wave: o.wave || 0,
    interact: o.interact || null, fuel: o.fuel || 0, sound: o.sound || 'stone',
    support: o.support || null, replace: !!o.replace, facing: !!o.facing, fullDrop: o.fullDrop,
    hidden: !!o.hidden, slabOf: o.slabOf || 0, climb: !!o.climb, falls: !!o.falls, axis: !!o.axis,
  };
}
const SOIL = [B.GRASS, B.DIRT, B.SNOW_GRASS, B.FARMLAND];
defBlock(B.AIR, 'Air', { tex: 'stone', solid: false, opaque: false, hard: -1, drop: 0, hidden: true });
defBlock(B.GRASS, 'Grass Block', { tex: ['grass_top', 'grass_side', 'dirt'], hard: 0.6, tool: 'shovel', drop: B.DIRT, sound: 'grass', tint: 'top' });
defBlock(B.DIRT, 'Dirt', { tex: 'dirt', hard: 0.5, tool: 'shovel', sound: 'gravel' });
defBlock(B.STONE, 'Stone', { tex: 'stone', hard: 1.5, tool: 'pickaxe', tier: 1, drop: B.COBBLE });
defBlock(B.COBBLE, 'Cobblestone', { tex: 'cobble', hard: 2, tool: 'pickaxe', tier: 1 });
defBlock(B.SAND, 'Sand', { tex: 'sand', hard: 0.5, tool: 'shovel', sound: 'sand', falls: true });
defBlock(B.WATER, 'Water', { tex: 'water', model: 'liquid', solid: false, opaque: false, layer: 2, hard: -1, drop: 0, atten: 1, replace: true, sound: 'water', hidden: true });
defBlock(B.LOG, 'Oak Log', { tex: ['oak_log_top', 'oak_log', 'oak_log_top'], hard: 2, tool: 'axe', fuel: 6, sound: 'wood', axis: true });
const leafDrop = (sap) => (r) => (r < 0.05 ? [[sap, 1]] : r < 0.1 ? [[I.APPLE, 1]] : r < 0.15 ? [[I.STICK, 1]] : []);
defBlock(B.LEAVES, 'Oak Leaves', { tex: 'oak_leaves', hard: 0.2, tool: 'shears', opaque: false, layer: 1, drop: leafDrop(B.OAK_SAPLING), atten: 1, sound: 'grass', tint: 'all', wave: 2 });
defBlock(B.PLANKS, 'Oak Planks', { tex: 'oak_planks', hard: 2, tool: 'axe', fuel: 6, sound: 'wood' });
defBlock(B.BEDROCK, 'Bedrock', { tex: 'bedrock', hard: Infinity, drop: 0 });
defBlock(B.COAL_ORE, 'Coal Ore', { tex: 'coal_ore', hard: 3, tool: 'pickaxe', tier: 1, drop: I.COAL });
defBlock(B.IRON_ORE, 'Iron Ore', { tex: 'iron_ore', hard: 3, tool: 'pickaxe', tier: 2 });
defBlock(B.GOLD_ORE, 'Gold Ore', { tex: 'gold_ore', hard: 3, tool: 'pickaxe', tier: 3 });
defBlock(B.DIAMOND_ORE, 'Diamond Ore', { tex: 'diamond_ore', hard: 3, tool: 'pickaxe', tier: 3, drop: I.DIAMOND });
defBlock(B.SNOW_GRASS, 'Snowy Grass', { tex: ['snow', 'snow_side', 'dirt'], hard: 0.6, tool: 'shovel', drop: B.DIRT, sound: 'snow' });
defBlock(B.CACTUS, 'Cactus', { tex: ['cactus_top', 'cactus_side', 'cactus_top'], hard: 0.4, sound: 'cloth', support: [B.SAND, B.CACTUS] });
defBlock(B.GRAVEL, 'Gravel', { tex: 'gravel', hard: 0.6, tool: 'shovel', sound: 'gravel', falls: true });
defBlock(B.TABLE, 'Crafting Table', { tex: ['table_top', 'table_side', 'oak_planks', 'table_front'], hard: 2.5, tool: 'axe', interact: 'table', fuel: 6, sound: 'wood', facing: true });
defBlock(B.FURNACE, 'Furnace', { tex: ['furnace_top', 'furnace_side', 'furnace_top', 'furnace_front'], hard: 3.5, tool: 'pickaxe', tier: 1, interact: 'furnace', facing: true });
defBlock(B.GLASS, 'Glass', { tex: 'glass', hard: 0.3, opaque: false, layer: 1, drop: 0, sound: 'glass' });
defBlock(B.SANDSTONE, 'Sandstone', { tex: ['sandstone_top', 'sandstone_side', 'sandstone_top'], hard: 0.8, tool: 'pickaxe', tier: 1 });
defBlock(B.STONEBRICK, 'Stone Bricks', { tex: 'stonebrick', hard: 1.5, tool: 'pickaxe', tier: 1 });
defBlock(B.FURNACE_LIT, 'Lit Furnace', { tex: ['furnace_top', 'furnace_side', 'furnace_top', 'furnace_lit'], hard: 3.5, tool: 'pickaxe', tier: 1, interact: 'furnace', drop: B.FURNACE, emit: 13, facing: true, hidden: true });
defBlock(B.BIRCH_LOG, 'Birch Log', { tex: ['birch_log_top', 'birch_log', 'birch_log_top'], hard: 2, tool: 'axe', fuel: 6, sound: 'wood', axis: true });
defBlock(B.BIRCH_LEAVES, 'Birch Leaves', { tex: 'birch_leaves', hard: 0.2, tool: 'shears', opaque: false, layer: 1, drop: leafDrop(B.BIRCH_SAPLING), atten: 1, sound: 'grass', wave: 2 });
defBlock(B.BIRCH_PLANKS, 'Birch Planks', { tex: 'birch_planks', hard: 2, tool: 'axe', fuel: 6, sound: 'wood' });
defBlock(B.PINE_LOG, 'Pine Log', { tex: ['pine_log_top', 'pine_log', 'pine_log_top'], hard: 2, tool: 'axe', fuel: 6, sound: 'wood', axis: true });
defBlock(B.PINE_LEAVES, 'Pine Needles', { tex: 'pine_leaves', hard: 0.2, tool: 'shears', opaque: false, layer: 1, drop: leafDrop(B.PINE_SAPLING), atten: 1, sound: 'grass', wave: 2 });
defBlock(B.PINE_PLANKS, 'Pine Planks', { tex: 'pine_planks', hard: 2, tool: 'axe', fuel: 6, sound: 'wood' });
const plant = (o) => Object.assign({ model: 'cross', hard: 0, sound: 'grass', support: SOIL, wave: 1 }, o);
defBlock(B.TALL_GRASS, 'Tall Grass', plant({ tex: 'tall_grass', drop: (r) => (r < 0.14 ? [[I.SEEDS, 1]] : []), tint: 'all', replace: true }));
defBlock(B.RED_FLOWER, 'Red Flower', plant({ tex: 'red_flower' }));
defBlock(B.YELLOW_FLOWER, 'Yellow Flower', plant({ tex: 'yellow_flower' }));
defBlock(B.BLUE_FLOWER, 'Blue Flower', plant({ tex: 'blue_flower' }));
defBlock(B.DEAD_BUSH, 'Dead Bush', plant({ tex: 'dead_bush', support: [B.SAND], drop: (r) => (r < 0.5 ? [[I.STICK, 1]] : []), fuel: 1, replace: true }));
defBlock(B.OAK_SAPLING, 'Oak Sapling', plant({ tex: 'oak_sapling', fuel: 2 }));
defBlock(B.BIRCH_SAPLING, 'Birch Sapling', plant({ tex: 'birch_sapling', fuel: 2 }));
defBlock(B.PINE_SAPLING, 'Pine Sapling', plant({ tex: 'pine_sapling', fuel: 2 }));
defBlock(B.TORCH, 'Torch', { tex: 'torch', model: 'torch', hard: 0, emit: 14, sound: 'wood', support: 'attach', wave: 0 });
defBlock(B.LANTERN, 'Lantern', { tex: 'lantern', model: 'lantern', hard: 1.2, tool: 'pickaxe', emit: 15, opaque: false, layer: 1, sound: 'metal' });
defBlock(B.CHEST, 'Chest', { tex: ['chest_top', 'chest_side', 'chest_top', 'chest_front'], model: 'chest', hard: 2.5, tool: 'axe', interact: 'chest', fuel: 6, sound: 'wood', opaque: false, facing: true });
defBlock(B.BEDROLL, 'Bedroll', { tex: ['bed_top', 'bed_side', 'oak_planks'], model: 'bed', hard: 0.4, interact: 'bed', opaque: false, sound: 'cloth', facing: true });
defBlock(B.CLAY, 'Clay', { tex: 'clay', hard: 0.6, tool: 'shovel', drop: (r) => [[I.CLAY_BALL, 4]], sound: 'gravel' });
defBlock(B.BRICKS, 'Bricks', { tex: 'bricks', hard: 2, tool: 'pickaxe', tier: 1 });
defBlock(B.WOOL, 'White Wool', { tex: 'wool_white', hard: 0.8, tool: 'shears', sound: 'cloth' });
defBlock(B.WOOL_RED, 'Red Wool', { tex: 'wool_red', hard: 0.8, tool: 'shears', sound: 'cloth' });
defBlock(B.WOOL_YELLOW, 'Yellow Wool', { tex: 'wool_yellow', hard: 0.8, tool: 'shears', sound: 'cloth' });
defBlock(B.WOOL_BLUE, 'Blue Wool', { tex: 'wool_blue', hard: 0.8, tool: 'shears', sound: 'cloth' });
defBlock(B.FARMLAND, 'Farmland', { tex: ['farmland', 'dirt', 'dirt'], model: 'farmland', opaque: false, hard: 0.6, tool: 'shovel', drop: B.DIRT, sound: 'gravel' });
defBlock(B.WHEAT, 'Wheat Crop', { tex: 'wheat0', model: 'crop', hard: 0, sound: 'grass', support: [B.FARMLAND], wave: 1, hidden: true,
  drop: (r, meta) => (meta >= 7 ? [[I.WHEAT, 1], [I.SEEDS, 1 + Math.floor(r * 3)]] : [[I.SEEDS, 1]]) });
defBlock(B.HAY, 'Hay Bale', { tex: ['hay_top', 'hay_side', 'hay_top'], hard: 0.5, sound: 'grass' });
defBlock(B.LAVA, 'Lava', { tex: 'lava', model: 'liquid', solid: false, opaque: false, layer: 0, hard: -1, drop: 0, emit: 15, replace: true, sound: 'lava', hidden: true });
defBlock(B.ICE, 'Ice', { tex: 'ice', hard: 0.5, opaque: false, layer: 2, drop: 0, sound: 'glass', atten: 1 });
defBlock(B.MOSSY_COBBLE, 'Mossy Cobblestone', { tex: 'mossy_cobble', hard: 2, tool: 'pickaxe', tier: 1 });
defBlock(B.COBBLE_SLAB, 'Cobblestone Slab', { tex: 'cobble', model: 'slab', hard: 2, tool: 'pickaxe', tier: 1, opaque: false, slabOf: B.COBBLE });
defBlock(B.PLANK_SLAB, 'Oak Slab', { tex: 'oak_planks', model: 'slab', hard: 2, tool: 'axe', opaque: false, fuel: 3, sound: 'wood', slabOf: B.PLANKS });
defBlock(B.BRICK_SLAB, 'Stone Brick Slab', { tex: 'stonebrick', model: 'slab', hard: 1.5, tool: 'pickaxe', tier: 1, opaque: false, slabOf: B.STONEBRICK });
defBlock(B.SANDSTONE_SLAB, 'Sandstone Slab', { tex: ['sandstone_top', 'sandstone_side', 'sandstone_top'], model: 'slab', hard: 0.8, tool: 'pickaxe', tier: 1, opaque: false, slabOf: B.SANDSTONE });
defBlock(B.IRON_BLOCK, 'Block of Iron', { tex: 'iron_block', hard: 4, tool: 'pickaxe', tier: 2, sound: 'metal' });
defBlock(B.GOLD_BLOCK, 'Block of Gold', { tex: 'gold_block', hard: 4, tool: 'pickaxe', tier: 3, sound: 'metal' });
defBlock(B.DIAMOND_BLOCK, 'Block of Diamond', { tex: 'diamond_block', hard: 4.5, tool: 'pickaxe', tier: 3, sound: 'metal' });
defBlock(B.BASALT, 'Basalt', { tex: ['basalt_top', 'basalt_side', 'basalt_top'], hard: 3, tool: 'pickaxe', tier: 1 });
defBlock(B.LADDER, 'Ladder', { tex: 'ladder', model: 'ladder', hard: 0.4, tool: 'axe', opaque: false, fuel: 2, sound: 'wood', support: 'wall', climb: true });
defBlock(B.DOOR, 'Wooden Door', { tex: 'door_bottom', model: 'door', hard: 1.5, tool: 'axe', opaque: false, sound: 'wood', interact: 'door', support: 'door', hidden: true,
  drop: () => [[I.DOOR, 1]] });
defBlock(B.PATH, 'Dirt Path', { tex: ['path_top', 'dirt', 'dirt'], model: 'farmland', opaque: false, hard: 0.6, tool: 'shovel', drop: B.DIRT, sound: 'gravel' });
defBlock(B.BOOKSHELF, 'Bookshelf', { tex: ['oak_planks', 'bookshelf', 'oak_planks'], hard: 1.5, tool: 'axe', fuel: 6, sound: 'wood' });
// ── the Emberdeep ──
defBlock(B.ASHSTONE, 'Ashstone', { tex: 'ashstone', hard: 1.2, tool: 'pickaxe', tier: 1 });
defBlock(B.CINDER, 'Cinder', { tex: 'cinder', hard: 0.5, tool: 'shovel', sound: 'gravel', falls: true });
defBlock(B.EMBER_ORE, 'Ember Ore', { tex: 'ember_ore', hard: 3, tool: 'pickaxe', tier: 2, emit: 6, drop: (r) => [[I.EMBER_SHARD, 1 + (r < 0.4 ? 1 : 0)]] });
defBlock(B.GLOWCAP, 'Glowcap', { tex: 'glowcap', model: 'cross', hard: 0, sound: 'grass', emit: 10, wave: 1, support: [B.ASHSTONE, B.CINDER, B.DIRT, B.GRASS, B.VOIDSTONE, B.SKYMOSS], fuel: 1 });
defBlock(B.CHARWOOD, 'Charwood', { tex: ['charwood_top', 'charwood', 'charwood_top'], hard: 2, tool: 'axe', fuel: 8, sound: 'wood', axis: true });
defBlock(B.EMBER_BRICKS, 'Ember Bricks', { tex: 'ember_bricks', hard: 2.5, tool: 'pickaxe', tier: 1 });
defBlock(B.EMBER_PORTAL, 'Ember Portal', { tex: 'ember_portal', model: 'portal', solid: false, opaque: false, layer: 2, hard: -1, drop: 0, emit: 11, sound: 'glass', hidden: true });
// ── the Skyreach ──
defBlock(B.VOIDSTONE, 'Voidstone', { tex: 'voidstone', hard: 1.8, tool: 'pickaxe', tier: 1 });
defBlock(B.SKYMOSS, 'Skymoss', { tex: ['skymoss_top', 'skymoss_side', 'voidstone'], hard: 0.7, tool: 'shovel', drop: B.VOIDSTONE, sound: 'grass' });
defBlock(B.CRYSTAL, 'Sky Crystal', { tex: 'crystal', hard: 1, tool: 'pickaxe', opaque: false, layer: 1, emit: 12, sound: 'glass', drop: (r) => [[I.CRYSTAL_SHARD, 1 + Math.floor(r * 3)]] });
defBlock(B.BLOOM_LEAVES, 'Skybloom Leaves', { tex: 'bloom_leaves', hard: 0.2, tool: 'shears', opaque: false, layer: 1, drop: (r) => (r < 0.08 ? [[I.SKYFRUIT, 1]] : r < 0.12 ? [[I.STICK, 1]] : []), atten: 1, sound: 'grass', wave: 2 });
defBlock(B.SKY_PORTAL, 'Rift', { tex: 'sky_portal', model: 'portal', solid: false, opaque: false, layer: 2, hard: -1, drop: 0, emit: 11, sound: 'glass', hidden: true });
defBlock(B.AETHER_ORE, 'Aetherite Ore', { tex: 'aether_ore', hard: 5, tool: 'pickaxe', tier: 4, emit: 4, drop: () => [[I.RAW_AETHER, 1]] });
defBlock(B.GUNSMITH, 'Gunsmith Bench', { tex: ['gunsmith_top', 'gunsmith_side', 'oak_planks', 'gunsmith_front'], hard: 2.5, tool: 'axe', interact: 'gunsmith', sound: 'wood', facing: true });
defBlock(B.ORE_MILL, 'Ore Mill', { tex: ['mill_top', 'mill_side', 'cobble', 'mill_side'], hard: 3, tool: 'pickaxe', interact: 'mill', sound: 'stone' });
defBlock(B.PRESSURE_PLATE, 'Pressure Plate', { tex: 'pressure_plate', model: 'slab', box: [1 / 16, 0, 1 / 16, 15 / 16, 1 / 16, 15 / 16], hard: 1, tool: 'pickaxe', solid: false, opaque: false });
defBlock(B.DART_WALL, 'Dart Wall', { tex: ['stonebrick', 'stonebrick', 'stonebrick', 'dart_wall'], hard: 2, tool: 'pickaxe', tier: 1, facing: true });
defBlock(B.CRACKED_BRICK, 'Cracked Stone Bricks', { tex: 'stonebrick_cracked', hard: 1.2, tool: 'pickaxe' });
defBlock(B.BARROW_SEAL, 'Barrow Seal', { tex: 'barrow_seal', hard: -1 });
const BLOCK_COUNT = BLOCKS.length;
for (let i = 0; i < BLOCK_COUNT; i++) if (!BLOCKS[i]) throw new Error('block id gap at ' + i);

// fast lookup tables for the light engine & mesher
const T_OPAQUE = new Uint8Array(256), T_EMIT = new Uint8Array(256), T_ATT = new Uint8Array(256), T_SOLID = new Uint8Array(256);
for (const b of BLOCKS) { T_OPAQUE[b.id] = b.opaque ? 1 : 0; T_EMIT[b.id] = b.emit; T_ATT[b.id] = b.atten; T_SOLID[b.id] = b.solid ? 1 : 0; }
T_OPAQUE[B.LAVA] = 1; // lava is a light source that light can't pass through
const isLiquid = (id) => id === B.WATER || id === B.LAVA;
// collision / selection box for a block, which for ladders and doors depends on its meta
function blockBox(id, meta) {
  const b = BLOCKS[id];
  if (b.model === 'ladder') return LADDER_BOX[meta & 3];
  if (b.model === 'door') return DOOR_BOX[meta & DOOR_OPEN ? (meta + 1) & 3 : meta & 3];
  if (b.model === 'portal') return meta & 1 ? PORTAL_BOX_Z : PORTAL_BOX_X;
  return b.box;
}
// liquids: meta bits 0-2 = distance from a source (0 = source), bit 3 = falling
const FLUID_MAX = { [B.WATER]: 7, [B.LAVA]: 3 }, FLUID_DELAY = { [B.WATER]: 0.25, [B.LAVA]: 1.5 }, FALLING = 8;
// surface height of a liquid cell from its meta (1 when falling)
function fluidHeight(id, meta) {
  if (meta & FALLING) return 1;
  const l = meta & 7;
  return id === B.LAVA ? (8 - l * 2) / 9 : (8 - l) / 9;
}

// ── items ──
const TOOL_TYPES = ['pickaxe', 'axe', 'shovel', 'sword'];
const TIER_NAMES = ['', 'Wooden', 'Stone', 'Iron', 'Diamond', 'Aetherite'];
const TIER_SPEED = [1, 2, 4, 6, 8, 11];
const TIER_DUR = [0, 60, 132, 251, 1562, 3200];
// tiers 1-4 keep their original ids; aetherite (tier 5) has its own block of ids
const toolId = (type, tier) => (tier === 5 ? 176 + (type === 'hoe' ? 4 : TOOL_TYPES.indexOf(type)) : type === 'hoe' ? 125 + tier : 110 + (tier - 1) * 4 + TOOL_TYPES.indexOf(type));
const ARMOR_MATS = ['Leather', 'Iron', 'Diamond', 'Aetherite'], ARMOR_PIECES = ['Helmet', 'Chestplate', 'Leggings', 'Boots'];
const ARMOR_POINTS = [[1, 3, 2, 1], [2, 6, 5, 2], [3, 8, 6, 3], [4, 9, 7, 4]], ARMOR_DUR = [5, 15, 33, 48];
const ARMOR_BASE = [11, 16, 15, 13];
const armorId = (mat, piece) => (mat === 3 ? 181 + piece : 150 + mat * 4 + piece);

const ITEMS = {};
function defItem(id, name, o = {}) { ITEMS[id] = Object.assign({ id, name, stack: 64 }, o); }
defItem(I.STICK, 'Stick', { fuel: 2 });
defItem(I.COAL, 'Coal', { fuel: 40 });
defItem(I.IRON, 'Iron Ingot');
defItem(I.GOLD, 'Gold Ingot');
defItem(I.DIAMOND, 'Diamond');
defItem(I.CLAY_BALL, 'Clay Ball');
defItem(I.BRICK, 'Brick');
defItem(I.SEEDS, 'Wheat Seeds', { places: B.WHEAT });
defItem(I.WHEAT, 'Wheat');
defItem(I.BREAD, 'Bread', { food: 5 });
defItem(I.PORK, 'Raw Porkchop', { food: 3 });
defItem(I.COOKED_PORK, 'Cooked Porkchop', { food: 8 });
defItem(I.FLESH, 'Rotten Flesh', { food: 3 });
defItem(I.APPLE, 'Apple', { food: 4 });
defItem(I.BEEF, 'Raw Beef', { food: 3 });
defItem(I.STEAK, 'Steak', { food: 8 });
defItem(I.MUTTON, 'Raw Mutton', { food: 2 });
defItem(I.COOKED_MUTTON, 'Cooked Mutton', { food: 6 });
defItem(I.LEATHER, 'Leather');
defItem(I.STRING, 'String');
defItem(I.BUCKET, 'Bucket', { stack: 16 });
defItem(I.WATER_BUCKET, 'Water Bucket', { stack: 1, places: B.WATER, empties: I.BUCKET });
defItem(I.LAVA_BUCKET, 'Lava Bucket', { stack: 1, places: B.LAVA, empties: I.BUCKET, fuel: 100 });
defItem(I.SHEARS, 'Shears', { stack: 1, tool: { type: 'shears', tier: 3 }, dur: 238, dmg: 1 });
defItem(I.RED_DYE, 'Red Dye');
defItem(I.YELLOW_DYE, 'Yellow Dye');
defItem(I.BLUE_DYE, 'Blue Dye');
defItem(I.DOOR, 'Wooden Door', { stack: 16, places: B.DOOR, fuel: 4 });
defItem(I.AMBER, 'Amber');
defItem(I.BONE, 'Bone');
defItem(I.BONE_MEAL, 'Bone Meal');
defItem(I.ARROW, 'Arrow');
defItem(I.BOW, 'Bow', { stack: 1, dur: 384, dmg: 1, fuel: 3 });
defItem(I.SLIMEBALL, 'Slimeball');
defItem(I.EMBER_SHARD, 'Ember Shard', { fuel: 60 });
defItem(I.EMBER_STRIKER, 'Ember Striker', { stack: 1, dur: 64 });
defItem(I.RIFT_KEY, 'Rift Key', { stack: 1, dur: 8 });
defItem(I.STORM_PLUME, 'Storm Plume', { stack: 16 });
defItem(I.CRYSTAL_SHARD, 'Crystal Shard');
defItem(I.SKYFRUIT, 'Skyfruit', { food: 5 });
defItem(I.ROASTED_GLOWCAP, 'Roasted Glowcap', { food: 4 });
defItem(I.RAW_AETHER, 'Raw Aetherite');
defItem(I.AETHER_INGOT, 'Aetherite Ingot');
defItem(I.EMBER_EFFIGY, 'Ember Effigy', { stack: 1 });
defItem(I.TYRANT_HEART, 'Tyrant Heart', { fuel: 2000 });
defItem(I.WYRM_SCALE, 'Wyrm Scale');
defItem(I.SKATEBOARD, 'Skateboard', { stack: 1 });
defItem(I.SIDEARM, 'Sidearm', { stack: 1 });
defItem(I.REPEATER, 'Repeater', { stack: 1 });
defItem(I.SCATTERGUN, 'Scattergun', { stack: 1 });
defItem(I.ROUNDS, 'Rounds');
defItem(I.SHELLS, 'Shells', { stack: 32 });
defItem(I.SCOPE, 'Scope', { stack: 1, attach: 'scope', desc: 'Zooms further when aiming, tighter aim' });
defItem(I.EXT_MAG, 'Extended Magazine', { stack: 1, attach: 'mag', desc: 'Holds half again as many rounds' });
defItem(I.SUPPRESSOR, 'Suppressor', { stack: 1, attach: 'muzzle', desc: 'Quieter shots, no muzzle flash' });
defItem(I.FOREGRIP, 'Foregrip', { stack: 1, attach: 'grip', desc: 'Less recoil, steadier spread' });
defItem(I.SATCHEL, 'Satchel', { stack: 1, bag: 18, desc: 'A leather pack with 18 slots. Use it from your hand to open it' });
defItem(I.IRON_SATCHEL, 'Iron-bound Satchel', { stack: 1, bag: 27, desc: 'A sturdy pack with 27 slots. Use it from your hand to open it' });
defItem(I.IRON_DUST, 'Iron Dust');
defItem(I.GOLD_DUST, 'Gold Dust');
// attachment kind -> item, and a gun's magazine size with them fitted
const ATTACH_ITEM = { scope: I.SCOPE, mag: I.EXT_MAG, muzzle: I.SUPPRESSOR, grip: I.FOREGRIP };
const hasAtt = (s, k) => !!(s && s.att && s.att.includes(k));
const magCap = (s) => Math.round(GUNS[s.id].mag * (hasAtt(s, 'mag') ? 1.5 : 1));
// guns: magazine size, damage per bullet (or pellet), seconds between shots, reload time (per shell
// for tube-fed guns), base spread and spread added per shot (radians), recoil (radians of pitch)
// game data names items "PORK" (an I.* or B.* name; items win where both exist, e.g. WHEAT),
// "block:WHEAT" (force the block), "tool:pickaxe:3" or "armor:1:0"
function itemRef(name) {
  if (typeof name === 'number') return name;
  const p = String(name).split(':');
  if (p[0] === 'block' && B[p[1]] !== undefined) return B[p[1]];
  if (p[0] === 'tool') return toolId(p[1], +p[2]);
  if (p[0] === 'armor') return armorId(+p[1], +p[2]);
  const id = I[name] !== undefined ? I[name] : B[name];
  if (id === undefined) throw new Error(`Unknown item "${name}" in game data`);
  return id;
}
// guns come from data/guns.js
const GUNS = {};
for (const [k, g] of Object.entries(VC.D.guns)) GUNS[itemRef(k)] = Object.assign({}, g, { ammo: itemRef(g.ammo) });
for (let tier = 1; tier <= 5; tier++) {
  for (const type of TOOL_TYPES) {
    const dmg = type === 'sword' ? 3 + tier : type === 'axe' ? 2 + tier : type === 'pickaxe' ? 1 + tier : 1 + tier * 0.5;
    defItem(toolId(type, tier), `${TIER_NAMES[tier]} ${type[0].toUpperCase() + type.slice(1)}`,
      { stack: 1, tool: { type, tier }, dur: TIER_DUR[tier], dmg, fuel: tier === 1 ? 4 : 0 });
  }
  defItem(toolId('hoe', tier), `${TIER_NAMES[tier]} Hoe`, { stack: 1, tool: { type: 'hoe', tier }, dur: TIER_DUR[tier], dmg: 1, fuel: tier === 1 ? 4 : 0 });
}
for (let m = 0; m < 4; m++) for (let p = 0; p < 4; p++) {
  defItem(armorId(m, p), `${ARMOR_MATS[m]} ${ARMOR_PIECES[p]}`, { stack: 1, armor: { slot: p, points: ARMOR_POINTS[m][p], mat: m }, dur: ARMOR_BASE[p] * ARMOR_DUR[m] });
}

const isBlockId = (id) => id > 0 && id < BLOCK_COUNT;
function itemInfo(id) {
  if (isBlockId(id)) { const b = BLOCKS[id]; return { id, name: b.name, stack: 64, fuel: b.fuel, block: true }; }
  return ITEMS[id] || null;
}
const itemName = (id) => (itemInfo(id) || { name: '?' }).name;
const maxStack = (id) => (itemInfo(id) || { stack: 64 }).stack;
const toolOf = (stack) => (stack && ITEMS[stack.id] && ITEMS[stack.id].tool) || null;
const fuelOf = (id) => (itemInfo(id) || {}).fuel || 0;

function canHarvest(blockId, held) {
  const b = BLOCKS[blockId];
  if (!b.tier) return true;
  const t = toolOf(held);
  return !!(t && t.type === b.tool && t.tier >= b.tier);
}
// seconds to break a block with the held stack; Infinity if impossible
function breakTime(blockId, held) {
  const b = BLOCKS[blockId];
  if (!b || b.hard < 0 || b.hard === Infinity) return Infinity;
  if (b.hard === 0) return 0.05;
  const t = toolOf(held);
  let speed = 1;
  if (t && b.tool && t.type === b.tool) speed = t.type === 'shears' ? 6 : TIER_SPEED[t.tier];
  if (t && t.type === 'sword' && LEAVES.includes(blockId)) speed = 2;
  return (b.hard * (canHarvest(blockId, held) ? 1.5 : 5)) / speed;
}
// returns [[id, count], ...]
function blockDrops(blockId, meta, rnd, held) {
  const b = BLOCKS[blockId];
  const t = toolOf(held);
  if (t && t.type === 'shears' && (LEAVES.includes(blockId) || blockId === B.TALL_GRASS)) return [[blockId, 1]];
  const d = b.drop;
  if (typeof d === 'function') return d(rnd, meta);
  return d ? [[d, 1]] : [];
}
function allItemIds() {
  const ids = [];
  for (let i = 1; i < BLOCK_COUNT; i++) if (!BLOCKS[i].hidden) ids.push(i);
  return ids.concat(Object.keys(ITEMS).map(Number));
}
// facing meta: 0 south(+z) 1 west(-x) 2 north(-z) 3 east(+x)
const FACING_FACE = [4, 1, 5, 0];

Object.assign(globalThis, { itemRef,
  CS, CH, SEA, VOL, TILE_NAMES, TILE, ATLAS_COLS, CRACK_BASE, ITEM_TILE_BASE, B, I, LOGS, PLANKS, LEAVES, WOOLS, BOX, BLOCKS, BLOCK_COUNT,
  T_OPAQUE, T_EMIT, T_ATT, T_SOLID, TOOL_TYPES, TIER_NAMES, TIER_SPEED, TIER_DUR, toolId, ARMOR_MATS, ARMOR_PIECES, armorId,
  ITEMS, GUNS, ATTACH_ITEM, hasAtt, magCap, isBlockId, itemInfo, isLiquid, blockBox, LADDER_BOX, DOOR_BOX, DOOR_OPEN, DOOR_TOP, FLUID_MAX, FLUID_DELAY, FALLING, fluidHeight, itemName, maxStack, toolOf, fuelOf, canHarvest, breakTime, blockDrops, allItemIds, FACING_FACE, SOIL,
});
}, true);
