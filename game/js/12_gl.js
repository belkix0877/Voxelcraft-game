VC.module('gl', function () {
// ───────────────────────── WebGL2 toolkit ─────────────────────────
const M4 = {
  ident() { const m = new Float32Array(16); m[0] = m[5] = m[10] = m[15] = 1; return m; },
  mul(a, b) {
    const o = new Float32Array(16);
    for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3];
    return o;
  },
  trans(x, y, z) { const m = M4.ident(); m[12] = x; m[13] = y; m[14] = z; return m; },
  scale(x, y, z) { const m = M4.ident(); m[0] = x; m[5] = y; m[10] = z; return m; },
  rotX(a) { const m = M4.ident(), c = Math.cos(a), s = Math.sin(a); m[5] = c; m[6] = s; m[9] = -s; m[10] = c; return m; },
  rotY(a) { const m = M4.ident(), c = Math.cos(a), s = Math.sin(a); m[0] = c; m[2] = -s; m[8] = s; m[10] = c; return m; },
  rotZ(a) { const m = M4.ident(), c = Math.cos(a), s = Math.sin(a); m[0] = c; m[1] = s; m[4] = -s; m[5] = c; return m; },
  persp(fovy, aspect, near, far) {
    const f = 1 / Math.tan(fovy / 2), m = new Float32Array(16);
    m[0] = f / aspect; m[5] = f; m[10] = (far + near) / (near - far); m[11] = -1; m[14] = (2 * far * near) / (near - far);
    return m;
  },
  chain(...ms) { return ms.reduce((a, b) => M4.mul(a, b)); },
};
function frustumPlanes(m) {
  const row = (i) => [m[i], m[4 + i], m[8 + i], m[12 + i]];
  const r0 = row(0), r1 = row(1), r2 = row(2), r3 = row(3), P = [];
  for (const [r, s] of [[r0, 1], [r0, -1], [r1, 1], [r1, -1], [r2, 1], [r2, -1]]) P.push(r3.map((v, i) => v + s * r[i]));
  return P;
}
function boxInFrustum(P, x0, y0, z0, x1, y1, z1) {
  for (const p of P) if (p[0] * (p[0] > 0 ? x1 : x0) + p[1] * (p[1] > 0 ? y1 : y0) + p[2] * (p[2] > 0 ? z1 : z0) + p[3] < 0) return false;
  return true;
}

const VS = `#version 300 es
in vec3 aPos; in vec2 aUv; in vec3 aCol; in vec3 aLit;
uniform mat4 uVP, uModel; uniform vec3 uCam; uniform vec2 uUvOff; uniform float uPointSize;
uniform float uTime, uWave, uWaterWave, uDaylight, uGamma, uMinLight, uHandLight, uTwinkle;
out vec2 vUv; out vec3 vCol; out float vDist; out vec3 vLight; out vec3 vWorld;
void main() {
  vec4 wp = uModel * vec4(aPos, 1.0);
  float w = aLit.z;
  if (w > 0.0 && w < 2.5 && uWave > 0.0) {
    float s = sin(uTime * 1.7 + wp.x * 0.7 + wp.z * 0.5) + sin(uTime * 2.3 + wp.z * 1.1) * 0.5;
    wp.x += s * 0.05 * w * uWave; wp.z += cos(uTime * 1.3 + wp.x * 0.6) * 0.04 * w * uWave;
  } else if (w > 2.5 && uWaterWave > 0.0) {
    wp.y -= (sin(uTime * 1.6 + wp.x * 0.9 + wp.z * 0.6) * 0.5 + 0.5) * 0.06 * uWaterWave;
  }
  gl_Position = uVP * wp;
  vUv = aUv + uUvOff; vCol = aCol; vDist = length(wp.xyz - uCam); vWorld = wp.xyz;
  if (uTwinkle > 0.0) vCol *= 0.7 + 0.3 * sin(uTime * (2.0 + mod(float(gl_VertexID), 3.0)) + float(gl_VertexID) * 12.9898);
  float sky = aLit.x * uDaylight, blk = aLit.y;
  // block light flickers gently, like a flame
  blk *= 0.95 + 0.05 * sin(uTime * 9.0 + dot(floor(wp.xyz), vec3(1.7, 2.3, 1.1)));
  float hd = length(wp.xyz - uCam);
  blk = max(blk, clamp((uHandLight * 15.0 - hd) / 15.0, 0.0, 1.0));
  float l = max(sky, blk);
  float curve = uMinLight + (1.0 - uMinLight) * pow(l, 1.7 - uGamma * 0.8);
  vec3 warm = mix(vec3(1.0), vec3(1.0, 0.84, 0.62), clamp((blk - sky) * 1.6, 0.0, 1.0) * blk);
  vec3 moon = mix(vec3(1.0), vec3(0.72, 0.82, 1.1), clamp(1.0 - uDaylight * 1.7, 0.0, 1.0) * step(blk, sky + 0.04));
  vLight = curve * warm * moon;
  gl_PointSize = uPointSize;
}`;
const FS = `#version 300 es
precision highp float;
in vec2 vUv; in vec3 vCol; in float vDist; in vec3 vLight; in vec3 vWorld;
uniform sampler2D uTex; uniform float uTexMix, uAlphaTest, uTime; uniform vec4 uTint; uniform vec3 uFlash, uFogCol; uniform vec2 uFog;
uniform int uMode; uniform vec3 uCam, uSkyTop, uSkyHorizon, uSunDir, uGlow; uniform float uPhase, uWaterWave, uDaylight;
out vec4 o;
void main() {
  if (uMode == 1) {
    vec3 d = normalize(vWorld - uCam);
    float t = d.y;
    vec3 c = mix(uSkyHorizon, uSkyTop, smoothstep(-0.02, 0.55, t));
    if (t < 0.0) c = mix(uSkyHorizon, uFogCol * 0.8, smoothstep(0.0, -0.35, t));
    float g = max(dot(d, uSunDir), 0.0);
    c += uGlow * (pow(g, 5.0) * 0.55 + pow(g, 40.0) * 0.8) * smoothstep(-0.25, 0.08, t);
    o = vec4(c, 1.0); return;
  }
  vec4 t = mix(vec4(1.0), texture(uTex, vUv), uTexMix);
  if (uAlphaTest > 0.0) t.a = mix(1.0, textureLod(uTex, vUv, 0.0).a, uTexMix);
  vec4 c = t * vec4(vCol, 1.0) * uTint;
  if (c.a < uAlphaTest) discard;
  if (uMode >= 4) { // 4 sun disc, 5 soft halo, 6 moon with phases
    float d = length(vUv - 0.5) * 2.0, m;
    if (uMode == 4) m = smoothstep(1.0, 0.86, d);
    else if (uMode == 5) m = pow(max(1.0 - d, 0.0), 2.2);
    else {
      m = smoothstep(1.0, 0.9, d);
      float lit = smoothstep(0.9, 1.1, length(vUv - vec2(0.5 + uPhase, 0.5)) * 2.0);
      c.rgb *= mix(0.1, 1.0, lit) * (0.92 + 0.08 * sin(vUv.x * 23.0) * sin(vUv.y * 19.0));
      m *= mix(0.3, 1.0, lit);
    }
    o = vec4(c.rgb, c.a * m); return;
  }
  if (uMode == 3) {
    c.rgb *= 1.0 + uWaterWave * 0.08 * sin(uTime * 2.0 + vWorld.x * 1.3 + vWorld.z * 0.9);
  }
  if (uMode != 2) c.rgb *= vLight;
  if (uMode == 3) {
    // water and ice: reflect the sky at grazing angles and catch the sun on top faces
    vec3 n = normalize(cross(dFdx(vWorld), dFdy(vWorld)));
    if (abs(n.y) > 0.6) {
      vec3 d = normalize(vWorld - uCam);
      float fres = pow(1.0 - abs(d.y), 4.0);
      vec3 skyc = uSkyHorizon * clamp(vLight.r * 1.3, 0.25, 1.0);
      c.rgb = mix(c.rgb, skyc, fres * 0.6);
      c.a = mix(c.a, 1.0, fres * 0.5);
      vec3 r = reflect(d, vec3(0.0, 1.0, 0.0));
      float glint = pow(max(dot(r, uSunDir), 0.0), 90.0) * smoothstep(0.0, 0.15, uSunDir.y) * clamp(vLight.r, 0.0, 1.0);
      c.rgb += vec3(1.0, 0.92, 0.75) * glint * 0.9;
    }
  }
  c.rgb += uFlash;
  float f = clamp((vDist - uFog.x) / (uFog.y - uFog.x), 0.0, 1.0);
  o = vec4(mix(c.rgb, uFogCol, f), c.a);
}`;
const UNIFORMS = ['uVP', 'uModel', 'uCam', 'uUvOff', 'uPointSize', 'uTime', 'uWave', 'uWaterWave', 'uDaylight', 'uGamma', 'uMinLight', 'uHandLight',
  'uTex', 'uTexMix', 'uAlphaTest', 'uTint', 'uFlash', 'uFogCol', 'uFog', 'uMode', 'uSkyTop', 'uSkyHorizon', 'uSunDir', 'uGlow', 'uPhase', 'uTwinkle'];

class GL {
  constructor(canvas, opts = {}) {
    const attrs = { antialias: !!opts.msaa, alpha: false, depth: true, powerPreference: 'high-performance', preserveDrawingBuffer: false };
    const gl = canvas.getContext('webgl2', attrs);
    if (!gl) throw new Error('WebGL 2 is not available in this browser.');
    this.gl = gl;
    const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
    const p = gl.createProgram();
    gl.attachShader(p, sh(gl.VERTEX_SHADER, VS)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, FS));
    ['aPos', 'aUv', 'aCol', 'aLit'].forEach((n, i) => gl.bindAttribLocation(p, i, n));
    gl.linkProgram(p);
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
    gl.useProgram(p);
    this.u = {};
    for (const n of UNIFORMS) this.u[n] = gl.getUniformLocation(p, n);
    gl.enable(gl.DEPTH_TEST); gl.enable(gl.CULL_FACE);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.vertexAttrib3f(3, 1, 0, 0);
    this.I = M4.ident();
    this.aniso = gl.getExtension('EXT_texture_filter_anisotropic');
    this.maxAniso = this.aniso ? gl.getParameter(this.aniso.MAX_TEXTURE_MAX_ANISOTROPY_EXT) : 1;
    gl.uniform1i(this.u.uMode, 0);
  }
  gpuInfo() {
    const gl = this.gl, ext = gl.getExtension('WEBGL_debug_renderer_info');
    const renderer = ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
    const vendor = ext ? gl.getParameter(ext.UNMASKED_VENDOR_WEBGL) : gl.getParameter(gl.VENDOR);
    // ANGLE strings look like "ANGLE (NVIDIA, NVIDIA GeForce RTX 3060 Direct3D11 vs_5_0 ps_5_0, D3D11)"
    let api = 'WebGL 2';
    if (/D3D11|Direct3D11/i.test(renderer)) api = 'Direct3D 11';
    else if (/D3D9|Direct3D9/i.test(renderer)) api = 'Direct3D 9';
    else if (/Vulkan/i.test(renderer)) api = 'Vulkan';
    else if (/Metal/i.test(renderer)) api = 'Metal';
    else if (/OpenGL/i.test(renderer)) api = 'OpenGL';
    let name = renderer.replace(/^ANGLE \(/, '').replace(/\)$/, '');
    const parts = name.split(', ');
    if (parts.length >= 2) name = parts[1];
    name = name.replace(/\s*(Direct3D|D3D|vs_|ps_|OpenGL|Vulkan).*$/i, '').replace(/\(0x[0-9a-f]+\)/i, '').trim();
    if (!name && parts.length) name = parts[parts.length - 1].trim();
    const software = /SwiftShader|llvmpipe|Software|Basic Render/i.test(renderer);
    return { renderer, vendor, api, name: name || renderer, software, maxAniso: this.maxAniso };
  }
  texture(canvas, opts = {}) {
    const gl = this.gl, t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, canvas);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 4); // 64px cells -> 4px at level 4, gutters still cover
    gl.generateMipmap(gl.TEXTURE_2D);
    this.tex = t;
    this.filtering(opts.mipmaps !== false, opts.aniso || 1);
    return t;
  }
  filtering(mipmaps, aniso) {
    const gl = this.gl;
    gl.bindTexture(gl.TEXTURE_2D, this.tex);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, mipmaps ? gl.NEAREST_MIPMAP_LINEAR : gl.NEAREST);
    if (this.aniso) gl.texParameterf(gl.TEXTURE_2D, this.aniso.TEXTURE_MAX_ANISOTROPY_EXT, 1);
  }
  mesh(geo, mode, dynamic) {
    const gl = this.gl, nv = geo.pos.length / 3;
    const vao = gl.createVertexArray(); gl.bindVertexArray(vao);
    const bufs = [], usage = dynamic ? gl.DYNAMIC_DRAW : gl.STATIC_DRAW;
    const attr = (loc, data, size) => {
      const b = gl.createBuffer(); bufs.push(b); gl.bindBuffer(gl.ARRAY_BUFFER, b);
      gl.bufferData(gl.ARRAY_BUFFER, data instanceof Float32Array ? data : new Float32Array(data), usage);
      gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, size, gl.FLOAT, false, 0, 0);
      return b;
    };
    attr(0, geo.pos, 3);
    attr(1, geo.uv && geo.uv.length ? geo.uv : new Float32Array(nv * 2), 2);
    attr(2, geo.col && geo.col.length ? geo.col : new Float32Array(nv * 3).fill(1), 3);
    if (geo.lit && geo.lit.length) attr(3, geo.lit, 3); else gl.disableVertexAttribArray(3);
    let count = nv, indexed = false;
    if (geo.idx && geo.idx.length !== undefined && (geo.idx.length || dynamic)) {
      const b = gl.createBuffer(); bufs.push(b); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, b);
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, geo.idx instanceof Uint32Array ? geo.idx : new Uint32Array(geo.idx), gl.STATIC_DRAW);
      count = geo.idx.length; indexed = true;
    }
    gl.bindVertexArray(null);
    return { vao, bufs, count, indexed, mode: mode ?? gl.TRIANGLES, verts: nv };
  }
  // update a dynamic mesh's first 3-4 attribute buffers in place
  update(m, geo, count) {
    const gl = this.gl;
    const put = (i, data) => { gl.bindBuffer(gl.ARRAY_BUFFER, m.bufs[i]); gl.bufferSubData(gl.ARRAY_BUFFER, 0, data); };
    put(0, geo.pos); put(1, geo.uv); put(2, geo.col); if (geo.lit) put(3, geo.lit);
    m.count = count;
  }
  free(m) { if (!m) return; const gl = this.gl; gl.deleteVertexArray(m.vao); m.bufs.forEach((b) => gl.deleteBuffer(b)); }
  draw(m, model) {
    if (!m || !m.count) return;
    const gl = this.gl;
    gl.uniformMatrix4fv(this.u.uModel, false, model || this.I);
    gl.bindVertexArray(m.vao);
    if (m.indexed) gl.drawElements(m.mode, m.count, gl.UNSIGNED_INT, 0); else gl.drawArrays(m.mode, 0, m.count);
  }
  light(sky, blk) { this.gl.vertexAttrib3f(3, sky, blk, 0); }
  set(o) {
    const gl = this.gl, u = this.u;
    for (const k in o) {
      const v = o[k], loc = k === 'vp' ? u.uVP : u['u' + k[0].toUpperCase() + k.slice(1)];
      if (!loc) continue;
      if (k === 'vp') gl.uniformMatrix4fv(loc, false, v);
      else if (k === 'mode') gl.uniform1i(loc, v);
      else if (typeof v === 'number') gl.uniform1f(loc, v);
      else if (v.length === 2) gl.uniform2fv(loc, v);
      else if (v.length === 3) gl.uniform3fv(loc, v);
      else if (v.length === 4) gl.uniform4fv(loc, v);
    }
  }
}

