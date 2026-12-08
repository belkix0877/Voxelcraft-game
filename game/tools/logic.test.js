// Node tests for Voxelcraft v2 engine modules (no DOM / WebGL)
const fs = require('fs'), path = require('path'), vm = require('vm');
const dir = fs.existsSync(path.join(__dirname, '..', 'js')) ? path.join(__dirname, '..', 'js') : path.join(__dirname, '..', 'src');
const files = fs.readdirSync(dir).filter((f) => /^(0\d)_.*\.js$/.test(f)).sort();
const ctx = { console, btoa, atob, Math, Date, performance: { now: () => Date.now() }, navigator: { hardwareConcurrency: 2 } };
ctx.globalThis = ctx;
vm.createContext(ctx);
const dataDir = path.join(dir, '..', 'data');
const dataFiles = fs.existsSync(dataDir) ? fs.readdirSync(dataDir).filter((f) => f.endsWith('.js')).sort() : [];
for (const f of files) {
  vm.runInContext(fs.readFileSync(path.join(dir, f), 'utf8'), ctx, { filename: f });
  // game data loads right after the core registry, before any module that reads it
  if (f === '00_core.js') for (const d of dataFiles) vm.runInContext(fs.readFileSync(path.join(dataDir, d), 'utf8'), ctx, { filename: 'data/' + d });
}
const V = new Proxy({}, { get: (_, k) => vm.runInContext(k, ctx) });
let pass = 0, fail = 0;
const ok = (c, msg) => { if (c) pass++; else { fail++; console.log('FAIL:', msg); } };
const { B, I } = { B: V.B, I: V.I };
// mesh layers are packed (16-bit positions/UVs, 8-bit colour/light): decode for checks
const dec = (L) => Object.assign({}, L, { pos: Float32Array.from(L.pos, (v) => v / V.POS_SCALE - V.POS_BIAS), uv: Float32Array.from(L.uv, (v) => v / 65535) });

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
ok(r.layers[0].idx.length > 0 && r.layers[0].lit.length / 4 === r.layers[0].pos.length / 3, 'mesh layers built');
ok(r.layers.every((L) => L.offs.length === V.BUCKETS * 2 && [...L.offs].filter((_, i) => i % 2).reduce((a, b) => a + b, 0) === L.idx.length), 'quads bucketed by direction and section');
ok(r.vis && r.vis.length === V.SECTIONS * 6, 'section visibility computed');
ok(r.vis[3 * 6 + 2] & (1 << 2), 'the open sky section joins its top face to itself');
ok(r.layers.every((L) => dec(L).uv.every((v) => v >= 0 && v <= 1)), 'uvs within atlas');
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

