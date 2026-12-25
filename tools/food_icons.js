// The foods' icons (32 x 32), painted by paint_items.js. Every food has a shape of its own, so you can tell them apart in the
// hotbar without reading: each is a small solid form (a distance to its edge, rounded over) lit from the top left.
//   153 Bread           a round scored loaf, flour in the cuts     177 Apple           lopsided, a golden cheek, one leaf
//   174 Raw Pork        a chop on its curved rib                   175 Roast Pork      the same chop, glazed, grill-marked
//   176 Spoiled Meat    a torn grey-green strip, mould on it       178 Raw Beef        a thick slab with a T of bone
//   179 Steak           the slab seared, butter melting on it      180 Raw Mutton      a leg on the bone
//   181 Cooked Mutton   the leg roasted, a sprig tied to it        215 Skyfruit        cut open: a ring of glowing seeds
//   216 Roasted Glowcap two toasted caps on a stick, still aglow
const mix = (a, b, t) => a.map((v, i) => Math.round(v + (b[i] - v) * Math.min(1, Math.max(0, t))));
const canvas = () => Array.from({ length: 32 }, () => Array(32).fill(null));
const noise = (x, y, s) => { let n = Math.imul(x * 374761393 + y * 668265263 + s * 982451653, 1274126177); n = (n ^ (n >>> 13)) >>> 0; return (n % 1000) / 1000; };
// distances to shapes, in pixels: below zero is inside
const circle = (x, y, cx, cy, r) => Math.hypot(x - cx, y - cy) - r;
const oval = (x, y, cx, cy, rx, ry) => (Math.hypot((x - cx) / rx, (y - cy) / ry) - 1) * Math.min(rx, ry);
const rod = (x, y, ax, ay, bx, by, ra, rb = ra) => {
  const t = Math.min(1, Math.max(0, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)));
  return Math.hypot(x - ax - (bx - ax) * t, y - ay - (by - ay) * t) - (ra + (rb - ra) * t);
};
const melt = (a, b, k) => { const h = Math.max(k - Math.abs(a - b), 0) / k; return Math.min(a, b) - h * h * k / 4; };   // two shapes run together
// draws a form: d = its distance, soft = how far in the rounding goes, ramp = colours dark to light (or a function of the spot)
function form(c, d, soft, ramp, lift = 0) {
  const H = (x, y) => { const e = Math.min(1, Math.max(0, -d(x, y) / soft)); return Math.sqrt(1 - (1 - e) ** 2) * soft * 0.8; };
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    const u = x + 0.5, v = y + 0.5, e = d(u, v);
    if (e > 0) continue;
    const nx = H(u - 0.7, v) - H(u + 0.7, v), ny = H(u, v - 0.7) - H(u, v + 0.7), l = (nx * -0.5 + ny * -0.72 + 0.62 * 1.4) / Math.hypot(nx, ny, 1.4);
    const r = typeof ramp === 'function' ? ramp(u, v, e, x, y) : ramp, k = Math.min(r.length - 1, Math.max(0, Math.round((l * 0.92 + 0.14 + lift) * (r.length - 1))));
    c[y][x] = [...r[k], 255];
  }
}
function edge(c, col) {
  const o = canvas();
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {
    if (c[y][x]) { o[y][x] = c[y][x]; continue; }
    if ([[1, 0], [-1, 0], [0, 1], [0, -1]].some(([a, b]) => c[y + b] && c[y + b][x + a])) o[y][x] = [...col, 255];
  }
  return o;
}
const dot = (c, list, col) => { for (const [x, y] of list) if (c[y] && c[y][x]) c[y][x] = [...col, 255]; };
const put = (c, list, col) => { for (const [x, y] of list) c[y][x] = [...col, 255]; };

const BONE = [[132, 116, 92], [188, 172, 142], [226, 214, 188], [248, 242, 224]];
const LEAF = [[36, 66, 34], [58, 100, 46], [90, 140, 62], [138, 184, 88]];

