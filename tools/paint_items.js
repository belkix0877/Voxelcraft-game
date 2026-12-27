// Paints original item icons into godot/assets/textures/atlas.png (64 px cells: 32 px art in the middle, 16 px
// gutters filled by extending the edge pixels). Plain node, no browser. Run from the repo root:
//   node tools/paint_items.js            paints every icon below into its tile
//   node tools/paint_items.js 153 177    paints only those tiles
//   node tools/paint_items.js --check    only reports whether each target tile is empty
// Icons (pixel art drawn in code, so it's ours and easy to tweak):
//   213 Storm Plume  a stalker's flight feather: slate blue, a pale worn tip, a sea-green eye like the bird's own
//                    (it took the place of the item's first picture, so --check says IN USE)
//   245 Lost Breath  what a beaten echo leaves behind: pale ribbons of breath, curling in cold air
//   246 Second Wind  a teardrop charm on a cord with a white spiral of breath inside
//   247 Bramble Horn a curled bone horn bound with a thorny bramble cord
//   248 Boar Tusk    a heavy curved ivory tusk, darker at the root
//   249-252 Thornhide helmet, chestplate, leggings, boots: the leather pieces' shapes (tiles 193-196) and shading,
//                    repainted as grooved bark with moss and red-brown thorns along the top
//   253 Bramble Hedge (block, drawn as a cross like tall grass): arching thorny canes, leaves and a few dark berries
//   109 Drowned Core     a fist-sized heart of sea-green light caged in black iron, with strands of weed
//   110 Warden Scale     a barnacled stone-green plate with an iridescent sheen
//   111 Warden's Lantern the lantern off the Warden's brow on its hooked bone, glowing sea-green (held in the hand)
//   112-115 Mireplate helmet, chestplate, leggings, boots: the iron pieces' shapes (197-200), repainted as silt-green
//           plates with barnacles and a pale green trim
//   116 Drowned Seal (block): the Hollow's unbreakable wall, mossy wet stone with faint green-lit carved waves; calm and
//           seamless, since it covers whole walls (16 px art doubled, like the other blocks)
//   254 Surveyor's Quill a brass-nibbed quill lying across a corner of blue drawing paper
//   128-137 the block crack overlay, ten stages: thin dark lines that branch out from near the middle toward the
//           edges, a little further each stage (16 px art doubled, like the rest of the block tiles). Replaces the old
//           random-walk blob, which read as a strange black icon up close. --check reports these as IN USE: they are.
//   139-141 the burrow finds (kept, not used): a dented brass digger's whistle on a cord, a glowcap in a stoppered jar
//           giving off a cool light, a fish carved from a river pebble
//   255 Noonglass     a thick lens in a worn brass hoop with a small handle, a little sun caught in the middle of it
//   153, 174-181, 215, 216  the foods, painted in food_icons.js
const fs = require('fs'), path = require('path'), zlib = require('zlib');
const FILE = path.join(__dirname, '..', 'godot', 'assets', 'textures', 'atlas.png');

function decode(buf) {
  let p = 8, w = 0, h = 0, idat = [];
  while (p < buf.length) {
    const len = buf.readUInt32BE(p), type = buf.toString('ascii', p + 4, p + 8), data = buf.subarray(p + 8, p + 8 + len);
    if (type === 'IHDR') {
      w = data.readUInt32BE(0); h = data.readUInt32BE(4);
      if (data[8] !== 8 || data[9] !== 6 || data[12] !== 0) throw new Error('expects 8-bit RGBA, not interlaced');
    } else if (type === 'IDAT') idat.push(data);
    p += 12 + len;
  }
  const raw = zlib.inflateSync(Buffer.concat(idat)), px = Buffer.alloc(w * h * 4), bpp = 4, stride = w * 4;
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)], src = y * (stride + 1) + 1, dst = y * stride;
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? px[dst + x - bpp] : 0, b = y > 0 ? px[dst - stride + x] : 0, c = x >= bpp && y > 0 ? px[dst - stride + x - bpp] : 0;
      let v = raw[src + x];
      if (f === 1) v += a; else if (f === 2) v += b; else if (f === 3) v += (a + b) >> 1;
      else if (f === 4) { const pp = a + b - c, pa = Math.abs(pp - a), pb = Math.abs(pp - b), pc = Math.abs(pp - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      px[dst + x] = v & 255;
    }
  }
  return { w, h, px };
}

function encode(img) {
  const { w, h, px } = img, raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) { raw[y * (w * 4 + 1)] = 0; px.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4); }
  const crcT = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcT[n] = c >>> 0; }
  const crc = (b) => { let c = 0xffffffff; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t, 'ascii'), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// ── the icons: each returns a 32×32 array of [r,g,b,a] or null ──
const mix = (a, b, t) => a.map((v, i) => Math.round(v + (b[i] - v) * t));
function canvas() { return Array.from({ length: 32 }, () => Array(32).fill(null)); }
function outline(c, col) {
  const out = canvas();
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    if (c[y][x]) { out[y][x] = c[y][x]; continue; }
    const n = [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => c[y + dy] && c[y + dy][x + dx]);
    if (n) out[y][x] = col;
  }
  return out;
}

