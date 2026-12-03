VC.module('structures', function () {
// ───────────────────────── villages, ruins, temples, dungeons ─────────────────────────
// Everything here is decided from the seed and position alone, so every chunk (and every worker)
// builds its share of a structure identically; blocks outside the chunk are simply skipped.
const VILLAGE_REGION = 240, STRUCT_CELL = 80;
const PROFESSIONS = ['farmer', 'smith', 'builder', 'shepherd', 'butcher'];
const PROF_NAMES = { farmer: 'Farmer', smith: 'Smith', builder: 'Builder', shepherd: 'Shepherd', butcher: 'Butcher' };
// chest loot tables (stored in a chest's meta bits 2-5 until it is first opened)
const LOOT = {
  1: { name: 'house', rolls: [3, 6], items: [[I.BREAD, 1, 3, 4], [I.APPLE, 1, 3, 4], [I.WHEAT, 2, 6, 3], [I.SEEDS, 2, 5, 3], [B.TORCH, 2, 6, 3], [I.STICK, 2, 8, 2], [I.AMBER, 1, 2, 1], [B.OAK_SAPLING, 1, 2, 2]] },
  2: { name: 'smith', rolls: [3, 6], items: [[I.IRON, 1, 4, 5], [I.COAL, 2, 8, 4], [I.BREAD, 1, 3, 2], [toolId('pickaxe', 3), 1, 1, 1], [toolId('sword', 3), 1, 1, 1], [armorId(1, 0), 1, 1, 1], [I.GOLD, 1, 3, 2], [I.AMBER, 1, 3, 2], [I.DIAMOND, 1, 1, 0.4]] },
  3: { name: 'ruin', rolls: [2, 5], items: [[I.COAL, 1, 5, 4], [I.IRON, 1, 3, 3], [I.GOLD, 1, 2, 2], [I.STRING, 1, 4, 2], [I.FLESH, 1, 4, 3], [toolId('pickaxe', 2), 1, 1, 1], [I.AMBER, 1, 3, 2], [I.BUCKET, 1, 1, 1]] },
  4: { name: 'temple', rolls: [4, 7], items: [[I.GOLD, 2, 6, 4], [I.DIAMOND, 1, 3, 2], [I.IRON, 2, 5, 3], [I.AMBER, 2, 6, 3], [I.FLESH, 2, 6, 3], [B.GOLD_BLOCK, 1, 1, 0.5], [armorId(2, 0), 1, 1, 0.4], [toolId('sword', 4), 1, 1, 0.4]] },
  5: { name: 'dungeon', rolls: [3, 7], items: [[I.IRON, 1, 5, 4], [I.GOLD, 1, 4, 3], [I.DIAMOND, 1, 2, 1.2], [I.STRING, 2, 6, 3], [I.FLESH, 2, 6, 3], [I.BUCKET, 1, 1, 1], [I.AMBER, 2, 5, 2], [armorId(1, 1), 1, 1, 0.6], [I.BREAD, 1, 3, 2]] },
};
function rollLoot(table, x, y, z, seed) {
  const T = LOOT[table]; if (!T) return [];
  const R = mulberry32((hash3(x, y, z, seed + 909) * 4294967296) | 0), out = [];
  const total = T.items.reduce((a, it) => a + it[3], 0), n = T.rolls[0] + Math.floor(R() * (T.rolls[1] - T.rolls[0] + 1));
  for (let i = 0; i < n; i++) {
    let r = R() * total;
    for (const [id, lo, hi, wgt] of T.items) { if ((r -= wgt) <= 0) { out.push([id, lo + Math.floor(R() * (hi - lo + 1))]); break; } }
  }
  return out;
}
// village styles by biome: wall, corner post, floor, roof, roof edge slab, foundation
const STYLES = {
  oak: { wall: B.PLANKS, post: B.LOG, floor: B.PLANKS, roof: B.PLANKS, slab: B.PLANK_SLAB, base: B.COBBLE, glass: B.GLASS },
  pine: { wall: B.PINE_PLANKS, post: B.PINE_LOG, floor: B.PINE_PLANKS, roof: B.PINE_PLANKS, slab: B.PLANK_SLAB, base: B.COBBLE, glass: B.GLASS },
  sand: { wall: B.SANDSTONE, post: B.SANDSTONE, floor: B.SANDSTONE, roof: B.SANDSTONE, slab: B.SANDSTONE_SLAB, base: B.SANDSTONE, glass: B.GLASS, flat: true },
};
// building footprints (width along local x, depth along local z; the door is on the front, local z = 0)
const PIECES = { well: [5, 5], house: [5, 5], bighouse: [7, 6], smithy: [7, 6], farm: [9, 7], lamp: [1, 1] };

// local -> world for a footprint of w x d at (x0, z0) turned r quarter turns (r=0 faces north, -z)
function rotXZ(p, lx, lz) {
  const [w, d] = PIECES[p.type];
  switch (p.r) {
    case 1: return [p.x + (d - 1 - lz), p.z + lx];
    case 2: return [p.x + (w - 1 - lx), p.z + (d - 1 - lz)];
    case 3: return [p.x + lz, p.z + (w - 1 - lx)];
    default: return [p.x + lx, p.z + lz];
  }
}
const footSize = (p) => { const [w, d] = PIECES[p.type]; return p.r % 2 ? [d, w] : [w, d]; };
// facing meta for things that face the front of a piece (FACING order: 0 south, 1 west, 2 north, 3 east)
const FRONT_FACING = [2, 3, 0, 1];

// ── village layout for one region (cached) ──
function villageAt(gen, rx, rz) {
  const cache = gen._villages || (gen._villages = new Map()), key = rx + ',' + rz;
  if (cache.has(key)) return cache.get(key);
  let v = null;
  const s = gen.seed;
  if (hash3(rx, 31, rz, s + 501) < 0.7) {
    const cx = rx * VILLAGE_REGION + 64 + Math.floor(hash3(rx, 32, rz, s + 502) * (VILLAGE_REGION - 128));
    const cz = rz * VILLAGE_REGION + 64 + Math.floor(hash3(rx, 33, rz, s + 503) * (VILLAGE_REGION - 128));
    const c0 = gen.column(cx, cz);
    const ok = [BIOME.PLAINS, BIOME.FOREST, BIOME.BIRCH, BIOME.TAIGA, BIOME.DESERT, BIOME.SNOWY].includes(c0.biome) && c0.h > SEA && c0.h < SEA + 18 && c0.mtn < 0.2;
    if (ok) {
      let lo = c0.h, hi = c0.h;
      for (const [dx, dz] of [[10, 0], [-10, 0], [0, 10], [0, -10], [8, 8], [-8, -8]]) { const h = gen.column(cx + dx, cz + dz).h; lo = Math.min(lo, h); hi = Math.max(hi, h); }
      if (hi - lo <= 5) v = layoutVillage(gen, cx, cz, c0);
    }
  }
  cache.set(key, v);
  return v;
}
function layoutVillage(gen, cx, cz, c0) {
  const s = gen.seed, R = mulberry32((hash3(cx, 34, cz, s + 504) * 4294967296) | 0);
  const style = c0.biome === BIOME.DESERT ? 'sand' : c0.biome === BIOME.TAIGA || c0.biome === BIOME.SNOWY ? 'pine' : 'oak';
  const hcache = new Map();
  const H = (x, z) => { const k = x + ',' + z; let h = hcache.get(k); if (h === undefined) { h = gen.column(x, z).h; hcache.set(k, h); } return h; };
  const v = { x: cx, z: cz, h: H(cx, cz), style, pieces: [], paths: [], id: cx + ':' + cz, H };
  const taken = [];
  const free = (x0, z0, w, d) => taken.every(([a, b, c, e]) => x0 + w + 2 <= a || a + c + 2 <= x0 || z0 + d + 2 <= b || b + e + 2 <= z0);
  const well = { type: 'well', x: cx - 2, z: cz - 2, r: 0, y: v.h };
  v.pieces.push(well); taken.push([cx - 4, cz - 4, 9, 9]);
  const want = ['smithy', 'bighouse', 'farm', 'farm', 'house', 'house', 'house', 'house', 'house', 'farm', 'house', 'house'];
  let n = 0;
  for (let attempt = 0; attempt < 70 && n < want.length; attempt++) {
    const type = want[n], a = R() * Math.PI * 2, dist = 11 + R() * 26;
    const px = Math.round(cx + Math.cos(a) * dist), pz = Math.round(cz + Math.sin(a) * dist);
    // the front (door) faces the well
    const dx = cx - px, dz = cz - pz, r = Math.abs(dx) > Math.abs(dz) ? (dx > 0 ? 1 : 3) : (dz > 0 ? 2 : 0);
    const p = { type, x: px, z: pz, r };
    const [fw, fd] = footSize(p);
    if (!free(px, pz, fw, fd)) continue;
    let lo = 999, hi = -999, wet = false;
    for (let z = pz; z < pz + fd; z++) for (let x = px; x < px + fw; x++) { const h = H(x, z); lo = Math.min(lo, h); hi = Math.max(hi, h); if (h <= SEA) wet = true; }
    if (wet || hi - lo > 3 || Math.abs(H(px + (fw >> 1), pz + (fd >> 1)) - v.h) > 7) continue;
    p.y = type === 'farm' ? Math.round((lo + hi) / 2) : hi;
    p.i = v.pieces.length;
    v.pieces.push(p); taken.push([px, pz, fw, fd]); n++;
    // a path from the door to the plaza
    const door = type === 'farm' ? rotXZ(p, 4, -1) : rotXZ(p, PIECES[type][0] >> 1, -1);
    v.paths.push([door[0], door[1], cx, cz]);
  }
  if (n < 3) return null;
  // lamp posts beside the paths
  for (const [ax, az, bx, bz] of v.paths) {
    const len = Math.abs(bx - ax) + Math.abs(bz - az);
    if (len < 9) continue;
    const t = 0.5, lx = Math.round(ax + (bx - ax) * t) + 1, lz = Math.round(az + (bz - az) * t) + 1;
    if (free(lx, lz, 1, 1) && H(lx, lz) > SEA) { v.pieces.push({ type: 'lamp', x: lx, z: lz, r: 0, y: H(lx, lz) }); taken.push([lx, lz, 1, 1]); }
  }
  v.radius = 44;
  return v;
}
// villages whose area reaches the box [x0, x1) x [z0, z1)
function villagesNear(gen, x0, z0, x1, z1) {
  const out = [];
  for (let rz = Math.floor((z0 - 60) / VILLAGE_REGION); rz <= Math.floor((z1 + 60) / VILLAGE_REGION); rz++)
    for (let rx = Math.floor((x0 - 60) / VILLAGE_REGION); rx <= Math.floor((x1 + 60) / VILLAGE_REGION); rx++) {
      const v = villageAt(gen, rx, rz);
      if (v && v.x + 60 > x0 && v.x - 60 < x1 && v.z + 60 > z0 && v.z - 60 < z1) out.push(v);
    }
  return out;
}
// residents of a village: one per house, with a profession from their building
function villageResidents(v) {
  const out = [];
  for (const p of v.pieces) {
    if (!['house', 'bighouse', 'smithy'].includes(p.type)) continue;
    const prof = p.type === 'smithy' ? 'smith' : p.type === 'bighouse' ? 'builder' : ['farmer', 'shepherd', 'butcher', 'farmer'][Math.floor(hash3(p.x, 35, p.z, 505) * 4)];
    const [dx, dz] = rotXZ(p, PIECES[p.type][0] >> 1, -2);
    out.push({ prof, x: dx + 0.5, z: dz + 0.5, y: p.y + 1, vi: p.i });
  }
  return out;
}

// ── building it into a chunk ──
function buildStructures(gen, cx, cz, b, meta) {
  const x0 = cx * CS, z0 = cz * CS, PL = CS * CS;
  const inside = (x, y, z) => x >= x0 && x < x0 + CS && z >= z0 && z < z0 + CS && y >= 0 && y < CH;
  const set = (x, y, z, id, m = 0) => { if (!inside(x, y, z)) return; const i = (x - x0) + (z - z0) * CS + y * PL; b[i] = id; meta[i] = m; };
  const get = (x, y, z) => (inside(x, y, z) ? b[(x - x0) + (z - z0) * CS + y * PL] : -1);
  for (const v of villagesNear(gen, x0, z0, x0 + CS, z0 + CS)) buildVillage(gen, v, set, get, x0, z0);
  // one scattered structure per cell at most
  for (let gz = Math.floor((z0 - 24) / STRUCT_CELL); gz <= Math.floor((z0 + CS + 24) / STRUCT_CELL); gz++)
    for (let gx = Math.floor((x0 - 24) / STRUCT_CELL); gx <= Math.floor((x0 + CS + 24) / STRUCT_CELL); gx++) {
      const st = structureAt(gen, gx, gz);
      if (st && st.x + 24 > x0 && st.x - 24 < x0 + CS && st.z + 24 > z0 && st.z - 24 < z0 + CS) buildScattered(gen, st, set, get);
    }
}
function buildVillage(gen, v, set, get, x0, z0) {
  const S = STYLES[v.style], H = v.H, s = gen.seed;
  const near = (x, z, m) => x >= x0 - m && x < x0 + CS + m && z >= z0 - m && z < z0 + CS + m;
  // paths first, so buildings sit on top of them
  for (const [ax, az, bx, bz] of v.paths) {
    const step = (x, z) => {
      if (!near(x, z, 0)) return;
      for (let w = 0; w < 2; w++) {
        const px = x + (Math.abs(bx - ax) >= Math.abs(bz - az) ? 0 : w), pz = z + (Math.abs(bx - ax) >= Math.abs(bz - az) ? w : 0), h = H(px, pz);
        if (h <= SEA) continue;
        const top = get(px, h, pz);
        if (top === B.GRASS || top === B.DIRT || top === B.SNOW_GRASS || top === B.SAND || top === B.GRAVEL) set(px, h, pz, v.style === 'sand' ? B.SANDSTONE : B.PATH);
        const above = get(px, h + 1, pz);
        if (above > 0 && BLOCKS[above].model === 'cross') set(px, h + 1, pz, 0);
      }
    };
    const sx = Math.sign(bx - ax), sz = Math.sign(bz - az);
    let x = ax, z = az;
    while (x !== bx) { step(x, z); x += sx; }
    while (z !== bz) { step(x, z); z += sz; }
  }
  for (const p of v.pieces) {
    const [fw, fd] = footSize(p);
    if (!near(p.x, p.z, Math.max(fw, fd) + 2)) continue;
    const L = (lx, ly, lz, id, m) => { const [x, z] = rotXZ(p, lx, lz); set(x, p.y + ly, z, id, m); };
    const [w, d] = PIECES[p.type];
    // level the site: foundation down to the ground, air above
    const fill = p.type === 'farm' ? B.DIRT : S.base;
    for (let lz = -1; lz <= d; lz++) for (let lx = -1; lx <= w; lx++) {
      const edge = lx < 0 || lz < 0 || lx >= w || lz >= d;
      if (edge && p.type === 'lamp') continue;
      const [x, z] = rotXZ(p, lx, lz), g = H(x, z);
      if (!edge) for (let y = Math.min(g, p.y - 1); y < p.y; y++) set(x, y, z, fill);
      for (let y = p.y + 1; y <= p.y + (p.type === 'farm' || p.type === 'lamp' ? 2 : 7); y++) if (!edge || y > p.y + 2 || get(x, y, z) > 0 && BLOCKS[get(x, y, z)].model !== 'cross') set(x, y, z, 0);
      if (edge && g < p.y && p.type !== 'lamp') { // soften the step with the local ground block
        const t0 = get(x, g, z), topId = t0 === B.SNOW_GRASS || t0 === B.SAND ? t0 : v.style === 'sand' ? B.SAND : B.GRASS;
        for (let y = g + 1; y <= p.y; y++) set(x, y, z, y === p.y ? topId : B.DIRT);
      }
    }
    const face = FRONT_FACING[p.r];
    if (p.type === 'well') {
      // a plaza ring, a knee-high stone rim round a deep shaft of water, four posts and a little roof
      for (let lz = 0; lz < 5; lz++) for (let lx = 0; lx < 5; lx++) {
        const ring = lx === 0 || lz === 0 || lx === 4 || lz === 4, centre = lx === 2 && lz === 2;
        if (ring) { L(lx, 0, lz, v.style === 'sand' ? B.SANDSTONE : B.PATH); continue; }
        if (centre) { for (let k = 0; k >= -3; k--) L(lx, k, lz, B.WATER); L(lx, -4, lz, S.base); continue; }
        L(lx, 0, lz, S.base); L(lx, 1, lz, S.base);
      }
      // posts on the plaza corners hold up an open roof, so the well stays in view
      for (const [lx, lz] of [[0, 0], [4, 0], [0, 4], [4, 4]]) for (let k = 1; k <= 3; k++) L(lx, k, lz, S.post);
      for (let lz = 0; lz <= 4; lz++) for (let lx = 0; lx <= 4; lx++) if (lx === 0 || lz === 0 || lx === 4 || lz === 4 || (lx === 2 && lz === 2)) L(lx, 4, lz, S.slab);
      L(2, 5, 2, B.LANTERN);
    } else if (p.type === 'lamp') {
      L(0, 1, 0, S.post); L(0, 2, 0, S.post); L(0, 3, 0, B.LANTERN);
    } else if (p.type === 'farm') {
      for (let lz = 0; lz < 7; lz++) for (let lx = 0; lx < 9; lx++) {
        const border = lx === 0 || lz === 0 || lx === 8 || lz === 6;
        if (border) { L(lx, 0, lz, S.post === B.SANDSTONE ? B.SANDSTONE : S.post); continue; }
        if (lz === 3) { L(lx, 0, lz, B.WATER); L(lx, -1, lz, S.base); continue; }
        L(lx, 0, lz, B.FARMLAND); L(lx, -1, lz, B.DIRT);
        L(lx, 1, lz, B.WHEAT, Math.floor(hash3(p.x + lx, 36, p.z + lz, s + 506) * 8));
      }
      L(4, 0, 0, B.PATH);
    } else {
      // houses and the smithy: a framed box with windows, a door, a stepped roof and furniture
      const big = p.type !== 'house', smithy = p.type === 'smithy';
      const wall = smithy ? S.base : S.wall, top = 3;
      for (let lz = 0; lz < d; lz++) for (let lx = 0; lx < w; lx++) {
        const edgeX = lx === 0 || lx === w - 1, edgeZ = lz === 0 || lz === d - 1;
        L(lx, 0, lz, edgeX || edgeZ ? S.base : S.floor);
        for (let y = 1; y <= top; y++) {
          if (!(edgeX || edgeZ)) { L(lx, y, lz, 0); continue; }
          const corner = edgeX && edgeZ;
          let id = corner ? S.post : wall;
          const winX = edgeX && !edgeZ && y === 2 && (big ? (lz === 2 || lz === d - 3) : lz === (d >> 1));
          const winZ = edgeZ && !edgeX && y === 2 && lz === d - 1 && (big ? (lx === 2 || lx === w - 3) : lx === (w >> 1));
          const winF = lz === 0 && !edgeX && y === 2 && big && (lx === 1 || lx === w - 2);
          if (winX || winZ || winF) id = S.glass;
          L(lx, y, lz, id);
        }
      }
      const dx = w >> 1;
      L(dx, 1, 0, B.DOOR, p.r); L(dx, 2, 0, B.DOOR, p.r | DOOR_TOP);
      L(dx, 0, -1, v.style === 'sand' ? B.SANDSTONE : B.PATH);
      // roof
      if (S.flat) {
        for (let lz = -1; lz <= d; lz++) for (let lx = -1; lx <= w; lx++) L(lx, top + 1, lz, lx < 0 || lz < 0 || lx >= w || lz >= d ? S.slab : S.roof);
      } else {
        for (let k = 0; k * 2 <= Math.min(w, d) + 1; k++) {
          const ax = -1 + k, bx = w - k, az = -1 + k, bz = d - k;
          if (ax > bx || az > bz) break;
          for (let lz = az; lz <= bz; lz++) for (let lx = ax; lx <= bx; lx++) {
            const ringCell = lx === ax || lx === bx || lz === az || lz === bz;
            if (ringCell) L(lx, top + 1 + k, lz, S.slab);
            else if (lx === ax + 1 || lx === bx - 1 || lz === az + 1 || lz === bz - 1) L(lx, top + 1 + k, lz, S.roof);
          }
        }
      }
      // furniture
      const lightId = B.LANTERN;
      L(1, 1, d - 2, B.BEDROLL, (face + 2) % 4);
      if (smithy) {
        L(w - 2, 1, d - 2, B.FURNACE, face); L(w - 3, 1, d - 2, B.FURNACE, face);
        L(1, 1, 1, B.CHEST, face | (2 << 2)); L(w - 2, 1, 1, B.IRON_BLOCK);
        L(w - 2, 2, 1, lightId);
      } else if (big) {
        L(w - 2, 1, d - 2, B.BOOKSHELF); L(w - 3, 1, d - 2, B.BOOKSHELF); L(w - 2, 2, d - 2, B.BOOKSHELF);
        L(w - 2, 1, 1, B.TABLE, face); L(1, 1, 1, B.CHEST, face | (1 << 2));
        L(w - 3, 1, 1, lightId);
      } else {
        L(w - 2, 1, d - 2, hash3(p.x, 37, p.z, s + 507) < 0.5 ? B.CHEST : B.TABLE, face | (1 << 2));
        L(w - 2, 1, 1, lightId);
      }
    }
  }
}

// ── scattered structures ──
function structureAt(gen, gx, gz) {
  const cache = gen._structs || (gen._structs = new Map()), key = gx + ',' + gz;
  if (cache.has(key)) return cache.get(key);
  const s = gen.seed;
  let st = null;
  const r = hash3(gx, 41, gz, s + 601);
  if (r < 0.32) {
    const x = gx * STRUCT_CELL + 20 + Math.floor(hash3(gx, 42, gz, s + 602) * (STRUCT_CELL - 40));
    const z = gz * STRUCT_CELL + 20 + Math.floor(hash3(gx, 43, gz, s + 603) * (STRUCT_CELL - 40));
    const c = gen.column(x, z);
    // keep clear of villages
    const vs = villagesNear(gen, x - 40, z - 40, x + 40, z + 40);
    if (!vs.some((v) => Math.hypot(v.x - x, v.z - z) < 70)) {
      if (c.biome === BIOME.DESERT && c.h > SEA) st = { type: r < 0.12 ? 'temple' : 'dwell', x, z, y: c.h };
      else if (c.h > SEA && c.h < CH - 16 && [BIOME.PLAINS, BIOME.FOREST, BIOME.BIRCH, BIOME.TAIGA, BIOME.SNOWY].includes(c.biome)) st = { type: r < 0.14 ? 'tower' : 'ruin', x, z, y: c.h };
      else if (c.biome === BIOME.MOUNTAINS && c.h < CH - 16) st = { type: 'tower', x, z, y: c.h };
      if (r > 0.24 && r < 0.32 && c.h > 20) st = { type: 'dungeon', x, z, y: 9 + Math.floor(hash3(gx, 44, gz, s + 604) * Math.min(14, c.h - 14)) };
    }
  }
  cache.set(key, st);
  return st;
}
function buildScattered(gen, st, set, get) {
  const s = gen.seed, { x, z, y } = st, h = (dx, dz) => gen.column(x + dx, z + dz).h;
  const rnd = (a, b, k) => hash3(x + a, b, z + k, s + 611);
  if (st.type === 'ruin') {
    // broken walls of an old cottage, overgrown with moss, a chest under the rubble
    for (let dz = -3; dz <= 3; dz++) for (let dx = -3; dx <= 3; dx++) {
      const wall = Math.abs(dx) === 3 || Math.abs(dz) === 3, g = h(dx, dz);
      if (!wall) { if (rnd(dx, 1, dz) < 0.5) set(x + dx, g, z + dz, rnd(dx, 2, dz) < 0.5 ? B.MOSSY_COBBLE : B.COBBLE); continue; }
      const tall = Math.floor(rnd(dx, 3, dz) * 4);
      for (let k = 0; k <= tall; k++) set(x + dx, g + k, z + dz, rnd(dx, 4 + k, dz) < 0.45 ? B.MOSSY_COBBLE : B.COBBLE);
    }
    set(x, h(0, 0), z, B.CHEST, 3 << 2);
  } else if (st.type === 'dwell') {
    for (let dz = -2; dz <= 2; dz++) for (let dx = -2; dx <= 2; dx++) {
      const ring = Math.abs(dx) === 2 || Math.abs(dz) === 2, inner = Math.abs(dx) <= 1 && Math.abs(dz) <= 1;
      set(x + dx, y, z + dz, inner && (dx === 0 || dz === 0) ? B.WATER : B.SANDSTONE);
      if (inner && (dx === 0 || dz === 0)) { set(x + dx, y - 1, z + dz, B.WATER); set(x + dx, y - 2, z + dz, B.SANDSTONE); }
      for (let k = 1; k <= 3; k++) set(x + dx, y + k, z + dz, 0);
      if (ring && Math.abs(dx) === 2 && Math.abs(dz) === 2) { set(x + dx, y + 1, z + dz, B.SANDSTONE); set(x + dx, y + 2, z + dz, B.SANDSTONE); }
      if (!inner || Math.abs(dx) + Math.abs(dz) === 2) set(x + dx, y + 1, z + dz, ring && Math.abs(dx) === 2 && Math.abs(dz) === 2 ? B.SANDSTONE : 0);
      set(x + dx, y + 3, z + dz, B.SANDSTONE_SLAB);
    }
  } else if (st.type === 'temple') {
    // a stepped sandstone pyramid with a treasure room in its heart
    const base = y;
    for (let k = 0; k < 7; k++) {
      const r = 7 - k;
      for (let dz = -r; dz <= r; dz++) for (let dx = -r; dx <= r; dx++) {
        const shell = Math.abs(dx) === r || Math.abs(dz) === r || k === 6;
        const g = h(dx, dz);
        if (k === 0) for (let yy = g; yy < base; yy++) set(x + dx, yy, z + dz, B.SANDSTONE);
        set(x + dx, base + k, z + dz, shell || k === 0 ? (k % 3 === 2 && shell ? B.STONEBRICK : B.SANDSTONE) : 0);
      }
    }
    for (let k = 1; k <= 2; k++) set(x, base + k, z - 7, 0); // entrance
    for (let dz = -6; dz < -1; dz++) { set(x, base + 1, z + dz, 0); set(x, base + 2, z + dz, 0); }
    set(x - 1, base + 1, z, B.CHEST, 4 << 2); set(x + 1, base + 1, z, B.CHEST, 4 << 2); set(x, base + 1, z + 1, B.GOLD_BLOCK);
    set(x, base + 3, z, B.LANTERN);
  } else if (st.type === 'tower') {
    // a ruined cobblestone watchtower with a ladder up to a lookout
    const g = Math.min(h(0, 0), h(2, 2), h(-2, -2), h(2, -2), h(-2, 2)), top = Math.min(CH - 3, g + 10);
    for (let yy = g - 1; yy <= top; yy++) for (let dz = -2; dz <= 2; dz++) for (let dx = -2; dx <= 2; dx++) {
      const wall = Math.abs(dx) === 2 || Math.abs(dz) === 2;
      if (wall) { if (yy < top - 1 || rnd(dx, yy, dz) < 0.6) set(x + dx, yy, z + dz, rnd(dx, yy + 50, dz) < 0.3 ? B.MOSSY_COBBLE : B.COBBLE); }
      else set(x + dx, yy, z + dz, yy === g - 1 || yy === top - 2 ? B.PLANKS : 0);
    }
    for (let yy = g; yy < top - 1; yy++) set(x, yy, z + 1, B.LADDER, 2);
    set(x, top - 2, z + 1, 0);
    set(x, g, z - 2, 0); set(x, g + 1, z - 2, 0); // doorway
    set(x - 1, top - 1, z - 1, B.CHEST, 3 << 2); set(x + 1, top - 1, z - 1, B.TORCH);
  } else if (st.type === 'dungeon') {
    // a mossy room hidden underground with two chests
    for (let dy = -1; dy <= 4; dy++) for (let dz = -4; dz <= 4; dz++) for (let dx = -4; dx <= 4; dx++) {
      const wall = Math.abs(dx) === 4 || Math.abs(dz) === 4 || dy === -1 || dy === 4;
      set(x + dx, y + dy, z + dz, wall ? (rnd(dx, dy + 20, dz) < 0.4 ? B.MOSSY_COBBLE : B.COBBLE) : 0);
    }
    set(x - 3, y, z, B.CHEST, 5 << 2); set(x + 3, y, z + 1, B.CHEST, 5 << 2);
    set(x, y + 3, z, B.LANTERN); set(x, y, z + 3, B.BONE_PILE || B.COBBLE_SLAB);
  }
}

// what each trade buys and sells: [cost id, cost count, result id, result count]
const TRADES = {
  farmer: [[I.WHEAT, 20, I.AMBER, 1], [I.SEEDS, 24, I.AMBER, 1], [I.AMBER, 1, I.BREAD, 6], [I.AMBER, 1, I.APPLE, 5], [I.AMBER, 2, B.HAY, 3], [I.AMBER, 1, B.OAK_SAPLING, 4], [I.APPLE, 10, I.AMBER, 1]],
  smith: [[I.COAL, 14, I.AMBER, 1], [I.IRON, 4, I.AMBER, 1], [I.AMBER, 3, toolId('pickaxe', 3), 1], [I.AMBER, 4, toolId('sword', 3), 1], [I.AMBER, 6, armorId(1, 1), 1], [I.AMBER, 2, I.BUCKET, 1], [I.DIAMOND, 1, I.AMBER, 4], [I.AMBER, 3, armorId(1, 0), 1], [I.AMBER, 10, toolId('pickaxe', 4), 1]],
  builder: [[B.COBBLE, 32, I.AMBER, 1], [I.CLAY_BALL, 10, I.AMBER, 1], [I.AMBER, 1, B.STONEBRICK, 16], [I.AMBER, 1, B.BRICKS, 12], [I.AMBER, 1, B.GLASS, 10], [I.AMBER, 2, B.LANTERN, 4], [I.AMBER, 1, B.BOOKSHELF, 2], [I.AMBER, 1, I.DOOR, 3]],
  shepherd: [[B.WOOL, 16, I.AMBER, 1], [I.STRING, 10, I.AMBER, 1], [I.AMBER, 1, I.SHEARS, 1], [I.AMBER, 1, B.WOOL_RED, 8], [I.AMBER, 1, B.WOOL_BLUE, 8], [I.AMBER, 1, B.WOOL_YELLOW, 8], [I.AMBER, 2, B.BEDROLL, 1]],
  butcher: [[I.PORK, 12, I.AMBER, 1], [I.BEEF, 12, I.AMBER, 1], [I.MUTTON, 12, I.AMBER, 1], [I.AMBER, 1, I.STEAK, 5], [I.AMBER, 1, I.COOKED_PORK, 5], [I.AMBER, 3, armorId(0, 1), 1], [I.LEATHER, 8, I.AMBER, 1]],
};
// a villager offers a fixed handful of their trade's deals, chosen by where they live
function villagerTrades(prof, villageId, vi) {
  const all = TRADES[prof] || TRADES.farmer, R = mulberry32(hashStr(villageId + ':' + vi + ':' + prof)), pool = all.slice(), out = [];
  const n = Math.min(pool.length, 4 + Math.floor(R() * 2));
  // always at least one way to earn amber
  const earn = pool.findIndex((t) => t[2] === I.AMBER);
  if (earn >= 0) out.push(pool.splice(earn, 1)[0]);
  while (out.length < n && pool.length) out.push(pool.splice(Math.floor(R() * pool.length), 1)[0]);
  return out;
}

Object.assign(globalThis, { TRADES, villagerTrades, VILLAGE_REGION, PROFESSIONS, PROF_NAMES, LOOT, rollLoot, villageAt, villagesNear, villageResidents, buildStructures, structureAt });
}, true);
