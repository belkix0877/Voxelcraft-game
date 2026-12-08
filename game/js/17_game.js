VC.module('game', function () {
// ───────────────────────── game: loop, input, rules, saves ─────────────────────────
const DAY_LENGTH = 600, REACH = 5;
const IS_MAC = /Mac|iPhone|iPad/.test(navigator.userAgent);
const LAUNCHER = IS_MAC ? 'Voxelcraft.app' : 'Play.bat';
const DIFF_MUL = { peaceful: 0, easy: 0.6, normal: 1, hard: 1.5 };

const G = {
  mode: 'survival', world: null, renderer: null, inv: new Inventory(36), sel: 0, mobs: [], drops: [],
  time: 0.03, day: 1, container: null, cursor: null, freeLook: false, debug: false, hideHud: false,
  player: null, spawn: null, previewSeed: 0, orbit: 0, worldId: null, worldName: '', created: 0, rules: { difficulty: 'normal', keepInventory: true },
  brk: { key: '', p: 0, cd: 0, snd: 0 }, useCd: 0, atkCd: 0, swingT: 0, bob: 0, equip: 0, target: null, mobTarget: null,
  spawnT: 0, saveT: 0, lastSpace: 0, lastFwd: 0, sprintLatch: false, fps: 60, frameMs: 16, dynScale: 1, perfT: 0, perfFrames: 0, perfMs: 0,
  weather: { rain: 0, target: 0, timer: 400, flash: 0, thunderT: 0, drops: [] }, stats: { crafted: 0, mined: 0 }, gpu: null, sleeping: 0, stepDist: 0,
  colCache: new Map(),
};
Object.defineProperty(G, 'state', { get: () => GameState.current, enumerable: true });
const act = (a) => Input.held(a);
const eyeY = (P) => P.y + (P.sneak ? 1.47 : 1.62);
const heldStack = () => G.inv.slots[G.sel];
function newPlayer(x, y, z) {
  return { x, y, z, vx: 0, vy: 0, vz: 0, w: 0.6, h: 1.8, yaw: 0, pitch: 0, onGround: false, hitWall: false, liquid: null,
    health: 20, hunger: 20, exh: 0, regenT: 0, air: 10, maxAir: 10, drownT: 0, fallStart: y, flying: false, kbx: 0, kbz: 0, fov: 0,
    fireT: 0, fireDmgT: 0, lavaT: 0, sneak: false };
}

// ── boot ──
async function boot() {
  Settings.load();
  const S = Settings.d;
  const cv = $('view');
  try { G.renderer = new Renderer(cv, { msaa: S.msaa, mipmaps: S.mipmaps, aniso: S.aniso }); }
  catch (e) {
    document.body.innerHTML = `<div style="padding:40px;font:16px system-ui;color:#f3ecd9;max-width:640px;line-height:1.5">Voxelcraft needs WebGL 2, which this browser couldn't start.<br><br><code>${esc(String(e.message || e))}</code><br><br>Try Microsoft Edge or Google Chrome with hardware acceleration turned on. On Windows, set <code>renderer=software</code> in <code>launcher.ini</code> to run without a graphics card.</div>`;
    return;
  }
  G.gpu = G.renderer.g.gpuInfo(); G.msaaBoot = !!S.msaa;
  if (S.preset === 'auto') { Settings.applyPreset(Settings.autoPreset(G.gpu)); if (G.gpu.software) { S.rd = 3; S.resScale = 0.5; Settings.save(); } }
  UI.init(G.renderer.atlas);
  const fav = document.createElement('link'); fav.rel = 'icon'; fav.href = iconURL(B.GRASS, G.renderer.atlas); document.head.appendChild(fav);
  Workers.init();
  await Store.open();
  await Store.migrateV1();
  $('verLabel').textContent = 'Version ' + VC.version.replace(/\.0$/, '');
  G.applySettings(['guiScale', 'vignette', 'showCoords', 'showFps', 'particles', 'master', 'shading', 'shadows', 'post']);
  resize(); addEventListener('resize', resize);
  bindInput(); bindMenus();
  startPreview();
  G.last = performance.now();
  requestAnimationFrame(frame);
}
// pixels the GPU may shade before the image is scaled up to the screen (Retina and 4K screens)
const PIXEL_BUDGET = { full: Infinity, balanced: 2.2e6, fast: 1.2e6 };
function resize() {
  const cv = $('view'), dpr = Math.min(devicePixelRatio || 1, 2);
  const budget = PIXEL_BUDGET[Settings.d.hidpi] || Infinity, native = innerWidth * innerHeight * dpr * dpr;
  const fit = Math.min(1, Math.sqrt(budget / native));
  const s = Settings.d.resScale * G.dynScale * fit;
  cv.width = Math.max(320, Math.floor(innerWidth * dpr * s)); cv.height = Math.max(200, Math.floor(innerHeight * dpr * s));
  G.pixelRatio = dpr * s;
}
G.applySettings = (keys) => {
  const S = Settings.d, r = G.renderer;
  for (const k of keys) {
    if (['smooth', 'ao', 'leaves', 'tufts'].includes(k) && G.world) for (const c of G.world.chunks.values()) c.dirty = true;
    if (k === 'clouds' && G.world) r.buildClouds(G.world.seed, S.clouds);
    if (k === 'mipmaps' || k === 'aniso') r.setFiltering(S.mipmaps, S.aniso);
    if (k === 'shading') r.setShading(S.shading === 'fast');
    if (k === 'shadows') r.setShadows(S.shadows);
    if (k === 'post') r.setPost(S.post);
    if (k === 'particles') r.particles.max = S.particles === 'all' ? 1200 : S.particles === 'reduced' ? 300 : 0;
    if (k === 'resScale' || k === 'dynRes' || k === 'hidpi') { if (!S.dynRes) G.dynScale = 1; resize(); }
    if (k === 'vignette') $('vignette').classList.toggle('hidden', !S.vignette);
    if (k === 'showCoords') $('coords').classList.toggle('hidden', !S.showCoords);
    if (k === 'showFps') $('fpsBox').classList.toggle('hidden', !S.showFps);
    if (k === 'guiScale') document.body.className = 'gui-' + S.guiScale;
    if (['master', 'music', 'sfx', 'ambient'].includes(k)) Sound.setVolumes({ master: S.master / 100, music: S.music / 100, sfx: S.sfx / 100, ambient: S.ambient / 100 });
    if (k === 'msaa') $('btnRestart').classList.toggle('hidden', !!S.msaa === G.msaaBoot);
  }
  if (keys === GRAPHICS_KEYS) { G.applySettings(['clouds', 'mipmaps', 'particles', 'resScale', 'hidpi', 'msaa', 'shading', 'shadows', 'post']); if (G.world) for (const c of G.world.chunks.values()) c.dirty = true; }
};

function startPreview() {
  G.previewSeed = Math.floor(Math.random() * 2147483647);
  setWorld(new World(G.previewSeed));
  G.spawn = G.world.gen.findSpawn();
  let top = G.spawn.h;
  for (let i = 0; i < 48; i++) { const a = (i / 48) * Math.PI * 2; for (const r of [20, 30, 40]) top = Math.max(top, G.world.gen.column(Math.floor(G.spawn.x + Math.cos(a) * r), Math.floor(G.spawn.z + Math.sin(a) * r)).h); }
  G.orbitY = Math.max(top + 16, SEA + 18); // high enough to clear the treetops
  G.player = null; GameState.set('title'); G.weather.rain = G.weather.target = 0;
  UI.show('scr-title'); $('hud').classList.add('hidden');
}
function setWorld(w) {
  if (G.world) for (const c of G.world.chunks.values()) G.renderer.freeChunk(c);
  Workers.cancel(() => true);
  G.world = w; G.mobs = []; G.drops = []; G.falling = []; G.arrows = []; G.board = null; G.colCache.clear(); G.weather.drops = [];
  w.onFall = (x, y, z, id, meta) => G.falling.push({ id, meta, x: x + 0.5, y, z: z + 0.5, vx: 0, vy: 0, vz: 0, w: 0.98, h: 0.98, age: 0 });
  w.onDecay = (x, y, z, id, meta) => {
    if (G.player && G.mode === 'survival') for (const [did, n] of blockDrops(id, meta, Math.random(), null)) G.drops.push(makeDrop(did, n, x + 0.5, y + 0.5, z + 0.5));
    if (Math.random() < 0.5) burst(x + 0.5, y + 0.5, z + 0.5, BLOCKS[id].tex[1], 4);
  };
  w.onWash = (x, y, z, id, meta) => { if (G.player) for (const [did, n] of blockDrops(id, meta, Math.random(), null)) G.drops.push(makeDrop(did, n, x + 0.5, y + 0.5, z + 0.5)); };
  w.onHarden = (x, y, z) => { Sound.play('fizz', { pos: [x + 0.5, y + 0.5, z + 0.5], vol: 0.6 }); burst(x + 0.5, y + 1, z + 0.5, WHITE_TILE, 8, { color: [0.7, 0.7, 0.7], vy: 1.5, grav: -2, life: 0.9 }); };
  G.renderer.particles.list = [];
  G.renderer.buildClouds(w.seed, Settings.d.clouds);
}

// ── chunk streaming ──
function dispatchMesh(c, prio) {
  const w = G.world, S = Settings.d;
  c.dirty = false; c.meshing = true; const urgent = c.urgent; c.urgent = false;
  const chunks = [], metas = [];
  for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) { const n = w.getChunk(c.cx + dx, c.cz + dz); chunks.push(n.b); metas.push(n.m); }
  Workers.run('mesh', { chunks, metas, cx: c.cx, cz: c.cz, seed: w.seed, gen: w.genVer, dim: w.dim, opts: { smooth: S.smooth, ao: S.ao, fancy: S.leaves === 'fancy', tufts: S.leaves === 'fancy' && S.tufts } }, urgent ? -1e6 : prio, (r) => {
    c.meshing = false;
    if (G.world !== w || w.getChunk(c.cx, c.cz) !== c || !r) { if (!r) c.dirty = true; return; }
    G.renderer.uploadChunk(c, r.layers); c.light = r.light; c.emit = r.emit; c.ticks = r.ticks; c._m = null;
  });
}
function stream(px, pz, radius) {
  const w = G.world, R = radius ?? Settings.d.rd, pcx = Math.floor(px / CS), pcz = Math.floor(pz / CS);
  for (const c of [...w.chunks.values()]) {
    if (Math.max(Math.abs(c.cx - pcx), Math.abs(c.cz - pcz)) > R + 2) { G.renderer.freeChunk(c); w.unload(c); }
  }
  // urgent remeshes (edits) go first
  for (const c of w.chunks.values()) if (c.urgent && c.dirty && c.ready && !c.meshing && w.neighboursReady(c.cx, c.cz)) dispatchMesh(c, -1e6);
  let queued = Workers.queue.length;
  if (queued < 24) {
    const want = [];
    for (let dz = -R - 1; dz <= R + 1; dz++) for (let dx = -R - 1; dx <= R + 1; dx++) want.push([dx * dx + dz * dz, pcx + dx, pcz + dz, Math.max(Math.abs(dx), Math.abs(dz)) <= R]);
    want.sort((a, b) => a[0] - b[0]);
    for (const [d2, cx, cz, inR] of want) {
      if (queued >= 24) break;
      const c = w.getChunk(cx, cz);
      if (!c) { w.request(cx, cz, d2); queued++; continue; }
      if (inR && c.ready && c.dirty && !c.meshing && w.neighboursReady(cx, cz)) { dispatchMesh(c, d2 + 0.5); queued++; }
    }
  }
  Workers.pump(G.state === 'loading' ? 40 : 7);
}

// ── worlds ──
async function startWorld(o) {
  const save = o.save;
  // saves from before 4.1 have no generator version and keep the original terrain
  const genVer = save ? save.gen || 1 : GEN_LATEST;
  // each dimension keeps its own chunks, furnaces and chests; the overworld's live at the top of the save
  G.dim = save && save.dim && DIMS[save.dim] ? save.dim : 'over';
  G.dimData = { over: { chunks: (save && save.chunks) || {}, furnaces: (save && save.furnaces) || [], chests: (save && save.chests) || [] } };
  if (save && save.dims) for (const [k, v] of Object.entries(save.dims)) if (v && DIMS[k]) G.dimData[k] = v;
  if (!G.world || G.world.seed !== (o.seed | 0) || G.world.genVer !== genVer || save || G.dim !== 'over') setWorld(new World(o.seed, genVer, G.dim));
  const w = G.world;
  G.worldId = o.id; G.worldName = o.name; G.created = o.created || Date.now();
  G.mode = o.mode; G.rules = Object.assign({ difficulty: 'normal', keepInventory: true }, o.rules || (save && save.rules) || {});
  G.inv = new Inventory(36); G.sel = 0; G.time = 0.03; G.day = 1; G.mobs = []; G.drops = []; G.falling = []; G.lastDeath = null; G.lastBiome = -1;
  G.weather = { rain: 0, target: 0, timer: 300 + Math.random() * 400, flash: 0, thunderT: 0, drops: [] };
  G.spawn = worldGenFor(w.seed, genVer, 'over').findSpawn();
  G.player = newPlayer(G.spawn.x, G.spawn.h + 1, G.spawn.z);
  G.inPortal = 0; G.portalCd = 0; G.arrows = []; G.bosses = (save && save.bosses) || {};
  if (save) {
    loadDimInto(w, G.dimData[G.dim]);
    G.inv.load(save.inv); G.sel = save.sel || 0; G.time = save.time ?? 0.03; G.day = save.day || 1;
    if (save.spawn) G.spawn = save.spawn;
    G.lastDeath = save.lastDeath || null;
    Object.assign(G.player, save.player || {});
    if (save.weather) Object.assign(G.weather, save.weather, { drops: [] });
  }
  GameState.set('loading'); UI.show('scr-loading'); $('loadTitle').textContent = `Loading ${G.worldName}`;
  const P = G.player;
  await waitForChunks(w, P);
  if (!save) {
    const s = findClearSpawn(w, Math.floor(P.x), Math.floor(P.z));
    P.x = s.x + 0.5; P.z = s.z + 0.5; P.y = s.y + 1; G.spawn = { x: P.x, z: P.z, h: s.y };
  }
  P.fallStart = P.y;
  $('hud').classList.remove('hidden');
  $('modechip').textContent = G.mode;
  UI._vkey = ''; UI.renderHotbar(); UI.renderVitals();
  GameState.set('play');
  showClickToPlay();
  if (!save) { UI.toast('Press E for your inventory · Esc for the menu'); await saveGame(true); }
}
// streams in the 5x5 chunks round the player behind the loading screen
function waitForChunks(w, P) {
  const total = 25;
  return new Promise((resolve) => {
    const step = () => {
      stream(P.x, P.z);
      const pcx = Math.floor(P.x / CS), pcz = Math.floor(P.z / CS);
      let ready = 0;
      for (let dz = -2; dz <= 2; dz++) for (let dx = -2; dx <= 2; dx++) { const c = w.getChunk(pcx + dx, pcz + dz); if (c && c.meshes) ready++; }
      $('loadBar').style.width = (ready / total) * 100 + '%';
      $('loadText').textContent = `${ready} of ${total} nearby chunks ready`;
      if (ready < total) { setTimeout(step, 16); return; }
      resolve();
    };
    step();
  });
}
function loadDimInto(w, d) {
  if (!d) return;
  for (const [k, v] of Object.entries(d.chunks || {})) w.stored.set(k, v);
  for (const [k, f] of d.furnaces || []) w.furnaces.set(k, Object.assign(newFurnace(), f));
  for (const [k, c] of d.chests || []) w.chests.set(k, c);
}
const dimSnapshot = (w) => ({ chunks: w.serializeChunks(), furnaces: [...w.furnaces], chests: [...w.chests] });

// ── dimensions and portals ──
// moves the player to another dimension; with a portal id, arrives at (or builds) a linked portal
async function switchDim(to, portalId, arrive) {
  if (G.traveling || !DIMS[to]) return;
  G.traveling = true;
  const w = G.world, P = G.player, from = G.dim;
  G.dimData[from] = dimSnapshot(w);
  G.dim = to;
  const nw = new World(w.seed, w.genVer, to);
  setWorld(nw); loadDimInto(nw, G.dimData[to]);
  if (arrive) { P.x = arrive.x; P.z = arrive.z; }
  P.vx = P.vy = P.vz = 0;
  GameState.set('loading'); UI.show('scr-loading'); $('loadTitle').textContent = `Travelling to ${DIMS[to].name}`;
  if (document.pointerLockElement) { G.ignoreUnlock = true; document.exitPointerLock(); }
  await waitForChunks(nw, P);
  const ax = Math.floor(P.x), az = Math.floor(P.z);
  if (portalId) {
    const frame = portalId === B.EMBER_PORTAL ? B.BASALT : B.EMBER_BRICKS;
    let spot = findPortalNear(nw, ax, az, portalId, 24);
    if (!spot) spot = buildPortal(nw, arrivalGround(nw, ax, az), frame, portalId);
    P.x = spot.x + 0.5 + (spot.axis ? 1.6 : 0); P.z = spot.z + 0.5 + (spot.axis ? 0 : 1.6); P.y = spot.y;
    P.yaw = spot.axis ? -Math.PI / 2 : Math.PI; P.pitch = 0; // step out facing away from the portal
  } else {
    const g = arrivalGround(nw, ax, az); P.x = g.x + 0.5; P.z = g.z + 0.5; P.y = g.y;
  }
  P.fallStart = P.y; G.portalCd = 4; G.inPortal = 0;
  GameState.set('play'); UI.show('none'); showClickToPlay();
  UI.toast(DIMS[to].name);
  G.traveling = false;
  saveGame(true);
}
// solid ground with headroom near (x, z); in the void, a little platform
function arrivalGround(w, x0, z0) {
  for (let r = 0; r <= 14; r++) for (let dz = -r; dz <= r; dz++) for (let dx = -r; dx <= r; dx++) {
    if (Math.max(Math.abs(dx), Math.abs(dz)) !== r) continue;
    const x = x0 + dx, z = z0 + dz;
    for (let y = CH - 4; y > 2; y--) {
      const id = w.getBlock(x, y, z);
      if (!id || BLOCKS[id].replace || !T_SOLID[id]) continue;
      if (id === B.LAVA || w.getBlock(x, y + 1, z) || w.getBlock(x, y + 2, z) || w.getBlock(x, y + 3, z)) break;
      return { x, y: y + 1, z };
    }
  }
  const y = w.dim === 'ember' ? LAVA_Y + 6 : 40, pad = w.dim === 'sky' ? B.VOIDSTONE : w.dim === 'ember' ? B.ASHSTONE : B.COBBLE;
  for (let dz = -3; dz <= 3; dz++) for (let dx = -3; dx <= 3; dx++) { w.setBlock(x0 + dx, y - 1, z0 + dz, pad); for (let k = 0; k < 5; k++) w.setBlock(x0 + dx, y + k, z0 + dz, 0); }
  return { x: x0, y, z: z0 };
}
function findPortalNear(w, x0, z0, id, r) {
  for (let dz = -r; dz <= r; dz++) for (let dx = -r; dx <= r; dx++) for (let y = 2; y < CH - 2; y++) {
    if (w.getBlock(x0 + dx, y, z0 + dz) !== id || w.getBlock(x0 + dx, y - 1, z0 + dz) === id) continue;
    return { x: x0 + dx, y, z: z0 + dz, axis: w.getMeta(x0 + dx, y, z0 + dz) & 1 };
  }
  return null;
}
// a 4x5 frame with a 2x3 opening facing +z, standing on (x, y, z), with a little landing in front and behind
function buildPortal(w, g, frame, portal) {
  const { x, y, z } = g, floor = w.dim === 'sky' ? B.VOIDSTONE : w.dim === 'ember' ? B.ASHSTONE : B.COBBLE;
  for (let dz = -2; dz <= 2; dz++) for (let i = -2; i <= 3; i++) {
    if (!T_SOLID[w.getBlock(x + i, y - 1, z + dz)]) w.setBlock(x + i, y - 1, z + dz, floor);
    for (let j = 0; j <= 3; j++) if (dz !== 0) w.setBlock(x + i, y + j, z + dz, 0);
  }
  for (let i = -1; i <= 2; i++) for (let j = -1; j <= 3; j++) {
    const edge = i === -1 || i === 2 || j === -1 || j === 3;
    w.setBlock(x + i, y + j, z, edge ? frame : portal, edge ? 0 : 0);
  }
  return { x, y, z, axis: 0 };
}
// lighting a frame: find a rectangular opening (2-5 wide, 3-6 tall) ringed by frame blocks
function lightPortal(w, t, frame, portal) {
  const sx = t.x + t.nx, sy = t.y + t.ny, sz = t.z + t.nz;
  const open = (x, y, z) => { const id = w.getBlock(x, y, z); return id === 0 || (BLOCKS[id].replace && !isLiquid(id)); };
  if (!open(sx, sy, sz)) return false;
  for (const axis of [0, 1]) {
    const ax = axis ? 0 : 1, az = axis ? 1 : 0, at = (i, j) => [sx + ax * i, sy + j, sz + az * i];
    let y0 = 0; while (y0 > -6 && open(...at(0, y0 - 1))) y0--;
    if (w.getBlock(...at(0, y0 - 1)) !== frame) continue;
    let i0 = 0; while (i0 > -6 && open(...at(i0 - 1, y0))) i0--;
    let i1 = 0; while (i1 < 6 && open(...at(i1 + 1, y0))) i1++;
    let j1 = y0; while (j1 < y0 + 7 && open(...at(i0, j1 + 1))) j1++;
    const W = i1 - i0 + 1, H = j1 - y0 + 1;
    if (W < 2 || W > 5 || H < 3 || H > 6) continue;
    let ok = true;
    for (let i = i0 - 1; i <= i1 + 1 && ok; i++) for (let j = y0 - 1; j <= j1 + 1 && ok; j++) {
      const ring = i < i0 || i > i1 || j < y0 || j > j1, corner = (i < i0 || i > i1) && (j < y0 || j > j1);
      if (corner) continue;
      if (ring ? w.getBlock(...at(i, j)) !== frame : !open(...at(i, j))) ok = false;
    }
    if (!ok) continue;
    for (let i = i0; i <= i1; i++) for (let j = y0; j <= j1; j++) w.setBlock(...at(i, j), portal, axis);
    return true;
  }
  return false;
}
// breaking a frame (or anything next to a portal) collapses the connected portal sheet
function collapsePortalsNear(w, x, y, z) {
  for (const [dx, dy, dz] of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) {
    const id = w.getBlock(x + dx, y + dy, z + dz);
    if (id !== B.EMBER_PORTAL && id !== B.SKY_PORTAL) continue;
    const todo = [[x + dx, y + dy, z + dz]]; let n = 0;
    while (todo.length && n < 80) {
      const [px, py, pz] = todo.pop();
      if (w.getBlock(px, py, pz) !== id) continue;
      w.setBlock(px, py, pz, 0); n++;
      for (const [ex, ey, ez] of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) todo.push([px + ex, py + ey, pz + ez]);
    }
    Sound.play('fizz', { pos: [x + 0.5, y + 0.5, z + 0.5] });
  }
}
// nearest dry column with open sky above (not under a tree or in water)
function findClearSpawn(w, x0, z0) {
  for (let r = 0; r <= 14; r++) for (let dz = -r; dz <= r; dz++) for (let dx = -r; dx <= r; dx++) {
    if (Math.max(Math.abs(dx), Math.abs(dz)) !== r) continue;
    const x = x0 + dx, z = z0 + dz, y = w.surfaceY(x, z), top = w.getBlock(x, y, z);
    if (![B.GRASS, B.SAND, B.SNOW_GRASS, B.DIRT].includes(top)) continue;
    let open = true;
    for (let yy = y + 1; yy < CH; yy++) { const id = w.getBlock(x, yy, z); if (id && !BLOCKS[id].replace && id !== B.RED_FLOWER && id !== B.YELLOW_FLOWER && id !== B.BLUE_FLOWER) { open = false; break; } }
    if (open) return { x, y, z };
  }
  return { x: x0, y: w.surfaceY(x0, z0), z: z0 };
}
G.playWorld = async (id) => {
  const list = await Store.list(), meta = list.find((m) => m.id === id);
  const data = await Store.get(id);
  if (!meta || !data) { $('worldsMsg').textContent = "That world couldn't be loaded."; return; }
  startWorld({ id, name: meta.name, seed: data.seed, mode: data.mode === 'creative' ? 'creative' : 'survival', save: data, created: meta.created });
};
function saveData() {
  const P = G.player;
  return {
    v: 2, game: 'voxelcraft', name: G.worldName, seed: G.world.seed, gen: G.world.genVer, mode: G.mode, time: G.time, day: G.day, sel: G.sel, spawn: G.spawn, rules: G.rules,
    savedAt: new Date().toISOString(), weather: { rain: G.weather.rain, target: G.weather.target, timer: G.weather.timer },
    player: { x: P.x, y: P.y, z: P.z, yaw: P.yaw, pitch: P.pitch, health: P.health, hunger: P.hunger, flying: P.flying },
    lastDeath: G.lastDeath || null, inv: G.inv.toJSON(), bosses: G.bosses || {}, ...dimSave(),
  };
}
// the overworld at the top level (as older versions expect), other dimensions under dims
function dimSave() {
  const dd = Object.assign({}, G.dimData || {}, { [G.dim || 'over']: dimSnapshot(G.world) }), over = dd.over || { chunks: {}, furnaces: [], chests: [] };
  const dims = {}; for (const k of ['ember', 'sky']) if (dd[k]) dims[k] = dd[k];
  return { dim: G.dim || 'over', chunks: over.chunks, furnaces: over.furnaces, chests: over.chests, dims };
}
async function saveGame(quiet) {
  if (!G.player || !G.worldId || G.state === 'title' || G.state === 'loading') return false;
  try {
    await Store.put({ id: G.worldId, name: G.worldName, seed: G.world.seed, mode: G.mode, lastPlayed: Date.now(), created: G.created, day: G.day }, saveData());
    if (!quiet) $('pauseMsg').textContent = `Saved at ${new Date().toLocaleTimeString()}`;
    UI.flash('savedot');
    return true;
  } catch (e) {
    $('pauseMsg').textContent = 'Saving failed (storage full or blocked). Use Export world file to keep your progress.';
    return false;
  }
}
function download(name, blob) {
  const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name;
  document.body.appendChild(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(a.href), 4000);
}
function exportData(data, name) {
  const fname = `voxelcraft-${(name || 'world').replace(/[^a-z0-9]+/gi, '-').toLowerCase()}-${new Date().toISOString().slice(0, 10)}.json`;
  download(fname, new Blob([JSON.stringify(data)], { type: 'application/json' }));
  return fname;
}
async function importFile(file) {
  const text = await file.text();
  let s; try { s = JSON.parse(text); } catch (e) { s = null; }
  if (!s || s.game !== 'voxelcraft' || typeof s.seed !== 'number') { $('worldsMsg').textContent = "That file isn't a Voxelcraft world."; return; }
  const id = 'w' + Date.now().toString(36);
  const name = (s.name || file.name.replace(/\.json$/i, '').replace(/^voxelcraft-/, '') || 'Imported world').slice(0, 40);
  await Store.put({ id, name, seed: s.seed, mode: s.mode === 'creative' ? 'creative' : 'survival', lastPlayed: Date.now(), created: Date.now(), day: s.day || 1 }, s);
  UI.selWorld = id; await UI.renderWorlds();
  $('worldsMsg').textContent = `Imported “${name}”.`;
}

// ── menus ──
function seg(id, onPick) {
  for (const b of document.querySelectorAll(`#${id} button`)) b.onclick = () => {
    for (const o of document.querySelectorAll(`#${id} button`)) o.classList.toggle('on', o === b);
    onPick(b.dataset.v); Sound.play('click');
  };
}
const segValue = (id) => document.querySelector(`#${id} button.on`).dataset.v;
function bindMenus() {
  document.addEventListener('pointerdown', () => Sound.init(), { capture: true });
  document.addEventListener('keydown', () => Sound.init(), { capture: true });
  $('btnSingle').onclick = () => { UI.show('scr-worlds'); UI.renderWorlds(); $('worldsMsg').textContent = ''; };
  $('btnSettingsTitle').onclick = () => UI.openSettings('scr-title');
  $('btnWorldsBack').onclick = () => UI.show('scr-title');
  $('btnCreateWorld').onclick = async () => {
    const n = (await Store.list()).length;
    $('cwName').value = n ? `New World ${n + 1}` : 'New World';
    $('cwSeed').value = String(G.previewSeed);
    UI.show('scr-create'); $('cwName').focus(); $('cwName').select();
  };
  seg('cwModeSeg', () => {}); seg('cwDiffSeg', () => {});
  $('btnCreateCancel').onclick = () => UI.show('scr-worlds');
  $('btnCreateGo').onclick = () => {
    const raw = $('cwSeed').value.trim();
    const seed = raw === '' ? Math.floor(Math.random() * 2147483647) : /^-?\d+$/.test(raw) ? Number(raw) | 0 : hashStr(raw);
    startWorld({ id: 'w' + Date.now().toString(36), name: $('cwName').value.trim() || 'New World', seed, mode: segValue('cwModeSeg'),
      rules: { difficulty: segValue('cwDiffSeg'), keepInventory: $('cwKeep').checked } });
  };
  $('btnPlayWorld').onclick = () => UI.selWorld && G.playWorld(UI.selWorld);
  $('btnDeleteWorld').onclick = async () => {
    const list = await Store.list(), m = list.find((x) => x.id === UI.selWorld); if (!m) return;
    if (await UI.confirm(`Delete “${m.name}”? This can't be undone. Export it first if you might want it back.`, 'Delete world')) { await Store.del(m.id); UI.selWorld = null; UI.renderWorlds(); }
  };
  $('btnExportWorld').onclick = async () => {
    const list = await Store.list(), m = list.find((x) => x.id === UI.selWorld); if (!m) return;
    const d = await Store.get(m.id); d.name = m.name;
    $('worldsMsg').textContent = `Exported ${exportData(d, m.name)} to your downloads folder.`;
  };
  $('btnImportWorld').onclick = () => $('fileIn').click();
  $('fileIn').onchange = (e) => { const f = e.target.files[0]; if (f) importFile(f); e.target.value = ''; };
  $('btnClickPlay').onclick = () => requestLock();
  $('btnResume').onclick = () => { requestLock(); if (G.freeLook) { GameState.set('play'); hideOverlays(); } };
  $('btnPauseSettings').onclick = () => UI.openSettings('scr-pause');
  $('btnSettingsDone').onclick = () => { UI.capture = null; UI.show(UI.settingsBack || 'scr-title'); };
  $('btnRestart').onclick = async () => { await saveGame(true); location.reload(); };
  for (const b of document.querySelectorAll('#setTabs button')) b.onclick = () => { UI.settingsTab = b.dataset.tab; UI.capture = null; UI.renderSettings(); Sound.play('click'); };
  $('btnExport').onclick = () => { $('pauseMsg').textContent = `Exported ${exportData(saveData(), G.worldName)} to your downloads folder.`; };
  $('btnMode').onclick = () => {
    G.mode = G.mode === 'survival' ? 'creative' : 'survival';
    if (G.mode === 'survival') G.player.flying = false;
    $('btnMode').textContent = G.mode === 'survival' ? 'Switch to Creative' : 'Switch to Survival';
    $('modechip').textContent = G.mode; UI._vkey = ''; UI.renderVitals();
  };
  $('btnQuit').onclick = async () => { await saveGame(true); startPreview(); };
  $('btnDeadTitle').onclick = async () => { respawn(); await saveGame(true); startPreview(); };
  $('btnRespawn').onclick = () => { if (respawn() !== 'travel') { GameState.set('play'); showClickToPlay(); } };
}
function respawn() {
  const P = G.player;
  // dying in another dimension sends you home to your spawn point
  if (G.dim && G.dim !== 'over') { Object.assign(P, { health: 20, hunger: 20, air: 10, exh: 0, fireT: 0, kbx: 0, kbz: 0 }); UI.renderVitals(); switchDim('over', 0, { x: G.spawn.x, z: G.spawn.z }); return 'travel'; }
  Object.assign(P, { x: G.spawn.x, y: G.spawn.h + 1, z: G.spawn.z, vx: 0, vy: 0, vz: 0, health: 20, hunger: 20, air: 10, exh: 0, fireT: 0, kbx: 0, kbz: 0 });
  P.fallStart = P.y; UI._vkey = ''; UI.renderVitals(); UI.renderHotbar();
}
function showClickToPlay(note) { UI.show('scr-click'); $('lockNote').textContent = note || ''; }
function hideOverlays() { if (G.state === 'play') UI.show('none'); }
function requestLock() {
  const cv = $('view');
  if (G.freeLook || !cv.requestPointerLock) { GameState.set('play'); hideOverlays(); return; }
  try { const p = cv.requestPointerLock({ unadjustedMovement: false }); if (p && p.catch) p.catch(() => lockFailed()); } catch (e) { lockFailed(); }
}
function lockFailed() {
  if (G.state === 'paused' && !G.hadLock) GameState.set('play');
  if (G.hadLock) { if (G.state === 'paused') GameState.set('play'); showClickToPlay('Click once more to grab the mouse.'); return; }
  G.freeLook = true; hideOverlays();
  UI.toast(`Mouse look is blocked here: turn with the arrow keys, or open ${LAUNCHER} for full mouse control`, 0, true);
}
function openPause() {
  if (G.state !== 'play') return;
  GameState.set('paused');
  $('btnMode').textContent = G.mode === 'survival' ? 'Switch to Creative' : 'Switch to Survival';
  $('pauseMsg').textContent = '';
  $('pauseInfo').textContent = `${G.worldName} · Day ${G.day}` + (G.lastDeath ? ` · last death at ${G.lastDeath.x}, ${G.lastDeath.y}, ${G.lastDeath.z}` : '');
  UI.show('scr-pause'); saveGame(true);
}
function openContainer(type, extra) {
  GameState.set('inv');
  UI.openContainer(type, extra); UI.show('scr-inv');
  if (document.pointerLockElement) { G.ignoreUnlock = true; document.exitPointerLock(); }
  Input.clear();
}
function closeContainer() { UI.closeContainer(); GameState.set('play'); UI.show('none'); requestLock(); }

// ── input ──
function bindInput() {
  Input.init($('view'));
  Events.on('input:lock', ({ locked }) => {
    if (locked) { G.hadLock = true; if (G.state === 'paused') GameState.set('play'); hideOverlays(); return; }
    if (G.ignoreUnlock) { G.ignoreUnlock = false; return; }
    Input.clear();
    if (G.state === 'play') openPause();
  });
  Events.on('input:lockerror', () => { if (G.state === 'play' || G.state === 'paused') lockFailed(); });
  Events.on('input:look', ({ dx, dy }) => {
    if (G.state !== 'play' || !Input.locked || !G.player) return;
    const P = G.player, S = Settings.d, zoom = act('zoom') ? 0.3 : 1, s = S.sens * 0.00028 * zoom;
    P.yaw -= dx * s; P.pitch = clamp(P.pitch - dy * s * (S.invertY ? -1 : 1), -1.55, 1.55);
  });
  Events.on('input:button', ({ code, ctrl, onCanvas }) => {
    if (!onCanvas || G.state !== 'play') return;
    if (!Input.locked && !G.freeLook) { requestLock(); return; }
    Input.hold(code, ctrl);
    onAction(Settings.actionFor(code), true);
  });
  Events.on('input:wheel', ({ dir }) => { if (G.state !== 'play') return; G.sel = (G.sel + (dir > 0 ? 1 : 8)) % 9; selChanged(); });
  Events.on('input:key', (ev) => {
    const k = ev.code, a = ev.action;
    if (G.state === 'play' && (k.startsWith('Digit') || a)) ev.event.preventDefault();
    if (G.state === 'inv') { if (a && a.startsWith('hot') && UI.hoverRef) { UI.swapHotbar(Number(a.slice(3)) - 1); return; } if (a === 'inventory' || k === 'Escape') closeContainer(); return; }
    if (G.state === 'paused' && k === 'Escape' && G.freeLook) { GameState.set('play'); hideOverlays(); return; }
    if (G.state !== 'play') return;
    if (k === 'Escape' && G.freeLook) { openPause(); return; }
    Input.hold(k);
    if (!ev.repeat) onAction(a, true);
  });
  Events.on('input:blur', () => { if (G.freeLook && G.state === 'play') openPause(); });
  addEventListener('beforeunload', () => { saveGame(true); });
  document.addEventListener('visibilitychange', () => { if (document.hidden) saveGame(true); });
}
function onAction(a, down) {
  if (!a || !down || !G.player) return;
  const P = G.player;
  if (a.startsWith('hot')) { G.sel = Number(a.slice(3)) - 1; selChanged(); return; }
  switch (a) {
    case 'inventory': openContainer('inv'); break;
    case 'drop': dropHeld(); break;
    case 'debug': G.debug = !G.debug; $('debug').classList.toggle('hidden', !G.debug); if (G.debug) $('coords').classList.add('hidden'); else G.applySettings(['showCoords']); break;
    case 'hideHud': G.hideHud = !G.hideHud; $('hud').style.visibility = G.hideHud ? 'hidden' : ''; break;
    case 'screenshot': G.wantShot = true; break;
    case 'reload': startReload(); break;
    case 'inspect': { const g = gunState(); if (heldGun() && g.reload <= 0) { g.inspect = 2.2; Sound.play('slide', { vol: 0.4 }); } break; }
    case 'perspective': G.view = ((G.view || 0) + 1) % 3; UI.toast(['First person', 'Third person · behind', 'Third person · in front'][G.view]); break;
    case 'fly': if (G.mode === 'creative') toggleFly(); break;
    case 'attack':
      if (heldGun()) { gunState().trigger = true; break; }
      if (G.board && !P.onGround) { boardTrick('Kickflip', 0.42); break; } G.brk.cd = 0; if (G.mobTarget && G.atkCd <= 0) attackMob(G.mobTarget); G.swingT = 0.001; break;
    case 'use': G.useCd = 0; break;
    case 'pick': pickBlock(); break;
    case 'jump':
      if (G.mode === 'creative') { const now = performance.now(); if (now - G.lastSpace < 280) toggleFly(); G.lastSpace = now; }
      break;
    case 'forward': { const now = performance.now(); if (now - G.lastFwd < 260) G.sprintLatch = true; G.lastFwd = now; break; }
  }
}
function toggleFly() { const P = G.player; P.flying = !P.flying; P.vy = 0; UI.toast(P.flying ? 'Flying' : 'Walking'); }
function selChanged() { UI.renderHotbar(); const s = heldStack(); UI.itemName(s ? itemName(s.id) : ''); G.equip = 1; }
function dropHeld() {
  const s = heldStack(); if (!s) return;
  const P = G.player, d = lookDir(P);
  const n = Input.holding('ControlLeft') ? s.count : 1;
  const drop = makeDrop(s.id, n, P.x + d[0] * 0.4, eyeY(P) - 0.3, P.z + d[2] * 0.4, s.dur, true);
  drop.vx = d[0] * 5; drop.vy = d[1] * 5 + 2; drop.vz = d[2] * 5;
  G.drops.push(drop);
  s.count -= n; if (s.count <= 0) G.inv.slots[G.sel] = null;
  UI.renderHotbar();
}
G.dropItem = (id, count, dur) => { const P = G.player; if (!P) return; G.drops.push(makeDrop(id, count, P.x, P.y + 1.2, P.z, dur, true)); };
function pickBlock() {
  const t = G.target; if (!t) return;
  let id = t.id;
  if (id === B.FURNACE_LIT) id = B.FURNACE; if (id === B.WHEAT) id = I.SEEDS; if (id === B.FARMLAND) id = B.DIRT;
  for (let i = 0; i < 9; i++) if (G.inv.slots[i] && G.inv.slots[i].id === id) { G.sel = i; selChanged(); return; }
  if (G.mode === 'creative') { G.inv.slots[G.sel] = mkStack(id, maxStack(id)); selChanged(); return; }
  for (let i = 9; i < 36; i++) if (G.inv.slots[i] && G.inv.slots[i].id === id) { const t2 = G.inv.slots[G.sel]; G.inv.slots[G.sel] = G.inv.slots[i]; G.inv.slots[i] = t2; selChanged(); return; }
}

// ── survival rules ──
function damage(amount, cause, opts = {}) {
  const P = G.player;
  if (G.mode === 'creative' || G.state === 'dead' || amount <= 0) return;
  if (!opts.raw) {
    const pts = G.inv.armorPoints();
    amount *= 1 - Math.min(20, pts) * 0.04;
    if (pts) G.inv.armor.forEach((s, i) => { if (s) { s.dur -= 1; if (s.dur <= 0) { UI.toast(`${itemName(s.id)} broke`, s.id, true); G.inv.armor[i] = null; } } });
  }
  P.health = Math.max(0, P.health - amount);
  P.exh += 0.1;
  UI.flash('hurt'); UI.renderVitals(); Sound.play('hurt');
  if (P.health <= 0) die(cause);
}
function die(cause) {
  const P = G.player;
  GameState.set('dead'); Input.clear();
  G.lastDeath = { x: Math.floor(P.x), y: Math.floor(P.y), z: Math.floor(P.z) };
  if (document.pointerLockElement) { G.ignoreUnlock = true; document.exitPointerLock(); }
  Sound.play('death');
  if (!G.rules.keepInventory && G.mode === 'survival') {
    const all = [...G.inv.slots, ...G.inv.armor].filter(Boolean);
    for (const s of all) G.drops.push(makeDrop(s.id, s.count, P.x, P.y + 0.5, P.z, s.dur));
    G.inv = new Inventory(36);
    $('deathNote').textContent = 'Your items were dropped where you died.';
  } else $('deathNote').textContent = 'Your inventory is kept.';
  $('deathCause').textContent = `${cause} (at ${G.lastDeath.x}, ${G.lastDeath.y}, ${G.lastDeath.z})`;
  UI.show('scr-dead');
}
function eat(stack) {
  const info = ITEMS[stack.id], P = G.player;
  if (!info || !info.food || P.hunger >= 20) return false;
  P.hunger = Math.min(20, P.hunger + info.food);
  stack.count--; if (!stack.count) G.inv.slots[G.sel] = null;
  UI.renderVitals(); UI.renderHotbar(); Sound.play('eat');
  return true;
}
function wearTool(amount) {
  const s = heldStack(); if (!s || s.dur === undefined || G.mode === 'creative') return;
  const full = ITEMS[s.id].dur, before = s.dur;
  s.dur -= amount;
  if (before >= full * 0.1 && s.dur < full * 0.1 && s.dur > 0) UI.toast(`${itemName(s.id)} is about to break`, s.id, true);
  if (s.dur <= 0) { UI.toast(`${itemName(s.id)} broke`, s.id, true); G.inv.slots[G.sel] = null; Sound.play('break', { mat: 'wood' }); }
  UI.renderHotbar();
}
function give(id, n = 1, dur, at) {
  if (!id || n <= 0) return;
  if (at && !Settings.d.autoCollect) { G.drops.push(makeDrop(id, n, at[0], at[1], at[2], dur)); return; }
  const left = G.inv.add(id, n, dur);
  if (left < n) { UI.toast(`+${n - left} ${itemName(id)}`, id); Sound.play('pop', { vol: 0.5 }); }
  if (left) { G.dropItem(id, left, dur); UI.toast('Inventory full', id, true); }
  UI.renderHotbar();
}
function burst(x, y, z, tile, n, opts = {}) {
  if (Settings.d.particles === 'off') return;
  if (Settings.d.particles === 'reduced') n = Math.ceil(n / 3);
  const L = G.world.light(Math.floor(x), Math.floor(y), Math.floor(z));
  for (let i = 0; i < n; i++) G.renderer.particles.spawn(x + (Math.random() - 0.5) * 0.8, y + (Math.random() - 0.5) * 0.8, z + (Math.random() - 0.5) * 0.8, Object.assign({ tile, light: Math.max(L.sky / 15 * G.sky.daylight, L.blk / 15) }, opts));
}

// ── targeting / interaction ──
function lookDir(P) { const cp = Math.cos(P.pitch); return [-Math.sin(P.yaw) * cp, Math.sin(P.pitch), -Math.cos(P.yaw) * cp]; }
function updateTarget() {
  const P = G.player, d = lookDir(P), ey = eyeY(P);
  const hit = raycastVoxel(G.world, P.x, ey, P.z, d[0], d[1], d[2], REACH);
  let best = null, bd = hit ? hit.dist : REACH;
  for (const m of G.mobs) { if (m.dead) continue; for (const b of hitBoxes(m)) { const t = rayEntity(P.x, ey, P.z, d[0], d[1], d[2], b); if (t !== null && t < bd) { bd = t; best = m; } } }
  G.mobTarget = best; G.target = best ? null : hit;
}
function setSlimeSize(m, size) { m.size = size; m.w = m.h = size === 2 ? 0.9 : 0.46; m.hp = size === 2 ? 8 : 3; }
// clear line between two points (for archers)
function lineOfSight(w, x0, y0, z0, x1, y1, z1) {
  const d = Math.hypot(x1 - x0, y1 - y0, z1 - z0), n = Math.ceil(d / 0.4);
  for (let i = 1; i < n; i++) { const t = i / n; if (T_OPAQUE[w.getBlock(Math.floor(x0 + (x1 - x0) * t), Math.floor(y0 + (y1 - y0) * t), Math.floor(z0 + (z1 - z0) * t))]) return false; }
  return true;
}
// arrows fly in an arc; aimed ones lead a little upward to make up for the drop
function shootArrow(x, y, z, tx, ty, tz, from, dmg, dir) {
  let vx, vy, vz;
  const speed = from === 'player' ? 34 : 22;
  if (dir) { vx = dir[0] * speed; vy = dir[1] * speed; vz = dir[2] * speed; }
  else {
    const dx = tx - x, dz = tz - z, dh = Math.hypot(dx, dz), t = dh / speed;
    vx = (dx / dh) * speed; vz = (dz / dh) * speed; vy = (ty - y) / Math.max(t, 0.05) + 10 * t;
    vx += (Math.random() - 0.5) * 1.2; vz += (Math.random() - 0.5) * 1.2;
  }
  (G.arrows || (G.arrows = [])).push({ x, y, z, vx, vy, vz, from, dmg, life: 30, stuck: 0 });
  Sound.play('bow', { pos: [x, y, z] });
}
function updateArrows(dt) {
  const w = G.world, P = G.player;
  if (!G.arrows) return;
  for (const a of G.arrows) {
    a.life -= dt;
    if (a.stuck) { a.stuck += dt; continue; }
    if (a.kind) { updateBolt(a, dt); continue; }
    a.vy -= 20 * dt;
    const steps = 3;
    for (let s = 0; s < steps && !a.stuck && a.life > 0; s++) {
      a.x += (a.vx * dt) / steps; a.y += (a.vy * dt) / steps; a.z += (a.vz * dt) / steps;
      if (T_SOLID[w.getBlock(Math.floor(a.x), Math.floor(a.y), Math.floor(a.z))]) { a.stuck = 0.001; a.life = Math.min(a.life, 20); Sound.play('dig', { mat: 'wood', pos: [a.x, a.y, a.z], vol: 0.4 }); break; }
      if (a.from === 'mob' && P && G.state !== 'dead' && Math.abs(a.x - P.x) < 0.4 && Math.abs(a.z - P.z) < 0.4 && a.y > P.y && a.y < P.y + 1.8) {
        if (G.mode === 'survival') { damage(a.dmg, 'An arrow got you.'); const l = Math.hypot(a.vx, a.vz) || 1; P.kbx = (a.vx / l) * 5; P.kbz = (a.vz / l) * 5; }
        a.life = 0; break;
      }
      if (a.from === 'player') for (const m of G.mobs) {
        if (m.dead || !hitBoxes(m).some((b) => Math.abs(a.x - b.x) <= b.w / 2 + 0.15 && Math.abs(a.z - b.z) <= b.w / 2 + 0.15 && a.y >= b.y && a.y <= b.y + b.h)) continue;
        m.hp -= a.dmg; m.hurt = 0.35; m.angry = 30; const l = Math.hypot(a.vx, a.vz) || 1; m.kbx = (a.vx / l) * 5; m.kbz = (a.vz / l) * 5; m.vy = 4;
        if (!MOB_TYPES[m.type].hostile) { m.panic = 4; m.ai = 0; }
        Sound.play(m.type === 'pig' || m.type === 'cow' || m.type === 'sheep' ? m.type : 'hurt', { pos: [m.x, m.y + 1, m.z], vol: 0.8 });
        if (m.hp <= 0) killMob(m);
        a.life = 0; break;
      }
    }
  }
  G.arrows = G.arrows.filter((a) => a.life > 0 && a.y > -10);
}
// fireballs and void orbs: fly straight (orbs curve toward you) and burst on contact
function updateBolt(a, dt) {
  const w = G.world, P = G.player;
  if (a.kind === 'orb' && P) { const dx = P.x - a.x, dy = eyeY(P) - 0.4 - a.y, dz = P.z - a.z, l = Math.hypot(dx, dy, dz) || 1, sp = Math.hypot(a.vx, a.vy, a.vz); a.vx += (dx / l * sp - a.vx) * dt * 0.9; a.vy += (dy / l * sp - a.vy) * dt * 0.9; a.vz += (dz / l * sp - a.vz) * dt * 0.9; }
  a.x += a.vx * dt; a.y += a.vy * dt; a.z += a.vz * dt;
  if (Math.random() < dt * 30) burst(a.x, a.y, a.z, WHITE_TILE, 1, { color: a.kind === 'fire' ? [1, 0.55, 0.15] : [0.65, 0.45, 1], glow: true, vx: 0, vy: 0.3, vz: 0, grav: 0, life: 0.4, size: 0.14, collide: false });
  const hitPlayer = P && G.state !== 'dead' && Math.hypot(a.x - P.x, a.y - (P.y + 0.9), a.z - P.z) < 1;
  if (hitPlayer || T_SOLID[w.getBlock(Math.floor(a.x), Math.floor(a.y), Math.floor(a.z))] || a.life <= 0) {
    a.life = 0;
    Sound.play('boom', { pos: [a.x, a.y, a.z], vol: 0.6 });
    burst(a.x, a.y, a.z, WHITE_TILE, 14, { color: a.kind === 'fire' ? [1, 0.5, 0.15] : [0.6, 0.4, 1], glow: true, vy: 2, grav: 1, life: 0.6, size: 0.16 });
    const d = P ? Math.hypot(a.x - P.x, a.y - (P.y + 0.9), a.z - P.z) : 99;
    if (d < 2.6 && G.mode === 'survival') { damage(a.dmg * (1 - d / 3.2), a.kind === 'fire' ? 'A fireball got you.' : 'A void orb got you.'); if (a.kind === 'fire') P.fireT = Math.max(P.fireT || 0, 2); }
  }
}
function killMob(m) {
  m.dead = 0.001;
  const T = MOB_TYPES[m.type], P = G.player;
  // a boss's spoils land at your feet (the wyrm dies over the void)
  const dx = T.boss ? P.x : m.x, dy = T.boss ? P.y + 1 : m.y + 0.5, dz = T.boss ? P.z : m.z;
  for (const [id, n] of T.drops(Math.random, m)) if (n > 0) G.drops.push(makeDrop(id, n, dx + (Math.random() - 0.5), dy, dz + (Math.random() - 0.5)));
  if (T.boss) {
    G.bosses[m.type] = true;
    UI.toast(`${T.name} has fallen!`); Sound.play('chime'); Sound.play('boom', { vol: 1 });
    for (const q of [m, ...(m.segs || [])]) burst(q.x, q.y + q.h * 0.5, q.z, WHITE_TILE, 14, { color: m.type === 'wyrm' ? [0.7, 0.5, 1] : [1, 0.6, 0.2], glow: true, vy: 2, grav: -2, life: 1.4, size: 0.2 });
    saveGame(true);
  }
  burst(m.x, m.y + m.h * 0.5, m.z, WHITE_TILE, 12, { color: m.type === 'slime' ? [0.45, 0.85, 0.35] : [0.85, 0.85, 0.85], vy: 1, grav: -1, size: 0.15, life: 0.8 });
  // big slimes split into little ones
  if (m.type === 'slime' && m.size > 1) for (let i = 0; i < 2 + Math.floor(Math.random() * 2); i++) {
    const s = makeMob('slime', m.x + (Math.random() - 0.5) * 0.6, m.y + 0.2, m.z + (Math.random() - 0.5) * 0.6); setSlimeSize(s, 1); s.vy = 4; s.angry = 30; G.mobs.push(s);
  }
}
// ── bosses ──
function spawnBoss(type, x, y, z) {
  const m = makeMob(type, x, y, z), T = MOB_TYPES[type];
  m.maxHp = T.hp; m.state = 'idle'; m.fireCd = 3; m.sumCd = 8; m.slamCd = 9; m.spitCd = 4; m.diveCd = 8; m.ang = 0; m.vel = [0, 0, 0]; m.trail = []; m.segs = [];
  G.mobs.push(m);
  Sound.play('roar', { vol: 1 }); UI.toast(`${T.name} awakens!`);
  return m;
}
function shootBolt(kind, x, y, z, tx, ty, tz, speed, dmg) {
  const dx = tx - x, dy = ty - y, dz = tz - z, l = Math.hypot(dx, dy, dz) || 1;
  (G.arrows || (G.arrows = [])).push({ kind, x, y, z, vx: (dx / l) * speed, vy: (dy / l) * speed, vz: (dz / l) * speed, from: 'mob', dmg, life: 7, stuck: 0 });
  Sound.play(kind === 'fire' ? 'fireball' : 'stalker', { pos: [x, y, z], vol: 0.8 });
}
function updateBoss(m, dt, canTarget) {
  const P = G.player, w = G.world, T = MOB_TYPES[m.type];
  if (m.hurt > 0) m.hurt -= dt;
  if (m.dead > 0) { m.dead += dt; m.y -= dt * 2; return; }
  m.attackCd -= dt; m.cast = Math.max(0, (m.cast || 0) - dt * 2);
  if (!m.enraged && m.hp < m.maxHp / 2) { m.enraged = true; UI.toast(`${T.name} is enraged!`); Sound.play('roar', { vol: 1 }); }
  const rage = m.enraged ? 1.6 : 1, tx = P.x, ty = eyeY(P), tz = P.z, dist = Math.hypot(tx - m.x, tz - m.z);
  if (m.type === 'tyrant') {
    // hover above you at a distance, hurl fireballs, call imps; enraged, it slams down on you
    let gx = m.x, gz = m.z, gy = P.y + 3.4;
    if (m.state === 'slamUp') { gy = P.y + 8; gx = tx; gz = tz; if ((m.st -= dt) <= 0) m.state = 'slamDown'; }
    if (m.state === 'slamDown') {
      m.vy = -22; m.vx *= 0.9; m.vz *= 0.9;
      moveEntity(w, m, dt, 0);
      if (m.onGround || m.y < P.y - 2) {
        m.state = 'idle'; Sound.play('boom', { vol: 1 });
        for (let i = 0; i < 24; i++) { const a = (i / 24) * Math.PI * 2; burst(m.x + Math.cos(a) * 2, m.y + 0.3, m.z + Math.sin(a) * 2, WHITE_TILE, 1, { color: [1, 0.5, 0.15], glow: true, vx: Math.cos(a) * 8, vz: Math.sin(a) * 8, vy: 1, grav: 2, life: 0.6, size: 0.2 }); }
        if (canTarget && Math.hypot(P.x - m.x, P.z - m.z) < 5 && Math.abs(P.y - m.y) < 3) { damage(T.dmg, 'The Cinder Tyrant crushed you.'); P.vy = 9; const l = Math.hypot(P.x - m.x, P.z - m.z) || 1; P.kbx = ((P.x - m.x) / l) * 12; P.kbz = ((P.z - m.z) / l) * 12; }
      }
      return;
    }
    if (m.state !== 'slamUp') {
      const want = dist > 10 ? 1 : dist < 6 ? -1 : 0, a = Math.atan2(tx - m.x, tz - m.z), side = Math.sin(G.renderTime * 0.4) * 0.7;
      gx = m.x + Math.sin(a) * want * 3 + Math.cos(a) * side; gz = m.z + Math.cos(a) * want * 3 - Math.sin(a) * side;
    }
    const sp = T.speed * rage;
    m.vx += (clamp((gx - m.x) * 1.5, -sp, sp) - m.vx) * Math.min(1, dt * 3);
    m.vz += (clamp((gz - m.z) * 1.5, -sp, sp) - m.vz) * Math.min(1, dt * 3);
    m.vy += (clamp((gy - m.y) * 2, -5, 5) - m.vy) * Math.min(1, dt * 3);
    moveEntity(w, m, dt, 0);
    m.yaw = Math.atan2(tx - m.x, tz - m.z);
    if (!canTarget) return;
    if ((m.fireCd -= dt * rage) <= 0) { m.fireCd = 2.4; m.cast = 1; shootBolt('fire', m.x, m.y + 2.3, m.z, tx, ty - 0.4, tz, 12, 4.5); }
    if ((m.sumCd -= dt) <= 0) {
      m.sumCd = 11; m.cast = 1; Sound.play('imp', { pos: [m.x, m.y + 2, m.z] });
      for (let i = 0; i < (m.enraged ? 3 : 2); i++) G.mobs.push(makeMob('imp', m.x + (Math.random() - 0.5) * 4, m.y + 1, m.z + (Math.random() - 0.5) * 4));
    }
    if (m.enraged && m.state === 'idle' && (m.slamCd -= dt) <= 0) { m.slamCd = 7 + Math.random() * 3; m.state = 'slamUp'; m.st = 1.4; Sound.play('roar', { vol: 0.7 }); }
    if (dist < 2.2 && Math.abs(P.y - m.y - 1) < 2.5 && m.attackCd <= 0) { m.attackCd = 1.2; damage(T.dmg * 0.6, 'The Cinder Tyrant got you.'); P.fireT = Math.max(P.fireT || 0, 3); }
  } else if (m.type === 'wyrm') {
    // circles the island, spits void orbs, and dives at you
    let gx, gy, gz, speed;
    if (m.state === 'dive') {
      gx = tx; gy = ty; gz = tz; speed = 19 * (m.enraged ? 1.15 : 1);
      m.st -= dt;
      if (m.st <= 0 || Math.hypot(tx - m.x, ty - m.y, tz - m.z) < 2) { m.state = 'climb'; m.st = 2.5; }
    } else {
      m.ang += dt * 0.42 * (m.enraged ? 1.3 : 1);
      gx = Math.cos(m.ang) * 34; gz = Math.sin(m.ang) * 34; gy = 52 + Math.sin(m.ang * 2) * 4; speed = 12;
      if (m.state === 'climb' && (m.st -= dt) <= 0) m.state = 'circle';
      if (canTarget && m.state !== 'climb' && Math.hypot(P.x, P.z) < 70) {
        if ((m.spitCd -= dt * rage) <= 0) { m.spitCd = 3.6; m.spit = 0.6; shootBolt('orb', m.x, m.y, m.z, tx, ty, tz, 11, 5); }
        if ((m.diveCd -= dt * rage) <= 0) { m.diveCd = 9 + Math.random() * 4; m.state = 'dive'; m.st = 3.5; Sound.play('roar', { vol: 0.8 }); }
      }
    }
    m.spit = Math.max(0, (m.spit || 0) - dt);
    const v = m.vel, dx = gx - m.x, dy = gy - (m.y + 0.8), dz = gz - m.z, l = Math.hypot(dx, dy, dz) || 1;
    for (let k = 0; k < 3; k++) v[k] += ([dx, dy, dz][k] / l * speed - v[k]) * Math.min(1, dt * (m.state === 'dive' ? 3 : 1.6));
    m.x += v[0] * dt; m.y += v[1] * dt; m.z += v[2] * dt; m.vx = v[0]; m.vy = v[1]; m.vz = v[2];
    m.yaw = Math.atan2(v[0], v[2]); m.pitch = Math.atan2(v[1], Math.hypot(v[0], v[2]));
    // the body follows the head's path
    const tr = m.trail, last = tr[0];
    if (!last || Math.hypot(last[0] - m.x, last[1] - m.y, last[2] - m.z) > 0.3) { tr.unshift([m.x, m.y + 0.8, m.z]); if (tr.length > 240) tr.pop(); }
    const N = 13, gap = 1.3; m.segs.length = 0;
    let acc = 0, idx = 0;
    for (let i = 1; i <= N; i++) {
      const want = i * gap;
      while (idx < tr.length - 1 && acc + Math.hypot(tr[idx + 1][0] - tr[idx][0], tr[idx + 1][1] - tr[idx][1], tr[idx + 1][2] - tr[idx][2]) < want) { acc += Math.hypot(tr[idx + 1][0] - tr[idx][0], tr[idx + 1][1] - tr[idx][1], tr[idx + 1][2] - tr[idx][2]); idx++; }
      const p = tr[Math.min(idx, tr.length - 1)] || [m.x, m.y + 0.8, m.z], sz = i === N ? 0.8 : 1.3;
      m.segs.push({ x: p[0], y: p[1] - sz / 2, z: p[2], w: sz, h: sz, i, owner: m });
    }
    if (canTarget && m.attackCd <= 0 && Math.hypot(tx - m.x, ty - 0.6 - (m.y + 0.8), tz - m.z) < 2.4) {
      m.attackCd = 1.3; damage(T.dmg, 'The Void Wyrm got you.');
      const sl = Math.hypot(v[0], v[2]) || 1; P.kbx = (v[0] / sl) * 12; P.kbz = (v[2] / sl) * 12; P.vy = 7;
    }
  }
}
// a mob's hit boxes: itself, plus the wyrm's body segments
const hitBoxes = (m) => (m.segs && m.segs.length ? [m, ...m.segs] : [m]);
function attackMob(m) {
  const s = heldStack(), info = s && ITEMS[s.id], P = G.player;
  let dmg = info && info.dmg ? info.dmg : 1;
  const crit = !P.onGround && P.vy < -1 && !P.liquid;
  if (crit) dmg *= 1.5;
  m.hp -= dmg; m.hurt = 0.35; G.atkCd = 0.42; m.angry = 30;
  const dx = m.x - P.x, dz = m.z - P.z, l = Math.hypot(dx, dz) || 1;
  m.kbx = (dx / l) * 7; m.kbz = (dz / l) * 7; m.vy = 5.5;
  if (!MOB_TYPES[m.type].hostile) { m.panic = 4; m.ai = 0; }
  if (info && info.tool) wearTool(info.tool.type === 'sword' ? 1 : 2);
  P.exh += 0.1;
  Sound.play(m.type === 'pig' || m.type === 'cow' || m.type === 'sheep' ? m.type : 'hurt', { pos: [m.x, m.y + 1, m.z], vol: 0.8 });
  if (crit) burst(m.x, m.y + m.h * 0.7, m.z, WHITE_TILE, 8, { color: [1, 0.9, 0.5], size: 0.07 });
  if (m.hp <= 0) killMob(m);
}
const SUPPORT_OK = (id, below) => {
  const s = BLOCKS[id].support;
  if (!s || s === 'attach') return true;
  return s.includes(below);
};
function removeBlockAt(x, y, z, byPlayer) {
  setTimeout(() => G.world && collapsePortalsNear(G.world, x, y, z), 0);
  const w = G.world, id = w.getBlock(x, y, z), meta = w.getMeta(x, y, z);
  const held = heldStack(), at = [x + 0.5, y + 0.5, z + 0.5];
  if (G.mode === 'survival' && (byPlayer ? canHarvest(id, held) : true)) for (const [did, n] of blockDrops(id, meta, Math.random(), byPlayer ? held : null)) give(did, n, undefined, at);
  const k = `${x},${y},${z}`;
  if (id === B.FURNACE || id === B.FURNACE_LIT) { const f = w.furnaces.get(k); if (f) for (const s of [f.input, f.fuel, f.output]) if (s) G.drops.push(makeDrop(s.id, s.count, ...at, s.dur)); w.furnaces.delete(k); }
  if (id === B.CHEST) { const c = w.chests.get(k); if (c) for (const s of c.slots) if (s) G.drops.push(makeDrop(s.id, s.count, ...at, s.dur)); w.chests.delete(k); }
  w.setBlock(x, y, z, 0); // neighbouring water flows in by itself
  burst(x + 0.5, y + 0.5, z + 0.5, id === B.DOOR ? TILE.door_bottom : BLOCKS[id].tex[1], 18);
  // a door is two blocks: take the other half with it
  if (id === B.DOOR) { const oy = meta & DOOR_TOP ? y - 1 : y + 1; if (w.getBlock(x, oy, z) === B.DOOR) w.setBlock(x, oy, z, 0); }
  // things that were resting on or hanging from this block break too
  const above = w.getBlock(x, y + 1, z);
  const aSup = above && BLOCKS[above].support;
  if (aSup && aSup !== 'wall' && (aSup !== 'attach' || w.getMeta(x, y + 1, z) === 0)) removeBlockAt(x, y + 1, z, false);
  for (let f = 0; f < 4; f++) {
    const [dx, dz] = FACING_DIR[f], nx = x - dx, nz = z - dz;
    if (w.getBlock(nx, y, nz) === B.TORCH && w.getMeta(nx, y, nz) === f + 1) removeBlockAt(nx, y, nz, false);
    // ladders hang on the wall behind them
    const lx = x + dx, lz = z + dz;
    if (w.getBlock(lx, y, lz) === B.LADDER && (w.getMeta(lx, y, lz) & 3) === f) removeBlockAt(lx, y, lz, false);
  }
}
function breakBlock(t) {
  const id = t.id, held = heldStack();
  Sound.play('break', { mat: BLOCKS[id].sound, pos: [t.x + 0.5, t.y + 0.5, t.z + 0.5] });
  if (G.mode === 'survival') {
    const tool = toolOf(held);
    if (tool && BLOCKS[id].hard > 0) wearTool(tool.type === 'sword' ? 2 : 1);
    G.player.exh += 0.005; G.stats.mined++;
  }
  removeBlockAt(t.x, t.y, t.z, true);
}
function updateBreaking(dt) {
  const b = G.brk;
  if (heldGun()) { b.key = ''; b.p = 0; return; }
  b.cd -= dt; b.snd -= dt;
  const t = G.target;
  if (!act('attack') || !t) { b.key = ''; b.p = 0; return; }
  if (G.mobTarget) return;
  const key = `${t.x},${t.y},${t.z}`;
  if (G.mode === 'creative') { if (b.cd <= 0) { breakBlock(t); b.cd = 0.2; G.swingT = 0.001; } return; }
  if (b.cd > 0) return;
  const bt = breakTime(t.id, heldStack());
  if (bt === Infinity) { b.p = 0; return; }
  if (key !== b.key) { b.key = key; b.p = 0; }
  b.p += dt / bt;
  if (G.swingT <= 0) G.swingT = 0.001;
  if (b.snd <= 0) { b.snd = 0.24; Sound.play('dig', { mat: BLOCKS[t.id].sound, pos: [t.x + 0.5, t.y + 0.5, t.z + 0.5], vol: 0.6 }); if (Math.random() < 0.5) burst(t.x + 0.5 + t.nx * 0.5, t.y + 0.5 + t.ny * 0.5, t.z + 0.5 + t.nz * 0.5, BLOCKS[t.id].tex[1], 2); }
  if (b.p >= 1) { breakBlock(t); b.key = ''; b.p = 0; b.cd = 0.15; }
}
function facingFromYaw(yaw) {
  const fx = Math.sin(yaw), fz = Math.cos(yaw); // direction pointing back at the player
  return Math.abs(fx) > Math.abs(fz) ? (fx > 0 ? 3 : 1) : (fz > 0 ? 0 : 2);
}
function sleepIn(x, y, z) {
  const P = G.player;
  G.spawn = { x: x + 0.5, z: z + 0.5, h: y };
  if (G.sky.daylight > 0.5 && G.weather.rain < 0.8) { UI.toast('Spawn point set. You can only sleep at night.'); return; }
  if (G.mobs.some((m) => !m.dead && MOB_TYPES[m.type].hostile && Math.hypot(m.x - P.x, m.y - P.y, m.z - P.z) < 10)) { UI.toast("You can't sleep with monsters nearby", 0, true); return; }
  G.sleeping = 2.6; $('fade').style.opacity = 1; Sound.play('chime');
}
function updateUse(dt) {
  G.useCd -= dt;
  if (!act('use') || G.useCd > 0) return;
  G.useCd = 0.25;
  const w = G.world, P = G.player, held = heldStack(), info = held && ITEMS[held.id];
  if (held && GUNS[held.id]) return; // right-click aims a gun (see updateGun)
  // the skateboard: hop on, hop off, or spin it in the air
  if (held && held.id === I.SKATEBOARD) {
    Input.keys.delete(Settings.d.keys.use);
    if (G.board) { if (P.onGround) dismount(); else boardTrick('360 Shuvit', 0.5); }
    else if (P.onGround && !P.liquid) { G.board = { heading: P.yaw, speed: Math.hypot(P.vx, P.vz), air: [], cur: null, lastY: P.y }; Sound.play('land', { vol: 0.5 }); UI.toast('Push with W · jump to ollie · in the air: click to kickflip, right-click to spin, sneak to grab'); }
    return;
  }
  // talk to a villager to trade
  if (G.mobTarget && G.mobTarget.type === 'villager' && !G.mobTarget.dead) {
    Input.keys.delete(Settings.d.keys.use);
    const m = G.mobTarget; m.walking = false; m.yaw = Math.atan2(P.x - m.x, P.z - m.z); m.ai = 4;
    Sound.play('villager', { pos: [m.x, m.y + 1.5, m.z] });
    openContainer('trade', { villager: m });
    return;
  }
  // shears on sheep
  if (G.mobTarget && info && info.tool && info.tool.type === 'shears' && G.mobTarget.type === 'sheep' && !G.mobTarget.sheared) {
    const m = G.mobTarget; m.sheared = true; m.regrow = 120 + Math.random() * 120;
    G.drops.push(makeDrop(B.WOOL, 1 + Math.floor(Math.random() * 3), m.x, m.y + 1, m.z)); wearTool(1); Sound.play('sheep', { pos: [m.x, m.y, m.z] }); G.swingT = 0.001; return;
  }
  const t = G.target;
  if (t && BLOCKS[t.id].interact && !(P.sneak && held)) {
    Input.keys.delete(Settings.d.keys.use);
    const k = `${t.x},${t.y},${t.z}`, kind = BLOCKS[t.id].interact;
    if (kind === 'table') openContainer('table');
    else if (kind === 'gunsmith') openContainer('gunsmith');
    else if (kind === 'furnace') { if (!w.furnaces.has(k)) w.furnaces.set(k, newFurnace()); openContainer('furnace', { f: w.furnaces.get(k), fkey: k }); }
    else if (kind === 'chest') {
      if (!w.chests.has(k)) {
        // structure chests carry a loot table in their meta until first opened
        const meta = w.getMeta(t.x, t.y, t.z), table = (meta >> 2) & 15, slots = new Array(27).fill(null);
        if (table) {
          const R = mulberry32(hash3(t.x, t.y, t.z, w.seed + 77) * 4294967296 | 0);
          for (const [id, n] of rollLoot(table, t.x, t.y, t.z, w.seed)) { let i = Math.floor(R() * 27), tries = 0; while (slots[i] && tries++ < 27) i = (i + 1) % 27; slots[i] = mkStack(id, Math.min(n, maxStack(id))); }
          w.setMeta(t.x, t.y, t.z, meta & 3);
        }
        w.chests.set(k, { slots });
      }
      openContainer('chest', { chest: w.chests.get(k) });
    }
    else if (kind === 'bed') sleepIn(t.x, t.y, t.z);
    else if (kind === 'door') toggleDoor(t.x, t.y, t.z);
    return;
  }
  if (info && info.food && G.mode === 'survival') { if (eat(held)) G.swingT = 0.001; return; }
  // the Ember Effigy calls up the Cinder Tyrant, but only in the Emberdeep
  if (held && held.id === I.EMBER_EFFIGY) {
    G.useCd = 1;
    if (w.dim !== 'ember') { UI.toast('The effigy only stirs in the Emberdeep', held.id, true); return; }
    if (G.mobs.some((m) => m.type === 'tyrant' && !m.dead)) { UI.toast('The Cinder Tyrant is already here', held.id, true); return; }
    const d = lookDir(P), x = Math.floor(P.x + d[0] * 8), z = Math.floor(P.z + d[2] * 8), y = w.surfaceY(x, z) + 1;
    for (let i = 0; i < 30; i++) burst(x + 0.5, y + Math.random() * 3, z + 0.5, WHITE_TILE, 1, { color: [1, 0.5, 0.1], glow: true, vy: 3, grav: -1, life: 1.2, size: 0.25 });
    spawnBoss('tyrant', x + 0.5, y + 1, z + 0.5);
    if (G.mode !== 'creative') { G.inv.slots[G.sel] = null; UI.renderHotbar(); }
    return;
  }
  // lighting a portal frame
  if (held && (held.id === I.EMBER_STRIKER || held.id === I.RIFT_KEY) && G.target) {
    const frame = held.id === I.EMBER_STRIKER ? B.BASALT : B.EMBER_BRICKS, portal = held.id === I.EMBER_STRIKER ? B.EMBER_PORTAL : B.SKY_PORTAL;
    if (G.target.id === frame && lightPortal(w, G.target, frame, portal)) {
      wearTool(1); Sound.play('fizz'); Sound.play('chime');
      burst(G.target.x + 0.5 + G.target.nx, G.target.y + 1, G.target.z + 0.5 + G.target.nz, WHITE_TILE, 16, { color: portal === B.EMBER_PORTAL ? [1, 0.6, 0.2] : [0.7, 0.5, 1], glow: true, vy: 1.5, grav: -1, life: 1 });
    } else UI.toast(held.id === I.EMBER_STRIKER ? 'Strike the inside of a basalt frame (2x3 opening or larger)' : 'Use it on the inside of an ember brick frame (2x3 opening or larger)', held.id, true);
    G.swingT = 0.001; return;
  }
  // the bow: shoot where you look, using an arrow (free in creative)
  if (held && held.id === I.BOW) {
    if (G.mode !== 'creative' && !G.inv.count(I.ARROW)) { UI.toast('You need arrows', I.ARROW, true); G.useCd = 0.6; return; }
    if (G.mode !== 'creative') { G.inv.take(I.ARROW, 1); wearTool(1); UI.renderHotbar(); }
    const d = lookDir(P);
    shootArrow(P.x + d[0] * 0.4, eyeY(P) - 0.1, P.z + d[2] * 0.4, 0, 0, 0, 'player', 6, d);
    G.useCd = 0.7; G.swingT = 0.001; return;
  }
  // bone meal ripens crops, grows saplings and sprouts flowers
  if (held && held.id === I.BONE_MEAL && G.target) {
    const t = G.target, id = t.id;
    let used = false;
    if (id === B.WHEAT && w.getMeta(t.x, t.y, t.z) < 7) { w.setMeta(t.x, t.y, t.z, Math.min(7, w.getMeta(t.x, t.y, t.z) + 3 + Math.floor(Math.random() * 3))); used = true; }
    else if (id === B.OAK_SAPLING || id === B.BIRCH_SAPLING || id === B.PINE_SAPLING) { if (Math.random() < 0.45) growTree(id, t.x, t.y, t.z); used = true; }
    else if (id === B.GRASS) {
      for (let i = 0; i < 10; i++) { const x = t.x + Math.floor(Math.random() * 5) - 2, z = t.z + Math.floor(Math.random() * 5) - 2, y = t.y; if (w.getBlock(x, y, z) === B.GRASS && w.getBlock(x, y + 1, z) === 0) w.setBlock(x, y + 1, z, Math.random() < 0.7 ? B.TALL_GRASS : [B.RED_FLOWER, B.YELLOW_FLOWER, B.BLUE_FLOWER][Math.floor(Math.random() * 3)]); }
      used = true;
    }
    if (used) {
      burst(t.x + 0.5, t.y + 1, t.z + 0.5, WHITE_TILE, 8, { color: [0.6, 1, 0.5], glow: true, vy: 1, grav: -1, life: 0.7, size: 0.08 });
      if (G.mode !== 'creative') { G.inv.take(I.BONE_MEAL, 1); UI.renderHotbar(); }
      G.swingT = 0.001; return;
    }
  }
  // buckets
  if (held && held.id === I.BUCKET) {
    const d = lookDir(P), lh = raycastVoxel(w, P.x, eyeY(P), P.z, d[0], d[1], d[2], REACH, true);
    if (lh && (lh.id === B.WATER || lh.id === B.LAVA) && lh.meta === 0) {
      w.setBlock(lh.x, lh.y, lh.z, 0);
      const full = lh.id === B.WATER ? I.WATER_BUCKET : I.LAVA_BUCKET;
      if (G.mode === 'survival') { held.count--; if (!held.count) G.inv.slots[G.sel] = mkStack(full); else give(full, 1); }
      Sound.play(lh.id === B.WATER ? 'splash' : 'fizz', { vol: 0.6 }); UI.renderHotbar();
    }
    return;
  }
  if (!t) return;
  // hoe tills grass/dirt
  if (info && info.tool && info.tool.type === 'hoe') {
    if ((t.id === B.GRASS || t.id === B.DIRT) && t.ny === 1 && w.getBlock(t.x, t.y + 1, t.z) === 0) {
      w.setBlock(t.x, t.y, t.z, B.FARMLAND); wearTool(1); Sound.play('step', { mat: 'gravel' }); G.swingT = 0.001;
    } else if (t.id === B.TALL_GRASS && w.getBlock(t.x, t.y - 1, t.z) === B.GRASS) {
      removeBlockAt(t.x, t.y, t.z, true); w.setBlock(t.x, t.y - 1, t.z, B.FARMLAND); wearTool(1); G.swingT = 0.001;
    }
    return;
  }
  const placeId = held ? (isBlockId(held.id) ? held.id : info && info.places) : 0;
  if (!placeId) return;
  if (placeId === B.LADDER || placeId === B.DOOR) { placeSpecial(placeId, t, held, info); return; }
  let x = t.x + t.nx, y = t.y + t.ny, z = t.z + t.nz;
  const tb = BLOCKS[t.id];
  if (tb.replace && t.id !== B.WATER && t.id !== B.LAVA) { x = t.x; y = t.y; z = t.z; }
  // slab on slab of the same kind makes a full block
  if (BLOCKS[placeId].slabOf && t.id === placeId && t.ny === 1) { w.setBlock(t.x, t.y, t.z, BLOCKS[placeId].slabOf); consumePlaced(held, info); Sound.play('place', { mat: BLOCKS[placeId].sound }); G.swingT = 0.001; return; }
  if (y < 0 || y >= CH) return;
  const cur = w.getBlock(x, y, z);
  if (cur !== 0 && !BLOCKS[cur].replace) return;
  const pb = BLOCKS[placeId];
  const below = w.getBlock(x, y - 1, z);
  let meta = 0;
  if (pb.support === 'attach') {
    if (t.ny === 1 && T_SOLID[w.getBlock(x, y - 1, z)]) meta = 0;
    else if (t.ny === 0) { const f = [[0, -1], [1, 0], [0, 1], [-1, 0]].findIndex(([dx, dz]) => dx === t.nx && dz === t.nz); if (f < 0 || !T_SOLID[t.id]) return; meta = 1 + [2, 3, 0, 1][f]; }
    else return;
  } else if (!SUPPORT_OK(placeId, below)) return;
  if (pb.facing) meta = facingFromYaw(P.yaw);
  if (LEAVES.includes(placeId)) meta = LEAF_PLAYER; // placed leaves never decay
  if (pb.axis) meta = t.nx ? 1 : t.nz ? 2 : 0; // logs lie along the face they're placed against
  if (pb.solid) {
    if (boxOverlapsBlock(P, x, y, z)) return;
    for (const m of G.mobs) if (!m.dead && boxOverlapsBlock(m, x, y, z)) return;
  }
  if (cur && BLOCKS[cur].replace && cur !== B.WATER && cur !== B.LAVA) removeBlockAt(x, y, z, false);
  if (placeId === B.WATER && w.dim === 'ember') { // too hot for water: it boils away
    Sound.play('fizz', { pos: [x + 0.5, y + 0.5, z + 0.5] });
    burst(x + 0.5, y + 0.6, z + 0.5, WHITE_TILE, 10, { color: [0.85, 0.85, 0.85], vy: 1.5, grav: -2, life: 0.9 });
    consumePlaced(held, info); G.swingT = 0.001; return;
  }
  w.setBlock(x, y, z, placeId, meta);
  if (placeId === B.FURNACE) w.furnaces.set(`${x},${y},${z}`, newFurnace());
  Sound.play('place', { mat: pb.sound, pos: [x + 0.5, y + 0.5, z + 0.5] });
  consumePlaced(held, info);
  G.swingT = 0.001;
}
// ladders go on the side of a block, doors stand two blocks tall
function placeSpecial(id, t, held, info) {
  const w = G.world, P = G.player, tb = BLOCKS[t.id];
  let x = t.x + t.nx, y = t.y + t.ny, z = t.z + t.nz;
  if (tb.replace && !isLiquid(t.id)) { x = t.x; y = t.y; z = t.z; }
  const free = (bx, by, bz) => { const c = w.getBlock(bx, by, bz); return by >= 0 && by < CH && (c === 0 || BLOCKS[c].replace); };
  if (!free(x, y, z)) return;
  if (id === B.LADDER) {
    if (t.ny !== 0 || !T_OPAQUE[t.id]) return;
    const f = FACING_DIR.findIndex(([dx, dz]) => dx === t.nx && dz === t.nz);
    if (f < 0) return;
    if (w.getBlock(x, y, z)) removeBlockAt(x, y, z, false);
    w.setBlock(x, y, z, B.LADDER, f);
  } else {
    if (!free(x, y + 1, z) || !T_SOLID[w.getBlock(x, y - 1, z)]) return;
    if (boxOverlapsBlock(P, x, y, z) || boxOverlapsBlock(P, x, y + 1, z)) return;
    const f = facingFromYaw(P.yaw);
    for (const yy of [y, y + 1]) if (w.getBlock(x, yy, z)) removeBlockAt(x, yy, z, false);
    w.setBlock(x, y, z, B.DOOR, f); w.setBlock(x, y + 1, z, B.DOOR, f | DOOR_TOP);
  }
  Sound.play('place', { mat: 'wood', pos: [x + 0.5, y + 0.5, z + 0.5] });
  consumePlaced(held, info);
  G.swingT = 0.001;
}
function toggleDoor(x, y, z) {
  const w = G.world, m = w.getMeta(x, y, z), by = m & DOOR_TOP ? y - 1 : y;
  const open = !(w.getMeta(x, by, z) & DOOR_OPEN);
  for (const yy of [by, by + 1]) if (w.getBlock(x, yy, z) === B.DOOR) w.setMeta(x, yy, z, (w.getMeta(x, yy, z) & ~DOOR_OPEN) | (open ? DOOR_OPEN : 0));
  Sound.play('door', { pos: [x + 0.5, by + 1, z + 0.5], open });
  G.swingT = 0.001;
}
function consumePlaced(held, info) {
  if (G.mode !== 'survival') return;
  if (info && info.empties) { G.inv.slots[G.sel] = mkStack(info.empties); }
  else { held.count--; if (!held.count) G.inv.slots[G.sel] = null; }
  UI.renderHotbar();
}

// ── player movement ──
function onClimbable(w, e) {
  const hw = e.w / 2 + 0.02;
  for (let y = Math.floor(e.y); y <= Math.floor(e.y + e.h * 0.9); y++) for (const [ox, oz] of [[-hw, -hw], [hw, -hw], [-hw, hw], [hw, hw], [0, 0]]) {
    if (BLOCKS[w.getBlock(Math.floor(e.x + ox), y, Math.floor(e.z + oz))].climb) return true;
  }
  return false;
}
function updatePlayer(dt) {
  const P = G.player, w = G.world, S = Settings.d;
  if (!w.isReady(Math.floor(P.x), Math.floor(P.z))) return;
  const ui = G.state !== 'play';
  const fwd = ui ? 0 : (act('forward') ? 1 : 0) - (act('back') ? 1 : 0);
  const str = ui ? 0 : (act('right') ? 1 : 0) - (act('left') ? 1 : 0);
  if (!ui) {
    const k = Input.keys;
    P.yaw += ((k.has('ArrowLeft') ? 1 : 0) - (k.has('ArrowRight') ? 1 : 0)) * 2.4 * dt;
    P.pitch = clamp(P.pitch + ((k.has('ArrowUp') ? 1 : 0) - (k.has('ArrowDown') ? 1 : 0)) * 1.8 * dt, -1.55, 1.55);
  }
  if (fwd <= 0) G.sprintLatch = false;
  P.liquid = liquidAt(w, P);
  P.sneak = !ui && act('sneak') && !P.flying;
  const canSprint = G.mode === 'creative' || P.hunger > 6;
  const sprint = !ui && (act('sprint') || G.sprintLatch) && fwd > 0 && canSprint && !P.liquid && !P.flying && !P.sneak;
  const speed = P.flying ? (sprint || act('sprint') && fwd > 0 ? 18 : 10.5) : P.liquid === 'lava' ? 1.4 : P.liquid ? 2.4 : P.sneak ? 1.3 : sprint ? 5.7 : 4.3;
  let mx = -Math.sin(P.yaw) * fwd + Math.cos(P.yaw) * str, mz = -Math.cos(P.yaw) * fwd - Math.sin(P.yaw) * str;
  const ml = Math.hypot(mx, mz); if (ml > 0) { mx /= ml; mz /= ml; }
  const a = 1 - Math.exp(-(P.onGround || P.flying || P.liquid ? 14 : 4) * dt);
  // flowing water carries you along
  const cur = !P.flying && P.liquid ? w.flowAt(Math.floor(P.x), Math.floor(P.y + 0.3), Math.floor(P.z)) : null;
  const cx = cur ? cur[0] * (P.liquid === 'lava' ? 0.6 : 1.8) : 0, cz = cur ? cur[2] * (P.liquid === 'lava' ? 0.6 : 1.8) : 0;
  P.vx += (mx * speed + P.kbx + cx - P.vx) * a; P.vz += (mz * speed + P.kbz + cz - P.vz) * a;
  const BD = G.board;
  if (BD && (P.liquid || P.flying || !heldStack() || heldStack().id !== I.SKATEBOARD)) dismount();
  else if (BD) {
    // the board carves toward where you look, builds speed as you push and coasts to a stop
    if (P.onGround) {
      BD.heading += clamp(wrapAngle(P.yaw - BD.heading), -2.8 * dt, 2.8 * dt);
      if (fwd > 0) BD.speed += 6.5 * dt; else if (fwd < 0) BD.speed -= 11 * dt;
      BD.speed -= (0.45 + BD.speed * 0.035) * dt;
      if (BD.lastY - P.y > 0.3) BD.speed += 1.2; // rolling down a step
    }
    BD.lastY = P.y;
    BD.speed = clamp(BD.speed, 0, 12);
    P.vx = -Math.sin(BD.heading) * BD.speed + P.kbx; P.vz = -Math.cos(BD.heading) * BD.speed + P.kbz;
    if (BD.cur) { BD.cur.t += dt; if (BD.cur.t >= BD.cur.dur) { BD.air.push(BD.cur.name); BD.cur = null; } }
    if (!P.onGround && P.sneak && !BD.air.includes('Grab')) BD.air.push('Grab');
    if (P.onGround && BD.speed > 0.8 && (G.rollT = (G.rollT || 0) - dt) <= 0) { G.rollT = 0.14; Sound.play('roll', { vol: Math.min(1, BD.speed / 10) * 0.45 }); }
  }
  P.kbx *= Math.pow(0.01, dt); P.kbz *= Math.pow(0.01, dt);
  const jump = !ui && act('jump'), down = !ui && act('sprint');
  const onLadder = !P.flying && onClimbable(w, P);
  if (onLadder) {
    // climb with forward or jump, hold sneak to stay put, otherwise slide down slowly
    P.vy = jump || (fwd > 0 && P.hitWall) ? 3 : P.sneak ? 0 : Math.max(P.vy - GRAVITY * dt, -2.2);
    P.fallStart = P.y;
  } else if (P.flying) {
    const target = (jump ? 8 : 0) - (down ? 8 : 0);
    P.vy += (target - P.vy) * (1 - Math.exp(-12 * dt));
  } else if (P.liquid) {
    P.vy -= GRAVITY * (P.liquid === 'lava' ? 0.3 : 0.22) * dt;
    if (jump) P.vy = Math.min(P.vy + 26 * dt, P.liquid === 'lava' ? 2 : 3.4);
    P.vy *= Math.exp(-2.2 * dt);
    if (jump && P.hitWall) P.vy = 6.5;
  } else {
    P.vy = Math.max(P.vy - GRAVITY * dt, -TERMINAL);
    if ((jump || (S.autoJump && P.hitWall && fwd > 0 && !G.board)) && P.onGround) {
      P.vy = G.board ? 9.2 : 8.6; P.exh += sprint ? 0.2 : 0.05;
      if (G.board) { Sound.play('ollie'); G.board.air = []; G.board.cur = null; } // ollie
    }
  }
  const wasGround = P.onGround, ox = P.x, oy = P.y, oz = P.z;
  moveEntity(w, P, dt, P.flying ? 0 : G.board ? 0.55 : 0.6);
  if (G.board) {
    if (P.hitWall && G.board.speed > 3) { Sound.play('land', { vol: 0.6 }); G.board.speed *= 0.2; }
    if (!wasGround && P.onGround) boardLand();
  }
  // sneaking keeps you from stepping off ledges
  if (P.sneak && wasGround && !P.onGround && P.vy <= 0) {
    const probe = { x: P.x, y: oy, z: P.z, w: P.w, h: P.h };
    if (!supportedAt(w, probe, P.x, oz)) P.x = ox;
    if (!supportedAt(w, probe, P.x, P.z)) P.z = oz;
    P.y = oy; P.vy = 0; P.onGround = true; P.fallStart = oy;
  }
  if (P.flying && P.onGround && G.mode === 'creative' && down) P.flying = false;
  // footsteps
  if (P.onGround && ml > 0 && !P.liquid && !G.board) {
    G.stepDist += Math.hypot(P.x - ox, P.z - oz);
    if (G.stepDist > (sprint ? 2.1 : 1.7)) { G.stepDist = 0; const under = w.getBlock(Math.floor(P.x), Math.floor(P.y - 0.2), Math.floor(P.z)); if (under) Sound.play('step', { mat: BLOCKS[under].sound, vol: P.sneak ? 0.25 : 0.55 }); }
  } else if (P.liquid === 'water' && ml > 0) { G.stepDist += dt; if (G.stepDist > 0.7) { G.stepDist = 0; Sound.play('swim', { vol: 0.5 }); } }
  // landing, fall damage, splashes
  if (P.onGround || P.liquid || P.flying) {
    const fall = P.fallStart - P.y;
    if (!wasGround && P.onGround && !P.liquid && !P.flying && fall > 3.5) damage(Math.floor(fall - 3), 'You hit the ground too hard.', { raw: true });
    if (P.liquid === 'water' && fall > 2) { Sound.play('splash', { vol: Math.min(1, fall / 8) }); burst(P.x, P.y + 0.3, P.z, TILE.water, 10, { vy: 4 }); }
    P.fallStart = P.y;
  } else P.fallStart = Math.max(P.fallStart, P.y);
  // fire and lava
  if (P.liquid === 'lava') { P.fireT = 4; P.lavaT -= dt; if (P.lavaT <= 0) { P.lavaT = 0.5; damage(4, 'You tried to swim in lava.'); Sound.play('fizz'); } }
  if (P.liquid === 'water') P.fireT = 0;
  if (P.fireT > 0) { P.fireT -= dt; P.fireDmgT -= dt; if (P.fireDmgT <= 0 && P.liquid !== 'lava') { P.fireDmgT = 1; damage(1, 'You burned to death.', { raw: true }); } if (Math.random() < dt * 20) burst(P.x, P.y + Math.random() * 1.6, P.z, WHITE_TILE, 1, { color: [1, 0.55, 0.15], glow: true, grav: -3, life: 0.4, size: 0.12 }); }
  // hunger, regen, breath
  if (G.mode === 'survival') {
    const diff = G.rules.difficulty;
    const moving = ml > 0 && (P.onGround || P.liquid);
    if (diff !== 'peaceful') P.exh += dt * (1 / 90 + (moving ? 1 / 120 : 0) + (sprint ? 1 / 14 : 0)) * (diff === 'hard' ? 1.3 : diff === 'easy' ? 0.7 : 1);
    if (P.exh >= 1) { P.exh -= 1; P.hunger = Math.max(0, P.hunger - 1); UI.renderVitals(); }
    P.regenT += dt;
    if (P.regenT >= (diff === 'peaceful' ? 1 : 3)) {
      P.regenT = 0;
      if ((P.hunger >= 18 || diff === 'peaceful') && P.health < 20) { P.health = Math.min(20, P.health + 1); P.exh += 0.6; UI.renderVitals(); }
      else if (P.hunger <= 0 && P.health > (diff === 'hard' ? 0 : diff === 'normal' ? 1 : 10)) damage(1, 'You starved.', { raw: true });
    }
    const head = w.getBlock(Math.floor(P.x), Math.floor(eyeY(P)), Math.floor(P.z));
    if (head === B.WATER) { P.air -= dt; if (P.air <= 0) { P.air = 0; P.drownT += dt; if (P.drownT >= 1) { P.drownT = 0; damage(2, 'You ran out of air.', { raw: true }); } } }
    else P.air = Math.min(P.maxAir, P.air + dt * 4);
    UI.renderVitals();
  }
  P.fov += ((sprint || (P.flying && act('sprint') && fwd > 0) ? 10 : 0) - P.fov) * (1 - Math.exp(-8 * dt));
  if (ml > 0 && P.onGround) G.bob += dt * (sprint ? 13 : P.sneak ? 6 : 10);
  // portals: stand in one for a moment to travel; falling out of the world is fatal
  const pf = w.getBlock(Math.floor(P.x), Math.floor(P.y + 0.2), Math.floor(P.z)), ph = w.getBlock(Math.floor(P.x), Math.floor(P.y + 1.4), Math.floor(P.z));
  const portalId = pf === B.EMBER_PORTAL || pf === B.SKY_PORTAL ? pf : ph === B.EMBER_PORTAL || ph === B.SKY_PORTAL ? ph : 0;
  if (portalId && G.state === 'play') {
    G.inPortal += dt; G.portalFx = portalId;
    if (G.inPortal > (G.mode === 'creative' ? 1 : 2.5) && G.portalCd <= 0 && !G.traveling) switchDim(portalTarget(portalId, G.dim), portalId);
  } else { G.inPortal = Math.max(0, G.inPortal - dt * 2); G.portalCd -= dt; }
  $('portalfx').style.opacity = Math.min(0.85, G.inPortal / 2.5);
  $('portalfx').style.background = G.portalFx === B.SKY_PORTAL ? 'radial-gradient(circle, rgba(140,100,255,.2), rgba(70,30,160,.9))' : 'radial-gradient(circle, rgba(255,160,60,.2), rgba(200,60,10,.9))';
  if (P.y < -12) { if (G.mode === 'creative') { P.y = CH + 4; P.vy = 0; } else damage(1000, 'You fell out of the world.', { raw: true }); }
  // for the character model: walk cycle from ground speed, and a body that follows the head
  const gs = Math.hypot(P.vx, P.vz);
  P.walking = gs > 0.4 && (P.onGround || P.liquid);
  P.walkPhase = (P.walkPhase || 0) + (P.walking ? gs * dt * 2.3 : 0);
  if (G.bodyYaw === undefined) G.bodyYaw = P.yaw;
  const dy = wrapAngle(P.yaw - G.bodyYaw);
  if (P.walking) G.bodyYaw += dy * Math.min(1, dt * 10);
  else if (Math.abs(dy) > 0.8) G.bodyYaw += (dy - Math.sign(dy) * 0.8);
}
// ── guns ──
const gunState = () => G.gun || (G.gun = { cd: 0, reload: 0, reloadDur: 1, inspect: 0, ads: 0, kick: 0, spread: 0, flash: 0, pump: 0, lastId: 0, trigger: false, rs: 0 });
const heldGun = () => { const s = heldStack(); return s && GUNS[s.id] ? s : null; };
const magOf = (s) => s.mag ?? magCap(s);
function startReload() {
  const s = heldGun(), g = gunState();
  if (!s || g.reload > 0) return;
  const spec = GUNS[s.id];
  if (magOf(s) >= magCap(s)) return;
  if (G.mode !== 'creative' && !G.inv.count(spec.ammo)) { UI.toast(`No ${itemName(spec.ammo).toLowerCase()}`, spec.ammo, true); Sound.play('dryfire'); return; }
  g.inspect = 0; g.reloadDur = spec.reload; g.reload = spec.reload; g.rs = 0;
  if (spec.shells) Sound.play('pump', { vol: 0.5 });
}
function updateGun(dt) {
  const g = gunState(), s = heldGun(), P = G.player;
  g.flash = Math.max(0, g.flash - dt); g.kick *= Math.exp(-dt * 11); g.cd -= dt; g.pump = Math.max(0, g.pump - dt);
  if (!s) { g.ads = 0; g.reload = 0; g.inspect = 0; g.lastId = 0; g.trigger = false; return; }
  const spec = GUNS[s.id];
  if (g.lastId !== s.id) { g.lastId = s.id; g.reload = 0; g.inspect = 0; g.cd = 0.35; g.spread = spec.spread; }
  const aiming = act('use') && G.state === 'play' && g.reload <= 0 && P.fov < 4;
  g.ads += ((aiming ? 1 : 0) - g.ads) * Math.min(1, dt * 12);
  g.spread = Math.max(spec.spread, g.spread - dt * Math.max(spec.spread, 0.02) * 5);
  if (g.inspect > 0) g.inspect -= dt;
  if (g.reload > 0) {
    // tube-fed guns load shell by shell (and a shot cuts it short); magazines swap in one go
    if (spec.shells && g.trigger && magOf(s) > 0) { g.reload = 0; }
    else {
      g.reload -= dt;
      const p = 1 - g.reload / g.reloadDur;
      if (!spec.shells) {
        if (g.rs === 0 && p > 0.2) { g.rs = 1; Sound.play('magout'); }
        if (g.rs === 1 && p > 0.68) { g.rs = 2; Sound.play('magin'); }
        if (g.rs === 2 && p > 0.88) { g.rs = 3; Sound.play('slide'); }
      }
      if (g.reload <= 0) {
        const need = magCap(s) - magOf(s), have = G.mode === 'creative' ? need : G.inv.count(spec.ammo);
        if (spec.shells) {
          if (have > 0) { if (G.mode !== 'creative') G.inv.take(spec.ammo, 1); s.mag = magOf(s) + 1; Sound.play('shell'); }
          if (magOf(s) < magCap(s) && (G.mode === 'creative' || G.inv.count(spec.ammo) > 0)) { g.reload = g.reloadDur; } else { Sound.play('pump'); g.pump = 0.5; }
        } else {
          const n = Math.min(need, have);
          if (G.mode !== 'creative') G.inv.take(spec.ammo, n);
          s.mag = magOf(s) + n;
        }
        UI.renderHotbar();
      }
      g.trigger = false;
      return;
    }
  }
  if (G.state === 'play' && (spec.auto ? act('attack') : g.trigger) && g.cd <= 0) fireGun(s, spec, g);
  g.trigger = false;
}
function fireGun(s, spec, g) {
  const P = G.player, w = G.world;
  if (magOf(s) <= 0) { Sound.play('dryfire'); g.cd = 0.3; startReload(); return; }
  s.mag = magOf(s) - 1; g.cd = spec.rate; g.inspect = 0;
  if (spec.pump) g.pump = 0.55;
  const d = lookDir(P), ex = P.x, ey = eyeY(P), ez = P.z;
  const moving = Math.hypot(P.vx, P.vz) > 1;
  const spread = g.spread * (1 - g.ads * (hasAtt(s, 'scope') ? 0.85 : 0.65)) * (P.onGround ? 1 : 2.2) * (moving ? 1.35 : 1) * (hasAtt(s, 'grip') ? 0.8 : 1);
  for (let k = 0; k < spec.pellets; k++) {
    // a random direction inside the spread cone
    const a = Math.random() * Math.PI * 2, r = Math.sqrt(Math.random()) * spread;
    // u: sideways (d x up), v: d's own up (u x d)
    let u = [-d[2], 0, d[0]]; const ul = Math.hypot(u[0], u[2]) || 1; u = [u[0] / ul, 0, u[2] / ul];
    const v = [u[1] * d[2] - u[2] * d[1], u[2] * d[0] - u[0] * d[2], u[0] * d[1] - u[1] * d[0]];
    const ca = Math.cos(a) * r, sa = Math.sin(a) * r;
    const dir = [d[0] + u[0] * ca + v[0] * sa, d[1] + u[1] * ca + v[1] * sa, d[2] + u[2] * ca + v[2] * sa];
    const dl = Math.hypot(...dir); dir[0] /= dl; dir[1] /= dl; dir[2] /= dl;
    hitscan(ex, ey, ez, dir, spec);
  }
  const steady = hasAtt(s, 'grip') ? 0.55 : 1, quiet = hasAtt(s, 'muzzle');
  g.spread += spec.spreadAdd * steady;
  P.pitch = clamp(P.pitch + spec.recoil * steady * (1 - g.ads * 0.4), -1.55, 1.55); P.yaw += (Math.random() - 0.5) * spec.recoil * steady * 0.6;
  g.kick = steady; g.flash = quiet ? 0 : 0.06;
  Sound.play('gun_' + spec.kind, { vol: quiet ? 0.25 : 1 });
  // a brass casing flicks out to the right, smoke drifts from the muzzle
  const rx = Math.cos(P.yaw), rz = -Math.sin(P.yaw);
  if (!spec.pump) burst(ex + d[0] * 0.5 + rx * 0.25, ey - 0.2, ez + d[2] * 0.5 + rz * 0.25, WHITE_TILE, 1, { color: [0.85, 0.65, 0.25], vx: rx * 2.5, vz: rz * 2.5, vy: 2.5, grav: 14, life: 0.9, size: 0.05 });
  burst(ex + d[0] * 1.1, ey - 0.15 + d[1] * 1.1, ez + d[2] * 1.1, WHITE_TILE, 2, { color: [0.7, 0.7, 0.7], vx: d[0], vz: d[2], vy: 0.6, grav: -0.5, life: 0.7, size: 0.1, collide: false });
}
function hitscan(ex, ey, ez, d, spec) {
  const w = G.world, range = 90;
  const hit = raycastVoxel(w, ex, ey, ez, d[0], d[1], d[2], range);
  let bd = hit ? hit.dist : range, best = null, bb = null;
  for (const m of G.mobs) { if (m.dead) continue; for (const b of hitBoxes(m)) { const t = rayEntity(ex, ey, ez, d[0], d[1], d[2], b); if (t !== null && t < bd) { bd = t; best = m; bb = b; } } }
  const hx = ex + d[0] * bd, hy = ey + d[1] * bd, hz = ez + d[2] * bd;
  // a faint tracer
  for (let i = 1; i < 4; i++) { const t = Math.min(bd, i * 4 + Math.random() * 3); burst(ex + d[0] * t, ey - 0.1 + d[1] * t, ez + d[2] * t, WHITE_TILE, 1, { color: [1, 0.9, 0.6], glow: true, vx: 0, vy: 0, vz: 0, grav: 0, life: 0.06, size: 0.04, collide: false }); }
  if (best) {
    const head = !MOB_TYPES[best.type].boss && bb === best && hy > best.y + best.h * 0.78;
    const dmg = spec.dmg * (head ? 2 : 1) * (bd > 40 ? 0.7 : 1);
    best.hp -= dmg; best.hurt = 0.3; best.angry = 30;
    if (!MOB_TYPES[best.type].boss) { best.kbx += d[0] * 2.5; best.kbz += d[2] * 2.5; }
    if (!MOB_TYPES[best.type].hostile) { best.panic = 4; best.ai = 0; }
    burst(hx, hy, hz, WHITE_TILE, head ? 8 : 4, { color: head ? [1, 0.25, 0.2] : [0.75, 0.15, 0.12], size: 0.07, life: 0.5 });
    Sound.play(head ? 'headshot' : 'hitmark', { vol: 0.5 });
    if (best.hp <= 0 && !best.dead) killMob(best);
  } else if (hit) {
    const bl = BLOCKS[hit.id];
    burst(hx - d[0] * 0.05, hy - d[1] * 0.05, hz - d[2] * 0.05, bl.tex[1], 5, { size: 0.06, life: 0.5, vy: 1.5 });
    if (hit.id === B.GLASS || hit.id === B.ICE) { removeBlockAt(hit.x, hit.y, hit.z, false); Sound.play('break', { mat: 'glass', pos: [hx, hy, hz] }); }
  }
}
// ── skateboarding ──
const TRICK_POINTS = { Kickflip: 100, '360 Shuvit': 120, Grab: 60 };
function boardTrick(name, dur) {
  const B = G.board; if (!B || B.cur) return;
  B.cur = { name, t: 0, dur }; Sound.play('ollie', { vol: 0.4 });
}
// landing: finish clean and score the combo, or land mid-trick and bail
function boardLand() {
  const B = G.board, P = G.player;
  if (B.cur && B.cur.t < B.cur.dur * 0.75) {
    UI.toast('Bailed!'); Sound.play('land'); Sound.play('hurt', { vol: 0.5 });
    B.speed = 0; B.cur = null; B.air = []; P.kbx = -Math.sin(B.heading) * 3; P.kbz = -Math.cos(B.heading) * 3;
    dismount(); return;
  }
  if (B.cur) { B.air.push(B.cur.name); B.cur = null; }
  Sound.play('land', { vol: 0.7 });
  if (B.air.length) {
    const pts = Math.round(B.air.reduce((a, n) => a + (TRICK_POINTS[n] || 50), 0) * (1 + 0.5 * (B.air.length - 1)));
    G.skateScore = (G.skateScore || 0) + pts;
    UI.toast(`${B.air.join(' + ')} · +${pts}  (total ${G.skateScore})`);
    B.air = [];
  }
}
function dismount() { if (!G.board) return; G.board = null; Sound.play('land', { vol: 0.4 }); }
function wrapAngle(a) { while (a > Math.PI) a -= Math.PI * 2; while (a < -Math.PI) a += Math.PI * 2; return a; }
// third-person camera: back (or out in front) along the view direction, stopping short of walls
function thirdPersonCam(cam, view) {
  const w = G.world, cp = Math.cos(cam.pitch), f = [-Math.sin(cam.yaw) * cp, Math.sin(cam.pitch), -Math.cos(cam.yaw) * cp], dir = view === 1 ? -1 : 1;
  let d = 0;
  for (; d < 4; d += 0.1) {
    const x = cam.x + f[0] * dir * (d + 0.25), y = cam.y + f[1] * dir * (d + 0.25), z = cam.z + f[2] * dir * (d + 0.25);
    if (T_OPAQUE[w.getBlock(Math.floor(x), Math.floor(y), Math.floor(z))]) break;
  }
  const out = { x: cam.x + f[0] * dir * d, y: cam.y + f[1] * dir * d, z: cam.z + f[2] * dir * d, yaw: cam.yaw, pitch: cam.pitch };
  if (view === 2) { out.yaw = cam.yaw + Math.PI; out.pitch = -cam.pitch; }
  return out;
}
function playerModelState(held) {
  const P = G.player, pm = G.playerModel || (G.playerModel = {}), L = G.world.light(Math.floor(P.x), Math.floor(P.y + 1), Math.floor(P.z));
  const ride = !!G.board;
  Object.assign(pm, { type: 'player', x: P.x, y: P.y + (ride ? 0.16 : 0), z: P.z, ride, bodyYaw: ride ? G.board.heading + Math.PI * 1.5 : (G.bodyYaw ?? P.yaw) + Math.PI, headYaw: P.yaw + Math.PI, pitch: P.pitch,
    gun: !!GUNS[held] && !ride, gunTwo: !!(GUNS[held] && GUNS[held].twoHand),
    walkPhase: P.walkPhase || 0, walking: P.walking && !ride, swing: G.swingT, sneak: P.sneak && P.onGround && !ride, held: ride ? 0 : held, armor: G.inv.armor.map((s) => s && s.id),
    sky: L.sky / 15, blk: L.blk / 15, hurt: P.hurtT || 0, dead: G.state === 'dead' ? 1 : 0 });
  return pm;
}

// ── mobs, drops, ticks, weather ──
function effectiveLight(x, y, z) { const L = G.world.light(x, y, z); return Math.max(L.blk, Math.round(L.sky * G.sky.daylight)); }
function updateMobs(dt) {
  const P = G.player, w = G.world, diff = G.rules.difficulty;
  const canTarget = G.mode === 'survival' && G.state !== 'dead' && diff !== 'peaceful';
  for (const m of G.mobs) {
    if (!w.isReady(Math.floor(m.x), Math.floor(m.z))) continue;
    const lx = Math.floor(m.x), ly = Math.floor(m.y + m.h * 0.6), lz = Math.floor(m.z);
    const L = w.light(lx, ly, lz);
    m.sky = L.sky / 15; m.blk = L.blk / 15;
    const T = MOB_TYPES[m.type];
    if (T.boss) { updateBoss(m, dt, canTarget); continue; }
    const sees = T.ranged && canTarget ? lineOfSight(w, m.x, m.y + 1.6, m.z, P.x, eyeY(P), P.z) : false;
    const r = updateMob(w, m, dt, P, { canTarget, dark: effectiveLight(lx, ly, lz) <= 7, sees, dt });
    if (r === 'shoot') shootArrow(m.x, m.y + 1.5, m.z, P.x, eyeY(P) - 0.3, P.z, 'mob', T.dmg * DIFF_MUL[diff]);
    if (r === 'attack' && T.ignites && G.mode === 'survival') P.fireT = Math.max(P.fireT || 0, 3);
    // stalkers blink to you from afar, and away when struck
    if (T.teleports && !m.dead && canTarget && ((Math.hypot(P.x - m.x, P.z - m.z) > 8 && Math.random() < dt * 0.5) || (m.hurt > 0.3 && Math.random() < 0.5))) {
      const a = Math.random() * Math.PI * 2, d = m.hurt > 0.3 ? 9 : 3, tx = Math.floor(P.x + Math.cos(a) * d), tz = Math.floor(P.z + Math.sin(a) * d);
      for (let y = Math.floor(P.y) + 3; y > Math.floor(P.y) - 6; y--) if (T_SOLID[w.getBlock(tx, y - 1, tz)] && !w.getBlock(tx, y, tz) && !w.getBlock(tx, y + 1, tz) && !w.getBlock(tx, y + 2, tz)) {
        burst(m.x, m.y + 1.3, m.z, WHITE_TILE, 10, { color: [0.6, 0.4, 1], glow: true, grav: -1, life: 0.6 });
        m.x = tx + 0.5; m.y = y; m.z = tz + 0.5; m.hurt = Math.min(m.hurt, 0.3); Sound.play('stalker', { pos: [m.x, m.y + 2, m.z], vol: 0.6 });
        break;
      }
    }
    if (r === 'attack') {
      damage((m.type === 'slime' && m.size < 2 ? 1 : MOB_TYPES[m.type].dmg) * DIFF_MUL[diff], { spider: 'A spider got you.', slime: 'A slime got you.', imp: 'An ember imp got you.', stalker: 'A void stalker got you.', skeleton: 'A skeleton got you.' }[m.type] || 'A shambler got you.');
      const dx = P.x - m.x, dz = P.z - m.z, l = Math.hypot(dx, dz) || 1;
      P.kbx = (dx / l) * 8; P.kbz = (dz / l) * 8; P.vy = Math.max(P.vy, 5);
    }
    m.burn = 0;
    if ((m.type === 'zombie' || T.burns) && !m.dead && G.sky.daylight > 0.75 && L.sky >= 14 && G.weather.rain < 0.5) {
      m.burn = 1; m.burnT = (m.burnT || 0) + dt;
      if (m.burnT > 0.6) { m.burnT = 0; m.hp -= 2; m.hurt = 0.2; if (m.hp <= 0) m.dead = 0.001; }
      if (Math.random() < dt * 12) burst(m.x, m.y + Math.random() * m.h, m.z, WHITE_TILE, 1, { color: [1, 0.55, 0.15], glow: true, grav: -3, life: 0.4, size: 0.12 });
    }
    if (m.liquid === 'lava' && !m.dead) { m.hp -= dt * 8; m.hurt = 0.1; if (m.hp <= 0) m.dead = 0.001; }
    m.soundT -= dt;
    if (m.soundT <= 0 && !m.dead) { m.soundT = 6 + Math.random() * 14; Sound.play(m.type, { pos: [m.x, m.y + 1, m.z], vol: 0.7 }); }
  }
  G.mobs = G.mobs.filter((m) => {
    const d = Math.hypot(m.x - P.x, m.z - P.z);
    if (MOB_TYPES[m.type].boss) return m.dead < 1.6 && d < 220;
    if (MOB_TYPES[m.type].hostile && (diff === 'peaceful' || d > 72)) return false;
    return m.dead < 0.8 && d < 110 && m.y > -20;
  });
  G.spawnT -= dt;
  if (G.spawnT > 0) return;
  G.spawnT = 1;
  // villagers live in their village: spawn them when you come near and none are about
  if (w.genVer > 1 && w.dim === 'over') for (const v of villagesNear(w.gen, P.x - 72, P.z - 72, P.x + 72, P.z + 72)) {
    if (Math.hypot(v.x - P.x, v.z - P.z) > 72 || !w.isReady(v.x, v.z) || G.mobs.some((m) => m.village === v.id)) continue;
    for (const r of villageResidents(v)) {
      const x = Math.floor(r.x), z = Math.floor(r.z);
      if (!w.isReady(x, z)) continue;
      const y = w.surfaceY(x, z) + 1, m = makeMob('villager', r.x, y, r.z);
      Object.assign(m, { prof: r.prof, home: [v.x, v.z], village: v.id, vi: r.vi, trades: villagerTrades(r.prof, v.id, r.vi) });
      G.mobs.push(m);
    }
  }
  const count = (hostile) => G.mobs.filter((m) => MOB_TYPES[m.type].hostile === hostile).length;
  const pick = (pairs) => { let r = Math.random(); for (const [t, p] of pairs) { if ((r -= p) <= 0) return t; } return pairs[0][0]; };
  // the Void Wyrm guards the Skyreach's home island until it is beaten
  if (w.dim === 'sky' && !G.bosses.wyrm && Math.hypot(P.x, P.z) < 110 && !G.mobs.some((m) => m.type === 'wyrm')) spawnBoss('wyrm', 42, 54, 0);
  if (w.dim !== 'over') { // the other dimensions have their own creatures, day or night
    if (diff === 'peaceful' || count(true) >= (w.dim === 'ember' ? 9 : 6)) return;
    for (let i = 0; i < 6; i++) {
      const a = Math.random() * Math.PI * 2, d = 16 + Math.random() * 24;
      const x = Math.floor(P.x + Math.cos(a) * d), z = Math.floor(P.z + Math.sin(a) * d);
      if (!w.isReady(x, z)) continue;
      const y = w.surfaceY(x, z) + 1, ground = w.getBlock(x, y - 1, z);
      if (y < 3 || w.getBlock(x, y, z) || w.getBlock(x, y + 1, z) || !T_SOLID[ground] || ground === B.LAVA) continue;
      const type = w.dim === 'ember' ? (Math.random() < 0.7 ? 'imp' : 'skeleton') : 'stalker';
      G.mobs.push(makeMob(type, x + 0.5, type === 'imp' ? y + 1.5 : y, z + 0.5));
      break;
    }
    return;
  }
  if (count(false) < 10) {
    for (let i = 0; i < 4; i++) {
      const a = Math.random() * Math.PI * 2, d = 24 + Math.random() * 32;
      const x = Math.floor(P.x + Math.cos(a) * d), z = Math.floor(P.z + Math.sin(a) * d);
      if (!w.isReady(x, z)) continue;
      const y = w.surfaceY(x, z);
      if (w.getBlock(x, y, z) !== B.GRASS || w.light(x, y + 1, z).sky < 12) continue;
      const type = pick([['pig', 0.4], ['cow', 0.3], ['sheep', 0.3]]);
      const herd = 1 + Math.floor(Math.random() * 3);
      for (let k = 0; k < herd; k++) { const hx = x + Math.floor(Math.random() * 3) - 1, hz = z + Math.floor(Math.random() * 3) - 1, hy = w.surfaceY(hx, hz); if (w.getBlock(hx, hy + 1, hz) === 0 && w.getBlock(hx, hy + 2, hz) === 0 && T_SOLID[w.getBlock(hx, hy, hz)]) G.mobs.push(makeMob(type, hx + 0.5, hy + 1, hz + 0.5)); }
      break;
    }
  }
  if (diff !== 'peaceful' && count(true) < 10) {
    for (let i = 0; i < 8; i++) {
      const a = Math.random() * Math.PI * 2, d = 20 + Math.random() * 24;
      const x = Math.floor(P.x + Math.cos(a) * d), z = Math.floor(P.z + Math.sin(a) * d);
      if (!w.isReady(x, z)) continue;
      const surf = w.surfaceY(x, z);
      const y = Math.random() < 0.5 ? surf + 1 : clamp(Math.floor(P.y + (Math.random() - 0.5) * 32), 2, surf);
      if (w.getBlock(x, y, z) !== 0 || w.getBlock(x, y + 1, z) !== 0 || !T_SOLID[w.getBlock(x, y - 1, z)] || w.getBlock(x, y - 1, z) === B.LEAVES) continue;
      if (effectiveLight(x, y, z) > 6) continue;
      const type = pick([['zombie', 0.42], ['spider', 0.24], ['skeleton', 0.24], ['slime', 0.1]]);
      const mob = makeMob(type, x + 0.5, y, z + 0.5);
      if (type === 'slime') setSlimeSize(mob, 2);
      G.mobs.push(mob);
      break;
    }
  }
}
function updateDrops(dt) {
  const P = G.player, w = G.world;
  for (const d of G.drops) {
    if (!w.isReady(Math.floor(d.x), Math.floor(d.z))) continue;
    const L = w.light(Math.floor(d.x), Math.floor(d.y + 0.2), Math.floor(d.z)); d.sky = L.sky / 15; d.blk = L.blk / 15;
    const canTake = G.state !== 'dead' && G.inv.room(d.id) > 0;
    if (updateDrop(w, d, dt, P, canTake)) {
      const left = G.inv.add(d.id, d.count, d.dur);
      if (left < d.count) { Sound.play('pop', { vol: 0.45 }); UI.renderHotbar(); }
      d.count = left; if (!left) d.gone = true;
    }
    if (d.age > 300 || d.y < -20 || liquidAt(w, d, 0.1) === 'lava') d.gone = true;
  }
  G.drops = G.drops.filter((d) => !d.gone);
}
// sand and gravel coming down
function updateFalling(dt) {
  const w = G.world, P = G.player;
  for (const f of G.falling) {
    f.age += dt;
    f.vy = Math.max(f.vy - GRAVITY * dt, -TERMINAL);
    moveEntity(w, f, dt);
    const L = w.light(Math.floor(f.x), Math.floor(f.y + 0.5), Math.floor(f.z)); f.sky = L.sky / 15; f.blk = L.blk / 15;
    if (!f.onGround && f.age < 20 && f.y > -5) continue;
    f.gone = true;
    const x = Math.floor(f.x), y = Math.floor(f.y + 0.02), z = Math.floor(f.z), cur = w.getBlock(x, y, z);
    if (f.y > 0 && passable(cur) && !(P && boxOverlapsBlock(P, x, y, z))) {
      if (cur) removeBlockAt(x, y, z, false);
      w.setBlock(x, y, z, f.id, f.meta);
      Sound.play('place', { mat: BLOCKS[f.id].sound, pos: [x + 0.5, y + 0.5, z + 0.5], vol: 0.7 });
    } else if (G.mode === 'survival') G.drops.push(makeDrop(f.id, 1, f.x, f.y + 0.5, f.z));
  }
  if (G.falling.length) G.falling = G.falling.filter((f) => !f.gone);
}
function randomTicks(dt) {
  const w = G.world, P = G.player, pcx = Math.floor(P.x / CS), pcz = Math.floor(P.z / CS);
  for (let dz = -4; dz <= 4; dz++) for (let dx = -4; dx <= 4; dx++) {
    const c = w.getChunk(pcx + dx, pcz + dz);
    if (!c || !c.ticks || !c.ticks.length) continue;
    for (const i of c.ticks) {
      if (Math.random() > dt / 25) continue;
      const lx = i & 15, lz = (i >> 4) & 15, y = i >> 8, x = c.cx * CS + lx, z = c.cz * CS + lz;
      const id = c.b[i];
      if (id === B.WHEAT && c.m[i] < 7 && effectiveLight(x, y, z) >= 8) w.setMeta(x, y, z, c.m[i] + 1);
      else if ((id === B.OAK_SAPLING || id === B.BIRCH_SAPLING || id === B.PINE_SAPLING) && Math.random() < 0.35 && w.light(x, y, z).sky >= 10) growTree(id, x, y, z);
    }
  }
}
function growTree(id, x, y, z) {
  const w = G.world, kind = id === B.PINE_SAPLING ? (Math.random() < 0.3 ? 'tallpine' : 'pine') : id === B.BIRCH_SAPLING ? 'birch' : w.genVer > 1 && Math.random() < 0.15 ? 'bigoak' : 'oak';
  for (let dy = 1; dy <= 6; dy++) if (w.getBlock(x, y + dy, z) !== 0 && !isLeaf(w.getBlock(x, y + dy, z))) return;
  w.setBlock(x, y, z, 0);
  w.gen.placeTree(kind, x, y - 1, z, (bx, by, bz, bid, onlyAir, meta) => { const cur = w.getBlock(bx, by, bz); if (onlyAir && cur !== 0 && !BLOCKS[cur].replace) return; if (bid === B.DIRT) return; w.setBlock(bx, by, bz, bid, meta || 0); });
}
function updateFurnaces(dt) {
  const w = G.world;
  for (const [k, f] of w.furnaces) {
    const [x, y, z] = k.split(',').map(Number);
    if (!w.isReady(x, z)) continue;
    const burning = tickFurnace(f, dt), id = w.getBlock(x, y, z);
    if (burning && id === B.FURNACE) w.setBlock(x, y, z, B.FURNACE_LIT, w.getMeta(x, y, z));
    else if (!burning && id === B.FURNACE_LIT) w.setBlock(x, y, z, B.FURNACE, w.getMeta(x, y, z));
  }
}
function climateAt(x, z) {
  const k = x + ',' + z;
  let c = G.colCache.get(k);
  if (!c) { if (G.colCache.size > 4000) G.colCache.clear(); c = { cold: G.world.gen.climate(x, z).t < -0.2 }; G.colCache.set(k, c); }
  return c;
}
function updateWeather(dt, cam) {
  const W = G.weather, S = Settings.d;
  if (G.dim && G.dim !== 'over' && G.player) { W.rain = 0; W.drops = []; W.flash = 0; return; }
  W.timer -= dt;
  if (W.timer <= 0) { W.target = W.target > 0 ? 0 : 1; W.timer = W.target ? 150 + Math.random() * 250 : 400 + Math.random() * 700; }
  W.rain += (W.target - W.rain) * (1 - Math.exp(-dt / 8));
  if (W.rain > 0.85 && G.state === 'play') {
    W.thunderT -= dt;
    if (W.thunderT <= 0) { W.thunderT = 25 + Math.random() * 50; W.flash = 1; setTimeout(() => Sound.play('thunder', { vol: 0.9 }), 400 + Math.random() * 1600); }
  }
  W.flash = Math.max(0, W.flash - dt * 3);
  const want = !S.weather || W.rain < 0.05 ? 0 : Math.floor((S.particles === 'reduced' ? 450 : 1100) * W.rain);
  const drops = W.drops, w = G.world;
  while (drops.length > want) drops.pop();
  const R = 20, tr = tileRect(WHITE_TILE);
  const spawnDrop = (d, fresh) => {
    const a = Math.random() * Math.PI * 2, r = Math.sqrt(Math.random()) * R;
    d.x = cam.x + Math.cos(a) * r; d.z = cam.z + Math.sin(a) * r;
    const gx = Math.floor(d.x), gz = Math.floor(d.z);
    d.ground = (w.isReady(gx, gz) ? w.surfaceY(gx, gz) : 0) + 1;
    d.snow = climateAt(gx, gz).cold;
    d.y = cam.y + 14 + (fresh ? Math.random() * 22 - 18 : Math.random() * 6);
    d.vy = d.snow ? 1.6 + Math.random() : 16 + Math.random() * 5;
    d.ph = Math.random() * 6;
  };
  while (drops.length < want) { const d = {}; spawnDrop(d, true); drops.push(d); }
  for (const d of drops) {
    d.y -= d.vy * dt;
    if (d.snow) d.x += Math.sin(G.renderTime * 1.3 + d.ph) * dt * 0.6;
    if (d.y < d.ground || Math.hypot(d.x - cam.x, d.z - cam.z) > R + 4) {
      if (!d.snow && d.y < d.ground && Math.random() < 0.08 && S.particles === 'all' && d.ground > cam.y - 12) G.renderer.particles.spawn(d.x, d.ground + 0.02, d.z, { tile: WHITE_TILE, color: [0.6, 0.7, 0.9], vy: 1.5, life: 0.25, size: 0.05, grav: 12 });
      spawnDrop(d, false);
    }
    const L = w.light(Math.floor(d.x), Math.floor(d.y), Math.floor(d.z));
    d.q = d.snow
      ? { x: d.x, y: d.y, z: d.z, w: 0.09, h: 0.09, u0: tr[0], v0: tr[1], u1: tr[2], v1: tr[3], c: [1, 1, 1], sky: L.sky / 15, blk: L.blk / 15 }
      : { x: d.x, y: d.y, z: d.z, w: 0.035, h: 0.55, u0: tr[0], v0: tr[1], u1: tr[2], v1: tr[3], c: [0.62, 0.72, 0.92], sky: L.sky / 15, blk: L.blk / 15 };
  }
}
function emitterParticles(dt) {
  if (Settings.d.particles === 'off') return;
  const w = G.world, P = G.player, pcx = Math.floor(P.x / CS), pcz = Math.floor(P.z / CS);
  for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) {
    const c = w.getChunk(pcx + dx, pcz + dz);
    if (!c || !c.emit) continue;
    for (const i of c.emit) {
      if (c.b[i] !== B.TORCH || Math.random() > dt * 1.4) continue;
      const m = c.m[i], x = c.cx * CS + (i & 15) + 0.5, z = c.cz * CS + ((i >> 4) & 15) + 0.5, y = (i >> 8);
      let px = x, pz = z, py = y + 0.72;
      if (m >= 1 && m <= 4) { const [fx, fz] = FACING_DIR[m - 1]; px += fx * 0.12; pz += fz * 0.12; py += 0.2; }
      G.renderer.particles.spawn(px, py, pz, { tile: WHITE_TILE, color: [1, 0.7, 0.25], glow: true, vx: 0, vz: 0, vy: 0.3, grav: -0.5, life: 0.35, size: 0.06, collide: false });
      if (Math.random() < 0.4) G.renderer.particles.spawn(px, py + 0.1, pz, { tile: WHITE_TILE, color: [0.35, 0.35, 0.35], vx: (Math.random() - 0.5) * 0.2, vz: (Math.random() - 0.5) * 0.2, vy: 0.6, grav: -0.4, life: 1.2, size: 0.07, collide: false });
    }
  }
}

