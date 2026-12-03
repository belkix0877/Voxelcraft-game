VC.module('world', function () {
// ───────────────────────── world storage (main thread) ─────────────────────────
const bidx = (x, y, z) => x + z * CS + y * CS * CS;
const ckey = (cx, cz) => cx + ',' + cz;

class Chunk {
  constructor(cx, cz) {
    this.cx = cx; this.cz = cz;
    this.b = null; this.m = null; this.light = null;
    this.ready = false; this.dirty = true; this.urgent = false; this.meshing = false; this.version = 0;
    this.modified = false; this.meshes = null; this.emit = null; this.ticks = null;
  }
}

class World {
  constructor(seed) {
    this.seed = seed | 0;
    this.gen = worldGenFor(this.seed);
    this.chunks = new Map();
    this.stored = new Map();   // key -> {b, m} rle strings (or a v1 string) for edited chunks
    this.furnaces = new Map(); // "x,y,z" -> furnace state
    this.chests = new Map();   // "x,y,z" -> {slots: []}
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
      Workers.run('gen', { seed: this.seed, cx, cz }, prio, (r) => {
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
    c.b[i] = id; c.m[i] = meta;
    c.modified = true; c.dirty = true; c.urgent = true; c.version++;
    const lightChange = T_OPAQUE[old] !== T_OPAQUE[id] || T_EMIT[old] !== T_EMIT[id] || T_ATT[old] !== T_ATT[id];
    const lx = x & 15, lz = z & 15;
    for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) {
      if (!dx && !dz) continue;
      const border = (dx === -1 ? lx === 0 : dx === 1 ? lx === 15 : true) && (dz === -1 ? lz === 0 : dz === 1 ? lz === 15 : true);
      if (!lightChange && !border) continue;
      const n = this.getChunk(cx + dx, cz + dz);
      if (n && n.ready) { n.dirty = true; if (border) n.urgent = true; }
    }
    return true;
  }
  setMeta(x, y, z, meta) { return this.setBlock(x, y, z, this.getBlock(x, y, z), meta); }
  isSolid(x, y, z) { return T_SOLID[this.getBlock(x, y, z)] === 1; }
  // collision box of a solid block in world space, or null
  box(x, y, z) {
    const id = this.getBlock(x, y, z);
    if (!T_SOLID[id]) return null;
    const b = BLOCKS[id].box;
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
      const bx = BLOCKS[id].box;
      if (bx === BOX.full || liquid) return { x, y, z, nx, ny, nz, id, dist: t };
      const h = rayAABB(ox, oy, oz, dx, dy, dz, x + bx[0], y + bx[1], z + bx[2], x + bx[3], y + bx[4], z + bx[5]);
      if (h && h.t <= maxD) return { x, y, z, nx: h.nx, ny: h.ny, nz: h.nz, id, dist: h.t };
    }
    if (tmx < tmy && tmx < tmz) { x += sx; t = tmx; tmx += tdx; nx = -sx; ny = 0; nz = 0; }
    else if (tmy < tmz) { y += sy; t = tmy; tmy += tdy; nx = 0; ny = -sy; nz = 0; }
    else { z += sz; t = tmz; tmz += tdz; nx = 0; ny = 0; nz = -sz; }
  }
  return null;
}
Object.assign(globalThis, { bidx, ckey, Chunk, World, rayAABB, raycastVoxel });
});
