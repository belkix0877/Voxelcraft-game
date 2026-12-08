VC.module('render', function () {
// ───────────────────────── renderer ─────────────────────────
const MAX_PARTICLES = 1200, MAX_DROPS = 1400;
// chunk meshes store positions as (p + POS_BIAS) * POS_SCALE in 16 bits; the model matrix undoes that
// ranges of a chunk mesh closer together than this many indices (≈ 600 triangles) are drawn as one
const MERGE_GAP = 1800;
const chunkMatrix = (x0, z0) => M4.chain(M4.trans(x0 - POS_BIAS, -POS_BIAS, z0 - POS_BIAS), M4.scale(1 / POS_SCALE, 1 / POS_SCALE, 1 / POS_SCALE));

class Particles {
  // pooled: dead particles go back on a free list instead of being thrown away (less garbage, no splices)
  constructor() { this.list = []; this.free = []; this.max = MAX_PARTICLES; }
  // tile: atlas tile to sample a random 4px patch from; color multiplier rgb
  spawn(x, y, z, o) {
    if (!this.max) return;
    let p;
    if (this.list.length >= this.max) p = this.list[(this.oldest = ((this.oldest || 0) + 1) % this.list.length)]; // recycle in place
    else { p = this.free.pop() || {}; this.list.push(p); }
    const r = tileRect(o.tile ?? WHITE_TILE), du = (r[2] - r[0]) / 4, dv = (r[3] - r[1]) / 4;
    const pu = o.full ? 0 : Math.floor(Math.random() * 3) * du, pv = o.full ? 0 : Math.floor(Math.random() * 3) * dv;
    const span = o.full ? 4 : 1;
    p.x = x; p.y = y; p.z = z;
    p.vx = o.vx ?? (Math.random() - 0.5) * 3; p.vy = o.vy ?? Math.random() * 3 + 1; p.vz = o.vz ?? (Math.random() - 0.5) * 3;
    p.life = o.life ?? 0.6 + Math.random() * 0.5; p.max = 0; p.size = o.size ?? 0.09 + Math.random() * 0.05; p.grav = o.grav ?? 18;
    p.u0 = r[0] + pu; p.v0 = r[1] + pv; p.u1 = r[0] + pu + du * span; p.v1 = r[1] + pv + dv * span;
    p.c = o.color || [1, 1, 1]; p.light = o.light ?? 1; p.blk = o.blk || 0; p.glow = !!o.glow; p.drag = o.drag ?? 0.5; p.collide = o.collide !== false;
  }
  update(dt, world) {
    const L = this.list;
    for (let i = L.length - 1; i >= 0; i--) {
      const p = L[i];
      p.life -= dt; p.max += dt;
      if (p.life <= 0) { L[i] = L[L.length - 1]; L.pop(); this.free.push(p); continue; } // swap-remove
      p.vy -= p.grav * dt; const k = Math.pow(p.drag, dt); p.vx *= k; p.vz *= k;
      const nx = p.x + p.vx * dt, ny = p.y + p.vy * dt, nz = p.z + p.vz * dt;
      if (p.collide && world.isSolid(Math.floor(nx), Math.floor(ny), Math.floor(nz))) { p.vx *= 0.3; p.vz *= 0.3; p.vy = 0; }
      else { p.x = nx; p.y = ny; p.z = nz; }
    }
  }
}

// where a held sprite is gripped (texel coords, y down) and how far to turn it so its long axis
// points out of the fist; s is the sprite's half size
function itemGrip(id, s) {
  const info = ITEMS[id], t = info && info.tool && info.tool.type;
  let px = 7.5, py = 11.5, rot = 0, ry = 0.45;
  if (t === 'sword') py = 11;
  else if (t === 'pickaxe' || t === 'axe' || t === 'shovel' || t === 'hoe') py = 12;
  else if (id === I.BOW) { px = 9.8; py = 5.2; rot = -Math.PI / 4; ry = -0.35; }
  else if (id === I.STICK || id === I.ARROW || id === I.BONE) { px = 3.5; py = 11.5; rot = Math.PI / 4; }
  else if (id === I.SHEARS) { px = 7.5; py = 10; }
  else if (id === B.TORCH) py = 12.5;
  const p = (2 * s) / 16;
  return { x: -s + (px + 0.5) * p, y: s - (py + 0.5) * p, rot, ry };
}
// guns are built from coloured parts: barrel toward -z, the grip at the origin; the magazine and
// pump are separate so they can move when reloading and pumping
const GUN_COL = { dark: '#3b3f45', metal: '#5c626a', light: '#8a9098', poly: '#2e3135', wood: '#7a5230', brass: '#c8a040', glow: '#8ff7ef' };
const GUN_MODELS = {
  sidearm: { muzzle: [0, 0.052, -0.21], sight: 0.086, fore: null, parts: [
    ['body', -0.025, 0.03, -0.2, 0.025, 0.075, 0.02, 'metal'], ['body', -0.022, 0, -0.17, 0.022, 0.032, 0.0, 'dark'], ['body', -0.021, -0.1, -0.03, 0.021, 0.002, 0.022, 'poly'],
    ['body', -0.004, 0.075, -0.19, 0.004, 0.088, -0.178, 'light'], ['body', -0.013, 0.075, 0.0, 0.013, 0.088, 0.014, 'light'], ['body', -0.01, -0.012, -0.075, 0.01, 0.0, -0.03, 'dark'],
    ['mag', -0.017, -0.112, -0.022, 0.017, -0.02, 0.014, 'dark']] },
  repeater: { muzzle: [0, 0.038, -0.6], sight: 0.112, fore: [0, -0.005, -0.32], parts: [
    ['body', -0.03, 0, -0.25, 0.03, 0.07, 0.1, 'dark'], ['body', -0.012, 0.026, -0.58, 0.012, 0.05, -0.25, 'metal'], ['body', -0.029, -0.004, -0.43, 0.029, 0.056, -0.25, 'metal'],
    ['body', -0.024, -0.045, 0.1, 0.024, 0.06, 0.33, 'poly'], ['body', -0.021, -0.105, 0.0, 0.021, 0.0, 0.048, 'poly'],
    ['body', -0.019, 0.07, -0.13, 0.019, 0.108, 0.03, 'dark'], ['body', -0.015, 0.075, -0.135, 0.015, 0.103, -0.131, 'glow'], ['body', -0.016, -0.02, -0.04, 0.016, 0.0, 0.0, 'dark'],
    ['mag', -0.019, -0.17, -0.175, 0.019, 0.0, -0.105, 'dark']] },
  scatter: { muzzle: [0, 0.052, -0.64], sight: 0.078, fore: [0, 0.0, -0.36], parts: [
    ['body', -0.03, 0, -0.18, 0.03, 0.072, 0.08, 'dark'], ['body', -0.017, 0.036, -0.63, 0.017, 0.07, -0.18, 'metal'], ['body', -0.014, 0.0, -0.56, 0.014, 0.032, -0.18, 'dark'],
    ['body', -0.026, -0.06, 0.08, 0.026, 0.06, 0.35, 'wood'], ['body', -0.021, -0.09, 0.02, 0.021, 0.0, 0.07, 'wood'], ['body', -0.005, 0.07, -0.61, 0.005, 0.082, -0.6, 'brass'],
    ['pump', -0.027, -0.012, -0.46, 0.027, 0.04, -0.28, 'wood']] },
};
// the player's parts plus armor and the held item, posed for this frame
function playerPose(r, pm, A) {
  const pose = poseModel('player', r.models.parts.player, pm, A), byTag = {};
  for (const q of pose) byTag[q[2]] = q[1];
  (pm.armor || []).forEach((id, slot) => {
    const it = id && ITEMS[id] && ITEMS[id].armor;
    if (it) for (const piece of r.models.armor[it.mat][slot]) pose.push([piece.mesh, byTag[piece.tag], 'armor']);
  });
  if (pm.held && GUNS[pm.held]) { // guns are aimed along the arm
    const gm = r.gunModel(pm.held), hm = M4.chain(byTag.armR, M4.trans(0, -0.56, 0.02), M4.rotX(-Math.PI / 2), M4.rotZ(Math.PI));
    for (const p of gm.parts) pose.push([p.mesh, hm, 'gun']);
  } else if (pm.held) { // the held item sits in the right hand
    const im = r.itemMesh(pm.held, false);
    const gp = itemGrip(pm.held, 0.2);
    const hm = im.kind === 'block' ? M4.chain(byTag.armR, M4.trans(0, -0.66, 0.02), M4.scale(0.9, 0.9, 0.9))
      : pm.held === I.BOW // a bow is held upright at your side, other things point forward
        ? M4.chain(byTag.armR, M4.trans(-0.02, -0.58, 0.12), M4.rotX(0.3), M4.rotZ(gp.rot), M4.trans(-gp.x, -gp.y, 0))
        : M4.chain(byTag.armR, M4.trans(0, -0.58, 0.02), M4.rotX(Math.PI / 2 - 0.35), M4.rotY(Math.PI / 2), M4.rotZ(gp.rot), M4.trans(-gp.x, -gp.y, 0));
    pose.push([im.mesh, hm, 'held']);
  }
  return pose;
}

// ── post effects: the scene renders offscreen, then bloom, light shafts and a vignette are added ──
const POST_VS = `#version 300 es
out vec2 vUv;
void main() { vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2)); vUv = p; gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0); }`;
const POST_BRIGHT = `#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uSrc; uniform vec2 uTexel; out vec4 o;
void main() {
  vec3 c = vec3(0.0);
  for (int i = 0; i < 4; i++) { vec2 d = vec2(float(i & 1), float(i >> 1)) - 0.5; c += texture(uSrc, vUv + d * uTexel * 2.0).rgb; }
  c *= 0.25;
  float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
  o = vec4(c * smoothstep(0.82, 1.0, l), 1.0); // only the brightest parts glow
}`;
const POST_BLUR = `#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uSrc; uniform vec2 uDir; out vec4 o;
void main() {
  vec3 c = texture(uSrc, vUv).rgb * 0.227;
  c += (texture(uSrc, vUv + uDir * 1.38).rgb + texture(uSrc, vUv - uDir * 1.38).rgb) * 0.316;
  c += (texture(uSrc, vUv + uDir * 3.23).rgb + texture(uSrc, vUv - uDir * 3.23).rgb) * 0.07;
  o = vec4(c, 1.0);
}`;
const POST_COMPOSITE = `#version 300 es
precision highp float;
in vec2 vUv; uniform sampler2D uScene, uBloom, uDepth; uniform vec2 uSunPos; uniform vec3 uSunCol; uniform float uRays, uBloomK, uVignette;
out vec4 o;
void main() {
  vec3 c = texture(uScene, vUv).rgb;
  c += texture(uBloom, vUv).rgb * uBloomK;
  if (uRays > 0.0) {
    // march toward the sun, gathering open sky that isn't hidden behind terrain or clouds
    vec2 d = (uSunPos - vUv) / 28.0; vec2 p = vUv; float acc = 0.0, w = 1.0;
    for (int i = 0; i < 28; i++) { p += d; if (p.x < 0.0 || p.y < 0.0 || p.x > 1.0 || p.y > 1.0) break; acc += step(0.99999, texture(uDepth, p).r) * w; w *= 0.95; }
    float fall = 1.0 - smoothstep(0.0, 0.9, distance(vUv, uSunPos));
    c += uSunCol * (acc / 28.0) * uRays * (0.4 + 0.6 * fall);
  }
  float v = distance(vUv, vec2(0.5)); c *= 1.0 - uVignette * smoothstep(0.45, 0.95, v);
  o = vec4(c, 1.0);
}`;
class Post {
  constructor(g, msaa) {
    this.g = g; this.gl = g.gl; this.msaa = msaa; this.w = 0; this.h = 0;
    const gl = this.gl;
    const sh = (t, src) => { const s = gl.createShader(t); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
    const prog = (fs, names) => {
      const p = gl.createProgram(); gl.attachShader(p, sh(gl.VERTEX_SHADER, POST_VS)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, fs)); gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
      const u = {}; for (const n of names) u[n] = gl.getUniformLocation(p, n); return { p, u };
    };
    this.bright = prog(POST_BRIGHT, ['uSrc', 'uTexel']);
    this.blur = prog(POST_BLUR, ['uSrc', 'uDir']);
    this.comp = prog(POST_COMPOSITE, ['uScene', 'uBloom', 'uDepth', 'uSunPos', 'uSunCol', 'uRays', 'uBloomK', 'uVignette']);
    this.vao = gl.createVertexArray();
    this.samples = msaa ? Math.min(4, gl.getParameter(gl.MAX_SAMPLES)) : 0;
  }
  tex(w, h, internal, format, type, filter) {
    const gl = this.gl, t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, internal, w, h, 0, format, type, null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    return t;
  }
  fbo(color, depth) {
    const gl = this.gl, f = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, f);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, color, 0);
    if (depth) gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, depth, 0);
    return f;
  }
  free() {
    const gl = this.gl;
    for (const t of [this.color, this.depth, this.b1, this.b2]) if (t) gl.deleteTexture(t);
    for (const f of [this.scene, this.f1, this.f2, this.ms]) if (f) gl.deleteFramebuffer(f);
    for (const r of [this.msColor, this.msDepth]) if (r) gl.deleteRenderbuffer(r);
    this.color = this.depth = this.b1 = this.b2 = this.scene = this.f1 = this.f2 = this.ms = this.msColor = this.msDepth = null;
  }
  resize(w, h) {
    if (w === this.w && h === this.h) return;
    const gl = this.gl; this.free(); this.w = w; this.h = h;
    this.color = this.tex(w, h, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR);
    this.depth = this.tex(w, h, gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, gl.NEAREST);
    this.scene = this.fbo(this.color, this.depth);
    const bw = Math.max(1, w >> 2), bh = Math.max(1, h >> 2);
    this.b1 = this.tex(bw, bh, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR); this.f1 = this.fbo(this.b1);
    this.b2 = this.tex(bw, bh, gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR); this.f2 = this.fbo(this.b2);
    this.bw = bw; this.bh = bh;
    if (this.samples > 1) { // anti-aliasing: draw into multisampled buffers, then resolve into the textures
      this.ms = gl.createFramebuffer(); gl.bindFramebuffer(gl.FRAMEBUFFER, this.ms);
      this.msColor = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, this.msColor);
      gl.renderbufferStorageMultisample(gl.RENDERBUFFER, this.samples, gl.RGBA8, w, h); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, this.msColor);
      this.msDepth = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, this.msDepth);
      gl.renderbufferStorageMultisample(gl.RENDERBUFFER, this.samples, gl.DEPTH_COMPONENT24, w, h); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.RENDERBUFFER, this.msDepth);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }
  begin(w, h) { this.resize(w, h); this.gl.bindFramebuffer(this.gl.FRAMEBUFFER, this.ms || this.scene); }
  end(o) {
    const gl = this.gl, w = this.w, h = this.h;
    if (this.ms) {
      gl.bindFramebuffer(gl.READ_FRAMEBUFFER, this.ms); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, this.scene);
      gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT, gl.NEAREST);
    }
    gl.disable(gl.DEPTH_TEST); gl.disable(gl.BLEND); gl.disable(gl.CULL_FACE); gl.depthMask(false);
    gl.bindVertexArray(this.vao);
    const pass = (P, fbo, vw, vh, src) => { gl.bindFramebuffer(gl.FRAMEBUFFER, fbo); gl.viewport(0, 0, vw, vh); gl.useProgram(P.p); gl.activeTexture(gl.TEXTURE2); gl.bindTexture(gl.TEXTURE_2D, src); gl.uniform1i(P.u.uSrc, 2); };
    pass(this.bright, this.f1, this.bw, this.bh, this.color); gl.uniform2f(this.bright.u.uTexel, 1 / w, 1 / h); gl.drawArrays(gl.TRIANGLES, 0, 3);
    for (let i = 0; i < 2; i++) {
      pass(this.blur, this.f2, this.bw, this.bh, this.b1); gl.uniform2f(this.blur.u.uDir, (1 + i) / this.bw, 0); gl.drawArrays(gl.TRIANGLES, 0, 3);
      pass(this.blur, this.f1, this.bw, this.bh, this.b2); gl.uniform2f(this.blur.u.uDir, 0, (1 + i) / this.bh); gl.drawArrays(gl.TRIANGLES, 0, 3);
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.viewport(0, 0, w, h);
    const C = this.comp; gl.useProgram(C.p);
    gl.activeTexture(gl.TEXTURE2); gl.bindTexture(gl.TEXTURE_2D, this.color); gl.uniform1i(C.u.uScene, 2);
    gl.activeTexture(gl.TEXTURE3); gl.bindTexture(gl.TEXTURE_2D, this.b1); gl.uniform1i(C.u.uBloom, 3);
    gl.activeTexture(gl.TEXTURE4); gl.bindTexture(gl.TEXTURE_2D, this.depth); gl.uniform1i(C.u.uDepth, 4);
    gl.uniform2f(C.u.uSunPos, o.sunPos[0], o.sunPos[1]); gl.uniform3fv(C.u.uSunCol, o.sunCol); gl.uniform1f(C.u.uRays, o.rays); gl.uniform1f(C.u.uBloomK, o.bloom); gl.uniform1f(C.u.uVignette, o.vignette);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.activeTexture(gl.TEXTURE0); gl.bindVertexArray(null);
    gl.useProgram(this.g.prog); gl.enable(gl.DEPTH_TEST); gl.depthMask(true); gl.enable(gl.CULL_FACE);
  }
}