// ── v4: world simulation ──
function flatWorld() {
  const fw = new V.World(7);
  for (let cz = -1; cz <= 1; cz++) for (let cx = -1; cx <= 1; cx++) {
    const c = new V.Chunk(cx, cz); c.b = new Uint8Array(V.VOL); c.m = new Uint8Array(V.VOL); c.ready = true;
    for (let i = 0; i < 16 * 16 * 10; i++) c.b[i] = B.STONE; // ground y 0..9
    fw.chunks.set(cx + ',' + cz, c);
  }
  return fw;
}
const run = (fw, secs) => { for (let t = 0; t < secs; t += 0.05) fw.tick(0.05, 10000); };
let fw = flatWorld();
fw.setBlock(8, 10, 8, B.WATER, 0);
run(fw, 6);
ok(fw.getBlock(15, 10, 8) === B.WATER && fw.getMeta(15, 10, 8) === 7, 'water spreads 7 blocks');
ok(fw.getBlock(16, 10, 8) === 0, 'water stops after 7');
ok(fw.getBlock(10, 10, 10) === B.WATER && fw.getMeta(10, 10, 10) === 4, 'water spreads in a diamond');
fw.setBlock(8, 10, 8, 0);
run(fw, 8);
let wet = 0; for (let z = 0; z < 16; z++) for (let x = 0; x < 16; x++) if (fw.getBlock(x, 10, z)) wet++;
ok(wet === 0, `flowing water dries up without its source (${wet} left)`);
// infinite source: two sources fill the gap between them
fw.setBlock(4, 10, 4, B.STONE); fw.setBlock(4, 10, 6, B.STONE); fw.setBlock(3, 10, 5, B.STONE);
fw.setBlock(5, 10, 4, B.WATER, 0); fw.setBlock(5, 10, 6, B.WATER, 0);
run(fw, 3);
ok(fw.getBlock(5, 10, 5) === B.WATER && fw.getMeta(5, 10, 5) === 0, 'two sources make a third');
// water pours down a hole and fills it
fw = flatWorld();
fw.setBlock(8, 9, 8, 0); fw.setBlock(8, 8, 8, 0);
fw.setBlock(8, 11, 8, B.WATER, 0);
run(fw, 3);
ok(fw.getBlock(8, 10, 8) === B.WATER && (fw.getMeta(8, 10, 8) & V.FALLING), 'water falls');
ok(fw.getBlock(8, 8, 8) === B.WATER, 'water reaches the bottom of a hole');
ok(fw.flowAt(8, 10, 8)[1] === -1, 'falling water pushes down');
// lava meets water
fw = flatWorld();
fw.setBlock(4, 10, 4, B.LAVA, 0); run(fw, 0.5);
fw.setBlock(6, 10, 4, B.WATER, 0); run(fw, 4);
ok(fw.getBlock(4, 10, 4) === B.BASALT, 'lava source touching water becomes basalt');
ok(fw.getBlock(5, 10, 4) === B.COBBLE || fw.getBlock(5, 10, 4) === B.WATER, 'flowing lava cools into cobblestone');
// plants wash away
fw = flatWorld(); let washed = 0; fw.onWash = () => washed++;
fw.setBlock(9, 10, 8, B.RED_FLOWER); fw.setBlock(8, 10, 8, B.WATER, 0); run(fw, 1);
ok(washed === 1 && fw.getBlock(9, 10, 8) === B.WATER, 'water washes flowers away');
// sand falls
fw = flatWorld();
fw.setBlock(3, 14, 3, B.SAND); fw.setBlock(3, 13, 3, B.DIRT);
fw.setBlock(3, 13, 3, 0); run(fw, 1);
ok(fw.getBlock(3, 10, 3) === B.SAND && fw.getBlock(3, 14, 3) === 0, 'sand falls to the ground');
fw.setBlock(3, 15, 3, B.GRAVEL); fw.setBlock(3, 16, 3, B.GRAVEL); fw.setBlock(3, 15, 3, B.GRAVEL); fw.poke(3, 15, 3); run(fw, 1);
ok(fw.getBlock(3, 11, 3) === B.GRAVEL && fw.getBlock(3, 12, 3) === B.GRAVEL, 'a stack of gravel comes down in order');
let falls = 0; fw.onFall = () => falls++; fw.setBlock(5, 12, 5, B.SAND); run(fw, 0.5);
ok(falls === 1 && fw.getBlock(5, 12, 5) === 0, 'falling hook fires');
// leaf decay
fw = flatWorld();
fw.gen.placeTree('oak', 8, 9, 8, (x, y, z, id, onlyAir) => { if (onlyAir && fw.getBlock(x, y, z)) return; fw.setBlock(x, y, z, id); });
run(fw, 10);
const leafCount = () => { let n = 0; for (let y = 10; y < 25; y++) for (let z = 0; z < 16; z++) for (let x = 0; x < 16; x++) if (V.LEAVES.includes(fw.getBlock(x, y, z))) n++; return n; };
const before = leafCount();
let unsupported = 0; for (let y = 10; y < 25; y++) for (let z = 0; z < 16; z++) for (let x = 0; x < 16; x++) if (V.LEAVES.includes(fw.getBlock(x, y, z)) && !fw.leafSupported(x, y, z)) unsupported++;
ok(before > 20 && unsupported === 0, `a fresh tree keeps its leaves (${before} leaves)`);
fw.setBlock(10, 16, 8, B.LEAVES, V.LEAF_PLAYER);
for (let y = 10; y < 20; y++) if (fw.getBlock(8, y, 8) === B.LOG) fw.setBlock(8, y, 8, 0);
run(fw, 10);
ok(leafCount() === 1 && fw.getBlock(10, 16, 8) === B.LEAVES, `cut tree's leaves decay, placed leaves stay (${leafCount()} left)`);
// natural trees in generated terrain are all supported
let gl = 0, bad = 0;
for (const c of w.chunks.values()) { const x0 = c.cx * 16, z0 = c.cz * 16; if (!w.neighboursReady(c.cx, c.cz)) continue;
  for (let i = 0; i < V.VOL; i++) if (V.LEAVES.includes(c.b[i])) { gl++; if (!w.leafSupported(x0 + (i & 15), i >> 8, z0 + ((i >> 4) & 15))) bad++; } }
