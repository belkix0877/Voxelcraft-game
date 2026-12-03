VC.module('worldgen', function () {
// ───────────────────────── terrain generation ─────────────────────────
const BIOME = { OCEAN: 0, BEACH: 1, PLAINS: 2, FOREST: 3, DESERT: 4, SNOWY: 5, MOUNTAINS: 6, BIRCH: 7, TAIGA: 8, RIVER: 9, EMBER: 10, SKY: 11 };
const BIOME_NAMES = ['Ocean', 'Beach', 'Plains', 'Forest', 'Desert', 'Snowy Tundra', 'Mountains', 'Birch Forest', 'Taiga', 'River', 'The Emberdeep', 'The Skyreach'];
// [tree density, tall grass, flowers]
const BIOME_FLORA = [
  [0, 0, 0], [0, 0, 0], [0.004, 0.16, 0.025], [0.034, 0.08, 0.008], [0, 0, 0], [0.008, 0.02, 0],
  [0.006, 0.04, 0.004], [0.03, 0.1, 0.012], [0.028, 0.06, 0.002], [0, 0.02, 0],
];
const MAX_TREE = 0.034;
// biome tint colours (multipliers on a neutral green texture)
const TINT_GRASS = { hot: [1.08, 1.0, 0.62], lush: [0.72, 1.02, 0.6], cold: [0.72, 0.9, 0.82], base: [0.84, 1.0, 0.66] };

// the original generator, kept so worlds made before 4.1 keep generating the same terrain
class WorldGenV1 {
  constructor(seed) {
    this.seed = seed | 0; this.version = 1;
    const n = (k) => new Noise((this.seed * 31 + k * 7919) | 0);
    this.nCont = n(1); this.nDet = n(2); this.nMtn = n(3); this.nRidge = n(4);
    this.nTemp = n(5); this.nMoist = n(6); this.nCaveA = n(7); this.nCaveB = n(8); this.nCavern = n(9);
    this.nRiver = n(10); this.nPatch = n(11); this.nVar = n(12);
  }
  climate(x, z) { return { t: this.nTemp.fbm2(x / 700, z / 700, 3), m: this.nMoist.fbm2(x / 560, z / 560, 3) }; }
  column(x, z) {
    const cont = this.nCont.fbm2(x / 520, z / 520, 4);
    const det = this.nDet.fbm2(x / 90, z / 90, 4);
    const mtn = smoothstep(0.08, 0.4, this.nMtn.fbm2(x / 640 + 31.7, z / 640 - 12.3, 3));
    const ridge = 1 - Math.abs(this.nRidge.fbm2(x / 140, z / 140, 3)) * 2;
    let h = SEA + 2 + cont * 34 + det * 6 + mtn * (12 + 16 * Math.max(0, ridge));
    // rivers carve channels through low and mid terrain
    const rv = Math.abs(this.nRiver.fbm2(x / 380, z / 380, 3));
    let river = false;
    if (rv < 0.045 && h > SEA - 2 && h < 46) {
      const t = smoothstep(0.045, 0.012, rv);
      h = lerp(h, SEA - 3, t);
      river = t > 0.55;
    }
    h = Math.round(clamp(h, 3, CH - 4));
    const { t, m } = this.climate(x, z);
    let biome;
    if (river && h <= SEA) biome = t < -0.2 ? BIOME.SNOWY : BIOME.RIVER;
    else if (h < SEA) biome = BIOME.OCEAN;
    else if (h > 44) biome = BIOME.MOUNTAINS;
    else if (t < -0.2) biome = BIOME.SNOWY;
    else if (h <= SEA + 1) biome = BIOME.BEACH;
    else if (t > 0.18 && m < 0.02) biome = BIOME.DESERT;
    else if (t < -0.08 && m > -0.05) biome = BIOME.TAIGA;
    else if (m > 0.2) biome = BIOME.BIRCH;
    else if (m > 0.08) biome = BIOME.FOREST;
    else biome = BIOME.PLAINS;
    return { h, biome, t, m };
  }
  // grass/foliage tint from smooth climate values
  tint(x, z) {
    const { t, m } = this.climate(x, z);
    const hot = clamp((t - 0.05) * 3, 0, 1) * clamp(1 - m * 3, 0, 1), cold = clamp((-t - 0.05) * 4, 0, 1), lush = clamp(m * 4, 0, 1) * (1 - cold);
    const c = TINT_GRASS.base.slice();
    for (let i = 0; i < 3; i++) c[i] = lerp(lerp(lerp(c[i], TINT_GRASS.lush[i], lush * 0.8), TINT_GRASS.hot[i], hot), TINT_GRASS.cold[i], cold);
    return c;
  }
  topBlock(biome, h) {
    switch (biome) {
      case BIOME.OCEAN: return h >= SEA - 4 ? B.SAND : B.GRAVEL;
      case BIOME.BEACH: case BIOME.DESERT: case BIOME.RIVER: return B.SAND;
      case BIOME.SNOWY: return h < SEA ? B.GRAVEL : B.SNOW_GRASS;
      case BIOME.MOUNTAINS: return h >= 53 ? B.SNOW_GRASS : h >= 47 ? B.STONE : B.GRASS;
      default: return B.GRASS;
    }
  }
  fillerBlock(biome, h, depth) {
    if (biome === BIOME.DESERT) return depth < 3 ? B.SAND : B.SANDSTONE;
    if (biome === BIOME.BEACH || biome === BIOME.OCEAN || biome === BIOME.RIVER) return depth < 3 ? (biome === BIOME.OCEAN && h < SEA - 4 ? B.GRAVEL : B.SAND) : B.STONE;
    if (biome === BIOME.MOUNTAINS && h >= 47 && h < 53) return B.STONE;
    return B.DIRT;
  }
  isCave(x, y, z) {
    const a = this.nCaveA.n3(x / 30, y / 16, z / 30), b = this.nCaveB.n3(x / 30, y / 16, z / 30);
    if (a * a + b * b < 0.011) return true;
    return y < 30 && this.nCavern.n3(x / 64, y / 28, z / 64) > 0.62;
  }
  ore(x, y, z) {
    const s = this.seed;
    if (y < 52 && hash3(x >> 1, y >> 1, z >> 1, s + 11) < 0.022 && hash3(x, y, z, s + 12) < 0.55) return B.COAL_ORE;
    if (y < 40 && hash3(x >> 1, y >> 1, z >> 1, s + 13) < 0.014 && hash3(x, y, z, s + 14) < 0.5) return B.IRON_ORE;
    if (y < 26 && hash3(x >> 1, y >> 1, z >> 1, s + 15) < 0.006 && hash3(x, y, z, s + 16) < 0.5) return B.GOLD_ORE;
    if (y < 15 && hash3(x >> 1, y >> 1, z >> 1, s + 17) < 0.004 && hash3(x, y, z, s + 18) < 0.45) return B.DIAMOND_ORE;
    return 0;
  }
  treeKind(biome, x, z) {
    const r = hash3(x, 5, z, this.seed + 24);
    if (biome === BIOME.TAIGA || biome === BIOME.SNOWY) return 'pine';
    if (biome === BIOME.MOUNTAINS) return r < 0.7 ? 'pine' : 'oak';
    if (biome === BIOME.BIRCH) return r < 0.85 ? 'birch' : 'oak';
    if (biome === BIOME.FOREST) return r < 0.2 ? 'birch' : r < 0.32 ? 'bigoak' : 'oak';
    return 'oak';
  }
  // fills a chunk's block + meta arrays
  generate(cx, cz, b, meta) {
    const x0 = cx * CS, z0 = cz * CS, s = this.seed;
    const cols = new Array(CS * CS);
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      const x = x0 + lx, z = z0 + lz;
      const col = this.column(x, z); cols[lx + lz * CS] = col;
      const { h, biome } = col;
      const top = this.topBlock(biome, h);
      const wet = biome === BIOME.RIVER || biome === BIOME.OCEAN || (biome === BIOME.BEACH && h <= SEA);
      const clayPatch = wet && h < SEA && h >= SEA - 6 && this.nPatch.n2(x / 9, z / 9) > 0.45;
      for (let y = 0; y < CH; y++) {
        let id = 0;
        if (y === 0 || (y <= 2 && hash3(x, y, z, s + 1) < 0.5)) id = B.BEDROCK;
        else if (y <= h) {
          const depth = h - y;
          if (depth === 0) id = clayPatch ? B.CLAY : top;
          else if (depth < 6 && (depth < 4 || biome === BIOME.DESERT)) id = clayPatch && depth < 2 ? B.CLAY : this.fillerBlock(biome, h, depth);
          else id = B.STONE;
          const roof = wet || biome === BIOME.BEACH ? 6 : 1;
          if (y > 3 && depth >= roof && this.isCave(x, y, z)) id = y <= 8 ? B.LAVA : 0;
          else if (id === B.STONE) id = this.ore(x, y, z) || B.STONE;
        } else if (y <= SEA) id = y === SEA && biome === BIOME.SNOWY ? B.ICE : B.WATER;
        b[lx + lz * CS + y * CS * CS] = id;
      }
    }
    // trees can overhang from neighbouring columns, so scan a margin
    for (let z = z0 - 3; z < z0 + CS + 3; z++) for (let x = x0 - 3; x < x0 + CS + 3; x++) {
      const r = hash3(x, 0, z, s + 21);
      if (r >= MAX_TREE) continue;
      const inside = x >= x0 && x < x0 + CS && z >= z0 && z < z0 + CS;
      const col = inside ? cols[(x - x0) + (z - z0) * CS] : this.column(x, z);
      if (r >= BIOME_FLORA[col.biome][0]) continue;
      if (col.h <= SEA || col.h > CH - 14) continue;
      const top = this.topBlock(col.biome, col.h);
      if (top !== B.GRASS && top !== B.SNOW_GRASS) continue;
      if (this.nPatch.n2(x / 9, z / 9) > 0.45 && col.h <= SEA + 1) continue;
      this.placeTree(this.treeKind(col.biome, x, z), x, col.h, z, (wx, wy, wz, id, onlyAir) => {
        const lx = wx - x0, lz = wz - z0;
        if (lx < 0 || lx >= CS || lz < 0 || lz >= CS || wy < 0 || wy >= CH) return;
        const i = lx + lz * CS + wy * CS * CS;
        if (onlyAir && b[i] !== 0) return;
        b[i] = id;
      });
    }
    // ground plants and cacti
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      const col = cols[lx + lz * CS], x = x0 + lx, z = z0 + lz;
      const below = b[lx + lz * CS + col.h * CS * CS];
      const ai = lx + lz * CS + (col.h + 1) * CS * CS;
      if (col.h + 1 >= CH || b[ai] !== 0) continue;
      const r = hash3(x, 7, z, s + 41);
      if (col.biome === BIOME.DESERT && below === B.SAND) {
        if (r < 0.006) { const tall = 1 + Math.floor(hash3(x, 2, z, s + 32) * 3); for (let y = col.h + 1; y <= col.h + tall && y < CH; y++) b[lx + lz * CS + y * CS * CS] = B.CACTUS; }
        else if (r < 0.016) b[ai] = B.DEAD_BUSH;
        continue;
      }
      if (below !== B.GRASS && below !== B.SNOW_GRASS) continue;
      const [, grass, flowers] = BIOME_FLORA[col.biome];
      const patch = this.nVar.n2(x / 24, z / 24);
      if (r < flowers * (1 + patch)) {
        const f = hash3(x >> 3, 9, z >> 3, s + 43);
        b[ai] = f < 0.45 ? B.RED_FLOWER : f < 0.85 ? B.YELLOW_FLOWER : B.BLUE_FLOWER;
      } else if (hash3(x, 8, z, s + 42) < grass * (0.6 + patch)) b[ai] = B.TALL_GRASS;
    }
  }
  // set(x, y, z, id, onlyIntoAir, meta)
  placeTree(kind, x, h, z, set) {
    const s = this.seed, r = hash3(x, 3, z, s + 22);
    set(x, h, z, B.DIRT, false);
    if (kind === 'pine') {
      const th = 7 + Math.floor(r * 4), top = h + th;
      for (let y = h + 3; y <= top + 1; y++) {
        const d = top + 1 - y, rad = y > top - 1 ? 0 : d % 3 === 0 ? 1 : Math.min(3, 1 + Math.floor(d / 2.2));
        for (let dz = -rad; dz <= rad; dz++) for (let dx = -rad; dx <= rad; dx++) {
          if (Math.abs(dx) + Math.abs(dz) > rad + (rad > 1 ? 1 : 0)) continue;
          set(x + dx, y, z + dz, B.PINE_LEAVES, true);
        }
      }
      set(x, top + 2, z, B.PINE_LEAVES, true);
      for (let y = h + 1; y <= top; y++) set(x, y, z, B.PINE_LOG, false);
      return;
    }
    const big = kind === 'bigoak';
    const log = kind === 'birch' ? B.BIRCH_LOG : B.LOG, leaf = kind === 'birch' ? B.BIRCH_LEAVES : B.LEAVES;
    const th = (kind === 'birch' ? 5 : big ? 6 : 4) + Math.floor(r * 3), topY = h + th;
    const R = big ? 3 : 2;
    for (let dy = big ? -3 : -2; dy <= 1; dy++) {
      const y = topY + dy, rad = dy <= -1 ? R : big && dy === 0 ? 2 : 1;
      for (let dz = -rad; dz <= rad; dz++) for (let dx = -rad; dx <= rad; dx++) {
        const corner = Math.abs(dx) === rad && Math.abs(dz) === rad;
        if (corner && (dy === 1 || hash3(x + dx, y, z + dz, s + 23) < 0.5)) continue;
        if (big && rad === 3 && dx * dx + dz * dz > 10) continue;
        set(x + dx, y, z + dz, leaf, true);
      }
    }
    for (let y = h + 1; y < topY; y++) set(x, y, z, log, false);
  }
  findSpawn() {
    for (let r = 0; r < 800; r += 6) {
      const steps = Math.max(1, Math.floor((2 * Math.PI * r) / 6));
      for (let i = 0; i < steps; i++) {
        const a = (i / steps) * Math.PI * 2;
        const x = Math.round(Math.cos(a) * r), z = Math.round(Math.sin(a) * r);
        const c = this.column(x, z);
        if (c.h > SEA + 1 && [BIOME.PLAINS, BIOME.FOREST, BIOME.BIRCH, BIOME.TAIGA].includes(c.biome)) return { x: x + 0.5, z: z + 0.5, h: c.h };
      }
    }
    return { x: 0.5, z: 0.5, h: SEA + 1 };
  }
}
// ───────────────────────── terrain generation v2 ─────────────────────────
// Continents, erosion and ridged peaks shape the land; rivers wind through valleys;
// steep slopes show bare rock; trees come in several natural shapes; ores form veins.
const GEN_LATEST = 2;
// piecewise-linear curve through [x, y] points
function curve(pts, x) {
  if (x <= pts[0][0]) return pts[0][1];
  for (let i = 1; i < pts.length; i++) if (x <= pts[i][0]) { const [x0, y0] = pts[i - 1], [x1, y1] = pts[i]; return y0 + ((y1 - y0) * (x - x0)) / (x1 - x0); }
  return pts[pts.length - 1][1];
}
// continentalness -> base height: deep sea, shelf, coast, lowland, upland
const CONT_CURVE = [[-1, SEA - 17], [-0.45, SEA - 13], [-0.22, SEA - 6], [-0.1, SEA - 2], [-0.03, SEA + 1], [0.1, SEA + 4], [0.32, SEA + 8], [0.6, SEA + 13], [1, SEA + 16]];
// [trees per column, tall grass, flowers, bushes, fallen logs, boulders]
const FLORA2 = [
  [0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0], [0.005, 0.2, 0.03, 0.1, 0.004, 0.003], [0.05, 0.1, 0.01, 0.16, 0.03, 0.012],
  [0, 0, 0, 0, 0, 0], [0.012, 0.03, 0, 0.04, 0.006, 0.01], [0.014, 0.05, 0.006, 0.05, 0.004, 0.05], [0.045, 0.12, 0.016, 0.1, 0.025, 0.006],
  [0.045, 0.07, 0.003, 0.08, 0.035, 0.03], [0, 0.02, 0, 0, 0, 0],
];
const TREE_GRID = 4, TREE_MARGIN = 7;
const ORE_VEINS = [ // [block, veins per chunk, min y, max y, min size, max size]
  [B.COAL_ORE, 13, 6, 56, 6, 14], [B.IRON_ORE, 9, 3, 42, 4, 9], [B.GOLD_ORE, 2.4, 3, 26, 3, 7], [B.DIAMOND_ORE, 1.1, 2, 15, 2, 5],
  [B.GRAVEL, 2.5, 6, 50, 12, 24], [B.DIRT, 2.5, 20, 56, 12, 24], [B.CLAY, 0.6, 10, 30, 8, 14],
];