// a breath hanging in cold air: pale ribbons that drift, curl over at the end and thin out, with a few motes
function lostBreath() {
  const c = canvas(), deep = [84, 150, 176, 255], pale = [214, 242, 248, 255], core = [255, 255, 255, 255];
  const best = Array.from({ length: 32 }, () => Array(32).fill(null));
  const stroke = (path, wide) => {
    for (let k = 0; k <= 240; k++) {
      const t = k / 240, [px, py] = path(t), r = wide * Math.pow(Math.sin(Math.PI * Math.min(1, 0.04 + t * 0.95)), 0.7) + 0.45;
      for (let y = Math.max(0, Math.floor(py - r - 1)); y < Math.min(32, py + r + 1); y++) for (let x = Math.max(0, Math.floor(px - r - 1)); x < Math.min(32, px + r + 1); x++) {
        const d = Math.hypot(x + 0.5 - px, y + 0.5 - py) / r;
        if (d <= 1 && (best[y][x] === null || d < best[y][x][0])) best[y][x] = [d, (y + 0.5 - py) / r, t];
      }
    }
  };
  // two ribbons drift across; the long one curls up and over at its end, the short one curls under; a wisp above
  const curl = (x0, y0, x1, r0, dir, turns) => (t) => {
    if (t < 0.5) return [x0 + (x1 - x0) * t * 2, y0 + Math.sin(t * 2 * Math.PI) * 1.1 * dir];
    const k = (t - 0.5) * 2, a = Math.PI / 2 - k * turns, r = r0 * (1 - k * 0.5);
    return [x1 + Math.cos(a) * r, y0 - dir * (r0 - Math.sin(a) * r)];
  };
  stroke(curl(2.5, 18, 20, 6.2, 1, 5.0), 1.9);
  stroke(curl(8, 23, 19.5, 3.0, -1, 4.2), 1.3);
  stroke((t) => [4.5 + t * 8.5, 12.5 - Math.sin(t * Math.PI) * 1.0], 1.0);
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    if (!best[y][x]) continue;
    const [d, up, t] = best[y][x];
    let col = mix(pale, deep, Math.max(0, Math.min(1, 0.25 + up * 0.6 + (t < 0.2 ? (0.2 - t) * 2.5 : 0))));      // lit from above, fading at its tail
    if (d < 0.45 && up < 0.2 && t > 0.18) col = mix(col, core, 0.75);
    c[y][x] = col;
  }
  const o = outline(c, [36, 78, 100, 255]);
  for (const [x, y] of [[29, 4], [8, 7], [3, 24], [29, 21]]) if (!o[y][x]) o[y][x] = [220, 250, 255, 255];
  return o;
}

function secondWind() {
  const c = canvas(), cord = [120, 86, 54, 255], gemD = [60, 120, 175, 255], gemL = [190, 230, 255, 255], swirl = [255, 255, 255, 255];
  // the cord: two strands meeting above the gem
  for (let i = 0; i <= 10; i++) { c[3 + i][6 + i] = cord; c[3 + i][25 - i] = cord; }
  c[13][15] = cord; c[13][16] = cord; c[14][15] = [170, 150, 90, 255]; c[14][16] = [170, 150, 90, 255];
  // the teardrop: round at the bottom (centre 16,22 r 7), pointed at the top (y 14)
  for (let y = 14; y < 31; y++) for (let x = 6; x < 26; x++) {
    const dx = x + 0.5 - 16, dy = y + 0.5 - 22.5;
    const inside = dy >= 0 ? dx * dx + dy * dy <= 49 : Math.abs(dx) <= 7 * (1 + dy / 8);
    if (!inside) continue;
    const t = Math.min(1, Math.max(0, (Math.hypot(dx + 2, dy + 2)) / 9));
    c[y][x] = mix(gemL, gemD, t);
  }
  // a spiral of breath inside
  for (let a = 0; a < 4.6 * Math.PI; a += 0.12) {
    const r = 0.5 + a * 0.38, x = Math.round(16 + Math.cos(a) * r * 0.9), y = Math.round(22 + Math.sin(a) * r * 0.9);
    if (c[y] && c[y][x]) c[y][x] = mix(c[y][x], swirl, 0.85);
  }
  return outline(c, [24, 50, 80, 255]);
}

function brambleHorn() {
  const c = canvas(), boneD = [176, 150, 108, 255], boneL = [236, 222, 186, 255], tip = [120, 96, 66, 255];
  // a horn curling from the wide mouth (lower left) up to a point (upper right): circles shrinking along an arc
  const N = 60;
  for (let i = 0; i <= N; i++) {
    const t = i / N, a = Math.PI * (1.05 - 0.75 * t);
    const x = 16 + Math.cos(a) * 8 + t * 4, y = 16 - Math.sin(a) * 7 + (1 - t) * 5 - t * 4, r = 4.2 * (1 - t) + 0.7;
    for (let yy = Math.floor(y - r); yy <= Math.ceil(y + r); yy++) for (let xx = Math.floor(x - r); xx <= Math.ceil(x + r); xx++) {
      if (xx < 0 || yy < 0 || xx > 31 || yy > 31) continue;
      const d = Math.hypot(xx + 0.5 - x, yy + 0.5 - y);
      if (d > r) continue;
      let col = mix(boneL, boneD, Math.min(1, (yy + 0.5 - y + r) / (2 * r)));
      if (t > 0.85) col = mix(col, tip, (t - 0.85) / 0.15);
      if (i % 9 < 1) col = mix(col, boneD, 0.5);   // growth rings
      c[yy][xx] = col;
    }
  }
  // the mouth: a dark opening at the wide end
  for (let y = 18; y < 26; y++) for (let x = 5; x < 12; x++) if (Math.hypot(x + 0.5 - 8.3, y + 0.5 - 21.6) < 2.2 && c[y][x]) c[y][x] = [70, 50, 36, 255];
  // the bramble cord: a dark green band with thorns, wound twice round the middle
  const vine = [58, 92, 44, 255], thorn = [150, 60, 48, 255];
  for (const bx of [13, 18]) for (let y = 0; y < 32; y++) for (let x = bx; x < bx + 2; x++) {
    if (c[y][x]) { c[y][x] = vine; if (!c[y - 1] || !c[y - 1][x]) { if (c[y - 2]) c[y - 2][x] = thorn; } }
  }
  return outline(c, [52, 38, 26, 255]);
}

function boarTusk() {
  const c = canvas(), root = [150, 120, 84, 255], ivory = [244, 236, 214, 255], shade = [196, 182, 150, 255];
  // a thick crescent: the root at the lower left, curving up to a sharp tip at the upper right
  const N = 70;
  for (let i = 0; i <= N; i++) {
    const t = i / N, a = Math.PI * (1.15 - 0.85 * t);
    const x = 16 + Math.cos(a) * 10, y = 20 - Math.sin(a) * 13 + t * 2, r = 3.6 * (1 - t * t) + 0.6;
    for (let yy = Math.floor(y - r); yy <= Math.ceil(y + r); yy++) for (let xx = Math.floor(x - r); xx <= Math.ceil(x + r); xx++) {
      if (xx < 0 || yy < 0 || xx > 31 || yy > 31) continue;
      const d = Math.hypot(xx + 0.5 - x, yy + 0.5 - y);
      if (d > r) continue;
      let col = mix(ivory, shade, Math.min(1, Math.max(0, (xx + 0.5 - x) / r * 0.5 + 0.5)));
      if (t < 0.18) col = mix(root, col, t / 0.18);
      c[yy][xx] = col;
    }
  }
  // a highlight along the inner curve
  for (let i = 10; i < 55; i++) {
    const t = i / N, a = Math.PI * (1.15 - 0.85 * t), x = Math.round(16 + Math.cos(a) * 10 - 1.2), y = Math.round(20 - Math.sin(a) * 13 + t * 2 - 1);
    if (c[y] && c[y][x]) c[y][x] = mix(c[y][x], [255, 255, 250, 255], 0.6);
  }
  return outline(c, [70, 56, 40, 255]);
}

