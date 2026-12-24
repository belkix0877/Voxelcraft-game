// Draws a creature model straight from characters.json and characters.png, without Godot, so skin and shape work can be
// checked as it goes (Mike's sheets in the game are still the real check):
//   node tools/preview_model.js <model> [out.png] [--json path] [--png path] [--scale px-per-block]
// Writes front, side (from the creature's left) and back views side by side, unposed, on a grey ground, with the
// model's pivots as placed (parts hanging off a parent are drawn where they rest). Several models: separate with commas.
const fs = require('fs'), path = require('path'), zlib = require('zlib');
const repo = path.join(__dirname, '..');
const args = process.argv.slice(2);
const opt = (k, d) => { const i = args.indexOf(k); return i >= 0 ? args.splice(i, 2)[1] : d; };
const jsonPath = opt('--json', path.join(repo, 'godot/assets/data/characters.json'));
const pngPath = opt('--png', path.join(repo, 'godot/assets/textures/characters.png'));
const S = +opt('--scale', 96);
const names = (args[0] || 'player').split(',');
const out = args[1] || '/tmp/preview.png';

function readPng(file) {
  const b = fs.readFileSync(file); let i = 8, W, H, idat = [];
  while (i < b.length) { const l = b.readUInt32BE(i), t = b.toString('ascii', i + 4, i + 8);
    if (t === 'IHDR') { W = b.readUInt32BE(i + 8); H = b.readUInt32BE(i + 12); }
    if (t === 'IDAT') idat.push(b.subarray(i + 8, i + 8 + l)); i += 12 + l; }
  const raw = zlib.inflateSync(Buffer.concat(idat)), px = Buffer.alloc(W * H * 4), st = W * 4 + 1;
  for (let y = 0; y < H; y++) {
    const f = raw[y * st], line = raw.subarray(y * st + 1, (y + 1) * st), prev = y ? px.subarray((y - 1) * W * 4, y * W * 4) : null;
    for (let x = 0; x < W * 4; x++) {
      const a = x >= 4 ? px[y * W * 4 + x - 4] : 0, up = prev ? prev[x] : 0, ul = prev && x >= 4 ? prev[x - 4] : 0;
      const p = a + up - ul, pa = Math.abs(p - a), pb = Math.abs(p - up), pc = Math.abs(p - ul);
      const pr = f === 0 ? 0 : f === 1 ? a : f === 2 ? up : f === 3 ? (a + up) >> 1 : (pa <= pb && pa <= pc ? a : pb <= pc ? up : ul);
      px[y * W * 4 + x] = (line[x] + pr) & 255;
    }
  }
  return { W, H, px };
}
function writePng(file, W, H, px) {
  const raw = Buffer.alloc((W * 4 + 1) * H);
  for (let y = 0; y < H; y++) px.copy(raw, y * (W * 4 + 1) + 1, y * W * 4, (y + 1) * W * 4);
  const crcT = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcT[n] = c >>> 0; }
  const crc = (b) => { let c = 0xffffffff; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
  const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
  const ih = Buffer.alloc(13); ih.writeUInt32BE(W, 0); ih.writeUInt32BE(H, 4); ih[8] = 8; ih[9] = 6;
  fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ih), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