ok(gl > 0 && bad === 0, `generated trees never decay on their own (${gl} leaves, ${bad} unsupported)`);
// doors and ladders
ok(V.blockBox(B.DOOR, 0)[5] < 0.2 && V.blockBox(B.DOOR, V.DOOR_OPEN)[0] > 0.8, 'door box rotates when opened');
ok(V.blockBox(B.LADDER, 3)[3] < 0.2 && !V.BLOCKS[B.LADDER].solid && V.BLOCKS[B.LADDER].climb, 'ladder is a thin climbable plate');
ok(V.matchRecipe([S(B.PLANKS), S(B.PLANKS), null, S(B.PLANKS), S(B.PLANKS), null, S(B.PLANKS), S(B.PLANKS), null], 3).id === I.DOOR, 'door recipe');
fw = flatWorld();
fw.setBlock(4, 10, 4, B.DOOR, 0); fw.setBlock(4, 11, 4, B.DOOR, V.DOOR_TOP);
ok(fw.box(4, 10, 4)[5] < 0.3 + 4, 'closed door collides as a thin plate');
// mesher handles the new shapes and sloped water
fw.setBlock(6, 10, 6, B.WATER, 0); fw.setBlock(8, 10, 4, B.LADDER, 0); run(fw, 3);
const ord = [], mts = []; for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) { const c = fw.getChunk(dx, dz); ord.push(c.b); mts.push(c.m); }
const fm = V.handleJob('mesh', { chunks: ord, metas: mts, cx: 0, cz: 0, seed: fw.seed, opts: {} });
const wl = dec(fm.layers[2]); let minY = 99, maxY = -1;
for (let i = 1; i < wl.pos.length; i += 3) { if (wl.pos[i] > 10) { minY = Math.min(minY, wl.pos[i]); maxY = Math.max(maxY, wl.pos[i]); } }
ok(wl.idx.length > 0 && maxY - minY > 0.3, `water surface slopes (${minY.toFixed(2)}..${maxY.toFixed(2)})`);
ok(fm.layers.every((L) => L.idx.every((v) => v < L.pos.length / 3)), 'v4 mesh indices in range');

