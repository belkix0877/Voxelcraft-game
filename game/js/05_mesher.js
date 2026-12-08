VC.module('mesher', function () {
// ───────────────────────── chunk mesher: culling, AO, smooth light, models ─────────────────────────
const FACES = [
  { n: [1, 0, 0], c: [[1, 0, 1], [1, 0, 0], [1, 1, 0], [1, 1, 1]], t: 1, shade: 0.7 },
  { n: [-1, 0, 0], c: [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0]], t: 1, shade: 0.7 },
  { n: [0, 1, 0], c: [[0, 1, 1], [1, 1, 1], [1, 1, 0], [0, 1, 0]], t: 0, shade: 1.0 },
  { n: [0, -1, 0], c: [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1]], t: 2, shade: 0.52 },
  { n: [0, 0, 1], c: [[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1]], t: 1, shade: 0.85 },
  { n: [0, 0, -1], c: [[1, 0, 0], [0, 0, 0], [0, 1, 0], [1, 1, 0]], t: 1, shade: 0.85 },
];
const FACE_UV = [[0, 0], [1, 0], [1, 1], [0, 1]];
const AO_LEVELS = [0.42, 0.62, 0.81, 1.0];
const FACING_DIR = [[0, 1], [-1, 0], [0, -1], [1, 0]];
// atlas cells are 64px with the 32px tile in the middle (gutters stop mipmap bleeding)
const TILE_PX = 32, ATLAS_PX = 1024, CELL = 64, GUT = 16;
function tileRect(tile) {
  const col = tile % ATLAS_COLS, row = Math.floor(tile / ATLAS_COLS);
  const u0 = (col * CELL + GUT) / ATLAS_PX, u1 = (col * CELL + GUT + TILE_PX) / ATLAS_PX;
  const v1 = 1 - (row * CELL + GUT) / ATLAS_PX, v0 = 1 - (row * CELL + GUT + TILE_PX) / ATLAS_PX; // flipY
  return [u0, v0, u1, v1];
}
// texture coordinate on a face from a position inside the cell (0..1)
const FUV = [0, 0];
function faceUV(f, x, y, z) {
  switch (f) {
    case 0: FUV[0] = 1 - z; FUV[1] = y; break; case 1: FUV[0] = z; FUV[1] = y; break;
    case 2: FUV[0] = x; FUV[1] = 1 - z; break; case 3: FUV[0] = x; FUV[1] = z; break;
    case 4: FUV[0] = x; FUV[1] = y; break; default: FUV[0] = 1 - x; FUV[1] = y;
  }
  return FUV;
}
const isLeaf = (id) => id === B.LEAVES || id === B.BIRCH_LEAVES || id === B.PINE_LEAVES || id === B.BLOOM_LEAVES;
const LEAF_FAST = { [B.LEAVES]: 'oak_leaves_o', [B.BIRCH_LEAVES]: 'birch_leaves_o', [B.PINE_LEAVES]: 'pine_leaves_o', [B.BLOOM_LEAVES]: 'bloom_leaves_o' };

function faceVisible(id, nb, fancy) {
  if (nb === 0) return true;
  if (nb === id && (id === B.GLASS || id === B.ICE || id === B.WATER || id === B.LAVA || id === B.CRYSTAL || id === B.EMBER_PORTAL || id === B.SKY_PORTAL)) return false;
  if (!fancy && isLeaf(id) && isLeaf(nb)) return false;
  return !T_OPAQUE[nb];
}
function cropTile(meta) { return TILE[meta >= 7 ? 'wheat3' : meta >= 4 ? 'wheat2' : meta >= 2 ? 'wheat1' : 'wheat0']; }

