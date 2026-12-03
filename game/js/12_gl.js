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
  ortho(l, r, b, t, n, f) {
    const m = new Float32Array(16);
    m[0] = 2 / (r - l); m[5] = 2 / (t - b); m[10] = -2 / (f - n);
    m[12] = -(r + l) / (r - l); m[13] = -(t + b) / (t - b); m[14] = -(f + n) / (f - n); m[15] = 1;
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

// vertex material codes in aLit.z: 0 solid, 0..1 leaves (wave amount), 3 water surface,
// 4..5 plants (4 + wave amount), 6 flat-lit sprites (particles, rain)
const WAVE_GLSL = `
uniform float uTime, uWave, uWaterWave;
vec4 wavePos(vec4 wp, float w, out float mat) {
  float amp = 0.0; mat = 0.0;
  if (w > 5.5) mat = 4.0;
  else if (w > 3.5) { mat = 2.0; amp = w - 4.0; }
  else if (w > 2.5) mat = 3.0;
  else if (w > 0.25) { mat = 1.0; amp = w; }
  if (amp > 0.0 && uWave > 0.0) {
    float s = sin(uTime * 1.7 + wp.x * 0.7 + wp.z * 0.5) + sin(uTime * 2.3 + wp.z * 1.1) * 0.5;
    wp.x += s * 0.05 * amp * uWave; wp.z += cos(uTime * 1.3 + wp.x * 0.6) * 0.04 * amp * uWave;
  } else if (mat == 3.0 && uWaterWave > 0.0) {
    wp.y -= (sin(uTime * 1.6 + wp.x * 0.9 + wp.z * 0.6) * 0.5 + 0.5) * 0.06 * uWaterWave;
  }
  return wp;
}`;
const VS = `#version 300 es
in vec3 aPos; in vec2 aUv; in vec3 aCol; in vec3 aLit;
uniform mat4 uVP, uModel; uniform vec3 uCam; uniform vec2 uUvOff; uniform float uPointSize;
uniform float uHandLight, uTwinkle;
${WAVE_GLSL}
out vec2 vUv; out vec3 vCol; out float vDist; out vec3 vWorld; out vec2 vLit; flat out float vMat;
void main() {
  float mat;
  vec4 wp = wavePos(uModel * vec4(aPos, 1.0), aLit.z, mat);
  gl_Position = uVP * wp;
  vUv = aUv + uUvOff; vCol = aCol; vDist = length(wp.xyz - uCam); vWorld = wp.xyz; vMat = mat;
  if (uTwinkle > 0.0) vCol *= 0.7 + 0.3 * sin(uTime * (2.0 + mod(float(gl_VertexID), 3.0)) + float(gl_VertexID) * 12.9898);
  // block light flickers gently, like a flame; a torch in hand lights the area around you
  float blk = aLit.y * (0.95 + 0.05 * sin(uTime * 9.0 + dot(floor(wp.xyz), vec3(1.7, 2.3, 1.1))));
  blk = max(blk, clamp((uHandLight * 15.0 - vDist) / 15.0, 0.0, 1.0));
  vLit = vec2(aLit.x, blk);
  gl_PointSize = uPointSize;
}`;
const FS = `#version 300 es
precision highp float; precision highp sampler2DShadow;
in vec2 vUv; in vec3 vCol; in float vDist; in vec3 vWorld; in vec2 vLit; flat in float vMat;
uniform sampler2D uTex; uniform sampler2DShadow uShadowMap;
uniform float uTexMix, uAlphaTest, uTime, uPhase, uWaterWave, uExposure, uMinLight, uShadowOn, uHaze;
uniform vec4 uTint; uniform vec3 uFlash, uFogCol; uniform vec2 uFog;
uniform int uMode; uniform vec3 uCam, uSkyTop, uSkyHorizon, uSunDir, uGlow;
uniform vec3 uLightDir, uLightCol, uAmbSky, uAmbGround, uBlockCol, uShadowInfo;
uniform mat4 uShadowVP;
out vec4 o;
vec3 aces(vec3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }
// sun shadow: 1 lit, 0 shadowed; fade says how much to fall back to sky light near the map edge
float shadowAt(vec3 p, vec3 n, out float fade) {
  fade = 1.0;
  if (uShadowOn < 0.5) return 1.0;
  vec4 s = uShadowVP * vec4(p + n * uShadowInfo.x * 1.6, 1.0);
  vec3 c = s.xyz * 0.5 + 0.5;
  vec2 e = abs(c.xy - 0.5) * 2.0;
  fade = smoothstep(0.82, 0.98, max(e.x, e.y));
  if (fade >= 1.0 || c.z >= 1.0) { fade = 1.0; return 1.0; }
  float t = uShadowInfo.y, z = c.z - uShadowInfo.z, sum = 0.0;
  sum += texture(uShadowMap, vec3(c.xy + vec2(-0.6, -0.2) * t, z));
  sum += texture(uShadowMap, vec3(c.xy + vec2(0.2, -0.6) * t, z));
  sum += texture(uShadowMap, vec3(c.xy + vec2(0.6, 0.2) * t, z));
  sum += texture(uShadowMap, vec3(c.xy + vec2(-0.2, 0.6) * t, z));
  return sum * 0.25;
}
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
  vec3 V = normalize(uCam - vWorld);
  // fog: smooth fade at the edge of the loaded world plus a little aerial haze, brighter toward the sun
  float f = clamp((vDist - uFog.x) / (uFog.y - uFog.x), 0.0, 1.0);
  f = max(f * f * (3.0 - 2.0 * f), (1.0 - exp(-vDist / uFog.y * 1.6)) * uHaze);
  vec3 fogc = uFogCol + uGlow * pow(max(dot(-V, uSunDir), 0.0), 6.0) * 0.5;
  if (uMode == 2) { o = vec4(mix(c.rgb + uFlash, fogc, f), c.a); return; }

  // flat face normal from screen-space derivatives, turned toward the viewer
  vec3 n = normalize(cross(dFdx(vWorld), dFdy(vWorld)));
  if (dot(n, V) < 0.0) n = -n;
  int mat = int(vMat + 0.5);
  if (mat == 2 || mat == 4) n = vec3(0.0, 1.0, 0.0);
  vec3 L = uLightDir;
  float ndl = dot(n, L), diff;
  if (mat == 1) diff = max(ndl * 0.6 + 0.4, 0.0) + pow(max(dot(-V, L), 0.0), 5.0) * 0.6; // leaves: wrap light + glow through
  else if (mat == 2) diff = max(L.y, 0.0) * 0.55 + 0.25 + pow(max(dot(-V, L), 0.0), 5.0) * 0.4;
  else if (mat == 4) diff = 0.45;
  else diff = max(ndl, 0.0);
  float sky = vLit.x, blk = vLit.y;
  // direct light reaches open sky; shadows refine it close to the player
  float gate = smoothstep(0.72, 0.98, sky);
  if (diff > 0.0 && uShadowOn > 0.5) {
    float fade, s = shadowAt(vWorld, n, fade);
    gate = mix(s * smoothstep(0.1, 0.45, sky), gate, fade);
  }
  float up = n.y * 0.5 + 0.5;
  vec3 amb = mix(uAmbGround, uAmbSky, up) * pow(sky, 1.5) * (1.0 - abs(n.x) * 0.1);
  vec3 bl = uBlockCol * pow(blk, 2.1) * (0.7 + 0.3 * up);
  vec3 light = amb + uLightCol * diff * gate + bl + uMinLight;
  vec3 col = pow(c.rgb, vec3(2.2)) * light;
  float alpha = c.a;
  if (uMode == 3 && n.y > 0.6) {
    // water and ice: rippled normal, sky reflection with fresnel, sun or moon highlight
    vec2 p = vWorld.xz; float tt = uTime * (0.4 + uWaterWave);
    vec2 g = vec2(cos(p.x * 1.9 + tt * 1.7) * 0.5 + cos((p.x + p.y) * 3.1 + tt * 2.3) * 0.3 + cos(p.x * 5.3 - p.y * 2.1 + tt * 3.1) * 0.2,
                  cos(p.y * 1.7 + tt * 1.4) * 0.5 + cos((p.y - p.x) * 2.7 + tt * 2.0) * 0.3 + cos(p.y * 4.9 + p.x * 1.7 + tt * 2.8) * 0.2) * 0.07;
    vec3 wn = normalize(vec3(g.x, 1.0, g.y));
    float fres = 0.03 + 0.97 * pow(1.0 - max(dot(wn, V), 0.0), 5.0);
    vec3 R = reflect(-V, wn);
    vec3 skyc = pow(mix(uSkyHorizon, uSkyTop, smoothstep(0.0, 0.6, R.y)), vec3(2.2)) * (0.15 + 0.85 * pow(sky, 1.5));
    col = mix(col, skyc, fres * 0.9);
    alpha = mix(alpha, 1.0, fres * 0.7);
    float sp = pow(max(dot(R, L), 0.0), 260.0) * gate;
    col += uLightCol * sp * 4.0;
    alpha = min(1.0, alpha + sp);
  }
  col = aces(col * uExposure);
  col = pow(mix(vec3(dot(col, vec3(0.2126, 0.7152, 0.0722))), col, 0.9), vec3(1.0 / 2.2));
  o = vec4(mix(col + uFlash, fogc, f), alpha);
}`;
// depth-only pass from the sun for shadow mapping
const SHADOW_VS = `#version 300 es
in vec3 aPos; in vec2 aUv; in vec3 aLit;
uniform mat4 uVP, uModel;
${WAVE_GLSL}
out vec2 vUv;
void main() { float mat; vUv = aUv; gl_Position = uVP * wavePos(uModel * vec4(aPos, 1.0), aLit.z, mat); }`;
const SHADOW_FS = `#version 300 es
precision mediump float;
in vec2 vUv; uniform sampler2D uTex; uniform float uAlphaTest; out vec4 o;
void main() { if (uAlphaTest > 0.0 && textureLod(uTex, vUv, 0.0).a < uAlphaTest) discard; o = vec4(1.0); }`;
const UNIFORMS = ['uVP', 'uModel', 'uCam', 'uUvOff', 'uPointSize', 'uTime', 'uWave', 'uWaterWave', 'uExposure', 'uMinLight', 'uHandLight',
  'uTex', 'uTexMix', 'uAlphaTest', 'uTint', 'uFlash', 'uFogCol', 'uFog', 'uMode', 'uSkyTop', 'uSkyHorizon', 'uSunDir', 'uGlow', 'uPhase', 'uTwinkle',
  'uShadowMap', 'uShadowOn', 'uShadowVP', 'uShadowInfo', 'uLightDir', 'uLightCol', 'uAmbSky', 'uAmbGround', 'uBlockCol', 'uHaze'];

class GL {
  constructor(canvas, opts = {}) {
    const attrs = { antialias: !!opts.msaa, alpha: false, depth: true, powerPreference: 'high-performance', preserveDrawingBuffer: false };
    const gl = canvas.getContext('webgl2', attrs);
    if (!gl) throw new Error('WebGL 2 is not available in this browser.');
    this.gl = gl;
    const sh = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
    const prog = (vs, fs) => {
      const p = gl.createProgram();
      gl.attachShader(p, sh(gl.VERTEX_SHADER, vs)); gl.attachShader(p, sh(gl.FRAGMENT_SHADER, fs));
      ['aPos', 'aUv', 'aCol', 'aLit'].forEach((n, i) => gl.bindAttribLocation(p, i, n));
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
      return p;
    };
    // shadow program first, so the main one is left in use
    this.sp = prog(SHADOW_VS, SHADOW_FS);
    this.su = {};
    for (const n of ['uVP', 'uModel', 'uTime', 'uWave', 'uWaterWave', 'uTex', 'uAlphaTest']) this.su[n] = gl.getUniformLocation(this.sp, n);
    gl.useProgram(this.sp); gl.uniform1i(this.su.uTex, 0);
    const p = prog(VS, FS);
    this.prog = p;
    gl.useProgram(p);
    this.u = {};
    for (const n of UNIFORMS) this.u[n] = gl.getUniformLocation(p, n);
    gl.uniform1i(this.u.uShadowMap, 1);
    // a 1x1 "always lit" depth texture keeps the shadow sampler valid while shadows are off
    this.noShadow = this.depthTexture(1, new Uint32Array([0xffffffff]));
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, this.noShadow); gl.activeTexture(gl.TEXTURE0);
    gl.enable(gl.DEPTH_TEST); gl.enable(gl.CULL_FACE);
    gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    gl.vertexAttrib3f(3, 1, 0, 0);
    this.I = M4.ident();
    this.aniso = gl.getExtension('EXT_texture_filter_anisotropic');
    this.maxAniso = this.aniso ? gl.getParameter(this.aniso.MAX_TEXTURE_MAX_ANISOTROPY_EXT) : 1;
    gl.uniform1i(this.u.uMode, 0);
  }
  depthTexture(size, data) {
    const gl = this.gl, t = gl.createTexture();
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.DEPTH_COMPONENT24, size, size, 0, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, data || null);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_MODE, gl.COMPARE_REF_TO_TEXTURE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_COMPARE_FUNC, gl.LEQUAL);
    return t;
  }
  // sun shadow map: a depth texture plus a framebuffer to render into it (size 0 turns shadows off)
  shadowMap(size) {
    const gl = this.gl;
    if (this.sm) { gl.deleteFramebuffer(this.sm.fbo); gl.deleteTexture(this.sm.tex); this.sm = null; }
    let tex = this.noShadow;
    if (size) {
      size = Math.min(size, gl.getParameter(gl.MAX_TEXTURE_SIZE));
      tex = this.depthTexture(size);
      const fbo = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fbo);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, tex, 0);
      gl.drawBuffers([gl.NONE]); gl.readBuffer(gl.NONE);
      const ok = gl.checkFramebufferStatus(gl.FRAMEBUFFER) === gl.FRAMEBUFFER_COMPLETE;
      gl.bindFramebuffer(gl.FRAMEBUFFER, null);
      if (ok) this.sm = { tex, fbo, size };
      else { gl.deleteFramebuffer(fbo); gl.deleteTexture(tex); tex = this.noShadow; }
    }
    gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, tex); gl.activeTexture(gl.TEXTURE0);
    if (this.tex) gl.bindTexture(gl.TEXTURE_2D, this.tex);
    return this.sm;
  }
  // render depth from the light: begin, draw meshes, end
  shadowBegin(lightVP, o) {
    const gl = this.gl, sm = this.sm;
    gl.bindFramebuffer(gl.FRAMEBUFFER, sm.fbo);
    gl.viewport(0, 0, sm.size, sm.size);
    gl.clear(gl.DEPTH_BUFFER_BIT);
    gl.useProgram(this.sp);
    gl.uniformMatrix4fv(this.su.uVP, false, lightVP);
    gl.uniform1f(this.su.uTime, o.time); gl.uniform1f(this.su.uWave, o.wave); gl.uniform1f(this.su.uWaterWave, 0);
    gl.uniform1f(this.su.uAlphaTest, 0);
    gl.disable(gl.CULL_FACE);
    gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(1.6, 3);
  }
  shadowAlpha(a) { this.gl.uniform1f(this.su.uAlphaTest, a); }
  shadowDraw(m, model) {
    if (!m || !m.count) return;
    const gl = this.gl;
    gl.uniformMatrix4fv(this.su.uModel, false, model || this.I);
    gl.bindVertexArray(m.vao);
    if (m.indexed) gl.drawElements(m.mode, m.count, gl.UNSIGNED_INT, 0); else gl.drawArrays(m.mode, 0, m.count);
  }
  shadowEnd() {
    const gl = this.gl;
    gl.disable(gl.POLYGON_OFFSET_FILL); gl.enable(gl.CULL_FACE);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.useProgram(this.prog);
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
      if (k === 'vp' || v.length === 16) gl.uniformMatrix4fv(loc, false, v);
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
      geo.col.push(color[0], color[1], color[2]); // faces are shaded by the lights in the shader
    });
    geo.idx.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }
  return geo;
}

// the player character's colours (an original look: teal tunic, leather belt, red scarf)
const PLAYER_LOOK = { skin: '#d9a47c', skinDark: '#c48e66', hair: '#4e3320', shirt: '#2f7f74', shirtDark: '#25665d', belt: '#5c3c22', buckle: '#d8b04a',
  pants: '#4b4038', pantsDark: '#3d332c', boots: '#33251b', scarf: '#b4432f', eyes: '#2a3a5a' };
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
Object.assign(globalThis, { M4, frustumPlanes, boxInFrustum, GL, geoNew, rgb01, boxGeo, MOB_MODELS, PLAYER_LOOK });
});