function bread() {
  const c = canvas(), crust = [[98, 50, 24], [140, 78, 34], [182, 112, 50], [212, 148, 74], [234, 184, 112]], crumb = [[206, 160, 100], [236, 204, 148], [250, 230, 188]];
  const cuts = [[8.5, 19, 12.5, 11.8], [14, 21, 18.2, 11.4], [19.8, 21, 23.6, 13]];
  form(c, (x, y) => oval(x, y, 16, 18, 13.4, y < 18 ? 9.2 : 8), 8, (x, y) => (cuts.some((k) => rod(x, y, ...k, 1.15) < 0) ? crumb : crust));
  for (const k of cuts) for (let t = 0; t <= 1; t += 0.1) { const x = Math.round(k[0] + (k[2] - k[0]) * t + 1.5), y = Math.round(k[1] + (k[3] - k[1]) * t); dot(c, [[x, y]], crust[1]); }
  for (let i = 0; i < 16; i++) dot(c, [[5 + Math.floor(noise(i, 1, 7) * 22), 10 + Math.floor(noise(i, 2, 7) * 8)]], [246, 222, 176]);
  return edge(c, [58, 28, 16]);
}

function chop(meat, fat, bars) {
  const c = canvas();
  const rib = (x, y) => Math.min(rod(x, y, 19, 13, 24.5, 6.5, 1.7), circle(x, y, 25.4, 5.6, 2.4));
  const body = (x, y) => melt(oval(x, y, 13, 18.5, 9.6, 8.6), rod(x, y, 18, 13.5, 25.5, 19.5, 4.6, 2.6), 5);
  form(c, rib, 2.2, BONE);
  form(c, body, 5, (x, y, e, px, py) => (e > -2.4 && (y > 17 || x < 9) ? fat : meat));
  if (!bars) for (const [x, y] of [[9, 15], [10, 16], [11, 16], [15, 20], [16, 20], [17, 19], [11, 21], [12, 22], [19, 16], [20, 17]]) dot(c, [[x, y]], fat[2]);
  if (bars) for (const o of [0, 5.4, 10.8]) for (let t = 0; t < 12; t++) { const x = Math.round(8 + o + t * 0.55), y = Math.round(23.5 - t); if (body(x + 0.5, y + 0.5) < -1.6) dot(c, [[x, y]], [92, 40, 20]); }
  dot(c, bars ? [[7, 14], [8, 13], [9, 13], [13, 12]] : [[8, 13], [9, 12], [10, 12]], bars ? [255, 226, 164] : [255, 232, 226]);
  return edge(c, bars ? [56, 24, 14] : [104, 42, 46]);
}
const rawPork = () => chop([[176, 78, 84], [206, 106, 110], [228, 136, 136], [240, 162, 158]], [[206, 160, 150], [234, 202, 190], [250, 230, 218]]);
const roastPork = () => chop([[128, 62, 26], [168, 90, 36], [200, 120, 50], [226, 152, 72]], [[150, 88, 40], [214, 150, 72], [244, 196, 116]], true);

