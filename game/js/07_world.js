VC.module('world', function () {
// tiny binary min-heap of [due, key] pairs for scheduled block updates
function heapPush(h, t, k) { h.push([t, k]); let i = h.length - 1; while (i) { const p = (i - 1) >> 1; if (h[p][0] <= h[i][0]) break; [h[p], h[i]] = [h[i], h[p]]; i = p; } }
function heapPop(h) {
  const top = h[0], last = h.pop();
  if (h.length) { h[0] = last; let i = 0; for (;;) { const l = i * 2 + 1, r = l + 1; let m = i; if (l < h.length && h[l][0] < h[m][0]) m = l; if (r < h.length && h[r][0] < h[m][0]) m = r; if (m === i) break; [h[m], h[i]] = [h[i], h[m]]; i = m; } }
  return top;
}
// ───────────────────────── world storage (main thread) ─────────────────────────
const bidx = (x, y, z) => x + z * CS + y * CS * CS;
const ckey = (cx, cz) => cx + ',' + cz;
const DIR4 = [[1, 0], [-1, 0], [0, 1], [0, -1]];
const DIR6 = [[1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1], [0, 1, 0], [0, -1, 0]];
// plants, crops and torches get washed away by liquids
const washable = (id) => { const m = BLOCKS[id].model; return m === 'cross' || m === 'crop' || m === 'torch'; };
// can a liquid (or a falling block) move into a cell holding this block?
const passable = (id) => id === 0 || (BLOCKS[id].replace && !isLiquid(id)) || washable(id);
const LEAF_PLAYER = 1; // leaves meta bit: placed by a player, never decays

class Chunk {
  constructor(cx, cz) {
    this.cx = cx; this.cz = cz;
    this.b = null; this.m = null; this.light = null;
    this.ready = false; this.dirty = true; this.urgent = false; this.meshing = false; this.version = 0;
    this.modified = false; this.meshes = null; this.emit = null; this.ticks = null;
  }
}

class World {
  constructor(seed, genVer = GEN_LATEST, dim = 'over') {
    this.seed = seed | 0;
    this.genVer = genVer; // terrain generator version: 1 for worlds made before 4.1
    this.dim = dim;       // 'over', 'ember' or 'sky'
    this.gen = worldGenFor(this.seed, genVer, dim);
    this.chunks = new Map();
    this.stored = new Map();   // key -> {b, m} rle strings (or a v1 string) for edited chunks
    this.furnaces = new Map(); // "x,y,z" -> furnace state
    this.chests = new Map();   // "x,y,z" -> {slots: []}
    // scheduled block updates: liquids flowing, sand falling, leaves decaying
    this.pending = new Map();  // "x,y,z" -> due time
    this.heap = [];            // [due, key] min-heap: the next due update is always on top, no scanning
    this.simCenter = null;     // { x, z, r }: updates further than r blocks wait until you come back
    this.simTime = 0;
    this.onFall = null; this.onDecay = null; this.onWash = null; this.onHarden = null;
  }
  getChunk(cx, cz) { return this.chunks.get(ckey(cx, cz)); }
  request(cx, cz, prio) {
    const k = ckey(cx, cz);
    let c = this.chunks.get(k);
    if (c) return c;
    c = new Chunk(cx, cz);
    this.chunks.set(k, c);
    const saved = this.stored.get(k);
    if (saved) {
      const s = typeof saved === 'string' ? { b: saved } : saved;
      c.b = rleDecode(s.b, VOL); c.m = s.m ? rleDecode(s.m, VOL) : new Uint8Array(VOL);
      c.modified = true; this.stored.delete(k); this.onReady(c);
    } else {
      Workers.run('gen', { seed: this.seed, gen: this.genVer, dim: this.dim, cx, cz }, prio, (r) => {
        if (this.chunks.get(k) !== c || !r) { if (!r && this.chunks.get(k) === c) this.chunks.delete(k); return; }
        c.b = r.b; c.m = r.m; this.onReady(c);
      });
    }
    return c;
  }
  onReady(c) {
    c.ready = true; c.dirty = true;
    for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) { const n = this.getChunk(c.cx + dx, c.cz + dz); if (n && n !== c) n.dirty = true; }
  }
  unload(c) {
    if (c.ready && c.modified) this.stored.set(ckey(c.cx, c.cz), { b: rleEncode(c.b), m: rleEncode(c.m) });
    this.chunks.delete(ckey(c.cx, c.cz));
  }
  neighboursReady(cx, cz) {
    for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) { const n = this.getChunk(cx + dx, cz + dz); if (!n || !n.ready) return false; }
    return true;
  }
  getBlock(x, y, z) {
    if (y < 0) return B.BEDROCK;
    if (y >= CH) return 0;
    const c = this.chunks.get(ckey(x >> 4, z >> 4));
    if (!c || !c.ready) return 0;
    return c.b[(x & 15) + (z & 15) * CS + y * CS * CS];
  }
  getMeta(x, y, z) {
    if (y < 0 || y >= CH) return 0;
    const c = this.chunks.get(ckey(x >> 4, z >> 4));
    return c && c.ready ? c.m[(x & 15) + (z & 15) * CS + y * CS * CS] : 0;
  }
  // {sky, blk} 0..15; unknown light counts as full daylight
  light(x, y, z) {
    if (y >= CH) return { sky: 15, blk: 0 };
    if (y < 0) return { sky: 0, blk: 0 };
    const c = this.chunks.get(ckey(x >> 4, z >> 4));
    if (!c || !c.light) return { sky: 15, blk: 0 };
    const v = c.light[(x & 15) + (z & 15) * CS + y * CS * CS];
    return { sky: v >> 4, blk: v & 15 };
  }
  isReady(x, z) { const c = this.chunks.get(ckey(x >> 4, z >> 4)); return !!(c && c.ready); }
  setBlock(x, y, z, id, meta = 0) {
    if (y < 0 || y >= CH) return false;
    const cx = x >> 4, cz = z >> 4;
    const c = this.chunks.get(ckey(cx, cz));
    if (!c || !c.ready) return false;
    const i = bidx(x & 15, y, z & 15), old = c.b[i];
    if (old === id && c.m[i] === meta) return true;
    c.b[i] = id; c.m[i] = meta;
    c.modified = true; c.dirty = true; c.urgent = true; c.version++;
    const lightChange = T_OPAQUE[old] !== T_OPAQUE[id] || T_EMIT[old] !== T_EMIT[id] || T_ATT[old] !== T_ATT[id];
    const lx = x & 15, lz = z & 15;
    for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) {
      if (!dx && !dz) continue;
      const border = (dx === -1 ? lx === 0 : dx === 1 ? lx === 15 : true) && (dz === -1 ? lz === 0 : dz === 1 ? lz === 15 : true);
      // light travels at most 15 blocks, so only neighbours within reach need relighting
      const reach = (dx === -1 ? lx + 1 : dx === 1 ? 16 - lx : 0) + (dz === -1 ? lz + 1 : dz === 1 ? 16 - lz : 0);
      if (!border && !(lightChange && reach <= 15)) continue;
      const n = this.getChunk(cx + dx, cz + dz);
      if (n && n.ready) { n.dirty = true; if (border) n.urgent = true; }
    }
    // wake up liquids and loose blocks around the change
    this.poke(x, y, z);
    for (const [dx, dy, dz] of DIR6) this.poke(x + dx, y + dy, z + dz);
    if (old !== id && LOGS.includes(old)) this.checkLeavesNear(x, y, z);
    return true;
  }
  // ── scheduled updates ──
  schedule(x, y, z, delay) {
    const k = x + ',' + y + ',' + z, due = this.simTime + delay, cur = this.pending.get(k);
    if (cur === undefined || due < cur) { this.pending.set(k, due); heapPush(this.heap, due, k); }
  }
  poke(x, y, z) {
    const id = this.getBlock(x, y, z);
    if (id === B.WATER || id === B.LAVA) this.schedule(x, y, z, FLUID_DELAY[id]);
    else if (BLOCKS[id].falls) this.schedule(x, y, z, 0.05);
  }
  // runs due updates, at most `budget` of them; returns how many ran
  tick(dt, budget = 256) {
    this.simTime += dt;
    if (!this.pending.size) return 0;
    const due = [];
    const H = this.heap, C = this.simCenter, later = [];
    while (H.length && H[0][0] <= this.simTime && due.length < budget) {
      const [t, k] = heapPop(H);
      if (this.pending.get(k) !== t) continue; // rescheduled or done: a stale heap entry
      const p = k.split(','), x = +p[0], z = +p[2];
      if (C && Math.max(Math.abs(x - C.x), Math.abs(z - C.z)) > C.r) { later.push(k); continue; } // outside simulation distance
      due.push(k);
    }
    for (const k of later) { const t = this.simTime + 1 + Math.random(); this.pending.set(k, t); heapPush(H, t, k); }
    for (const k of due) {
      this.pending.delete(k);
      const p = k.split(','), x = +p[0], y = +p[1], z = +p[2];
      if (this.isReady(x, z)) this.update(x, y, z);
    }
    return due.length;
  }
  update(x, y, z) {
    const id = this.getBlock(x, y, z);
    if (id === B.WATER || id === B.LAVA) this.flow(x, y, z, id);
    else if (BLOCKS[id].falls) this.fall(x, y, z, id);
    else if (LEAVES.includes(id) && !(this.getMeta(x, y, z) & LEAF_PLAYER)) this.decay(x, y, z, id);
  }
  // put a liquid into a cell, washing away whatever plant was there
  pour(x, y, z, id, meta) {
    const cur = this.getBlock(x, y, z);
    if (cur && !isLiquid(cur) && this.onWash) this.onWash(x, y, z, cur, this.getMeta(x, y, z));
    this.setBlock(x, y, z, id, meta);
  }
  flow(x, y, z, id) {
    const max = FLUID_MAX[id], m = this.getMeta(x, y, z), lava = id === B.LAVA;
    // lava touching water cools into rock: basalt from a source, cobblestone from a flow
    if (lava) for (const [dx, dy, dz] of DIR6) if (this.getBlock(x + dx, y + dy, z + dz) === B.WATER) {
      this.setBlock(x, y, z, m === 0 ? B.BASALT : B.COBBLE);
      if (this.onHarden) this.onHarden(x, y, z);
      return;
    }
    let state = m;
    if (m !== 0) {
      if (this.getBlock(x, y + 1, z) === id) state = FALLING;
      else {
        let best = 99, sources = 0;
        for (const [dx, dz] of DIR4) {
          if (this.getBlock(x + dx, y, z + dz) !== id) continue;
          const nm = this.getMeta(x + dx, y, z + dz);
          if (nm === 0) sources++;
          const e = nm & FALLING ? 0 : nm & 7;
          if (e < best) best = e;
        }
        const below = this.getBlock(x, y - 1, z);
        if (!lava && sources >= 2 && (T_SOLID[below] || (below === id && this.getMeta(x, y - 1, z) === 0))) state = 0; // two sources make a new one
        else state = best + 1 > max ? -1 : best + 1;
      }
      if (state !== m) { if (state < 0) this.setBlock(x, y, z, 0); else this.setBlock(x, y, z, id, state); return; }
    }
    const below = y > 0 ? this.getBlock(x, y - 1, z) : B.BEDROCK;
    if (passable(below)) { this.pour(x, y - 1, z, id, FALLING); return; }
    if (below === id) return; // pouring into a pool of the same liquid
    const lvl = state === 0 || state & FALLING ? 1 : (state & 7) + 1;
    if (lvl > max) return;
    for (const [dx, dz] of DIR4) {
      const nx = x + dx, nz = z + dz;
      if (this.isReady(nx, nz) && passable(this.getBlock(nx, y, nz))) this.pour(nx, y, nz, id, lvl);
    }
  }
  fall(x, y, z, id) {
    if (y <= 0 || !passable(this.getBlock(x, y - 1, z)) && !isLiquid(this.getBlock(x, y - 1, z))) return;
    const meta = this.getMeta(x, y, z);
    this.setBlock(x, y, z, 0);
    if (this.onFall) { this.onFall(x, y, z, id, meta); return; }
    let yy = y - 1; // no entity layer (tests): land straight away
    while (yy > 1) { const b = this.getBlock(x, yy - 1, z); if (!passable(b) && !isLiquid(b)) break; yy--; }
    this.setBlock(x, yy, z, id, meta);
  }
  // natural leaves more than 4 leaf-steps from any log fall away
  checkLeavesNear(x, y, z) {
    for (let dy = -4; dy <= 5; dy++) for (let dz = -4; dz <= 4; dz++) for (let dx = -4; dx <= 4; dx++) {
      const id = this.getBlock(x + dx, y + dy, z + dz);
      if (LEAVES.includes(id) && !(this.getMeta(x + dx, y + dy, z + dz) & LEAF_PLAYER)) this.schedule(x + dx, y + dy, z + dz, 0.8 + Math.random() * 6);
    }
  }
  leafSupported(x, y, z) {
    const seen = new Set([x + ',' + y + ',' + z]);
    let frontier = [[x, y, z]];
    for (let d = 0; d <= 4 && frontier.length; d++) {
      const next = [];
      for (const [cx, cy, cz] of frontier) for (const [dx, dy, dz] of DIR6) {
        const nx = cx + dx, ny = cy + dy, nz = cz + dz, k = nx + ',' + ny + ',' + nz;
        if (seen.has(k)) continue;
        seen.add(k);
        if (!this.isReady(nx, nz)) return true; // unknown terrain: leave it be
        const nb = this.getBlock(nx, ny, nz);
        if (LOGS.includes(nb)) return true;
        if (d < 4 && LEAVES.includes(nb)) next.push([nx, ny, nz]);
      }
      frontier = next;
    }
    return false;
  }
  decay(x, y, z, id) {
    if (this.leafSupported(x, y, z)) return;
    const meta = this.getMeta(x, y, z);
    this.setBlock(x, y, z, 0);
    if (this.onDecay) this.onDecay(x, y, z, id, meta);
  }
  // direction a liquid pushes things in, or null outside liquids
  flowAt(x, y, z) {
    const id = this.getBlock(x, y, z);
    if (!isLiquid(id)) return null;
    const m = this.getMeta(x, y, z);
    if (m & FALLING) return [0, -1, 0];
    if (m === 0) return null;
    const h0 = fluidHeight(id, m);
    let fx = 0, fz = 0;
    for (const [dx, dz] of DIR4) {
      const nb = this.getBlock(x + dx, y, z + dz);
      const hn = nb === id ? fluidHeight(id, this.getMeta(x + dx, y, z + dz)) : passable(nb) ? 0 : h0;
      fx += dx * (h0 - hn); fz += dz * (h0 - hn);
    }
    const l = Math.hypot(fx, fz);
    return l < 1e-4 ? null : [fx / l, 0, fz / l];
  }
  setMeta(x, y, z, meta) { return this.setBlock(x, y, z, this.getBlock(x, y, z), meta); }
  isSolid(x, y, z) { return T_SOLID[this.getBlock(x, y, z)] === 1; }
  // collision box of a solid block in world space, or null
  box(x, y, z) {
    if (y < 0) return [x, y, z, x + 1, y + 1, z + 1];
    if (y >= CH) return null;
    const c = this.chunks.get(ckey(x >> 4, z >> 4));
    if (!c || !c.ready) return null;
    const i = (x & 15) + (z & 15) * CS + y * CS * CS, id = c.b[i];
    if (!T_SOLID[id]) return null;
    const b = blockBox(id, c.m[i]);
    return [x + b[0], y + b[1], z + b[2], x + b[3], y + b[4], z + b[5]];
  }
  surfaceY(x, z) {
    for (let y = CH - 1; y > 0; y--) { const id = this.getBlock(x, y, z); if (id && T_SOLID[id] && !isLeaf(id)) return y; }
    return 0;
  }
  serializeChunks() {
    const out = {};
    for (const [k, v] of this.stored) out[k] = v;
    for (const c of this.chunks.values()) if (c.ready && c.modified) out[ckey(c.cx, c.cz)] = { b: rleEncode(c.b), m: rleEncode(c.m) };
    return out;
  }
}