// ── sky ──
const DIM_SKY = {
  ember: { daylight: 0.45, skyTop: [0.2, 0.05, 0.03], skyHorizon: [0.55, 0.17, 0.06], fogCol: [0.42, 0.12, 0.05], glow: [0, 0, 0], night: 0,
    lightDir: [0, 1, 0], lightCol: [0, 0, 0], ambSky: [0.95, 0.45, 0.26], ambGround: [0.62, 0.26, 0.12] },
  sky: { daylight: 0.6, skyTop: [0.03, 0.01, 0.08], skyHorizon: [0.17, 0.1, 0.28], fogCol: [0.17, 0.1, 0.28], glow: [0, 0, 0], night: 1,
    lightDir: [0.36, 0.86, 0.36], lightCol: [0.6, 0.56, 0.84], ambSky: [0.36, 0.32, 0.52], ambGround: [0.2, 0.16, 0.3] },
};
function skyState() {
  const ang = G.time * Math.PI * 2, h = Math.sin(ang), rain = G.weather.rain;
  const D = G.dim && DIM_SKY[G.dim];
  if (D && G.player) return Object.assign({ sunAngle: ang, sunDir: [Math.cos(ang), Math.sin(ang), 0], moonPhase: 1 }, D);
  const daylight = clamp(0.55 + h * 1.25, 0.2, 1) * (1 - rain * 0.35) + G.weather.flash * 0.6;
  const dayTop = [0.36, 0.58, 0.92], dayHor = [0.7, 0.83, 0.97], nightTop = [0.01, 0.02, 0.06], nightHor = [0.04, 0.06, 0.13];
  const t = smoothstep(-0.25, 0.3, h);
  let top = nightTop.map((v, i) => lerp(v, dayTop[i], t)), hor = nightHor.map((v, i) => lerp(v, dayHor[i], t));
  const duskAmt = clamp(1 - Math.abs(h) / 0.3, 0, 1);
  const duskCol = [1.0, 0.5, 0.25];
  hor = hor.map((v, i) => lerp(v, duskCol[i], duskAmt * 0.6));
  const gray = (c, k) => { const m = (c[0] + c[1] + c[2]) / 3; return c.map((v) => lerp(v, m * 0.85, k)); };
  top = gray(top, rain * 0.8); hor = gray(hor, rain * 0.8);
  const f = G.weather.flash; if (f > 0) { top = top.map((v) => v + f * 0.5); hor = hor.map((v) => v + f * 0.5); }
  const sunDir = [Math.cos(ang), Math.sin(ang), 0];
  const glow = [1.0 * duskAmt + 0.25 * t, 0.55 * duskAmt + 0.22 * t, 0.3 * duskAmt + 0.15 * t].map((v) => v * (1 - rain));
  // one directional light: the sun by day (golden when low), the moon by night (brighter when full)
  const low = smoothstep(0, 0.35, h), clear = 1 - rain * 0.8;
  const sunK = 1.3 * smoothstep(-0.03, 0.1, h) * clear;
  const moonPhase = 1 - 2 * (((G.day - 1) % 8) / 8);
  const moonK = smoothstep(-0.03, 0.12, -h) * clear * (0.4 + 0.6 * Math.abs(moonPhase));
  const lightDir = h >= 0 ? sunDir : sunDir.map((v) => -v);
  const lightCol = h >= 0 ? [sunK, sunK * lerp(0.52, 0.94, low), sunK * lerp(0.28, 0.84, low)] : [0.15 * moonK, 0.19 * moonK, 0.3 * moonK];
  // ambient light from the sky dome, and a warmer, dimmer bounce from the ground
  const dayK = smoothstep(-0.08, 0.22, h);
  let ambSky = [0.025, 0.035, 0.075].map((v, i) => lerp(v, [0.34, 0.41, 0.56][i], dayK));
  ambSky = ambSky.map((v, i) => lerp(v, [0.5, 0.4, 0.36][i] * dayK, duskAmt * 0.35));
  ambSky = gray(ambSky, rain * 0.6).map((v) => v * (1 - rain * 0.2) + f * 0.8);
  const ambGround = ambSky.map((v, i) => v * [0.55, 0.5, 0.42][i]);
  return { sunAngle: ang, daylight, skyTop: top, skyHorizon: hor, fogCol: hor, sunDir, glow, night: clamp(-h * 3, 0, 1), moonPhase, lightDir, lightCol, ambSky, ambGround };
}