// ── terrain generator versions ──
{
  // worlds made before 4.1 must keep generating exactly the same terrain
  const g1 = V.worldGenFor(777, 1); let hh = 0;
  for (const [cx, cz] of [[0, 0], [3, -2], [-5, 7]]) { const b = new Uint8Array(V.VOL), m = new Uint8Array(V.VOL); g1.generate(cx, cz, b, m); for (let i = 0; i < b.length; i++) hh = (Math.imul(hh, 31) + b[i] * 7 + m[i]) | 0; }
  ok(hh === -1088525989, 'generator v1 output is unchanged for old worlds');
  ok(new V.World(5).genVer === V.GEN_LATEST && new V.World(5, 1).gen instanceof V.WorldGenV1, 'new worlds use the latest generator, old ones can ask for v1');
  const g2 = V.worldGenFor(777, 2), tally = {};
  const t0 = Date.now();
  for (let i = 0; i < 24; i++) { const b = new Uint8Array(V.VOL), m = new Uint8Array(V.VOL); g2.generate(i, -i * 2, b, m); for (const v of b) tally[v] = (tally[v] || 0) + 1; }
  const ms = (Date.now() - t0) / 24;
  ok([B.COAL_ORE, B.IRON_ORE, B.GOLD_ORE, B.STONE, B.WATER].every((id) => tally[id] > 0), 'v2 terrain has stone, water and ores');
  ok(ms < 60, `v2 generates a chunk quickly (${ms.toFixed(1)} ms)`);
  // the same chunk generates identically every time (and in every worker)
  const a1 = new Uint8Array(V.VOL), a2 = new Uint8Array(V.VOL), m1 = new Uint8Array(V.VOL), m2 = new Uint8Array(V.VOL);
  g2.generate(9, 4, a1, m1); V.worldGenFor(777, 2).generate(9, 4, a2, m2);
  ok(a1.every((v, i) => v === a2[i]) && m1.every((v, i) => v === m2[i]), 'v2 generation is deterministic');
  // fallen logs and branches lie sideways
  const put = []; g2.placeTree('fallen', 0, 30, 0, (x, y, z, id, onlyAir, meta) => put.push(meta || 0));
  ok(put.length >= 3 && put.every((m) => m === 1 || m === 2), 'fallen logs are placed sideways');
  let side = 0; for (const kind of ['bigoak', 'oak', 'birch', 'pine', 'tallpine', 'bush']) g2.placeTree(kind, 40, 30, 40, (x, y, z, id, oa, meta) => { if (meta) side++; });
  ok(side > 0, 'big oaks grow sideways branches');
  // a sideways log shows its rings on the ends
  const lw = new V.World(3); const lc = new V.Chunk(0, 0); lc.b = new Uint8Array(V.VOL); lc.m = new Uint8Array(V.VOL); lc.ready = true;
  lc.b[8 + 8 * 16 + 10 * 256] = B.LOG; lc.m[8 + 8 * 16 + 10 * 256] = 1;
  const air = new Uint8Array(V.VOL), ord = []; for (let k = 0; k < 9; k++) ord.push(k === 4 ? lc.b : air);
  const metas = []; for (let k = 0; k < 9; k++) metas.push(k === 4 ? lc.m : new Uint8Array(V.VOL));
  const lm = dec(V.handleJob('mesh', { chunks: ord, metas, cx: 0, cz: 0, seed: 3, opts: {} }).layers[0]);
  const top = V.tileRect(V.TILE.oak_log_top); let ends = 0;
  for (let q = 0; q < lm.pos.length / 12; q++) { const xs = [0, 1, 2, 3].map((k) => lm.pos[q * 12 + k * 3]); const u = lm.uv[q * 8]; if (xs.every((x) => x === xs[0]) && u >= top[0] - 3e-5 && u <= top[2] + 3e-5) ends++; }
  ok(ends === 2, `a log lying along x has rings on both x faces (${ends})`);
}

// ── villages, structures, trades ──
{
  const g = V.worldGenFor(12345, 2);
  let vil = null; for (let rz = -6; rz <= 6 && !vil; rz++) for (let rx = -6; rx <= 6 && !vil; rx++) vil = V.villageAt(g, rx, rz);
  ok(!!vil && vil.pieces.length >= 4, `villages generate (${vil && vil.pieces.length} pieces)`);
  const res = V.villageResidents(vil);
  ok(res.length >= 2 && res.every((r) => V.PROFESSIONS.includes(r.prof)), `villages have residents with trades (${res.length})`);
  // the village builds identically whichever chunk generates first
  const cx = Math.floor(vil.x / 16), cz = Math.floor(vil.z / 16);
  const a = new Uint8Array(V.VOL), am = new Uint8Array(V.VOL); g.generate(cx, cz, a, am);
  const g2 = new V.WorldGen2(12345); const b = new Uint8Array(V.VOL), bm = new Uint8Array(V.VOL); g2.generate(cx + 1, cz, new Uint8Array(V.VOL), new Uint8Array(V.VOL)); g2.generate(cx, cz, b, bm);
  ok(a.every((v, i) => v === b[i]), 'village chunks are deterministic');
  let built = 0; for (const id of a) if (id === B.PATH || id === B.PLANKS || id === B.PINE_PLANKS || id === B.SANDSTONE || id === B.COBBLE) built++;
  ok(built > 10, `the village centre chunk has buildings or paths (${built})`);
  // every trade uses real items and earns or spends amber
  let tradesOk = true;
  for (const [prof, list] of Object.entries(V.TRADES)) for (const t of list) if (!V.itemInfo(t[0]) || !V.itemInfo(t[2]) || (t[0] !== I.AMBER && t[2] !== I.AMBER)) tradesOk = false;
  ok(tradesOk, 'all trades use known items and amber');
  const tr = V.villagerTrades('smith', 'v1', 3);
  ok(tr.length >= 4 && tr.some((t) => t[2] === I.AMBER) && JSON.stringify(tr) === JSON.stringify(V.villagerTrades('smith', 'v1', 3)), 'a villager always offers the same deals, including a way to earn amber');
  const loot = V.rollLoot(5, 10, 12, 14, 99);
  ok(loot.length >= 3 && loot.every(([id, n]) => V.itemInfo(id) && n > 0), `dungeon chests hold loot (${loot.length} stacks)`);
  // scattered structures appear across a wide area
  const kinds = new Set(); for (let gz = -12; gz < 12; gz++) for (let gx = -12; gx < 12; gx++) { const st = V.structureAt(g, gx, gz); if (st) kinds.add(st.type); }
  ok(kinds.size >= 3, `several kinds of structure generate (${[...kinds].join(', ')})`);
}