// ray vs AABB; returns {t, nx, ny, nz} for the entry face, or null
function rayAABB(ox, oy, oz, dx, dy, dz, x0, y0, z0, x1, y1, z1) {
  let tmin = -Infinity, tmax = Infinity, axis = -1, sign = 0;
  const o = [ox, oy, oz], d = [dx, dy, dz], lo = [x0, y0, z0], hi = [x1, y1, z1];
  for (let a = 0; a < 3; a++) {
    if (Math.abs(d[a]) < 1e-9) { if (o[a] < lo[a] || o[a] > hi[a]) return null; continue; }
    let t1 = (lo[a] - o[a]) / d[a], t2 = (hi[a] - o[a]) / d[a], s = -1;
    if (t1 > t2) { const t = t1; t1 = t2; t2 = t; s = 1; }
    if (t1 > tmin) { tmin = t1; axis = a; sign = s; }
    tmax = Math.min(tmax, t2);
    if (tmin > tmax) return null;
  }
  if (tmax < 0) return null;
  const n = [0, 0, 0]; if (axis >= 0) n[axis] = sign;
  return { t: Math.max(0, tmin), nx: n[0], ny: n[1], nz: n[2] };
}

// voxel traversal that respects partial block shapes; ignores liquids unless wantLiquid
function raycastVoxel(world, ox, oy, oz, dx, dy, dz, maxD, wantLiquid) {
  let x = Math.floor(ox), y = Math.floor(oy), z = Math.floor(oz);
  const sx = dx > 0 ? 1 : -1, sy = dy > 0 ? 1 : -1, sz = dz > 0 ? 1 : -1;
  const tdx = dx !== 0 ? Math.abs(1 / dx) : Infinity, tdy = dy !== 0 ? Math.abs(1 / dy) : Infinity, tdz = dz !== 0 ? Math.abs(1 / dz) : Infinity;
  let tmx = dx !== 0 ? (dx > 0 ? x + 1 - ox : ox - x) * tdx : Infinity;
  let tmy = dy !== 0 ? (dy > 0 ? y + 1 - oy : oy - y) * tdy : Infinity;
  let tmz = dz !== 0 ? (dz > 0 ? z + 1 - oz : oz - z) * tdz : Infinity;
  let nx = 0, ny = 0, nz = 0, t = 0;
  while (t <= maxD) {
    const id = world.getBlock(x, y, z);
    const liquid = id === B.WATER || id === B.LAVA;
    if (id !== 0 && (!liquid || wantLiquid)) {
      const meta = world.getMeta(x, y, z), bx = blockBox(id, meta);
      if (bx === BOX.full || liquid) return { x, y, z, nx, ny, nz, id, meta, dist: t };
      const h = rayAABB(ox, oy, oz, dx, dy, dz, x + bx[0], y + bx[1], z + bx[2], x + bx[3], y + bx[4], z + bx[5]);
      if (h && h.t <= maxD) return { x, y, z, nx: h.nx, ny: h.ny, nz: h.nz, id, meta, dist: h.t };
    }
    if (tmx < tmy && tmx < tmz) { x += sx; t = tmx; tmx += tdx; nx = -sx; ny = 0; nz = 0; }
    else if (tmy < tmz) { y += sy; t = tmy; tmy += tdy; nx = 0; ny = -sy; nz = 0; }
    else { z += sz; t = tmz; tmz += tdz; nx = 0; ny = 0; nz = -sz; }
  }
  return null;
}
Object.assign(globalThis, { bidx, ckey, Chunk, World, rayAABB, raycastVoxel, DIR4, DIR6, washable, passable, LEAF_PLAYER });
});