class Renderer {
  constructor(canvas, opts) {
    this.canvas = canvas; this.msaaWanted = !!opts.msaa;
    this.g = new GL(canvas, opts);
    const g = this.g, gl = g.gl;
    this.atlas = buildAtlas();
    this.tex = g.texture(this.atlas, { mipmaps: opts.mipmaps, aniso: opts.aniso });
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, this.tex);
    gl.uniform1i(g.u.uTex, 0);
    this.models = buildModels(g);
    this.lastTime = 0;
    const e = [], cs = [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1], [0, 1, 0], [1, 1, 0], [1, 1, 1], [0, 1, 1]];
    for (const [a, b] of [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]) e.push(...cs[a], ...cs[b]);
    this.lineBox = g.mesh({ pos: e, col: new Float32Array(e.length).fill(0.05) }, gl.LINES);
    const ct = [CRACK_BASE, CRACK_BASE, CRACK_BASE];
    this.crackBox = g.mesh(boxGeo(geoNew(), 0, 0, 0, 1, 1, 1, [1, 1, 1], ct));
    const quad = (s) => ({ pos: [-s, -s, 0, s, -s, 0, s, s, 0, -s, s, 0], uv: [0, 0, 1, 0, 1, 1, 0, 1], idx: [0, 1, 2, 0, 2, 3] });
    this.sun = g.mesh(quad(22)); this.sunHalo = g.mesh(quad(90)); this.moon = g.mesh(quad(17));
    const sr = mulberry32(99), sp = [], sc = [];
    for (let i = 0; i < 1100; i++) { const u = sr() * 2 - 1, a = sr() * Math.PI * 2, r = Math.sqrt(1 - u * u); sp.push(Math.cos(a) * r * 300, u * 300, Math.sin(a) * r * 300); const b = 0.5 + sr() * 0.5; sc.push(b, b, b * (0.9 + sr() * 0.2)); }
    this.stars = g.mesh({ pos: sp, col: sc }, gl.POINTS);
    this.skyBox = g.mesh(boxGeo(geoNew(), -10, -10, -10, 10, 10, 10, [1, 1, 1]));
    // dynamic quads for particles, rain, dropped items
    const quadsGeo = (n) => { const idx = new Uint32Array(n * 6); for (let i = 0; i < n; i++) idx.set([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3], i * 6); return { pos: new Float32Array(n * 12), uv: new Float32Array(n * 8), col: new Float32Array(n * 12), lit: new Float32Array(n * 12), idx }; };
    this.pGeo = quadsGeo(MAX_PARTICLES); this.pMesh = g.mesh(this.pGeo, gl.TRIANGLES, true); this.pMesh.count = 0;
    this.rGeo = quadsGeo(MAX_DROPS); this.rMesh = g.mesh(this.rGeo, gl.TRIANGLES, true); this.rMesh.count = 0;
    this.held = {}; this.dropMeshes = {};
    this.clouds = null; this.particles = new Particles();
    // gameplay asks for bursts on the event bus; the particle setting decides how many we draw
    Events.on('vfx:burst', ({ x, y, z, tile, n, opts, light }) => {
      const q = Settings.d.particles; if (q === 'off') return;
      if (q === 'reduced') n = Math.ceil(n / 3);
      for (let i = 0; i < n; i++) this.particles.spawn(x + (Math.random() - 0.5) * 0.8, y + (Math.random() - 0.5) * 0.8, z + (Math.random() - 0.5) * 0.8, Object.assign({ tile, light }, opts));
    });
    this.rain = []; this.stats = { chunks: 0, tris: 0 };
  }
  setFiltering(mip, aniso) { this.g.filtering(mip, aniso); }
  setPost(on) {
    if (on && !this.post) { try { this.post = new Post(this.g, this.msaaWanted); } catch (e) { console.warn('post effects unavailable', e); this.post = null; } }
    else if (!on && this.post) { this.post.free(); this.post = null; }
  }
  // shadow quality: map size and how far around the player shadows reach
  setShading(fast) { this.g.buildMain(fast); this.lite = fast; if (fast) this.setShadows('off'); else if (this.wantShadows) this.setShadows(this.wantShadows); }
  setShadows(q) {
    this.wantShadows = q;
    if (this.lite) q = 'off'; // the fast shader has no shadows
    // [map size, reach in blocks, seconds between refreshes while nothing big changes]
    const cfg = { low: [1024, 36, 0.25, 4], high: [2048, 64, 0.1, 3], ultra: [4096, 96, 0.05, 2] }[q];
    const sm = this.g.shadowMap(cfg ? cfg[0] : 0);
    this.shadowRadius = sm && cfg ? cfg[1] * Math.min(1, sm.size / cfg[0]) : 0;
    this.shadowEvery = cfg ? cfg[2] : 0; this.shadowGap = cfg ? cfg[3] : 1; this.shadowLvp = null;
  }
  // ── what to draw (Minecraft-style) ──
  // 1. frustum: test each 16-block section of each chunk column
  // 2. cave culling: walk outward from the camera's section, crossing from one section to the next
  //    only through faces joined by open space (sectionVis from the mesher) and never doubling back;
  //    sections the walk can't reach are hidden behind solid ground and aren't drawn
  visibleChunks(world, P, cam) {
    const frame = this.visFrame = (this.visFrame || 0) + 1, out = [];
    for (const ch of world.chunks.values()) {
      if (!ch.meshes) continue;
      const x0 = ch.cx * CS, z0 = ch.cz * CS;
      let fm = 0;
      if (boxInFrustum(P, x0, 0, z0, x0 + CS, CH, z0 + CS)) for (let sct = 0; sct < SECTIONS; sct++) if (boxInFrustum(P, x0, sct * 16, z0, x0 + CS, sct * 16 + 16, z0 + CS)) fm |= 1 << sct;
      ch._frame = frame; ch._fmask = fm; ch._seen = 0;
      if (fm) out.push(ch);
    }
    const sy = Math.floor(cam.y / 16), start = world.getChunk(Math.floor(cam.x / CS), Math.floor(cam.z / CS));
    const cull = this.caveCull !== false && sy >= 0 && sy < SECTIONS && start && start._frame === frame;
    let secs = 0;
    if (cull) {
      const OPP = [1, 0, 3, 2, 5, 4], DX = [1, -1, 0, 0, 0, 0], DY = [0, 0, 1, -1, 0, 0], DZ = [0, 0, 0, 0, 1, -1];
      const qc = [start], qs = [sy], qe = [-1], qd = [0];
      start._seen = 1 << sy;
      for (let h = 0; h < qc.length; h++) {
        const ch = qc[h], sct = qs[h], entry = qe[h], dirs = qd[h], v = ch.vis;
        for (let f = 0; f < 6; f++) {
          if (dirs & (1 << OPP[f])) continue;                                   // never walk back toward the camera
          if (entry >= 0 && v && !(v[sct * 6 + entry] & (1 << f))) continue;  // solid inside: can't see through
          const ns = sct + DY[f]; if (ns < 0 || ns >= SECTIONS) continue;
          const n = DX[f] || DZ[f] ? world.getChunk(ch.cx + DX[f], ch.cz + DZ[f]) : ch;
          if (!n || n._frame !== frame || !(n._fmask & (1 << ns)) || (n._seen & (1 << ns))) continue;
          n._seen |= 1 << ns;
          qc.push(n); qs.push(ns); qe.push(OPP[f]); qd.push(dirs | (1 << f));
        }
      }
    }
    const vis = [];
    for (const ch of out) {
      ch._sec = cull ? ch._fmask & ch._seen : ch._fmask;
      if (!ch._sec) continue;
      const x0 = ch.cx * CS, z0 = ch.cz * CS;
      ch._d = (x0 + 8 - cam.x) ** 2 + (z0 + 8 - cam.z) ** 2; ch._m = ch._m || chunkMatrix(x0, z0);
      for (let k = ch._sec; k; k &= k - 1) secs++;
      vis.push(ch);
    }
    this.secCount = secs;
    return vis.sort((a, b) => a._d - b._d);
  }
  // draws one layer of a chunk: only visible sections, and (for solid blocks) only faces that can
  // point at the camera — a face looking +X can't be seen from a camera west of the chunk
  drawLayer(ch, li, cam, dirCull) {
    const m = ch.meshes[li]; if (!m) return 0;
    if (!m.offs) { this.g.draw(m, ch._m); return m.count / 3; }
    const o = m.offs, sec = ch._sec, x0 = ch.cx * CS, z0 = ch.cz * CS, R = this.rangeBuf || (this.rangeBuf = new Int32Array(64));
    let n = 0, total = 0;
    for (const d of DIR_ORDER) {
      if (dirCull && ((d === 0 && cam.x < x0 - 1) || (d === 1 && cam.x > x0 + CS + 1) || (d === 4 && cam.z < z0 - 1) || (d === 5 && cam.z > z0 + CS + 1))) continue;
      for (let sct = 0; sct < SECTIONS; sct++) {
        if (!(sec & (1 << sct))) continue;
        if (dirCull && ((d === 2 && cam.y < sct * 16 - 1) || (d === 3 && cam.y > sct * 16 + 17))) continue;
        const b = (d * SECTIONS + sct) * 2, a = o[b], e = a + o[b + 1];
        if (e <= a) continue;
        // a short run of hidden faces between two visible ranges is cheaper to draw than a second draw call
        if (n && a - (R[n - 2] + R[n - 1]) <= MERGE_GAP && a >= R[n - 2] + R[n - 1]) R[n - 1] = e - R[n - 2]; else { R[n++] = a; R[n++] = e - a; }
      }
    }
    for (let i = 1; i < n; i += 2) total += R[i];
    this.g.drawRanges(m, ch._m, R, n);
    return total / 3;
  }
  // poses every character once per frame; shadow and colour passes share the result
  poseCharacters(s) {
    const dt = clamp(s.time - (this.lastTime || s.time), 0, 0.1); this.lastTime = s.time;
    for (const m of s.mobs) {
      if (m.type === 'wyrm') { m._pose = this.poseWyrm(m); continue; }
      const t = m.type === 'villager' ? 'villager_' + (m.prof || 'farmer') : m.type; m._pose = poseModel(t, this.models.parts[t], m, animate(m, dt, false));
    }
    const pm = s.playerModel;
    if (pm) {
      pm._pose = playerPose(this, pm, animate(pm, dt, true));
    }
  }
  // the wyrm: a head facing along its flight, a jaw that opens to spit or bite, and a chain of segments
  poseWyrm(m) {
    const P = this.models.parts, out = [];
    let base = M4.chain(M4.trans(m.x, m.y + 0.8, m.z), M4.rotY(m.yaw || 0), M4.rotX(-(m.pitch || 0)));
    if (m.dead > 0) base = M4.mul(base, M4.rotZ(m.dead * 2));
    for (const p of P.wyrm_head) out.push([p.mesh, p.tag === 'jaw' ? M4.chain(base, M4.trans(...p.pivot), M4.rotX(0.15 + (m.spit > 0 || m.state === 'dive' ? 0.55 : 0))) : base, 'body']);
    let prev = [m.x, m.y + 0.8, m.z];
    for (const sg of m.segs || []) {
      const c = [sg.x, sg.y + sg.h / 2, sg.z], dx = prev[0] - c[0], dy = prev[1] - c[1], dz = prev[2] - c[2];
      const M = M4.chain(M4.trans(c[0], c[1], c[2]), M4.rotY(Math.atan2(dx, dz)), M4.rotX(-Math.atan2(dy, Math.hypot(dx, dz))), M4.rotZ(Math.sin(this.lastTime * 2 + sg.i * 0.6) * 0.12));
      for (const p of sg.i === (m.segs.length) ? P.wyrm_tail : P.wyrm_seg) out.push([p.mesh, M, 'body']);
      prev = c;
    }
    return out;
  }
  // renders depth from the sun (or moon) around the camera; returns the light's view-projection or null
  shadowPass(s) {
    const g = this.g, sm = g.sm, R = this.shadowRadius;
    if (!sm || !R || !s.lightCol || Math.max(s.lightCol[0], s.lightCol[1], s.lightCol[2]) < 0.004) return null;
    const L = s.lightDir, c = s.cam;
    let x = [-L[1], L[0], 0]; const xl = Math.hypot(x[0], x[1]) || 1; x = [x[0] / xl, x[1] / xl, 0];
    const y = [L[1] * x[2] - L[2] * x[1], L[2] * x[0] - L[0] * x[2], L[0] * x[1] - L[1] * x[0]];
    const texel = (2 * R) / sm.size, dot = (a) => a[0] * c.x + a[1] * c.y + a[2] * c.z;
    // reuse the last shadow map unless the player moved, the sun turned, terrain changed or it's due a refresh
    const last = this.shadowLast, now = s.time;
    this.shadowFrames = (this.shadowFrames || 0) + 1;
    if (this.shadowLvp && last && !this.shadowStale && (now - last.t < this.shadowEvery || this.shadowFrames < this.shadowGap) &&
      Math.hypot(c.x - last.x, c.z - last.z) < R * 0.12 && Math.abs(c.y - last.y) < 4 && L[0] * last.L[0] + L[1] * last.L[1] + L[2] * last.L[2] > 0.99999) {
      this.shadowSkips = (this.shadowSkips || 0) + 1;
      return this.shadowLvp;
    }
    this.shadowLast = { t: now, x: c.x, y: c.y, z: c.z, L: L.slice() }; this.shadowStale = false; this.shadowFrames = 0;
    this.shadowDraws = (this.shadowDraws || 0) + 1;
    // snap to whole texels so shadow edges don't crawl as you move
    const px = Math.round(dot(x) / texel) * texel, py = Math.round(dot(y) / texel) * texel, pz = dot(L);
    const view = new Float32Array([x[0], y[0], L[0], 0, x[1], y[1], L[1], 0, x[2], y[2], L[2], 0, -px, -py, -pz, 1]);
    const lvp = M4.mul(M4.ortho(-R, R, -R, R, -(R + 90), R + 90), view);
    const P = frustumPlanes(lvp), list = [];
    for (const ch of s.world.chunks.values()) {
      if (!ch.meshes) continue;
      const x0 = ch.cx * CS, z0 = ch.cz * CS;
      if (boxInFrustum(P, x0, 0, z0, x0 + CS, CH, z0 + CS)) { ch._m = ch._m || chunkMatrix(x0, z0); list.push(ch); }
    }
    g.shadowBegin(lvp, { time: s.time, wave: s.opts.wave ? 1 : 0 });
    for (const ch of list) g.shadowDraw(ch.meshes[0], ch._m);
    g.shadowAlpha(0.5);
    for (const ch of list) if (ch.meshes[1]) g.shadowDraw(ch.meshes[1], ch._m);
    g.shadowAlpha(0);
    // characters: their skins cut holes (hair, armor) so bind that texture for the alpha test
    const gl = g.gl;
    gl.bindTexture(gl.TEXTURE_2D, this.models.tex); g.shadowAlpha(0.5);
    for (const m of s.mobs) for (const [mesh, mm] of m._pose) g.shadowDraw(mesh, mm);
    if (s.playerModel) for (const [mesh, mm, tag] of s.playerModel._pose) if (tag !== 'held' && tag !== 'gun') g.shadowDraw(mesh, mm);
    gl.bindTexture(gl.TEXTURE_2D, this.tex);
    g.shadowEnd();
    this.shadowTexel = texel;
    return (this.shadowLvp = lvp);
  }
  buildClouds(seed, mode) {
    if (this.clouds) this.g.free(this.clouds);
    this.clouds = null; this.cloudMode = mode;
    if (mode === 'off') return;
    const N = 96, S = 12, H = 4, geo = geoNew();
    const vnoise = (x, y, G, salt) => {
      const gx = (x / N) * G, gy = (y / N) * G, ix = Math.floor(gx), iy = Math.floor(gy);
      const fx = smoothstep(0, 1, gx - ix), fy = smoothstep(0, 1, gy - iy);
      const h = (a, b) => hash3(((a % G) + G) % G, ((b % G) + G) % G, salt, seed);
      return lerp(lerp(h(ix, iy), h(ix + 1, iy), fx), lerp(h(ix, iy + 1), h(ix + 1, iy + 1), fx), fy);
    };
    const on = (i, j) => { i = ((i % N) + N) % N; j = ((j % N) + N) % N; return vnoise(i, j, 12, 1) * 0.65 + vnoise(i, j, 24, 2) * 0.35 > 0.6; };
    for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
      if (!on(i, j)) continue;
      const x0 = i * S, z0 = j * S;
      if (mode === 'fast') {
        const b = geo.pos.length / 3;
        geo.pos.push(x0, 0, z0, x0 + S, 0, z0, x0 + S, 0, z0 + S, x0, 0, z0 + S); geo.col.push(1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1);
        geo.idx.push(b, b + 1, b + 2, b, b + 2, b + 3); continue;
      }
      // fancy: boxes, hiding faces between neighbouring cloud cells
      const nb = [on(i + 1, j), on(i - 1, j), true, true, on(i, j + 1), on(i, j - 1)];
      for (let f = 0; f < 6; f++) {
        if (f !== 2 && f !== 3 && nb[f]) continue;
        const F = FACES[f], b = geo.pos.length / 3, sh = [0.82, 0.82, 1, 0.68, 0.9, 0.9][f];
        F.c.forEach((c) => { geo.pos.push(x0 + c[0] * S, c[1] * H, z0 + c[2] * S); geo.col.push(sh, sh, sh); });
        geo.idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
      }
    }
    this.cloudSize = N * S;
    this.clouds = this.g.mesh(geo);
  }
  uploadChunk(chunk, layers, vis) {
    // terrain changed: redraw shadows, but only if the chunk is inside the area they cover
    const sl = this.shadowLast, R = this.shadowRadius || 0;
    if (!sl || Math.abs(chunk.cx * CS + 8 - sl.x) < R + 24 && Math.abs(chunk.cz * CS + 8 - sl.z) < R + 24) this.shadowStale = true;
    this.freeChunk(chunk);
    chunk.meshes = layers.map((L) => (L.idx.length ? this.g.mesh(L) : null));
    chunk.vis = vis || null;
    chunk.tris = layers.reduce((a, L) => a + L.idx.length / 3, 0);
  }
  freeChunk(chunk) { if (chunk.meshes) chunk.meshes.forEach((m) => this.g.free(m)); chunk.meshes = null; }
  itemMesh(id, held) {
    const cache = held ? this.held : this.dropMeshes;
    if (cache[id] !== undefined) return cache[id];
    let geo, kind;
    const bl = isBlockId(id) && BLOCKS[id];
    if (id === 0) { geo = boxGeo(geoNew(), -0.07, -0.07, -0.3, 0.07, 0.07, 0.3, rgb01('#c99a76')); kind = 'hand'; }
    else if (bl && ['cube', 'slab', 'chest', 'bed', 'farmland'].includes(bl.model)) {
      const s = held ? 0.13 : 0.12, b = bl.box;
      geo = boxGeo(geoNew(), -s, -s + (b[1]) * 2 * s, -s, s, -s + b[4] * 2 * s, s, [1, 1, 1], bl.facing ? [bl.tex[0], bl.tex[3], bl.tex[2]] : bl.tex);
      kind = 'block';
    } else {
      const t = bl ? (id === B.WHEAT ? TILE.wheat3 : bl.tex[0]) : ITEM_TILE[id];
      geo = this.extrude(t, held ? 0.24 : 0.2);
      kind = 'item';
    }
    return (cache[id] = { mesh: this.g.mesh(geo), kind });
  }
  // which texels of a 16px sprite are solid (row 0 is the top)
  tileMask(tile) {
    const ctx = this.atlas.getContext('2d'), [sx, sy] = tileSrc(tile);
    const d = ctx.getImageData(sx, sy, TILE_PX, TILE_PX).data, k = TILE_PX / 16, out = new Uint8Array(256);
    for (let j = 0; j < 16; j++) for (let i = 0; i < 16; i++) out[j * 16 + i] = d[((j * k + (k >> 1)) * TILE_PX + i * k + (k >> 1)) * 4 + 3] > 127 ? 1 : 0;
    return out;
  }
  // turns a flat sprite into a solid one texel thick: front and back faces plus an edge wall
  // around every solid texel, each wall coloured by the texel it belongs to
  extrude(tile, s) {
    const N = 16, on = this.tileMask(tile), [u0, v0, u1, v1] = tileRect(tile), p = (2 * s) / N, t = p * 0.55;
    const geo = { pos: [], uv: [], col: [], idx: [] };
    const quad = (P, U) => {
      const b = geo.pos.length / 3;
      geo.pos.push(...P); geo.uv.push(...U); geo.col.push(1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1);
      geo.idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
    };
    quad([-s, -s, t, s, -s, t, s, s, t, -s, s, t], [u0, v0, u1, v0, u1, v1, u0, v1]);
    quad([s, -s, -t, -s, -s, -t, -s, s, -t, s, s, -t], [u1, v0, u0, v0, u0, v1, u1, v1]);
    const solid = (i, j) => i >= 0 && j >= 0 && i < N && j < N && on[j * N + i];
    for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
      if (!solid(i, j)) continue;
      const x0 = -s + i * p, x1 = x0 + p, y1 = s - j * p, y0 = y1 - p;
      const cu = u0 + ((i + 0.5) / N) * (u1 - u0), cv = v1 - ((j + 0.5) / N) * (v1 - v0), U = [cu, cv, cu, cv, cu, cv, cu, cv];
      if (!solid(i - 1, j)) quad([x0, y0, -t, x0, y0, t, x0, y1, t, x0, y1, -t], U);
      if (!solid(i + 1, j)) quad([x1, y0, t, x1, y0, -t, x1, y1, -t, x1, y1, t], U);
      if (!solid(i, j - 1)) quad([x0, y1, t, x1, y1, t, x1, y1, -t, x0, y1, -t], U);
      if (!solid(i, j + 1)) quad([x0, y0, -t, x1, y0, -t, x1, y0, t, x0, y0, t], U);
    }
    return geo;
  }
  // attachments sit where they belong on each gun: scope on top, suppressor on the muzzle,
  // a longer magazine below, a grip under the barrel
  attachMesh(id, k) {
    this.attach = this.attach || {};
    const key = id + ':' + k;
    if (this.attach[key] !== undefined) return this.attach[key];
    const M = GUN_MODELS[GUNS[id].kind], [mx, my, mz] = M.muzzle, geo = geoNew(), c = (h) => rgb01(GUN_COL[h]);
    if (k === 'scope') { boxGeo(geo, -0.022, M.sight, -0.16, 0.022, M.sight + 0.045, 0.02, c('poly')); boxGeo(geo, -0.017, M.sight + 0.005, -0.162, 0.017, M.sight + 0.04, -0.158, c('glow')); }
    else if (k === 'muzzle') boxGeo(geo, mx - 0.021, my - 0.021, mz - 0.16, mx + 0.021, my + 0.021, mz + 0.005, c('poly'));
    else if (k === 'mag') { const mp = M.parts.find((p) => p[0] === 'mag'); if (mp) boxGeo(geo, mp[1] - 0.002, mp[2] - 0.07, mp[3], mp[4] + 0.002, mp[2] + 0.005, mp[6], c('dark')); }
    else if (k === 'grip') { const f = M.fore || [0, 0, -0.12]; boxGeo(geo, f[0] - 0.014, f[1] - 0.085, f[2] - 0.02, f[0] + 0.014, f[1], f[2] + 0.02, c('poly')); }
    return (this.attach[key] = geo.pos.length ? this.g.mesh(geo) : null);
  }
  gunModel(id) {
    this.guns = this.guns || {};
    if (this.guns[id]) return this.guns[id];
    const M = GUN_MODELS[GUNS[id].kind], parts = [];
    for (const tag of ['body', 'mag', 'pump']) {
      const geo = geoNew();
      for (const p of M.parts) if (p[0] === tag) boxGeo(geo, p[1], p[2], p[3], p[4], p[5], p[6], rgb01(GUN_COL[p[7]]));
      if (geo.pos.length) parts.push({ tag, mesh: this.g.mesh(geo) });
    }
    return (this.guns[id] = Object.assign({}, M, { parts }));
  }
  // first-person arm: a sleeve and a hand, pointing forward along -z
  armMesh() {
    if (this.arm) return this.arm;
    const geo = geoNew(), L = PLAYER_LOOK;
    boxGeo(geo, -0.075, -0.075, -0.06, 0.075, 0.075, 0.34, rgb01(L.shirt));
    boxGeo(geo, -0.08, -0.08, 0.08, 0.08, 0.08, 0.2, rgb01(L.shirtDark));
    boxGeo(geo, -0.068, -0.068, -0.3, 0.068, 0.068, -0.06, rgb01(L.skin));
    return (this.arm = this.g.mesh(geo));
  }
  fallMesh(id) {
    this.falls = this.falls || {};
    if (!this.falls[id]) this.falls[id] = this.g.mesh(boxGeo(geoNew(), -0.5, 0, -0.5, 0.5, 1, 0.5, [1, 1, 1], BLOCKS[id].tex));
    return this.falls[id];
  }
  // writes camera-facing quads into a dynamic geometry; returns quad count
  billboards(geo, list, cam, max, fn) {
    const rx = Math.cos(cam.yaw), rz = -Math.sin(cam.yaw);
    let n = 0;
    for (const p of list) {
      if (n >= max) break;
      const q = fn(p); if (!q) continue;
      const { x, y, z, w, h, u0, v0, u1, v1, c, sky, blk, a } = q;
      const hw = w / 2, o = n * 12, ou = n * 8;
      geo.pos[o] = x - rx * hw; geo.pos[o + 1] = y; geo.pos[o + 2] = z - rz * hw;
      geo.pos[o + 3] = x + rx * hw; geo.pos[o + 4] = y; geo.pos[o + 5] = z + rz * hw;
      geo.pos[o + 6] = x + rx * hw; geo.pos[o + 7] = y + h; geo.pos[o + 8] = z + rz * hw;
      geo.pos[o + 9] = x - rx * hw; geo.pos[o + 10] = y + h; geo.pos[o + 11] = z - rz * hw;
      geo.uv[ou] = u0; geo.uv[ou + 1] = v0; geo.uv[ou + 2] = u1; geo.uv[ou + 3] = v0; geo.uv[ou + 4] = u1; geo.uv[ou + 5] = v1; geo.uv[ou + 6] = u0; geo.uv[ou + 7] = v1;
      for (let k = 0; k < 4; k++) { geo.col[o + k * 3] = c[0]; geo.col[o + k * 3 + 1] = c[1]; geo.col[o + k * 3 + 2] = c[2]; geo.lit[o + k * 3] = sky; geo.lit[o + k * 3 + 1] = blk; geo.lit[o + k * 3 + 2] = 0.75; } // material code 6, stored as code/8
      n++;
    }
    return n;
  }
  // the gun in first person: hip or sights, kick, sway, reload and inspect animations, two hands, muzzle flash
  drawGun(s, proj, view) {
    const g = this.g, gl = g.gl, G_ = s.gun, M = this.gunModel(G_.id), ease = (x) => x * x * (3 - 2 * x);
    gl.clear(gl.DEPTH_BUFFER_BIT);
    const ld = s.lightDir || [0, 1, 0], vr = view;
    const lv = [vr[0] * ld[0] + vr[4] * ld[1] + vr[8] * ld[2], vr[1] * ld[0] + vr[5] * ld[1] + vr[9] * ld[2], vr[2] * ld[0] + vr[6] * ld[1] + vr[10] * ld[2]];
    g.set({ vp: proj, cam: [0, 0, 0], fog: [1e6, 2e6], haze: 0, mode: 0, tint: [1, 1, 1, 1], texMix: 0, alphaTest: 0, wave: 0, lightDir: lv, shadowOn: 0 });
    g.light(s.handLight[0], s.handLight[1]);
    const a = ease(G_.ads), bob = s.bob, k = G_.kick;
    // hip and sight positions, blended
    const hx = 0.24, hy = -0.22 - M.sight * 0.4, hz = -0.42, sx = 0, sy = -M.sight, sz = -0.3;
    let m = M4.chain(M4.trans(hx + (sx - hx) * a + Math.sin(bob) * 0.012 * (1 - a), hy + (sy - hy) * a - Math.abs(Math.cos(bob)) * 0.014 * (1 - a) - s.equip * 0.4, hz + (sz - hz) * a + k * 0.05),
      M4.rotY(0.05 * (1 - a)), M4.rotX(k * 0.09));
    if (G_.sprint) m = M4.chain(m, M4.trans(0.04, -0.08, 0.02), M4.rotY(0.6), M4.rotX(-0.35));
    let magOff = 0, pumpOff = 0;
    if (G_.reload >= 0) {
      const p = G_.reload, tilt = ease(Math.min(1, p * 4)) * ease(Math.min(1, (1 - p) * 5));
      m = M4.chain(m, M4.trans(0, -0.03 * tilt, 0), M4.rotZ(0.55 * tilt), M4.rotX(-0.3 * tilt));
      if (!G_.shells) magOff = p < 0.15 ? 0 : p < 0.4 ? ease((p - 0.15) / 0.25) : p < 0.55 ? 1 : p < 0.8 ? 1 - ease((p - 0.55) / 0.25) : 0;
      else pumpOff = Math.sin(p * Math.PI) * 0.02;
    }
    if (G_.inspect >= 0) { // turn it to the side, flip it over, bring it back
      const p = G_.inspect, side = ease(Math.min(1, p * 3)) * ease(Math.min(1, (1 - p) * 3));
      m = M4.chain(m, M4.trans(-0.12 * side, 0.04 * side, 0.04 * side), M4.rotY(1.25 * side), M4.rotZ(p > 0.35 && p < 0.75 ? Math.sin((p - 0.35) / 0.4 * Math.PI) * 1.6 : 0));
    }
    if (G_.pump > 0) pumpOff = Math.sin((1 - G_.pump / 0.55) * Math.PI) * 0.09;
    gl.disable(gl.CULL_FACE);
    for (const p of M.parts) g.draw(p.mesh, p.tag === 'mag' ? M4.mul(m, M4.trans(0, -0.22 * magOff, 0.05 * magOff)) : p.tag === 'pump' ? M4.mul(m, M4.trans(0, 0, pumpOff)) : m);
    for (const k of G_.att || []) { const am = this.attachMesh(G_.id, k); if (am) g.draw(am, k === 'mag' ? M4.mul(m, M4.trans(0, -0.22 * magOff, 0.05 * magOff)) : m); }
    // hands: the right on the grip, the left on the fore-end (or reaching for a fresh magazine)
    const arm = this.armMesh();
    g.draw(arm, M4.chain(m, M4.trans(0.0, -0.05, 0.02), M4.rotX(1.15), M4.rotY(0.28), M4.scale(0.8, 0.8, 0.8), M4.trans(0, 0, 0.24)));
    const fore = M.fore || (G_.reload >= 0 && magOff > 0.1 ? [0, -0.12 - 0.2 * magOff, -0.08] : null);
    if (fore) g.draw(arm, M4.chain(m, M4.trans(fore[0] - 0.01, fore[1] - 0.02, fore[2] + pumpOff), M4.rotX(0.75), M4.rotY(-0.75), M4.scale(0.8, 0.8, 0.8), M4.trans(0, 0, 0.26)));
    // muzzle flash: two crossed glowing petals
    if (G_.flash > 0) {
      if (!this.flashMesh) {
        const f = { pos: [], uv: [], col: [], idx: [] }, q = (P) => { const b = f.pos.length / 3; f.pos.push(...P); f.col.push(1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1); f.uv.push(0, 0, 1, 0, 1, 1, 0, 1); f.idx.push(b, b + 1, b + 2, b, b + 2, b + 3); };
        q([-0.07, -0.07, 0, 0.07, -0.07, 0, 0.07, 0.07, 0, -0.07, 0.07, 0]); q([0, -0.06, 0.02, 0, -0.06, -0.14, 0, 0.06, -0.14, 0, 0.06, 0.02]); q([-0.06, 0, 0.02, 0.06, 0, 0.02, 0.06, 0, -0.14, -0.06, 0, -0.14]);
        this.flashMesh = g.mesh(f);
      }
      gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA, gl.ONE); gl.depthMask(false);
      g.set({ mode: 5, texMix: 0, tint: [1, 0.78, 0.35, 1] });
      g.draw(this.flashMesh, M4.chain(m, M4.trans(...M.muzzle), M4.rotZ(Math.random() * 3)));
      g.set({ mode: 0, tint: [1, 1, 1, 1] });
      gl.depthMask(true); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); gl.disable(gl.BLEND);
    }
    gl.enable(gl.CULL_FACE);
  }
  render(s) {
    const g = this.g, gl = g.gl, cv = this.canvas, o = s.opts;
    g.calls = g.drawn || 0; g.drawn = 0; // draw calls in the last frame, for the F3 overlay
    this.poseCharacters(s);
    const lvp = this.shadowPass(s);
    if (this.post) this.post.begin(cv.width, cv.height);
    gl.viewport(0, 0, cv.width, cv.height);
    gl.clearColor(s.fogCol[0], s.fogCol[1], s.fogCol[2], 1);
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    const aspect = cv.width / cv.height, c = s.cam;
    const proj = M4.persp((s.fov * Math.PI) / 180, aspect, 0.05, 900);
    const view = M4.chain(M4.rotX(-c.pitch), M4.rotY(-c.yaw), M4.trans(-c.x, -c.y, -c.z));
    const vp = M4.mul(proj, view), camT = M4.trans(c.x, c.y, c.z);
    const noFog = [1e6, 2e6];
    g.set({ vp, cam: [c.x, c.y, c.z], fog: noFog, fogCol: s.fogCol, texMix: 0, tint: [1, 1, 1, 1], flash: [0, 0, 0], alphaTest: 0, uvOff: [0, 0], pointSize: s.pixelRatio * 1.6,
      time: s.time, handLight: s.handLevel || 0, wave: o.wave ? 1 : 0, waterWave: o.water ? 1 : 0, mode: 2,
      exposure: 0.64 + o.gamma * 0.5, minLight: 0.012 + o.gamma * 0.03, haze: s.underwater || s.inLava ? 0 : 0.3,
      lightDir: s.lightDir || [0, 1, 0], lightCol: s.lightCol || [1, 1, 1], ambSky: s.ambSky || [0.4, 0.45, 0.55], ambGround: s.ambGround || [0.2, 0.18, 0.15],
      blockCol: [1.35, 0.86, 0.5], glow: s.glow, sunDir: s.sunDir, skyTop: s.skyTop, skyHorizon: s.skyHorizon,
      shadowOn: lvp ? 1 : 0, shadowVP: lvp || g.I, shadowInfo: [this.shadowTexel || 0, lvp ? 1 / g.sm.size : 0, 0.0004] });
    g.light(1, 0);

    // terrain, front to back for early depth rejection
    const fog = s.underwater ? [0, 16] : s.inLava ? [0, 3] : [s.fogNear, s.fogFar];
    g.set({ mode: 0, texMix: 1, fog, tint: [1, 1, 1, 1], alphaTest: 0.5 });
    const P = frustumPlanes(vp);
    const vis = this.visibleChunks(s.world, P, c);
    let tris = 0;
    for (const ch of vis) tris += this.drawLayer(ch, 0, c, this.dirCull !== false);
    gl.disable(gl.CULL_FACE);
    for (const ch of vis) tris += this.drawLayer(ch, 1, c, false);
    gl.enable(gl.CULL_FACE);
    this.stats = { chunks: vis.length, tris, sections: this.secCount || 0 };

    // mobs and (in third person) the player, with painted skins
    g.set({ texMix: 1, alphaTest: 0.5 });
    gl.bindTexture(gl.TEXTURE_2D, this.models.tex);
    gl.disable(gl.CULL_FACE);
    for (const m of s.mobs) {
      g.light(m.sky, m.blk);
      g.set({ flash: m.hurt > 0 || m.dead > 0 ? [0.45, 0, 0] : m.burn > 0 ? [0.32, 0.12, 0] : [0, 0, 0] });
      for (const [mesh, mm] of m._pose) g.draw(mesh, mm);
    }
    const pm = s.playerModel;
    if (pm && s.view) {
      g.light(pm.sky, pm.blk);
      g.set({ flash: pm.hurt > 0 ? [0.4, 0, 0] : [0, 0, 0] });
      for (const [mesh, mm, tag] of pm._pose) if (tag !== 'held' && tag !== 'gun') g.draw(mesh, mm);
      gl.bindTexture(gl.TEXTURE_2D, this.tex);
      for (const [mesh, mm, tag] of pm._pose) if (tag === 'held') g.draw(mesh, mm);
      g.set({ texMix: 0, alphaTest: 0 });
      for (const [mesh, mm, tag] of pm._pose) if (tag === 'gun') g.draw(mesh, mm);
      g.set({ texMix: 1, alphaTest: 0.5 });
    }
    gl.bindTexture(gl.TEXTURE_2D, this.tex);
    gl.enable(gl.CULL_FACE);
    g.set({ flash: [0, 0, 0] });
    // dropped items: blocks as tiny cubes, items as sprites
    g.set({ texMix: 1, alphaTest: 0.5 });
    gl.disable(gl.CULL_FACE);
    for (const d of s.drops) {
      const im = this.itemMesh(d.id, false), bob = Math.sin(d.spin * 1.5) * 0.06 + 0.18;
      g.light(d.sky, d.blk);
      const m = M4.chain(M4.trans(d.x, d.y + bob + (im.kind === 'item' ? 0.06 : 0), d.z), M4.rotY(d.spin));
      g.draw(im.mesh, m);
      if (d.count > 1) g.draw(im.mesh, M4.mul(m, M4.trans(0.06, 0.05, -0.06)));
    }
    // arrows: a shaft with a grey head and white fletching, pointing along their flight
    if (s.arrows && s.arrows.length) {
      if (!this.arrowMesh) {
        const ag = geoNew();
        boxGeo(ag, -0.02, -0.02, -0.3, 0.02, 0.02, 0.24, rgb01('#8a6236'));
        boxGeo(ag, -0.035, -0.035, 0.24, 0.035, 0.035, 0.33, rgb01('#c8c8cc'));
        boxGeo(ag, -0.005, -0.06, -0.3, 0.005, 0.06, -0.18, rgb01('#ece8dc')); boxGeo(ag, -0.06, -0.005, -0.3, 0.06, 0.005, -0.18, rgb01('#ece8dc'));
        this.arrowMesh = g.mesh(ag);
      }
      if (!this.boltMesh) this.boltMesh = g.mesh(boxGeo(geoNew(), -0.22, -0.22, -0.22, 0.22, 0.22, 0.22, [1, 1, 1]));
      g.set({ texMix: 0 });
      for (const a of s.arrows) {
        if (a.kind) { // glowing fireballs and void orbs, tumbling as they fly
          g.set({ mode: 2, tint: a.kind === 'fire' ? [1, 0.62, 0.2, 1] : [0.7, 0.5, 1, 1] });
          const sp = s.time * 6;
          g.draw(this.boltMesh, M4.chain(M4.trans(a.x, a.y, a.z), M4.rotY(sp), M4.rotX(sp * 0.7)));
          g.draw(this.boltMesh, M4.chain(M4.trans(a.x, a.y, a.z), M4.rotX(sp), M4.rotZ(sp * 0.5), M4.scale(0.7, 0.7, 0.7)));
          g.set({ mode: 0, tint: [1, 1, 1, 1] });
          continue;
        }
        const L = s.world.light(Math.floor(a.x), Math.floor(a.y), Math.floor(a.z));
        g.light(L.sky / 15, L.blk / 15);
        g.draw(this.arrowMesh, M4.chain(M4.trans(a.x, a.y, a.z), M4.rotY(Math.atan2(a.vx, a.vz)), M4.rotX(-Math.atan2(a.vy, Math.hypot(a.vx, a.vz)))));
      }
      g.set({ texMix: 1 });
    }
    // the skateboard under your feet, flipping and spinning through tricks
    if (s.board) {
      const bd = s.board, tk = bd.trick, k = tk ? tk.k : 0;
      let M = M4.chain(M4.trans(bd.x, bd.y, bd.z), M4.rotY(bd.heading + Math.PI));
      if (tk) M = M4.chain(M, M4.trans(0, Math.sin(k * Math.PI) * 0.35, 0), tk.name === 'Kickflip' ? M4.rotZ(k * Math.PI * 2) : M4.rotY(k * Math.PI * 2));
      else if (bd.grab) M = M4.mul(M, M4.trans(0, 0.12, 0));
      const L = s.world.light(Math.floor(bd.x), Math.floor(bd.y + 0.5), Math.floor(bd.z));
      g.light(L.sky / 15, L.blk / 15);
      gl.bindTexture(gl.TEXTURE_2D, this.models.tex); gl.disable(gl.CULL_FACE);
      for (const p of this.models.parts.skateboard) g.draw(p.mesh, M);
      gl.bindTexture(gl.TEXTURE_2D, this.tex); gl.enable(gl.CULL_FACE);
    }
    // falling sand and gravel: full-size blocks
    for (const f of s.falling) {
      const fm = this.fallMesh(f.id);
      g.light(f.sky ?? 1, f.blk ?? 0);
      g.draw(fm, M4.trans(f.x, f.y, f.z));
    }
    // particles
    const pr = this.particles;
    const np = this.billboards(this.pGeo, pr.list, c, MAX_PARTICLES, (p) => {
      const sz = p.size * (p.glow ? clamp(p.life * 3, 0, 1) : 1);
      return { x: p.x, y: p.y - sz / 2, z: p.z, w: sz, h: sz, u0: p.u0, v0: p.v0, u1: p.u1, v1: p.v1, c: p.c, sky: p.glow ? 1 : p.light, blk: p.glow ? 1 : p.blk || 0 };
    });
    if (np) { g.update(this.pMesh, this.pGeo, np * 6); g.draw(this.pMesh); }
    gl.enable(gl.CULL_FACE);

    // sky dome + celestial bodies, drawn after the opaque world at the far plane so only the sky
    // that actually shows gets shaded (no full-screen pass hidden behind terrain)
    gl.disable(gl.CULL_FACE); gl.depthMask(false); g.set({ skyDepth: 1, fog: noFog });
    if (!s.underwater) {
      g.set({ mode: 1, skyTop: s.skyTop, skyHorizon: s.skyHorizon, sunDir: s.sunDir, glow: s.glow });
      g.draw(this.skyBox, camT);
      g.set({ mode: 2 });
      gl.enable(gl.BLEND);
      const skyRot = M4.mul(camT, M4.rotZ(s.sunAngle));
      if (s.night > 0.02) { g.set({ tint: [1, 1, 1, s.night * (1 - s.rain)], twinkle: 1 }); g.draw(this.stars, skyRot); g.set({ twinkle: 0 }); }
      const sunM = M4.chain(skyRot, M4.trans(250, 0, 0), M4.rotY(-Math.PI / 2));
      if (!s.dim || s.dim === 'over') { // other dimensions have no sun or moon
        g.set({ mode: 5, tint: [1, 0.85, 0.55, 0.35 * (1 - s.rain)] }); g.draw(this.sunHalo, sunM);
        g.set({ mode: 4, tint: [1, 0.96, 0.78, 1 - s.rain * 0.8] }); g.draw(this.sun, sunM);
        const moonM = M4.chain(camT, M4.rotZ(s.sunAngle + Math.PI), M4.trans(250, 0, 0), M4.rotY(-Math.PI / 2));
        g.set({ mode: 5, tint: [0.7, 0.8, 1, 0.12 * (1 - s.rain) * s.night] }); g.draw(this.sunHalo, moonM);
        g.set({ mode: 6, phase: s.moonPhase ?? 1, tint: [0.9, 0.93, 1, 1 - s.rain * 0.8] }); g.draw(this.moon, moonM);
      }
      g.set({ mode: 2 });
      gl.disable(gl.BLEND);
    }
    g.set({ skyDepth: 0, mode: 0, tint: [1, 1, 1, 1], fog }); gl.depthMask(true); gl.enable(gl.CULL_FACE);

    // clouds
    gl.enable(gl.BLEND);
    if (this.clouds && !s.underwater && (!s.dim || s.dim === 'over')) {
      const S = this.cloudSize, drift = s.time * 1.6;
      const ox = drift + S * Math.round((c.x - drift) / S) - S / 2, oz = S * Math.round(c.z / S) - S / 2;
      gl.disable(gl.CULL_FACE);
      const cl = Math.max(0.2, s.daylight) * (1 - s.rain * 0.45);
      g.set({ mode: 2, texMix: 0, alphaTest: 0, tint: [cl, cl, cl * 1.02, this.cloudMode === 'fancy' ? 0.85 : 0.75], fog: [180, 520] });
      if (this.cloudMode === 'fancy') { gl.colorMask(false, false, false, false); g.draw(this.clouds, M4.trans(ox, 96, oz)); gl.colorMask(true, true, true, true); gl.depthFunc(gl.LEQUAL); }
      g.draw(this.clouds, M4.trans(ox, 96, oz));
      gl.depthFunc(gl.LESS);
      gl.enable(gl.CULL_FACE);
    }
    // translucent terrain (water, ice), far to near
    gl.depthMask(false); gl.disable(gl.CULL_FACE);
    g.set({ mode: 3, texMix: 1, tint: [1, 1, 1, 0.84], fog, alphaTest: 0, skyHorizon: s.skyHorizon, sunDir: s.sunDir, daylight: s.daylight });
    for (let i = vis.length - 1; i >= 0; i--) tris += this.drawLayer(vis[i], 2, c, false);
    // rain / snow
    if (s.weather && s.weather.length) {
      const nr = this.billboards(this.rGeo, s.weather, c, MAX_DROPS, (p) => p);
      if (nr) { g.set({ mode: 0, texMix: 1, alphaTest: 0.02, tint: [1, 1, 1, 0.55], fog }); g.update(this.rMesh, this.rGeo, nr * 6); g.draw(this.rMesh); }
    }
    gl.depthMask(true); gl.enable(gl.CULL_FACE);

    // target outline + cracks
    if (s.target) {
      const t = s.target, bx = blockBox(t.id, t.meta || 0);
      const T = M4.chain(M4.trans(t.x + bx[0] - 0.002, t.y + bx[1] - 0.002, t.z + bx[2] - 0.002), M4.scale(bx[3] - bx[0] + 0.004, bx[4] - bx[1] + 0.004, bx[5] - bx[2] + 0.004));
      if (s.crack >= 0) {
        gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(-1, -1); gl.depthMask(false);
        g.set({ mode: 2, tint: [1, 1, 1, 1], texMix: 1, uvOff: [Math.min(9, Math.floor(s.crack * 10)) * CELL / ATLAS_PX, 0], alphaTest: 0.1 });
        g.draw(this.crackBox, T);
        g.set({ uvOff: [0, 0], alphaTest: 0 }); gl.disable(gl.POLYGON_OFFSET_FILL); gl.depthMask(true);
      }
      g.set({ mode: 2, texMix: 0, tint: [1, 1, 1, 0.55], fog: noFog });
      g.draw(this.lineBox, T);
    }
    gl.disable(gl.BLEND);

    // first-person held item
    if (s.showHand && !s.view && s.gun) this.drawGun(s, proj, view);
    else if (s.showHand && !s.view) {
      gl.clear(gl.DEPTH_BUFFER_BIT);
      const h = this.itemMesh(s.held, true);
      const sw = Math.sin(s.swing * Math.PI), bob = s.bob;
      // the hand is drawn in view space, so the light direction is turned into view space too
      const ld = s.lightDir || [0, 1, 0], vr = view;
      const lv = [vr[0] * ld[0] + vr[4] * ld[1] + vr[8] * ld[2], vr[1] * ld[0] + vr[5] * ld[1] + vr[9] * ld[2], vr[2] * ld[0] + vr[6] * ld[1] + vr[10] * ld[2]];
      g.set({ vp: proj, cam: [0, 0, 0], fog: noFog, haze: 0, mode: 0, tint: [1, 1, 1, 1], texMix: 0, alphaTest: 0.5, wave: 0, lightDir: lv, shadowOn: 0 });
      g.light(s.handLight[0], s.handLight[1]);
      // the arm swings in an arc when you attack, bobs as you walk, and dips when you switch items
      const m = M4.chain(M4.trans(0.5 - sw * 0.2 + Math.sin(bob) * 0.016, -0.5 + sw * 0.14 - Math.abs(Math.cos(bob)) * 0.026 - s.equip * 0.5, -0.78 - sw * 0.12),
        M4.rotX(-sw * 0.95), M4.rotY(sw * 0.35));
      const armM = M4.chain(m, M4.trans(0.06, -0.06, 0.12), M4.rotX(0.55), M4.rotY(-0.18), M4.rotZ(-0.1));
      gl.disable(gl.CULL_FACE);
      g.draw(this.armMesh(), armM);
      if (h.kind !== 'hand' && !s.board) {
        // held in the fist at the far end of the arm
        let im;
        if (h.kind === 'block') im = M4.chain(armM, M4.trans(0.0, 0.12, -0.33), M4.rotX(-0.55), M4.rotY(0.78));
        else { // grip point in the fist, the item leaning forward and turned a little toward you
          const gp = itemGrip(s.held, 0.24);
          im = M4.chain(armM, M4.trans(0, 0.02, -0.29), M4.rotX(-0.75), M4.rotY(gp.ry), M4.rotZ(0.3 + gp.rot), M4.trans(-gp.x, -gp.y, 0));
        }
        g.set({ texMix: 1 });
        g.draw(h.mesh, im);
      }
      gl.enable(gl.CULL_FACE);
    }
    if (this.post) {
      // where the sun sits on screen, and how strongly its shafts show
      const sd = s.sunDir, sw = M4.mul(vp, M4.trans(c.x + sd[0] * 100, c.y + sd[1] * 100, c.z + sd[2] * 100));
      const cx = sw[12] / sw[15], cy = sw[13] / sw[15], fwd = [-Math.sin(c.yaw) * Math.cos(c.pitch), Math.sin(c.pitch), -Math.cos(c.yaw) * Math.cos(c.pitch)];
      const facing = fwd[0] * sd[0] + fwd[1] * sd[1] + fwd[2] * sd[2], over = !s.dim || s.dim === 'over';
      const rays = over && !s.underwater && sw[15] > 0 ? clamp(facing * 1.6, 0, 1) * smoothstep(-0.02, 0.15, sd[1]) * (1 - s.rain * 0.9) * 0.3 : 0;
      const lc = s.lightCol || [1, 1, 1], sunCol = [Math.min(1, lc[0] * 0.75 + 0.2), Math.min(1, lc[1] * 0.7 + 0.15), Math.min(1, lc[2] * 0.6 + 0.1)];
      this.post.end({ sunPos: [cx * 0.5 + 0.5, cy * 0.5 + 0.5], sunCol, rays, bloom: s.dim === 'ember' ? 0.45 : 0.3, vignette: 0.18 });
    }
  }
}
// the character preview in the inventory: its own small WebGL view sharing the models
class Doll {
  constructor(atlas) {
    this.cv = document.createElement('canvas'); this.cv.className = 'doll';
    try { this.g = new GL(this.cv, { alpha: true }); } catch (e) { this.g = null; return; }
    this.atlas = atlas; this.tex = this.g.texture(atlas, { mipmaps: false });
    this.models = buildModels(this.g); this.held = {}; this.dropMeshes = {};
    this.pm = { type: 'player', x: 0, y: 0, z: 0, bodyYaw: 0, headYaw: 0, pitch: 0, walkPhase: 0, walking: false, swing: 0 };
    this.look = [0, 0]; this.t = 0;
    addEventListener('mousemove', (e) => {
      if (!this.cv.isConnected) return;
      const r = this.cv.getBoundingClientRect(), cx = r.left + r.width / 2, cy = r.top + r.height * 0.22;
      this.look = [clamp((e.clientX - cx) / 260, -1, 1), clamp((e.clientY - cy) / 260, -1, 1)];
    });
  }
  render(dt, armor, held) {
    const g = this.g; if (!g || !this.cv.isConnected) return;
    const gl = g.gl, cv = this.cv, dpr = Math.min(devicePixelRatio || 1, 2);
    const w = Math.round(cv.clientWidth * dpr), h = Math.round(cv.clientHeight * dpr);
    if (!w || !h) return;
    if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; }
    this.t += dt;
    // turns to look at the mouse, the body following a little
    const pm = this.pm;
    pm.headYaw = -this.look[0] * 0.9; pm.bodyYaw = -this.look[0] * 0.35; pm.pitch = -this.look[1] * 0.6;
    pm.armor = armor; pm.held = held;
    const pose = playerPose(this, pm, animate(pm, dt, true));
    gl.viewport(0, 0, w, h); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    const proj = M4.persp(0.5, w / h, 0.1, 50), view = M4.trans(0, -0.93, -4.25);
    g.set({ vp: M4.mul(proj, view), cam: [0, 0.93, 4.25], fog: [1e6, 2e6], fogCol: [0, 0, 0], haze: 0, mode: 0, texMix: 1, alphaTest: 0.5, tint: [1, 1, 1, 1], flash: [0, 0, 0],
      uvOff: [0, 0], time: this.t, wave: 0, waterWave: 0, handLight: 0, exposure: 0.95, minLight: 0.03, shadowOn: 0,
      lightDir: [0.45, 0.65, 0.62], lightCol: [1.1, 1.04, 0.95], ambSky: [0.5, 0.53, 0.6], ambGround: [0.28, 0.25, 0.22], blockCol: [1, 0.8, 0.6], sunDir: [0, 1, 0], glow: [0, 0, 0] });
    g.light(1, 0);
    gl.disable(gl.CULL_FACE);
    gl.bindTexture(gl.TEXTURE_2D, this.models.tex);
    for (const [mesh, mm, tag] of pose) if (tag !== 'held' && tag !== 'gun') g.draw(mesh, mm);
    gl.bindTexture(gl.TEXTURE_2D, this.tex);
    for (const [mesh, mm, tag] of pose) if (tag === 'held') g.draw(mesh, mm);
    g.set({ texMix: 0, alphaTest: 0 });
    for (const [mesh, mm, tag] of pose) if (tag === 'gun') g.draw(mesh, mm);
  }
}
for (const k of ['itemMesh', 'tileMask', 'extrude', 'gunModel']) Doll.prototype[k] = Renderer.prototype[k];

Object.assign(globalThis, { Particles, Renderer, Doll, playerPose });
});