// geometry helpers -----------------------------------------------------------
const geoNew = () => ({ pos: [], uv: [], col: [], idx: [] });
const rgb01 = (h) => hex(h).map((v) => v / 255);
function boxGeo(geo, x0, y0, z0, x1, y1, z1, color, tex) {
  for (let f = 0; f < 6; f++) {
    const F = FACES[f], base = geo.pos.length / 3;
    const tile = tex ? (f === 2 ? tex[0] : f === 3 ? tex[2] : tex[1]) : -1;
    const r = tile >= 0 ? tileRect(tile) : null;
    F.c.forEach((c, k) => {
      const px = c[0] ? x1 : x0, py = c[1] ? y1 : y0, pz = c[2] ? z1 : z0;
      geo.pos.push(px, py, pz);
      if (r) geo.uv.push(FACE_UV[k][0] ? r[2] : r[0], FACE_UV[k][1] ? r[3] : r[1]); else geo.uv.push(0, 0);
      const s = F.shade * 0.3 + 0.7;
      geo.col.push(color[0] * s, color[1] * s, color[2] * s);
    });
    geo.idx.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }
  return geo;
}

// mob models: parts with pivots; swing 'A'/'B' legs, 'arm', 'head'; spider legs 'L0'..'L7'
const leg = (x, z, c, h = 0.375, s = 0.12) => ({ pivot: [x, h, z], swing: (x < 0) === (z > 0) ? 'A' : 'B', boxes: [[-s, -h, -s, s, 0, s, c]] });
const MOB_MODELS = {
  pig: [
    { pivot: [0, 0, 0], boxes: [[-0.31, 0.375, -0.5, 0.31, 0.875, 0.5, '#efa29f']] },
    { pivot: [0, 0.75, 0.42], swing: 'head', boxes: [[-0.25, -0.25, 0, 0.25, 0.25, 0.48, '#efa29f'], [-0.13, -0.16, 0.48, 0.13, 0.03, 0.55, '#d9706f'], [-0.21, 0.03, 0.48, -0.09, 0.13, 0.485, '#1d1414'], [0.09, 0.03, 0.48, 0.21, 0.13, 0.485, '#1d1414']] },
    leg(-0.19, 0.31, '#e48f8b'), leg(0.19, -0.31, '#e48f8b'), leg(0.19, 0.31, '#e48f8b'), leg(-0.19, -0.31, '#e48f8b'),
  ],
  cow: [
    { pivot: [0, 0, 0], boxes: [[-0.36, 0.7, -0.6, 0.36, 1.2, 0.55, '#4a3324'], [-0.37, 0.85, -0.3, 0.37, 1.15, 0.05, '#ece6da'], [-0.12, 0.62, -0.25, 0.12, 0.7, -0.05, '#e8a0a0']] },
    { pivot: [0, 1.1, 0.5], swing: 'head', boxes: [[-0.25, -0.22, 0, 0.25, 0.25, 0.38, '#4a3324'], [-0.19, -0.22, 0.38, 0.19, -0.02, 0.43, '#ece6da'], [-0.34, 0.15, 0.12, -0.25, 0.27, 0.2, '#d8d0c0'], [0.25, 0.15, 0.12, 0.34, 0.27, 0.2, '#d8d0c0'], [-0.2, 0.05, 0.38, -0.09, 0.14, 0.385, '#111'], [0.09, 0.05, 0.38, 0.2, 0.14, 0.385, '#111']] },
    leg(-0.22, 0.4, '#3e2a1e', 0.7, 0.13), leg(0.22, -0.45, '#3e2a1e', 0.7, 0.13), leg(0.22, 0.4, '#3e2a1e', 0.7, 0.13), leg(-0.22, -0.45, '#3e2a1e', 0.7, 0.13),
  ],
  sheep: [
    { pivot: [0, 0, 0], wool: true, boxes: [[-0.4, 0.55, -0.55, 0.4, 1.15, 0.55, '#ebe7de']] },
    { pivot: [0, 0, 0], skin: true, boxes: [[-0.3, 0.62, -0.48, 0.3, 1.02, 0.48, '#d7c7ae']] },
    { pivot: [0, 1.0, 0.5], swing: 'head', boxes: [[-0.19, -0.2, 0, 0.19, 0.2, 0.34, '#c9b8a2'], [-0.15, 0.0, 0.34, -0.06, 0.08, 0.345, '#111'], [0.06, 0.0, 0.34, 0.15, 0.08, 0.345, '#111']] },
    leg(-0.2, 0.35, '#d7c7ae', 0.6, 0.11), leg(0.2, -0.38, '#d7c7ae', 0.6, 0.11), leg(0.2, 0.35, '#d7c7ae', 0.6, 0.11), leg(-0.2, -0.38, '#d7c7ae', 0.6, 0.11),
  ],
  zombie: [
    { pivot: [-0.125, 0.75, 0], swing: 'A', boxes: [[-0.125, -0.75, -0.125, 0.125, 0, 0.125, '#3a3f8c']] },
    { pivot: [0.125, 0.75, 0], swing: 'B', boxes: [[-0.125, -0.75, -0.125, 0.125, 0, 0.125, '#3a3f8c']] },
    { pivot: [0, 0, 0], boxes: [[-0.25, 0.75, -0.125, 0.25, 1.5, 0.125, '#2a8a88']] },
    { pivot: [0, 1.5, 0], swing: 'head', boxes: [[-0.25, 0, -0.25, 0.25, 0.5, 0.25, '#5c9c47'], [-0.19, 0.2, 0.25, -0.06, 0.29, 0.255, '#101410'], [0.06, 0.2, 0.25, 0.19, 0.29, 0.255, '#101410']] },
    { pivot: [-0.375, 1.375, 0], swing: 'arm', boxes: [[-0.125, -0.125, -0.06, 0.125, 0.125, 0.7, '#5c9c47']] },
    { pivot: [0.375, 1.375, 0], swing: 'arm', boxes: [[-0.125, -0.125, -0.06, 0.125, 0.125, 0.7, '#5c9c47']] },
  ],
  spider: [
    { pivot: [0, 0, 0], boxes: [[-0.38, 0.3, -0.75, 0.38, 0.85, 0.05, '#2b231e'], [-0.24, 0.35, 0.05, 0.24, 0.7, 0.3, '#3a302a']] },
    { pivot: [0, 0.55, 0.3], swing: 'head', boxes: [[-0.25, -0.2, 0, 0.25, 0.22, 0.38, '#2b231e'], [-0.18, 0.02, 0.38, -0.08, 0.1, 0.385, '#e02020'], [0.08, 0.02, 0.38, 0.18, 0.1, 0.385, '#e02020'], [-0.04, 0.06, 0.38, 0.04, 0.12, 0.385, '#e02020']] },
    ...[0, 1, 2, 3].flatMap((i) => [-1, 1].map((side) => ({ pivot: [side * 0.2, 0.55, 0.15 - i * 0.18], swing: 'L' + (i * 2 + (side > 0 ? 1 : 0)), side, boxes: [[side > 0 ? 0 : -0.95, -0.05, -0.05, side > 0 ? 0.95 : 0, 0.05, 0.05, '#241d19']] }))),
  ],
};
Object.assign(globalThis, { M4, frustumPlanes, boxInFrustum, GL, geoNew, rgb01, boxGeo, MOB_MODELS });
});
