// Exports the textures the old web version paints at startup into the Godot project.
//   node tools/export_atlas.js [characters]   (needs Playwright with Chromium; 'characters' writes only the
//                                             character skin and models, leaving the block atlas alone)
// godot/assets/textures/atlas.png       blocks, items and crack stages (64px cells: 32px art + 16px gutters)
// godot/assets/textures/characters.png  mob and player skins
// godot/assets/data/item_tiles.json     item id -> atlas tile
// godot/assets/data/characters.json     model parts, skin UV patches and armor overlays
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
(async () => {
  const root = path.join(__dirname, '..'), out = path.join(root, 'godot', 'assets');
  fs.mkdirSync(path.join(out, 'textures'), { recursive: true });
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: { width: 800, height: 600 } });
  await page.goto('file://' + path.join(root, 'legacy-web', 'game', 'index.html'));
  await page.waitForFunction(() => window.G && G.renderer && G.renderer.atlas, null, { timeout: 60000 });
  const r = await page.evaluate(() => {
    const png = (c) => (c.toDataURL ? c.toDataURL('image/png') : null);
    const S = buildSkins();
    const plainJ = (o) => JSON.parse(JSON.stringify(o, (k, v) => (typeof v === 'function' ? undefined : v instanceof Float32Array || v instanceof Uint32Array ? Array.from(v) : v)));
    return { atlas: png(G.renderer.atlas), skins: png(S.canvas), itemTiles: ITEM_TILE, models: plainJ({ size: SKIN_SIZE, models: MODELS, geo: S.geo, armor: S.armor, look: PLAYER_LOOK }) };
  });
  const save = (name, url) => { if (!url) return console.log('skipped', name); fs.writeFileSync(path.join(out, 'textures', name), Buffer.from(url.split(',')[1], 'base64')); console.log('wrote textures/' + name); };
  const only = process.argv[2] === 'characters';
  if (!only) save('atlas.png', r.atlas);
  save('characters.png', r.skins);
  if (!only) { fs.writeFileSync(path.join(out, 'data', 'item_tiles.json'), JSON.stringify(r.itemTiles)); console.log('wrote data/item_tiles.json'); }
  fs.writeFileSync(path.join(out, 'data', 'characters.json'), JSON.stringify(r.models)); console.log('wrote data/characters.json');
  await browser.close();
})();