// repaints a leather armour icon (same silhouette and light) as Thornhide: bark, moss, thorns
function thornhideFrom(src) {
  return () => {
    const c = canvas(), cx = (src % 16) * 64 + 16, cy = Math.floor(src / 16) * 64 + 16;
    const bark = [118, 86, 56], moss = [78, 106, 52], thorn = [178, 82, 66];
    let sum = 0, n = 0;
    const lum = (i) => 0.3 * img.px[i] + 0.59 * img.px[i + 1] + 0.11 * img.px[i + 2];
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) { const i = at(cx + x, cy + y); if (img.px[i + 3] > 0) { sum += lum(i); n++; } }
    const avg = sum / Math.max(1, n);
    let top = 32;
    for (let y = 0; y < 32 && top === 32; y++) for (let x = 0; x < 32; x++) if (img.px[at(cx + x, cy + y) + 3] > 0) { top = y; break; }
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
      const i = at(cx + x, cy + y);
      if (img.px[i + 3] === 0) continue;
      const k = Math.min(1.5, lum(i) / avg);
      let base = bark;
      const h = ((x * 73856093) ^ (y * 19349663)) >>> 0;
      if (k > 0.7 && ((x >> 2) * 2 + (y >> 2) * 3) % 5 === 0 && (h % 5) !== 0) base = moss;   // moss in patches
      if (k > 0.6 && x % 4 === 1) base = mix(base, [70, 50, 32], 0.35);                     // bark grooves
      let col = base.map((v) => Math.max(0, Math.min(255, Math.round(v * k))));
      c[y][x] = [...col, img.px[i + 3]];
    }
    // thorns poking up from the top edge
    for (let x = 1; x < 31; x++) {
      if (x % 5 !== 2) continue;
      for (let y = 0; y < 32; y++) if (c[y][x] && y <= top + 1) { if (y > 1 && !c[y - 1][x]) { c[y - 1][x] = [...thorn, 255]; if (y > 2) c[y - 2][x] = [...mix(thorn, [230, 160, 130], 0.4), 255]; } break; }
    }
    return c;
  };
}

function brambleHedge() {
  const c = canvas(), cane = [64, 84, 38, 255], caneD = [42, 56, 26, 255], thorn = [176, 72, 56, 255], leaf = [66, 108, 44, 255], leafL = [100, 144, 62, 255], berry = [58, 30, 64, 255];
  let seed = 11;
  const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };
  const put = (x, y, col, over) => { if (x >= 1 && x <= 30 && y >= 1 && y <= 31 && (over || !c[y][x])) c[y][x] = col; };
  const tips = [];
  // nine canes rooted across the bottom, each arching up and over to one side
  for (let k = 0; k < 9; k++) {
    const x0 = 3 + k * 3.1 + rnd(), side = k % 2 ? 1 : -1, h = 16 + rnd() * 12, bend = 2 + rnd() * 4;
    let last = null;
    for (let i = 0; i <= 50; i++) {
      const t = i / 50, x = Math.round(x0 + side * bend * t * t), y = Math.round(31 - h * t);
      put(x, y, t < 0.2 ? caneD : cane, true);
      if (t < 0.12) put(x + 1, y, caneD, true);
      if (i % 7 === 3) put(x + (i % 14 === 3 ? 1 : -1), y, thorn, false);
      if (i % 11 === 6) for (const [dx, dy] of [[1, 0], [2, 0], [1, -1], [2, -1], [3, -1]]) put(x + side * dx, y + dy, dy < 0 ? leafL : leaf, false);
      last = [x, y];
    }
    tips.push(last);
  }
  // berries hang at a few cane tips
  tips.forEach(([x, y], i) => { if (i % 3 === 1) for (const [dx, dy] of [[0, 1], [1, 1], [0, 2], [1, 2]]) put(x + dx, y + dy, berry, true); });
  return c;
}