// ── main loop ──
// ── fixed-step simulation ──
// Gameplay and physics advance in fixed 1/60 s steps whatever the display rate, so movement,
// jumps and timers behave the same at 30 fps and 144 fps. Rendering draws entities between
// their last two steps (interpolation) so motion stays smooth on high-refresh screens.
const STEP = 1 / 60, MAX_STEPS = 5;
function step(dt) {
  const w = G.world;
  if (G.state !== 'dead') {
    G.time += dt / DAY_LENGTH;
    if (G.time >= 1) { G.time -= 1; G.day++; }
    updateFurnaces(dt);
    w.tick(dt, 300);
    updateFalling(dt);
    updatePlayer(dt);
    randomTicks(dt);
  }
  updateMobs(dt); updateDrops(dt); updateArrows(dt);
  if (G.state === 'play') {
    updateTarget(); updateBreaking(dt); updateUse(dt);
    G.atkCd -= dt;
    if (act('attack') && G.mobTarget && G.atkCd <= 0 && !heldGun()) attackMob(G.mobTarget);
    updateGun(dt);
  } else { G.target = null; G.mobTarget = null; }
  G.saveT += dt; if (G.saveT > 60) { G.saveT = 0; saveGame(true); }
  if (G.sleeping > 0) {
    G.sleeping -= dt;
    if (G.sleeping <= 1.2 && G.sleeping + dt > 1.2) { if (G.time > 0.5) G.day++; G.time = 0.02; G.weather.target = 0; G.weather.rain *= 0.3; G.mobs = G.mobs.filter((m) => !MOB_TYPES[m.type].hostile); saveGame(true); }
    if (G.sleeping <= 0) $('fade').style.opacity = 0;
  }
}
// everything that moves between steps and is drawn
function* movers() {
  if (G.player) yield G.player;
  for (const m of G.mobs) { yield m; if (m.segs) yield* m.segs; }
  yield* G.drops;
  if (G.arrows) yield* G.arrows;
}
function snapshotMovers() { for (const e of movers()) { e.px = e.x; e.py = e.y; e.pz = e.z; } }
// draws with every mover placed between its previous and current step, then puts them back
function interpolated(a, fn) {
  const moved = [];
  if (a < 0.999) for (const e of movers()) {
    if (e.px === undefined) continue;
    const dx = e.x - e.px, dy = e.y - e.py, dz = e.z - e.pz;
    if (dx * dx + dy * dy + dz * dz > 16) continue; // teleported: don't smear across the jump
    moved.push(e, e.x, e.y, e.z);
    e.x = e.px + dx * a; e.y = e.py + dy * a; e.z = e.pz + dz * a;
  }
  try { return fn(); } finally { for (let i = 0; i < moved.length; i += 4) { const e = moved[i]; e.x = moved[i + 1]; e.y = moved[i + 2]; e.z = moved[i + 3]; } }
}
function frame(now) {
  requestAnimationFrame(frame);
  const S = Settings.d;
  if (S.fpsCap > 0 && now - (G.lastDraw || 0) < 1000 / S.fpsCap - 1.5) return;
  const raw = Math.max(0, (now - G.last) / 1000), dt = Math.min(0.1, raw); G.last = now; G.lastDraw = now;
  G.renderTime = now / 1000;
  G.fps = G.fps * 0.93 + (1 / Math.max(raw, 1e-3)) * 0.07;
  if (!G.world) return;
  const t0 = performance.now();
  let alpha = 1;
  if (G.player && GameState.simulating) {
    // at most MAX_STEPS per frame: below ~12 fps the game slows down instead of spiralling
    G.acc = Math.min((G.acc || 0) + raw, STEP * MAX_STEPS);
    while (G.acc >= STEP && GameState.simulating && G.player) { snapshotMovers(); step(STEP); G.acc -= STEP; }
    alpha = clamp(G.acc / STEP, 0, 1);
  } else G.acc = 0;
  interpolated(alpha, () => render(dt, t0));
}
function render(dt, t0) {
  const S = Settings.d, r = G.renderer, w = G.world;
  G.sky = skyState();
  let cam, held = 0, showHand = false;
  const P = G.player;
  const playing = P && GameState.simulating;
  if (!P || G.state === 'title' || G.state === 'loading') {
    G.time += dt / DAY_LENGTH * 0.5; G.orbit += dt * 0.05;
    const sp = G.spawn;
    if (G.state === 'title') stream(sp.x, sp.z, Math.min(S.rd, 6));
    const R = 30, cx = sp.x + Math.cos(G.orbit) * R, cz = sp.z + Math.sin(G.orbit) * R, cy = G.orbitY || sp.h + 16;
    cam = { x: cx, y: cy, z: cz, yaw: Math.atan2(-(sp.x - cx), -(sp.z - cz)), pitch: -0.32 };
  } else {
    if (G.state === 'inv') {
      UI.updateFurnaceUI();
      if (G.doll) { const hs = heldStack(); G.doll.render(dt, G.inv.armor.map((s) => s && s.id), hs ? hs.id : 0); }
    }
    stream(P.x, P.z);
    if (G.swingT > 0) { G.swingT += dt / 0.28; if (G.swingT >= 1) G.swingT = act('attack') && (G.brk.p > 0 || G.mode === 'creative') ? 0.001 : 0; }
    G.equip = Math.max(0, G.equip - dt * 5);
    const bobY = S.bob && P.onGround && !G.view ? Math.sin(G.bob * 2) * 0.035 : 0;
    cam = { x: P.x, y: eyeY(P) + bobY, z: P.z, yaw: P.yaw, pitch: P.pitch };
    if (G.view) cam = thirdPersonCam(cam, G.view);
    const hs = heldStack(); held = hs ? hs.id : 0; showHand = true;
  }
  updateWeather(dt, cam);
  r.particles.update(dt, w);
  if (P && G.state === 'play') emitterParticles(dt);
  const camBlock = w.getBlock(Math.floor(cam.x), Math.floor(cam.y), Math.floor(cam.z));
  const underwater = camBlock === B.WATER, inLava = camBlock === B.LAVA;
  $('underwater').style.opacity = underwater ? 1 : 0;
  $('lavaover').style.opacity = inLava || (P && P.fireT > 0 && G.state === 'play') ? (inLava ? 1 : 0.35) : 0;
  const R = S.rd * CS, rainFog = 1 - G.weather.rain * 0.35;
  const camL = w.light(Math.floor(cam.x), Math.floor(cam.y), Math.floor(cam.z));
  const zoom = P && G.state === 'play' && act('zoom');
  const ads = G.gun && heldGun() ? G.gun.ads : 0;
  const scoped = ads && hasAtt(heldGun(), 'scope');
  const fov = zoom ? S.fov / 3.5 : (S.fov + (P ? P.fov : 0)) * (1 - ads * (scoped ? 0.6 : 0.28));
  r.render({
    cam, fov, world: w, mobs: G.mobs, drops: G.drops, falling: G.falling || [], daylight: G.sky.daylight, skyTop: G.sky.skyTop, skyHorizon: G.sky.skyHorizon, fogCol: underwater ? [0.08, 0.2, 0.45] : inLava ? [0.8, 0.25, 0.05] : G.sky.fogCol,
    sunDir: G.sky.sunDir, glow: G.sky.glow, sunAngle: G.sky.sunAngle, night: G.sky.night, rain: G.weather.rain, moonPhase: G.sky.moonPhase,
    lightDir: G.sky.lightDir, lightCol: G.sky.lightCol, ambSky: G.sky.ambSky, ambGround: G.sky.ambGround,
    fogNear: R * (P && G.dim === 'ember' ? 0.2 : 0.55) * rainFog, fogFar: R * (P && G.dim === 'ember' ? 0.8 : 0.95) * (rainFog * 0.5 + 0.5), underwater, inLava, time: G.renderTime, pixelRatio: G.pixelRatio,
    target: G.state === 'play' ? G.target : null, crack: G.brk.p > 0 ? G.brk.p : -1,
    handLevel: P && G.state !== 'title' ? Math.max(({ [B.TORCH]: 13, [B.LANTERN]: 15, [I.LAVA_BUCKET]: 10 }[held] || 0) / 15, G.gun && G.gun.flash > 0 ? 0.9 : 0) : 0,
    gun: P && GUNS[held] && G.gun ? { id: held, att: (heldStack() && heldStack().att) || [], ads: G.gun.ads, kick: G.gun.kick, flash: G.gun.flash, pump: G.gun.pump, sprint: P.fov > 4 && !G.gun.ads,
      reload: G.gun.reload > 0 ? 1 - G.gun.reload / G.gun.reloadDur : -1, inspect: G.gun.inspect > 0 ? 1 - G.gun.inspect / 2.2 : -1, shells: !!GUNS[held].shells } : null,
    held, showHand: showHand && !G.hideHud, swing: G.swingT, bob: G.bob, equip: G.equip, handLight: [Math.max(camL.sky / 15, 0.15), camL.blk / 15],
    weather: G.weather.drops.map((d) => d.q).filter(Boolean), arrows: G.arrows || [],
    board: P && G.board ? { x: P.x, y: P.y, z: P.z, heading: G.board.heading, trick: G.board.cur ? { name: G.board.cur.name, k: G.board.cur.t / G.board.cur.dur } : null, grab: !P.onGround && P.sneak } : null,
    dim: P ? G.dim || 'over' : 'over', view: P && G.state !== 'title' && G.state !== 'loading' ? G.view || 0 : 0, playerModel: P && G.state !== 'title' && G.state !== 'loading' ? playerModelState(held) : null,
    opts: { wave: S.wave, water: S.water, gamma: S.gamma },
  });
  if (G.wantShot) {
    G.wantShot = false;
    $('view').toBlob((b) => { if (b) { download(`voxelcraft-${new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19)}.png`, b); UI.toast('Screenshot saved to your downloads folder'); } });
  }
  // ambience
  if (Sound.ready) {
    Sound.updateAmbient({
      outdoor: P ? camL.sky / 15 : 1, depth: P && camL.sky <= 3 && cam.y < 44 ? 1 : 0, rain: G.weather.rain * (S.weather ? 1 : 0), underwater, height: cam.y, daylight: G.sky.daylight,
      lava: P ? nearLiquid(B.LAVA, cam) : 0, water: P ? nearLiquid(B.WATER, cam, true) : 0,
    }, dt, { x: cam.x, y: cam.y, z: cam.z, yaw: cam.yaw });
  }
  // ammo counter while holding a gun
  const hg = P && G.state !== 'title' ? heldGun() : null;
  $('ammo').classList.toggle('hidden', !hg || G.hideHud);
  if (hg) { const spec = GUNS[hg.id]; $('ammo').innerHTML = `<b>${magOf(hg)}</b> / ${G.mode === 'creative' ? '∞' : G.inv.count(spec.ammo)}<span>${G.gun && G.gun.reload > 0 ? 'reloading…' : itemName(spec.ammo)}</span>`; }
  // boss health bar
  const boss = P && G.state !== 'title' ? G.mobs.find((m) => MOB_TYPES[m.type].boss && !m.dead && Math.hypot(m.x - P.x, m.z - P.z) < 90) : null;
  $('bossbar').classList.toggle('hidden', !boss);
  if (boss) { $('bossName').textContent = MOB_TYPES[boss.type].name + (boss.enraged ? ' · enraged' : ''); $('bossFill').style.width = clamp(boss.hp / boss.maxHp, 0, 1) * 100 + '%'; }
  // performance tracking & dynamic resolution
  const ms = performance.now() - t0;
  G.frameMs = G.frameMs * 0.9 + ms * 0.1;
  if (S.showFps) {
    G.fpsT = (G.fpsT || 0) + dt; G.fpsN = (G.fpsN || 0) + 1;
    if (G.fpsT >= 0.5) {
      const fps = G.fpsN / G.fpsT, el = $('fpsBox');
      el.textContent = `${Math.round(fps)} FPS · ${(1000 / fps).toFixed(1)} ms`;
      el.className = fps < 30 ? 'bad' : fps < 50 ? 'warn' : '';
      G.fpsT = 0; G.fpsN = 0;
    }
  }
  G.perfT += dt; G.perfFrames++;
  if (G.perfT >= 1) {
    // dynamic resolution: pixels scale with the square of this, so step by the square root of the shortfall
    const fps = G.perfFrames / G.perfT, target = (S.fpsCap || 60) * 0.9;
    if (S.dynRes && playing) {
      const want = clamp(G.dynScale * clamp(Math.sqrt(fps / target), 0.85, 1.04), 0.65, 1);
      if (Math.abs(want - G.dynScale) > 0.02) { G.dynScale = want; resize(); }
    }
    G.perfT = 0; G.perfFrames = 0;
  }
  if (P && G.state === 'play') {
    G.biomeT = (G.biomeT || 0) + dt;
    if (G.biomeT > 1) {
      G.biomeT = 0;
      const b = w.gen.column(Math.floor(P.x), Math.floor(P.z)).biome;
      if (b !== G.lastBiome) { if (G.lastBiome !== -1 && G.lastBiome !== undefined) { const el = $('biomename'); el.textContent = BIOME_NAMES[b]; UI.flash('biomename', 2.5); } G.lastBiome = b; }
    }
  }
  if (P && (G.debug || S.showCoords)) hudText(cam, camL);
}
// how much lava (or flowing water) is around the camera, 0..1, sampled a few times a second
function nearLiquid(id, cam, flowingOnly) {
  const key = id + (flowingOnly ? 'f' : '');
  G.liqT = G.liqT || {};
  const c = G.liqT[key];
  if (c && G.renderTime - c.t < 0.4) return c.v;
  const w = G.world, x0 = Math.floor(cam.x), y0 = Math.floor(cam.y), z0 = Math.floor(cam.z);
  let n = 0;
  for (let i = 0; i < 160; i++) {
    const x = x0 + Math.floor(Math.random() * 17) - 8, y = y0 + Math.floor(Math.random() * 11) - 5, z = z0 + Math.floor(Math.random() * 17) - 8;
    if (w.getBlock(x, y, z) === id && (!flowingOnly || w.getMeta(x, y, z) !== 0)) n++;
  }
  const v = clamp(n / 12, 0, 1);
  G.liqT[key] = { t: G.renderTime, v: c ? lerp(c.v, v, 0.5) : v };
  return G.liqT[key].v;
}
function hudText(cam, camL) {
  const P = G.player, w = G.world, facing = ['north', 'west', 'south', 'east'][((Math.round(P.yaw / (Math.PI / 2)) % 4) + 4) % 4];
  const clock = `${String(Math.floor((G.time * 24 + 6) % 24)).padStart(2, '0')}:${String(Math.floor((G.time * 1440) % 60)).padStart(2, '0')}`;
  if (G.debug) {
    const col = w.gen.column(Math.floor(P.x), Math.floor(P.z)), r = G.renderer, t = G.target, gi = G.gpu;
    $('debug').textContent =
      `Voxelcraft ${VC.version} · ${G.fps.toFixed(0)} fps · ${G.frameMs.toFixed(1)} ms/frame · ${Math.round(Settings.d.resScale * G.dynScale * 100)}% res\n` +
      `${gi.name} · ${gi.api}${gi.software ? ' (software)' : ''}\n` +
      `${r.stats.chunks} chunks drawn · ${w.chunks.size} loaded · ${(r.stats.tris / 1000).toFixed(0)}k triangles\n` +
      `${Workers.sync ? 'Main-thread meshing' : Workers.count + ' worker threads'} · queue ${Workers.queue.length} · busy ${Workers.busy}\n` +
      `XYZ ${P.x.toFixed(2)} ${P.y.toFixed(2)} ${P.z.toFixed(2)} · facing ${facing}\nBiome ${BIOME_NAMES[col.biome]} · light sky ${camL.sky} block ${camL.blk}\n` +
      `Day ${G.day} ${clock} · ${G.weather.rain > 0.5 ? 'raining' : 'clear'} · Seed ${w.seed}\n` +
      `Mobs ${G.mobs.length} · items ${G.drops.length} · particles ${r.particles.list.length}\n` +
      `Frame ${G.frameMs.toFixed(1)} ms CPU · ${r.g.calls} draw calls · ${(r.stats.tris / 1000).toFixed(0)}k triangles · ${r.stats.chunks} chunks drawn\n` +
      `Render ${$('view').width}×${$('view').height} (${Math.round(G.dynScale * 100)}% dynamic) · ${Settings.d.shading} shading · shadows ${r.shadowRadius ? `redrawn ${r.shadowDraws || 0}, reused ${r.shadowSkips || 0}` : 'off'}${t ? `\nLooking at ${BLOCKS[t.id].name} ${t.x} ${t.y} ${t.z}` : ''}`;
  } else $('coords').textContent = `${Math.floor(P.x)}, ${Math.floor(P.y)}, ${Math.floor(P.z)} · facing ${facing}\nDay ${G.day} · ${clock}`;
}