// quads are bucketed by facing direction (0-5, 6 = any) and 16-block section, so the renderer can skip
// faces pointing away from the camera and sections it can't see (see SECTIONS / packLayer)
const SECTIONS = CH / 16, BUCKETS = 7 * SECTIONS;
const DIR_ORDER = [0, 4, 2, 6, 5, 1, 3]; // +X, +Z, +Y, any, -Z, -X, -Y
function newLayer() { const idxB = []; for (let i = 0; i < BUCKETS; i++) idxB.push([]); return { pos: [], uv: [], col: [], lit: [], idxB }; }
// compact vertex format (Minecraft-style): 16-bit positions and UVs, 8-bit colour and light
// position p (blocks, -32..224) is stored as (p + 32) * 256, exact for whole and 1/256 blocks
const POS_BIAS = 32, POS_SCALE = 256;
function packLayer(L) {
  const nv = L.pos.length / 3, pos = new Uint16Array(nv * 3), uv = new Uint16Array(nv * 2), col = new Uint8Array(nv * 4), lit = new Uint8Array(nv * 4);
  for (let i = 0; i < nv * 3; i++) pos[i] = Math.max(0, Math.min(65535, Math.round((L.pos[i] + POS_BIAS) * POS_SCALE)));
  for (let i = 0; i < nv * 2; i++) uv[i] = Math.round(Math.max(0, Math.min(1, L.uv[i])) * 65535);
  for (let v = 0; v < nv; v++) {
    for (let k = 0; k < 3; k++) col[v * 4 + k] = Math.round(Math.max(0, Math.min(1, L.col[v * 3 + k])) * 255);
    lit[v * 4] = Math.round(Math.min(1, L.lit[v * 3]) * 255); lit[v * 4 + 1] = Math.round(Math.min(1, L.lit[v * 3 + 1]) * 255);
    lit[v * 4 + 2] = Math.round(Math.min(8, L.lit[v * 3 + 2]) / 8 * 255); // material/wave code 0..8, decoded in the shader
  }
  let n = 0; for (const b of L.idxB) n += b.length;
  const idx = nv < 65536 ? new Uint16Array(n) : new Uint32Array(n), offs = new Int32Array(BUCKETS * 2);
  // direction-major, then section; directions in DIR_ORDER so the usual visible set (one X side, one Z side,
  // tops and "any") sits next to each other and draws as one or two ranges. offs: [start, count] per bucket
  let o = 0;
  for (const d of DIR_ORDER) for (let sct = 0; sct < SECTIONS; sct++) { const bi = d * SECTIONS + sct, b = L.idxB[bi]; offs[bi * 2] = o; offs[bi * 2 + 1] = b.length; idx.set(b, o); o += b.length; }
  return { pos, uv, col, lit, idx, offs, packed: true };
}
// which faces of each 16³ section are joined through see-through cells (for cave culling):
// out[s * 6 + a] has bit b set when you can get from face a to face b inside section s
function sectionVis(vol) {
  const out = new Uint8Array(SECTIONS * 6), seen = new Uint8Array(4096), stack = new Int32Array(4096);
  for (let sct = 0; sct < SECTIONS; sct++) {
    seen.fill(0);
    const y0 = sct * 16;
    for (let start = 0; start < 4096; start++) {
      if (seen[start]) continue;
      const sx = start & 15, sz = (start >> 4) & 15, sy = start >> 8;
      if (T_OPAQUE[vol[(sx + CS) + (sz + CS) * PW + (y0 + sy) * PA]]) { seen[start] = 1; continue; }
      let top = 0, faces = 0; stack[top++] = start; seen[start] = 1;
      while (top) {
        const c = stack[--top], x = c & 15, z = (c >> 4) & 15, y = c >> 8;
        if (x === 15) faces |= 1; if (x === 0) faces |= 2; if (y === 15) faces |= 4; if (y === 0) faces |= 8; if (z === 15) faces |= 16; if (z === 0) faces |= 32;
        for (let f = 0; f < 6; f++) {
          const nx = x + (f === 0 ? 1 : f === 1 ? -1 : 0), ny = y + (f === 2 ? 1 : f === 3 ? -1 : 0), nz = z + (f === 4 ? 1 : f === 5 ? -1 : 0);
          if (nx < 0 || nx > 15 || ny < 0 || ny > 15 || nz < 0 || nz > 15) continue;
          const ni = nx | (nz << 4) | (ny << 8);
          if (seen[ni]) continue;
          seen[ni] = 1;
          if (!T_OPAQUE[vol[(nx + CS) + (nz + CS) * PW + (y0 + ny) * PA]]) stack[top++] = ni;
        }
      }
      for (let a = 0; a < 6; a++) if (faces & (1 << a)) out[sct * 6 + a] |= faces;
    }
  }
  return out;
}

