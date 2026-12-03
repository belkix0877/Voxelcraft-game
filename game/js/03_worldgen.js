VC.module('worldgen', function () {
// ───────────────────────── terrain generation ─────────────────────────
const BIOME = { OCEAN: 0, BEACH: 1, PLAINS: 2, FOREST: 3, DESERT: 4, SNOWY: 5, MOUNTAINS: 6, BIRCH: 7, TAIGA: 8, RIVER: 9 };
const BIOME_NAMES = ['Ocean', 'Beach', 'Plains', 'Forest', 'Desert', 'Snowy Tundra', 'Mountains', 'Birch Forest', 'Taiga', 'River'];
// [tree density, tall grass, flowers]
const BIOME_FLORA = [
  [0, 0, 0], [0, 0, 0], [0.004, 0.16, 0.025], [0.034, 0.08, 0.008], [0, 0, 0], [0.008, 0.02, 0],
  [0.006, 0.04, 0.004], [0.03, 0.1, 0.012], [0.028, 0.06, 0.002], [0, 0.02, 0],
];
const MAX_TREE = 0.034;
// biome tint colours (multipliers on a neutral green texture)
const TINT_GRASS = { hot: [1.08, 1.0, 0.62], lush: [0.72, 1.02, 0.6], cold: [0.72, 0.9, 0.82], base: [0.84, 1.0, 0.66] };

class WorldGen {
  constructor(seed) {
    this.seed = seed | 0;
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
  // set(x, y, z, id, onlyIntoAir)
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
const genCache = {};
const worldGenFor = (seed) => genCache[seed] || (genCache[seed] = new WorldGen(seed));

Object.assign(globalThis, { BIOME, BIOME_NAMES, WorldGen, worldGenFor });
}, true);
