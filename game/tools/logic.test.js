// Node tests for Voxelcraft v2 engine modules (no DOM / WebGL)
const fs = require('fs'), path = require('path'), vm = require('vm');
const dir = fs.existsSync(path.join(__dirname, '..', 'js')) ? path.join(__dirname, '..', 'js') : path.join(__dirname, '..', 'src');
const files = fs.readdirSync(dir).filter((f) => /^(0\d)_.*\.js$/.test(f)).sort();
const ctx = { console, btoa, atob, Math, Date, performance: { now: () => Date.now() }, navigator: { hardwareConcurrency: 2 } };
ctx.globalThis = ctx;
vm.createContext(ctx);
for (const f of files) vm.runInContext(fs.readFileSync(path.join(dir, f), 'utf8'), ctx, { filename: f });
const V = new Proxy({}, { get: (_, k) => vm.runInContext(k, ctx) });
let pass = 0, fail = 0;
const ok = (c, msg) => { if (c) pass++; else { fail++; console.log('FAIL:', msg); } };
const { B, I } = { B: V.B, I: V.I };

// registry integrity
const BL = V.BLOCKS;
ok(BL.length === V.BLOCK_COUNT && BL.every(Boolean), 'no block id gaps');
ok(BL.every((b) => b.tex.every((t) => t >= 0 && t < V.TILE_NAMES.length)), 'every block texture exists');
ok(V.TILE_NAMES.length < V.CRACK_BASE, 'tiles fit before crack row');
ok(Object.keys(V.ITEMS).length + V.ITEM_TILE_BASE < 256, 'items fit in atlas');

// face winding
for (const F of V.FACES) {
  const [a, b, c] = F.c; const e1 = b.map((v, i) => v - a[i]), e2 = c.map((v, i) => v - a[i]);
  const cr = [e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0]];
  ok(cr.every((v, i) => v === F.n[i]), `winding ${F.n}`);
}

// world via sync workers
V.Workers.sync = true;
const w = new V.World(4242);
const sp = w.gen.findSpawn();
const pcx = Math.floor(sp.x / 16), pcz = Math.floor(sp.z / 16);
for (let dz = -2; dz <= 2; dz++) for (let dx = -2; dx <= 2; dx++) w.request(pcx + dx, pcz + dz, 0);
V.Workers.pump(1e9);
ok([...w.chunks.values()].every((c) => c.ready), 'all requested chunks ready');
ok(w.neighboursReady(pcx, pcz), 'neighbours ready');
// mesh centre chunk
const order = []; for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) order.push(w.getChunk(pcx + dx, pcz + dz).b);
const c0 = w.getChunk(pcx, pcz);
const r = V.handleJob('mesh', { chunks: order, meta: c0.m, cx: pcx, cz: pcz, seed: w.seed, opts: {} });
ok(r.layers[0].idx.length > 0 && r.layers[0].lit.length === r.layers[0].pos.length, 'mesh layers built');
ok(r.layers.every((L) => L.uv.every((v) => v >= 0 && v <= 1)), 'uvs within atlas');
ok(r.layers.every((L) => L.idx.every((v) => v < L.pos.length / 3)), 'indices in range');
ok(r.light.length === V.VOL, 'light array');
c0.light = r.light;
const sy = w.surfaceY(Math.floor(sp.x), Math.floor(sp.z));
ok(w.light(Math.floor(sp.x), sy + 2, Math.floor(sp.z)).sky === 15, 'open sky above spawn is full light');

// setBlock marks neighbours for relight
for (const c of w.chunks.values()) c.dirty = false;
w.setBlock(pcx * 16 + 8, 40, pcz * 16 + 8, B.TORCH);
ok(c0.dirty && w.getChunk(pcx + 1, pcz).dirty, 'light change dirties neighbours');
for (const c of w.chunks.values()) c.dirty = false;
w.setBlock(pcx * 16 + 8, 2, pcz * 16 + 8, B.BEDROCK); // stone->bedrock: no light change, not on border
ok(c0.dirty && !w.getChunk(pcx + 1, pcz).dirty, 'non-light edit stays local');

// raycast partial blocks
const wr = new V.World(1); const cr = new V.Chunk(0, 0); cr.b = new Uint8Array(V.VOL); cr.m = new Uint8Array(V.VOL); cr.ready = true; wr.chunks.set('0,0', cr);
cr.b[8 + 8 * 16 + 10 * 256] = B.COBBLE_SLAB;
let h = V.raycastVoxel(wr, 8.5, 14, 8.5, 0, -1, 0, 6);
ok(h && h.y === 10 && h.ny === 1 && Math.abs(h.dist - 3.5) < 1e-6, 'ray hits slab top at y+0.5');
h = V.raycastVoxel(wr, 5.5, 10.8, 8.5, 1, 0, 0, 6);
ok(h === null, 'ray passes over slab');
cr.b[3 + 8 * 16 + 10 * 256] = B.TALL_GRASS;
h = V.raycastVoxel(wr, 3.5, 12, 8.5, 0, -1, 0, 6);
ok(h && h.id === B.TALL_GRASS, 'plants are targetable');

