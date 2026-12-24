VC.module('textures', function () {
// ───────────────────────── procedural pixel textures ─────────────────────────
const ITEM_TILE = {};
const hex = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const shadeC = (c, k) => [c[0] * k, c[1] * k, c[2] * k];
const mixC = (a, b, t) => [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)];
const T0 = [0, 0, 0, 0];

// paints a tile (16px art upscaled, or native 32px) into its atlas cell and extrudes edges into the gutter
function paintTile(ctx, tile, fn, seed, res = 16) {
  const px = new Array(res * res), r = mulberry32(seed * 977 + 13), sc = TILE_PX / res;
  for (let y = 0; y < res; y++) for (let x = 0; x < res; x++) px[y * res + x] = fn(x, y, r) || T0;
  const img = ctx.createImageData(CELL, CELL);
  for (let y = 0; y < CELL; y++) for (let x = 0; x < CELL; x++) {
    const sx = clamp(x - GUT, 0, TILE_PX - 1), sy = clamp(y - GUT, 0, TILE_PX - 1), c = px[Math.floor(sy / sc) * res + Math.floor(sx / sc)], o = (y * CELL + x) * 4;
    img.data[o] = clamp(c[0], 0, 255); img.data[o + 1] = clamp(c[1], 0, 255); img.data[o + 2] = clamp(c[2], 0, 255);
    img.data[o + 3] = c.length > 3 ? c[3] : 255;
  }
  ctx.putImageData(img, (tile % ATLAS_COLS) * CELL, Math.floor(tile / ATLAS_COLS) * CELL);
}
const tileSrc = (t) => [(t % ATLAS_COLS) * CELL + GUT, Math.floor(t / ATLAS_COLS) * CELL + GUT];
const noisy = (c, amt) => (x, y, r) => shadeC(c, 1 + (r() - 0.5) * amt);
function cellPattern(seed, n) {
  const r = mulberry32(seed); const pts = [];
  for (let i = 0; i < n; i++) { const px = r() * 16, py = r() * 16; for (const ox of [-16, 0, 16]) for (const oy of [-16, 0, 16]) pts.push([px + ox, py + oy, i]); }
  const shades = Array.from({ length: n }, () => 0.8 + r() * 0.35);
  return (x, y) => {
    let d1 = 1e9, d2 = 1e9, id = 0;
    for (const p of pts) { const d = Math.hypot(p[0] - x - 0.5, p[1] - y - 0.5); if (d < d1) { d2 = d1; d1 = d; id = p[2]; } else if (d < d2) d2 = d; }
    return { edge: d2 - d1 < 1.1, shade: shades[id], id };
  };
}
const STONE = hex('#7f7f7c'), DIRT = hex('#86603f'), GRASS_N = hex('#78ab5c'), GRASS_SIDE = hex('#64a53f'), SAND = hex('#dccf96'),
  OAK = hex('#a8834f'), BIRCH = hex('#d7c58c'), PINE = hex('#7a5232'), BARK = hex('#664c2f'), SNOW = hex('#f1f6f7');
function stoneFn(x, y, r) { const v = r(); return shadeC(STONE, v < 0.12 ? 0.82 : v > 0.92 ? 1.12 : 0.95 + r() * 0.1); }
function oreFn(color, seed) {
  const rr = mulberry32(seed), spots = [];
  for (let i = 0; i < 5; i++) spots.push([2 + rr() * 12, 2 + rr() * 12, 1 + rr() * 0.9]);
  const C = hex(color);
  return (x, y, r) => {
    for (const s of spots) { const d = Math.hypot(x + 0.5 - s[0], y + 0.5 - s[1]); if (d < s[2]) return shadeC(C, d < s[2] * 0.5 ? 1.1 : 0.85); }
    return stoneFn(x, y, r);
  };
}
const plankFn = (C) => (x, y, r) => {
  const board = Math.floor(y / 4), seam = (board * 7 + 3) % 16;
  if (y % 4 === 3) return shadeC(C, 0.66);
  if (x === seam) return shadeC(C, 0.74);
  return shadeC(C, 0.92 + Math.sin(x * 0.9 + board * 2) * 0.04 + r() * 0.08);
};
const leafFn = (C, holes) => (x, y, r) => { const v = r(); if (v < 0.2) return holes ? T0 : shadeC(C, 0.42); return shadeC(C, 0.7 + r() * 0.5); };
const logTop = (ring, bark) => (x, y, r) => {
  if (x === 0 || y === 0 || x === 15 || y === 15) return shadeC(bark, 0.9 + r() * 0.1);
  const d = Math.hypot(x - 7.5, y - 7.5); return shadeC(ring, Math.floor(d * 0.9) % 2 ? 0.86 : 1 + r() * 0.05);
};
// sprite helper for plants: draw(x, y) returns colour or null
const sprite = (fn) => (x, y, r) => fn(x, y, r) || T0;

// ── HD (32px) painters for natural blocks: seamless noise, shading, depth ──
const HP = 32;
// periodic value noise over the tile so textures tile without seams
function pv(x, y, cells, seed) {
  const gx = (x / HP) * cells, gy = (y / HP) * cells, ix = Math.floor(gx), iy = Math.floor(gy), fx = gx - ix, fy = gy - iy;
  const h = (a, b) => hash3(((a % cells) + cells) % cells, ((b % cells) + cells) % cells, cells, seed);
  const sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  return lerp(lerp(h(ix, iy), h(ix + 1, iy), sx), lerp(h(ix, iy + 1), h(ix + 1, iy + 1), sx), sy);
}
function fbm(x, y, seed, oct = 4, base = 4) { let a = 0.5, s = 0, n = 0, c = base; for (let i = 0; i < oct; i++) { s += a * pv(x, y, Math.min(c, 32), seed + i * 17); n += a; a *= 0.5; c *= 2; } return s / n; }
function ramp(stops, t) {
  t = clamp(t, 0, 1);
  for (let i = 1; i < stops.length; i++) if (t <= stops[i][0]) { const [t0, c0] = stops[i - 1], [t1, c1] = stops[i]; return mixC(c0, c1, (t - t0) / (t1 - t0)); }
  return stops[stops.length - 1][1];
}
// periodic voronoi: returns nearest/second distances, cell id and offset from the cell centre
function voronoi(n, seed, jitter = 1) {
  const r = mulberry32(seed), pts = [];
  for (let i = 0; i < n; i++) pts.push([r() * HP, r() * HP, r()]);
  return (x, y) => {
    let d1 = 1e9, d2 = 1e9, id = 0, ox = 0, oy = 0;
    for (let i = 0; i < n; i++) {
      for (let wx = -HP; wx <= HP; wx += HP) for (let wy = -HP; wy <= HP; wy += HP) {
        const dx = x + 0.5 - (pts[i][0] + wx), dy = y + 0.5 - (pts[i][1] + wy), d = Math.hypot(dx, dy);
        if (d < d1) { d2 = d1; d1 = d; id = i; ox = dx; oy = dy; } else if (d < d2) d2 = d;
      }
    }
    return { d1, d2, edge: d2 - d1, id, ox, oy, rnd: pts[id][2] };
  };
}
const bumpLight = (ox, oy, rad) => clamp(1 - (ox * 0.7 + oy * 0.7) / Math.max(rad, 1) * 0.35, 0.7, 1.3);

function paintHD(ctx) {
  const H = (name, fn) => paintTile(ctx, TILE[name], fn, TILE[name] + 101, HP);
  const STONE_HD = (x, y, r) => {
    const n = fbm(x, y, 11, 4, 4), v = Math.abs(pv(x, y, 5, 12) - 0.5);
    let k = 0.74 + n * 0.5; if (v < 0.03) k *= 0.8; if (r() < 0.035) k *= 1.12;
    return shadeC([126, 126, 124], k);
  };
  const DIRT_HD = (x, y, r) => {
    const n = fbm(x, y, 21, 4, 4);
    let c = ramp([[0, [78, 53, 33]], [0.45, [118, 83, 53]], [1, [152, 110, 74]]], n);
    if (pv(x, y, 16, 22) > 0.8) c = shadeC(c, 0.72);
    if (hash3(x, y, 3, 23) < 0.035) c = mixC(c, [168, 152, 132], 0.7);
    return shadeC(c, 0.95 + r() * 0.1);
  };
  H('stone', STONE_HD);
  H('dirt', DIRT_HD);
  // grass: patchy colour (sunny and lush clumps) with short blades that catch the light
  const bladeAt = (x, y) => {
    for (let cy = -1; cy <= 1; cy++) for (let cx = -1; cx <= 1; cx++) {
      const gx = ((x >> 2) + cx + 8) % 8, gy = ((y >> 2) + cy + 8) % 8, h = hash3(gx, gy, 5, 34);
      if (h > 0.8) continue;
      let bx = gx * 4 + hash3(gx, gy, 6, 35) * 4, by = gy * 4 + hash3(gx, gy, 7, 36) * 4;
      const dx = x - bx, dy = y - by, wx = dx - Math.round(dx / 32) * 32, wy = dy - Math.round(dy / 32) * 32, lean = (h - 0.4) * 1.2;
      for (let t = 0; t <= 3; t++) if (Math.abs(wx - lean * t) < 0.6 && Math.abs(wy + t) < 0.6) return t >= 2 ? 1 : 0.5;
      if (Math.abs(wx - 1) < 0.6 && Math.abs(wy - 1) < 0.6) return -1;
    }
    return 0;
  };
  H('grass_top', (x, y, r) => {
    const n = fbm(x, y, 31, 3, 8), patch = pv(x, y, 4, 37);
    const C = mixC(mixC(GRASS_N, [96, 150, 70], clamp((0.45 - patch) * 3, 0, 1)), [140, 178, 92], clamp((patch - 0.62) * 3, 0, 1));
    const b = bladeAt(x, y);
    return shadeC(C, 0.74 + n * 0.28 + b * 0.16 + (r() - 0.5) * 0.05);
  });
  H('grass_side', (x, y, r) => {
    const hang = 5 + Math.floor(pv(x, 0, 8, 41) * 5) + (hash3(x, 1, 1, 42) < 0.3 ? 2 : 0);
    if (y < hang) return shadeC(GRASS_SIDE, 0.82 + pv(x, y, 32, 43) * 0.3 - (y / hang) * 0.12);
    if (y < hang + 2) return shadeC(mixC(GRASS_SIDE, [96, 70, 44], 0.6), 0.75);
    return DIRT_HD(x, y, r);
  });
  H('sand', (x, y, r) => {
    const n = fbm(x, y, 51, 4, 8), ripple = Math.sin((y + pv(x, y, 4, 52) * 7) * 0.9) * 0.025;
    let k = 0.86 + n * 0.2 + ripple; if (r() < 0.07) k += (r() - 0.5) * 0.2;
    if (hash3(x, y, 9, 53) < 0.007) return shadeC([150, 128, 104], 0.9 + r() * 0.2); // dark grains
    if (hash3(x, y, 9, 54) < 0.004) return shadeC([250, 246, 232], 1);           // bright quartz
    return shadeC(SAND, k);
  });
  const grav = voronoi(26, 61), GRAV = [[132, 127, 122], [110, 104, 98], [146, 136, 124], [94, 89, 86], [156, 146, 132], [120, 110, 100]];
  H('gravel', (x, y, r) => {
    const v = grav(x, y);
    if (v.edge < 1.0) return shadeC([72, 68, 64], 0.9 + r() * 0.15);
    return shadeC(GRAV[v.id % GRAV.length], bumpLight(v.ox, v.oy, 4) * (0.93 + r() * 0.12));
  });
  const cob = voronoi(13, 71);
  const COB = (x, y, r) => {
    const v = cob(x, y);
    if (v.edge < 1.7) return shadeC([64, 64, 62], 0.85 + fbm(x, y, 72, 2, 8) * 0.3);
    const base = 0.78 + v.rnd * 0.3;
    return shadeC([128, 128, 125], base * bumpLight(v.ox, v.oy, 6) * (0.9 + fbm(x, y, 73, 3, 8) * 0.22));
  };
  H('cobble', COB);
  H('mossy_cobble', (x, y, r) => {
    const m = fbm(x, y, 81, 3, 4) + pv(x, y, 16, 82) * 0.15;
    const moss = shadeC([74, 112, 50], 0.75 + pv(x, y, 32, 83) * 0.45);
    if (m > 0.58) return moss;
    if (m > 0.5) return mixC(COB(x, y, r), moss, (m - 0.5) / 0.08 * 0.7 + 0.15);
    return COB(x, y, r);
  });
  const bed = voronoi(34, 91);
  H('bedrock', (x, y, r) => { const v = bed(x, y); return shadeC([88, 88, 88], (v.edge < 1 ? 0.35 : 0.45 + v.rnd * 0.9) * (0.9 + r() * 0.15)); });
  const oreHD = (color, seed, sparkle) => {
    const rr = mulberry32(seed), blobs = [], C = hex(color);
    for (let i = 0; i < 4; i++) { const cx = 4 + rr() * 24, cy = 4 + rr() * 24; for (let k = 0; k < 3 + Math.floor(rr() * 3); k++) blobs.push([cx + (rr() - 0.5) * 7, cy + (rr() - 0.5) * 7, 1.4 + rr() * 1.4]); }
    return (x, y, r) => {
      for (const [bx, by, br] of blobs) {
        const d = Math.hypot(x + 0.5 - bx, y + 0.5 - by);
        if (d < br) {
          if (sparkle && d < 0.6 && r() < 0.5) return [245, 255, 255];
          const lit = 1.18 - d / br * 0.38 - ((x + 0.5 - bx) + (y + 0.5 - by)) / br * 0.12;
          return shadeC(C, lit);
        }
        if (d < br + 0.8) return shadeC(STONE_HD(x, y, r), 0.62);
      }
      return STONE_HD(x, y, r);
    };
  };
  H('coal_ore', oreHD('#2a2a2a', 5)); H('iron_ore', oreHD('#d8aa88', 6)); H('gold_ore', oreHD('#f4d23a', 7)); H('diamond_ore', oreHD('#5ee8f0', 8, true));
  const bark = (C, seed) => (x, y, r) => {
    const f = pv(x, y * 0.25, 16, seed), crack = pv(x, y * 0.18, 8, seed + 1);
    let k = 0.78 + f * 0.35; if (crack > 0.68) k *= 0.62;
    return shadeC(C, k * (0.95 + r() * 0.08));
  };
  H('oak_log', bark([104, 78, 48], 101));
  H('pine_log', (x, y, r) => {
    const g = Math.abs(Math.sin((x + pv(x, y * 0.2, 8, 111) * 6) * 1.25));
    return shadeC([78, 54, 33], (g < 0.28 ? 0.6 : 0.85 + pv(x, y * 0.3, 16, 112) * 0.3) * (0.95 + r() * 0.08));
  });
  H('birch_log', (x, y, r) => {
    const len = pv(x * 0.35, y, 8, 121), patch = fbm(x, y, 122, 3, 4);
    if (patch > 0.7) return shadeC([46, 42, 38], 0.85 + r() * 0.3);
    if (len > 0.76 && y % 5 !== 0) return shadeC([70, 64, 58], 0.9 + r() * 0.2);
    return shadeC([226, 222, 212], 0.88 + pv(x, y, 16, 123) * 0.14);
  });
  const logTop = (ring, barkC, seed) => (x, y, r) => {
    if (x < 2 || y < 2 || x > 29 || y > 29) return shadeC(barkC, 0.8 + pv(x, y, 16, seed) * 0.3);
    const d = Math.hypot(x - 15.5, y - 15.5) + pv(x, y, 8, seed + 1) * 2.2;
    return shadeC(ring, 0.86 + Math.sin(d * 1.5) * 0.1 + (r() - 0.5) * 0.05 - (d < 2 ? 0.1 : 0));
  };
  H('oak_log_top', logTop([182, 146, 92], [104, 78, 48], 131)); H('birch_log_top', logTop([222, 206, 160], [226, 222, 212], 132)); H('pine_log_top', logTop([164, 124, 78], [78, 54, 33], 133));
  const planks = (C, seed) => (x, y, r) => {
    const b = Math.floor(y / 8), seam = (b * 11 + 5) % 32, by = y % 8;
    if (by === 7) return shadeC(C, 0.55);
    if (x === seam) return shadeC(C, 0.62);
    if (by === 0) return shadeC(C, 1.06);
    const kx = (b * 13 + 20) % 32, ky = b * 8 + 4, kd = Math.hypot(x - kx, (y - ky) * 1.6);
    const grain = Math.sin(y * 2.4 + pv(x, y, 8, seed + b) * 7 + kd * (kd < 4 ? 1.6 : 0));
    let k = 0.86 + grain * 0.06 + (hash3(b, 0, seed, 9) - 0.5) * 0.12 + pv(x, y, 32, seed + 50) * 0.06;
    if (kd < 1.4) k *= 0.7;
    if ((x === (seam + 2) % 32 || x === (seam + 30) % 32) && (by === 2 || by === 5)) k *= 0.55; // nails
    return shadeC(C, k);
  };
  H('oak_planks', planks(OAK, 141)); H('birch_planks', planks(BIRCH, 142)); H('pine_planks', planks(PINE, 143));
  const leafV = voronoi(44, 151);
  const leaves = (C, holes, seed) => (x, y, r) => {
    const v = leafV(x, y);
    if (v.d1 > 3.3 && hash3(x >> 1, y >> 1, seed, 3) < 0.75) return holes ? T0 : shadeC(C, 0.32);
    const lit = 0.62 + (1 - Math.min(1, v.d1 / 4)) * 0.38 + (v.rnd - 0.5) * 0.3 - (v.ox + v.oy) * 0.025;
    return shadeC(C, lit * (0.94 + r() * 0.1));
  };
  const OAKL = hex('#4d9a4a'), BIRL = hex('#7cad4c'), PINL = hex('#3c6e4a');
  H('oak_leaves', leaves(OAKL, true, 1)); H('oak_leaves_o', leaves(OAKL, false, 1));
  H('birch_leaves', leaves(BIRL, true, 2)); H('birch_leaves_o', leaves(BIRL, false, 2));
  const needles = (holes) => (x, y, r) => {
    const s = (x + y * 0.7 + pv(x, y, 8, 161) * 6) % 4;
    if (hash3(x >> 1, y >> 1, 9, 162) < 0.22) return holes ? T0 : shadeC(PINL, 0.35);
    return shadeC(PINL, (s < 1.5 ? 1.05 : 0.72) * (0.9 + pv(x, y, 16, 163) * 0.25));
  };
  H('pine_leaves', needles(true)); H('pine_leaves_o', needles(false));
  H('water', (x, y) => {
    const w = Math.sin(x * 0.39 + pv(x, y, 4, 171) * 6) * Math.sin(y * 0.39 + pv(x, y, 4, 172) * 5);
    return [...shadeC([56, 112, 214], 0.88 + w * 0.08 + fbm(x, y, 173, 3, 4) * 0.12 + (w > 0.75 ? 0.12 : 0)), 188];
  });
  const lav = voronoi(10, 181);
  H('lava', (x, y) => {
    const v = lav(x, y), n = fbm(x, y, 182, 3, 4);
    if (v.edge < 2.2) return mixC([255, 214, 90], [255, 140, 30], v.edge / 2.2);
    return mixC([150, 30, 8], [230, 90, 20], clamp(n * 1.3 - 0.15 + (1 - v.d1 / 9) * 0.25, 0, 1));
  });
  const iceV = voronoi(8, 191);
  H('ice', (x, y) => { const v = iceV(x, y); const streak = pv(x * 0.5 + y, y, 8, 192); return [...shadeC([158, 196, 240], (v.edge < 0.9 ? 1.2 : 0.92) + streak * 0.12), 182]; });
  // snow: soft drifts with cool blue hollows and the odd sparkle
  H('snow', (x, y, r) => { if (r() < 0.018) return [255, 255, 255]; const n = fbm(x, y, 201, 4, 4); return mixC(shadeC([240, 246, 250], 0.95 + n * 0.06), [196, 214, 236], clamp((0.42 - n) * 2.2, 0, 0.55)); });
  H('snow_side', (x, y, r) => { const edge = 7 + Math.floor(pv(x, 0, 8, 202) * 4); return y < edge ? shadeC([238, 244, 248], 0.92 + pv(x, y, 16, 203) * 0.08) : y < edge + 1 ? shadeC([200, 205, 210], 0.9) : DIRT_HD(x, y, r); });
  H('sandstone_top', (x, y) => shadeC(SAND, 0.9 + fbm(x, y, 211, 3, 4) * 0.12));
  H('sandstone_side', (x, y, r) => { const b = y % 8; return shadeC(SAND, (b === 7 ? 0.78 : b === 0 ? 1.04 : 0.92) - (y > 24 ? 0.06 : 0) + pv(x, y * 0.5, 16, 212) * 0.08 + (r() - 0.5) * 0.04); });
  H('stonebrick', (x, y, r) => {
    const row = y >> 4, off = row ? 16 : 0, bx = (x + off) % 32, by = y % 16;
    if (by === 15 || bx === 31) return shadeC([70, 70, 68], 0.9 + r() * 0.15);
    let k = 0.82 + fbm(x, y, 221 + row, 3, 8) * 0.28;
    if (by === 0 || bx === 0) k *= 1.12; if (by === 14 || bx === 30) k *= 0.85;
    if (row === 1 && Math.abs(x - 9 - (y - 16) * 0.6) < 0.6 && by > 3 && by < 12) k *= 0.6;
    return shadeC([128, 128, 125], k);
  });
  H('bricks', (x, y, r) => {
    const row = y >> 3, off = row % 2 ? 8 : 0, bx = (x + off) % 16, by = y % 8, id = Math.floor((x + off) / 16) + row * 3;
    if (by >= 6 || bx >= 15) return shadeC([196, 188, 176], 0.9 + r() * 0.1);
    let k = 0.82 + hash3(id, row, 7, 231) * 0.25 + pv(x, y, 16, 232) * 0.12;
    if (by === 0 || bx === 0) k *= 1.1; if (by === 5 || bx === 14) k *= 0.85;
    return shadeC([166, 76, 54], k);
  });
  H('clay', (x, y, r) => shadeC([160, 166, 182], 0.92 + fbm(x, y, 241, 3, 4) * 0.1 + (r() < 0.03 ? -0.08 : 0)));
  H('cactus_side', (x, y, r) => {
    const rib = Math.cos(((x % 8) / 8) * Math.PI * 2);
    if (x % 8 === 4 && y % 7 === 2) return [232, 224, 176];
    return shadeC([78, 136, 44], 0.82 + rib * 0.14 + pv(x, y, 16, 251) * 0.1);
  });
  H('cactus_top', (x, y) => { const d = Math.hypot(x - 15.5, y - 15.5); return shadeC([96, 152, 58], x < 2 || y < 2 || x > 29 || y > 29 ? 0.7 : 0.9 + Math.cos(d * 0.8) * 0.06 + pv(x, y, 16, 252) * 0.08); });
  const wool = (c, seed) => (x, y, r) => shadeC(hex(c), 0.8 + pv(x, y, 16, seed) * 0.16 + Math.sin(x * 0.9 + Math.sin(y * 0.7) * 2.2) * 0.04 + (r() - 0.5) * 0.06);
  H('wool_white', wool('#e8e6e0', 261)); H('wool_red', wool('#b5332c', 262)); H('wool_yellow', wool('#e6c22e', 263)); H('wool_blue', wool('#3756a8', 264));
  H('farmland', (x, y, r) => { const row = y % 8; return shadeC([92, 62, 36], (row < 2 ? 0.66 : row === 2 ? 0.8 : 0.95) + fbm(x, y, 271, 3, 8) * 0.18 + (r() - 0.5) * 0.05); });
  H('hay_side', (x, y, r) => { if ((y >= 6 && y <= 8) || (y >= 23 && y <= 25)) return shadeC([128, 70, 32], 0.9 + r() * 0.15); return shadeC([206, 168, 62], 0.8 + pv(x, y * 0.12, 32, 281) * 0.3); });
  H('hay_top', (x, y, r) => shadeC([206, 168, 62], 0.78 + pv(x, y, 32, 282) * 0.25 + Math.sin(Math.hypot(x - 15.5, y - 15.5) * 1.3) * 0.05));
  const metal = (c, seed) => (x, y, r) => {
    const C = hex(c), edge = x < 2 || y < 2 ? 1.2 : x > 29 || y > 29 ? 0.7 : 1;
    const rivet = [[4, 4], [27, 4], [4, 27], [27, 27]].some(([a, b]) => Math.hypot(x - a, y - b) < 1.5);
    return shadeC(C, (rivet ? 1.25 : 0.88 + pv(x * 0.1, y, 32, seed) * 0.12 + (r() - 0.5) * 0.04) * edge);
  };
  // basalt: dark columnar rock with fine vesicles
  H('basalt_side', (x, y, r) => {
    const col = Math.floor((x + pv(x, y, 4, 301) * 3) / 6), seam = (x + Math.floor(pv(x, y, 4, 301) * 3)) % 6 === 0;
    let k = 0.75 + hash3(col, 0, 3, 302) * 0.2 + pv(x, y * 0.3, 16, 303) * 0.15;
    if (seam) k *= 0.6; if (r() < 0.04) k *= 0.7;
    return shadeC([58, 58, 64], k);
  });
  const bas = voronoi(9, 311);
  H('basalt_top', (x, y, r) => { const v = bas(x, y); return shadeC([62, 62, 68], (v.edge < 1.2 ? 0.55 : 0.85 + v.rnd * 0.25) * (0.94 + r() * 0.1)); });
  // dirt path: packed, worn earth with a few pebbles
  H('path_top', (x, y, r) => {
    const n = fbm(x, y, 321, 3, 8);
    if (hash3(x >> 1, y >> 1, 4, 322) < 0.06) return shadeC([128, 118, 104], 0.9 + r() * 0.2);
    return shadeC([142, 108, 66], 0.78 + n * 0.32 + (pv(x, y, 4, 323) > 0.7 ? -0.08 : 0));
  });
  // bookshelf: two shelves of books with coloured spines
  const SPINES = [[150, 48, 40], [52, 86, 140], [64, 110, 58], [170, 130, 60], [110, 66, 120], [60, 60, 66], [176, 160, 120]];
  H('bookshelf', (x, y, r) => {
    if (y < 2 || y > 29 || (y >= 15 && y <= 16)) return shadeC(OAK, y === 15 || y === 0 ? 0.62 : 0.88 + r() * 0.08);
    const row = y < 15 ? 0 : 1, bx = x + row * 5, book = Math.floor(bx / 3) % 11, top = row ? 18 + (book % 3) : 3 + (book % 4);
    if (y < top) return shadeC([46, 32, 20], 0.8);
    const c = SPINES[(book * 3 + row) % SPINES.length];
    return shadeC(c, (bx % 3 === 0 ? 0.7 : 1) * ((y === top + 3 || y === (row ? 27 : 12)) ? 1.25 : 0.95 + r() * 0.08));
  });
  // ── the Emberdeep ──
  const ASH = (x, y, r) => {
    const n = fbm(x, y, 331, 4, 4), vein = Math.abs(pv(x, y, 6, 332) - 0.5);
    let k = 0.7 + n * 0.45; if (vein < 0.025) k *= 0.7; if (r() < 0.03) k *= 1.2;
    return mixC(shadeC([84, 64, 60], k), [120, 40, 24], vein < 0.012 ? 0.6 : 0);
  };
  H('ashstone', ASH);
  const cin = voronoi(30, 341);
  H('cinder', (x, y, r) => { const v = cin(x, y); if (v.edge < 0.9) return shadeC([30, 22, 20], 0.9); return shadeC([72, 50, 44], (0.8 + v.rnd * 0.35) * bumpLight(v.ox, v.oy, 4)); });
  H('ember_ore', (x, y, r) => {
    const v = cin(x + 7, y + 3);
    if (v.rnd > 0.72 && v.d1 < 3.2) return mixC([255, 210, 90], [230, 90, 20], clamp(v.d1 / 3.2, 0, 1));
    return ASH(x, y, r);
  });
  H('glowcap', (x, y, r) => {
    const caps = [[10, 9, 5], [21, 14, 4], [15, 20, 3.4]];
    for (const [cx, cy, cr] of caps) {
      const d = Math.hypot((x - cx) * 0.8, y - cy);
      if (y <= cy && d < cr) return mixC([255, 220, 120], [236, 120, 40], d / cr);
      if (Math.abs(x - cx) < 1 && y > cy && y < 31) return shadeC([200, 170, 140], 0.9 + r() * 0.15);
    }
    return T0;
  });
  H('charwood', (x, y, r) => { const crack = pv(x, y * 0.2, 8, 351) > 0.7; return crack ? mixC([40, 26, 20], [255, 120, 40], pv(x, y, 16, 352) > 0.75 ? 0.6 : 0) : shadeC([44, 34, 30], 0.75 + pv(x, y * 0.25, 16, 353) * 0.4); });
  H('charwood_top', (x, y, r) => { const d = Math.hypot(x - 15.5, y - 15.5) + pv(x, y, 8, 354) * 2; return x < 2 || y < 2 || x > 29 || y > 29 ? shadeC([44, 34, 30], 0.8) : shadeC([70, 50, 40], 0.8 + Math.sin(d * 1.5) * 0.12); });
  H('ember_bricks', (x, y, r) => {
    const row = y >> 3, off = row % 2 ? 8 : 0, bx = (x + off) % 16, by = y % 8;
    if (by >= 7 || bx >= 15) return shadeC([40, 20, 16], 0.9 + r() * 0.2);
    let k = 0.78 + hash3(Math.floor((x + off) / 16), row, 3, 361) * 0.3 + pv(x, y, 16, 362) * 0.12;
    if (by === 0 || bx === 0) k *= 1.12;
    return shadeC([128, 44, 32], k);
  });
  H('ember_portal', (x, y) => { const sw = Math.sin((Math.hypot(x - 15.5, y - 15.5) * 0.7) + Math.atan2(y - 15.5, x - 15.5) * 2 + fbm(x, y, 371, 3, 4) * 4); return [...mixC([255, 110, 30], [255, 220, 120], sw * 0.5 + 0.5), 200]; });
  // ── the Skyreach ──
  H('voidstone', (x, y, r) => { const n = fbm(x, y, 381, 4, 4); return shadeC([206, 202, 214], 0.78 + n * 0.3 + (pv(x, y, 8, 382) > 0.78 ? -0.1 : 0) + (r() - 0.5) * 0.04); });
  const MOSS = [150, 112, 196];
  H('skymoss_top', (x, y, r) => shadeC(MOSS, 0.72 + fbm(x, y, 391, 3, 8) * 0.34 + (pv(x, y, 32, 392) - 0.5) * 0.3));
  H('skymoss_side', (x, y, r) => { const hang = 5 + Math.floor(pv(x, 0, 8, 393) * 5); if (y < hang) return shadeC(MOSS, 0.8 + pv(x, y, 32, 394) * 0.3); return shadeC([206, 202, 214], 0.8 + fbm(x, y, 381, 3, 4) * 0.25); });
  const crys = voronoi(7, 401);
  H('crystal', (x, y) => { const v = crys(x, y); if (v.edge < 1) return [240, 230, 255, 255]; return [...shadeC([170, 140, 255], 0.75 + v.rnd * 0.4 + (v.ox - v.oy) * 0.02), 210]; });
  const BLOOM = [196, 130, 214];
  H('bloom_leaves', leaves(BLOOM, true, 4)); H('bloom_leaves_o', leaves(BLOOM, false, 4));
  H('sky_portal', (x, y) => { const sw = Math.sin((Math.hypot(x - 15.5, y - 15.5) * 0.8) - Math.atan2(y - 15.5, x - 15.5) * 2 + fbm(x, y, 411, 3, 4) * 4); return [...mixC([60, 30, 140], [190, 160, 255], sw * 0.5 + 0.5), 200]; });
  // aetherite: dark rock threaded with iridescent teal-violet crystal
  H('aether_ore', (x, y, r) => {
    const v = crys(x + 11, y + 5), n = fbm(x, y, 421, 3, 4);
    if (v.rnd > 0.55 && v.d1 < 3.4) return mixC([150, 240, 255], [120, 80, 230], clamp(v.d1 / 3.4 + (v.ox - v.oy) * 0.05, 0, 1));
    return shadeC([52, 48, 62], 0.8 + n * 0.4 + (r() < 0.04 ? 0.15 : 0));
  });
  // the gunsmith bench: a steel-topped workbench with a vice and tools on the side
  H('gunsmith_top', (x, y, r) => { if (x < 2 || y < 2 || x > 29 || y > 29) return shadeC(OAK, 0.6); if (x > 4 && x < 27 && y > 6 && y < 25) return shadeC([120, 124, 132], 0.85 + pv(x, y, 16, 431) * 0.2 + ((x + y) % 9 === 0 ? 0.1 : 0)); return shadeC(OAK, 0.85 + r() * 0.1); });
  H('gunsmith_side', (x, y, r) => { if (y < 5) return shadeC([110, 114, 122], 0.9 + r() * 0.1); if (x > 6 && x < 25 && y > 10 && y < 14) return shadeC([60, 62, 68], 0.9); if (x > 8 && x < 12 && y >= 14 && y < 24) return shadeC([150, 110, 60], 0.9); return shadeC(OAK, (x % 8 === 0 ? 0.7 : 0.88) + r() * 0.08); });
  H('mill_top', (x, y, r) => { const d = Math.hypot(x - 15.5, y - 15.5); if (d < 3) return shadeC(OAK, 0.6 + r() * 0.1); if (d < 13) return shadeC([150, 148, 140], (Math.floor(Math.atan2(y - 15.5, x - 15.5) * 4) % 2 ? 0.82 : 0.95) + pv(x, y, 8, 441) * 0.15 - (d > 12 ? 0.25 : 0)); return COB(x, y, r); });
  H('mill_side', (x, y, r) => { if (y > 3 && y < 10) return shadeC([150, 148, 140], (y === 4 || y === 9 ? 0.7 : 0.92) + pv(x, y, 8, 442) * 0.12); if (x > 26 && y > 12 && y < 18) return shadeC(OAK, 0.8 + r() * 0.1); return COB(x, y, r); });
  H('gunsmith_front', (x, y, r) => { if (y < 5) return shadeC([110, 114, 122], 0.9 + r() * 0.1); if (x > 10 && x < 22 && y > 8 && y < 20) return y > 13 ? shadeC([40, 42, 46], 1) : shadeC([90, 94, 100], 1.1); if (x > 14 && x < 18 && y >= 20 && y < 28) return shadeC([70, 72, 78], 1); return shadeC(OAK, (x % 8 === 0 ? 0.7 : 0.88) + r() * 0.08); });
  // Barrow traps: a worn pressure plate, a dart wall (stone brick with three bored holes) and cracked stone brick
  const SBRICK = (x, y, r) => {
    const row = y >> 4, off = row ? 16 : 0, bx = (x + off) % 32, by = y % 16;
    if (by === 15 || bx === 31) return shadeC([70, 70, 68], 0.9 + r() * 0.15);
    let k = 0.82 + fbm(x, y, 221 + row, 3, 8) * 0.28;
    if (by === 0 || bx === 0) k *= 1.12; if (by === 14 || bx === 30) k *= 0.85;
    return shadeC([128, 128, 125], k);
  };
  const segD = (x, y, a, b) => { const vx = b[0] - a[0], vy = b[1] - a[1], t = clamp(((x - a[0]) * vx + (y - a[1]) * vy) / (vx * vx + vy * vy), 0, 1); return Math.hypot(x - a[0] - vx * t, y - a[1] - vy * t); };
  const lineD = (x, y, pts) => { let d = 1e9; for (let i = 1; i < pts.length; i++) d = Math.min(d, segD(x, y, pts[i - 1], pts[i])); return d; };
  H('pressure_plate', (x, y, r) => {
    const e = Math.min(x, y, 31 - x, 31 - y);
    if (e < 1) return shadeC([92, 90, 84], 0.9 + r() * 0.1);
    let k = 0.86 + fbm(x, y, 451, 3, 4) * 0.22;
    if (e < 3) k *= (x < 3 || y < 3) ? 1.16 : 0.78;          // bevel: lit top-left edge, shaded bottom-right
    else if (e === 5) k *= 0.82;                                // the groove of the pressing face
    if (e > 5 && pv(x * 0.3 + y, y * 0.3 - x, 8, 452) > 0.78) k *= 0.88; // scuffs from boots
    return shadeC([150, 144, 128], k);
  });
  H('dart_wall', (x, y, r) => {
    for (const hx of [8, 16, 24]) {
      const d = Math.hypot(x + 0.5 - hx, y + 0.5 - 7);
      if (d < 2.3) return shadeC([18, 16, 14], 1 + r() * 0.2);
      if (d < 3.4) return shadeC([96, 94, 90], y < 7 ? 0.7 : 1.15);   // bored rim, lit from above
      if (Math.abs(x + 0.5 - hx) < 1.2 && y > 9 && y < 14) return shadeC(SBRICK(x, y, r), 0.72); // soot streak
    }
    return SBRICK(x, y, r);
  });
  const CRACKS = [[[2, 1], [8, 8], [7, 14], [13, 19], [12, 26], [17, 31]], [[8, 8], [16, 10], [22, 5], [27, 6]], [[13, 19], [21, 22], [29, 21]], [[21, 22], [24, 28]]];
  H('stonebrick_cracked', (x, y, r) => {
    let d = 1e9;
    for (const c of CRACKS) d = Math.min(d, lineD(x + 0.5, y + 0.5, c));
    if (d < 0.75) return shadeC([34, 32, 30], 1 + r() * 0.2);
    const c = SBRICK(x, y, r);
    if (d < 1.6) return shadeC(c, 0.8);
    if (r() < 0.02) return shadeC(c, 0.75);
    return c;
  });
  // the Barrow seal: a dark basalt slab carved with a glowing ring and a blade; it holds until the Barrow Knight falls
  H('barrow_seal', (x, y, r) => {
    const e = Math.min(x, y, 31 - x, 31 - y), cx = x + 0.5 - 16, cy = y + 0.5 - 16, d = Math.hypot(cx, cy);
    let k = 0.78 + fbm(x, y, 461, 3, 4) * 0.3;
    if (e < 2) k *= (x < 2 || y < 2) ? 1.2 : 0.7;
    // a sword point-up: a tapering blade with a tip, a crossguard, a short grip and a round pommel
    const half = cy < -9 ? 1.6 * (cy + 13) / 4 : 1.6;
    const blade = (Math.abs(cx) < half && cy > -13 && cy < 3) || (Math.abs(cy - 3.5) < 0.9 && Math.abs(cx) < 5)
      || (Math.abs(cx) < 0.8 && cy >= 3 && cy < 7.5) || Math.hypot(cx, cy - 8.5) < 1.5;
    const ring = Math.abs(d - 11.5);
    if (ring < 0.9 || blade) return mixC([150, 110, 240], [225, 205, 255], (blade ? 0.7 : 0.45) + r() * 0.15);
    if (ring < 1.8 || (Math.abs(cx) < half + 1 && cy > -14 && cy < 3) || (Math.abs(cy - 3.5) < 1.8 && Math.abs(cx) < 6)) return shadeC([30, 26, 40], 1 + r() * 0.1);   // the carved groove
    for (const [px, py] of [[5, 5], [26, 5], [5, 26], [26, 26]]) if (Math.hypot(x - px, y - py) < 1.6) return shadeC([120, 118, 130], 1.1);
    return shadeC([50, 47, 58], k);
  });
  H('iron_block', metal('#d8d8d8', 291)); H('gold_block', metal('#f3cf3a', 292)); H('diamond_block', metal('#5fe0dc', 293));
  paintCrafted(H, planks, STONE_HD);
}
// ── HD (32px) crafted blocks and plants: same layouts as the 16px originals at double size ──
function paintCrafted(H, planks, STONE_HD) {
  const IRON = [92, 94, 102], IRON_HI = [168, 172, 180];
  const oakP = planks(OAK, 501);
  const grainK = (x, y, seed) => 0.88 + Math.sin(x * 0.35 + pv(x, y, 8, seed) * 6) * 0.05 + pv(x, y, 32, seed + 1) * 0.08;
  // steel with a bright top-left bevel
  const steel = (x, y, x0, y0, x1, y1, C = IRON) => shadeC(C, (x === x0 || y === y0 ? 1.35 : x === x1 || y === y1 ? 0.7 : 1) * (0.92 + pv(x, y, 16, 509) * 0.14));
  // crafting table: framed top with a worn grid, tools hanging on the sides
  H('table_top', (x, y, r) => {
    if (x < 2 || y < 2 || x > 29 || y > 29) return shadeC(OAK, x < 1 || y < 1 ? 0.72 : 0.58);
    if (x === 15 || x === 16 || y === 15 || y === 16) return shadeC(OAK, x === 15 || y === 15 ? 0.62 : 0.74);
    const k = grainK(x, y, 511) - (hash3(x >> 2, y >> 2, 1, 512) < 0.12 ? 0.08 : 0);
    if (Math.abs((x - 6) - (y - 20) * 0.9) < 0.6 && x > 3 && x < 12 && y > 17 && y < 28) return shadeC(OAK, 0.66); // knife scratch
    return shadeC(OAK, k);
  });
  const benchTop = (x, y) => (y < 6 ? shadeC(OAK, (y === 0 ? 1.08 : y === 5 ? 0.55 : 0.8) * (0.95 + pv(x, y, 16, 513) * 0.1)) : null);
  H('table_side', (x, y, r) => {
    const t = benchTop(x, y); if (t) return t;
    // saw: a steel blade with teeth and a wooden handle
    if (x >= 4 && x <= 15 && y >= 10 && y <= 15) { if (y === 15 && x % 2) return shadeC(IRON, 0.6); return steel(x, y, 4, 10, 15, 15, IRON_HI); }
    if (x >= 14 && x <= 18 && y >= 9 && y <= 16) return shadeC(BARK, x === 14 || y === 9 ? 1.2 : 0.95);
    // hammer: steel head on a long haft
    if (x >= 21 && x <= 28 && y >= 9 && y <= 13) return steel(x, y, 21, 9, 28, 13);
    if (x >= 24 && x <= 25 && y >= 14 && y <= 27) return shadeC(BARK, x === 24 ? 1.15 : 0.9);
    if ((x === 2 || x === 29) && y > 6) return shadeC(OAK, 0.6);
    return oakP(x, y, r);
  });
  H('table_front', (x, y, r) => {
    const t = benchTop(x, y); if (t) return t;
    // a tool rack: a rail with tongs and a chisel hanging from pegs
    if (y >= 9 && y <= 10 && x >= 4 && x <= 27) return shadeC(BARK, y === 9 ? 1.15 : 0.8);
    if ((x === 9 || x === 10) && y >= 11 && y <= 24) return steel(x, y, 9, 11, 10, 24);
    if ((x === 13 || x === 14) && y >= 11 && y <= 22 && Math.abs(x - 11.5 - (y - 11) * 0.1) < 3) return steel(x, y, 13, 11, 14, 22);
    if (x >= 20 && x <= 22 && y >= 11 && y <= 18) return shadeC(BARK, x === 20 ? 1.15 : 0.9);
    if (x >= 20 && x <= 22 && y >= 19 && y <= 25) return steel(x, y, 20, 19, 22, 25, IRON_HI);
    if ((x === 2 || x === 29) && y > 6) return shadeC(OAK, 0.6);
    return oakP(x, y, r);
  });
  // furnace: mortared stone blocks around a dark arched firebox
  const masonry = (x, y, r) => {
    const row = Math.floor(y / 8), off = row % 2 ? 6 : 0, bx = (x + off) % 12, by = y % 8, id = Math.floor((x + off) / 12) + row * 7;
    if (by === 7 || bx === 11) return shadeC([64, 62, 60], 0.85 + r() * 0.15);
    let k = 0.82 + hash3(id, row, 3, 521) * 0.22 + fbm(x, y, 522, 3, 8) * 0.16;
    if (by === 0 || bx === 0) k *= 1.12; if (by === 6 || bx === 10) k *= 0.86;
    return shadeC([122, 120, 116], k);
  };
  H('furnace_side', masonry);
  H('furnace_top', (x, y, r) => {
    if (x < 2 || y < 2 || x > 29 || y > 29) return shadeC([110, 108, 104], x < 1 || y < 1 ? 1.1 : 0.7);
    if (x >= 10 && x <= 21 && y >= 10 && y <= 21) return (x - 10) % 3 === 2 ? shadeC([40, 36, 34], 1) : shadeC(IRON, 0.75 + (y === 10 ? 0.4 : 0)); // flue grate
    return shadeC(STONE_HD(x, y, r), 0.95);
  });
  const firebox = (lit) => (x, y, r) => {
    if (y >= 4 && y <= 6 && x >= 5 && x <= 26) return shadeC([90, 88, 86], y === 4 ? 1.2 : 0.75); // lintel
    const ax = x - 15.5, inside = x >= 8 && x <= 23 && y >= 13 && y <= 27 && (y >= 17 || Math.hypot(ax, (y - 17) * 1.6) <= 8);
    const rim = !inside && x >= 7 && x <= 24 && y >= 12 && y <= 28 && (y >= 17 || Math.hypot(ax, (y - 17) * 1.6) <= 9.2);
    if (rim) return shadeC([80, 78, 76], 0.8 + r() * 0.15);
    if (inside) {
      if (y >= 24) return (x % 3 === 0) ? shadeC(IRON, 0.5) : lit ? mixC([255, 120, 30], [255, 220, 90], r()) : [34, 26, 22]; // grate and coals
      if (!lit) return shadeC([18, 16, 16], 1 + (y - 13) * 0.02);
      const flame = clamp(1 - (27 - y) / (10 + pv(x, y, 8, 523) * 8) + Math.sin(x * 1.3) * 0.12, 0, 1);
      return flame > 0.15 ? ramp([[0, [150, 40, 10]], [0.5, [255, 130, 30]], [1, [255, 236, 140]]], flame) : [28, 14, 10];
    }
    return masonry(x, y, r);
  };
  H('furnace_front', firebox(false)); H('furnace_lit', firebox(true));
  // glass: a thin pale frame, faint streaks and a soft corner glint
  H('glass', (x, y) => {
    if (x === 0 || y === 0 || x === 31 || y === 31) return [206, 232, 240, 255];
    if (x === 1 || y === 1 || x === 30 || y === 30) return [160, 196, 210, 200];
    const d = x - y;
    if ((d === 6 && x > 8 && x < 18) || (d === 7 && x > 9 && x < 16) || (d === 12 && x > 18 && x < 25)) return [246, 252, 255, 190];
    if (x < 6 && y < 6 && x + y < 7) return [236, 248, 255, 120];
    return T0;
  });
  // chest: boards bound with iron bands and corner brackets, a latch on the front
  const CHEST = hex('#9b6b32');
  const chestWood = (x, y, r) => { const b = Math.floor(y / 6); return shadeC(CHEST, (y % 6 === 0 ? 0.7 : 0.9) + grainK(x, y, 531 + b) * 0.1 - 0.05 + (hash3(b, 0, 2, 532) - 0.5) * 0.08); };
  const bracket = (x, y) => (x < 4 || x > 27) && (y < 4 || y > 27);
  H('chest_top', (x, y, r) => {
    if (x < 2 || y < 2 || x > 29 || y > 29 || bracket(x, y)) return steel(x, y, 0, 0, 31, 31);
    return chestWood(x, y, r);
  });
  const chestSide = (latch) => (x, y, r) => {
    if (y < 4 && y >= 0 && (x < 2 || x > 29)) return steel(x, y, 0, 0, 31, 3);
    if (x < 2 || x > 29 || y > 29 || (y >= 4 && y <= 5) || (y >= 12 && y <= 13) || ((x < 5 || x > 26) && (y > 26 || y < 8))) return steel(x, y, 0, 4, 31, 31);
    if (latch && x >= 13 && x <= 18 && y >= 9 && y <= 17) return x >= 15 && x <= 16 && y >= 13 && y <= 15 ? [30, 28, 26] : steel(x, y, 13, 9, 18, 17, IRON_HI);
    return chestWood(x, y, r);
  };
  H('chest_side', chestSide(false)); H('chest_front', chestSide(true));
  // bed: a stitched pillow and a quilted red blanket; the side shows the blanket over a wooden frame
  const RED = hex('#b73a32');
  H('bed_top', (x, y, r) => {
    if (y < 10) { const edge = y === 0 || y === 9 || x < 2 || x > 29; return shadeC([236, 230, 218], (edge ? 0.82 : 0.95) + pv(x, y, 16, 541) * 0.06 - (y > 6 ? 0.05 : 0)); }
    const q = ((x + y) % 8 === 0 || (x - y + 64) % 8 === 0); // diamond quilting
    return shadeC(RED, (q ? 0.78 : 0.95) + pv(x, y, 16, 542) * 0.08 + (y === 10 ? -0.15 : 0));
  });
  H('bed_side', (x, y, r) => (y < 14 ? T0 : y < 24 ? shadeC(RED, (y === 14 ? 1.1 : y === 23 ? 0.7 : 0.92) + pv(x, y, 16, 543) * 0.08 + ((x % 8 === 0) ? -0.1 : 0)) : shadeC(OAK, (y === 24 ? 1.05 : 0.8) * grainK(x, y, 544))));
  // ladder: two rails and rungs lashed with rope
  H('ladder', (x, y, r) => {
    const rail = (x >= 4 && x <= 7) || (x >= 24 && x <= 27);
    const rung = x > 7 && x < 24 && (y % 8 === 2 || y % 8 === 3 || y % 8 === 4);
    if (rail) { const lash = y % 8 >= 1 && y % 8 <= 5 && (x === 7 || x === 24); return lash ? shadeC([196, 176, 130], (y % 2 ? 0.9 : 1.05)) : shadeC(OAK, (x === 4 || x === 24 ? 1.08 : x === 7 || x === 27 ? 0.68 : 0.88) * grainK(x, y, 551)); }
    if (rung) return shadeC(OAK, (y % 8 === 2 ? 1.08 : y % 8 === 4 ? 0.7 : 0.92) * grainK(x, y, 552));
    return T0;
  });
  // door: framed boards with iron hinges; a cross-paned window up top, a ring handle below
  const doorHD = (top) => (x, y, r) => {
    if (x < 2 || x > 29 || (top && y < 2) || (!top && y > 29)) return shadeC(OAK, x < 1 || (top && y < 1) ? 0.75 : 0.58);
    if (x >= 3 && x <= 8 && ((top ? y >= 6 && y <= 9 : y >= 20 && y <= 23))) return steel(x, y, 3, top ? 6 : 20, 8, top ? 9 : 23); // hinges
    if (top && x >= 8 && x <= 23 && y >= 6 && y <= 21) {
      if (x === 8 || x === 23 || y === 6 || y === 21 || x === 15 || x === 16 || y === 13 || y === 14) return shadeC(OAK, x === 8 || y === 6 ? 0.6 : 0.7);
      return T0;
    }
    if (!top && Math.abs(Math.hypot(x - 24.5, y - 9.5) - 2.2) < 0.7) return steel(x, y, 22, 7, 27, 12, IRON_HI);
    const board = Math.floor((x - 2) / 7);
    return shadeC(OAK, ((x - 2) % 7 === 0 ? 0.72 : 0.9) * grainK(x, y, 561 + board));
  };
  H('door_bottom', doorHD(false)); H('door_top', doorHD(true));
  // plants: smoother 32px sprites with shading along blades and petals
  const blade = (x, y, base, lean, h, w, C) => { const t = (31 - y) / h; if (t < 0 || t > 1) return null; const cx = base + lean * t * t; return Math.abs(x - cx) < w * (1 - t * 0.85) ? shadeC(C, 0.7 + t * 0.45) : null; };
  const GR = [100, 160, 72];
  H('tall_grass', (x, y, r) => {
    for (const [b, l, h, w] of [[4, -3, 22, 1.4], [8, 2, 28, 1.6], [12, -4, 18, 1.3], [16, 3, 30, 1.7], [20, -2, 24, 1.5], [24, 4, 20, 1.3], [27, -3, 26, 1.4]]) { const c = blade(x, y, b, l, h, w, GR); if (c) return shadeC(c, 0.9 + hash3(b, 0, 1, 571) * 0.2); }
    return T0;
  });
  const flowerHD = (petal, center, seed) => (x, y, r) => {
    if (x >= 15 && x <= 16 && y >= 15) return shadeC([62, 124, 44], x === 15 ? 1.1 : 0.85);
    const leafA = Math.hypot(x - 11, (y - 23) * 1.8) < 3.2, leafB = Math.hypot(x - 20, (y - 26) * 1.8) < 3;
    if (leafA || leafB) return shadeC([78, 150, 52], 0.8 + (x < 15 ? 0.2 : 0));
    const dx = x - 15.5, dy = y - 10.5, d = Math.hypot(dx, dy), a = Math.atan2(dy, dx);
    if (d < 2.4) return shadeC(hex(center), 0.9 + (dy < 0 ? 0.15 : 0));
    const petalR = 6.2 + Math.cos(a * 5) * 1.6;
    if (d < petalR) return shadeC(hex(petal), 0.72 + (1 - d / petalR) * 0.35 + (dy < 0 ? 0.08 : -0.04) + (Math.cos(a * 5) > 0.92 ? -0.12 : 0));
    return T0;
  };
  H('red_flower', flowerHD('#d4322c', '#3a1a10', 581)); H('yellow_flower', flowerHD('#f2d23c', '#c88a1a', 582)); H('blue_flower', flowerHD('#4a7ae0', '#f4f0d0', 583));
  H('dead_bush', (x, y, r) => {
    const tw = (x0, y0, x1, y1) => { const t = clamp(((x - x0) * (x1 - x0) + (y - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1); return Math.hypot(x - (x0 + (x1 - x0) * t), y - (y0 + (y1 - y0) * t)) < 1.1 - t * 0.4; };
    if (tw(15, 31, 15, 18) || tw(15, 22, 7, 8) || tw(15, 20, 25, 6) || tw(10, 14, 5, 12) || tw(21, 13, 27, 14) || tw(15, 18, 17, 6)) return shadeC([124, 86, 46], 0.8 + (31 - y) * 0.012);
    return T0;
  });
  const saplingHD = (leaf, trunk, seed) => (x, y, r) => {
    if (x >= 15 && x <= 16 && y >= 17) return shadeC(hex(trunk), x === 15 ? 1.1 : 0.85);
    const v = Math.hypot(x - 15.5, (y - 11) * 1.15);
    if (v < 9.5 && pv(x, y, 8, seed) > 0.22 - (9.5 - v) * 0.03) return shadeC(hex(leaf), 0.68 + pv(x, y, 16, seed + 1) * 0.5 - v * 0.015);
    return T0;
  };
  H('oak_sapling', saplingHD('#4d8f3a', '#6a4a2a', 591)); H('birch_sapling', saplingHD('#7cad4c', '#d8d4c8', 592));
  H('pine_sapling', (x, y, r) => {
    if (x >= 15 && x <= 16 && y >= 23) return shadeC([74, 52, 32], x === 15 ? 1.1 : 0.85);
    const tier = (y - 3) % 7, wdt = ((y - 3) / 20) * 9 * (0.55 + tier / 14);
    return y >= 3 && y < 24 && Math.abs(x - 15.5) < wdt ? shadeC([60, 110, 74], 0.7 + (tier < 2 ? 0.25 : 0) + pv(x, y, 16, 593) * 0.2) : T0;
  });
}

function buildAtlas() {
  const cv = document.createElement('canvas'); cv.width = cv.height = ATLAS_PX;
  const ctx = cv.getContext('2d', { willReadFrequently: false });
  const T = (name, fn) => paintTile(ctx, TILE[name], fn, TILE[name] + 1);
  const dirtFn = (x, y, r) => shadeC(DIRT, r() < 0.12 ? 0.72 : r() < 0.06 ? 1.2 : 0.9 + r() * 0.16);
  T('grass_top', (x, y, r) => shadeC(GRASS_N, r() < 0.15 ? 0.78 : 0.9 + r() * 0.2));
  T('dirt', dirtFn);
  T('grass_side', (x, y, r) => { const drip = 3 + ((x * 7) % 3 === 0 ? 1 : 0) + (r() < 0.3 ? 1 : 0); return y < drip ? shadeC(GRASS_SIDE, 0.85 + r() * 0.2) : dirtFn(x, y, r); });
  T('stone', stoneFn);
  const cob = cellPattern(91, 9);
  T('cobble', (x, y, r) => { const c = cob(x, y); return shadeC(STONE, c.edge ? 0.55 : c.shade * (0.95 + r() * 0.08)); });
  T('mossy_cobble', (x, y, r) => { const c = cob(x, y); const moss = hash3(x >> 1, y >> 1, c.id, 5) < 0.4; return c.edge ? shadeC(STONE, 0.5) : moss ? shadeC(hex('#5e8a3a'), 0.85 + r() * 0.3) : shadeC(STONE, c.shade * (0.95 + r() * 0.08)); });
  T('sand', noisy(SAND, 0.14));
  T('water', (x, y, r) => [...shadeC(hex('#3a74d8'), 0.92 + r() * 0.12 + ((y + (x >> 2)) % 5 === 0 ? 0.12 : 0)), 190]);
  T('lava', (x, y, r) => { const v = Math.sin(x * 0.8 + Math.sin(y * 0.6) * 2) * 0.5 + 0.5; return mixC(hex('#c8380e'), hex('#ffb02e'), clamp(v * 0.8 + r() * 0.35, 0, 1)); });
  T('ice', (x, y, r) => { const crack = (x + y * 2) % 11 === 0 || (x * 3 - y) % 13 === 0; return [...shadeC(hex('#9cc4f2'), crack ? 1.18 : 0.95 + r() * 0.08), 185]; });
  T('oak_log', (x, y, r) => shadeC(BARK, 0.85 + (x % 4 === 0 ? -0.15 : 0) + r() * 0.18));
  T('oak_log_top', logTop(hex('#b38f58'), BARK));
  T('birch_log', (x, y, r) => { const dash = hash3(x >> 2, y, 3, 7) < 0.18 && y % 3 !== 0; return dash ? shadeC(hex('#3a3632'), 0.9 + r() * 0.2) : shadeC(hex('#e8e4da'), 0.9 + r() * 0.12); });
  T('birch_log_top', logTop(hex('#dccb98'), hex('#e8e4da')));
  T('pine_log', (x, y, r) => shadeC(hex('#4a3420'), 0.8 + (x % 3 === 0 ? -0.15 : 0.05) + r() * 0.2));
  T('pine_log_top', logTop(hex('#a07a4c'), hex('#4a3420')));
  const OAKL = hex('#4d9a4a'), BIRL = hex('#7cad4c'), PINL = hex('#3c6e4a');
  T('oak_leaves', leafFn(OAKL, true)); T('oak_leaves_o', leafFn(OAKL, false));
  T('birch_leaves', leafFn(BIRL, true)); T('birch_leaves_o', leafFn(BIRL, false));
  T('pine_leaves', (x, y, r) => (r() < 0.22 ? T0 : shadeC(PINL, (x + y) % 3 === 0 ? 0.65 : 0.8 + r() * 0.4)));
  T('pine_leaves_o', (x, y, r) => shadeC(PINL, r() < 0.22 ? 0.4 : (x + y) % 3 === 0 ? 0.65 : 0.8 + r() * 0.4));
  T('oak_planks', plankFn(OAK)); T('birch_planks', plankFn(BIRCH)); T('pine_planks', plankFn(PINE));
  T('bedrock', (x, y, r) => { const v = r(); return shadeC(hex('#565656'), v < 0.3 ? 0.45 : v > 0.8 ? 1.35 : 0.9); });
  T('coal_ore', oreFn('#262626', 5)); T('iron_ore', oreFn('#d6a98a', 6)); T('gold_ore', oreFn('#f6dc3c', 7)); T('diamond_ore', oreFn('#58e6ee', 8));
  T('snow', noisy(SNOW, 0.05));
  T('snow_side', (x, y, r) => (y < 4 + (r() < 0.4 ? 1 : 0) ? shadeC(SNOW, 0.95 + r() * 0.05) : dirtFn(x, y, r)));
  T('cactus_side', (x, y, r) => (x % 5 === 2 && y % 4 === 1 ? hex('#e8e0b0') : shadeC(hex('#4f8a2a'), (x % 5 === 0 ? 0.78 : 1) * (0.92 + r() * 0.12))));
  T('cactus_top', (x, y, r) => shadeC(hex('#5f9a36'), x === 0 || y === 0 || x === 15 || y === 15 ? 0.75 : 0.95 + r() * 0.1));
  const grv = cellPattern(55, 14);
  T('gravel', (x, y, r) => { const c = grv(x, y); return c.edge ? shadeC(hex('#6d6560'), 0.7) : shadeC(mixC(hex('#8c8580'), hex('#7a6e62'), r() < 0.3 ? 1 : 0), c.shade); });
  const oakP = plankFn(OAK);
  T('table_top', (x, y, r) => (x === 0 || y === 0 || x === 15 || y === 15 ? shadeC(OAK, 0.6) : x === 7 || y === 7 ? shadeC(OAK, 0.7) : oakP(x, y, r)));
  const tableSide = (tools) => (x, y, r) => {
    if (y < 3) return shadeC(OAK, 0.75 + r() * 0.1);
    if (tools === 0 && ((x >= 3 && x <= 4 && y >= 5 && y <= 12) || (y === 5 && x >= 2 && x <= 6))) return hex('#555a60');
    if (tools === 0 && ((x >= 10 && x <= 11 && y >= 7 && y <= 13) || (y >= 5 && y <= 7 && x >= 8 && x <= 13))) return x >= 10 && x <= 11 && y > 7 ? shadeC(BARK, 1.1) : hex('#7a7f86');
    if (tools === 1 && ((x >= 4 && x <= 11 && y === 6) || ((x === 4 || x === 11) && y >= 6 && y <= 12))) return shadeC(BARK, 0.9);
    return oakP(x, y, r);
  };
  T('table_side', tableSide(0)); T('table_front', tableSide(1));
  const smooth = (x, y, r) => shadeC(STONE, (x === 0 || y === 0 ? 1.12 : x === 15 || y === 15 ? 0.72 : 0.95) + r() * 0.06);
  T('furnace_side', smooth);
  T('furnace_top', (x, y, r) => shadeC(STONE, x === 0 || y === 0 || x === 15 || y === 15 ? 0.7 : 1 + r() * 0.05));
  T('furnace_front', (x, y, r) => { if (x >= 4 && x <= 11 && y >= 8 && y <= 13) return y >= 12 ? hex('#3a2a20') : hex('#141414'); if (y === 3 && x >= 3 && x <= 12) return shadeC(STONE, 0.6); return smooth(x, y, r); });
  T('furnace_lit', (x, y, r) => { if (x >= 4 && x <= 11 && y >= 8 && y <= 13) return mixC(hex('#ff8a1f'), hex('#ffe066'), r()); if (y === 3 && x >= 3 && x <= 12) return shadeC(STONE, 0.6); return smooth(x, y, r); });
  T('glass', (x, y) => (x === 0 || y === 0 || x === 15 || y === 15 ? [214, 238, 244] : (x - y === 3 && x > 4 && x < 9) || (x - y === 5 && x > 8 && x < 12) ? [240, 252, 255, 200] : T0));
  T('sandstone_top', noisy(shadeC(SAND, 0.98), 0.08));
  T('sandstone_side', (x, y, r) => shadeC(SAND, y < 3 ? 1.04 : y > 12 ? 0.82 : y === 3 || y === 12 ? 0.86 : 0.95 + r() * 0.06));
  T('stonebrick', (x, y, r) => { const off = y < 8 ? 0 : 8; if (y % 8 === 7 || (x + off) % 16 === 15) return shadeC(STONE, 0.6); return shadeC(STONE, 0.97 + r() * 0.08); });
  T('bricks', (x, y, r) => { const row = y >> 2, off = row % 2 ? 4 : 0; if (y % 4 === 3 || (x + off) % 8 === 7) return hex('#c9c1b4'); return shadeC(hex('#a24a33'), 0.88 + r() * 0.2); });
  T('clay', (x, y, r) => shadeC(hex('#9fa6b6'), 0.94 + r() * 0.08 + (hash3(x >> 2, y >> 2, 1, 2) < 0.2 ? -0.05 : 0)));
  // plants
  T('tall_grass', sprite((x, y, r) => { const blade = [2, 5, 7, 10, 13].find((b) => Math.abs(x - b - Math.round((15 - y) * (b < 7 ? -0.15 : 0.15))) < 1); return blade !== undefined && y > 2 + (blade % 3) * 2 ? shadeC(GRASS_N, 0.75 + (15 - y) / 30 + r() * 0.1) : null; }));
  const flower = (petal, center) => sprite((x, y, r) => {
    if (x >= 7 && x <= 8 && y >= 8) return shadeC(hex('#3f7f2a'), 0.9 + r() * 0.2);
    if ((x === 5 || x === 6) && y === 11) return hex('#4f9a34');
    const d = Math.hypot(x - 7.5, y - 5.5);
    if (d < 1.2) return hex(center); if (d < 3.4) return shadeC(hex(petal), 0.85 + r() * 0.25);
    return null;
  });
  T('red_flower', flower('#d4322c', '#3a1a10')); T('yellow_flower', flower('#f2d23c', '#c88a1a')); T('blue_flower', flower('#4a7ae0', '#f4f0d0'));
  T('dead_bush', sprite((x, y, r) => { const twig = Math.abs(x - 7.5 - (y - 15) * 0.3) < 0.6 || Math.abs(x - 7.5 + (y - 15) * 0.45) < 0.6 || (y < 8 && Math.abs(x - 11 + y * 0.2) < 0.6); return twig && y > 2 ? shadeC(hex('#8a6236'), 0.8 + r() * 0.3) : null; }));
  const sapling = (leaf, trunk) => sprite((x, y, r) => {
    if (x >= 7 && x <= 8 && y >= 9) return shadeC(hex(trunk), 0.9 + r() * 0.2);
    const d = Math.hypot(x - 7.5, (y - 6) * 1.2);
    return d < 4.5 && r() > 0.15 ? shadeC(hex(leaf), 0.75 + r() * 0.4) : null;
  });
  T('oak_sapling', sapling('#4d8f3a', '#6a4a2a')); T('birch_sapling', sapling('#7cad4c', '#d8d4c8')); T('pine_sapling', sprite((x, y, r) => {
    if (x >= 7 && x <= 8 && y >= 11) return hex('#4a3420');
    const w = Math.floor((y - 2) / 2.2); return y >= 2 && y < 12 && Math.abs(x - 7.5) < w ? shadeC(PINL, 0.8 + r() * 0.35) : null;
  }));
  T('torch', sprite((x, y, r) => {
    if (x < 7 || x > 8) return null;
    if (y >= 6 && y <= 8) return y === 6 ? hex('#fff3a0') : mixC(hex('#ffb030'), hex('#ffe070'), r());
    if (y >= 9) return shadeC(hex('#7a5530'), 0.85 + r() * 0.25);
    return null;
  }));
  T('lantern', sprite((x, y, r) => {
    if (x < 5 || x > 10) return null;
    if (y >= 5 && y <= 6) return x >= 7 && x <= 8 ? hex('#3a3a40') : null;
    if (y === 7 || y === 15 || x === 5 || x === 10) return y >= 7 ? hex('#33333a') : null;
    if (y >= 8 && y <= 14) return mixC(hex('#ffcf5a'), hex('#fff2b0'), r() * 0.6);
    return null;
  }));
  const CHEST = hex('#9b6b32');
  T('chest_top', (x, y, r) => (x === 0 || y === 0 || x === 15 || y === 15 ? shadeC(CHEST, 0.55) : shadeC(CHEST, 0.9 + r() * 0.12 - (y % 5 === 0 ? 0.12 : 0))));
  T('chest_side', (x, y, r) => (x === 0 || x === 15 || y === 15 || y === 2 ? shadeC(CHEST, 0.55) : y === 6 ? shadeC(CHEST, 0.5) : shadeC(CHEST, 0.9 + r() * 0.12)));
  T('chest_front', (x, y, r) => { if (x >= 7 && x <= 8 && y >= 5 && y <= 8) return hex('#d6d0c0'); return x === 0 || x === 15 || y === 15 || y === 2 ? shadeC(CHEST, 0.55) : y === 6 ? shadeC(CHEST, 0.5) : shadeC(CHEST, 0.9 + r() * 0.12); });
  T('bed_top', (x, y, r) => (y < 5 ? shadeC(hex('#ece6da'), 0.92 + r() * 0.08) : shadeC(hex('#b73a32'), (x + y) % 4 === 0 ? 0.85 : 0.95 + r() * 0.1)));
  T('bed_side', (x, y, r) => (y < 7 ? T0 : y < 12 ? shadeC(hex('#b73a32'), 0.9 + r() * 0.1) : shadeC(OAK, 0.8 + r() * 0.15)));
  const wool = (c) => (x, y, r) => shadeC(hex(c), 0.86 + r() * 0.16 + ((x + y * 3) % 7 === 0 ? -0.06 : 0));
  T('wool_white', wool('#e8e6e0')); T('wool_red', wool('#b5332c')); T('wool_yellow', wool('#e6c22e')); T('wool_blue', wool('#3756a8'));
  T('farmland', (x, y, r) => shadeC(hex('#5a3c22'), (y % 4 === 0 ? 0.7 : 0.95) + r() * 0.12));
  for (let s = 0; s < 4; s++) {
    const col = [hex('#4caa30'), hex('#6aa630'), hex('#a8a436'), hex('#d8b450')][s], hgt = [5, 9, 12, 14][s];
    T('wheat' + s, sprite((x, y, r) => {
      const stalk = x % 4 === 1 || x % 4 === 2;
      if (!stalk || y < 16 - hgt) return null;
      return shadeC(y < 16 - hgt + 3 && s === 3 ? hex('#e8c860') : col, 0.8 + r() * 0.3);
    }));
  }
  T('hay_top', (x, y, r) => shadeC(hex('#c9a43a'), (Math.hypot(x - 7.5, y - 7.5) | 0) % 3 === 0 ? 0.8 : 0.95 + r() * 0.12));
  T('hay_side', (x, y, r) => (y === 3 || y === 12 ? shadeC(hex('#7a5a1e'), 1) : shadeC(hex('#c9a43a'), (x % 3 === 0 ? 0.85 : 1) + r() * 0.1)));
  const metal = (c) => (x, y, r) => shadeC(hex(c), x === 0 || y === 0 ? 1.18 : x === 15 || y === 15 ? 0.7 : (x + y) % 9 === 0 ? 1.1 : 0.95 + r() * 0.05);
  T('iron_block', metal('#d8d8d8')); T('gold_block', metal('#f3cf3a')); T('diamond_block', metal('#5fe0dc'));
  // ladder: two rails and rungs, see-through between
  T('ladder', sprite((x, y, r) => {
    if (x === 2 || x === 3 || x === 12 || x === 13) return shadeC(OAK, (x === 2 || x === 12 ? 0.75 : 0.9) + r() * 0.1);
    if (x > 3 && x < 12 && (y % 4 === 1 || y % 4 === 2)) return shadeC(OAK, (y % 4 === 1 ? 1.02 : 0.8) + r() * 0.08);
    return null;
  }));
  // door: framed planks, a small window in the top half, a handle on the bottom half
  const doorFn = (top) => (x, y, r) => {
    if (x === 0 || x === 15 || (top && y === 0) || (!top && y === 15)) return shadeC(OAK, 0.6);
    if (top && x >= 4 && x <= 11 && y >= 3 && y <= 10) return x === 7 || x === 8 || y === 6 || y === 7 ? shadeC(OAK, 0.62) : T0;
    if (!top && x === 12 && (y === 3 || y === 4)) return hex('#3a3a40');
    const board = x >> 2;
    return shadeC(OAK, (x % 4 === 0 ? 0.74 : 0.9) + Math.sin(y * 0.8 + board * 2) * 0.03 + r() * 0.07);
  };
  T('door_bottom', doorFn(false)); T('door_top', doorFn(true));

  paintHD(ctx);

  // cracks: stage k shows the first fraction of a fixed random walk
  const cr = mulberry32(4242), crackPts = [];
  for (let s = 0; s < 6; s++) { let x = 7 + Math.floor(cr() * 3) - 1, y = 7 + Math.floor(cr() * 3) - 1; for (let i = 0; i < 14; i++) { crackPts.push([x, y]); x = clamp(x + Math.round(cr() * 2 - 1), 0, 15); y = clamp(y + Math.round(cr() * 2 - 1), 0, 15); } }
  for (let k = 0; k < 10; k++) {
    const set = new Set(crackPts.slice(0, Math.ceil(((k + 1) / 10) * crackPts.length)).map((p) => p[0] + p[1] * 16));
    paintTile(ctx, CRACK_BASE + k, (x, y) => (set.has(x + y * 16) ? [20, 20, 20, 210] : T0), 1);
  }
  // white particle / generic tile at CRACK_BASE + 10
  paintTile(ctx, CRACK_BASE + 10, () => [255, 255, 255, 255], 1);
  let t = ITEM_TILE_BASE;
  for (const id of Object.keys(ITEMS).map(Number)) { ITEM_TILE[id] = t; drawItemTile(ctx, t, id); t++; }
  return cv;
}
const WHITE_TILE = CRACK_BASE + 10;

// ── item pixel art (16 rows of 16 chars; auto outline) ──
const TOOL_ART = {
  pickaxe: ['', '....mmmmmmmm', '..mmddddddddmm', '.md....hh....dm', '.m.....hh.....m', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh'],
  axe: ['', '.......hhmmm', '.......hhmddm', '.......hhmdddm', '.......hhmddm', '.......hhmm', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh'],
  shovel: ['', '......mmmm', '.....mddddm', '.....mddddm', '.....mddddm', '......mddm', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh'],
  sword: ['.......mm', '......mddm', '......mddm', '......mddm', '......mddm', '......mddm', '......mddm', '......mddm', '......mddm', '....gggggggg', '.......hh', '.......hh', '.......hh', '......gggg'],
  hoe: ['', '.......hhmmmm', '.......hhdddm', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh', '.......hh'],
};
const TIER_COL = [null, ['#c99d5c', '#9a7040'], ['#a9a9a9', '#7c7c7c'], ['#f2f2f2', '#c4c4c4'], ['#9bf8f0', '#33cfc8'], ['#9ee8ff', '#6a48d8']];
const ARMOR_COL = [['#b07444', '#7a4a26'], ['#ececec', '#a8a8a8'], ['#8ff7ef', '#2fbdb6'], ['#a4ecff', '#6a48d8']];
function shapeArt(fn) { const rows = []; for (let y = 0; y < 16; y++) { let s = ''; for (let x = 0; x < 16; x++) s += fn(x, y) || '.'; rows.push(s); } return rows; }
function ingotFn(x, y) { if (y === 6 && x >= 4 && x <= 11) return 'l'; if (y >= 7 && y <= 9 && x >= 3 && x <= 12) return 'm'; if (y === 10 && x >= 3 && x <= 12) return 'd'; return ''; }
function chopFn(x, y) { const d = Math.hypot((x - 8) * 0.85, y - 7.5); if (x <= 3 && y >= 10 && y <= 12) return 'b'; if (d < 5.6) return d > 4.4 ? 'f' : 'm'; return ''; }
function bucketFn(fill) { return (x, y) => { if (y === 4 && x >= 3 && x <= 12) return 'd'; if (y >= 5 && y <= 13 && x >= 3 + ((y - 5) >> 2) && x <= 12 - ((y - 5) >> 2)) return fill && y <= 6 && x > 3 && x < 12 ? 'f' : (x === 3 + ((y - 5) >> 2) || x === 12 - ((y - 5) >> 2) || y === 13) ? 'd' : 'm'; if (y >= 1 && y <= 3 && (x === 4 || x === 11)) return 'd'; if (y === 1 && x > 4 && x < 11) return 'd'; return ''; }; }
const ARMOR_ART = [
  (x, y) => (y >= 3 && y <= 9 && x >= 3 && x <= 12 && !(y >= 7 && x >= 5 && x <= 10) ? (y === 3 || x === 3 || x === 12 ? 'd' : 'm') : ''),
  (x, y) => ((y >= 2 && y <= 5 && x >= 2 && x <= 13 && !(y <= 3 && x >= 6 && x <= 9)) || (y >= 6 && y <= 13 && x >= 4 && x <= 11) ? (y === 13 || x === 4 || x === 11 ? 'd' : 'm') : ''),
  (x, y) => ((y >= 2 && y <= 4 && x >= 4 && x <= 11) || (y >= 5 && y <= 13 && ((x >= 4 && x <= 7) || (x >= 8 && x <= 11))) ? (y === 2 || x === 7 || x === 8 ? 'd' : 'm') : ''),
  (x, y) => (y >= 8 && y <= 13 && ((x >= 2 && x <= 6) || (x >= 9 && x <= 13)) && !(y < 11 && (x === 2 || x === 13)) ? (y === 13 ? 'd' : 'm') : ''),
];
const ITEM_ART = {
  [I.STICK]: { rows: shapeArt((x, y) => (y >= 2 && y <= 13 && (x === 15 - y || x === 16 - y) ? 'h' : '')), pal: { h: '#8a6236' } },
  [I.COAL]: { rows: shapeArt((x, y) => (Math.hypot(x - 7.5, y - 8) < 5.2 ? (hash3(x, y, 0, 3) < 0.25 ? 'l' : 'm') : '')), pal: { m: '#262626', l: '#5a5a5a' } },
  [I.IRON]: { rows: shapeArt(ingotFn), pal: { l: '#ffffff', m: '#d9d9d9', d: '#a3a3a3' } },
  [I.GOLD]: { rows: shapeArt(ingotFn), pal: { l: '#fff6b0', m: '#f5d43a', d: '#c79a16' } },
  [I.BRICK]: { rows: shapeArt(ingotFn), pal: { l: '#d07050', m: '#b04a30', d: '#7a2e1c' } },
  [I.DIAMOND]: { rows: shapeArt((x, y) => (Math.abs(x - 7.5) + Math.abs(y - 7.5) * 1.15 < 6 ? (x + y < 14 ? 'l' : 'm') : '')), pal: { l: '#b6fff9', m: '#3cd6d0' } },
  [I.CLAY_BALL]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 7.5, y - 8); return d < 4.5 ? (d < 2 && x < 8 ? 'l' : 'm') : ''; }), pal: { m: '#9aa2b4', l: '#c4cad6' } },
  [I.SEEDS]: { rows: shapeArt((x, y) => (hash3(x, y, 4, 4) < 0.16 && Math.hypot(x - 7.5, y - 8) < 5.5 ? 'm' : '')), pal: { m: '#5f8a2a' } },
  [I.WHEAT]: { rows: shapeArt((x, y) => (y >= 2 && y <= 13 && Math.abs(x - 7.5 - (y - 8) * (x < 8 ? 0.35 : -0.35)) < 1.2 ? (y < 7 ? 'l' : 'm') : '')), pal: { l: '#ecc860', m: '#b89434' } },
  [I.BREAD]: { rows: shapeArt((x, y) => { const d = Math.hypot((x - 7.5) * 0.55, y - 8.5); return d < 3.2 ? (y < 8 ? 'l' : 'm') : ''; }), pal: { l: '#e2a856', m: '#b5772e' } },
  [I.PORK]: { rows: shapeArt(chopFn), pal: { m: '#ef8c8c', f: '#f8d8c8', b: '#f0f0e0' } },
  [I.COOKED_PORK]: { rows: shapeArt(chopFn), pal: { m: '#a85a24', f: '#e2b47a', b: '#f0f0e0' } },
  [I.BEEF]: { rows: shapeArt(chopFn), pal: { m: '#c8382e', f: '#f0b0a0', b: '#f0f0e0' } },
  [I.STEAK]: { rows: shapeArt(chopFn), pal: { m: '#7a4020', f: '#b06a3a', b: '#f0f0e0' } },
  [I.MUTTON]: { rows: shapeArt(chopFn), pal: { m: '#d4505a', f: '#f4d8d0', b: '#f0f0e0' } },
  [I.COOKED_MUTTON]: { rows: shapeArt(chopFn), pal: { m: '#8a4a2c', f: '#d4a070', b: '#f0f0e0' } },
  [I.FLESH]: { rows: shapeArt((x, y) => (Math.hypot((x - 7.5) * 0.8, y - 8) < 5.5 - hash3(x, y, 1, 9) * 1.5 ? (hash3(x, y, 2, 9) < 0.3 ? 'd' : 'm') : '')), pal: { m: '#7c8a3c', d: '#8a4a32' } },
  [I.APPLE]: { rows: shapeArt((x, y) => { if (x === 8 && y >= 2 && y <= 4) return 'h'; if (y === 3 && (x === 9 || x === 10)) return 'g'; const d = Math.hypot(x - 7.5, (y - 9) * 1.1); return d < 5 ? (d < 2.5 && x < 7 && y < 9 ? 'l' : 'm') : ''; }), pal: { m: '#d6262a', l: '#ff8080', h: '#6a4a24', g: '#4caa30' } },
  [I.LEATHER]: { rows: shapeArt((x, y) => (x >= 3 && x <= 12 && y >= 3 && y <= 12 && !((x === 3 || x === 12) && (y === 3 || y === 12)) ? (hash3(x, y, 5, 5) < 0.2 ? 'd' : 'm') : '')), pal: { m: '#a0673a', d: '#7a4a26' } },
  [I.STRING]: { rows: shapeArt((x, y) => (Math.abs(y - 8 - Math.sin(x * 0.9) * 3) < 0.7 && x >= 2 && x <= 13 ? 'm' : '')), pal: { m: '#f0f0f0' } },
  [I.BUCKET]: { rows: shapeArt(bucketFn(false)), pal: { m: '#c8c8c8', d: '#7a7a7a' } },
  [I.WATER_BUCKET]: { rows: shapeArt(bucketFn(true)), pal: { m: '#c8c8c8', d: '#7a7a7a', f: '#3a74d8' } },
  [I.LAVA_BUCKET]: { rows: shapeArt(bucketFn(true)), pal: { m: '#c8c8c8', d: '#7a7a7a', f: '#ff8a1f' } },
  [I.SHEARS]: { rows: shapeArt((x, y) => { if (Math.abs(x - y) < 1 && x >= 3 && x <= 9) return 'm'; if (Math.abs(x + y - 15) < 1 && x >= 6 && x <= 12) return 'm'; if (Math.hypot(x - 11, y - 11) < 2.2 || Math.hypot(x - 4, y - 11) < 2.2) return 'h'; return ''; }), pal: { m: '#d8d8d8', h: '#b03a2a' } },
  [I.RED_DYE]: { rows: shapeArt((x, y) => (y >= 9 && Math.abs(x - 7.5) < (y - 7) * 1.2 && y <= 13 ? 'm' : '')), pal: { m: '#c8322c' } },
  [I.YELLOW_DYE]: { rows: shapeArt((x, y) => (y >= 9 && Math.abs(x - 7.5) < (y - 7) * 1.2 && y <= 13 ? 'm' : '')), pal: { m: '#ecc52e' } },
  [I.DOOR]: { rows: shapeArt((x, y) => { if (x < 4 || x > 11 || y < 1 || y > 14) return ''; if (x === 4 || x === 11 || y === 1 || y === 14 || y === 8) return 'd'; if (y >= 3 && y <= 6 && x >= 6 && x <= 9) return 'w'; if (x === 10 && y === 10) return 'k'; return 'm'; }), pal: { m: '#a8834f', d: '#6e5130', w: '#bfe2ee', k: '#3a3a40' } },
  [I.AMBER]: { rows: shapeArt((x, y) => { const d = Math.hypot((x - 7.5) * 1.15, y - 8); if (d >= 5.4) return ''; return d < 2 && x < 8 && y < 8 ? 'l' : (x + y) % 5 === 0 && d < 4 ? 'h' : 'm'; }), pal: { m: '#e3901e', l: '#ffe2a0', h: '#f4b440' } },
  [I.BONE]: { rows: shapeArt((x, y) => { const k = x - (15 - y); if (Math.abs(k) <= 0 && y > 3 && y < 12) return 'm'; if ((Math.hypot(x - 4, y - 11) < 1.6) || (Math.hypot(x - 2.6, y - 12.4) < 1.4) || (Math.hypot(x - 11, y - 4) < 1.6) || (Math.hypot(x - 12.4, y - 2.6) < 1.4)) return 'l'; return Math.abs(k) <= 1 && y > 3 && y < 12 ? 'm' : ''; }), pal: { m: '#e8e2cc', l: '#f6f2e2' } },
  [I.BONE_MEAL]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 7.5, (y - 9) * 1.3); return d < 5 && hash3(x, y, 11, 3) < 0.75 ? (d < 2.5 ? 'l' : 'm') : ''; }), pal: { m: '#d8d4c4', l: '#f4f2ea' } },
  [I.ARROW]: { rows: shapeArt((x, y) => { if (x === 15 - y && y > 2 && y < 13) return 'h'; if ((x === 12 && y <= 4 && y >= 1) || (y === 3 && x >= 11 && x <= 14) || (x === 13 && y === 2)) return 'm'; if ((x <= 4 && y >= 11 && (x + y === 15 || x + y === 16)) || (x === 2 && y === 12) || (x === 3 && y === 13)) return 'f'; return ''; }), pal: { h: '#8a6236', m: '#c8c8cc', f: '#e8e8e0' } },
  [I.BOW]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 2, y - 13); if (d > 10.2 && d < 11.8 && x >= 1 && y <= 14) return 'h'; return Math.abs(x - y) < 0.6 && x >= 3 && x <= 12 ? 's' : ''; }), pal: { h: '#8a6236', s: '#e8e8e0' } },
  [I.SLIMEBALL]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 7.5, y - 8); return d < 4.6 ? (d < 1.8 && x < 8 && y < 8 ? 'l' : 'm') : ''; }), pal: { m: '#6cc04a', l: '#c4f0a8' } },
  [I.EMBER_SHARD]: { rows: shapeArt((x, y) => { const k = Math.abs(x - 7.5) + Math.abs(y - 8) * 0.6; return k < 4.2 && Math.abs(x - y * 0.4 - 4.3) < 3 ? (k < 1.6 ? 'l' : 'm') : ''; }), pal: { m: '#e8641e', l: '#ffd27a' } },
  [I.EMBER_STRIKER]: { rows: shapeArt((x, y) => { if (y >= 3 && y <= 6 && x >= 3 && x <= 8) return 'm'; if (y >= 9 && y <= 12 && x >= 8 && x <= 12) return 'c'; if ((x === 9 && y === 7) || (x === 10 && y === 6)) return 'f'; return ''; }), pal: { m: '#c8c8cc', c: '#2a2a2a', f: '#ffb040' } },
  [I.RIFT_KEY]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 5, y - 5); if (d < 3.6 && d > 1.6) return 'm'; if (x - y === 0 && x >= 7 && x <= 13) return 'm'; if ((x === 11 && y === 13) || (x === 13 && y === 11) || (x === 12 && y === 13)) return 'm'; if (d <= 1.6) return 'g'; return ''; }), pal: { m: '#e8641e', g: '#8ff7ef' } },
  [I.STORM_PLUME]: { rows: shapeArt((x, y) => { const a = (x - y + 13) / 2, d = x + y - 15 + (a - 6) * (a - 6) * 0.06; return a < 0 || a > 13 ? '' : Math.abs(d) < 0.8 ? 'q' : a > 3 && Math.abs(d) < Math.min(4.4, (a - 2) * 1.3, (13.6 - a) * 1.6) ? (a > 11 ? 't' : d < 0 ? 'l' : 'd') : ''; }), pal: { q: '#d8ccaa', t: '#c2b48e', l: '#6f93b0', d: '#3f5a78' } },
  [I.CRYSTAL_SHARD]: { rows: shapeArt((x, y) => (Math.abs(x - 7.5) * 2 + Math.abs(y - 8) * 0.7 < 5 + (y < 8 ? 0 : 1) ? (x < 8 ? 'l' : 'm') : '')), pal: { m: '#9a78ff', l: '#e2d8ff' } },
  [I.SKYFRUIT]: { rows: shapeArt((x, y) => { if (x === 8 && y >= 2 && y <= 4) return 'h'; const d = Math.hypot(x - 7.5, (y - 9) * 1.05); return d < 4.8 ? (d < 2 && x < 7 ? 'l' : 'm') : ''; }), pal: { m: '#8c4ad6', l: '#e0b8ff', h: '#6a4a24' } },
  [I.ROASTED_GLOWCAP]: { rows: shapeArt((x, y) => { if (y >= 4 && y <= 8 && Math.abs(x - 7.5) < 5 - (y - 4) * 0.2) return y < 6 ? 'l' : 'm'; if (y > 8 && y <= 13 && Math.abs(x - 7.5) < 1.5) return 's'; return ''; }), pal: { m: '#b0602a', l: '#e8a050', s: '#c8a888' } },
  [I.RAW_AETHER]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 7.5, (y - 8) * 1.1) + hash3(x >> 1, y >> 1, 6, 9) * 1.4; return d < 5.4 ? (d < 2.2 ? 'l' : (x + y) % 4 === 0 ? 'd' : 'm') : ''; }), pal: { m: '#7fcfe8', d: '#5a3cb8', l: '#dcfaff' } },
  [I.AETHER_INGOT]: { rows: shapeArt(ingotFn), pal: { l: '#e0fbff', m: '#8fd8f4', d: '#6a48d8' } },
  [I.EMBER_EFFIGY]: { rows: shapeArt((x, y) => { if (y >= 12 && y <= 13 && x >= 4 && x <= 11) return 'b'; if (Math.hypot(x - 7.5, y - 4.5) < 3) return (x === 6 || x === 9) && y === 4 ? 'e' : 'm'; if (y > 6 && y < 12 && Math.abs(x - 7.5) < 2.4 - (y - 7) * 0.1) return 'm'; if ((x === 4 || x === 11) && y >= 1 && y <= 3) return 'g'; return ''; }), pal: { m: '#3a2a26', b: '#80301e', e: '#ffd060', g: '#f2c63a' } },
  [I.TYRANT_HEART]: { rows: shapeArt((x, y) => { const d = Math.hypot(x - 7.5, (y - 8) * 1.1); if (d >= 5.6) return ''; return d < 2.2 ? 'l' : (x * 3 + y) % 5 === 0 ? 'c' : 'm'; }), pal: { m: '#5a1c12', c: '#ff8a2a', l: '#ffe08a' } },
  [I.WYRM_SCALE]: { rows: shapeArt((x, y) => { const k = Math.abs(x - 7.5) + (y - 3) * 0.55; if (y < 3 || y > 13 || k > 5.2) return ''; return y < 6 ? 'l' : (x + y) % 3 === 0 ? 'd' : 'm'; }), pal: { m: '#6a3ab8', d: '#3e2078', l: '#c8a8ff' } },
  [I.SKATEBOARD]: { rows: shapeArt((x, y) => { if (y === 7 && x >= 2 && x <= 13) return 'g'; if (y === 8 && x >= 2 && x <= 13) return 'd'; if ((y === 6 && (x === 1 || x === 14)) || (y === 7 && (x === 1 || x === 14))) return 'd'; if (y === 9 && (x === 4 || x === 11)) return 't'; if (y >= 10 && y <= 11 && (x === 3 || x === 4 || x === 11 || x === 12)) return 'w'; return ''; }), pal: { g: '#3a3a3e', d: '#d0703a', t: '#b8b8c0', w: '#f0e6c8' } },
  [I.SIDEARM]: { rows: shapeArt((x, y) => { if (y >= 5 && y <= 6 && x >= 2 && x <= 13) return y === 5 ? 'l' : 'm'; if (y === 7 && x >= 3 && x <= 12) return 'm'; if (y >= 8 && y <= 12 && x >= 9 + (y - 8) * 0.3 && x <= 12 + (y - 8) * 0.3) return 'g'; if (y === 8 && x >= 6 && x <= 8) return 'd'; if (y === 4 && (x === 3 || x === 12)) return 'd'; return ''; }), pal: { m: '#3a3e44', l: '#6a7078', g: '#24262a', d: '#1a1c1e' } },
  [I.REPEATER]: { rows: shapeArt((x, y) => { if (y === 6 && x >= 0 && x <= 15) return x < 5 ? 'm' : 'l'; if (y === 7 && x >= 3 && x <= 15) return 'm'; if (y === 5 && x >= 7 && x <= 10) return 'd'; if (y >= 8 && y <= 9 && x >= 12 && x <= 15) return 'w'; if (y >= 8 && y <= 12 && x >= 7 && x <= 8) return 'g'; if (y >= 8 && y <= 10 && x === 10) return 'g'; return ''; }), pal: { m: '#3a3e44', l: '#565c64', d: '#1a1c1e', w: '#5a4a3a', g: '#24262a' } },
  [I.SCATTERGUN]: { rows: shapeArt((x, y) => { if (y === 6 && x >= 0 && x <= 11) return 'm'; if (y === 7 && x >= 1 && x <= 11) return x >= 3 && x <= 6 ? 'p' : 'm'; if (y >= 6 && y <= 8 && x >= 11 && x <= 15) return 'w'; if (y === 9 && x >= 13 && x <= 15) return 'w'; if (y === 8 && x >= 9 && x <= 10) return 'g'; return ''; }), pal: { m: '#3a3e44', p: '#7a5230', w: '#8a5e36', g: '#24262a' } },
  [I.ROUNDS]: { rows: shapeArt((x, y) => { for (const cx of [4, 8, 12]) { if (x >= cx - 1 && x <= cx && y >= 5 && y <= 12) return y <= 6 ? 'c' : 'b'; } return ''; }), pal: { c: '#b87333', b: '#e0b040' } },
  [I.SHELLS]: { rows: shapeArt((x, y) => { for (const cx of [5, 10]) { if (x >= cx - 1 && x <= cx + 1 && y >= 4 && y <= 12) return y >= 10 ? 'b' : 'r'; } return ''; }), pal: { r: '#b8302a', b: '#d8b040' } },
  [I.SCOPE]: { rows: shapeArt((x, y) => { if (y >= 6 && y <= 9 && x >= 3 && x <= 12) return x === 3 ? 'g' : 'm'; if (y === 10 && (x === 5 || x === 10)) return 'd'; if (y >= 5 && y <= 10 && (x === 2 || x === 13)) return 'd'; return ''; }), pal: { m: '#2e3135', d: '#1a1c1e', g: '#8ff7ef' } },
  [I.EXT_MAG]: { rows: shapeArt((x, y) => (x >= 6 && x <= 9 && y >= 2 && y <= 14 && !(y > 10 && x === 6) ? (x === 6 ? 'l' : y % 4 === 0 ? 'd' : 'm') : '')), pal: { m: '#3b3f45', l: '#5c626a', d: '#2a2d31' } },
  [I.SUPPRESSOR]: { rows: shapeArt((x, y) => (y >= 6 && y <= 9 && x >= 2 && x <= 13 ? (y === 6 ? 'l' : x % 3 === 0 ? 'd' : 'm') : '')), pal: { m: '#2e3135', l: '#4a4e54', d: '#1f2124' } },
  [I.FOREGRIP]: { rows: shapeArt((x, y) => { if (y >= 3 && y <= 5 && x >= 4 && x <= 11) return 'd'; if (x >= 6 && x <= 9 && y >= 6 && y <= 13) return x === 6 ? 'l' : 'm'; return ''; }), pal: { m: '#2e3135', l: '#4a4e54', d: '#1f2124' } },
  [I.SATCHEL]: { rows: shapeArt((x, y) => { if (y >= 2 && y <= 4 && (x === 5 || x === 10)) return 's'; if (y === 2 && x > 5 && x < 10) return 's'; if (y >= 5 && y <= 13 && x >= 3 && x <= 12) { if (y <= 8 && x >= 4 && x <= 11) return y === 8 ? 'd' : 'f'; if (y === 9 && (x === 7 || x === 8)) return 'b'; return x === 3 || x === 12 || y === 13 ? 'd' : 'm'; } return ''; }), pal: { m: '#9a6236', d: '#6e4222', f: '#b47844', s: '#e8e0cc', b: '#d8b04a' } },
  [I.IRON_SATCHEL]: { rows: shapeArt((x, y) => { if (y >= 2 && y <= 4 && (x === 5 || x === 10)) return 'i'; if (y === 2 && x > 5 && x < 10) return 'i'; if (y >= 5 && y <= 13 && x >= 3 && x <= 12) { if ((x === 4 || x === 11) && y >= 6 && y <= 12) return 'i'; if (y <= 8 && x >= 4 && x <= 11) return y === 8 ? 'd' : 'f'; if (y === 9 && (x === 7 || x === 8)) return 'l'; return x === 3 || x === 12 || y === 13 ? 'd' : 'm'; } return ''; }), pal: { m: '#7a5030', d: '#4e321c', f: '#94603a', i: '#c8c8cc', l: '#f0f0f2' } },
  [I.IRON_DUST]: { rows: shapeArt((x, y) => { const d = Math.hypot((x - 7.5) * 0.8, y - 10); if (d < 4.6 && y <= 13) return hash3(x, y, 9, 61) < 0.3 ? 'l' : d > 3.6 ? 'd' : 'm'; return ''; }), pal: { m: '#b8a89a', d: '#8a7c70', l: '#e4dcd4' } },
  [I.GOLD_DUST]: { rows: shapeArt((x, y) => { const d = Math.hypot((x - 7.5) * 0.8, y - 10); if (d < 4.6 && y <= 13) return hash3(x, y, 9, 62) < 0.3 ? 'l' : d > 3.6 ? 'd' : 'm'; return ''; }), pal: { m: '#e8c04a', d: '#b8902a', l: '#fff0a0' } },
  [I.BLUE_DYE]: { rows: shapeArt((x, y) => (y >= 9 && Math.abs(x - 7.5) < (y - 7) * 1.2 && y <= 13 ? 'm' : '')), pal: { m: '#3a62c8' } },
};
function drawItemTile(ctx, tile, id) {
  const info = ITEMS[id];
  let rows, pal;
  if (info.tool && TOOL_ART[info.tool.type]) {
    rows = TOOL_ART[info.tool.type]; const [m, d] = TIER_COL[info.tool.tier];
    pal = { m, d, h: '#7a5530', g: info.tool.tier === 1 ? '#5a3c20' : '#404040' };
  } else if (info.armor) {
    rows = shapeArt(ARMOR_ART[info.armor.slot]); const [m, d] = ARMOR_COL[info.armor.mat]; pal = { m, d };
  } else ({ rows, pal } = ITEM_ART[id]);
  const filled = (x, y) => y >= 0 && y < 16 && x >= 0 && x < 16 && rows[y] && rows[y][x] && rows[y][x] !== '.';
  const base = (x, y) => hex(pal[rows[y][x]]);
  const metal = info.tool || info.armor || [I.IRON, I.GOLD, I.BUCKET, I.WATER_BUCKET, I.LAVA_BUCKET, I.SHEARS].includes(id);
  paintTile(ctx, tile, (x, y, r) => {
    if (filled(x, y)) {
      const ch = rows[y][x];
      let c = base(x, y), k = 1;
      // bevel: light from the top left, shade toward the bottom right
      if (!filled(x - 1, y) || !filled(x, y - 1)) k *= 1.2;
      if (!filled(x + 1, y) || !filled(x, y + 1)) k *= 0.76;
      if (ch === 'h') k *= (x + y * 2) % 4 === 0 ? 0.82 : 1.04; // wood grain on handles
      else if (metal && (ch === 'm' || ch === 'd' || ch === 'l')) k *= 1.06 - ((x + y) % 7) * 0.025 + ((x + y) % 7 === 2 ? 0.12 : 0); // brushed sheen
      else k *= 0.95 + r() * 0.1;
      return shadeC(c, k);
    }
    // a rim tinted by the colour it surrounds reads better than a black outline, in icons and in 3D
    let n = null;
    for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) if (filled(x + dx, y + dy)) { const c = base(x + dx, y + dy); if (!n || c[0] + c[1] + c[2] < n[0] + n[1] + n[2]) n = c; }
    if (n) return [...shadeC(n, 0.36).map((v) => v + 8), 255];
    return T0;
  }, 1);
}