function spoiled() {
  const c = canvas(), rot = [[46, 52, 44], [70, 80, 56], [98, 110, 70], [128, 138, 88], [160, 164, 112]], flesh = [[72, 36, 42], [104, 54, 56], [134, 78, 74]], old = BONE.map((b) => mix(b, [120, 124, 84], 0.45));
  form(c, (x, y) => Math.min(rod(x, y, 18, 12, 25, 6, 1.7), circle(x, y, 25.6, 4.6, 2.1), circle(x, y, 27.2, 6.8, 1.9)), 2.2, old);
  const lump = (x, y) => melt(oval(x, y, 13, 18, 9.8, 8.6), rod(x, y, 17, 13, 23, 20, 5, 3.6), 4);
  const bites = (x, y) => Math.min(circle(x, y, 26, 14.6, 3.6), circle(x, y, 27.4, 19.6, 3.4), circle(x, y, 24.4, 24.4, 3.4));
  form(c, (x, y) => Math.max(lump(x, y), -bites(x, y)), 6, (x, y) => (bites(x, y) < 2.6 ? flesh : rot));
  dot(c, [[9, 26], [9, 27], [15, 26], [15, 27], [15, 28]], rot[1]); put(c, [[9, 27], [9, 28], [15, 27], [15, 28], [15, 29]], rot[2]);              // it drips
  for (const [mx, my, q] of [[9.4, 14.6, 3], [15.6, 21, 2.6], [16.8, 12.8, 1.7]]) for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {      // furry rings of mould
    const d = circle(x + 0.5, y + 0.5, mx, my, q) + (noise(x, y, 9) - 0.5) * 0.8; if (d < 0 && c[y][x]) c[y][x] = [...(d > -1 ? [112, 150, 146] : d > -2 ? [170, 200, 184] : [224, 236, 214]), 255];
  }
  const o = edge(c, [28, 32, 26]);
  for (const [x, y] of [[5, 7], [13, 4]]) { put(o, [[x, y], [x + 1, y]], [26, 26, 32]); put(o, [[x - 1, y - 1], [x + 2, y - 1]], [176, 186, 196]); }        // flies
  return o;
}

function apple() {
  const c = canvas(), red = [[104, 16, 28], [150, 26, 32], [194, 42, 38], [222, 74, 52], [240, 116, 78]], gold = [[166, 78, 28], [206, 120, 40], [234, 164, 62], [248, 200, 96], [254, 226, 146]];
  const body = (x, y) => melt(melt(circle(x, y, 11.6, 17, 7.6), circle(x, y, 20.2, 16.6, 7.8), 3), oval(x, y, 16, 22, 8, 7.4), 4);
  form(c, body, 8, (x, y, e, px, py) => { const g = -circle(x, y, 7.5, 24, 8.4) / 6 + (noise(px, py, 5) - 0.5) * 0.25; return red.map((v, i) => mix(v, gold[i], Math.round(g * 4) / 4)); });
  dot(c, [[15, 10], [16, 10], [17, 10], [16, 11]], red[0]);
  dot(c, [[9, 13], [10, 12], [9, 14]], [255, 226, 206]); dot(c, [[20, 14], [23, 19], [18, 18], [21, 22], [15, 15]], [240, 150, 106]);
  const o = edge(c, [66, 10, 22]);
  put(o, [[16, 9], [16, 8], [16, 7], [17, 6], [17, 5]], [92, 60, 34]); put(o, [[17, 8], [17, 7], [18, 5]], [58, 36, 22]);
  const l = canvas(); form(l, (x, y) => Math.max(circle(x, y, 22, 9.8, 5.6), circle(x, y, 23.2, 2, 5.8)), 2, LEAF); dot(l, [[19, 6], [20, 6], [21, 6], [22, 6], [23, 7], [24, 7]], LEAF[0]);
  const lo = edge(l, [26, 46, 26]); for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) if (lo[y][x] && !(x < 18 && o[y][x])) o[y][x] = lo[y][x];
  return o;
}

