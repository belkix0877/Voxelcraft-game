// Crafting + smelting recipes.
// Shaped recipes use a pattern grid (up to 3x3) with single-letter keys.
// Shapeless recipes just need the listed ingredient counts.
import { byName } from "./blocks.js";
import * as I from "./items.js";

const B = byName;

// Helper to make a shaped recipe. `pattern` is array of strings, `keys` maps
// letters to item ids. Output is { id, count }.
function shaped(pattern, keys, out, count = 1, station = null) {
  return { type: "shaped", pattern, keys, out, count, station };
}
function shapeless(ingredients, out, count = 1, station = null) {
  // ingredients: array of [id, count]
  return { type: "shapeless", ingredients, out, count, station };
}

export const RECIPES = [
  // Wood -> planks (shapeless, 1 log = 4 planks)
  shapeless([[B("Oak Log"), 1]], B("Oak Planks"), 4),
  // Planks -> sticks
  shaped(["P", "P"], { P: B("Oak Planks") }, I.STICK, 4),
  // Crafting table
  shaped(["PP", "PP"], { P: B("Oak Planks") }, B("Crafting Table"), 1),
  // Furnace (needs table / 3x3)
  shaped(["CCC", "C C", "CCC"], { C: B("Cobblestone") }, B("Furnace"), 1, "table"),
  // Chest-like? skip. Glass from sand requires smelting.

  // Tools - wood
  shaped(["PPP", " S ", " S "], { P: B("Oak Planks"), S: I.STICK }, I.WOOD_PICK, 1, "table"),
  shaped(["PP", "PS", " S"], { P: B("Oak Planks"), S: I.STICK }, I.WOOD_AXE, 1, "table"),
  shaped(["P", "S", "S"], { P: B("Oak Planks"), S: I.STICK }, I.WOOD_SHOVEL, 1, "table"),
  shaped(["P", "P", "S"], { P: B("Oak Planks"), S: I.STICK }, I.WOOD_SWORD, 1, "table"),

  // Tools - stone
  shaped(["CCC", " S ", " S "], { C: B("Cobblestone"), S: I.STICK }, I.STONE_PICK, 1, "table"),
  shaped(["CC", "CS", " S"], { C: B("Cobblestone"), S: I.STICK }, I.STONE_AXE, 1, "table"),
  shaped(["C", "S", "S"], { C: B("Cobblestone"), S: I.STICK }, I.STONE_SHOVEL, 1, "table"),
  shaped(["C", "C", "S"], { C: B("Cobblestone"), S: I.STICK }, I.STONE_SWORD, 1, "table"),

  // Tools - iron
  shaped(["III", " S ", " S "], { I: I.IRON_INGOT, S: I.STICK }, I.IRON_PICK, 1, "table"),
  shaped(["II", "IS", " S"], { I: I.IRON_INGOT, S: I.STICK }, I.IRON_AXE, 1, "table"),
  shaped(["I", "S", "S"], { I: I.IRON_INGOT, S: I.STICK }, I.IRON_SHOVEL, 1, "table"),
  shaped(["I", "I", "S"], { I: I.IRON_INGOT, S: I.STICK }, I.IRON_SWORD, 1, "table"),

  // Tools - diamond
  shaped(["DDD", " S ", " S "], { D: I.DIAMOND, S: I.STICK }, I.DIAMOND_PICK, 1, "table"),
  shaped(["DD", "DS", " S"], { D: I.DIAMOND, S: I.STICK }, I.DIAMOND_AXE, 1, "table"),
  shaped(["D", "S", "S"], { D: I.DIAMOND, S: I.STICK }, I.DIAMOND_SHOVEL, 1, "table"),
  shaped(["D", "D", "S"], { D: I.DIAMOND, S: I.STICK }, I.DIAMOND_SWORD, 1, "table"),

  // Building blocks
  shaped(["CC", "CC"], { C: B("Cobblestone") }, B("Stone"), 1, "table"),
  shaped(["BB", "BB"], { B: B("Bricks") }, B("Bricks"), 4, "table"),
  shaped(["SS", "SS"], { S: B("Sand") }, B("Sandstone"), 1, "table"),
  // TNT
  shaped(["RGR", "GRG", "RGR"], { R: I.REDSTONE, G: B("Sand") }, B("TNT"), 1, "table"),
  // Bread
  shapeless([[B("Oak Planks"), 0]], I.BREAD, 0), // placeholder removed below
];

// Remove placeholder
RECIPES.pop();

// Smelting recipes for the furnace: input id -> output {id,count}
export const SMELTING = {
  [B("Iron Ore")]: { id: I.IRON_INGOT, count: 1 },
  [I.RAW_IRON]: { id: I.IRON_INGOT, count: 1 },
  [B("Gold Ore")]: { id: I.GOLD_INGOT, count: 1 },
  [B("Sand")]: { id: B("Glass"), count: 1 },
  [B("Cobblestone")]: { id: B("Stone"), count: 1 },
  [B("Clay")]: { id: B("Bricks"), count: 1 },
};

// Normalize a 3x3 grid (array of 9 slot ids or 0) to a trimmed pattern for
// shaped matching. Returns { rows, cols, grid } trimmed of empty borders.
function trimGrid(grid, dim) {
  let minR = dim, maxR = -1, minC = dim, maxC = -1;
  for (let r = 0; r < dim; r++) {
    for (let c = 0; c < dim; c++) {
      if (grid[r * dim + c]) {
        minR = Math.min(minR, r);
        maxR = Math.max(maxR, r);
        minC = Math.min(minC, c);
        maxC = Math.max(maxC, c);
      }
    }
  }
  if (maxR < 0) return null;
  const rows = maxR - minR + 1;
  const cols = maxC - minC + 1;
  const out = [];
  for (let r = 0; r < rows; r++) {
    const line = [];
    for (let c = 0; c < cols; c++) line.push(grid[(minR + r) * dim + (minC + c)]);
    out.push(line);
  }
  return { rows, cols, grid: out };
}

// Match a crafting grid (array of length dim*dim, each slot id or 0/null).
// hasStation = true when a crafting table is open (enables 3x3 + table recipes).
export function matchRecipe(gridIds, dim, hasStation) {
  const ids = gridIds.map((s) => (s ? s : 0));
  const trimmed = trimGrid(ids, dim);
  const filledCount = ids.filter((x) => x).length;
  for (const rec of RECIPES) {
    if (rec.station === "table" && !hasStation) continue;
    if (rec.type === "shapeless") {
      // count required vs available in grid only
      const need = {};
      let total = 0;
      for (const [id, n] of rec.ingredients) {
        need[id] = (need[id] || 0) + n;
        total += n;
      }
      if (total !== filledCount) continue;
      const have = {};
      for (const id of ids) if (id) have[id] = (have[id] || 0) + 1;
      let ok = true;
      for (const k in need) if ((have[k] || 0) !== need[k]) ok = false;
      for (const k in have) if (!need[k]) ok = false;
      if (ok) return rec;
    } else if (rec.type === "shaped" && trimmed) {
      if (rec.pattern.length !== trimmed.rows) continue;
      if (rec.pattern[0].length !== trimmed.cols) continue;
      let ok = true;
      for (let r = 0; r < trimmed.rows && ok; r++) {
        for (let c = 0; c < trimmed.cols && ok; c++) {
          const ch = rec.pattern[r][c];
          const want = ch === " " ? 0 : rec.keys[ch];
          const got = trimmed.grid[r][c] || 0;
          if (want !== got) ok = false;
        }
      }
      if (ok) return rec;
    }
  }
  return null;
}