// ── the crack overlay: one fixed network of thin lines, revealed outward stage by stage ──
// Each branch starts near the middle and walks outward at its own angle with a little wander; twigs fork off the
// branches part way. Stage k shows every branch up to (k+1)/10 of its length, and twigs once their fork point shows,
// so the crack spreads across the face instead of piling up in one spot.
function crackNet() {
  let seed = 4242;
  const rnd = () => { seed = (seed + 0x6d2b79f5) | 0; let t = Math.imul(seed ^ (seed >>> 15), 1 | seed); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  const walk = (x, y, ang, len) => {
    const pts = []; let lastKey = '';
    for (let i = 0; i < len * 2; i++) {
      ang += (rnd() - 0.5) * 0.35;
      x += Math.cos(ang) * 0.5; y += Math.sin(ang) * 0.5;
      const px = Math.round(x), py = Math.round(y);
      if (px < 1 || py < 1 || px > 14 || py > 14) break;   // stay off the tile's edge, so nothing smears into the gutter
      const k = px + ',' + py;
      if (k !== lastKey) { pts.push([px, py]); lastKey = k; }
    }
    return { pts, ang };
  };
  const branches = [], twigs = [];
  const n = 5, base = rnd() * Math.PI * 2;
  for (let b = 0; b < n; b++) {
    const ang = base + (b / n) * Math.PI * 2 + (rnd() - 0.5) * 0.35;
    const br = walk(7.5 + (rnd() - 0.5) * 1.5, 7.5 + (rnd() - 0.5) * 1.5, ang, 10 + rnd() * 3);
    branches.push(br.pts);
    // one or two twigs fork off this branch, partway out
    for (let t = 0; t < 1 + (rnd() < 0.5 ? 1 : 0); t++) {
      const at = Math.floor(br.pts.length * (0.35 + rnd() * 0.35));
      if (!br.pts[at]) continue;
      const side = rnd() < 0.5 ? -1 : 1;
      const tw = walk(br.pts[at][0], br.pts[at][1], ang + side * (0.7 + rnd() * 0.5), 3 + rnd() * 3);
      twigs.push({ from: at / Math.max(1, br.pts.length), pts: tw.pts });
    }
  }
  return { branches, twigs };
}
const CRACK_NET = crackNet();
function crackStage(k) {
  const f = (k + 1) / 10, on = new Set();
  // a pixel that would fill a 2x2 square is left out, so lines that cross or run side by side stay thin lines
  // instead of thickening into a solid patch (seen on the right branch in the late stages)
  const has = (x, y) => on.has(x + y * 16);
  const add = ([x, y]) => {
    for (const [dx, dy] of [[-1, -1], [0, -1], [-1, 0], [0, 0]]) {
      const ax = x + dx, ay = y + dy, sq = [[ax, ay], [ax + 1, ay], [ax, ay + 1], [ax + 1, ay + 1]];
      if (sq.every(([qx, qy]) => (qx === x && qy === y) || has(qx, qy))) return;
    }
    on.add(x + y * 16);
  };
  for (const pts of CRACK_NET.branches) pts.slice(0, Math.max(1, Math.ceil(pts.length * f))).forEach(add);
  for (const tw of CRACK_NET.twigs) {
    if (f <= tw.from) continue;
    const g = Math.min(1, (f - tw.from) / (1 - tw.from + 1e-6) * 1.4);
    tw.pts.slice(0, Math.ceil(tw.pts.length * g)).forEach(add);
  }
  return () => {
    const c = canvas(), col = [22, 20, 18, 200];
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) if (on.has((x >> 1) + (y >> 1) * 16)) c[y][x] = col;
    return c;
  };
}

// ── the Mire Warden's rewards ──
// a tiny seeded random, so every run paints the same pixels
function rng(seed) { return () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; }; }

function drownedCore() {
  const c = canvas(), iron = [44, 46, 44, 255], ironL = [92, 96, 90, 255], weed = [72, 104, 46, 255], weedD = [46, 70, 30, 255];
  const glowC = [236, 255, 228], glowE = [70, 190, 130];
  // the heart: a round glow, white at the centre fading to sea-green
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const d = Math.hypot(x + 0.5 - 16, y + 0.5 - 17);
    if (d > 9.5) continue;
    c[y][x] = [...mix(glowC, glowE, Math.min(1, Math.pow(d / 9.5, 0.8))), 255];
  }
  // the iron cage: a ring round it and four straps meeting at the top and bottom
  for (let a = 0; a < Math.PI * 2; a += 0.02) {
    const x = Math.round(16 + Math.cos(a) * 9.6 - 0.5), y = Math.round(17 + Math.sin(a) * 9.6 - 0.5);
    if (c[y]) c[y][x] = Math.sin(a) < -0.3 ? ironL : iron;
  }
  for (const k of [-0.55, 0.55]) {
    for (let y = 8; y <= 26; y++) {
      const t = (y - 17) / 9.5, x = Math.round(16 + k * 9.5 * Math.sqrt(Math.max(0, 1 - t * t)) - 0.5);
      c[y][x] = y < 13 ? ironL : iron;
    }
  }
  for (let x = 7; x <= 24; x++) c[17][x] = c[17][x] && (x < 9 || x > 22) ? iron : c[17][x];
  // a hook on top
  for (const [x, y] of [[15, 6], [16, 6], [15, 5], [16, 4], [17, 4], [18, 5]]) c[y][x] = iron;
  // weed hanging off it
  const r = rng(210);
  for (const sx of [10, 19, 22]) {
    let x = sx, y = 22 + Math.floor(r() * 3);
    for (let i = 0; i < 7 && y < 31; i++) { c[y][x] = i % 2 ? weedD : weed; y++; if (r() < 0.4) x += r() < 0.5 ? -1 : 1; }
  }
  return outline(c, [18, 24, 20, 255]);
}

function wardenScale() {
  const c = canvas(), stone = [96, 116, 98], stoneD = [58, 74, 62], barn = [214, 206, 178], barnD = [40, 42, 40];
  const r = rng(211);
  // a rounded shield-like plate, tip down
  for (let y = 3; y < 30; y++) for (let x = 4; x < 28; x++) {
    const dx = (x + 0.5 - 16) / 12, dy = (y + 0.5 - 13) / 10;
    const inside = dy < 0 ? dx * dx + dy * dy <= 1 : Math.abs(dx) <= 1 - Math.pow(dy * 10 / 16.5, 1.4);
    if (!inside) continue;
    let col = mix(stone, stoneD, Math.min(1, Math.max(0, (y - 3) / 26 + (x - 16) / 40)));
    // iridescent bands sweeping across
    const band = Math.sin((x + y * 0.6) * 0.55);
    if (band > 0.75) col = mix(col, [150, 210, 196], 0.45);
    else if (band < -0.85) col = mix(col, [150, 130, 200], 0.25);
    // growth ridges
    if ((y - 4) % 6 === 0) col = mix(col, stoneD, 0.5);
    c[y][x] = [...col.map(Math.round), 255];
  }
  // barnacles
  for (const [bx, by] of [[10, 9], [20, 12], [14, 19], [21, 20], [9, 15]]) {
    for (const [dx, dy] of [[0, 0], [1, 0], [0, 1], [1, 1]]) if (c[by + dy] && c[by + dy][bx + dx]) c[by + dy][bx + dx] = [...barn, 255];
    if (c[by] && c[by][bx]) c[by][bx] = [...barnD, 255];
  }
  return outline(c, [26, 34, 28, 255]);
}