// d: {chunks:[9 block arrays], metas:[9 meta arrays], cx, cz, seed, opts:{smooth, ao, fancy}}
function meshJob(d) {
  const vol = buildVolume(d.chunks);
  const mvol = d.metas ? buildVolume(d.metas) : null;
  const { sky, blk } = computeLight(vol);
  const meta = d.metas ? d.metas[4] : d.meta, opts = d.opts || {};
  const MV = (x, y, z) => (mvol && y >= 0 && y < CH ? mvol[x + z * PW + y * PA] : 0);
  // liquid surface height at a top corner, averaged over the 4 cells that share it
  const cornerH = (id, cx, y, cz) => {
    let sum = 0, wsum = 0;
    for (let k = 0; k < 4; k++) {
      const x = cx - (k & 1), z = cz - (k >> 1), nb = V(x, y, z);
      if (nb === id) {
        if (V(x, y + 1, z) === id) return 1;
        const h = fluidHeight(id, MV(x, y, z)), wt = h >= 0.8 ? 10 : 1;
        sum += h * wt; wsum += wt;
      } else if (!T_SOLID[nb]) wsum += 1;
    }
    return wsum ? sum / wsum : 0.875;
  };
  const smooth = opts.smooth !== false, useAO = opts.ao !== false, fancy = opts.fancy !== false;
  const gen = worldGenFor(d.seed, d.gen, d.dim);
  const tints = new Float32Array(CS * CS * 3);
  for (let z = 0; z < CS; z++) for (let x = 0; x < CS; x++) { const t = gen.tint(d.cx * CS + x, d.cz * CS + z); tints.set(t, (x + z * CS) * 3); }
  const layers = [newLayer(), newLayer(), newLayer()];
  const emit = [], ticks = [];
  const V = (x, y, z) => (y < 0 ? B.BEDROCK : y >= CH ? 0 : vol[x + z * PW + y * PA]);
  const opq = (x, y, z) => (y < 0 ? 1 : y >= CH ? 0 : T_OPAQUE[vol[x + z * PW + y * PA]]);
  const skyAt = (x, y, z) => (y >= CH ? 15 : y < 0 ? 0 : sky[x + z * PW + y * PA]);
  const blkAt = (x, y, z) => (y >= CH || y < 0 ? 0 : blk[x + z * PW + y * PA]);
  const ao = [3, 3, 3, 3], ls = [0, 0, 0, 0], lb = [0, 0, 0, 0];

  // per-corner AO + light for a face whose outward cell is (ax,ay,az)
  function sampleCorners(F, ax, ay, az, doAO) {
    const n = F.n;
    const s0 = skyAt(ax, ay, az), b0 = blkAt(ax, ay, az);
    for (let k = 0; k < 4; k++) {
      const c = F.c[k];
      let s1x = 0, s1y = 0, s1z = 0, s2x = 0, s2y = 0, s2z = 0;
      if (n[0] !== 0) { s1y = c[1] ? 1 : -1; s2z = c[2] ? 1 : -1; }
      else if (n[1] !== 0) { s1x = c[0] ? 1 : -1; s2z = c[2] ? 1 : -1; }
      else { s1x = c[0] ? 1 : -1; s2y = c[1] ? 1 : -1; }
      const o1 = opq(ax + s1x, ay + s1y, az + s1z), o2 = opq(ax + s2x, ay + s2y, az + s2z);
      const o3 = opq(ax + s1x + s2x, ay + s1y + s2y, az + s1z + s2z);
      ao[k] = doAO ? (o1 && o2 ? 0 : 3 - (o1 + o2 + o3)) : 3;
      if (smooth) {
        let ss = s0, bs = b0, cnt = 1;
        if (!o1) { ss += skyAt(ax + s1x, ay + s1y, az + s1z); bs += blkAt(ax + s1x, ay + s1y, az + s1z); cnt++; }
        if (!o2) { ss += skyAt(ax + s2x, ay + s2y, az + s2z); bs += blkAt(ax + s2x, ay + s2y, az + s2z); cnt++; }
        if (!o3 && !(o1 && o2)) { ss += skyAt(ax + s1x + s2x, ay + s1y + s2y, az + s1z + s2z); bs += blkAt(ax + s1x + s2x, ay + s1y + s2y, az + s1z + s2z); cnt++; }
        ls[k] = ss / cnt; lb[k] = bs / cnt;
      } else { ls[k] = s0; lb[k] = b0; }
    }
  }
  let curDir = 6, curSec = 0;
  function pushQuad(L, P, UV, f, tint, wave, flip) {
    const base = L.pos.length / 3, I = L.idxB[(L === layers[0] ? curDir : 6) * SECTIONS + curSec];
    for (let k = 0; k < 4; k++) {
      L.pos.push(P[k * 3], P[k * 3 + 1], P[k * 3 + 2]);
      L.uv.push(UV[k * 2], UV[k * 2 + 1]);
      const l = AO_LEVELS[ao[k]]; // face direction shading happens in the shader
      L.col.push(l * tint[0], l * tint[1], l * tint[2]);
      L.lit.push(ls[k] / 15, lb[k] / 15, wave ? wave[k] : 0);
    }
    if (flip ?? (ao[0] + ao[2] < ao[1] + ao[3])) I.push(base + 1, base + 2, base + 3, base + 1, base + 3, base);
    else I.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }
  const WHITE = [1, 1, 1], LEAF_WAVE = [0.5, 0.5, 0.5, 0.5], P = new Array(12), UV = new Array(8), WV = [0, 0, 0, 0];

  // axis-aligned box model (cubes, slabs, chests, torches...)
  function emitBox(L, id, bl, x, y, z, vx, vz, box, tint, m) {
    const [x0, y0, z0, x1, y1, z1] = box;
    const cube = box === BOX.full;
    let frontFace = -1;
    if (bl.facing) frontFace = FACING_FACE[m & 3];
    for (let f = 0; f < 6; f++) {
      const F = FACES[f], n = F.n;
      const onEdge = (n[0] > 0 && x1 === 1) || (n[0] < 0 && x0 === 0) || (n[1] > 0 && y1 === 1) || (n[1] < 0 && y0 === 0) || (n[2] > 0 && z1 === 1) || (n[2] < 0 && z0 === 0);
      if (onEdge) {
        const nb = V(vx + n[0], y + n[1], vz + n[2]);
        if (cube ? !faceVisible(id, nb, fancy) : nb && (T_OPAQUE[nb] || (nb === id && bl.model === 'portal'))) continue;
      }
      const ax = onEdge ? vx + n[0] : vx, ay = onEdge ? y + n[1] : y, az = onEdge ? vz + n[2] : vz;
      sampleCorners(F, ax, ay, az, useAO && onEdge);
      let tile = f === frontFace ? bl.tex[3] : f === 2 ? bl.tex[0] : f === 3 ? bl.tex[2] : bl.tex[1], swap = false;
      if (bl.axis && (m & 3)) { // sideways log: rings on the ends, bark turned to run along it
        const ax = m & 3, end = ax === 1 ? f < 2 : f >= 4;
        tile = end ? bl.tex[0] : bl.tex[1];
        swap = !end && (ax === 1 || f < 2);
      }
      if (id === B.DOOR) tile = TILE[m & DOOR_TOP ? 'door_top' : 'door_bottom'];
      if (!fancy && LEAF_FAST[id]) tile = TILE[LEAF_FAST[id]];
      const [u0, v0, u1, v1] = tileRect(tile);
      for (let k = 0; k < 4; k++) {
        const c = F.c[k];
        const px = c[0] ? x1 : x0, py = c[1] ? y1 : y0, pz = c[2] ? z1 : z0;
        P[k * 3] = x + px; P[k * 3 + 1] = y + py; P[k * 3 + 2] = z + pz;
        const fuv = faceUV(f, px, py, pz), fu = swap ? fuv[1] : fuv[0], fv = swap ? fuv[0] : fuv[1];
        UV[k * 2] = u0 + fu * (u1 - u0); UV[k * 2 + 1] = v0 + fv * (v1 - v0);
      }
      const tt = bl.tint === 'all' || (bl.tint === 'top' && f === 2) ? tint : WHITE;
      curDir = f; pushQuad(L, P, UV, F.shade, tt, bl.wave === 2 ? LEAF_WAVE : null); curDir = 6;
    }
  }

  // soft foliage: crossed leaf planes poking out of exposed leaf blocks break up the hard cube edges
  function emitTufts(L, bl, x, y, z, vx, vz, tint) {
    const wx = d.cx * CS + x, wz = d.cz * CS + z, h = hash3(wx, y, wz, 91);
    const s = skyAt(vx, y, vz), bk = blkAt(vx, y, vz);
    for (let k = 0; k < 4; k++) { ao[k] = 3; ls[k] = s; lb[k] = bk; }
    const cx = x + 0.5 + (hash3(wx, y, wz, 92) - 0.5) * 0.2, cz = z + 0.5 + (hash3(wx, y, wz, 93) - 0.5) * 0.2;
    const cy = y + 0.5 + (h - 0.5) * 0.16, r = 0.7 + h * 0.14, hy = 0.66 + h * 0.1, a = h * Math.PI;
    const [u0, v0, u1, v1] = tileRect(bl.tex[0]);
    const tt = bl.tint === 'all' ? tint : WHITE;
    for (let q = 0; q < 2; q++) {
      const ang = a + q * Math.PI / 2, ca = Math.cos(ang) * r, sa = Math.sin(ang) * r;
      P[0] = cx - ca; P[1] = cy - hy; P[2] = cz - sa; P[3] = cx + ca; P[4] = cy - hy; P[5] = cz + sa;
      P[6] = cx + ca; P[7] = cy + hy; P[8] = cz + sa; P[9] = cx - ca; P[10] = cy + hy; P[11] = cz - sa;
      UV[0] = u0; UV[1] = v0; UV[2] = u1; UV[3] = v0; UV[4] = u1; UV[5] = v1; UV[6] = u0; UV[7] = v1;
      pushQuad(L, P, UV, 1, tt, LEAF_WAVE, false);
    }
  }
  const TUFT_DIRS = [[1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1], [0, 1, 0]];

  for (let y = 0; y < CH; y++) for (let z = 0; z < CS; z++) for (let x = 0; x < CS; x++) {
    const vx = x + CS, vz = z + CS;
    const id = vol[vx + vz * PW + y * PA];
    curSec = y >> 4;
    if (id === 0) continue;
    const bl = BLOCKS[id], L = layers[bl.layer], ci = x + z * CS + y * CS * CS, m = meta[ci];
    const tint = bl.tint ? [tints[(x + z * CS) * 3], tints[(x + z * CS) * 3 + 1], tints[(x + z * CS) * 3 + 2]] : WHITE;
    if (bl.emit && id !== B.LAVA) emit.push(ci);
    if (id === B.WHEAT && m < 7) ticks.push(ci);
    else if (id === B.OAK_SAPLING || id === B.BIRCH_SAPLING || id === B.PINE_SAPLING) ticks.push(ci);
    const model = bl.model;
    if (model === 'cube' || model === 'slab' || model === 'farmland' || model === 'chest' || model === 'bed' || model === 'lantern' || model === 'ladder' || model === 'door' || model === 'portal') {
      emitBox(L, id, bl, x, y, z, vx, vz, blockBox(id, m), tint, m);
      if (fancy && opts.tufts && bl.wave === 2) {
        for (const [dx, dy, dz] of TUFT_DIRS) {
          const nb = V(vx + dx, y + dy, vz + dz);
          if (nb === 0 || (!T_OPAQUE[nb] && BLOCKS[nb].wave !== 2)) { emitTufts(L, bl, x, y, z, vx, vz, tint); break; }
        }
      }
    } else if (model === 'cross' || model === 'crop') {
      const s = skyAt(vx, y, vz), bk = blkAt(vx, y, vz);
      for (let k = 0; k < 4; k++) { ao[k] = 3; ls[k] = s; lb[k] = bk; }
      const tile = model === 'crop' ? cropTile(m) : bl.tex[0];
      const [u0, v0, u1, v1] = tileRect(tile);
      const tt = bl.tint === 'all' ? tint : WHITE;
      const quad = (ax, az, bx, bz, oy) => {
        P[0] = x + ax; P[1] = y + oy; P[2] = z + az; P[3] = x + bx; P[4] = y + oy; P[5] = z + bz;
        P[6] = x + bx; P[7] = y + 1 + oy; P[8] = z + bz; P[9] = x + ax; P[10] = y + 1 + oy; P[11] = z + az;
        UV[0] = u0; UV[1] = v0; UV[2] = u1; UV[3] = v0; UV[4] = u1; UV[5] = v1; UV[6] = u0; UV[7] = v1;
        WV[0] = 4; WV[1] = 4; WV[2] = 5; WV[3] = 5; // plant material, tops sway
        pushQuad(L, P, UV, 0.92, tt, WV, false);
      };
      if (model === 'cross') {
        const jx = (hash3(d.cx * CS + x, y, d.cz * CS + z, 77) - 0.5) * 0.3, jz = (hash3(d.cx * CS + x, y, d.cz * CS + z, 78) - 0.5) * 0.3;
        const a = 0.15, b = 0.85;
        quad(a + jx, a + jz, b + jx, b + jz, 0); quad(b + jx, a + jz, a + jx, b + jz, 0);
      } else {
        quad(0.25, 0, 0.25, 1, -1 / 16); quad(0.75, 0, 0.75, 1, -1 / 16); quad(0, 0.25, 1, 0.25, -1 / 16); quad(0, 0.75, 1, 0.75, -1 / 16);
      }
    } else if (model === 'torch') {
      const s = skyAt(vx, y, vz), bk = Math.max(blkAt(vx, y, vz), 14);
      const before = L.pos.length;
      for (let f = 0; f < 6; f++) {
        if (f === 3) continue;
        const F = FACES[f];
        for (let k = 0; k < 4; k++) { ao[k] = 3; ls[k] = s; lb[k] = bk; }
        const [u0, v0, u1, v1] = tileRect(bl.tex[0]);
        const bx = bl.box;
        for (let k = 0; k < 4; k++) {
          const c = F.c[k];
          const px = c[0] ? bx[3] : bx[0], py = c[1] ? bx[4] : bx[1], pz = c[2] ? bx[5] : bx[2];
          P[k * 3] = x + px; P[k * 3 + 1] = y + py; P[k * 3 + 2] = z + pz;
          const fuv = faceUV(f, px, py, pz), fu = fuv[0], fv = fuv[1];
          UV[k * 2] = u0 + fu * (u1 - u0); UV[k * 2 + 1] = v0 + fv * (v1 - v0);
        }
        pushQuad(L, P, UV, f === 2 ? 1 : 0.9, WHITE, null, false);
      }
      if (m >= 1 && m <= 4) { // wall torch: lean away from the wall
        const [dx, dz] = FACING_DIR[m - 1];
        for (let i = before; i < L.pos.length; i += 3) {
          const ly = L.pos[i + 1] - y, k = 0.36 - 0.24 * (ly / 0.625);
          L.pos[i] += dx * k; L.pos[i + 2] += dz * k; L.pos[i + 1] += 0.2;
        }
      }
    } else if (model === 'liquid') {
      const lava = id === B.LAVA, covered = V(vx, y + 1, vz) === id;
      // corner heights in FACES corner order is looked up per vertex below
      const h00 = covered ? 1 : cornerH(id, vx, y, vz), h10 = covered ? 1 : cornerH(id, vx + 1, y, vz);
      const h01 = covered ? 1 : cornerH(id, vx, y, vz + 1), h11 = covered ? 1 : cornerH(id, vx + 1, y, vz + 1);
      const topH = (cx, cz) => (cx ? (cz ? h11 : h10) : (cz ? h01 : h00));
      const [u0, v0, u1, v1] = tileRect(bl.tex[0]);
      for (let f = 0; f < 6; f++) {
        const F = FACES[f], n = F.n;
        const nb = V(vx + n[0], y + n[1], vz + n[2]);
        if (nb === id) continue;
        if (f === 2 ? covered : nb && T_OPAQUE[nb]) continue;
        sampleCorners(F, vx + n[0], y + n[1], vz + n[2], false);
        if (lava) for (let k = 0; k < 4; k++) lb[k] = 15;
        for (let k = 0; k < 4; k++) {
          const c = F.c[k];
          const py = c[1] ? topH(c[0], c[2]) : 0;
          P[k * 3] = x + c[0]; P[k * 3 + 1] = y + py; P[k * 3 + 2] = z + c[2];
          const fuv = faceUV(f, c[0], py, c[2]), fu = fuv[0], fv = fuv[1];
          UV[k * 2] = u0 + fu * (u1 - u0); UV[k * 2 + 1] = v0 + fv * (v1 - v0);
          WV[k] = c[1] && py < 0.99 && !lava ? 3 : 0;
        }
        pushQuad(L, P, UV, lava ? 1 : F.shade, WHITE, WV, false);
      }
    }
  }
  return { layers: layers.map(packLayer), vis: sectionVis(vol), light: packCenterLight(sky, blk), emit: new Int32Array(emit), ticks: new Int32Array(ticks) };
}

function genJob(d) {
  const b = new Uint8Array(VOL), m = new Uint8Array(VOL);
  worldGenFor(d.seed, d.gen, d.dim).generate(d.cx, d.cz, b, m);
  return { b, m };
}
function handleJob(type, d) {
  if (type === 'gen') return genJob(d);
  if (type === 'mesh') return meshJob(d);
  throw new Error('unknown job ' + type);
}
function transfersOf(r) {
  const out = [];
  const walk = (o) => { if (!o) return; if (ArrayBuffer.isView(o)) out.push(o.buffer); else if (Array.isArray(o)) o.forEach(walk); else if (typeof o === 'object') Object.values(o).forEach(walk); };
  walk(r);
  return out;
}
Object.assign(globalThis, { SECTIONS, BUCKETS, DIR_ORDER, POS_BIAS, POS_SCALE, packLayer, sectionVis, FACES, FACE_UV, AO_LEVELS, FACING_DIR, TILE_PX, ATLAS_PX, CELL, GUT, tileRect, faceUV, faceVisible, meshJob, genJob, handleJob, transfersOf, isLeaf });
}, true);