// ── new enemies and items ──
{
  const MT = V.MOB_TYPES;
  ok(MT.skeleton && MT.skeleton.ranged && MT.slime && MT.slime.hops, 'skeletons shoot and slimes hop');
  const r = () => 0.99;
  ok(MT.skeleton.drops(r).some(([id, n]) => id === I.BONE && n > 0), 'skeletons drop bones');
  ok(MT.slime.drops(r, { size: 2 }).length === 0 && MT.slime.drops(r, { size: 1 }).some(([id]) => id === I.SLIMEBALL), 'only little slimes drop slimeballs');
  const craft = (grid) => V.matchRecipe ? V.matchRecipe(grid, 3) : null;
  ok(V.ITEMS[I.BOW] && V.ITEMS[I.ARROW] && V.ITEMS[I.BONE_MEAL], 'bow, arrows and bone meal exist');
  const ids = Object.keys(V.ITEMS).map(Number);
  ok(new Set(ids).size === ids.length && ids.every((id) => !V.isBlockId(id)), 'item ids are unique and never clash with blocks');
}

// ── dimensions ──
{
  const eg = V.worldGenFor(4242, 2, 'ember'), sg = V.worldGenFor(4242, 2, 'sky');
  ok(eg instanceof V.EmberGen && sg instanceof V.SkyGen && V.worldGenFor(4242, 2) instanceof V.WorldGen2, 'each dimension has its own generator');
  const tally = (g) => { const t = {}; for (let i = 0; i < 9; i++) { const b = new Uint8Array(V.VOL), m = new Uint8Array(V.VOL); g.generate((i % 3) - 1, Math.floor(i / 3) - 1, b, m); for (const v of b) t[v] = (t[v] || 0) + 1; } return t; };
  const te = tally(eg), ts = tally(sg);
  ok(te[B.ASHSTONE] > 1000 && te[B.LAVA] > 100 && te[B.EMBER_ORE] > 0, 'the Emberdeep has ashstone, lava and ember ore');
  ok(ts[B.VOIDSTONE] > 1000 && ts[B.SKYMOSS] > 0 && !ts[B.BEDROCK], 'the Skyreach floats: voidstone and skymoss, no bedrock');
  ok(V.portalTarget(B.EMBER_PORTAL, 'over') === 'ember' && V.portalTarget(B.SKY_PORTAL, 'over') === 'sky' && V.portalTarget(B.SKY_PORTAL, 'sky') === 'over', 'portals lead there and back');
  ok(eg.findSpawn().h > V.LAVA_Y && sg.findSpawn().h > 0, 'both dimensions have somewhere to stand');
  ok(V.blockBox(B.EMBER_PORTAL, 0)[2] > 0.3 && V.blockBox(B.EMBER_PORTAL, 1)[0] > 0.3 && !V.BLOCKS[B.EMBER_PORTAL].solid, 'portal sheets are thin and walk-through');
  const w = new V.World(7, 2, 'ember');
  ok(w.dim === 'ember' && w.gen instanceof V.EmberGen, 'a world can be created in another dimension');
}