function wardensLantern() {
  const c = canvas(), bone = [214, 200, 166, 255], boneD = [150, 134, 104, 255], iron = [44, 46, 44, 255], chain = [80, 76, 66, 255];
  // the hooked bone: up from the grip at lower left, curling over to the right
  for (let i = 0; i <= 40; i++) {
    const t = i / 40, a = Math.PI * (1.0 - 1.1 * t);
    const x = Math.round(13 + Math.cos(a) * 8 - (1 - t) * 6), y = Math.round(14 - Math.sin(a) * 9 + (1 - t) * 14);
    for (const [dx, dy] of [[0, 0], [1, 0], [0, 1]]) if (c[y + dy] && x + dx < 32 && x + dx >= 0) c[y + dy][x + dx] = dy ? boneD : bone;
  }
  // the chain from the hook's tip
  for (let y = 9; y < 15; y++) c[y][22] = chain;
  // the lantern: an iron cage round a sea-green glow
  for (let y = 15; y < 27; y++) for (let x = 17; x < 28; x++) {
    const edge = x === 17 || x === 27 || y === 15 || y === 26 || x === 22;
    if (edge) { c[y][x] = iron; continue; }
    const d = Math.hypot(x + 0.5 - 22.5, y + 0.5 - 20.5);
    c[y][x] = [...mix([240, 255, 230], [80, 200, 140], Math.min(1, d / 6)), 255];
  }
  for (const x of [18, 26]) c[14][x] = iron;
  for (let x = 19; x < 26; x++) c[14][x] = iron;
  const o = outline(c, [20, 24, 22, 255]);
  // a soft halo of light round the lantern
  for (const [x, y] of [[29, 18], [29, 22], [15, 20], [22, 28], [28, 27], [16, 27]]) if (!o[y][x]) o[y][x] = [180, 255, 200, 140];
  return o;
}

function mireplateFrom(src) {
  return () => {
    const c = canvas(), cx = (src % 16) * 64 + 16, cy = Math.floor(src / 16) * 64 + 16;
    const plate = [62, 86, 66], trim = [176, 214, 166], barn = [206, 198, 170];
    let sum = 0, n = 0;
    const lum = (i) => 0.3 * img.px[i] + 0.59 * img.px[i + 1] + 0.11 * img.px[i + 2];
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) { const i = at(cx + x, cy + y); if (img.px[i + 3] > 0) { sum += lum(i); n++; } }
    const avg = sum / Math.max(1, n);
    const solid = (x, y) => x >= 0 && y >= 0 && x < 32 && y < 32 && img.px[at(cx + x, cy + y) + 3] > 0;
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
      const i = at(cx + x, cy + y);
      if (img.px[i + 3] === 0) continue;
      const k = Math.min(1.4, lum(i) / avg);
      // the pale trim just inside the outline; barnacles here and there on the plates
      const border = !solid(x - 2, y) || !solid(x + 2, y) || !solid(x, y - 2) || !solid(x, y + 2);
      let base = plate;
      if (border && k > 0.55) { c[y][x] = [...trim, img.px[i + 3]]; continue; }   // the pale trim, the same everywhere
      const h = ((x * 73856093) ^ (y * 19349663)) >>> 0;
      if (!border && k > 0.75 && h % 29 === 0) base = barn;
      if (!border && (y % 5 === 0) && k > 0.6) base = mix(base, [44, 62, 50], 0.4);   // plate seams
      c[y][x] = [...base.map((v) => Math.max(0, Math.min(255, Math.round(v * k)))), img.px[i + 3]];
    }
    return c;
  };
}

// the Hollow's wall: wet, mossy dark stone, seamless; a faint carved wave runs across every tile at the same height so
// whole walls read as one band, with a dim green light in the grooves
function drownedSeal() {
  const c = canvas();
  const n = (x, y, s) => { const v = Math.sin(x * 12.9898 + y * 78.233 + s * 37.719) * 43758.5453; return v - Math.floor(v); };
  for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
    let col = mix([54, 62, 58], [70, 80, 74], n(x, y, 1));
    const moss = n(x >> 1, y >> 1, 2) > 0.78 || (y > 12 && n(x, y, 3) > 0.62);
    if (moss) col = mix([60, 92, 52], [78, 112, 60], n(x, y, 4));
    if (n(x, y, 5) > 0.93) col = mix(col, [150, 170, 160], 0.5);                     // wet glints
    // the carved wave (it wraps across the tile edge, so walls stay seamless)
    const wy = 7 + Math.round(Math.sin((x / 16) * Math.PI * 2) * 2);
    if (y === wy) col = mix([58, 112, 84], [74, 140, 102], n(x, y, 6));             // the groove, a dim green glow
    else if (y === wy + 1) col = mix(col, [24, 30, 26], 0.35);                         // its shadow
    const px = [...col.map(Math.round), 255];
    for (const [dx, dy] of [[0, 0], [1, 0], [0, 1], [1, 1]]) c[y * 2 + dy][x * 2 + dx] = px;
  }
  return c;
}

// a flight feather, quill at the bottom left, curling over at the tip; barbs run back from the shaft, with two splits
function stormPlume() {
  const c = canvas(), light = [112, 146, 174, 255], dark = [52, 76, 104, 255], tip = [206, 192, 156, 255], quill = [226, 214, 182, 255], eye = [120, 255, 214, 255], ring = [30, 46, 66, 255];
  // the shaft: a curve from (4,29) to (26,3)
  const P = (t) => { const u = 1 - t; return [u * u * 4 + 2 * u * t * 10 + t * t * 26, u * u * 29 + 2 * u * t * 9 + t * t * 3.5]; };
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    let best = 99, bt = 0, side = 1;
    for (let k = 0; k <= 60; k++) {
      const t = k / 60, [px, py] = P(t), d = Math.hypot(x + 0.5 - px, y + 0.5 - py);
      if (d < best) { const [qx, qy] = P(Math.min(1, t + 0.02)), [ox, oy] = P(Math.max(0, t - 0.02)); best = d; bt = t; side = (qx - ox) * (y + 0.5 - py) - (qy - oy) * (x + 0.5 - px) > 0 ? 1 : -1; }
    }
    if (best < 0.75 && bt < 0.9) { c[y][x] = bt < 0.25 ? mix(quill, [150, 132, 96, 255], 0.25) : quill; continue; }
    const wide = side > 0 ? 6.6 : 4.6, v = (bt - 0.24) / 0.76;       // broader on the trailing side
    if (v < 0) continue;
    const half = wide * Math.pow(Math.sin(Math.PI * Math.min(1, 0.12 + v * 0.86)), 0.6);
    const barb = bt + best * 0.022;                                     // barbs sweep forward as they leave the shaft
    if (best > half || (side > 0 && Math.abs(barb - 0.5) < 0.022 && best > 2.2) || (side < 0 && Math.abs(barb - 0.68) < 0.022 && best > 1.8)) continue;
    let col = mix(side > 0 ? dark : light, side > 0 ? light : [150, 180, 200, 255], 0.12 + 0.3 * (best / half));
    if (Math.floor(barb * 30) % 3 === 0) col = mix(col, ring, 0.3);
    if (v > 0.84) col = mix(col, tip, Math.min(1, (v - 0.84) * 9));
    c[y][x] = col;
  }
  const [ex, ey] = P(0.74), X = Math.round(ex), Y = Math.round(ey);
  for (let y = -3; y <= 3; y++) for (let x = -3; x <= 3; x++) { const d = Math.hypot(x, y); if (d < 3.2 && c[Y + y][X + x]) c[Y + y][X + x] = d < 1.5 ? eye : ring; }
  return outline(c, [22, 32, 48, 255]);
}