const chars = JSON.parse(fs.readFileSync(jsonPath, 'utf8'));
const tex = readPng(pngPath);
// views: which face to show, and how world axes map to the screen (sx = across, depth = toward the viewer)
const VIEWS = [
  { face: 4, sx: (p) => p[0], depth: (p) => p[2] },     // front: looking at the face, its left on your right
  { face: 0, sx: (p) => -p[2], depth: (p) => p[0] },    // its left side
  { face: 5, sx: (p) => -p[0], depth: (p) => -p[2] },   // back
];
function quads(name) {
  const parts = chars.geo[name]; if (!parts) throw new Error('no model ' + name);
  const qs = [];
  for (const p of parts) {
    const pos = p.geo.pos, uv = p.geo.uv, nv = pos.length / 3;
    for (let v = 0; v < nv; v += 4) {
      const f = (v / 4) % 6, cs = [], us = [];
      for (let k = 0; k < 4; k++) {
        cs.push([pos[(v + k) * 3] + p.pivot[0], pos[(v + k) * 3 + 1] + p.pivot[1], pos[(v + k) * 3 + 2] + p.pivot[2]]);
        us.push([uv[(v + k) * 2], 1 - uv[(v + k) * 2 + 1]]);
      }
      qs.push({ f, cs, us });
    }
  }
  return qs;
}
const panels = [];
let W = 0, H = 0;
for (const name of names) {
  const qs = quads(name);
  let lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (const q of qs) for (const c of q.cs) for (let a = 0; a < 3; a++) { lo[a] = Math.min(lo[a], c[a]); hi[a] = Math.max(hi[a], c[a]); }
  const span = Math.max(hi[0] - lo[0], hi[2] - lo[2]) + 0.4, ph = Math.ceil((hi[1] - lo[1] + 0.4) * S), pw = Math.ceil(span * S);
  for (const view of VIEWS) { panels.push({ name, view, qs, lo, hi, x: W, pw, ph }); W += pw; }
  H = Math.max(H, ph);
}
const img = Buffer.alloc(W * H * 4);
for (let i = 0; i < W * H; i++) { img[i * 4] = img[i * 4 + 1] = img[i * 4 + 2] = 118; img[i * 4 + 3] = 255; }
for (const P of panels) {
  const { view, qs, hi } = P, cx = P.x + P.pw / 2, top = 0.2 * S;
  const list = qs.filter((q) => q.f === view.face).sort((a, b) => view.depth(a.cs[0]) - view.depth(b.cs[0]));
  for (const q of list) {
    const xs = q.cs.map(view.sx), ys = q.cs.map((c) => c[1]);
    const x0 = Math.min(...xs), x1 = Math.max(...xs), y0 = Math.min(...ys), y1 = Math.max(...ys);
    // the corner at each end of the two screen axes, for bilinear texture lookup
    const at = (sx, sy) => q.cs.findIndex((c, k) => Math.abs(xs[k] - sx) < 1e-6 && Math.abs(ys[k] - sy) < 1e-6);
    const k00 = at(x0, y0), k10 = at(x1, y0), k01 = at(x0, y1), k11 = at(x1, y1);
    if ([k00, k10, k01, k11].some((k) => k < 0)) continue;
    const X0 = Math.round(cx + x0 * S), X1 = Math.round(cx + x1 * S), Y0 = Math.round(top + (hi[1] - y1) * S), Y1 = Math.round(top + (hi[1] - y0) * S);
    for (let Y = Y0; Y < Y1; Y++) for (let X = X0; X < X1; X++) {
      const a = (X + 0.5 - X0) / Math.max(1, X1 - X0), b = 1 - (Y + 0.5 - Y0) / Math.max(1, Y1 - Y0);
      const u = (1 - a) * (1 - b) * q.us[k00][0] + a * (1 - b) * q.us[k10][0] + (1 - a) * b * q.us[k01][0] + a * b * q.us[k11][0];
      const v = (1 - a) * (1 - b) * q.us[k00][1] + a * (1 - b) * q.us[k10][1] + (1 - a) * b * q.us[k01][1] + a * b * q.us[k11][1];
      const tx = Math.min(tex.W - 1, Math.floor(u * tex.W)), ty = Math.min(tex.H - 1, Math.floor(v * tex.H)), o = (ty * tex.W + tx) * 4;
      if (tex.px[o + 3] < 128 || X < 0 || X >= W || Y < 0 || Y >= H) continue;
      const d = (Y * W + X) * 4; img[d] = tex.px[o]; img[d + 1] = tex.px[o + 1]; img[d + 2] = tex.px[o + 2];
    }
  }
}
writePng(out, W, H, img);
console.log('wrote', out, W + 'x' + H);
