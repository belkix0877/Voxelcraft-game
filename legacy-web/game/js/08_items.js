VC.module('items', function () {
// ───────────────────────── inventory, recipes, smelting, armor ─────────────────────────
const mkStack = (id, count = 1, dur) => {
  const s = { id, count };
  const info = ITEMS[id];
  if (info && info.dur) s.dur = dur ?? info.dur;
  return s;
};

class Inventory {
  constructor(n = 36) { this.slots = new Array(n).fill(null); this.armor = [null, null, null, null]; }
  add(id, count = 1, dur) {
    const max = maxStack(id);
    if (max > 1) for (let i = 0; i < this.slots.length && count > 0; i++) {
      const s = this.slots[i];
      if (s && s.id === id && s.count < max) { const t = Math.min(count, max - s.count); s.count += t; count -= t; }
    }
    for (let i = 0; i < this.slots.length && count > 0; i++) {
      if (!this.slots[i]) { const t = Math.min(count, max); this.slots[i] = mkStack(id, t, dur); count -= t; }
    }
    return count;
  }
  room(id) { const max = maxStack(id); return this.slots.reduce((a, s) => a + (!s ? max : s.id === id && max > 1 ? max - s.count : 0), 0); }
  count(id) { return this.slots.reduce((a, s) => a + (s && (Array.isArray(id) ? id.includes(s.id) : s.id === id) ? s.count : 0), 0); }
  // remove n items matching id (or any id of a group); returns removed stacks' ids
  take(id, n) {
    const got = [];
    for (let i = this.slots.length - 1; i >= 0 && n > 0; i--) {
      const s = this.slots[i];
      if (!s || !(Array.isArray(id) ? id.includes(s.id) : s.id === id)) continue;
      const t = Math.min(n, s.count); s.count -= t; n -= t; for (let k = 0; k < t; k++) got.push(s.id);
      if (!s.count) this.slots[i] = null;
    }
    return got;
  }
  armorPoints() { return this.armor.reduce((a, s) => a + (s ? ITEMS[s.id].armor.points : 0), 0); }
  toJSON() { return { slots: this.slots, armor: this.armor }; }
  load(d) {
    this.slots = new Array(this.slots.length).fill(null); this.armor = [null, null, null, null];
    const slots = Array.isArray(d) ? d : (d && d.slots) || [];
    slots.forEach((s, i) => { if (s && i < this.slots.length && itemInfo(s.id)) this.slots[i] = s; });
    if (d && d.armor) d.armor.forEach((s, i) => { if (s && ITEMS[s.id] && ITEMS[s.id].armor) this.armor[i] = s; });
  }
}

const RECIPES = [];
const shaped = (rows, key, id, count = 1) => RECIPES.push({ rows, key, out: [id, count] });
const shapeless = (items, id, count = 1) => RECIPES.push({ items, out: [id, count] });

shaped(['I.', '.C'], { I: I.IRON, C: I.COAL }, I.EMBER_STRIKER);
shaped(['.E.', 'EDE', '.E.'], { E: I.EMBER_SHARD, D: I.DIAMOND }, I.RIFT_KEY);
shaped(['CCC', 'CPC', 'CCC'], { C: I.CRYSTAL_SHARD, P: I.STORM_PLUME }, B.LANTERN, 4);
shaped(['SS', 'SS'], { S: I.CRYSTAL_SHARD }, B.CRYSTAL);
shaped(['.G.', 'EDE', '.B.'], { G: B.GOLD_BLOCK, E: I.EMBER_SHARD, D: I.DIAMOND, B: B.EMBER_BRICKS }, I.EMBER_EFFIGY);
shaped(['SSS', 'SAS', 'SSS'], { S: I.WYRM_SCALE, A: I.AETHER_INGOT }, armorId(3, 1));
shapeless([I.TYRANT_HEART], I.AETHER_INGOT, 4);
shaped(['PPP', 'I.I'], { P: PLANKS, I: I.IRON }, I.SKATEBOARD);
// the gunsmith bench is made at a crafting table; guns, ammo and attachments are made at the bench
shaped(['III', 'PTP', 'P.P'], { I: I.IRON, T: B.TABLE, P: PLANKS }, B.GUNSMITH);
const bench = (rows, key, id, count = 1) => { shaped(rows, key, id, count); RECIPES[RECIPES.length - 1].bench = true; };
bench(['IC'], { I: I.IRON, C: I.COAL }, I.ROUNDS, 16);
bench(['I', 'C', 'L'], { I: I.IRON, C: I.COAL, L: I.CLAY_BALL }, I.SHELLS, 8);
bench(['III', '.PI'], { I: I.IRON, P: PLANKS }, I.SIDEARM);
bench(['AII', '.PI'], { A: I.AETHER_INGOT, I: I.IRON, P: PLANKS }, I.REPEATER);
bench(['II.', 'PPI'], { I: I.IRON, P: PLANKS }, I.SCATTERGUN);
bench(['GIG'], { G: B.GLASS, I: I.IRON }, I.SCOPE);
bench(['I', 'I', 'I'], { I: I.IRON }, I.EXT_MAG);
bench(['IWI'], { I: I.IRON, W: B.WOOL }, I.SUPPRESSOR);
bench(['P', 'I'], { P: PLANKS, I: I.IRON }, I.FOREGRIP);
shapeless([B.CHARWOOD], B.PLANKS, 3);
shapeless([B.LOG], B.PLANKS, 4); shapeless([B.BIRCH_LOG], B.BIRCH_PLANKS, 4); shapeless([B.PINE_LOG], B.PINE_PLANKS, 4);
shaped(['P', 'P'], { P: PLANKS }, I.STICK, 4);
shaped(['.SW', 'S.W', '.SW'], { S: I.STICK, W: I.STRING }, I.BOW);
shaped(['B', 'S'], { B: I.BONE, S: I.STICK }, I.ARROW, 4);
shaped(['B'], { B: I.BONE }, I.BONE_MEAL, 3);
shaped(['PP', 'PP'], { P: PLANKS }, B.TABLE);
shaped(['C', 'S'], { C: I.COAL, S: I.STICK }, B.TORCH, 4);
shaped(['CCC', 'C.C', 'CCC'], { C: B.COBBLE }, B.FURNACE);
shaped(['PPP', 'P.P', 'PPP'], { P: PLANKS }, B.CHEST);
shaped(['.I.', 'ITI', '.I.'], { I: I.IRON, T: B.TORCH }, B.LANTERN);
shaped(['WWW', 'PPP'], { W: WOOLS, P: PLANKS }, B.BEDROLL);
shaped(['SS', 'SS'], { S: B.SAND }, B.SANDSTONE);
shaped(['SS', 'SS'], { S: B.STONE }, B.STONEBRICK, 4);
shaped(['BB', 'BB'], { B: I.BRICK }, B.BRICKS);
shaped(['CC', 'CC'], { C: I.CLAY_BALL }, B.CLAY);
shaped(['SS', 'SS'], { S: I.STRING }, B.WOOL);
shaped(['WWW', 'WWW', 'WWW'], { W: I.WHEAT }, B.HAY);
shapeless([B.HAY], I.WHEAT, 9);
shaped(['WWW'], { W: I.WHEAT }, I.BREAD);
shapeless([B.COBBLE, LEAVES], B.MOSSY_COBBLE);
shaped(['CCC'], { C: B.COBBLE }, B.COBBLE_SLAB, 6);
shaped(['PPP'], { P: PLANKS }, B.PLANK_SLAB, 6);
shaped(['SSS'], { S: B.STONEBRICK }, B.BRICK_SLAB, 6);
shaped(['SSS'], { S: B.SANDSTONE }, B.SANDSTONE_SLAB, 6);
for (const [ing, blk] of [[I.IRON, B.IRON_BLOCK], [I.GOLD, B.GOLD_BLOCK], [I.DIAMOND, B.DIAMOND_BLOCK]]) {
  shaped(['XXX', 'XXX', 'XXX'], { X: ing }, blk); shapeless([blk], ing, 9);
}
shaped(['I.I', '.I.'], { I: I.IRON }, I.BUCKET);
shaped(['S.S', 'SSS', 'S.S'], { S: I.STICK }, B.LADDER, 3);
shaped(['PP', 'PP', 'PP'], { P: PLANKS }, I.DOOR, 3);
shaped(['.I', 'I.'], { I: I.IRON }, I.SHEARS);
shapeless([B.RED_FLOWER], I.RED_DYE, 2); shapeless([B.YELLOW_FLOWER], I.YELLOW_DYE, 2); shapeless([B.BLUE_FLOWER], I.BLUE_DYE, 2);
shapeless([B.WOOL, I.RED_DYE], B.WOOL_RED); shapeless([B.WOOL, I.YELLOW_DYE], B.WOOL_YELLOW); shapeless([B.WOOL, I.BLUE_DYE], B.WOOL_BLUE);
for (const [mat, tier] of [[PLANKS, 1], [B.COBBLE, 2], [I.IRON, 3], [I.DIAMOND, 4], [I.AETHER_INGOT, 5]]) {
  const k = { M: mat, S: I.STICK };
  shaped(['MMM', '.S.', '.S.'], k, toolId('pickaxe', tier));
  shaped(['MM', 'MS', '.S'], k, toolId('axe', tier));
  shaped(['M', 'S', 'S'], k, toolId('shovel', tier));
  shaped(['M', 'M', 'S'], k, toolId('sword', tier));
  shaped(['MM', '.S', '.S'], k, toolId('hoe', tier));
}
[I.LEATHER, I.IRON, I.DIAMOND, I.AETHER_INGOT].forEach((mat, m) => {
  const k = { M: mat };
  shaped(['MMM', 'M.M'], k, armorId(m, 0));
  shaped(['M.M', 'MMM', 'MMM'], k, armorId(m, 1));
  shaped(['MMM', 'M.M', 'M.M'], k, armorId(m, 2));
  shaped(['M.M', 'M.M'], k, armorId(m, 3));
});
RECIPES.forEach((r, i) => {
  r.idx = i;
  r.w = r.rows ? r.rows[0].length : Math.min(2, r.items.length);
  r.h = r.rows ? r.rows.length : Math.ceil(r.items.length / 2);
  r.table = r.rows ? r.w > 2 || r.h > 2 : r.items.length > 4;
});

const fits = (want, id) => (Array.isArray(want) ? want.includes(id) : want === id);
// station 'bench' (the gunsmith bench) makes bench recipes and fits attachments; other grids can't
function matchRecipe(grid, w, station) {
  if (station === 'bench') {
    // a gun plus one attachment it doesn't have yet: the same gun with it fitted
    const st = grid.filter(Boolean);
    if (st.length === 2) {
      const gun = st.find((s) => GUNS[s.id]), at = st.find((s) => ITEMS[s.id] && ITEMS[s.id].attach);
      if (gun && at) {
        const k = ITEMS[at.id].attach;
        if (hasAtt(gun, k) || (k === 'scope' && GUNS[gun.id].kind === 'scatter')) return null;
        return { id: gun.id, count: 1, stack: Object.assign({}, gun, { count: 1, att: [...(gun.att || []), k] }) };
      }
    }
  }
  let minX = w, minY = w, maxX = -1, maxY = -1;
  for (let y = 0; y < w; y++) for (let x = 0; x < w; x++) if (grid[y * w + x]) {
    minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y);
  }
  if (maxX < 0) return null;
  const bw = maxX - minX + 1, bh = maxY - minY + 1;
  const at = (x, y) => { const s = grid[(minY + y) * w + minX + x]; return s ? s.id : 0; };
  const present = grid.filter(Boolean).map((s) => s.id);
  for (const r of RECIPES) {
    if (!!r.bench !== (station === 'bench')) continue;
    if (r.items) {
      if (r.items.length !== present.length) continue;
      const left = present.slice();
      if (r.items.every((want) => { const k = left.findIndex((id) => fits(want, id)); if (k < 0) return false; left.splice(k, 1); return true; })) return { id: r.out[0], count: r.out[1], r };
      continue;
    }
    const rh = r.rows.length, rw = r.rows[0].length;
    if (rh !== bh || rw !== bw) continue;
    for (const mirror of [false, true]) {
      let ok = true;
      for (let y = 0; y < rh && ok; y++) for (let x = 0; x < rw && ok; x++) {
        const ch = r.rows[y][mirror ? rw - 1 - x : x];
        const id = at(x, y);
        if (ch === '.') { if (id) ok = false; } else if (!id || !fits(r.key[ch], id)) ok = false;
      }
      if (ok) return { id: r.out[0], count: r.out[1], r };
    }
  }
  return null;
}
function consumeGrid(grid) { for (let i = 0; i < grid.length; i++) if (grid[i]) { grid[i].count--; if (grid[i].count <= 0) grid[i] = null; } }
// ingredient list per grid cell for a recipe laid out in a w×w grid, or null if it doesn't fit
function recipeLayout(r, w) {
  if (r.table && w < 3) return null;
  const cells = new Array(w * w).fill(null);
  if (r.rows) r.rows.forEach((row, y) => [...row].forEach((ch, x) => { if (ch !== '.') cells[y * w + x] = r.key[ch]; }));
  else r.items.forEach((it, k) => { cells[Math.floor(k / 2) * w + (k % 2)] = it; });
  return cells;
}
function canCraft(r, inv, w) {
  const cells = recipeLayout(r, w); if (!cells) return false;
  const need = new Map();
  for (const c of cells) if (c !== null) { const k = JSON.stringify(c); need.set(k, (need.get(k) || 0) + 1); }
  for (const [k, n] of need) if (inv.count(JSON.parse(k)) < n) return false;
  return true;
}
const firstId = (want) => (Array.isArray(want) ? want[0] : want);

const SMELT = {
  [B.COBBLE]: B.STONE, [B.SAND]: B.GLASS, [B.IRON_ORE]: I.IRON, [B.GOLD_ORE]: I.GOLD, [B.CLAY]: B.BRICKS,
  [B.LOG]: I.COAL, [B.BIRCH_LOG]: I.COAL, [B.PINE_LOG]: I.COAL, [I.CLAY_BALL]: I.BRICK,
  [I.PORK]: I.COOKED_PORK, [I.BEEF]: I.STEAK, [I.MUTTON]: I.COOKED_MUTTON,
  [I.RAW_AETHER]: I.AETHER_INGOT, [B.AETHER_ORE]: I.AETHER_INGOT, [B.ASHSTONE]: B.EMBER_BRICKS, [B.CHARWOOD]: I.COAL, [B.GLOWCAP]: I.ROASTED_GLOWCAP, [B.EMBER_ORE]: I.EMBER_SHARD,
};
const COOK_TIME = 4;
const newFurnace = () => ({ input: null, fuel: null, output: null, burn: 0, burnMax: 0, cook: 0 });
// returns true while burning
function tickFurnace(f, dt) {
  const res = f.input ? SMELT[f.input.id] : undefined;
  const canSmelt = res !== undefined && (!f.output || (f.output.id === res && f.output.count < maxStack(res)));
  if (f.burn > 0) f.burn = Math.max(0, f.burn - dt);
  if (f.burn <= 0 && canSmelt && f.fuel && fuelOf(f.fuel.id) > 0) {
    f.burn = f.burnMax = fuelOf(f.fuel.id);
    const empties = ITEMS[f.fuel.id] && ITEMS[f.fuel.id].empties;
    f.fuel.count--; if (f.fuel.count <= 0) f.fuel = empties ? mkStack(empties, 1) : null;
  }
  if (f.burn > 0 && canSmelt) {
    f.cook += dt;
    if (f.cook >= COOK_TIME) {
      f.cook = 0;
      f.input.count--; if (f.input.count <= 0) f.input = null;
      if (f.output) f.output.count++; else f.output = mkStack(res, 1);
    }
  } else f.cook = Math.max(0, f.cook - dt * 2);
  return f.burn > 0;
}
Object.assign(globalThis, { mkStack, Inventory, RECIPES, matchRecipe, consumeGrid, recipeLayout, canCraft, firstId, fits, SMELT, COOK_TIME, newFurnace, tickFurnace });
});