// a lump of the bog slime's jelly: green glass with its amber light still in it, a scrap of moss on top
function bogJelly() {
  const c = canvas(), deep = [40, 78, 62, 255], glass = [84, 138, 94, 255], gold = [226, 184, 86, 255], rim = [176, 214, 154, 255], moss = [96, 126, 50, 255], loam = [60, 78, 34, 255];
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const u = (x + 0.5 - 16) / 12.5, v = (y + 0.5 - 18.5) / (y < 18 ? 10 : 8.5), sag = y > 24 ? 0.12 : 0;       // round on top, sagging where it sits
    const r = Math.pow(Math.abs(u) - sag > 0 ? Math.abs(u) - sag : 0, 2.6) + Math.pow(Math.abs(v), 2.6);
    if (r > 1) continue;
    const h = Math.hypot((x + 0.5 - 17) / 7.5, (y + 0.5 - 19.5) / 6);
    let col = mix(gold, glass, Math.min(1, h * 0.95));
    col = mix(col, deep, Math.min(1, Math.max(0, r - 0.35) * 1.3));
    if (r > 0.55 && r < 0.86 && v < -0.2 && u < 0.35) col = rim;                       // the light along its shoulder
    c[y][x] = col;
  }
  for (const [x, y, k] of [[10, 14, 1], [11, 14, 1], [10, 15, 1], [22, 23, 0], [12, 23, 0], [21, 15, 0]]) if (c[y][x]) c[y][x] = k ? [236, 248, 220, 255] : rim;   // a glint, some bubbles
  const drip = [2, 4, 3, 5, 3, 2, 4, 6, 4, 3, 2, 3];
  drip.forEach((n, i) => { for (let k = 0; k < n; k++) c[7 + k + (i < 2 || i > 9 ? 1 : 0)][11 + i] = k === n - 1 ? loam : (i * 3 + k * 5) % 4 === 0 ? [128, 152, 66, 255] : moss; });
  return outline(c, [20, 36, 32, 255]);
}

// a quill with a brass nib across a sheet of blue drawing paper, a house begun on it in white line
function surveyorsQuill() {
  // a blueprint sheet with its top left corner turned over, a house half drawn on it, and the quill still drawing the floor
  const c = canvas(), paper = [50, 94, 146, 255], grid = [70, 118, 170, 255], edge = [36, 70, 114, 255], back = [28, 52, 86, 255];
  const fold = [150, 190, 226, 255], foldLo = [104, 146, 192, 255], chalk = [214, 234, 252, 255], ink = [24, 40, 66, 255];
  const X0 = 2, X1 = 22, Y0 = 9, Y1 = 28;
  for (let y = Y0; y <= Y1; y++) for (let x = X0; x <= X1; x++) {
    if (x - X0 + y - Y0 < 4) continue;                                            // the corner that is turned over
    let col = ((x - X0) % 4 === 3 || (y - Y0) % 4 === 3) ? grid : paper;
    if (x === X1 || y === Y1) col = edge;
    if (x - X0 + y - Y0 === 7 && x - X0 < 5 && y - Y0 < 5) col = mix(col, back, 0.35); // the flap's shadow
    c[y][x] = col;
  }
  for (let y = Y1 + 1; y <= Y1 + 1; y++) for (let x = X0 + 1; x <= X1 + 1; x++) c[y][x] = back;     // the sheet's thickness
  for (let y = Y0 + 1; y <= Y1; y++) c[y][X1 + 1] = back;
  for (let y = Y0; y < Y0 + 4; y++) for (let x = X0; x < X0 + 4; x++) {         // the turned-over flap lies on the sheet
    const d = x - X0 + y - Y0;
    if (d >= 4 && d <= 6) c[y][x] = d === 4 ? fold : x - X0 === 3 || y - Y0 === 3 ? foldLo : fold;
  }
  const L = (pts) => { for (const [x, y] of pts) c[y][x] = chalk; };
  L([[9, 12], [8, 13], [10, 13], [7, 14], [11, 14], [6, 15], [12, 15], [5, 16], [13, 16], [4, 17], [14, 17]]);   // the roof
  for (let y = 17; y <= 24; y++) { c[y][5] = chalk; c[y][13] = chalk; }                                   // the walls
  for (let x = 8; x <= 10; x++) c[21][x] = chalk; for (let y = 22; y <= 24; y++) { c[y][8] = chalk; c[y][10] = chalk; }   // the door
  for (const [x, y] of [[7, 19], [7, 20]]) c[y][x] = chalk; c[19][11] = chalk; c[20][11] = chalk;        // two windows
  for (let x = 4; x <= 15; x++) c[25][x] = chalk;                                                        // the floor, still being drawn
  c[25][16] = mix(chalk, paper, 0.5);
  const vane = [236, 230, 212, 255], shade = [184, 178, 164, 255], tip = [104, 140, 172, 255], shaft = [252, 248, 234, 255];
  const brass = [222, 172, 74, 255], dark = [134, 92, 32, 255];
  const P = (t) => { const u = 1 - t; return [u * u * 16.5 + 2 * u * t * 21 + t * t * 29.5, u * u * 25.5 + 2 * u * t * 11 + t * t * 1.5]; };
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    let best = 99, bt = 0, side = 1;
    for (let k = 0; k <= 80; k++) {
      const t = k / 80, [px, py] = P(t), d = Math.hypot(x + 0.5 - px, y + 0.5 - py);
      if (d < best) { const [qx, qy] = P(Math.min(1, t + 0.02)), [ox, oy] = P(Math.max(0, t - 0.02)); best = d; bt = t; side = (qx - ox) * (y + 0.5 - py) - (qy - oy) * (x + 0.5 - px) > 0 ? 1 : -1; }
    }
    if (bt < 0.16) { if (best < 0.5 + bt * 4) c[y][x] = bt < 0.05 ? ink : side > 0 ? dark : brass; continue; }   // the nib, wet at its point
    if (bt < 0.3) { if (best < 0.75) c[y][x] = shaft; continue; }                                            // the bare quill
    const v = (bt - 0.3) / 0.7;
    const half = (side > 0 ? 4.2 : 3.2) * Math.pow(Math.sin(Math.PI * Math.min(1, 0.1 + v * 0.88)), 0.55);
    if (best < 0.55 && bt < 0.95) { c[y][x] = shaft; continue; }                                             // the rachis runs up the middle
    if (best > half) continue;
    if (side < 0 && Math.abs(v - 0.42) < 0.035 && best > 1.2) continue;                                      // a split in the vane
    let col = side > 0 ? mix(shade, vane, 1 - best / half * 0.7) : vane;
    if (Math.floor((bt * 30 + best * 0.6)) % 3 === 0) col = mix(col, shade, 0.4);                           // the barbs
    if (v > 0.78) col = mix(col, tip, Math.min(1, (v - 0.78) * 5));
    c[y][x] = col;
  }
  return outline(c, [22, 28, 42, 255]);
}


