// Deterministic value/perlin-style noise for terrain generation.
// Self-contained (no external deps). Seeded so worlds regenerate identically.

function mulberry32(a) {
  return function () {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function fade(t) {
  return t * t * t * (t * (t * 6 - 15) + 10);
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

export class Noise {
  constructor(seed) {
    this.seed = seed >>> 0;
    const rand = mulberry32(this.seed);
    // permutation table
    const p = new Uint8Array(512);
    const perm = [];
    for (let i = 0; i < 256; i++) perm[i] = i;
    for (let i = 255; i > 0; i--) {
      const j = Math.floor(rand() * (i + 1));
      const t = perm[i];
      perm[i] = perm[j];
      perm[j] = t;
    }
    for (let i = 0; i < 512; i++) p[i] = perm[i & 255];
    this.p = p;
    // gradient vectors for 2D
    this.grad = [
      [1, 1], [-1, 1], [1, -1], [-1, -1],
      [1, 0], [-1, 0], [0, 1], [0, -1],
    ];
  }

  // 2D perlin-ish noise in [-1,1]
  noise2D(x, y) {
    const p = this.p;
    const X = Math.floor(x) & 255;
    const Y = Math.floor(y) & 255;
    const xf = x - Math.floor(x);
    const yf = y - Math.floor(y);
    const u = fade(xf);
    const v = fade(yf);
    const g = this.grad;
    const aa = g[p[p[X] + Y] & 7];
    const ab = g[p[p[X] + Y + 1] & 7];
    const ba = g[p[p[X + 1] + Y] & 7];
    const bb = g[p[p[X + 1] + Y + 1] & 7];
    const dotAA = aa[0] * xf + aa[1] * yf;
    const dotBA = ba[0] * (xf - 1) + ba[1] * yf;
    const dotAB = ab[0] * xf + ab[1] * (yf - 1);
    const dotBB = bb[0] * (xf - 1) + bb[1] * (yf - 1);
    const x1 = lerp(dotAA, dotBA, u);
    const x2 = lerp(dotAB, dotBB, u);
    return lerp(x1, x2, v);
  }

  // fractal brownian motion
  fbm(x, y, octaves = 4, lacunarity = 2.0, gain = 0.5) {
    let amp = 1.0;
    let freq = 1.0;
    let sum = 0.0;
    let norm = 0.0;
    for (let i = 0; i < octaves; i++) {
      sum += amp * this.noise2D(x * freq, y * freq);
      norm += amp;
      amp *= gain;
      freq *= lacunarity;
    }
    return sum / norm;
  }
}

// Cheap deterministic hash for scatter decisions (trees, ores, mobs).
export function hash2(x, y, seed) {
  let h = (x * 374761393 + y * 668265263 + seed * 982451653) >>> 0;
  h = (h ^ (h >>> 13)) >>> 0;
  h = Math.imul(h, 1274126177) >>> 0;
  return (h ^ (h >>> 16)) >>> 0;
}

export function hashFloat(x, y, seed) {
  return hash2(x, y, seed) / 4294967296;
}
