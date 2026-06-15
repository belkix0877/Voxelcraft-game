// Block registry for Voxelcraft.
// Each block has a numeric id, display name, the texture used for each face,
// and gameplay flags (solid, transparent, liquid, light, hardness, tool).
//
// Texture faces: { all } or { top, bottom, side } or { top, bottom, north,... }

export const AIR = 0;

// Tool tiers for mining speed / requirements
export const TOOL = { NONE: 0, WOOD: 1, STONE: 2, IRON: 3, GOLD: 4, DIAMOND: 5 };
export const MAT = { NONE: 0, SHOVEL: 1, PICKAXE: 2, AXE: 3, SWORD: 4 };

// Definition list. id is the index in this array.
const DEF = [
  { name: "Air", tex: null, solid: false, transparent: true },
  { name: "Grass Block", tex: { top: "grass_top", bottom: "dirt", side: "grass_side" }, hardness: 0.6, tool: MAT.SHOVEL, sound: "grass" },
  { name: "Dirt", tex: { all: "dirt" }, hardness: 0.5, tool: MAT.SHOVEL, sound: "dirt" },
  { name: "Stone", tex: { all: "stone" }, hardness: 1.5, tool: MAT.PICKAXE, needs: TOOL.WOOD, drop: "Cobblestone", sound: "stone" },
  { name: "Cobblestone", tex: { all: "cobblestone" }, hardness: 2.0, tool: MAT.PICKAXE, needs: TOOL.WOOD, sound: "stone" },
  { name: "Sand", tex: { all: "sand" }, hardness: 0.5, tool: MAT.SHOVEL, gravity: true, sound: "sand" },
  { name: "Gravel", tex: { all: "gravel" }, hardness: 0.6, tool: MAT.SHOVEL, gravity: true, sound: "dirt" },
  { name: "Oak Log", tex: { top: "log_top", bottom: "log_top", side: "log_side" }, hardness: 2.0, tool: MAT.AXE, sound: "wood" },
  { name: "Oak Planks", tex: { all: "planks" }, hardness: 2.0, tool: MAT.AXE, sound: "wood" },
  { name: "Oak Leaves", tex: { all: "leaves" }, hardness: 0.2, transparent: true, sound: "grass", leafDecay: true },
  { name: "Water", tex: { all: "water" }, solid: false, transparent: true, liquid: true, sound: "splash", unbreakable: true },
  { name: "Bedrock", tex: { all: "bedrock" }, unbreakable: true, sound: "stone" },
  { name: "Glass", tex: { all: "glass" }, transparent: true, hardness: 0.3, sound: "glass" },
  { name: "Bricks", tex: { all: "brick" }, hardness: 2.0, tool: MAT.PICKAXE, needs: TOOL.WOOD, sound: "stone" },
  { name: "Crafting Table", tex: { top: "crafting_top", bottom: "planks", side: "crafting_side" }, hardness: 2.0, tool: MAT.AXE, sound: "wood", interactive: "crafting" },
  { name: "Furnace", tex: { top: "furnace_top", bottom: "furnace_top", front: "furnace_front", side: "furnace_side" }, hardness: 3.5, tool: MAT.PICKAXE, needs: TOOL.WOOD, sound: "stone", interactive: "furnace" },
  { name: "TNT", tex: { top: "stone", bottom: "stone", side: "tnt_side" }, hardness: 0.0, sound: "wood", explosive: true },
  { name: "Pumpkin", tex: { top: "oak_top", bottom: "oak_top", side: "pumpkin_side" }, hardness: 1.0, tool: MAT.AXE, sound: "wood" },
  { name: "Glowstone", tex: { all: "glowstone" }, hardness: 0.3, light: 15, sound: "glass" },
  { name: "Obsidian", tex: { all: "obsidian" }, hardness: 50.0, tool: MAT.PICKAXE, needs: TOOL.DIAMOND, sound: "stone" },
  { name: "Clay", tex: { all: "clay" }, hardness: 0.6, tool: MAT.SHOVEL, sound: "dirt" },
  { name: "Cactus", tex: { top: "cactus_side", bottom: "cactus_side", side: "cactus_side" }, transparent: true, hardness: 0.4, damage: true, sound: "grass" },
  { name: "Snow", tex: { all: "snow" }, hardness: 0.2, tool: MAT.SHOVEL, sound: "grass" },
  { name: "Ice", tex: { all: "ice" }, transparent: true, hardness: 0.5, tool: MAT.PICKAXE, sound: "glass" },
  { name: "Sandstone", tex: { all: "sandstone" }, hardness: 0.8, tool: MAT.PICKAXE, needs: TOOL.WOOD, sound: "stone" },
  { name: "Coal Ore", tex: { all: "coal_ore" }, hardness: 3.0, tool: MAT.PICKAXE, needs: TOOL.WOOD, drop: "Coal", sound: "stone" },
  { name: "Iron Ore", tex: { all: "iron_ore" }, hardness: 3.0, tool: MAT.PICKAXE, needs: TOOL.STONE, sound: "stone" },
  { name: "Gold Ore", tex: { all: "gold_ore" }, hardness: 3.0, tool: MAT.PICKAXE, needs: TOOL.IRON, sound: "stone" },
  { name: "Diamond Ore", tex: { all: "diamond_ore" }, hardness: 3.0, tool: MAT.PICKAXE, needs: TOOL.IRON, drop: "Diamond", sound: "stone" },
  { name: "Redstone Ore", tex: { all: "redstone_ore" }, hardness: 3.0, tool: MAT.PICKAXE, needs: TOOL.IRON, drop: "Redstone", sound: "stone" },
  { name: "Emerald Ore", tex: { all: "emerald_ore" }, hardness: 3.0, tool: MAT.PICKAXE, needs: TOOL.IRON, drop: "Emerald", sound: "stone" },
  { name: "White Wool", tex: { all: "wool_white" }, hardness: 0.8, sound: "grass" },
  { name: "Red Wool", tex: { all: "wool_red" }, hardness: 0.8, sound: "grass" },
  { name: "Blue Wool", tex: { all: "wool_blue" }, hardness: 0.8, sound: "grass" },
  { name: "Green Wool", tex: { all: "wool_green" }, hardness: 0.8, sound: "grass" },
  { name: "Yellow Wool", tex: { all: "wool_yellow" }, hardness: 0.8, sound: "grass" },
  { name: "Black Wool", tex: { all: "wool_black" }, hardness: 0.8, sound: "grass" },
];