let crashed = false;
function showCrash(msg) {
  if (crashed) return; crashed = true;
  try { saveGame(true); } catch (e) {}
  if (document.pointerLockElement) document.exitPointerLock();
  $('crashText').textContent = String(msg).slice(0, 600);
  UI.show('scr-crash');
  $('btnCrashCopy').onclick = () => { try { navigator.clipboard.writeText(`Voxelcraft ${VC.version}\n${navigator.userAgent}\n${G.gpu ? G.gpu.renderer : ''}\n${msg}`); $('btnCrashCopy').textContent = 'Copied'; } catch (e) {} };
  $('btnCrashReload').onclick = () => location.reload();
  $('btnCrashContinue').onclick = () => { crashed = false; if (G.player) { GameState.set('paused'); UI.show('scr-pause'); } else UI.show('scr-title'); };
}
addEventListener('error', (e) => { if (e.filename && /\/js\/\d\d_/.test(e.filename)) showCrash(`${e.message}\n${(e.error && e.error.stack) || e.filename + ':' + e.lineno}`); });
addEventListener('unhandledrejection', (e) => { const r = e.reason; if (r && r.stack && /\/js\/\d\d_/.test(r.stack)) showCrash(r.stack); });

Object.assign(globalThis, { G, boot, saveGame, startWorld, stream, damage, updateUse, openContainer, closeContainer, openPause, attackMob, saveData, killMob, setSlimeSize, shootArrow, lookDir, onAction, switchDim, lightPortal, spawnBoss, startReload });
addEventListener('load', boot);
});