function slab(meat, fat, side, seared) {
  const c = canvas(), th = 4.4;
  const top = (x, y) => melt(oval(x, y, 11.6, 13.6, 9, 7.6), oval(x, y, 21.4, 15.2, 7.8, 6.2), 5);
  for (let k = th; k > 0; k -= 0.5) form(c, (x, y) => top(x, y - k), 1, k > 2.6 ? side.map((s) => mix(s, [40, 14, 14], 0.22)) : side, -0.12);
  form(c, top, 2.6, (x, y, e) => (e > -1.7 ? fat : meat));
  const bone = (x, y) => Math.min(rod(x, y, 15.6, 9.4, 17.4, 18.6, 1.0), rod(x, y, 12.6, 9.2, 19, 9.8, 1.05));
  form(c, (x, y) => Math.max(bone(x, y), top(x, y) + 1), 1.4, BONE);
  const free = (x, y) => top(x + 0.5, y + 0.5) < -2.2 && bone(x + 0.5, y + 0.5) > 0.6;
  if (seared) {
    for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) if (free(x, y) && (x * 2 + y * 3) % 13 < 3) c[y][x] = [66, 30, 18, 255];
    form(c, (x, y) => Math.max(Math.abs(x - 10 + (y - 12) * 0.2) - 2.8, Math.abs(y - 12.4) - 2), 1.6, [[222, 176, 74], [246, 212, 110], [255, 238, 164]]);     // butter
    dot(c, [[8, 15], [9, 15], [10, 15], [12, 15], [12, 16], [7, 14]], [240, 200, 104]); dot(c, [[22, 14], [23, 13], [24, 14], [21, 16]], LEAF[2]);
  } else for (const [x, y] of [[6, 12], [7, 12], [8, 13], [9, 13], [9, 16], [10, 17], [11, 17], [11, 12], [12, 13], [20, 14], [21, 14], [22, 15], [23, 17], [24, 16], [21, 18]]) if (free(x, y)) dot(c, [[x, y]], fat[1]);
  return edge(c, seared ? [40, 18, 12] : [84, 16, 24]);
}
const rawBeef = () => slab([[140, 26, 34], [172, 38, 44], [196, 54, 56], [216, 78, 74]], [[204, 160, 146], [236, 206, 190], [250, 232, 218]], [[120, 24, 32], [150, 34, 40], [172, 50, 52]]);
const steak = () => slab([[84, 42, 26], [110, 58, 34], [134, 74, 42], [158, 94, 54]], [[130, 78, 42], [184, 122, 66], [218, 162, 96]], [[70, 32, 22], [112, 52, 38], [152, 72, 56]], true);

function leg(meat, sheen, line, sprig) {
  const c = canvas();
  form(c, (x, y) => Math.min(rod(x, y, 17, 14, 25, 6.4, 1.8), circle(x, y, 25, 4.8, 2.3), circle(x, y, 27, 7, 2.3)), 2.2, BONE);
  form(c, (x, y) => melt(oval(x, y, 11.4, 20, 9.2, 8.4), rod(x, y, 14, 17, 21, 10, 6, 2.8), 4), 7.5, meat);
  dot(c, [[6, 16], [7, 15], [8, 14], [7, 16], [14, 11], [15, 10]], sheen);
  if (sprig) { for (let i = 0; i < 9; i++) { const x = 9 + i, y = 23 - Math.round(i * 0.7); dot(c, [[x, y]], LEAF[1]); dot(c, [[x + (i % 2), y - 1]], LEAF[3]); dot(c, [[x - (i % 2), y + 1]], LEAF[2]); } dot(c, [[17, 11], [18, 12], [19, 13], [20, 14]], [226, 204, 152]); }
  else { dot(c, [[6, 21], [7, 22], [8, 22], [11, 18], [12, 17], [13, 17], [12, 24], [13, 23], [16, 15], [17, 14]], [246, 206, 196]); }
  return edge(c, line);
}
const rawMutton = () => leg([[136, 38, 58], [174, 58, 74], [204, 84, 94], [224, 116, 120], [238, 156, 152]], [255, 226, 220], [84, 20, 38]);
const cookedMutton = () => leg([[74, 34, 20], [112, 56, 28], [148, 80, 38], [182, 110, 54], [210, 144, 80]], [250, 212, 146], [44, 20, 12], true);

