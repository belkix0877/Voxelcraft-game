// Rebuilds the character skins and models from legacy-web without a browser:
//   node tools/export_characters.js            writes godot/assets/data/characters.json and textures/characters.png
//   node tools/export_characters.js <outdir>   writes both into <outdir> instead (to compare)
// Same output as `node tools/export_atlas.js characters` (pixel for pixel: the painters are plain JS), for
// machines without Playwright's Chromium. Loads 00_core, 01_util, the face tables of 05_mesher and 12_models.
const fs = require('fs'), path = require('path'), vm = require('vm'), zlib = require('zlib');
const repo = path.join(__dirname, '..');
const outArg = process.argv[2];
const jsonOut = outArg ? path.join(outArg, 'characters.json') : path.join(repo, 'godot/assets/data/characters.json');
const pngOut = outArg ? path.join(outArg, 'characters.png') : path.join(repo, 'godot/assets/textures/characters.png');
const js = (f) => fs.readFileSync(path.join(repo, 'legacy-web/game/js', f), 'utf8');
class ImageData { constructor(w, h) { this.width = w; this.height = h; this.data = new Uint8ClampedArray(w * h * 4); } }
let lastImg = null;
const document = { createElement: () => ({ width: 0, height: 0, getContext: () => ({ createImageData: (w, h) => new ImageData(w, h), putImageData: (img) => { lastImg = img; } }) }) };
const ctx = vm.createContext({ document, console, Math, Float32Array, Uint32Array, Uint8ClampedArray, Object, Array, JSON });
ctx.globalThis = ctx;
vm.runInContext(js('00_core.js'), ctx);
vm.runInContext(js('01_util.js'), ctx);
// the two face tables and geoNew, copied from 05_mesher.js and 12_gl.js (their modules need GL at load)
const mesher = js('05_mesher.js');
const faces = mesher.slice(mesher.indexOf('const FACES = ['), mesher.indexOf('const AO_LEVELS'));
vm.runInContext(faces + '\nObject.assign(globalThis, { FACES, FACE_UV });\nglobalThis.geoNew = () => ({ pos: [], uv: [], col: [], idx: [] });', ctx);
vm.runInContext(js('12_models.js'), ctx);
const r = vm.runInContext(`(() => { const S = buildSkins();
  const plainJ = (o) => JSON.parse(JSON.stringify(o, (k, v) => (typeof v === 'function' ? undefined : v instanceof Float32Array || v instanceof Uint32Array ? Array.from(v) : v)));
  return plainJ({ size: SKIN_SIZE, models: MODELS, geo: S.geo, armor: S.armor, player_extras: S.extras, look: PLAYER_LOOK, used: skinUsed(), rows: SKIN_ROWS }); })()`, ctx);
// a patch painted past the bottom of the skin would wrap into the wrong texels (or none): refuse to write it
if (r.used > r.rows) { console.error('the skin overflows: ' + r.used + ' of ' + r.rows + ' rows used'); process.exit(1); }
console.log('skin rows used: ' + r.used + ' of ' + r.rows);
delete r.used; delete r.rows;
fs.writeFileSync(jsonOut, JSON.stringify(r));
// PNG (RGBA, filter 0)
const img = lastImg, W = img.width, H = img.height, raw = Buffer.alloc((W * 4 + 1) * H);
for (let y = 0; y < H; y++) { raw[y * (W * 4 + 1)] = 0; Buffer.from(img.data.buffer, y * W * 4, W * 4).copy(raw, y * (W * 4 + 1) + 1); }
const crcT = []; for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crcT[n] = c >>> 0; }
const crc = (b) => { let c = 0xffffffff; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
const chunk = (t, d) => { const l = Buffer.alloc(4); l.writeUInt32BE(d.length); const td = Buffer.concat([Buffer.from(t), d]); const c = Buffer.alloc(4); c.writeUInt32BE(crc(td)); return Buffer.concat([l, td, c]); };
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(W, 0); ihdr.writeUInt32BE(H, 4); ihdr[8] = 8; ihdr[9] = 6;
fs.writeFileSync(pngOut, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
console.log('wrote', jsonOut, 'and', pngOut, '(' + W + 'x' + H + ')');