// ── aetherite ──
{
  const sw = V.ITEMS[V.toolId('sword', 5)], ch = V.ITEMS[V.armorId(3, 1)];
  ok(sw && sw.tool.tier === 5 && sw.dmg > V.ITEMS[V.toolId('sword', 4)].dmg, 'aetherite swords out-hit diamond');
  ok(ch && ch.armor.points > V.ITEMS[V.armorId(2, 1)].armor.points, 'aetherite armor out-protects diamond');
  ok(V.SMELT[I.RAW_AETHER] === I.AETHER_INGOT && !V.canHarvest(B.AETHER_ORE, { id: V.toolId('pickaxe', 3) }) && V.canHarvest(B.AETHER_ORE, { id: V.toolId('pickaxe', 4) }), 'aetherite needs a diamond pickaxe and smelts into ingots');
  const count = (dim) => { const g = V.worldGenFor(99, 2, dim); let n = 0; for (let i = 0; i < 16; i++) { const b = new Uint8Array(V.VOL), m = new Uint8Array(V.VOL); g.generate(i % 4, Math.floor(i / 4), b, m); for (const v of b) if (v === B.AETHER_ORE) n++; } return n; };
  ok(count('ember') > 0 && count('sky') > 0 && count('over') === 0, 'aetherite is found in both new dimensions but not the overworld');
}

// ── bosses ──
{
  const MT = V.MOB_TYPES;
  ok(MT.tyrant.boss && MT.wyrm.boss && MT.tyrant.hp >= 300 && MT.wyrm.hp >= 300, 'two bosses with big health pools');
  const r = () => 0.5;
  ok(MT.tyrant.drops(r).some(([id]) => id === I.TYRANT_HEART) && MT.tyrant.drops(r).some(([id, n]) => id === I.AETHER_INGOT && n >= 3), 'the Cinder Tyrant drops its heart and aetherite');
  ok(MT.wyrm.drops(r).some(([id, n]) => id === I.WYRM_SCALE && n >= 6), 'the Void Wyrm drops scales');
  ok(V.RECIPES.some((rc) => rc.out[0] === I.EMBER_EFFIGY), 'the Ember Effigy can be crafted');
}

// ── guns and the skateboard ──
{
  const ids = [I.SIDEARM, I.REPEATER, I.SCATTERGUN];
  ok(ids.every((id) => V.GUNS[id] && V.GUNS[id].mag > 0 && V.ITEMS[V.GUNS[id].ammo]), 'every gun has a magazine and an ammo type');
  ok(V.GUNS[I.REPEATER].auto && !V.GUNS[I.SIDEARM].auto && V.GUNS[I.SCATTERGUN].pellets > 1 && V.GUNS[I.SCATTERGUN].shells, 'repeater is automatic, scattergun fires pellets and loads shells');
  ok([...ids, I.ROUNDS, I.SHELLS, I.SKATEBOARD].every((id) => V.RECIPES.some((rc) => rc.out[0] === id)), 'guns, ammo and the skateboard can be crafted');
  const inv = new V.Inventory(36); inv.load({ slots: [{ id: I.SIDEARM, count: 1, mag: 7 }] });
  ok(inv.slots[0].mag === 7, "a gun's loaded rounds survive saving and loading");
}

// ── gunsmith bench ──
{
  const st = (id, n = 1) => ({ id, count: n });
  const pistol = [st(I.IRON), st(I.IRON), st(I.IRON), null, st(B.PLANKS), st(I.IRON), null, null, null];
  ok(!V.matchRecipe(pistol, 3) && V.matchRecipe(pistol, 3, 'bench').id === I.SIDEARM, 'guns are made at the gunsmith bench, not a crafting table');
  const benchGrid = [st(I.IRON), st(I.IRON), st(I.IRON), st(B.PLANKS), st(B.TABLE), st(B.PLANKS), st(B.PLANKS), null, st(B.PLANKS)];
  ok(V.matchRecipe(benchGrid, 3).id === B.GUNSMITH, 'the gunsmith bench is made at a crafting table');
  const fit = V.matchRecipe([{ id: I.REPEATER, count: 1, mag: 10 }, st(I.EXT_MAG), null, null, null, null, null, null, null], 3, 'bench');
  ok(fit && fit.stack.att.includes('mag') && fit.stack.mag === 10 && V.magCap(fit.stack) === 45, 'fitting an extended magazine keeps the gun and raises its capacity');
  ok(!V.matchRecipe([{ id: I.REPEATER, count: 1, att: ['mag'] }, st(I.EXT_MAG), null, null, null, null, null, null, null], 3, 'bench'), "the same attachment can't be fitted twice");
  ok([I.SCOPE, I.EXT_MAG, I.SUPPRESSOR, I.FOREGRIP].every((id) => V.RECIPES.some((r) => r.out[0] === id && r.bench)), 'all four attachments are made at the bench');
}