// ── the three burrow finds (Dec 25, John, for Joe's rooms): kept, not used ──
// a digger's brass whistle, old and dented, on a loop of cord (the old store)
function diggersWhistle() {
  const c = canvas(), hi = [244, 214, 132, 255], brass = [206, 160, 70, 255], mid = [164, 118, 46, 255], low = [108, 74, 30, 255], tarn = [104, 142, 108, 255], hole = [36, 26, 14, 255];
  // a tube lying on a slant, wider at the far end, the mouthpiece flattened at the near end
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const u = (x - 5) * 0.88 + (y - 23) * -0.47, v = (x - 5) * 0.47 + (y - 23) * 0.88;   // along and across the slant
    if (u < 0 || u > 22) continue;
    const half = u < 5 ? 2.2 : 2.2 + (u - 5) * 0.12;
    if (Math.abs(v) > half) continue;
    const s = v / half;                                                    // -1 top edge, +1 bottom edge
    let col = s < -0.55 ? hi : s < 0 ? brass : s < 0.55 ? mid : low;
    if (u > 12 && u < 15.5 && s > -0.3 && s < 0.6) col = mix(col, low, 0.55);   // the dent, dark in its hollow
    if (u > 12 && u < 15.5 && s <= -0.3 && s > -0.7) col = hi;                // and its lit rim
    if (u > 16 && ((x * 7 + y * 3) % 11 === 0)) col = tarn;                   // green tarnish near the end
    if (u > 5 && u < 6.2) col = s < 0 ? hi : low;                             // a ring where the mouthpiece joins
    c[y][x] = col;
  }
  // the sound hole on top, a little way along
  for (const [x, y] of [[14, 16], [15, 16], [14, 17], [15, 15]]) c[y][x] = hole;
  // a loop at the far end with a bit of cord
  const ring = [[24, 9], [25, 8], [26, 8], [27, 9], [27, 10], [26, 11], [25, 11]];
  for (const [x, y] of ring) c[y][x] = mid;
  const cord = [[27, 12], [28, 13], [28, 14], [27, 15], [26, 16], [26, 17], [27, 18], [28, 19], [27, 20]];   // curls down inside the picture
  for (const [x, y] of cord) c[y][x] = [138, 104, 66, 255];
  return outline(c, [40, 26, 10, 255]);
}

// a glowcap in a stoppered jar, giving off a cool light (the grotto)
function glowcapJar() {
  const c = canvas(), glass = [120, 168, 170, 120], edge = [176, 220, 220, 200], shine = [236, 252, 250, 230], cork = [164, 118, 70, 255], corkD = [112, 78, 44, 255];
  const capC = [170, 250, 224, 255], capD = [72, 190, 170, 255], stem = [214, 236, 210, 255];
  for (let y = 8; y < 29; y++) for (let x = 8; x < 24; x++) {
    const neck = y < 11, w = neck ? 4.5 : 7.5 - (y > 26 ? (y - 26) * 0.8 : 0);
    if (Math.abs(x + 0.5 - 16) > w) continue;
    const d = Math.hypot(x + 0.5 - 16, y + 0.5 - 19);
    let col = [...mix([196, 255, 236], [74, 140, 150], Math.min(1, d / 7.5)), 170];   // the jar full of the cap's light
    if (Math.abs(x + 0.5 - 16) > w - 1 || y === 28) col = edge;
    if (x === 10 && y > 12 && y < 24 && !neck) col = shine;
    c[y][x] = col;
  }
  for (let y = 5; y < 9; y++) for (let x = 12; x < 20; x++) c[y][x] = y === 5 || x === 12 || x === 19 ? corkD : cork;  // the stopper
  // the glowcap: a stem from the bottom, two caps
  for (let y = 18; y < 27; y++) c[y][16] = stem;
  for (let y = 21; y < 26; y++) c[y][19] = stem;
  for (let x = 12; x < 21; x++) for (let y = 15; y < 19; y++) { const r = Math.hypot((x + 0.5 - 16.5) / 4.5, (y + 0.5 - 18.5) / 3.2); if (r < 1 && y < 19) c[y][x] = y === 18 ? capD : capC; }
  for (let x = 17; x < 23; x++) for (let y = 19; y < 22; y++) { const r = Math.hypot((x + 0.5 - 19.5) / 3, (y + 0.5 - 21.5) / 2.2); if (r < 1) c[y][x] = y === 21 ? capD : capC; }
  for (const [x, y] of [[14, 16], [18, 20]]) c[y][x] = [250, 255, 250, 255];   // bright spots on the caps
  const o = outline(c, [24, 44, 48, 255]);
  for (const [x, y] of [[5, 17], [26, 15], [5, 23], [27, 22], [7, 11], [25, 10]]) if (!o[y][x]) o[y][x] = [170, 255, 230, 120];   // its light round the jar
  return o;
}