// physics: stand on slab, step up onto it
for (let x = 0; x < 16; x++) for (let z = 0; z < 16; z++) cr.b[x + z * 16 + 9 * 256] = B.STONE;
const e = { x: 8.5, y: 15, z: 8.5, vx: 0, vy: 0, vz: 0, w: 0.6, h: 1.8 };
for (let i = 0; i < 120; i++) { e.vy = Math.max(e.vy - 28 * 0.016, -40); V.moveEntity(wr, e, 0.016, 0.6); }
ok(Math.abs(e.y - 10.5) < 1e-3 && e.onGround, `stands on slab y=${e.y.toFixed(3)}`);
const p = { x: 6.5, y: 10, z: 8.5, vx: 0, vy: 0, vz: 0, w: 0.6, h: 1.8 };
for (let i = 0; i < 60; i++) { p.vx = 3; p.vy = Math.max(p.vy - 28 * 0.016, -40); V.moveEntity(wr, p, 0.016, 0.6); }
ok(p.x > 8 && Math.abs(p.y - 10.5) < 0.02, `stepped up onto slab x=${p.x.toFixed(2)} y=${p.y.toFixed(2)}`);
cr.b[11 + 8 * 16 + 10 * 256] = B.STONE; cr.b[11 + 8 * 16 + 11 * 256] = B.STONE;
for (let i = 0; i < 80; i++) { p.vx = 3; p.vy = Math.max(p.vy - 28 * 0.016, -40); V.moveEntity(wr, p, 0.016, 0.6); }
ok(p.x < 10.8 && p.hitWall, `full-height wall blocks (x=${p.x.toFixed(2)})`);

// crafting with groups
const S = (id, n = 1) => V.mkStack(id, n);
ok(V.matchRecipe([S(B.BIRCH_PLANKS), S(B.PINE_PLANKS), S(B.PLANKS), S(B.PLANKS)], 2).id === B.TABLE, 'table from mixed planks');
ok(V.matchRecipe([S(I.COAL), null, S(I.STICK), null], 2).id === B.TORCH, 'torch');
ok(V.matchRecipe([S(B.WOOL), S(I.BLUE_DYE), null, null], 2).id === B.WOOL_BLUE, 'shapeless dye');
ok(V.matchRecipe([S(I.IRON), S(I.IRON), S(I.IRON), S(I.IRON), null, S(I.IRON), null, null, null], 3).id === V.armorId(1, 0), 'iron helmet');
ok(V.matchRecipe([S(B.PINE_PLANKS), S(B.PINE_PLANKS), null, null, S(I.STICK), null, null, S(I.STICK), null], 3).id === V.toolId('hoe', 1), 'wood hoe');
ok(V.matchRecipe([S(B.COBBLE), S(B.LEAVES), null, null], 2).id === B.MOSSY_COBBLE, 'mossy cobble');
const inv = new V.Inventory();
inv.add(B.PLANKS, 3); inv.add(B.BIRCH_PLANKS, 1);
const tableR = V.RECIPES.find((r) => r.out[0] === B.TABLE);
ok(V.canCraft(tableR, inv, 2), 'recipe book: can craft table');
ok(!V.canCraft(V.RECIPES.find((r) => r.out[0] === B.CHEST), inv, 2), 'chest needs table and 8 planks');
ok(V.RECIPES.every((r) => itemOk(r.out[0])), 'every recipe output is a real item');
function itemOk(id) { return !!V.itemInfo(id); }
inv.armor[1] = S(V.armorId(1, 1)); ok(inv.armorPoints() === 6, 'armor points');

// furnace with lava bucket fuel returns bucket
const f = V.newFurnace(); f.input = S(B.SAND, 2); f.fuel = S(I.LAVA_BUCKET, 1);
for (let i = 0; i < 600; i++) V.tickFurnace(f, 0.02);
ok(f.output && f.output.id === B.GLASS && f.output.count === 2 && f.fuel && f.fuel.id === I.BUCKET, 'smelt glass, lava bucket leaves bucket');

// drops
ok(JSON.stringify(V.blockDrops(B.CLAY, 0, 0.5)) === JSON.stringify([[I.CLAY_BALL, 4]]), 'clay drops balls');
ok(V.blockDrops(B.STONE, 0, 0.5)[0][0] === B.COBBLE, 'stone drops cobble');

// mob AI
const m = V.makeMob('zombie', 4.5, 10, 4.5);
let attacked = false;
for (let i = 0; i < 160; i++) if (V.updateMob(wr, m, 0.016, { x: 6, y: 10, z: 4.5 }, { canTarget: true, dark: true }) === 'attack') attacked = true;
ok(attacked, 'zombie attacks');
const sp2 = V.makeMob('spider', 4.5, 10, 4.5); let sAtk = false;
for (let i = 0; i < 160; i++) if (V.updateMob(wr, sp2, 0.016, { x: 6, y: 10, z: 4.5 }, { canTarget: true, dark: false }) === 'attack') sAtk = true;
ok(!sAtk, 'spiders are neutral in daylight');
const d = V.makeDrop(B.DIRT, 1, 4.5, 11, 4.5);
let picked = false; for (let i = 0; i < 200 && !picked; i++) picked = V.updateDrop(wr, d, 0.016, { x: 5, y: 10, z: 4.5 }, true);
ok(picked, 'dropped item gets picked up');

// rle with meta round trip
const s = V.rleEncode(c0.m); ok(V.rleDecode(s, V.VOL).every((v, i) => v === c0.m[i]), 'meta rle');

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