// game data (game/data/*.js): plain JSON-shaped values, every item name resolves
{
  const D = V.VC.D;
  ok(['player', 'presets', 'worldgen', 'mobs', 'guns', 'loot', 'trades'].every((k) => D[k]), 'all data files loaded');
  ok(Object.keys(D).every((k) => JSON.stringify(JSON.parse(JSON.stringify(D[k]))) === JSON.stringify(D[k])), 'data files hold only JSON values');
  ok(V.itemRef('WHEAT') === V.I.WHEAT && V.itemRef('block:WHEAT') === V.B.WHEAT && V.itemRef('tool:pickaxe:3') === V.toolId('pickaxe', 3), 'data names: items win, block: and tool: prefixes work');
  ok(Object.values(V.MOB_TYPES).every((T) => T.drops(Math.random, {}).every(([id, n]) => id > 0 && n >= 0)), 'mob drops resolve');
  ok(Object.values(V.TRADES).every((l) => l.every(([a, , b]) => a > 0 && b > 0)), 'trades resolve');
  let threw = false; try { V.itemRef('NOT_A_THING'); } catch (e) { threw = true; } ok(threw, 'unknown data names are an error');
}

// mob AI state machine (09_physics.js)
{
  const P = { x: sp.x, y: sp.h + 1, z: sp.z }, ctxOn = { canTarget: true, dark: true, sees: true, dt: 0.05 }, ctxOff = { canTarget: false, dark: false, sees: false, dt: 0.05 };
  const z = V.makeMob('zombie', P.x + 4, P.y, P.z);
  ok(z.state === 'idle', 'mob AI: new mobs start idle');
  V.updateMob(w, z, 0.05, P, ctxOn); ok(z.state === 'chase', 'mob AI: hostile near the player chases');
  V.updateMob(w, z, 0.05, P, ctxOff); ok(z.state === 'idle' || z.state === 'wander', 'mob AI: losing the target goes back to idle/wander');
  const sk = V.makeMob('skeleton', P.x + 8, P.y, P.z); V.updateMob(w, sk, 0.05, P, ctxOn); ok(sk.state === 'kite', 'mob AI: archers kite');
  const pig = V.makeMob('pig', P.x + 3, P.y, P.z); pig.panic = 2; V.updateMob(w, pig, 0.05, P, ctxOn); ok(pig.state === 'flee' && pig.walking, 'mob AI: struck animals flee');
  const sp2 = V.makeMob('spider', P.x + 4, P.y, P.z); V.updateMob(w, sp2, 0.05, P, Object.assign({}, ctxOn, { dark: false })); ok(sp2.state !== 'chase', 'mob AI: spiders ignore you in daylight');
  z.dead = 0.01; V.updateMob(w, z, 0.05, P, ctxOn); ok(z.state === 'dead', 'mob AI: dead is a state');
  ok([z, sk, pig, sp2].every((m) => V.MOB_STATES.includes(m.state)), 'mob AI: states come from MOB_STATES');
}

