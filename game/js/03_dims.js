VC.module('dims', function () {
// ───────────────────────── the Emberdeep and the Skyreach ─────────────────────────
const LAVA_Y = 22; // the Emberdeep's lava sea level
const DIMS = {
  over: { name: 'Overworld' },
  ember: { name: 'The Emberdeep', frame: B.BASALT, portal: B.EMBER_PORTAL, key: I.EMBER_STRIKER },
  sky: { name: 'The Skyreach', frame: B.EMBER_BRICKS, portal: B.SKY_PORTAL, key: I.RIFT_KEY },
};
// which dimension a portal leads to from where you stand
const portalTarget = (portalId, here) => (here !== 'over' ? 'over' : portalId === B.EMBER_PORTAL ? 'ember' : 'sky');

// a scorched wasteland under a smoky sky: ashstone hills and spires around a sea of lava
class EmberGen {
  constructor(seed) {
    this.seed = seed | 0; this.version = 2; this.dim = 'ember';
    const n = (k) => new Noise((this.seed * 37 + k * 6151 + 7) | 0);
    this.nBase = n(1); this.nRidge = n(2); this.nDet = n(3); this.nCaveA = n(4); this.nCaveB = n(5); this.nSpire = n(6); this.nGlow = n(7);
  }
  climate() { return { t: 1, m: -1 }; }
  tint() { return [0.86, 0.72, 0.5]; }
  column(x, z) {
    const base = this.nBase.fbm2(x / 260, z / 260, 4);
    const ridge = clamp(1 - Math.abs(this.nRidge.fbm2(x / 120, z / 120, 3)) * 1.8, 0, 1);
    let h = LAVA_Y - 3 + base * 22 + ridge * ridge * 16 * smoothstep(-0.2, 0.3, base) + this.nDet.fbm2(x / 30, z / 30, 2) * 3;
    // spires of basalt-cored ashstone poke up here and there
    const sp = this.nSpire.n2(x / 9, z / 9);
    if (sp > 0.72 && base > -0.35) h += (sp - 0.72) * 90;
    h = Math.round(clamp(h, 3, CH - 4));
    return { h, biome: BIOME.EMBER, t: 1, m: -1, mtn: 0, spire: sp > 0.72 };
  }
  generate(cx, cz, b, meta) {
    const x0 = cx * CS, z0 = cz * CS, s = this.seed, PL = CS * CS;
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      const x = x0 + lx, z = z0 + lz, col = this.column(x, z), h = col.h, top = Math.max(h, LAVA_Y);
      for (let y = 0; y <= top; y++) {
        let id;
        if (y === 0 || (y <= 2 && hash3(x, y, z, s + 1) < 0.5)) id = B.BEDROCK;
        else if (y <= h) {
          const depth = h - y;
          id = col.spire && depth > 1 ? B.BASALT : depth < 3 && h <= LAVA_Y + 1 ? B.CINDER : B.ASHSTONE;
          if (depth === 0 && h > LAVA_Y + 1 && hash3(x, 5, z, s + 2) < 0.12) id = B.CINDER;
          if (y > 3 && depth > 2) {
            const a = this.nCaveA.n3(x / 26, y / 14, z / 26), c = this.nCaveB.n3(x / 26, y / 14, z / 26);
            if (a * a + c * c < 0.014) id = y <= 10 ? B.LAVA : 0;
            else if (id === B.ASHSTONE && hash3(x >> 1, y >> 1, z >> 1, s + 3) < 0.03 && hash3(x, y, z, s + 4) < 0.6) id = B.EMBER_ORE;
            else if (id === B.ASHSTONE && y < 18 && hash3(x >> 1, y >> 1, z >> 1, s + 8) < 0.0035 && hash3(x, y, z, s + 9) < 0.5) id = B.AETHER_ORE; // deep and rare
          }
        } else id = B.LAVA; // below the lava sea level
        b[lx + lz * CS + y * PL] = id;
      }
      // glowcaps on dry ground, charred trees now and then
      if (h > LAVA_Y && h + 1 < CH) {
        const above = lx + lz * CS + (h + 1) * PL, r = hash3(x, 9, z, s + 5);
        if (b[above - PL] === B.ASHSTONE || b[above - PL] === B.CINDER) {
          if (r < 0.035 * (1 + this.nGlow.n2(x / 20, z / 20))) b[above] = B.GLOWCAP;
          else if (r > 0.994 && h < CH - 10) this.charTree(x, h, z, b, x0, z0);
        }
      }
    }
  }
  // a dead, blackened tree with crooked branches
  charTree(x, h, z, b, x0, z0) {
    const R = mulberry32((hash3(x, 3, z, this.seed + 6) * 4294967296) | 0), PL = CS * CS;
    const put = (wx, wy, wz, id) => { const lx = wx - x0, lz = wz - z0; if (lx >= 0 && lx < CS && lz >= 0 && lz < CS && wy < CH) b[lx + lz * CS + wy * PL] = id; };
    const th = 4 + Math.floor(R() * 4);
    for (let y = h + 1; y <= h + th; y++) put(x, y, z, B.CHARWOOD);
    for (let i = 0; i < 2; i++) { const dx = R() < 0.5 ? 1 : -1, dz = R() < 0.5 ? 1 : 0, y = h + 2 + Math.floor(R() * (th - 2)); put(x + dx, y, z + dz, B.CHARWOOD); put(x + dx * 2, y + 1, z + dz * 2, B.CHARWOOD); }
  }
  findSpawn() {
    for (let r = 0; r < 600; r += 4) for (let a = 0; a < 6.28; a += 0.5) {
      const x = Math.round(Math.cos(a) * r), z = Math.round(Math.sin(a) * r), c = this.column(x, z);
      if (c.h > LAVA_Y + 1 && !c.spire) return { x: x + 0.5, z: z + 0.5, h: c.h };
    }
    return { x: 0.5, z: 0.5, h: LAVA_Y + 2 };
  }
}

// floating islands of pale voidstone drifting in a starlit void
class SkyGen {
  constructor(seed) {
    this.seed = seed | 0; this.version = 2; this.dim = 'sky';
    const n = (k) => new Noise((this.seed * 41 + k * 4999 + 11) | 0);
    this.nIsle = n(1); this.nIsle2 = n(2); this.nTop = n(3); this.nFlora = n(4);
  }
  climate() { return { t: 0, m: 0.5 }; }
  tint() { return [0.8, 0.7, 1]; }
  // density > 0 is solid: blobby noise in a band, plus a big home island around the origin
  density(x, y, z) {
    const band = 1 - ((y - 34) / 20) ** 2;
    if (band <= 0) return -1;
    let d = this.nIsle.n3(x / 46, y / 22, z / 46) * 0.8 + this.nIsle2.n3(x / 18, y / 12, z / 18) * 0.25 - 0.38 + band * 0.32;
    // flat tops, tapering undersides
    d -= Math.max(0, y - 40) * 0.06;
    const home = 1 - Math.hypot(x, z) / 44;
    if (home > 0 && y <= 40 && y > 40 - home * 22) d = Math.max(d, home * 0.9 - (40 - y) * 0.02);
    return d;
  }
  column(x, z) {
    for (let y = 56; y > 10; y--) if (this.density(x, y, z) > 0) return { h: y, biome: BIOME.SKY, t: 0, m: 0.5, mtn: 0 };
    return { h: -1, biome: BIOME.SKY, t: 0, m: 0.5, mtn: 0 };
  }
  generate(cx, cz, b, meta) {
    const x0 = cx * CS, z0 = cz * CS, s = this.seed, PL = CS * CS;
    // density on a coarse grid, interpolated (islands are big and smooth)
    const GX = 5, GY = 17, D = new Float32Array(GX * GX * GY);
    for (let gy = 0; gy < GY; gy++) for (let gz = 0; gz < GX; gz++) for (let gx = 0; gx < GX; gx++) D[gx + gz * GX + gy * GX * GX] = this.density(x0 + gx * 4, gy * 4, z0 + gz * 4);
    const den = (lx, y, lz) => {
      const fx = lx / 4, fz = lz / 4, fy = y / 4, ix = Math.min(3, Math.floor(fx)), iz = Math.min(3, Math.floor(fz)), iy = Math.min(GY - 2, Math.floor(fy));
      const tx = fx - ix, tz = fz - iz, ty = fy - iy, at = (a, c, e) => D[ix + a + (iz + e) * GX + (iy + c) * GX * GX];
      const l0 = lerp(lerp(at(0, 0, 0), at(1, 0, 0), tx), lerp(at(0, 0, 1), at(1, 0, 1), tx), tz);
      const l1 = lerp(lerp(at(0, 1, 0), at(1, 1, 0), tx), lerp(at(0, 1, 1), at(1, 1, 1), tx), tz);
      return lerp(l0, l1, ty);
    };
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      let above = false, depth = 0;
      for (let y = 58; y >= 8; y--) {
        const solid = den(lx, y, lz) > 0, i = lx + lz * CS + y * PL;
        if (!solid) { above = true; depth = 0; continue; }
        b[i] = above ? B.SKYMOSS : B.VOIDSTONE;
        // aetherite hides deep inside the islands
        if (depth >= 4 && hash3((x0 + lx) >> 1, y >> 1, (z0 + lz) >> 1, s + 31) < 0.005 && hash3(x0 + lx, y, z0 + lz, s + 32) < 0.5) b[i] = B.AETHER_ORE;
        above = false; depth++;
      }
    }
    // crystals, skybloom trees and glowcaps
    for (let lz = 0; lz < CS; lz++) for (let lx = 0; lx < CS; lx++) {
      const x = x0 + lx, z = z0 + lz;
      for (let y = 9; y < 58; y++) {
        const i = lx + lz * CS + y * PL, id = b[i];
        if (id === B.SKYMOSS && b[i + PL] === 0) {
          const r = hash3(x, y, z, s + 21);
          if (r < 0.012 && lx > 1 && lx < 14 && lz > 1 && lz < 14) this.bloomTree(lx, y, lz, b);
          else if (r < 0.03) b[i + PL] = B.GLOWCAP;
          else if (r > 0.993) { b[i + PL] = B.CRYSTAL; if (hash3(x, y, z, s + 22) < 0.5) b[i + 2 * PL] = B.CRYSTAL; }
        } else if (id === B.VOIDSTONE && y > 9 && b[i - PL] === 0 && hash3(x, y, z, s + 23) < 0.02) {
          for (let k = 1; k <= 1 + Math.floor(hash3(x, y, z, s + 24) * 3); k++) if (b[i - k * PL] === 0) b[i - k * PL] = B.CRYSTAL; // crystals hanging underneath
        }
      }
    }
  }
  // a pale tree with a round violet crown (kept inside its chunk)
  bloomTree(lx, y, lz, b) {
    const PL = CS * CS, th = 4 + Math.floor(hash3(lx, y, lz, this.seed + 25) * 3), top = y + th;
    if (top + 3 >= CH) return;
    for (let dy = -2; dy <= 2; dy++) for (let dz = -2; dz <= 2; dz++) for (let dx = -2; dx <= 2; dx++) {
      if (dx * dx + dy * dy * 1.4 + dz * dz > 5.2) continue;
      const i = lx + dx + (lz + dz) * CS + (top + dy) * PL;
      if (b[i] === 0) b[i] = B.BLOOM_LEAVES;
    }
    for (let k = 1; k <= th; k++) b[lx + lz * CS + (y + k) * PL] = B.BIRCH_LOG;
  }
  findSpawn() { const c = this.column(0, 0); return { x: 0.5, z: 0.5, h: c.h > 0 ? c.h : 40 }; }
}

Object.assign(globalThis, { LAVA_Y, DIMS, portalTarget, EmberGen, SkyGen });
}, true);