// ── UI icons (data URLs); blocks drawn as little isometric cubes ──
const ICON_CACHE = {};
function iconURL(id, atlas) {
  if (ICON_CACHE[id]) return ICON_CACHE[id];
  const cv = document.createElement('canvas'); cv.width = cv.height = 48;
  const ctx = cv.getContext('2d'); ctx.imageSmoothingEnabled = true; ctx.imageSmoothingQuality = 'high';
  const draw = (t, m, dark, c2 = ctx) => { const [sx, sy] = tileSrc(t); c2.setTransform(...m); c2.drawImage(atlas, sx, sy, TILE_PX, TILE_PX, 0, 0, 16, 16); };
  const bl = isBlockId(id) && BLOCKS[id];
  if (bl && (bl.model === 'cube' || bl.model === 'slab' || bl.model === 'chest' || bl.model === 'bed' || bl.model === 'farmland')) {
    const tx = bl.tex, k = 22 / 16, h = 11 / 16;
    const yo = bl.model === 'slab' ? 6 : bl.model === 'bed' ? 5 : 0, sideScale = bl.model === 'slab' ? 0.5 : bl.model === 'bed' ? 9 / 16 : 1;
    const face = (t, m, dark) => {
      const l = document.createElement('canvas'); l.width = l.height = 48; const c2 = l.getContext('2d'); c2.imageSmoothingEnabled = true;
      draw(t, m, dark, c2);
      if (dark) { c2.setTransform(1, 0, 0, 1, 0, 0); c2.globalCompositeOperation = 'source-atop'; c2.fillStyle = `rgba(0,0,0,${dark})`; c2.fillRect(0, 0, 48, 48); }
      ctx.drawImage(l, 0, 0);
    };
    const front = bl.facing ? tx[3] : tx[1];
    face(front, [k, h, 0, k * sideScale, 2, 13 + yo + (1 - sideScale) * 0], 0.22);
    face(tx[1], [k, -h, 0, k * sideScale, 24, 24 + yo], 0.4);
    face(tx[0], [k, h, -k, h, 24, 2 + yo], 0);
  } else {
    const t = isBlockId(id) ? (id === B.WHEAT ? TILE.wheat3 : bl.tex[0]) : ITEM_TILE[id];
    ctx.imageSmoothingEnabled = false;
    draw(t, [3, 0, 0, 3, 0, 0]);
  }
  return (ICON_CACHE[id] = cv.toDataURL());
}
function glyphURL(rows, pal, scale = 3) {
  const h = rows.length, w = rows[0].length;
  const cv = document.createElement('canvas'); cv.width = w * scale; cv.height = h * scale;
  const ctx = cv.getContext('2d');
  rows.forEach((r, y) => [...r].forEach((ch, x) => { if (pal[ch]) { ctx.fillStyle = pal[ch]; ctx.fillRect(x * scale, y * scale, scale, scale); } }));
  return cv.toDataURL();
}
const HEART_ROWS = ['.xx...xx.', 'xaax.xbbx', 'xaaaxbbbx', 'xaaaabbbx', '.xaaabbx.', '..xaabx..', '...xax...', '....x....'];
const FOOD_ROWS = ['.....xxx.', '....xaabx', '...xaabbx', '..xaaabbx', '..xaabbx.', '.xwxxxx..', 'xwwx.....', '.xx......'];
const ARMOR_ROWS = ['.xxx.xxx.', 'xaaaxbbbx', 'xaaaabbbx', '.xaaabbx.', '.xaaabbx.', '.xaaabbx.', '..xxxxx..'];
Object.assign(globalThis, { ITEM_TILE, hex, buildAtlas, tileSrc, iconURL, glyphURL, HEART_ROWS, FOOD_ROWS, ARMOR_ROWS, WHITE_TILE });
});