// spawn manager (17_spawn.js) driven by data/spawns.js
{
  vm.runInContext('globalThis.setSlimeSize = (m, s) => { m.size = s; }; globalThis.spawnBoss = () => {};', ctx);
  vm.runInContext(fs.readFileSync(path.join(dir, '17_spawn.js'), 'utf8'), ctx, { filename: '17_spawn.js' });
  const Sp = V.Spawner, P = { x: sp.x, y: sp.h + 1, z: sp.z };
  const far = V.makeMob('zombie', P.x + 100, P.y, P.z), near = V.makeMob('pig', P.x + 5, P.y, P.z), farPig = V.makeMob('pig', P.x + 100, P.y, P.z);
  const kept = Sp.despawn([far, near, farPig], P, 'normal');
  ok(kept.includes(near) && kept.includes(farPig) && !kept.includes(far), 'spawner: hostiles despawn beyond 72 blocks, animals stay to 110');
  ok(!Sp.despawn([V.makeMob('zombie', P.x + 3, P.y, P.z)], P, 'peaceful').length, 'spawner: peaceful removes hostiles');
  const mobs = [], seen = [];
  const off = V.Events.on('mob:spawned', (e) => seen.push(e.group));
  for (let i = 0; i < 60; i++) { Sp.timer = 0; Sp.update(1, { world: w, player: P, mobs, difficulty: 'normal', bosses: {}, light: () => 0 }); }
  off();
  const hostile = mobs.filter((m) => V.MOB_TYPES[m.type].hostile).length;
  ok(hostile > 0 && hostile <= 10, 'spawner: night spawns respect the cap (' + hostile + ')');
  ok(seen.length === mobs.length, 'spawner: every spawn is announced');
  ok(mobs.every((m) => Math.hypot(m.x - P.x, m.z - P.z) <= 57), 'spawner: spawns stay within range');
}

// recorded sounds: every mapping points at a recording that exists
{
  const A = V.VC.D.audio, bank = V.VC.D.sounds || {};
  const used = [...Object.values(A.materials).flatMap((m) => Object.values(m)), ...Object.values(A.names).map((n) => n[0]), A.doors.open, A.doors.close];
  const missing = used.filter((n) => !bank[n] || !bank[n].length);
  ok(!missing.length, 'audio map names only existing recordings: ' + missing.join(','));
  ok(Object.values(bank).every((l) => l.every((b) => typeof b === 'string' && b.length > 200)), 'recordings are non-empty base64');
}

// event bus, state machine and layering rules (PROJECT_RULES.md)
{
  const E = V.Events, got = [];
  const off = E.on('t:a', (d) => got.push(d.n));
  E.on('t:a', (d) => { got.push('second'); });
  E.emit('t:a', { n: 1 }); off(); E.emit('t:a', { n: 2 });
  ok(got.join() === '1,second,second', 'events: on/off/emit in order');
  E.on('t:b', (d) => { d.stop = true; }); E.on('t:b', () => got.push('late'));
  E.emit('t:b', {}); ok(!got.includes('late'), 'events: stop halts later listeners');
  let once = 0; E.once('t:c', () => once++); E.emit('t:c', {}); E.emit('t:c', {});
  ok(once === 1, 'events: once fires once');
  const S = V.GameState, seen = [];
  E.on('state', (d) => seen.push(d.from + '>' + d.to));
  ok(S.current === 'title', 'state: starts on the menu');
  ok(!S.set('play') && S.current === 'title', 'state: menu cannot jump straight to playing');
  ok(S.set('loading') && S.set('play') && S.set('paused') && S.set('play') && S.set('inv') && S.set('play') && S.set('dead') && S.set('play'), 'state: the normal loop is allowed');
  ok(S.simulating, 'state: playing simulates');
  ok(S.set('paused') && !S.simulating, 'state: paused does not simulate');
  ok(S.set('title') && S.current === 'title', 'state: any state can quit to the menu');
  ok(seen[0] === 'title>loading' && seen.length === 10, 'state: every change is announced');
  // gameplay code talks to the HUD/audio only through the event bus
  const src = fs.readFileSync(path.join(dir, '17_game.js'), 'utf8');
  const a = src.indexOf('═ gameplay'), b = src.indexOf('═ loop and presentation');
  ok(a > 0 && b > a, 'game file marks its gameplay section');
  const bad = src.slice(a, b).split('\n').filter((l) => /\bUI\.|\$\(|\bSound\.|\bdocument\./.test(l));
  ok(!bad.length, 'gameplay never calls UI, DOM or audio directly: ' + bad.slice(0, 2).join(' | '));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