function skyfruit() {
  const c = canvas(), skin = [[58, 30, 104], [84, 46, 146], [116, 70, 186], [152, 106, 218], [192, 156, 244]], n = 6;
  const star = (x, y, cx, cy, r) => { const a = Math.atan2(y - cy, x - cx); return Math.hypot(x - cx, y - cy) - r * (1 + 0.1 * Math.cos(a * n + 0.5)); };
  form(c, (x, y) => star(x, y, 15.6, 18.2, 11), 6, skin);
  for (let y = 0; y < 32; y++) for (let x = 0; x < 32; x++) {                      // the cut face: pale flesh, light in the middle
    const d = star(x + 0.5, y + 0.5, 16.2, 18.8, 8.2), q = Math.hypot(x + 0.5 - 16.2, y + 0.5 - 18.8);
    if (d < 0) c[y][x] = [...(d > -1 ? [222, 200, 250] : mix([255, 246, 206], [198, 160, 236], q / 7.6)), 255];
  }
  for (let i = 0; i < n; i++) { const a = (i / n) * Math.PI * 2 - 0.08, x = Math.floor(16.2 + Math.cos(a) * 4.6), y = Math.floor(18.8 + Math.sin(a) * 4.6); dot(c, [[x, y], [x, y + 1]], [255, 206, 92]); dot(c, [[x + 1, y]], [255, 240, 180]); }
  dot(c, [[8, 11], [9, 10], [7, 13]], [226, 206, 255]);
  const o = edge(c, [36, 16, 70]);
  put(o, [[15, 7], [15, 6], [16, 5], [16, 4]], [94, 74, 66]);
  const l = canvas(); form(l, (x, y) => Math.max(circle(x, y, 20.5, 8, 5), circle(x, y, 21.5, 0.6, 5.4)), 2, [[28, 84, 92], [44, 124, 122], [84, 172, 156], [150, 218, 194]]);
  const lo = edge(l, [18, 52, 62]); for (let y = 0; y < 9; y++) for (let x = 17; x < 32; x++) if (lo[y][x]) o[y][x] = lo[y][x];
  return o;
}

function glowcap() {
  const c = canvas();
  form(c, (x, y) => rod(x, y, 5, 28.5, 27.5, 3.5, 0.95), 1.4, [[74, 48, 30], [110, 74, 44], [146, 104, 64]]);
  const toast = [[104, 48, 22], [150, 78, 32], [198, 118, 48], [232, 162, 78], [252, 206, 128]], stem = [[166, 130, 96], [210, 180, 140], [238, 216, 180]];
  const dome = (x, y, cx, cy, rx, ry) => Math.max(oval(x, y, cx, cy, rx, ry), y - cy - 0.8 - (x - cx) * 0.1);
  for (const [cx, cy, r] of [[20.6, 10.6, 7.6], [11.4, 20.4, 8.8]]) {
    form(c, (x, y) => rod(x, y, cx, cy, cx - 0.4, cy + 5.6, 2.1, 2.5), 2.2, stem);
    form(c, (x, y) => dome(x, y, cx, cy + 0.6, r, r * 0.84), 5, toast);
    for (let x = Math.ceil(cx - r + 1); x < cx + r - 1; x++) { const y = Math.round(cy + 0.9 + (x - cx) * 0.1); dot(c, [[x, y]], x % 2 ? [255, 236, 160] : [214, 226, 150]); }        // the gills still glow
    for (const [dx, dy] of [[-3.4, -2.4], [0.6, -4.2], [3.4, -1.8]]) { const x = Math.floor(cx + dx), y = Math.floor(cy + dy); dot(c, [[x, y], [x + 1, y]], [222, 250, 196]); dot(c, [[x, y + 1]], [168, 220, 160]); }
  }
  return edge(c, [52, 24, 14]);
}

module.exports = { 153: bread, 174: rawPork, 175: roastPork, 176: spoiled, 177: apple, 178: rawBeef, 179: steak, 180: rawMutton, 181: cookedMutton, 215: skyfruit, 216: glowcap };