// Build lookup structures
export const BLOCKS = DEF.map((d, id) => {
  return {
    id,
    name: d.name,
    tex: d.tex,
    solid: d.solid !== undefined ? d.solid : true,
    transparent: !!d.transparent,
    liquid: !!d.liquid,
    light: d.light || 0,
    hardness: d.hardness === undefined ? 1.0 : d.hardness,
    tool: d.tool || MAT.NONE,
    needs: d.needs || TOOL.NONE,
    gravity: !!d.gravity,
    unbreakable: !!d.unbreakable,
    explosive: !!d.explosive,
    interactive: d.interactive || null,
    damage: !!d.damage,
    leafDecay: !!d.leafDecay,
    drop: d.drop || d.name,
    sound: d.sound || "stone",
  };
});

export const NAME_TO_ID = {};
BLOCKS.forEach((b) => (NAME_TO_ID[b.name] = b.id));

export function byName(name) {
  return NAME_TO_ID[name];
}

// Every texture name referenced, in stable order, for the atlas.
export const TEXTURE_NAMES = (() => {
  const set = [];
  const seen = new Set();
  for (const b of BLOCKS) {
    if (!b.tex) continue;
    for (const key of ["all", "top", "bottom", "side", "front", "north", "south", "east", "west"]) {
      const t = b.tex[key];
      if (t && !seen.has(t)) {
        seen.add(t);
        set.push(t);
      }
    }
  }
  return set;
})();

export const TEX_INDEX = {};
TEXTURE_NAMES.forEach((n, i) => (TEX_INDEX[n] = i));

// Resolve which texture index a given face of a block uses.
// face: 0 +X, 1 -X, 2 +Y(top), 3 -Y(bottom), 4 +Z, 5 -Z
export function faceTexture(block, face) {
  const t = block.tex;
  if (!t) return 0;
  if (t.all !== undefined) return TEX_INDEX[t.all];
  if (face === 2) return TEX_INDEX[t.top !== undefined ? t.top : t.side];
  if (face === 3) return TEX_INDEX[t.bottom !== undefined ? t.bottom : t.side];
  if (face === 4 && t.front !== undefined) return TEX_INDEX[t.front];
  return TEX_INDEX[t.side !== undefined ? t.side : t.top];
}

export function isOpaque(id) {
  const b = BLOCKS[id];
  return b && b.solid && !b.transparent;
}