class WorldGen2 {
  constructor(seed) {
    this.seed = seed | 0; this.version = 2;
    const n = (k) => new Noise((this.seed * 31 + k * 7919 + 104729) | 0);
    this.nWarpX = n(1); this.nWarpZ = n(2); this.nCont = n(3); this.nEro = n(4); this.nRidge = n(5); this.nDet = n(6);
    this.nRiver = n(7); this.nTemp = n(8); this.nMoist = n(9); this.nCaveA = n(10); this.nCaveB = n(11); this.nCavern = n(12);
    this.nPatch = n(13); this.nVar = n(14); this.nForest = n(15); this.nSoil = n(16); this.nEntr = n(17);
  }
  climate(x, z) { return { t: this.nTemp.fbm2(x / 1700, z / 1700, 2) * 1.25, m: this.nMoist.fbm2(x / 1100, z / 1100, 2) * 1.2 }; }
  column(x, z) {
    // domain warping bends coastlines and ridges into organic shapes
    const wx = x + this.nWarpX.fbm2(x / 260, z / 260, 2) * 52, wz = z + this.nWarpZ.fbm2(x / 260, z / 260, 2) * 52;
    const cont = this.nCont.fbm2(wx / 680, wz / 680, 4) * 1.5 + 0.1;
    const ero = smoothstep(-0.32, 0.32, this.nEro.fbm2(wx / 480, wz / 480, 3)); // 1 = worn smooth, 0 = rugged
    const land = smoothstep(-0.06, 0.14, cont);
    const ridge = clamp(1 - Math.abs(this.nRidge.fbm2(wx / 200, wz / 200, 3)) * 1.7, 0, 1);
    const det = this.nDet.fbm2(x / 54, z / 54, 3);
    let h = curve(CONT_CURVE, cont);
    h += det * lerp(9, 2.5, ero) * (0.3 + 0.7 * land);
    const mtn = smoothstep(0.1, 0.5, cont) * Math.pow(1 - ero, 1.2);
    h += mtn * (5 + 28 * ridge * ridge);
    // rivers flatten a valley floor, then cut a channel down to below sea level
    let river = false;
    if (h > SEA - 3 && mtn < 0.65) {
      const rv = Math.abs(this.nRiver.fbm2(wz / 360 + 17.3, wx / 360 - 4.1, 3));
      const valley = smoothstep(0.11, 0.035, rv) * (1 - mtn);
      if (valley > 0) {
        h = lerp(h, Math.min(h, SEA + 2), valley * 0.8);
        const bed = smoothstep(0.034, 0.012, rv) * (1 - mtn * 0.5);
        h = lerp(h, SEA - 3, bed);
        river = bed > 0.5;
      }
    }
    if (h > 50) h = 50 + (h - 50) * 0.55; // soften the very top so peaks stay under the build limit
    h = Math.round(clamp(h, 4, CH - 5));
    const c = this.climate(x, z);
    const t = c.t - Math.max(0, h - SEA - 14) * 0.015, m = c.m; // it gets colder higher up
    let biome;
    if (river && h <= SEA) biome = t < -0.25 ? BIOME.SNOWY : BIOME.RIVER;
    else if (h < SEA) biome = BIOME.OCEAN;
    else if (mtn > 0.28 && h > 40) biome = BIOME.MOUNTAINS;
    else if (t < -0.3) biome = BIOME.SNOWY;
    else if (h <= SEA + 1 && cont < 0.06) biome = BIOME.BEACH;
    else if (t > 0.2 && m < 0.0) biome = BIOME.DESERT;
    else if (t < -0.06 && m > -0.12) biome = BIOME.TAIGA;
    else if (m > 0.2) biome = BIOME.BIRCH;
    else if (m > 0.03) biome = BIOME.FOREST;
    else biome = BIOME.PLAINS;
    return { h, biome, t, m, mtn };
  }
  tint(x, z) { return WorldGenV1.prototype.tint.call(this, x, z); }
  // surface blocks for a column given how steep the ground is around it
  surface(col, slope, x, z) {
    const { h, biome } = col, s = this.seed;
    const soil = 3 + Math.floor((this.nSoil.n2(x / 22, z / 22) + 1) * 1.2);
    let top = B.GRASS, fill = B.DIRT, depth = soil;
    const rocky = slope >= 3 || (slope >= 2 && h > 44);
    switch (biome) {
      case BIOME.OCEAN: top = fill = h >= SEA - 5 ? B.SAND : B.GRAVEL; depth = 3; break;
      case BIOME.RIVER: top = fill = hash3(x >> 2, 1, z >> 2, s + 5) < 0.3 ? B.GRAVEL : B.SAND; depth = 3; break;
      case BIOME.BEACH: if (slope <= 1) { top = fill = B.SAND; depth = 4; } else { top = fill = hash3(x, 2, z, s + 6) < 0.5 ? B.GRAVEL : B.STONE; depth = 2; } break;
      case BIOME.DESERT: top = fill = B.SAND; depth = 4; break;
      case BIOME.SNOWY: top = h < SEA ? B.GRAVEL : B.SNOW_GRASS; break;
      case BIOME.MOUNTAINS:
        if (h >= 51) top = B.SNOW_GRASS;
        else if (h >= 45 && this.nPatch.n2(x / 11, z / 11) > -0.1) { top = B.STONE; fill = B.STONE; }
        break;
    }
    if (rocky && biome !== BIOME.DESERT && biome !== BIOME.OCEAN && biome !== BIOME.RIVER) {
      top = h >= 53 && slope < 4 ? B.SNOW_GRASS : hash3(x, 3, z, s + 7) < 0.15 ? B.GRAVEL : B.STONE;
      fill = B.STONE; depth = 1;
    }
    return { top, fill, depth, desert: biome === BIOME.DESERT };
  }
  topBlock(biome, h) { return WorldGenV1.prototype.topBlock.call(this, biome, h); }
  treeKind(biome, x, z) {
    const r = hash3(x, 5, z, this.seed + 24);
    switch (biome) {
      case BIOME.TAIGA: return r < 0.6 ? 'pine' : 'tallpine';
      case BIOME.SNOWY: return r < 0.7 ? 'pine' : 'tallpine';
      case BIOME.MOUNTAINS: return r < 0.75 ? 'pine' : 'oak';
      case BIOME.BIRCH: return r < 0.85 ? 'birch' : 'oak';
      case BIOME.FOREST: return r < 0.5 ? 'oak' : r < 0.72 ? 'bigoak' : 'birch';
      default: return r < 0.8 ? 'oak' : 'bigoak';
    }
  }
  generate(cx, cz, b, meta) {
    const x0 = cx * CS, z0 = cz * CS, s = this.seed, W = CS + 2, PL = CS * CS;
    // columns with a one-block margin so slopes can be measured at the chunk edge
    const cols = new Array(W * W);
    for (let lz = -1; lz <= CS; lz++) for (let lx = -1; lx <= CS; lx++) cols[lx + 1 + (lz + 1) * W] = this.column(x0 + lx, z0 + lz);
    const C = (lx, lz) => cols[lx + 1 + (lz + 1) * W];
    const slopeAt = (lx, lz) => { const h = C(lx, lz).h; return Math.max(Math.abs(h - C(lx + 1, lz).h), Math.abs(h - C(lx - 1, lz).h), Math.abs(h - C(lx, lz + 1).h), Math.abs(h - C(lx, lz - 1).h)); };
    // cave noise sampled every 4 blocks and interpolated: far fewer noise calls than per block
    const GX = 5, GY = 17, NG = GX * GX * GY;
    const nA = new Float32Array(NG), nB = new Float32Array(NG), nC = new Float32Array(NG);
    for (let gy = 0; gy < GY; gy++) for (let gz = 0; gz < GX; gz++) for (let gx = 0; gx < GX; gx++) {
      const x = x0 + gx * 4, y = gy * 4, z = z0 + gz * 4, i = gx + gz * GX + gy * GX * GX;
      nA[i] = this.nCaveA.n3(x / 30, y / 16, z / 30); nB[i] = this.nCaveB.n3(x / 30, y / 16, z / 30);
      nC[i] = y < 36 ? this.nCavern.n3(x / 64, y / 28, z / 64) : -1;
    }
    const ca = new Float32Array(GY), cb = new Float32Array(GY), cc = new Float32Array(GY);
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      const x = x0 + lx, z = z0 + lz, col = C(lx, lz), h = col.h, slope = slopeAt(lx, lz);
      const sf = this.surface(col, slope, x, z), biome = col.biome;
      const wet = biome === BIOME.RIVER || biome === BIOME.OCEAN || (biome === BIOME.BEACH && h <= SEA);
      const clay = wet && h < SEA && h >= SEA - 6 && this.nPatch.n2(x / 9, z / 9) > 0.45;
      const roof = wet || biome === BIOME.BEACH ? 6 : this.nEntr.n2(x / 48, z / 48) > 0.58 ? 0 : 1;
      // bilinear cave noise for this column at each grid level
      const fx = lx / 4, fz = lz / 4, ix = Math.floor(fx), iz = Math.floor(fz), tx = fx - ix, tz = fz - iz;
      const w00 = (1 - tx) * (1 - tz), w10 = tx * (1 - tz), w01 = (1 - tx) * tz, w11 = tx * tz;
      for (let gy = 0; gy < GY; gy++) {
        const i00 = ix + iz * GX + gy * GX * GX, i10 = i00 + 1, i01 = i00 + GX, i11 = i01 + 1;
        ca[gy] = nA[i00] * w00 + nA[i10] * w10 + nA[i01] * w01 + nA[i11] * w11;
        cb[gy] = nB[i00] * w00 + nB[i10] * w10 + nB[i01] * w01 + nB[i11] * w11;
        cc[gy] = nC[i00] * w00 + nC[i10] * w10 + nC[i01] * w01 + nC[i11] * w11;
      }
      const ytop = Math.max(h, SEA), ice = biome === BIOME.SNOWY || (biome === BIOME.RIVER && col.t < -0.22);
      const base = lx + lz * CS;
      for (let y = 0; y <= ytop; y++) {
        let id;
        if (y === 0 || (y <= 2 && hash3(x, y, z, s + 1) < 0.5)) id = B.BEDROCK;
        else if (y <= h) {
          const depth = h - y;
          if (depth === 0) id = clay ? B.CLAY : sf.top;
          else if (depth < sf.depth) id = clay && depth < 2 ? B.CLAY : sf.fill;
          else if (sf.desert && depth < sf.depth + 3) id = B.SANDSTONE;
          else id = B.STONE;
          if (y > 3 && depth >= roof) {
            const gy = y >> 2, ty = (y & 3) / 4, gy1 = Math.min(gy + 1, GY - 1);
            const a = lerp(ca[gy], ca[gy1], ty), bb = lerp(cb[gy], cb[gy1], ty);
            if (a * a + bb * bb < 0.012 || (y < 32 && lerp(cc[gy], cc[gy1], ty) > 0.6)) id = y <= 8 ? B.LAVA : 0;
          }
        } else id = y === SEA && ice ? B.ICE : B.WATER;
        b[base + y * PL] = id;
      }
    }
    this.veins(cx, cz, b);
    this.decorate(cx, cz, b, meta, C, slopeAt);
    buildStructures(this, cx, cz, b, meta);
  }
  // ores and pockets of gravel, dirt and clay as blobby veins, which may cross chunk borders
  veins(cx, cz, b) {
    const x0 = cx * CS, z0 = cz * CS, PL = CS * CS;
    for (let oz = -1; oz <= 1; oz++) for (let ox = -1; ox <= 1; ox++) {
      const R = mulberry32((hash3(cx + ox, 77, cz + oz, this.seed + 61) * 4294967296) | 0);
      for (const [ore, per, ymin, ymax, smin, smax] of ORE_VEINS) {
        const n = Math.floor(per) + (R() < per % 1 ? 1 : 0);
        for (let v = 0; v < n; v++) {
          let x = (cx + ox) * CS + R() * CS, z = (cz + oz) * CS + R() * CS, y = ymin + R() * (ymax - ymin);
          const size = smin + Math.floor(R() * (smax - smin + 1)), a = R() * Math.PI * 2, e = (R() - 0.5) * 1.2;
          const dx = Math.cos(a) * Math.cos(e), dy = Math.sin(e), dz = Math.sin(a) * Math.cos(e);
          const rad = size > 10 ? 1.6 : 1.05, ex = x + dx * size * 0.5, ez = z + dz * size * 0.5;
          // skip veins that can't reach this chunk (the random draws above keep every chunk in step)
          if (Math.max(x, ex) + rad < x0 || Math.min(x, ex) - rad >= x0 + CS || Math.max(z, ez) + rad < z0 || Math.min(z, ez) - rad >= z0 + CS) continue;
          const r2 = rad * rad;
          for (let k = 0; k < size; k += 2) {
            const px = x + dx * k * 0.5 - x0, py = y + dy * k * 0.5, pz = z + dz * k * 0.5 - z0;
            const xa = Math.max(0, Math.floor(px - rad)), xb = Math.min(CS - 1, Math.floor(px + rad));
            const za = Math.max(0, Math.floor(pz - rad)), zb = Math.min(CS - 1, Math.floor(pz + rad));
            const ya = Math.max(1, Math.floor(py - rad)), yb = Math.min(CH - 1, Math.floor(py + rad));
            for (let yy = ya; yy <= yb; yy++) {
              const ey = yy + 0.5 - py;
              for (let zz = za; zz <= zb; zz++) {
                const ez = zz + 0.5 - pz, eyz = ey * ey + ez * ez;
                for (let xx = xa; xx <= xb; xx++) {
                  const ex = xx + 0.5 - px;
                  if (ex * ex + eyz > r2) continue;
                  const i = xx + zz * CS + yy * PL;
                  if (b[i] === B.STONE) b[i] = ore;
                }
              }
            }
          }
        }
      }
    }
  }
  // trees, bushes, fallen logs and boulders on a jittered grid, then ground plants
  decorate(cx, cz, b, meta, C, slopeAt) {
    const x0 = cx * CS, z0 = cz * CS, s = this.seed, PL = CS * CS, G = TREE_GRID, M = TREE_MARGIN;
    const set = (wx, wy, wz, id, onlyAir, m) => {
      const lx = wx - x0, lz = wz - z0;
      if (lx < 0 || lx >= CS || lz < 0 || lz >= CS || wy < 0 || wy >= CH) return;
      const i = lx + lz * CS + wy * PL;
      if (onlyAir && b[i] !== 0) return;
      b[i] = id; meta[i] = m || 0;
    };
    const colAt = (x, z) => {
      const lx = x - x0, lz = z - z0;
      if (lx >= -1 && lx <= CS && lz >= -1 && lz <= CS) return C(lx, lz);
      return this.column(x, z);
    };
    const slopeOf = (x, z, h) => {
      const lx = x - x0, lz = z - z0;
      if (lx >= 0 && lx < CS && lz >= 0 && lz < CS) return slopeAt(lx, lz);
      return Math.max(Math.abs(h - colAt(x + 1, z).h), Math.abs(h - colAt(x - 1, z).h), Math.abs(h - colAt(x, z + 1).h), Math.abs(h - colAt(x, z - 1).h));
    };
    const villages = villagesNear(this, x0 - M, z0 - M, x0 + CS + M, z0 + CS + M); // villages keep their land clear of trees
    for (let gz = Math.floor((z0 - M) / G); gz <= Math.floor((z0 + CS + M) / G); gz++) for (let gx = Math.floor((x0 - M) / G); gx <= Math.floor((x0 + CS + M) / G); gx++) {
      const px = gx * G + Math.floor(hash3(gx, 12, gz, s + 22) * G), pz = gz * G + Math.floor(hash3(gx, 13, gz, s + 23) * G);
      if (px < x0 - M || px >= x0 + CS + M || pz < z0 - M || pz >= z0 + CS + M) continue;
      if (villages.length && villages.some((v) => Math.hypot(v.x - px, v.z - pz) < v.radius)) continue;
      const r = hash3(gx, 11, gz, s + 21);
      if (r > 0.95) continue;
      const col = colAt(px, pz), F = FLORA2[col.biome];
      if (!F[0] && !F[3] && !F[5]) continue;
      if (col.h <= SEA || col.h > CH - 16) continue;
      const slope = slopeOf(px, pz, col.h), top = this.surface(col, slope, px, pz).top;
      const forest = 0.35 + smoothstep(-0.35, 0.35, this.nForest.fbm2(px / 90, pz / 90, 2));
      const pTree = F[0] * G * G * forest, pBush = F[3] * forest, pLog = F[4], pRock = F[5];
      const grassy = top === B.GRASS || top === B.SNOW_GRASS;
      if (r < pTree) {
        if (grassy && slope <= 1) this.placeTree(this.treeKind(col.biome, px, pz), px, col.h, pz, set);
      } else if (r < pTree + pBush) {
        if (grassy && slope <= 2) this.placeTree(col.biome === BIOME.TAIGA || col.biome === BIOME.SNOWY ? 'pinebush' : 'bush', px, col.h, pz, set);
      } else if (r < pTree + pBush + pLog) {
        if (grassy && slope === 0) this.placeTree('fallen', px, col.h, pz, set);
      } else if (r < pTree + pBush + pLog + pRock) {
        if (slope <= 2 && top !== B.SAND) this.boulder(px, col.h, pz, set);
      }
    }
    // ground plants and cacti
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      const col = C(lx, lz), x = x0 + lx, z = z0 + lz;
      if (col.h + 1 >= CH) continue;
      const below = b[lx + lz * CS + col.h * PL], ai = lx + lz * CS + (col.h + 1) * PL;
      if (b[ai] !== 0) continue;
      const r = hash3(x, 7, z, s + 41);
      if (col.biome === BIOME.DESERT && below === B.SAND) {
        if (r < 0.005 && slopeAt(lx, lz) === 0) { const tall = 1 + Math.floor(hash3(x, 2, z, s + 32) * 3); for (let y = col.h + 1; y <= col.h + tall && y < CH; y++) b[lx + lz * CS + y * PL] = B.CACTUS; }
        else if (r < 0.016) b[ai] = B.DEAD_BUSH;
        continue;
      }
      if (below !== B.GRASS && below !== B.SNOW_GRASS) continue;
      const F = FLORA2[col.biome], patch = this.nVar.n2(x / 24, z / 24);
      if (r < F[2] * (1 + patch * 1.5)) {
        const f = hash3(x >> 3, 9, z >> 3, s + 43);
        b[ai] = f < 0.45 ? B.RED_FLOWER : f < 0.85 ? B.YELLOW_FLOWER : B.BLUE_FLOWER;
      } else if (hash3(x, 8, z, s + 42) < F[1] * (0.5 + patch * 1.2)) b[ai] = B.TALL_GRASS;
    }
  }
  boulder(x, h, z, set) {
    const r = 0.9 + hash3(x, 4, z, this.seed + 25) * 0.9, mossy = hash3(x, 6, z, this.seed + 26);
    for (let dy = -1; dy <= 2; dy++) for (let dz = -2; dz <= 2; dz++) for (let dx = -2; dx <= 2; dx++) {
      const d = Math.hypot(dx, dy * 1.3, dz) + hash3(x + dx, h + dy, z + dz, this.seed + 27) * 0.5;
      if (d > r + 0.4) continue;
      const id = hash3(x + dx, h + dy, z + dz, this.seed + 28) < mossy * 0.8 ? B.MOSSY_COBBLE : B.COBBLE;
      set(x + dx, h + dy + 1, z + dz, id, dy >= 0);
    }
  }
  // set(x, y, z, id, onlyIntoAir, meta); log meta is the axis: 0 up, 1 along x, 2 along z
  placeTree(kind, x, h, z, set) {
    const s = this.seed, R = mulberry32((hash3(x, 3, z, s + 22) * 4294967296) | 0);
    const logs = [], leaves = new Map();
    let logId = B.LOG, leafId = B.LEAVES;
    if (kind === 'birch') { logId = B.BIRCH_LOG; leafId = B.BIRCH_LEAVES; }
    else if (kind === 'pine' || kind === 'tallpine' || kind === 'pinebush') { logId = B.PINE_LOG; leafId = B.PINE_LEAVES; }
    const log = (lx, ly, lz, axis = 0) => logs.push([lx, ly, lz, axis]);
    const leaf = (lx, ly, lz) => leaves.set(lx + ',' + ly + ',' + lz, [lx, ly, lz]);
    // rough ellipsoid of leaves; the edge is jittered per cell so crowns look natural
    const blob = (bx, by, bz, rx, ry) => {
      for (let dy = -Math.ceil(ry); dy <= Math.ceil(ry); dy++) for (let dz = -Math.ceil(rx); dz <= Math.ceil(rx); dz++) for (let dx = -Math.ceil(rx); dx <= Math.ceil(rx); dx++) {
        const cx = Math.round(bx) + dx, cy = Math.round(by) + dy, cz = Math.round(bz) + dz;
        const ex = (cx - bx) / rx, ey = (cy - by) / ry, ez = (cz - bz) / rx;
        if (ex * ex + ey * ey + ez * ez < 1.05 - hash3(cx, cy, cz, s + 23) * 0.35) leaf(cx, cy, cz);
      }
    };
    const disc = (bx, by, bz, r) => {
      const n = Math.ceil(r);
      for (let dz = -n; dz <= n; dz++) for (let dx = -n; dx <= n; dx++) if (dx * dx + dz * dz <= r * r + 0.3 - hash3(bx + dx, by, bz + dz, s + 29) * 0.9) leaf(bx + dx, by, bz + dz);
    };
    // a straight run of logs between two points, lying along its main direction
    const branch = (ax, ay, az, bx, by, bz) => {
      const n = Math.max(Math.abs(bx - ax), Math.abs(by - ay), Math.abs(bz - az));
      const axis = Math.abs(by - ay) >= Math.max(Math.abs(bx - ax), Math.abs(bz - az)) ? 0 : Math.abs(bx - ax) >= Math.abs(bz - az) ? 1 : 2;
      for (let i = 1; i <= n; i++) log(Math.round(ax + ((bx - ax) * i) / n), Math.round(ay + ((by - ay) * i) / n), Math.round(az + ((bz - az) * i) / n), axis);
    };
    if (kind !== 'fallen') set(x, h, z, B.DIRT, false);
    if (kind === 'oak') {
      const th = 4 + Math.floor(R() * 3), top = h + th;
      for (let y = h + 1; y <= top; y++) log(x, y, z);
      blob(x, top + 0.4, z, 2.2 + R() * 0.6, 1.7 + R() * 0.5);
      const nb = R() < 0.65 ? 1 + (R() < 0.4 ? 1 : 0) : 0;
      for (let i = 0; i < nb; i++) {
        const a = R() * Math.PI * 2, y0 = h + 2 + Math.floor(R() * Math.max(1, th - 3)), len = 2 + Math.floor(R() * 2);
        const ex = x + Math.round(Math.cos(a) * len), ez = z + Math.round(Math.sin(a) * len), ey = y0 + 1 + Math.floor(R() * 2);
        branch(x, y0, z, ex, ey, ez); blob(ex, ey + 0.5, ez, 1.7, 1.2);
      }
    } else if (kind === 'bigoak') {
      const th = 7 + Math.floor(R() * 3), top = h + th;
      for (let y = h + 1; y <= top; y++) log(x, y, z);
      blob(x, top + 0.5, z, 2.6, 2);
      const nb = 3 + Math.floor(R() * 2), a0 = R() * Math.PI * 2;
      for (let i = 0; i < nb; i++) {
        const a = a0 + (i / nb) * Math.PI * 2 + (R() - 0.5) * 0.8, y0 = h + 3 + Math.floor(R() * (th - 4)), len = 3 + Math.floor(R() * 2);
        const ex = x + Math.round(Math.cos(a) * len), ez = z + Math.round(Math.sin(a) * len), ey = Math.min(top, y0 + 2 + Math.floor(R() * 2));
        branch(x, y0, z, ex, ey, ez); blob(ex, ey + 0.6, ez, 2 + R() * 0.5, 1.5);
      }
      for (const [dx, dz, ax] of [[1, 0, 1], [-1, 0, 1], [0, 1, 2], [0, -1, 2]]) if (R() < 0.5) logs.push([x + dx, h + 1, z + dz, ax, true]); // root flares
    } else if (kind === 'birch') {
      const th = 6 + Math.floor(R() * 3), top = h + th;
      for (let y = h + 1; y <= top; y++) log(x, y, z);
      blob(x, top - 0.5, z, 1.7 + R() * 0.4, 2.5 + R() * 0.7);
      leaf(x, top + 1, z); leaf(x, top + 2, z);
    } else if (kind === 'pine' || kind === 'tallpine') {
      const tall = kind === 'tallpine', th = (tall ? 10 : 7) + Math.floor(R() * (tall ? 4 : 5)), top = h + th;
      for (let y = h + 1; y <= top; y++) log(x, y, z);
      const base = h + 2 + Math.floor(th * (tall ? 0.45 : 0.22)), maxR = (tall ? 1.9 : 2.4) + R() * 0.7;
      for (let y = top + 1; y >= base; y--) {
        const d = top + 1 - y;
        let r = Math.min(maxR, 0.6 + d * 0.42);
        if (d % 2 === 1 && d > 1) r *= 0.62; // alternating wide and narrow layers
        disc(x, y, z, r);
      }
      leaf(x, top + 2, z);
    } else if (kind === 'bush' || kind === 'pinebush') {
      log(x, h + 1, z);
      blob(x, h + 1.3, z, 1.5 + R() * 0.4, 1.1);
    } else if (kind === 'fallen') {
      const len = 3 + Math.floor(R() * 3), along = R() < 0.5;
      const id = hash3(x, 9, z, s + 31) < 0.3 ? B.BIRCH_LOG : B.LOG;
      for (let i = 0; i < len; i++) set(along ? x + i : x, h + 1, along ? z : z + i, id, true, along ? 1 : 2);
      return;
    }
    // keep only leaves that reach wood within 4 steps through other leaves, as leaf decay requires
    const keep = new Set(), logKeys = new Set(logs.map((L) => L[0] + ',' + L[1] + ',' + L[2]));
    let front = logs.map((L) => [L[0], L[1], L[2]]);
    for (let d = 0; d < 4 && front.length; d++) {
      const next = [];
      for (const [fx, fy, fz] of front) for (const [dx, dy, dz] of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) {
        const k = fx + dx + ',' + (fy + dy) + ',' + (fz + dz);
        if (keep.has(k) || logKeys.has(k) || !leaves.has(k)) continue;
        keep.add(k); next.push(leaves.get(k));
      }
      front = next;
    }
    for (const k of keep) { const [lx, ly, lz] = leaves.get(k); set(lx, ly, lz, leafId, true); }
    for (const [lx, ly, lz, axis, onlyAir] of logs) set(lx, ly, lz, logId, !!onlyAir, axis);
  }
  findSpawn() {
    for (let r = 0; r < 900; r += 6) {
      const steps = Math.max(1, Math.floor((2 * Math.PI * r) / 6));
      for (let i = 0; i < steps; i++) {
        const a = (i / steps) * Math.PI * 2;
        const x = Math.round(Math.cos(a) * r), z = Math.round(Math.sin(a) * r);
        const c = this.column(x, z);
        if (c.h > SEA + 1 && c.h < 44 && [BIOME.PLAINS, BIOME.FOREST, BIOME.BIRCH, BIOME.TAIGA].includes(c.biome)) return { x: x + 0.5, z: z + 0.5, h: c.h };
      }
    }
    return { x: 0.5, z: 0.5, h: SEA + 1 };
  }
}
const genCache = {};
// gen 1 = worlds made before 4.1, gen 2 = current
const worldGenFor = (seed, gen = GEN_LATEST, dim = 'over') => {
  const k = seed + ':' + gen + ':' + dim;
  return genCache[k] || (genCache[k] = dim === 'ember' ? new EmberGen(seed) : dim === 'sky' ? new SkyGen(seed) : gen === 1 ? new WorldGenV1(seed) : new WorldGen2(seed));
};

Object.assign(globalThis, { BIOME, BIOME_NAMES, WorldGenV1, WorldGen2, WorldGen: WorldGen2, GEN_LATEST, worldGenFor });
}, true);
