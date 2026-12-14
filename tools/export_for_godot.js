// Exports the content of the old web version (legacy-web/game/) into the Godot project (godot/assets/).
//   node tools/export_for_godot.js
// Writes blocks, items, recipes, smelting, tiles and every legacy-web/game/data table as JSON, and the
// recorded sound effects as .mp3 files. The texture atlas is exported separately (it is painted
// by the browser): see tools/export_atlas.js.
const fs = require('fs'), path = require('path'), vm = require('vm');
const root = path.join(__dirname, '..'), js = path.join(root, 'legacy-web', 'game', 'js'), dataDir = path.join(root, 'legacy-web', 'game', 'data');
const out = path.join(root, 'godot', 'assets');
const ctx = { console, btoa, atob, Math, Date, performance: { now: () => Date.now() }, navigator: { hardwareConcurrency: 2 } };
ctx.globalThis = ctx; vm.createContext(ctx);
for (const f of fs.readdirSync(js).filter((f) => /^0\d_.*\.js$/.test(f)).sort()) {
  vm.runInContext(fs.readFileSync(path.join(js, f), 'utf8'), ctx, { filename: f });
  if (f === '00_core.js') for (const d of fs.readdirSync(dataDir).filter((d) => d.endsWith('.js')).sort()) vm.runInContext(fs.readFileSync(path.join(dataDir, d), 'utf8'), ctx);
}
const V = (k) => vm.runInContext(k, ctx);
const write = (name, obj) => { fs.writeFileSync(path.join(out, 'data', name), JSON.stringify(obj, null, 1)); console.log('wrote data/' + name); };
const plain = (o) => JSON.parse(JSON.stringify(o, (k, v) => (typeof v === 'function' ? undefined : v)));

// blocks: functions (drops, interactions) become simple rules the Godot side understands
const blocks = V('BLOCKS').map((b) => {
  const o = plain(b);
  if (typeof b.drop === 'function') o.drop = 'rule:' + b.name.toLowerCase().replace(/[^a-z]+/g, '_');
  if (!Number.isFinite(b.hard)) o.hard = -1; // unbreakable (bedrock)
  return o;
});
write('blocks.json', blocks);
write('block_ids.json', plain(V('B')));
write('item_ids.json', plain(V('I')));
const items = {};
for (const [id, it] of Object.entries(V('ITEMS'))) items[id] = plain(it);
write('items.json', items);
write('recipes.json', plain(V('RECIPES')));
write('smelting.json', plain(V('SMELT')));
write('tiles.json', { names: V('TILE_NAMES'), atlasCols: V('ATLAS_COLS'), crackBase: V('CRACK_BASE'), itemTileBase: V('ITEM_TILE_BASE'),
  tilePx: V('TILE_PX'), cellPx: V('CELL'), gutterPx: V('GUT'), atlasPx: V('ATLAS_PX') });
write('world.json', { chunkSize: V('CS'), chunkHeight: V('CH'), seaLevel: V('SEA') });
const D = V('VC').D;
// every data table except the recorded sounds (written below) and the presets (the Godot game's are Settings.PRESETS)
for (const [k, v] of Object.entries(D)) if (k !== 'sounds' && k !== 'presets') write(k + '.json', v);
// sounds: one file per take, named <sound>_<n>.mp3
let n = 0;
for (const [name, takes] of Object.entries(D.sounds || {})) takes.forEach((b64, i) => { fs.writeFileSync(path.join(out, 'sounds', `${name}_${i}.mp3`), Buffer.from(b64, 'base64')); n++; });
console.log(`wrote ${n} sound files`);