// a fish somebody carved from a river pebble (the flooded nook)
function pebbleFish() {
  const c = canvas(), base = [150, 146, 136], dark = [88, 86, 80, 255], cut = [64, 62, 58, 255];
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const bx = (x + 0.5 - 14) / 10, by = (y + 0.5 - 17) / 6.2;
    const body = bx * bx + by * by < 1;
    const tx = x + 0.5 - 24, tail = tx > 0 && tx < 6 && Math.abs(y + 0.5 - 17) < 1 + tx * 0.9;
    if (!body && !tail) continue;
    const lit = body ? 1.12 - (by + 1) * 0.22 + (bx < -0.4 ? 0.05 : 0) : 0.84 - Math.abs(y + 0.5 - 17) * 0.02;
    const speck = ((x * 13 + y * 7) % 17 === 0) ? 0.78 : ((x * 5 + y * 11) % 23 === 0) ? 1.15 : 1;
    c[y][x] = [...base.map((v) => Math.max(0, Math.min(255, Math.round(v * lit * speck)))), 255];
  }
  for (let y = 12; y < 22; y++) { const x = Math.round(10 + Math.abs(y - 17) * 0.35); if (c[y][x]) c[y][x] = cut; }   // the gill line
  c[15][7] = cut; c[15][8] = cut; c[16][7] = dark;                                           // the eye
  for (const [x, y] of [[13, 15], [15, 16], [17, 15], [19, 16], [14, 18], [16, 19], [18, 18], [20, 19]]) if (c[y][x]) c[y][x] = dark;   // scratched scales
  for (let x = 3; x < 6; x++) c[18][x] = cut;                                                // the mouth
  for (let x = 25; x < 30; x++) if (c[17][x]) c[17][x] = dark;                               // a line down the tail
  for (const [x, y] of [[9, 12], [10, 12], [11, 11]]) c[y][x] = [214, 210, 198, 255];        // where the stone is worn smooth
  return outline(c, [42, 40, 36, 255]);
}

// a lens in a brass hoop, with noon in the middle of it (the Noonwells)
function noonglass() {
  const c = canvas(), brass = [198, 148, 62, 255], lit = [244, 212, 128, 255], low = [112, 74, 28, 255];
  const cx = 16, cy = 13.5;
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const dx = x + 0.5 - cx, dy = y + 0.5 - cy, r = Math.hypot(dx, dy), side = (dx + dy) / (r || 1);   // side: < 0 towards the light, up left
    if (r < 8.6) {
      const a = Math.atan2(dy, dx), ray = Math.abs(((a / Math.PI * 4 + 8) % 1) - 0.5) < 0.16 && r < 6.6;    // eight short rays
      let col = mix([150, 206, 214, 215], [236, 248, 240, 235], Math.max(0, 1 - r / 9));
      if (ray) col = [255, 226, 140, 245];
      if (r < 3.4) col = r < 2 ? [255, 252, 226, 255] : [255, 216, 104, 255];
      if (r > 6.8 && side < -1.1) col = [250, 255, 252, 245];                  // the glint on its edge
      c[y][x] = col;
    } else if (r < 11.2) c[y][x] = side < -0.6 ? lit : side < 0.7 ? brass : low;
  }
  for (const a of [0.25, 0.75, 1.25, 1.75]) {                                  // four studs in the hoop
    const x = Math.floor(cx + Math.cos(a * Math.PI) * 9.9), y = Math.floor(cy + Math.sin(a * Math.PI) * 9.9);
    c[y][x] = [255, 238, 180, 255];
  }
  for (let y = 25; y < 31; y++) for (let x = 14; x < 18; x++) c[y][x] = y === 27 ? low : x === 14 ? lit : x === 17 ? low : brass;   // the grip
  return outline(c, [48, 30, 10, 255]);
}

const ICONS = { 255: noonglass, 254: surveyorsQuill, 209: bogJelly, 213: stormPlume, 245: lostBreath, 246: secondWind, 247: brambleHorn, 248: boarTusk,
  249: thornhideFrom(193), 250: thornhideFrom(194), 251: thornhideFrom(195), 252: thornhideFrom(196), 253: brambleHedge };
for (let k = 0; k < 10; k++) ICONS[128 + k] = crackStage(k);
Object.assign(ICONS, { 109: drownedCore, 110: wardenScale, 111: wardensLantern,
  139: diggersWhistle, 140: glowcapJar, 141: pebbleFish,
  112: mireplateFrom(197), 113: mireplateFrom(198), 114: mireplateFrom(199), 115: mireplateFrom(200), 116: drownedSeal }, require('./food_icons.js'));
const only = process.argv.slice(2).filter((a) => /^\d+$/.test(a));

const img = decode(fs.readFileSync(FILE));
const at = (x, y) => (y * img.w + x) * 4;
function cellEmpty(t) {
  const cx = (t % 16) * 64, cy = Math.floor(t / 16) * 64;
  for (let y = cy; y < cy + 64; y++) for (let x = cx; x < cx + 64; x++) if (img.px[at(x, y) + 3] !== 0) return false;
  return true;
}
if (process.argv.includes('--check')) {
  for (const t of Object.keys(ICONS)) console.log('tile', t, cellEmpty(+t) ? 'empty' : 'IN USE');
  process.exit(0);
}
for (const [t, draw] of Object.entries(ICONS)) {
  if (only.length && !only.includes(t)) continue;
  const art = draw(), cx = (t % 16) * 64, cy = Math.floor(t / 16) * 64;
  for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) {
    const sx = Math.min(31, Math.max(0, x - 16)), sy = Math.min(31, Math.max(0, y - 16)), v = art[sy][sx] || [0, 0, 0, 0];
    const i = at(cx + x, cy + y);
    img.px[i] = v[0]; img.px[i + 1] = v[1]; img.px[i + 2] = v[2]; img.px[i + 3] = v[3];
  }
  console.log('painted tile', t);
}
fs.writeFileSync(FILE, encode(img));
