VC.module('models', function () {
// ───────────────────────── character models: painted skins, parts, animation ─────────────────────────
// Every model is a set of parts that rotate around a pivot. Each box face gets its own patch in a
// "skin" texture, painted procedurally from the texel's position on the box (0..1 per axis).
const SKIN_PX = 32, SKIN_SIZE = 1024, SKIN_ROWS = 2048;   // the skin is 1024 wide and 2048 tall (it was square, and full)
const PLAYER_LOOK = { skin: '#d9a47c', skinDark: '#c48e66', hair: '#4e3320', shirt: '#2f7f74', shirtDark: '#25665d', belt: '#5c3c22', buckle: '#d8b04a',
  pants: '#6e5b47', pantsDark: '#584838', boots: '#33251b', scarf: '#b4432f', eyes: '#2a4a6a' };
// armor materials: base, dark, light
const ARMOR_TINT = [['#a8703f', '#6e4524', '#c99260'], ['#d4d4d8', '#86868e', '#f6f6f8'], ['#6fe0d8', '#1f948e', '#c8fffb'], ['#86d8f4', '#5a3cc4', '#e4fbff'],
  ['#6e5034', '#3a2a1a', '#b8584a'],    // 4: Thornhide (Godot only; painted after the Thornback, see LATE_ARMOR)
  ['#4f7258', '#2c3e33', '#c4e4bc']];   // 5: Mireplate (Godot only; painted after the Warden, see LATER_ARMOR)
const rgbOf = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const C = {}; for (const [k, v] of Object.entries(PLAYER_LOOK)) C[k] = rgbOf(v);
const k3 = (c, k) => [c[0] * k, c[1] * k, c[2] * k];
const mix3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const HOLE = [0, 0, 0, 0];
// smooth value noise in texel space, for patches and mottling
function vn(x, y, sc, seed) {
  const gx = x / sc, gy = y / sc, ix = Math.floor(gx), iy = Math.floor(gy), fx = gx - ix, fy = gy - iy;
  const h = (a, b) => hash3(a, b, 7, seed), sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  return lerp(lerp(h(ix, iy), h(ix + 1, iy), sx), lerp(h(ix, iy + 1), h(ix + 1, iy + 1), sx), sy);
}

// painters get: face (0 +x, 1 -x, 2 top, 3 bottom, 4 front +z, 5 back -z), the texel's position on the
// box (nx, ny, nz in 0..1), the texel coords on the face (px, py from the top left) and face size.
// They return [r, g, b] or [r, g, b, a] (a = 0 cuts a hole).
const eyeAt = (px, py, W, H, ex, ey, iris, inner) => {
  // a 3x2 eye: white with a coloured iris on the inner side
  const x = Math.round(ex * W), y = Math.round(ey * H);
  if (py >= y && py <= y + 1 && px >= x && px <= x + 2) return (inner ? px === x + 2 : px === x) ? iris : [236, 236, 230];
  return null;
};
const P = {
  // ── pig ──
  pigBody(f, nx, ny, nz, px, py, W, H) {
    const base = [236, 160, 156], n = vn(px, py, 5, 11 + f);
    let k = 0.9 + n * 0.14; if (f === 3) k *= 0.82; if (hash3(px, py, f, 12) < 0.03) k *= 0.86;
    return k3(base, k);
  },
  pigHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const e = eyeAt(px, py, W, H, 0.16, 0.3, [30, 22, 22], true) || eyeAt(px, py, W, H, 0.66, 0.3, [30, 22, 22], false);
      if (e) return e;
      if (py === Math.round(0.3 * H) - 1 && (px >= 0.16 * W && px <= 0.16 * W + 2 || px >= 0.66 * W && px <= 0.66 * W + 2)) return [204, 128, 126];
    }
    return P.pigBody(f, nx, ny, nz, px, py, W, H);
  },
  pigSnout(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && py >= H * 0.35 && py <= H * 0.65 && (Math.abs(px - W * 0.28) < 1.2 || Math.abs(px - W * 0.72) < 1.2)) return [120, 60, 62];
    return k3([222, 126, 124], 0.94 + hash3(px, py, f, 13) * 0.08);
  },
  pigLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny < 0.16 || f === 3) return k3([96, 66, 60], 0.9 + hash3(px, py, 3, 14) * 0.15);
    return P.pigBody(f, nx, ny, nz, px, py, W, H);
  },
  // ── mossling (the companion): a stout, knee-high burrower with a mossy back ──
  mossFur(f, px, py, seed) {
    const n = vn(px, py, 3, seed + f), streak = vn(px * 0.5, py * 2.2, 3, seed + 40 + f);
    let k = 0.86 + n * 0.16 + (streak - 0.5) * 0.1; if (f === 3) k *= 0.78;
    return k3([126, 101, 78], k);
  },
  mossBody(f, nx, ny, nz, px, py, W, H) {
    if (f === 3 || (f < 2 && ny < 0.3)) return k3([176, 154, 122], 0.9 + vn(px, py, 3, 50 + f) * 0.12); // pale belly
    return P.mossFur(f, px, py, 51);
  },
  mossBack(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return P.mossFur(f, px, py, 52);
    const clump = vn(px, py, 2.6, 53 + f), big = vn(px, py, 6, 54 + f), h = hash3(px, py, f, 55);
    let c = mix3([58, 92, 38], [118, 158, 66], clump * 0.7 + big * 0.3);
    if (h < 0.05) c = [146, 182, 84];                 // light tips
    else if (h > 0.97) c = [44, 70, 32];              // deep shade
    if (f !== 2 && ny < 0.28) c = mix3(c, [92, 78, 60], 0.55); // where the moss meets the fur
    return c;
  },
  mossHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const pupil = [24, 18, 14];
      const e = eyeAt(px, py, W, H, 0.12, 0.34, pupil, true) || eyeAt(px, py, W, H, 0.66, 0.34, pupil, false);
      if (e) return e[0] === 236 ? [232, 168, 46] : e;   // amber eyes with a dark pupil
      if (py === Math.round(0.34 * H) - 1 && (Math.abs(px - (0.12 * W + 1)) < 2 || Math.abs(px - (0.66 * W + 1)) < 2)) return [92, 72, 54];
    }
    return P.mossFur(f, px, py, 56);
  },
  mossSnout(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && py <= H * 0.4 && Math.abs(px + 0.5 - W / 2) < W * 0.22) return [40, 30, 28]; // nose
    return k3([196, 174, 140], 0.92 + hash3(px, py, f, 57) * 0.08);
  },
  mossEar(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && nx > 0.2 && nx < 0.8 && ny > 0.15 && ny < 0.85) return k3([200, 140, 128], 0.94 + hash3(px, py, f, 58) * 0.08);
    return P.mossFur(f, px, py, 59);
  },
  mossLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny < 0.3 || f === 3) return k3([62, 48, 38], 0.9 + hash3(px, py, 3, 60) * 0.15);
    return P.mossFur(f, px, py, 61);
  },
  mossFlower(f, nx, ny, nz, px, py, W, H) {
    if (f === 2) return (px + py) % 2 === 0 ? [240, 214, 96] : [236, 150, 176];   // yellow heart, pink petals
    return ny > 0.5 ? [236, 150, 176] : [84, 132, 56];
  },
  // ── cow ──
  cowCoat(f, px, py, seed) {
    const white = vn(px, py, 6, seed + f) > 0.64;
    return white ? k3([236, 230, 220], 0.93 + hash3(px, py, f, seed) * 0.08) : k3([78, 54, 37], 0.88 + vn(px, py, 3, seed + 9) * 0.2);
  },
  cowBody(f, nx, ny, nz, px, py, W, H) { return P.cowCoat(f, px, py, 21); },
  cowHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const e = eyeAt(px, py, W, H, 0.12, 0.35, [16, 12, 10], true) || eyeAt(px, py, W, H, 0.7, 0.35, [16, 12, 10], false);
      if (e) return e;
      if (Math.abs(px + 0.5 - W / 2) < 1 + (py / H) * 2.2) return k3([236, 230, 220], 0.95); // white blaze
    }
    return k3([78, 54, 37], 0.88 + vn(px, py, 3, 22 + f) * 0.2);
  },
  cowMuzzle(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && py >= H * 0.3 && py <= H * 0.55 && (Math.abs(px - W * 0.25) < 1 || Math.abs(px - W * 0.75) < 1)) return [60, 40, 38];
    return k3([208, 186, 168], 0.92 + hash3(px, py, f, 23) * 0.1);
  },
  cowHorn(f, nx, ny, nz, px, py, W, H) { return k3([222, 214, 196], (ny > 0.7 ? 0.8 : 1) * (0.95 + hash3(px, py, f, 24) * 0.08)); },
  cowUdder(f, nx, ny, nz, px, py, W, H) { return k3([232, 168, 168], 0.92 + hash3(px, py, f, 25) * 0.1); },
  cowLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny < 0.12 || f === 3) return k3([44, 34, 28], 0.9 + hash3(px, py, 3, 26) * 0.15);
    return P.cowCoat(f, px, py, 27);
  },
  // ── sheep ──
  wool(f, nx, ny, nz, px, py, W, H) {
    const curl = vn(px, py, 2.2, 31 + f), big = vn(px, py, 7, 32 + f);
    return k3([236, 232, 222], 0.84 + curl * 0.14 + big * 0.06 - (((px * 3 + py * 5) % 7) === 0 ? 0.05 : 0));
  },
  sheepSkin(f, nx, ny, nz, px, py, W, H) { return k3([214, 198, 172], 0.9 + vn(px, py, 3, 33) * 0.14); },
  sheepHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const e = eyeAt(px, py, W, H, 0.12, 0.38, [64, 44, 20], true) || eyeAt(px, py, W, H, 0.66, 0.38, [64, 44, 20], false);
      if (e) return e;
      if (py > H * 0.72 && Math.abs(px + 0.5 - W / 2) < 1.5) return [170, 120, 116]; // nose
    }
    return k3([196, 178, 152], 0.9 + vn(px, py, 3, 34 + f) * 0.12);
  },
  sheepLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny > 0.62) return P.wool(f, nx, ny, nz, px, py, W, H);
    if (ny < 0.12 || f === 3) return [62, 52, 46];
    return P.sheepSkin(f, nx, ny, nz, px, py, W, H);
  },
  // ── shambler (the zombie): olive skin, a torn moss-brown tunic, dark trousers ──
  zSkin(f, px, py) { return k3([124, 150, 98], 0.84 + vn(px, py, 3, 41 + f) * 0.22 - (hash3(px, py, f, 42) < 0.05 ? 0.12 : 0)); },
  zHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 2 || (ny > 0.82 && f !== 4) || (f === 5 && ny > 0.4 && vn(px, py, 2, 43) > 0.35)) return k3([52, 46, 38], 0.85 + hash3(px, py, f, 44) * 0.3); // patchy hair
    if (f === 4) {
      for (const ex of [0.12, 0.62]) {
        const x = Math.round(ex * W), y = Math.round(0.36 * H);
        if (py >= y && py <= y + 2 && px >= x && px <= x + 3) return py === y + 1 && px === x + (ex < 0.5 ? 2 : 1) ? [230, 214, 96] : [34, 40, 30];
      }
      const my = Math.round(0.72 * H);
      if (py >= my && py <= my + 1 && px > W * 0.25 && px < W * 0.75 && (py === my || (px % 2 === 0))) return [40, 30, 26];
      if (py === Math.round(0.56 * H) && Math.abs(px + 0.5 - W / 2) < 1) return k3([96, 118, 76], 1);
    }
    return P.zSkin(f, px, py);
  },
  zBody(f, nx, ny, nz, px, py, W, H) {
    if (Math.abs(ny - 0.22) < 0.05) return k3([132, 112, 74], 0.9 + hash3(px, py, f, 45) * 0.15); // rope belt
    if (vn(px, py, 3, 46 + f) > 0.74) return P.zSkin(f, px, py); // tears
    return k3([90, 74, 50], 0.82 + vn(px, py, 2, 47 + f) * 0.24);
  },
  zArm(f, nx, ny, nz, px, py, W, H) {
    // arms point forward along +z; the sleeve covers the shoulder end, torn at its edge
    const edge = 0.38 + hash3(px, py >> 1, f, 48) * 0.14;
    if (nz < edge) return k3([90, 74, 50], 0.82 + vn(px, py, 2, 49) * 0.24);
    return P.zSkin(f, px, py);
  },
  zLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny < 0.1 || f === 3) return k3([40, 34, 30], 0.9 + hash3(px, py, f, 50) * 0.2);
    if (ny < 0.22 + hash3(px, 1, f, 51) * 0.12) return P.zSkin(f, px, py); // ragged hems
    return k3([60, 58, 72], 0.84 + vn(px, py, 3, 52 + f) * 0.2);
  },
  // ── spider ──
  spBody(f, nx, ny, nz, px, py, W, H) {
    if (f === 2 && Math.abs(nx - 0.5) * 1.4 + Math.abs(nz - 0.45) < 0.22) return k3([96, 70, 46], 0.9 + hash3(px, py, 2, 53) * 0.15); // back marking
    return hash3(px, py, f, 54) < 0.14 ? k3([74, 60, 50], 1) : k3([44, 36, 31], 0.85 + vn(px, py, 2, 55) * 0.25);
  },
  spHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const eyes = [[0.3, 0.42, 1.4], [0.7, 0.42, 1.4], [0.18, 0.62, 0.8], [0.82, 0.62, 0.8], [0.4, 0.66, 0.7], [0.6, 0.66, 0.7], [0.12, 0.3, 0.6], [0.88, 0.3, 0.6]];
      for (const [ex, ey, r] of eyes) {
        const d = Math.hypot(px + 0.5 - ex * W, py + 0.5 - (1 - ey) * H);
        if (d < r) return d < r * 0.4 && r > 1 ? [255, 190, 180] : [214, 34, 34];
      }
    }
    return P.spBody(f, nx, ny, nz, px, py, W, H);
  },
  spLeg(f, nx, ny, nz, px, py, W, H) {
    const along = Math.max(nx, 1 - nx);
    return k3([38, 31, 27], (Math.floor(along * 6) % 2 ? 0.8 : 1) * (0.9 + hash3(px, py, f, 56) * 0.2));
  },
  cowEar(f, nx, ny, nz, px, py, W, H) { return f === 4 ? k3([206, 150, 140], 0.95) : k3([78, 54, 37], 0.88 + vn(px, py, 3, 28 + f) * 0.2); },
  tuft(f, nx, ny, nz, px, py, W, H) { return k3([40, 30, 24], 0.85 + hash3(px, py, f, 29) * 0.25); },
  sheepEar(f, nx, ny, nz, px, py, W, H) { return f === 4 ? k3([190, 140, 132], 0.95) : k3([196, 178, 152], 0.9 + vn(px, py, 3, 35 + f) * 0.12); },
  spFang(f, nx, ny, nz, px, py, W, H) { return ny < 0.35 ? k3([196, 176, 150], 0.9 + hash3(px, py, f, 57) * 0.1) : k3([64, 40, 34], 0.9 + hash3(px, py, f, 58) * 0.15); },
  bowWood(f, nx, ny, nz, px, py, W, H) { return k3([118, 80, 46], (Math.floor(ny * 12) % 3 === 0 ? 0.82 : 1) * (0.9 + hash3(px, py, f, 93) * 0.12)); },
  bowString(f, nx, ny, nz, px, py, W, H) { return [214, 208, 190]; },
  // ── skeleton: bleached bones, a ribcage, a cracked skull ──
  bone(f, nx, ny, nz, px, py, W, H) { return k3([226, 220, 200], 0.86 + vn(px, py, 3, 91 + f) * 0.16 - (hash3(px, py, f, 92) < 0.04 ? 0.15 : 0)); },
  skull(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      for (const ex of [0.16, 0.6]) { const x = Math.round(ex * W), y = Math.round(0.34 * H); if (px >= x && px <= x + 3 && py >= y && py <= y + 2) return [24, 20, 18]; }
      if (Math.abs(px + 0.5 - W / 2) < 1 && py === Math.round(0.6 * H)) return [40, 34, 30];
      if (py === Math.round(0.76 * H) && px > W * 0.25 && px < W * 0.75) return px % 2 ? [40, 34, 30] : [230, 224, 206];
    }
    if (f === 2 && Math.abs(px - py * 0.6 - 2) < 0.6 && py < H * 0.6) return [120, 112, 96]; // crack
    return P.bone(f, nx, ny, nz, px, py, W, H);
  },
  ribs(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 || f === 5) {
      if (Math.abs(nx - 0.5) < 0.09) return P.bone(f, nx, ny, nz, px, py, W, H); // spine and sternum
      if (ny > 0.35 && py % 3 !== 2) return P.bone(f, nx, ny, nz, px, py, W, H);
      return ny < 0.2 ? P.bone(f, nx, ny, nz, px, py, W, H) : HOLE;
    }
    return ny > 0.35 && py % 3 !== 2 ? P.bone(f, nx, ny, nz, px, py, W, H) : ny < 0.2 ? P.bone(f, nx, ny, nz, px, py, W, H) : HOLE;
  },
  // ── the Barrow Knight: blackened plate over old bones, a visor glowing violet, a crimson crest, a carved shield ──
  knPlate(f, nx, ny, nz, px, py, W, H) {
    if (py === 0 && f !== 2 && f !== 3) return k3([150, 112, 60], 0.85 + hash3(px, py, f, 601) * 0.2);   // worn bronze trim along the top
    if (px === 0 || px === W - 1 || py === H - 1) return k3([36, 36, 42], 0.9 + hash3(px, py, f, 604) * 0.15);   // dark seams
    if ((px === 2 || px === W - 3) && (py === 2 || py === H - 3)) return [176, 170, 160];     // rivets
    let k = 0.78 + vn(px, py, 4, 602 + f) * 0.22 - (hash3(px, py, f, 603) < 0.05 ? 0.12 : 0);
    if (py === 1 || px === 1) k *= 1.15;
    return k3([64, 64, 72], k);
  },
  knMail(f, nx, ny, nz, px, py, W, H) { return (px + py) % 2 ? k3([92, 92, 98], 0.85 + hash3(px, py, f, 611) * 0.2) : [34, 34, 40]; },
  knGreave(f, nx, ny, nz, px, py, W, H) { return ny < 0.12 ? k3([40, 38, 42], 0.9 + hash3(px, py, f, 612) * 0.1) : P.knPlate(f, nx, ny, nz, px, py, W, H); },
  knArm(f, nx, ny, nz, px, py, W, H) { return ny < 0.18 ? k3([46, 40, 36], 0.9 + hash3(px, py, f, 613) * 0.12) : P.knMail(f, nx, ny, nz, px, py, W, H); },
  knHelm(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const slit = py >= Math.round(H * 0.38) && py <= Math.round(H * 0.38) + 1 && px > W * 0.12 && px < W * 0.88;
      if (slit) return (px > W * 0.2 && px < W * 0.38) || (px > W * 0.62 && px < W * 0.8) ? [205, 170, 255] : [14, 12, 18];
      if (py > H * 0.55 && Math.abs(px + 0.5 - W / 2) < 0.8) return [150, 112, 60];        // the nasal ridge
      if (py > H * 0.62 && py < H * 0.92 && px % 3 === 1 && px > W * 0.2 && px < W * 0.8) return [24, 22, 26];   // breaths
    }
    return P.knPlate(f, nx, ny, nz, px, py, W, H);
  },
  knCrest(f, nx, ny, nz, px, py, W, H) { return k3([140, 28, 34], 0.75 + vn(px, py, 2, 621 + f) * 0.35); },
  knShield(f, nx, ny, nz, px, py, W, H) {
    if (f !== 1) return P.knPlate(f, nx, ny, nz, px, py, W, H);        // the face the world sees is -x
    const cx = px + 0.5 - W / 2, cy = py + 0.5 - H / 2, e = Math.min(px, py, W - 1 - px, H - 1 - py);
    if (e < 1) return [150, 112, 60];
    const r = Math.min(W, H) * 0.36, ring = Math.abs(Math.hypot(cx, cy * W / H) - r);
    if (ring < 0.8 || (Math.abs(cx) < 0.9 && Math.abs(cy) < H * 0.32)) return [196, 160, 255];
    return k3([58, 46, 72], 0.8 + vn(px, py, 3, 622) * 0.25);
  },
  knBlade(f, nx, ny, nz, px, py, W, H) {
    if (px === 0 || px === W - 1) return [226, 228, 236];                                   // the edges catch the light
    if (Math.abs(px + 0.5 - W / 2) < 1 && py % 5 === 2) return [176, 150, 236];            // faint runes down the fuller
    return k3([150, 154, 166], 0.85 + vn(px, py, 3, 631 + f) * 0.18);
  },
  knHilt(f, nx, ny, nz, px, py, W, H) { return k3([150, 112, 60], 0.8 + hash3(px, py, f, 632) * 0.25); },
  // ── bog slime: a jelly cube with a darker core and a face ──
  slime(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      for (const ex of [0.22, 0.62]) { const x = Math.round(ex * W), y = Math.round(0.3 * H); if (px >= x && px <= x + 2 && py >= y && py <= y + 2) return px === x + 1 && py === y + 1 ? [230, 255, 220] : [24, 50, 24]; }
      if (py === Math.round(0.68 * H) && px > W * 0.35 && px < W * 0.65) return [24, 50, 24];
    }
    const edge = px === 0 || py === 0 || px === W - 1 || py === H - 1;
    return k3([96, 186, 72], (edge ? 0.78 : 0.95) + vn(px, py, 3, 93 + f) * 0.1 + (hash3(px, py, f, 94) < 0.03 ? 0.2 : 0));
  },
  // ── ember imp: a small red-hide devil with a glowing belly and leathery wings ──
  impBody(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && Math.hypot(nx - 0.5, ny - 0.45) < 0.22) return mix3([255, 190, 80], [230, 90, 30], Math.hypot(nx - 0.5, ny - 0.45) / 0.22); // ember belly
    return k3([150, 40, 30], 0.82 + vn(px, py, 3, 101 + f) * 0.25);
  },
  impHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      for (const ex of [0.18, 0.6]) { const x = Math.round(ex * W), y = Math.round(0.36 * H); if (px >= x && px <= x + 2 && py >= y && py <= y + 1) return [255, 230, 120]; }
      if (py === Math.round(0.72 * H) && px > W * 0.22 && px < W * 0.78) return px % 2 ? [40, 10, 8] : [240, 230, 210]; // fanged grin
    }
    return k3([160, 44, 32], 0.84 + vn(px, py, 3, 102 + f) * 0.22);
  },
  impHorn(f, nx, ny, nz, px, py, W, H) { return k3([60, 44, 36], ny > 0.6 ? 0.7 : 1); },
  impWing(f, nx, ny, nz, px, py, W, H) { return (px + py) % 4 === 0 ? k3([90, 24, 20], 1) : k3([120, 34, 28], 0.85 + hash3(px, py, f, 103) * 0.2); },
  // ── stalker ──
  // (the first look, too close to another game's creature, is gone: HERON below is the stalker now; its patch stays empty so nothing else moves)
  stalker() { return HOLE; },
  stalkerHead() { return HOLE; },
  // ── the Cinder Tyrant: basalt plates split by glowing magma ──
  tyBody(f, nx, ny, nz, px, py, W, H) {
    const crack = Math.abs(vn(px, py, 5, 111 + f) - 0.5) < 0.05 || (f === 4 && Math.hypot(nx - 0.5, ny - 0.55) < 0.16);
    if (crack) return mix3([255, 220, 110], [255, 110, 30], vn(px, py, 2, 112));
    return k3([54, 44, 44], 0.8 + vn(px, py, 3, 113 + f) * 0.3);
  },
  tyLower(f, nx, ny, nz, px, py, W, H) { return mix3([255, 150, 40], [120, 30, 10], clamp(1 - ny + vn(px, py, 2, 114) * 0.4 - 0.2, 0, 1)); },
  tyHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      for (const ex of [0.18, 0.6]) { const x = Math.round(ex * W), y = Math.round(0.4 * H); if (px >= x && px <= x + 4 && py >= y && py <= y + 2) return py === y + 1 ? [255, 250, 200] : [255, 170, 40]; }
      if (py >= Math.round(0.68 * H) && py <= Math.round(0.68 * H) + 1 && px > W * 0.2 && px < W * 0.8) return [255, 120, 30]; // molten maw
    }
    return P.tyBody(f, nx, ny, nz, px, py, W, H);
  },
  tyCrown(f, nx, ny, nz, px, py, W, H) { return k3([214, 170, 60], 0.75 + ny * 0.4 + hash3(px, py, f, 115) * 0.1); },
  tyArm(f, nx, ny, nz, px, py, W, H) { return P.tyBody(f, nx, ny, nz, px, py, W, H); },
  // ── the Void Wyrm: violet scales, a pale belly, fins like stained glass ──
  wySeg(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return k3([180, 160, 210], 0.85 + hash3(px, py, f, 121) * 0.1);
    const row = Math.floor(py / 3), sx = (px + (row % 2) * 2) % 4;
    return k3([78, 44, 140], (sx === 0 || py % 3 === 0 ? 0.7 : 1) * (0.88 + vn(px, py, 4, 122 + f) * 0.2));
  },
  wyHead(f, nx, ny, nz, px, py, W, H) {
    if ((f === 0 || f === 1) && ny > 0.5 && ny < 0.75 && nz > 0.62 && nz < 0.85) return [140, 255, 250]; // eyes
    if (f === 4 && ny < 0.25 && px % 3 === 1) return [236, 230, 250]; // teeth
    return P.wySeg(f, nx, ny, nz, px, py, W, H);
  },
  wyJaw(f, nx, ny, nz, px, py, W, H) { return f === 2 ? [60, 14, 60] : f === 2 || (f === 4 && ny > 0.7 && px % 3 === 1) ? [236, 230, 250] : P.wySeg(f, nx, ny, nz, px, py, W, H); },
  wyFin(f, nx, ny, nz, px, py, W, H) { return (px + py) % 5 === 0 ? k3([210, 170, 255], 1) : k3([150, 100, 230], 0.8 + vn(px, py, 3, 123) * 0.3); },
  // ── skateboard: sandy grip tape on top, a flame graphic underneath, plywood edges ──
  deck(f, nx, ny, nz, px, py, W, H) {
    if (f === 2) return k3([52, 52, 56], 0.8 + hash3(px, py, 2, 131) * 0.35);
    if (f === 3) { const fl = Math.sin(nz * 18 + Math.sin(nx * 9) * 2) > 0.4 - nz * 0.6; return fl ? mix3([255, 200, 60], [230, 80, 30], nz) : [40, 140, 150]; }
    return [[214, 168, 112], [170, 120, 70], [226, 186, 130]][py % 3];
  },
  truck(f, nx, ny, nz, px, py, W, H) { return k3([186, 186, 194], 0.85 + hash3(px, py, f, 132) * 0.2); },
  wheel(f, nx, ny, nz, px, py, W, H) { return k3([240, 228, 196], (f === 0 || f === 1) && Math.hypot(nz - 0.5, ny - 0.5) < 0.2 ? 0.7 : 0.95); },
  // ── the player ──
  pHead(f, nx, ny, nz, px, py, W, H) {
    let c = k3(C.skin, 0.97 + vn(px, py, 4, 61) * 0.06);
    if (f === 4) {
      const e = eyeAt(px, py, W, H, 0.2, 0.44, C.eyes, true) || eyeAt(px, py, W, H, 0.62, 0.44, C.eyes, false);
      if (e) return e;
      const by = Math.round(0.38 * H);
      if (py === by && ((px >= W * 0.18 && px <= W * 0.36) || (px >= W * 0.62 && px <= W * 0.8))) return k3(C.hair, 1.1); // brows
      if (py === Math.round(0.62 * H) && Math.abs(px + 0.5 - W / 2) < 1) return C.skinDark; // nose
      if (py === Math.round(0.76 * H) && px >= W * 0.38 && px <= W * 0.6) return [150, 88, 76]; // mouth
      if (py > H * 0.86) c = k3(c, 0.93); // chin shade
    }
    if ((f === 0 || f === 1) && ny > 0.36 && ny < 0.58 && Math.abs(nz - 0.48) < 0.1) return C.skinDark; // ears
    if (f === 3) c = k3(c, 0.85);
    return c;
  },
  pHair(f, nx, ny, nz, px, py, W, H) {
    const strand = k3(C.hair, 0.82 + ((px * 2 + (py >> 1)) % 5) * 0.06 + hash3(px, py, f, 62) * 0.08);
    if (f === 2 || f === 5) return strand;
    if (f === 3) return HOLE;
    if (f === 4) return ny > 0.66 || (ny > 0.42 && nx < 0.3 - (0.66 - ny) * 0.4) ? strand : HOLE; // fringe swept to one side
    return ny > 0.3 && !(ny < 0.62 && Math.abs(nz - 0.5) < 0.16) ? strand : HOLE; // sides, open around the ears
  },
  pBody(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return k3(C.pants, 0.9);
    if (ny < 0.2 && ny > 0.1) { // leather belt with a buckle in front
      if (f === 4 && Math.abs(nx - 0.5) < 0.1) return Math.abs(nx - 0.5) < 0.05 && Math.abs(ny - 0.15) < 0.02 ? k3(C.buckle, 0.7) : C.buckle;
      return k3(C.belt, 0.9 + hash3(px, py, f, 63) * 0.15);
    }
    if (ny <= 0.1) return k3(C.shirtDark, 0.95); // hem
    let c = k3(C.shirt, 0.92 + vn(px, py, 3, 64 + f) * 0.1);
    if ((f === 4 || f === 5) && (nx < 0.06 || nx > 0.94)) c = C.shirtDark; // side seams
    if (f === 4 && Math.abs(nx - 0.5) < 0.03 && ny < 0.8 && ny > 0.3) c = C.shirtDark; // lacing
    if (f === 2) c = C.shirtDark;
    return c;
  },
  pScarf(f, nx, ny, nz, px, py, W, H) {
    if (f === 3 || f === 2) return HOLE;
    return k3(C.scarf, (py % 3 === 0 ? 0.82 : 1) * (0.94 + hash3(px, py, f, 65) * 0.1));
  },
  pArm(f, nx, ny, nz, px, py, W, H) {
    if (f === 2) return C.shirtDark;
    if (ny > 0.56) return k3(C.shirt, 0.92 + vn(px, py, 3, 66 + f) * 0.1);
    if (ny > 0.5) return C.shirtDark; // cuff
    return k3(C.skin, (ny < 0.14 ? 0.9 : 0.97) + hash3(px, py, f, 67) * 0.05);
  },
  pLeg(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return k3(C.boots, 0.6);
    if (ny < 0.3) return k3(C.boots, ny > 0.24 ? 1.35 : 0.9 + hash3(px, py, f, 68) * 0.15); // boots with a turned-down top
    let c = k3(C.pants, 0.9 + vn(px, py, 3, 69 + f) * 0.12);
    if ((f === 0 || f === 1) && Math.abs(nz - 0.5) < 0.06) c = C.pantsDark; // outer seam
    return c;
  },
};
// armor: plates with darker edges, rivets and highlights; leather gets stitching instead
function armorPainter(mat, piece) {
  const [base, dark, light] = ARMOR_TINT[mat].map(rgbOf);
  return (f, nx, ny, nz, px, py, W, H) => {
    if (piece === 'helmet') {
      if (f === 3) return HOLE;
      if (f === 4 && ny < 0.74 && nx > 0.14 && nx < 0.86) return HOLE; // open face
    } else if (piece === 'chest' || piece === 'legs') {
      if (f === 3 || (f === 2 && piece === 'legs')) return HOLE;
    } else if (piece === 'arm') {
      if (ny < 0.5 || f === 3) return HOLE;
    } else if (piece === 'boots') {
      if (ny > 0.34 || f === 2) return HOLE;
    }
    const edge = px === 0 || py === 0 || px === W - 1 || py === H - 1;
    let c = base, k = 0.92 + vn(px, py, 4, 71 + f) * 0.12;
    if (mat === 4) {
      // Thornhide: grooved bark with moss in the hollows and red-brown thorns studded along the edges
      if (edge) return k3(dark, 0.9 + hash3(px, py, f, 751) * 0.15);
      if ((py === 1 || px === 1 || px === W - 2) && (px * 3 + py * 5) % 7 === 0) return k3(light, 0.95 + hash3(px, py, f, 752) * 0.1);
      if (vn(px, py, 4, 753 + f) > 0.64) return k3([86, 118, 58], 0.85 + hash3(px, py, f, 754) * 0.2);
      return k3(base, (px % 3 === 0 ? 0.74 : 0.92) + hash3(px, py, f, 755) * 0.12);
    }
    if (mat === 5) {
      // Mireplate: overlapping silt-green plates with barnacles, a pale green trim round each piece
      if (edge) return k3(light, 0.9 + hash3(px, py, f, 861) * 0.1);
      const b = hash3(Math.floor(px / 2), Math.floor(py / 2), f, 862);
      if (b < 0.06) return k3([210, 202, 174], 0.9 + hash3(px, py, f, 863) * 0.1);   // barnacles
      if (py % 4 === 0) return k3(dark, 0.95);                                       // the plates' lower edges
      return k3(base, (py % 4 === 1 ? 1.12 : 0.92) + vn(px, py, 4, 864 + f) * 0.1);
    }
    if (mat === 0) { if ((px === 2 || py === 2 || px === W - 3 || py === H - 3) && (px + py) % 2 === 0) c = light; else if (edge) c = dark; }
    else {
      if (edge) c = dark;
      else if ((px === 2 || px === W - 3) && (py === 2 || py === H - 3)) c = light; // rivets
      else if (mat === 2 && (px + py) % 6 === 0) c = light; // facets
      else if (py === 1 || px === 1) k *= 1.12;
    }
    return k3(c, k);
  };
}

// ── model definitions: part = { tag, pivot, boxes: [[x0, y0, z0, x1, y1, z1, painter, flag]] } ──
const leg4 = (x, z, h, w, paint) => ({ tag: (x < 0) === (z > 0) ? 'A' : 'B', pivot: [x, h, z], boxes: [[-w, -h, -w, w, 0, w, paint]] });
const MODELS = {
  pig: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.31, 0.375, -0.5, 0.31, 0.875, 0.5, 'pigBody']] },
    { pivot: [0, 0.76, -0.5], tag: 'tail', boxes: [[-0.035, -0.035, -0.08, 0.035, 0.035, 0, 'pigSnout'], [-0.035, 0.0, -0.13, 0.035, 0.11, -0.06, 'pigSnout'], [-0.035, 0.07, -0.08, 0.035, 0.13, -0.02, 'pigSnout']] },
    { pivot: [0, 0.72, 0.42], tag: 'head', boxes: [[-0.25, -0.22, 0, 0.25, 0.26, 0.44, 'pigHead'], [-0.13, -0.12, 0.44, 0.13, 0.06, 0.52, 'pigSnout'],
      [-0.25, 0.2, 0.16, -0.13, 0.32, 0.24, 'pigSnout'], [0.13, 0.2, 0.16, 0.25, 0.32, 0.24, 'pigSnout']] },
    leg4(-0.19, 0.31, 0.375, 0.11, 'pigLeg'), leg4(0.19, -0.31, 0.375, 0.11, 'pigLeg'), leg4(0.19, 0.31, 0.375, 0.11, 'pigLeg'), leg4(-0.19, -0.31, 0.375, 0.11, 'pigLeg'),
  ],
  cow: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.36, 0.7, -0.6, 0.36, 1.2, 0.55, 'cowBody'], [-0.12, 0.62, -0.25, 0.12, 0.7, -0.05, 'cowUdder']] },
    { pivot: [0, 1.1, 0.5], tag: 'head', boxes: [[-0.24, -0.22, 0, 0.24, 0.24, 0.36, 'cowHead'], [-0.18, -0.24, 0.36, 0.18, -0.02, 0.44, 'cowMuzzle'],
      [-0.34, 0.14, 0.12, -0.24, 0.22, 0.2, 'cowHorn'], [0.24, 0.14, 0.12, 0.34, 0.22, 0.2, 'cowHorn'], [-0.36, 0.14, 0.12, -0.34, 0.3, 0.2, 'cowHorn'], [0.34, 0.14, 0.12, 0.36, 0.3, 0.2, 'cowHorn'],
      [-0.38, -0.02, 0.1, -0.24, 0.08, 0.2, 'cowEar'], [0.24, -0.02, 0.1, 0.38, 0.08, 0.2, 'cowEar']] },
    { pivot: [0, 1.16, -0.6], tag: 'tail', boxes: [[-0.035, -0.5, -0.06, 0.035, 0, 0.01, 'cowBody'], [-0.06, -0.68, -0.085, 0.06, -0.5, 0.035, 'tuft']] },
    leg4(-0.22, 0.4, 0.7, 0.13, 'cowLeg'), leg4(0.22, -0.45, 0.7, 0.13, 'cowLeg'), leg4(0.22, 0.4, 0.7, 0.13, 'cowLeg'), leg4(-0.22, -0.45, 0.7, 0.13, 'cowLeg'),
  ],
  sheep: [
    { pivot: [0, 0, 0], tag: 'body', wool: true, boxes: [[-0.4, 0.55, -0.55, 0.4, 1.15, 0.55, 'wool']] },
    { pivot: [0, 0, 0], tag: 'body', skin: true, boxes: [[-0.3, 0.62, -0.48, 0.3, 1.02, 0.48, 'sheepSkin']] },
    { pivot: [0, 1.0, 0.5], tag: 'head', boxes: [[-0.19, -0.2, 0, 0.19, 0.2, 0.34, 'sheepHead'], [-0.31, -0.02, 0.12, -0.19, 0.05, 0.22, 'sheepEar'], [0.19, -0.02, 0.12, 0.31, 0.05, 0.22, 'sheepEar']] },
    { pivot: [0, 1.02, -0.55], tag: 'tail', wool: true, boxes: [[-0.08, -0.24, -0.1, 0.08, 0.02, 0.02, 'wool']] },
    { pivot: [0, 1.0, 0.5], tag: 'head', wool: true, boxes: [[-0.21, 0.06, 0.02, 0.21, 0.24, 0.24, 'wool']] },
    leg4(-0.2, 0.35, 0.6, 0.11, 'sheepLeg'), leg4(0.2, -0.38, 0.6, 0.11, 'sheepLeg'), leg4(0.2, 0.35, 0.6, 0.11, 'sheepLeg'), leg4(-0.2, -0.38, 0.6, 0.11, 'sheepLeg'),
  ],
  mossling: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.27, 0.2, -0.36, 0.27, 0.5, 0.32, 'mossBody'], [-0.3, 0.46, -0.38, 0.3, 0.62, 0.3, 'mossBack'],
      [0.07, 0.62, -0.17, 0.14, 0.68, -0.1, 'mossFlower'], [-0.17, 0.62, 0.05, -0.1, 0.67, 0.12, 'mossFlower']] },
    { pivot: [0, 0.42, 0.3], tag: 'head', boxes: [[-0.19, -0.13, 0, 0.19, 0.19, 0.28, 'mossHead'], [-0.09, -0.11, 0.28, 0.09, 0.03, 0.38, 'mossSnout'],
      [-0.27, 0.1, 0.06, -0.15, 0.3, 0.12, 'mossEar'], [0.15, 0.1, 0.06, 0.27, 0.3, 0.12, 'mossEar'], [-0.12, 0.19, 0.03, 0.12, 0.24, 0.2, 'mossBack']] },
    { pivot: [0, 0.4, -0.36], tag: 'tail', boxes: [[-0.06, -0.05, -0.14, 0.06, 0.07, 0, 'mossBody']] },
    leg4(-0.17, 0.22, 0.2, 0.075, 'mossLeg'), leg4(0.17, -0.25, 0.2, 0.075, 'mossLeg'), leg4(0.17, 0.22, 0.2, 0.075, 'mossLeg'), leg4(-0.17, -0.25, 0.2, 0.075, 'mossLeg'),
  ],
  zombie: [
    { pivot: [-0.125, 0.75, 0], tag: 'A', boxes: [[-0.125, -0.75, -0.125, 0.125, 0, 0.125, 'zLeg']] },
    { pivot: [0.125, 0.75, 0], tag: 'B', boxes: [[-0.125, -0.75, -0.125, 0.125, 0, 0.125, 'zLeg']] },
    { pivot: [0, 0.75, 0], tag: 'torso', boxes: [[-0.25, 0, -0.125, 0.25, 0.75, 0.125, 'zBody']] },
    { pivot: [0, 1.5, 0], tag: 'head', boxes: [[-0.25, 0, -0.25, 0.25, 0.5, 0.25, 'zHead']] },
    { pivot: [-0.375, 1.375, 0], tag: 'armL', boxes: [[-0.125, -0.125, -0.06, 0.125, 0.125, 0.7, 'zArm']] },
    { pivot: [0.375, 1.375, 0], tag: 'armR', boxes: [[-0.125, -0.125, -0.06, 0.125, 0.125, 0.7, 'zArm']] },
  ],
  spider: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.38, 0.3, -0.75, 0.38, 0.85, 0.05, 'spBody'], [-0.24, 0.35, 0.05, 0.24, 0.7, 0.3, 'spBody']] },
    { pivot: [0, 0.55, 0.3], tag: 'head', boxes: [[-0.25, -0.2, 0, 0.25, 0.22, 0.38, 'spHead'], [-0.13, -0.3, 0.32, -0.05, -0.1, 0.42, 'spFang'], [0.05, -0.3, 0.32, 0.13, -0.1, 0.42, 'spFang']] },
    ...[0, 1, 2, 3].flatMap((i) => [-1, 1].map((side) => ({ pivot: [side * 0.2, 0.55, 0.15 - i * 0.18], tag: 'L' + (i * 2 + (side > 0 ? 1 : 0)), side,
      boxes: [[side > 0 ? 0 : -0.95, -0.05, -0.05, side > 0 ? 0.95 : 0, 0.05, 0.05, 'spLeg']] }))),
  ],
  skeleton: [
    { pivot: [-0.1, 0.78, 0], tag: 'A', boxes: [[-0.06, -0.78, -0.06, 0.06, 0, 0.06, 'bone']] },
    { pivot: [0.1, 0.78, 0], tag: 'B', boxes: [[-0.06, -0.78, -0.06, 0.06, 0, 0.06, 'bone']] },
    { pivot: [0, 0.78, 0], tag: 'torso', boxes: [[-0.22, 0.12, -0.12, 0.22, 0.72, 0.12, 'ribs'], [-0.18, 0, -0.08, 0.18, 0.12, 0.08, 'bone']] },
    { pivot: [0, 1.5, 0], tag: 'head', boxes: [[-0.22, 0, -0.22, 0.22, 0.44, 0.22, 'skull']] },
    { pivot: [-0.3, 1.44, 0], tag: 'armL', boxes: [[-0.06, -0.06, -0.06, 0.06, 0.06, 0.7, 'bone'],
      [-0.03, -0.09, 0.62, 0.03, 0.09, 0.69, 'bowWood'], [-0.025, 0.09, 0.6, 0.025, 0.38, 0.65, 'bowWood'], [-0.025, -0.38, 0.6, 0.025, -0.09, 0.65, 'bowWood'],
      [-0.025, 0.36, 0.52, 0.025, 0.42, 0.6, 'bowWood'], [-0.025, -0.42, 0.52, 0.025, -0.36, 0.6, 'bowWood'], [-0.008, -0.37, 0.53, 0.008, 0.37, 0.545, 'bowString']] },
    { pivot: [0.3, 1.44, 0], tag: 'armR', boxes: [[-0.06, -0.06, -0.06, 0.06, 0.06, 0.7, 'bone']] },
  ],
  // the Barrow Knight, 2.4 tall: shield on the left arm (its face to the -x side, swung forward to guard), the long
  // blade in the right hand pointing forward (raised overhead for the cleave)
  knight: [
    { pivot: [-0.14, 0.95, 0], tag: 'A', boxes: [[-0.1, -0.95, -0.11, 0.1, 0, 0.11, 'knGreave']] },
    { pivot: [0.14, 0.95, 0], tag: 'B', boxes: [[-0.1, -0.95, -0.11, 0.1, 0, 0.11, 'knGreave']] },
    { pivot: [0, 0.95, 0], tag: 'torso', boxes: [[-0.31, 0.12, -0.18, 0.31, 0.86, 0.18, 'knPlate'], [-0.28, -0.08, -0.16, 0.28, 0.14, 0.16, 'knMail']] },
    { pivot: [0, 1.81, 0], tag: 'head', boxes: [[-0.23, 0, -0.23, 0.23, 0.46, 0.23, 'knHelm'], [-0.035, 0.46, -0.22, 0.035, 0.62, 0.2, 'knCrest']] },
    { pivot: [-0.42, 1.7, 0], tag: 'armL', boxes: [[-0.09, -0.8, -0.09, 0.09, 0.04, 0.09, 'knArm'], [-0.15, -0.14, -0.15, 0.15, 0.12, 0.15, 'knPlate'],
      [-0.2, -0.95, -0.3, -0.12, -0.05, 0.3, 'knShield']] },
    { pivot: [0.42, 1.7, 0], tag: 'armR', boxes: [[-0.09, -0.8, -0.09, 0.09, 0.04, 0.09, 'knArm'], [-0.15, -0.14, -0.15, 0.15, 0.12, 0.15, 'knPlate'],
      [-0.035, -0.82, -0.12, 0.035, -0.7, 0.06, 'knHilt'], [-0.14, -0.84, 0.06, 0.14, -0.68, 0.11, 'knHilt'], [-0.04, -0.83, 0.11, 0.04, -0.69, 1.45, 'knBlade']] },
  ],
  imp: [
    { pivot: [-0.08, 0.3, 0], tag: 'A', boxes: [[-0.05, -0.3, -0.05, 0.05, 0, 0.05, 'impHorn']] },
    { pivot: [0.08, 0.3, 0], tag: 'B', boxes: [[-0.05, -0.3, -0.05, 0.05, 0, 0.05, 'impHorn']] },
    { pivot: [0, 0.3, 0], tag: 'body', boxes: [[-0.17, 0, -0.11, 0.17, 0.36, 0.11, 'impBody']] },
    { pivot: [0, 0.38, -0.11], tag: 'tail', boxes: [[-0.025, -0.025, -0.3, 0.025, 0.025, 0, 'impBody'], [-0.06, -0.04, -0.38, 0.06, 0.04, -0.3, 'impHorn']] },
    { pivot: [0, 0.66, 0], tag: 'head', boxes: [[-0.16, 0, -0.16, 0.16, 0.3, 0.16, 'impHead'], [-0.15, 0.28, -0.02, -0.09, 0.42, 0.04, 'impHorn'], [0.09, 0.28, -0.02, 0.15, 0.42, 0.04, 'impHorn']] },
    { pivot: [-0.22, 0.6, 0], tag: 'armL', boxes: [[-0.05, -0.28, -0.05, 0.05, 0.03, 0.05, 'impBody']] },
    { pivot: [0.22, 0.6, 0], tag: 'armR', boxes: [[-0.05, -0.28, -0.05, 0.05, 0.03, 0.05, 'impBody']] },
    { pivot: [0.06, 0.56, -0.11], tag: 'wingL', boxes: [[0, -0.18, -0.01, 0.46, 0.2, 0.01, 'impWing']] },
    { pivot: [-0.06, 0.56, -0.11], tag: 'wingR', boxes: [[-0.46, -0.18, -0.01, 0, 0.2, 0.01, 'impWing']] },
  ],
  stalker: [
    { pivot: [-0.1, 1.3, 0], tag: 'A', boxes: [[-0.06, -1.3, -0.06, 0.06, 0, 0.06, 'stalker']] },
    { pivot: [0.1, 1.3, 0], tag: 'B', boxes: [[-0.06, -1.3, -0.06, 0.06, 0, 0.06, 'stalker']] },
    { pivot: [0, 1.3, 0], tag: 'torso', boxes: [[-0.2, 0, -0.11, 0.2, 0.74, 0.11, 'stalker']] },
    { pivot: [0, 2.04, 0], tag: 'head', boxes: [[-0.2, 0, -0.2, 0.2, 0.4, 0.2, 'stalkerHead']] },
    { pivot: [0.27, 1.98, 0], tag: 'armL', boxes: [[-0.055, -1.2, -0.055, 0.055, 0.04, 0.055, 'stalker']] },
    { pivot: [-0.27, 1.98, 0], tag: 'armR', boxes: [[-0.055, -1.2, -0.055, 0.055, 0.04, 0.055, 'stalker']] },
  ],
  tyrant: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.7, 1.25, -0.46, 0.7, 2.65, 0.46, 'tyBody'], [-0.5, 0.6, -0.34, 0.5, 1.25, 0.34, 'tyLower'], [-0.28, 0.1, -0.2, 0.28, 0.6, 0.2, 'tyLower']] },
    { pivot: [0, 2.65, 0], tag: 'head', boxes: [[-0.42, 0, -0.42, 0.42, 0.8, 0.42, 'tyHead'],
      [-0.42, 0.8, -0.06, -0.3, 1.18, 0.06, 'tyCrown'], [0.3, 0.8, -0.06, 0.42, 1.18, 0.06, 'tyCrown'], [-0.18, 0.8, -0.06, -0.06, 1.05, 0.06, 'tyCrown'], [0.06, 0.8, -0.06, 0.18, 1.05, 0.06, 'tyCrown']] },
    { pivot: [0.98, 2.45, 0], tag: 'armL', boxes: [[-0.27, -1.3, -0.27, 0.27, 0.2, 0.27, 'tyArm'], [-0.34, -1.8, -0.34, 0.34, -1.25, 0.34, 'tyArm']] },
    { pivot: [-0.98, 2.45, 0], tag: 'armR', boxes: [[-0.27, -1.3, -0.27, 0.27, 0.2, 0.27, 'tyArm'], [-0.34, -1.8, -0.34, 0.34, -1.25, 0.34, 'tyArm']] },
  ],
  wyrm_head: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.7, -0.35, -0.3, 0.7, 0.55, 1.5, 'wyHead'], [-0.08, 0.55, -0.2, 0.08, 0.95, 0.9, 'wyFin'], [-0.55, 0.45, -0.1, -0.4, 0.85, 0.3, 'wyFin'], [0.4, 0.45, -0.1, 0.55, 0.85, 0.3, 'wyFin']] },
    { pivot: [0, -0.3, 0.1], tag: 'jaw', boxes: [[-0.6, -0.3, 0, 0.6, 0, 1.35, 'wyJaw']] },
  ],
  wyrm_seg: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.65, -0.6, -0.65, 0.65, 0.6, 0.65, 'wySeg'], [-0.07, 0.6, -0.45, 0.07, 1.15, 0.4, 'wyFin'], [-1.15, -0.05, -0.3, -0.65, 0.05, 0.3, 'wyFin'], [0.65, -0.05, -0.3, 1.15, 0.05, 0.3, 'wyFin']] },
  ],
  wyrm_tail: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.4, -0.38, -0.4, 0.4, 0.38, 0.4, 'wySeg'], [-0.06, -0.7, -1.3, 0.06, 0.7, -0.4, 'wyFin']] },
  ],
  skateboard: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.16, 0.1, -0.42, 0.16, 0.14, 0.42, 'deck'], [-0.15, 0.12, 0.42, 0.15, 0.16, 0.52, 'deck'], [-0.15, 0.12, -0.52, 0.15, 0.16, -0.42, 'deck'],
      [-0.12, 0.065, 0.25, 0.12, 0.1, 0.31, 'truck'], [-0.12, 0.065, -0.31, 0.12, 0.1, -0.25, 'truck'],
      ...[[0.13, 0.28], [-0.13, 0.28], [0.13, -0.28], [-0.13, -0.28]].map(([x, z]) => [x - 0.03, 0, z - 0.035, x + 0.03, 0.07, z + 0.035, 'wheel'])] },
  ],
  slime: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.45, 0, -0.45, 0.45, 0.9, 0.45, 'slime']] },
  ],
  // 1.8 tall, facing +z; arms hang from the shoulders
  player: [
    { pivot: [0.11, 0.7, 0], tag: 'legL', boxes: [[-0.105, -0.7, -0.105, 0.105, 0, 0.105, 'pLeg']] },
    { pivot: [-0.11, 0.7, 0], tag: 'legR', boxes: [[-0.105, -0.7, -0.105, 0.105, 0, 0.105, 'pLeg']] },
    { pivot: [0, 0.7, 0], tag: 'torso', boxes: [[-0.22, 0, -0.11, 0.22, 0.66, 0.11, 'pBody'], [-0.235, 0.53, -0.125, 0.235, 0.67, 0.125, 'pScarf'], [0.05, 0.3, -0.155, 0.15, 0.7, -0.125, 'pScarf']] },
    { pivot: [0, 1.36, 0], tag: 'head', boxes: [[-0.22, 0, -0.22, 0.22, 0.44, 0.22, 'pHead'], [-0.235, 0.12, -0.235, 0.235, 0.46, 0.235, 'pHair']] },
    { pivot: [0.32, 1.3, 0], tag: 'armL', boxes: [[-0.1, -0.62, -0.1, 0.1, 0.04, 0.1, 'pArm']] },
    { pivot: [-0.32, 1.3, 0], tag: 'armR', boxes: [[-0.1, -0.62, -0.1, 0.1, 0.04, 0.1, 'pArm']] },
  ],
};
// villagers: a robe in their trade's colours, a hat or hood for some
const VILLAGER_LOOK = {
  farmer: { robe: '#7c7a3c', trim: '#5a5828', apron: null, hat: '#d8be6a', hair: '#6a4a2a', skin: '#c8956c' },
  smith: { robe: '#4c4c56', trim: '#34343c', apron: '#6e4a2c', hat: null, hair: '#2e2620', skin: '#b98260', beard: true },
  builder: { robe: '#7a5a3c', trim: '#5a4028', apron: null, hat: '#d0782c', hair: '#8a6a40', skin: '#d6a47e' },
  shepherd: { robe: '#ddd6c4', trim: '#b8b09a', apron: null, hat: '#7a5634', hair: '#c8b088', skin: '#e0b08a' },
  butcher: { robe: '#e4ded2', trim: '#c4bcae', apron: '#a8443a', hat: '#f0eee8', hair: '#4a3020', skin: '#cf9a74' },
};
function villagerPainters(prof) {
  const L = {}; for (const [k, v] of Object.entries(VILLAGER_LOOK[prof])) L[k] = typeof v === 'string' ? rgbOf(v) : v;
  return {
    head(f, nx, ny, nz, px, py, W, H) {
      let c = k3(L.skin, 0.96 + vn(px, py, 4, 81) * 0.08);
      if (f === 2 || f === 5 || ((f === 0 || f === 1) && ny > 0.7)) return k3(L.hair, 0.85 + hash3(px, py, f, 82) * 0.25);
      if (f === 4) {
        if (ny > 0.82) return k3(L.hair, 0.9);
        const e = eyeAt(px, py, W, H, 0.2, 0.42, [60, 80, 50], true) || eyeAt(px, py, W, H, 0.62, 0.42, [60, 80, 50], false);
        if (e) return e;
        if (py === Math.round(0.36 * H) && ((px >= W * 0.18 && px <= W * 0.36) || (px >= W * 0.62 && px <= W * 0.8))) return k3(L.hair, 0.8);
        if (Math.abs(px + 0.5 - W / 2) < 1.2 && ny > 0.36 && ny < 0.56) return k3(L.skin, 0.86); // nose
        if (L.beard && ny < 0.34) return k3(L.hair, 0.9 + hash3(px, py, 4, 83) * 0.2);
        if (py === Math.round(0.76 * H) && px >= W * 0.38 && px <= W * 0.6) return [130, 80, 70];
      }
      return c;
    },
    robe(f, nx, ny, nz, px, py, W, H) {
      if (f === 3) return k3(L.trim, 0.8);
      if (Math.abs(ny - 0.5) < 0.035) return k3([88, 60, 36], 0.9 + hash3(px, py, f, 84) * 0.15); // belt
      if (L.apron && f === 4 && ny < 0.82 && nx > 0.18 && nx < 0.82) return k3(L.apron, 0.9 + vn(px, py, 3, 85) * 0.12 - (prof === 'butcher' && hash3(px, py, 4, 86) < 0.06 ? 0.2 : 0));
      if (ny < 0.06 || (f === 4 && Math.abs(nx - 0.5) < 0.04 && ny > 0.5)) return L.trim;
      return k3(L.robe, 0.9 + vn(px, py, 3, 87 + f) * 0.12);
    },
    arm(f, nx, ny, nz, px, py, W, H) {
      if (ny < 0.22 || f === 3) return k3(L.skin, 0.95);
      if (ny < 0.28) return L.trim;
      return k3(L.robe, 0.9 + vn(px, py, 3, 88 + f) * 0.12);
    },
    leg(f, nx, ny, nz, px, py, W, H) { return ny < 0.25 || f === 3 ? k3([58, 42, 30], 0.9) : k3(L.trim, 0.7 + hash3(px, py, f, 89) * 0.1); },
    hat(f, nx, ny, nz, px, py, W, H) {
      if (!L.hat) return HOLE;
      const weave = prof === 'farmer' ? ((px + py) % 3 === 0 ? 0.85 : 1.02) : 1;
      return k3(L.hat, weave * (0.92 + hash3(px, py, f, 90) * 0.1) * (f === 3 ? 0.8 : 1));
    },
  };
}
for (const prof of Object.keys(VILLAGER_LOOK)) {
  const V = villagerPainters(prof);
  for (const [k, fn] of Object.entries(V)) P['v_' + prof + '_' + k] = fn;
  const n = (k) => 'v_' + prof + '_' + k;
  const head = [[-0.21, 0, -0.21, 0.21, 0.42, 0.21, n('head')]];
  if (prof === 'farmer') head.push([-0.36, 0.34, -0.36, 0.36, 0.4, 0.36, n('hat')], [-0.22, 0.4, -0.22, 0.22, 0.54, 0.22, n('hat')]);
  else if (prof === 'builder' || prof === 'butcher') head.push([-0.225, 0.3, -0.225, 0.225, 0.46, 0.225, n('hat')]);
  else if (prof === 'shepherd') head.push([-0.23, 0.12, -0.23, 0.23, 0.45, -0.1, n('hat')], [-0.23, 0.3, -0.1, 0.23, 0.45, 0.2, n('hat')]);
  MODELS['villager_' + prof] = [
    { pivot: [0.1, 0.45, 0], tag: 'legL', boxes: [[-0.09, -0.45, -0.09, 0.09, 0, 0.09, n('leg')]] },
    { pivot: [-0.1, 0.45, 0], tag: 'legR', boxes: [[-0.09, -0.45, -0.09, 0.09, 0, 0.09, n('leg')]] },
    { pivot: [0, 0.4, 0], tag: 'torso', boxes: [[-0.24, 0, -0.15, 0.24, 0.92, 0.15, n('robe')]] },
    { pivot: [0, 1.32, 0], tag: 'head', boxes: head },
    { pivot: [0.32, 1.24, 0], tag: 'armL', boxes: [[-0.08, -0.62, -0.08, 0.08, 0.04, 0.08, n('arm')]] },
    { pivot: [-0.32, 1.24, 0], tag: 'armR', boxes: [[-0.08, -0.62, -0.08, 0.08, 0.04, 0.08, n('arm')]] },
  ];
}
// armor pieces fit over the player's parts (slot 0 helmet, 1 chestplate, 2 leggings, 3 boots)
const ARMOR_PARTS = [
  [['head', [-0.25, -0.02, -0.25, 0.25, 0.48, 0.25, 'helmet']]],
  [['torso', [-0.25, 0.08, -0.14, 0.25, 0.69, 0.14, 'chest']], ['armL', [-0.125, -0.32, -0.125, 0.125, 0.07, 0.125, 'arm']], ['armR', [-0.125, -0.32, -0.125, 0.125, 0.07, 0.125, 'arm']]],
  [['torso', [-0.235, -0.02, -0.13, 0.235, 0.14, 0.13, 'legs']], ['legL', [-0.125, -0.5, -0.125, 0.125, 0.02, 0.125, 'legs']], ['legR', [-0.125, -0.5, -0.125, 0.125, 0.02, 0.125, 'legs']]],
  [['legL', [-0.125, -0.72, -0.125, 0.125, -0.42, 0.125, 'boots']], ['legR', [-0.125, -0.72, -0.125, 0.125, -0.42, 0.125, 'boots']]],
];

// ── the Thornback (Godot only; painted after the armour so every older patch keeps its place on the skin) ──
// A huge boar armoured in bark plates and bramble: bristly dark hide, mossy bark on the back (shed at half health:
// the plates are a "wool" part, hidden when the boss sets sheared), ivory tusks, small amber eyes.
Object.assign(P, {
  tbHide(f, nx, ny, nz, px, py, W, H) {
    const n = vn(px, py, 4, 701 + f), streak = vn(px * 0.4, py * 2.5, 3, 702 + f);
    let k = 0.78 + n * 0.18 + (streak - 0.5) * 0.16; if (f === 3) k *= 0.7; if (hash3(px, py, f, 703) < 0.04) k *= 0.8;
    return k3([92, 66, 46], k);
  },
  tbBark(f, nx, ny, nz, px, py, W, H) {
    if (px === 0 || px === W - 1 || py === 0 || py === H - 1) return k3([46, 34, 24], 0.9 + hash3(px, py, f, 711) * 0.15);   // plate edges
    const groove = (px + Math.floor(vn(px, py, 3, 712 + f) * 3)) % 4 === 0;
    const moss = vn(px, py, 5, 713 + f) > (f === 2 ? 0.55 : 0.68);
    if (moss) return k3([78, 112, 52], 0.85 + hash3(px, py, f, 714) * 0.2);
    return k3([104, 78, 50], (groove ? 0.62 : 0.86) + hash3(px, py, f, 715) * 0.14);
  },
  tbThorn(f, nx, ny, nz, px, py, W, H) { return mix3([92, 38, 30], [196, 120, 86], ny); },
  tbHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const e = eyeAt(px, py, W, H, 0.14, 0.34, [255, 170, 40], true) || eyeAt(px, py, W, H, 0.72, 0.34, [255, 170, 40], false);
      if (e) return e[0] === 236 ? [40, 24, 18] : e;   // dark eyes with an amber iris
      if (py === Math.round(0.34 * H) - 1 && (px >= 0.12 * W && px <= 0.14 * W + 3 || px >= 0.7 * W && px <= 0.72 * W + 3)) return [48, 32, 24];   // a heavy brow
    }
    return P.tbHide(f, nx, ny, nz, px, py, W, H);
  },
  tbSnout(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && py >= H * 0.35 && py <= H * 0.7 && (Math.abs(px - W * 0.3) < 1.5 || Math.abs(px - W * 0.7) < 1.5)) return [44, 26, 24];
    return k3([128, 96, 86], 0.9 + hash3(px, py, f, 721) * 0.12);
  },
  tbTusk(f, nx, ny, nz, px, py, W, H) { return k3(mix3([206, 186, 146], [246, 238, 216], ny), 0.94 + hash3(px, py, f, 731) * 0.08); },
  tbLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny < 0.16 || f === 3) return k3([40, 30, 24], 0.88 + hash3(px, py, f, 741) * 0.14);   // hooves
    return P.tbHide(f, nx, ny, nz, px, py, W, H);
  },
});
const tbThorns = (y, list) => list.map(([x, z, h]) => [x - 0.045, y, z - 0.045, x + 0.045, y + h, z + 0.045, 'tbThorn']);
const LATE_ARMOR = [4];   // Thornhide
const LATE_MODELS = {
  // 3 long, about 2.2 to the top of the plates, facing +z
  thornback: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.72, 0.85, -1.35, 0.72, 1.85, 1.05, 'tbHide'], [-0.6, 0.7, -1.05, 0.6, 0.85, 0.85, 'tbHide'],
      [-0.6, 1.85, 0.05, 0.6, 2.0, 0.95, 'tbHide']] },
    { pivot: [0, 0, 0], tag: 'body', wool: true, boxes: [[-0.8, 1.62, -1.28, 0.8, 1.98, -0.38, 'tbBark'], [-0.82, 1.78, -0.4, 0.82, 2.18, 0.62, 'tbBark'],
      [-0.84, 1.02, -0.95, -0.72, 1.66, 0.55, 'tbBark'], [0.72, 1.02, -0.95, 0.84, 1.66, 0.55, 'tbBark'],
      ...tbThorns(1.98, [[-0.5, -1.05, 0.2], [0.45, -0.95, 0.24], [0, -0.7, 0.18], [-0.3, -0.5, 0.22]]),
      ...tbThorns(2.18, [[-0.55, -0.15, 0.26], [0.5, 0.0, 0.3], [-0.1, 0.25, 0.24], [0.25, 0.45, 0.2], [-0.45, 0.5, 0.18]])] },
    { pivot: [0, 1.45, 1.05], tag: 'head', boxes: [[-0.48, -0.45, 0, 0.48, 0.45, 0.75, 'tbHead'], [-0.3, -0.45, 0.75, 0.3, -0.05, 1.05, 'tbSnout'],
      [-0.38, -0.4, 0.68, -0.27, -0.12, 0.95, 'tbTusk'], [-0.38, -0.12, 0.86, -0.27, 0.2, 0.97, 'tbTusk'],
      [0.27, -0.4, 0.68, 0.38, -0.12, 0.95, 'tbTusk'], [0.27, -0.12, 0.86, 0.38, 0.2, 0.97, 'tbTusk'],
      [-0.56, 0.28, 0.12, -0.4, 0.56, 0.28, 'tbHide'], [0.4, 0.28, 0.12, 0.56, 0.56, 0.28, 'tbHide']] },
    { pivot: [0, 1.6, -1.35], tag: 'tail', boxes: [[-0.05, -0.45, -0.09, 0.05, 0, 0.01, 'tbHide'], [-0.08, -0.6, -0.12, 0.08, -0.42, 0.04, 'tbBark']] },
    leg4(-0.45, 0.7, 0.85, 0.17, 'tbLeg'), leg4(0.45, -0.95, 0.85, 0.17, 'tbLeg'), leg4(0.45, 0.7, 0.85, 0.17, 'tbLeg'), leg4(-0.45, -0.95, 0.85, 0.17, 'tbLeg'),
  ],
};

// ── the Mire Warden (Godot only; painted after the Thornhide armour, see LATER_MODELS, so nothing older moves) ──
// A hunched, drowned giant about 3.6 tall (the "warden" creature): a coat of dark reeds over silt-green skin, barnacled stone on its shoulders,
// long arms that drag its knuckles, a jutting skull with pale green eyes, and a lantern of trapped light hung from its
// jaw on a chain (its own part, "lantern", so the fight can swing it and dip it for the Lantern Pulse).
Object.assign(P, {
  mwSkin(f, nx, ny, nz, px, py, W, H) {
    const n = vn(px, py, 4, 801 + f), weed = vn(px * 0.5, py * 1.8, 3, 802 + f);
    let c = mix3([58, 78, 62], [40, 56, 46], n);
    if (weed > 0.72) c = mix3(c, [86, 112, 54], 0.6);                     // strands of weed stuck to it
    return k3(c, (f === 3 ? 0.72 : 0.92) + hash3(px, py, f, 803) * 0.1);
  },
  mwCoat(f, nx, ny, nz, px, py, W, H) {
    const reed = (px + Math.floor(vn(px, py, 6, 811 + f) * 3)) % 3 === 0;   // long hanging reeds
    const wet = vn(px, py, 5, 812 + f) * 0.2;
    if (ny < 0.12 && hash3(px, 0, f, 813) < 0.45) return HOLE;           // ragged hem
    return k3(reed ? [62, 70, 38] : [44, 52, 30], 0.78 + wet + hash3(px, py, f, 814) * 0.1);
  },
  mwStone(f, nx, ny, nz, px, py, W, H) {
    const b = hash3(Math.floor(px / 3), Math.floor(py / 3), f, 821);
    if (b < 0.12) return k3([214, 206, 178], 0.85 + hash3(px, py, f, 822) * 0.15);   // barnacles
    if (b < 0.2) return k3([30, 34, 36], 0.9);                                        // their dark mouths
    const moss = vn(px, py, 4, 823 + f) > (f === 2 ? 0.5 : 0.7);
    if (moss) return k3([70, 104, 56], 0.85 + hash3(px, py, f, 824) * 0.2);
    return k3([96, 102, 98], 0.75 + vn(px, py, 3, 825 + f) * 0.25);
  },
  mwHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) {
      const e = eyeAt(px, py, W, H, 0.18, 0.4, [170, 255, 190], true) || eyeAt(px, py, W, H, 0.7, 0.4, [170, 255, 190], false);
      if (e) return e[0] === 236 ? [200, 255, 214] : e;                    // pale, glowing eyes
      if (py === Math.round(0.4 * H) - 1 && (px < 0.42 * W || px > 0.58 * W)) return [24, 32, 26];   // a heavy brow
      if (py > 0.7 * H && Math.abs(px - W / 2) < 1) return [30, 40, 32];  // the nose slits
    }
    return P.mwSkin(f, nx, ny, nz, px, py, W, H);
  },
  mwJaw(f, nx, ny, nz, px, py, W, H) {
    if (f === 4 && py < 0.4 * H && px % 3 !== 1) return [196, 188, 150];   // a row of blunt teeth
    return k3(P.mwSkin(f, nx, ny, nz, px, py, W, H), 0.85);
  },
  mwArm(f, nx, ny, nz, px, py, W, H) { return P.mwSkin(f, nx, ny, nz, px, py, W, H); },
  mwHand(f, nx, ny, nz, px, py, W, H) {
    if (ny > 0.8) return P.mwStone(f, nx, ny, nz, px, py, W, H);            // barnacled wrist
    return k3(P.mwSkin(f, nx, ny, nz, px, py, W, H), 0.9);
  },
  mwClaw(f, nx, ny, nz, px, py, W, H) { return k3(mix3([34, 30, 26], [120, 110, 92], ny), 0.9 + hash3(px, py, f, 831) * 0.1); },
  mwLeg(f, nx, ny, nz, px, py, W, H) {
    if (ny < 0.35) return k3([58, 46, 34], 0.75 + vn(px, py, 3, 841 + f) * 0.2);   // caked in silt
    return P.mwSkin(f, nx, ny, nz, px, py, W, H);
  },
  mwChain(f, nx, ny, nz, px, py, W, H) { return py % 2 === 0 ? [70, 66, 58] : [44, 42, 38]; },
  mwLantern(f, nx, ny, nz, px, py, W, H) {
    if (px === 0 || px === W - 1 || py === 0 || py === H - 1 || f === 2 || f === 3) return k3([48, 46, 40], 0.9 + hash3(px, py, f, 851) * 0.1);   // the iron cage
    const d = Math.hypot((px + 0.5) / W - 0.5, (py + 0.5) / H - 0.5);
    return mix3([236, 255, 220], [120, 220, 150], Math.min(1, d * 2.2));  // the trapped light: white at the heart, sea-green out
  },
});
const LATER_ARMOR = [5];   // Mireplate: painted after LATER_MODELS, last of all

// ── the player, quality pass (Dec 24): hand-drawn pixel maps for the face and hair, shading baked in on every part ──
// Same boxes as before, so nothing on the skin moves; only the player's own patches are painted anew. A map is read in
// its own pixels when the face is the size it was drawn for, and stretched to fit otherwise.
const PQ = (() => {
  const mix = mix3, sk = C.skin, hair = C.hair;
  const pal = {
    s: sk, S: k3(sk, 0.86), c: mix(sk, [226, 118, 104], 0.22), n: k3(sk, 0.9), N: k3(sk, 0.78),
    b: k3(hair, 0.95), W: [240, 238, 232], w: [214, 212, 206], I: mix(C.eyes, [120, 170, 220], 0.35), P: [22, 30, 44],
    m: [156, 92, 80], M: [118, 62, 56], h: hair, H: k3(hair, 0.78), l: mix(hair, [168, 120, 78], 0.45), d: k3(hair, 0.62),
  };
  const map = (rows) => ({ rows, w: rows[0].length, h: rows.length });
  const at = (m, px, py, W, H) => m.rows[Math.min(m.h - 1, Math.floor(py * m.h / H))][Math.min(m.w - 1, Math.floor(px * m.w / W))];
  return {
    pal, at,
    // 14 x 14: brows, eyes with a pupil and a white, a two-tone nose, cheeks, lips and a shaded chin (the top rows sit under the hair)
    face: map([
      'hhhhhhhhhhhhhh',
      'hhhhhhhhhhhhhh',
      'hhhhhhhhhhhhhh',
      'Hhhhhhhhhhhhhh',
      'sHsssHsssHsssH',
      'ssssssssssssss',
      'ssbbbssssbbbss',
      'sSWIWssssWIWSs',
      'ssWPwssssWPwss',
      'sssssssnssssss',
      'scssssnNsssscs',
      'ssssssssssssss',
      'sssssmMMmsssss',
      'SSSSSSSSSSSSSS',
    ]),
    // 15 x 11, the front of the hair box: a full crown, then a fringe swept to the character's right, open over the face
    hairFront: map([
      'hhhhhhhhhhhhhhh',
      'hhhhhhhhhhhhhhh',
      'hhhHhhhhhhhHhhh',
      'HhhhhhhhhhhhhhH',
      'HhhhHhhhh.hhh.H',
      'Hhh..hH...h...H',
      'HH....h.......H',
      'H.............H',
      'd.............d',
      'd.............d',
      '...............',
    ]),
  };
})();
// baked light: faces a touch brighter at the top, darker toward the bottom and underneath
const pLit = (c, f, ny) => k3(c, f === 2 ? 1.05 : f === 3 ? 0.72 : 0.88 + 0.14 * ny);
Object.assign(P, {
  pHead(f, nx, ny, nz, px, py, W, H) {
    const base = k3(C.skin, 0.96 + vn(px, py, 4, 61) * 0.06);
    if (f === 4) { const ch = PQ.at(PQ.face, px, py, W, H); return ch === 's' ? pLit(base, f, ny) : PQ.pal[ch]; }
    if (f === 0 || f === 1) {
      // ears: a rim, a darker hollow and a lobe
      const ex = Math.abs(nz - 0.5), ey = ny - 0.47;
      if (ex < 0.11 && Math.abs(ey) < 0.12) return ex < 0.035 && Math.abs(ey) < 0.085 ? k3(C.skin, 0.72) : k3(C.skin, 0.8);   // hollow taller than wide, a darker rim
      if (ny > 0.72) return k3(C.hair, 0.8 + hash3(px, py, f, 611) * 0.15);       // hair down the sides under the box
    }
    if (f === 5 && ny > 0.3) return k3(C.hair, 0.78 + hash3(px, py, f, 612) * 0.15);
    return pLit(base, f, ny);
  },
  pHair(f, nx, ny, nz, px, py, W, H) {
    // strands: each column its own shade, darker at the roots, a few light glints
    const col = (f === 0 || f === 1) ? py * 7 + px * 3 : px;
    const strand = 0.84 + ((col * 5 + (py >> 1)) % 4) * 0.05 + hash3(px, py, f, 62) * 0.06;
    const glint = 1;
    const c = k3(C.hair, strand * glint * (f === 2 ? 1.04 : 0.86 + 0.14 * ny));
    if (f === 3) return HOLE;
    if (f === 2) return c;
    if (f === 4) { const ch = PQ.at(PQ.hairFront, px, py, W, H); return ch === '.' ? HOLE : (ch === 'h' ? c : PQ.pal[ch]); }
    if (f === 5) return ny < 0.12 && (px % 3 === 1) ? HOLE : c;                         // ragged at the nape
    // sides: down to the jaw at the back, open around the ear, a short sideburn in front
    if (ny < 0.3) return nz < 0.18 ? c : HOLE;
    if (ny < 0.62 && Math.abs(nz - 0.5) < 0.17) return HOLE;
    return c;
  },
  pBody(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return k3(C.pants, 0.8);
    const edge = (f === 4 || f === 5) ? Math.min(nx, 1 - nx) : Math.min(nz, 1 - nz);
    const ao = 0.9 + Math.min(0.1, edge * 0.5);                                            // darker toward the side edges
    if (ny < 0.2 && ny > 0.09) { // the belt: tooled leather, stitched edges, a brass buckle in front and a pouch strap at the side
      if (f === 4 && Math.abs(nx - 0.5) < 0.11) {
        const inner = Math.abs(nx - 0.5) < 0.05 && Math.abs(ny - 0.145) < 0.025;
        return inner ? k3(C.belt, 0.8) : k3(C.buckle, Math.abs(nx - 0.5) > 0.08 ? 0.82 : 1.06);
      }
      const stitch = (ny > 0.17 || ny < 0.11) && px % 2 === 0;
      return k3(C.belt, (stitch ? 1.2 : 0.88) + hash3(px, py, f, 63) * 0.1);
    }
    if (ny <= 0.09) return k3(C.pants, 0.9 * ao);                                           // trousers above the legs
    let c = k3(C.shirt, (0.9 + vn(px, py, 3, 64 + f) * 0.1) * ao * (0.92 + 0.1 * ny));
    // folds: soft diagonal creases pulled toward the belt
    if ((f === 4 || f === 5) && ny < 0.5 && ((px + Math.floor(py * 0.5)) % 7 === 0)) c = k3(c, 0.9);
    if (ny > 0.2 && ny < 0.24) c = k3(c, 0.88);                                             // the shirt bunching over the belt
    if (f === 4) {
      if (Math.abs(nx - 0.5) < 0.035 && ny > 0.25) c = ny > 0.55 && (py % 3 === 0) ? k3(C.buckle, 0.7) : k3(C.shirtDark, 0.95); // placket, buttons
      if (nx > 0.62 && nx < 0.86 && ny > 0.52 && ny < 0.7) {                               // a pocket on the left breast
        c = (ny > 0.66 || nx < 0.64 || nx > 0.84) ? k3(C.shirtDark, 0.9) : k3(c, 0.97);
      }
    }
    if (f === 5 && ny > 0.78 && ny < 0.81) c = k3(C.shirtDark, 0.9);                       // the yoke seam across the back
    if ((f === 4 || f === 5) && (nx < 0.05 || nx > 0.95)) c = k3(C.shirtDark, 0.92);         // side seams
    if (f === 2) c = k3(C.shirtDark, 1.02);
    return c;
  },
  pScarf(f, nx, ny, nz, px, py, W, H) {
    if (f === 3 || f === 2) return HOLE;
    // knit: alternating V stitches in rows, a darker stripe, and a fringe at the bottom of the hanging end
    const knit = ((px + (py % 2)) % 2 === 0) ? 1.04 : 0.9;
    const stripe = (py % 6 === 4) ? 0.78 : 1;
    if (H > W * 2 && ny < 0.12) return px % 2 === 0 ? k3(C.scarf, 0.85) : HOLE;           // fringe on the tail
    return k3(C.scarf, knit * stripe * (0.94 + hash3(px, py, f, 65) * 0.08) * (0.9 + 0.12 * ny));
  },
  pArm(f, nx, ny, nz, px, py, W, H) {
    // ny over the whole arm: a rolled sleeve down to the elbow, a leather wrist strap, then the hand
    if (f === 2) return C.shirtDark;
    if (ny > 0.57) return k3(C.shirt, (0.9 + vn(px, py, 3, 66 + f) * 0.1) * (0.88 + 0.14 * (ny - 0.57) / 0.43));
    if (ny > 0.49) return k3(C.shirt, ny > 0.53 ? 0.82 : 1.0);                              // the rolled cuff, two tones
    const skin = k3(C.skin, 0.9 + 0.12 * ny * 2 + hash3(px, py, f, 67) * 0.04);
    if (ny > 0.2 && ny < 0.27) return k3(C.belt, (py % 2 ? 0.9 : 1.05));                    // wrist strap
    if (ny < 0.2) {
      if (f === 3) return k3(C.skin, 0.75);
      if ((f === 4 || f === 5) && ny < 0.07 && px % 2 === 1) return k3(C.skin, 0.9);          // between the fingers (soft, short)
      if ((f === 4) && ny > 0.15) return k3(C.skin, 0.92);                                    // knuckles
      return k3(C.skin, 0.93);
    }
    return skin;
  },
  pLeg(f, nx, ny, nz, px, py, W, H) {
    // ny over the whole leg: trousers with a patched knee, boots with a turned-down cuff, laces and a sole
    if (f === 3) return k3(C.boots, 0.55);
    if (ny < 0.3) {
      if (ny < 0.05) return k3(C.boots, 0.6);                                                 // sole
      if (ny > 0.25) return k3(C.boots, 1.45 + hash3(px, py, f, 681) * 0.1);                  // the turned-down cuff
      if (f === 4 && Math.abs(nx - 0.5) < 0.09 && ny > 0.1 && ny < 0.24 && py % 2 === 0) return [112, 92, 68];     // laces: a dark centred line of crosses
      if (f === 4 && ny < 0.1) return k3(C.boots, 0.75);                                       // toe cap
      return k3(C.boots, 0.92 + hash3(px, py, f, 68) * 0.14 - (ny < 0.15 ? 0.06 : 0));
    }
    let c = k3(C.pants, (0.88 + vn(px, py, 3, 69 + f) * 0.12) * (0.9 + 0.12 * ny));
    if ((f === 0 || f === 1) && Math.abs(nz - 0.5) < 0.07) c = C.pantsDark;                    // outer seam
    if (f === 4 && ny > 0.42 && ny < 0.55 && nx > 0.2 && nx < 0.8) c = k3(mix3(c, [126, 110, 84], 0.35), 1.02);   // a worn, softer knee
    if (ny > 0.3 && ny < 0.34) c = k3(c, 0.85);                                               // tucked into the boot
    return c;
  },
});

// ── the shambler (zombie), quality pass (Dec 24): a drawn face with sunken eyes, a rotted tunic with a stitched patch ──
// Same boxes as before, so nothing on the skin moves; only the zombie's own patches are painted anew.
const ZQ = (() => {
  const sk = [140, 146, 138];
  // grey and waterlogged (Dec 25, at the player's wish that it look like nobody else's): pale grey skin, milky eyes, a rust tunic, ochre trousers
  const pal = {
    g: sk, G: k3(sk, 0.8), b: k3(sk, 1.08), n: k3(sk, 1.05), N: [64, 66, 70], k: [54, 56, 62], K: [26, 28, 32],
    y: [168, 174, 166], Y: [216, 222, 208], h: [48, 42, 34], H: [30, 26, 22], t: [196, 186, 140], T: [32, 22, 20],
    r: [74, 54, 50], x: [104, 100, 92],
  };
  // 16 x 16: a patchy hairline, a scar with stitches, deep sockets with a dim glow (one lower than the other), a broken nose,
  // a slack mouth with gaps in the teeth and a hollow under the cheekbones
  const face = [
    'hhHhhhhHhhhhhHhh',
    'hHgghhHhhggghhHh',
    'gggggghgggggggrg',
    'ggbbbbgggbbbbgrg',
    'gGkkkkGgGkkkkGrg',
    'gkKyYkkgkkkkKkgg',
    'gGkkkkGgkKYykkgg',
    'gggGggnngGkkGxgg',
    'GgggggnNggggxxgG',
    'GgggggNNgggggxgG',
    'GGgggggggggggggG',
    'GgggTtTtTTtggggG',
    'GggTTTTTTTTTgggG',
    'GGgggGGGGgggggGG',
    'GGGgggggggggGGGG',
    'GGGGGGGGGGGGGGGG',
  ];
  const at = (rows, px, py, W, H) => rows[Math.min(rows.length - 1, Math.floor(py * rows.length / H))][Math.min(rows[0].length - 1, Math.floor(px * rows[0].length / W))];
  const skin = (f, px, py, ny) => {
    let c = k3(sk, 0.86 + vn(px, py, 3, 141 + f) * 0.2);
    if (vn(px, py, 4, 151 + f) > 0.72) c = mix3(c, pal.x, 0.45);                         // grey-violet rot
    if (hash3(px, py, f, 152) < 0.04) c = k3(c, 0.84);                                   // pocks
    return pLit(c, f, ny);
  };
  const cloth = (f, px, py, ny, seed) => {
    let c = k3([118, 66, 44], 0.84 + vn(px, py, 2, seed + f) * 0.2);
    if (((px + (hash3(py >> 2, f, 3, seed) * 3 | 0)) % 5) === 0) c = k3(c, 0.86);         // folds in the weave
    return pLit(c, f, ny);
  };
  return { pal, face, at, skin, cloth };
})();
Object.assign(P, {
  zSkin(f, px, py) { return ZQ.skin(f, px, py, 0.6); },
  zHead(f, nx, ny, nz, px, py, W, H) {
    if (f === 4) { const ch = ZQ.at(ZQ.face, px, py, W, H); return ch === 'g' ? ZQ.skin(f, px, py, ny) : (ch === 'h' || ch === 'H') ? k3(ZQ.pal[ch], 0.9 + hash3(px, py, f, 161) * 0.2) : ZQ.pal[ch]; }
    const hairy = f === 2 ? vn(px, py, 3, 162) < 0.68 : (ny > 0.8 - vn(px, 1, 2, 163 + f) * 0.18 && (f !== 5 || vn(px, py, 2, 164) < 0.7));
    if (hairy) return k3(ZQ.pal.h, (f === 2 ? 1 : 0.82) + hash3(px, py, f, 165) * 0.25);
    if (f === 0 || f === 1) {
      const ex = Math.abs(nz - 0.45), ey = ny - 0.46;
      if (ex < 0.1 && Math.abs(ey) < 0.12) return ex < 0.04 && Math.abs(ey) < 0.07 ? ZQ.pal.K : k3(ZQ.pal.g, 0.78);   // a shrivelled ear
      if (f === 0 && nz > 0.6 && Math.abs(ny - 0.62 + (nz - 0.6) * 0.5) < 0.035) return ZQ.pal.r;                         // a gash to the temple
    }
    if (f === 5 && Math.abs(nx - 0.55) < 0.03 && ny > 0.3 && ny < 0.75) return py % 2 ? ZQ.pal.r : k3(ZQ.pal.g, 0.7);    // a stitched seam
    if (f === 3) return k3(ZQ.pal.g, 0.62);
    return ZQ.skin(f, px, py, ny);
  },
  zBody(f, nx, ny, nz, px, py, W, H) {
    const front = f === 4;
    if (Math.abs(ny - 0.22) < 0.045) {                                                    // rope belt, knotted at the front
      if (front && Math.abs(nx - 0.62) < 0.07) return k3([150, 128, 86], 0.9 + hash3(px, py, f, 171) * 0.12);
      return k3([132, 112, 74], 0.84 + ((px + py) % 3) * 0.06);
    }
    if (front && ny > 0.86 && Math.abs(nx - 0.5) < (ny - 0.86) * 2.2) return ZQ.skin(f, px, py, ny);   // a torn neckline
    if (front && nx > 0.16 && nx < 0.46 && ny > 0.4 && ny < 0.68) {                       // a faded, stitched-on patch
      const edge = nx < 0.19 || nx > 0.43 || ny < 0.43 || ny > 0.65;
      return edge ? (py % 2 ? [176, 160, 118] : [70, 74, 84]) : pLit(k3([96, 96, 100], 0.85 + vn(px, py, 2, 172) * 0.15), f, ny);
    }
    const tear = vn(px, py, 3, 173 + f);
    if (tear > 0.81) return ZQ.skin(f, px, py, ny);                                        // holes worn through
    if (tear > 0.77) return [48, 38, 26];                                                  // their frayed rim
    if (ny < 0.12 && hash3(px, 1, f, 174) < 0.35) return ZQ.skin(f, px, py, ny);          // a ragged hem
    if (f === 2 && Math.abs(nx - 0.5) < 0.22) return ZQ.skin(f, px, py, ny);               // the neck shows at the top
    return ZQ.cloth(f, px, py, ny, 175);
  },
  zArm(f, nx, ny, nz, px, py, W, H) {
    // arms point forward along +z; the sleeve covers the shoulder end, torn at its edge; the hand is the +z end
    if (f === 4) {                                                                          // fingers, dark gaps, pale nails at the bottom
      const fx = Math.floor(nx * 4), gap = (nx * 4) % 1 > 0.78;
      if (gap && ny < 0.75) return k3(ZQ.pal.g, 0.6);
      if (ny < 0.2 && (nx * 4) % 1 > 0.25 && (nx * 4) % 1 < 0.6) return [150, 150, 112];   // a nail on each finger
      return ZQ.skin(f, px + fx, py, 0.5 + ny * 0.3);
    }
    const edge = 0.36 + hash3(px, py >> 1, f, 181) * 0.16;
    if (nz < edge) return nz > edge - 0.04 ? [52, 42, 28] : ZQ.cloth(f, px, py, ny, 182);
    if ((f === 0 || f === 1) && Math.abs(ny - 0.5 - Math.sin(nz * 9) * 0.12) < 0.05 && nz > 0.55) return k3(ZQ.pal.g, 0.74);   // a dark vein
    if (f === 3) return k3(ZQ.pal.g, 0.7);
    return ZQ.skin(f, px, py, ny);
  },
  zLeg(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return [34, 28, 24];
    if (ny < 0.1) {                                                                          // worn shoes, a toe through the front of one
      if (f === 4 && ny < 0.07 && Math.abs(nx - 0.35) < 0.12 && hash3(f, 1, 2, px > 0 ? 191 : 192) < 2) return ZQ.skin(f, px, py, ny);
      return k3([46, 38, 32], 0.84 + hash3(px, py, f, 193) * 0.2 + (ny > 0.07 ? 0.1 : 0));
    }
    if (ny < 0.2 + hash3(px, 1, f, 194) * 0.12) return ZQ.skin(f, px, py, ny);            // ragged hems over bare shins
    if (f === 4 && Math.abs(nx - 0.55) < 0.16 && Math.abs(ny - 0.52) < 0.05 + hash3(px, py, f, 195) * 0.03) return ZQ.skin(f, px, py, ny);   // a torn knee
    let c = k3([126, 98, 52], 0.82 + vn(px, py, 3, 196 + f) * 0.18);
    if ((f === 0 || f === 1) && Math.abs(nz - 0.5) < 0.06) c = k3(c, 0.8);               // the outer seam
    if (ny > 0.92) c = k3(c, 0.82);                                                         // in the shadow of the tunic
    return pLit(c, f, ny);
  },
});

// ── the player, v2 (Godot only; painted after everything above, so no older patch moves) ──
// The same body with jointed limbs: each arm is an upper arm and a forearm that hangs off it at the elbow, each leg
// a thigh and a shin that hangs off it at the knee. Straight, the outline is v1's exactly: the lower piece reaches a
// little up inside the upper one (and is a hair thinner there), so a bent joint shows no gap. The head and torso
// reuse v1's patches. Godot builds "player" from geo.player_v2 when it has it (MobModel.use_player_v2).
// painters for part of a limb: the v1 painter, with the limb's height mapped to the piece's share of it
const limbSpan = (fn, a, b) => (f, nx, ny, nz, px, py, W, H) => fn(f, nx, a + (b - a) * ny, nz, px, py, W, H);
const ARM_TOP = 0.04, ARM_BOT = -0.62, ELBOW = -0.29, LEG_TOP = 0, LEG_BOT = -0.7, KNEE = -0.35, TUCK = 0.03, INSET = 0.004;
Object.assign(P, {
  // ny over the whole v1 limb box (0 at its bottom, 1 at its top) for each piece
  pArmUpper: limbSpan(P.pArm, (ELBOW - ARM_BOT) / (ARM_TOP - ARM_BOT), 1),
  pArmFore: limbSpan(P.pArm, 0, (ELBOW + TUCK - ARM_BOT) / (ARM_TOP - ARM_BOT)),
  pLegThigh: limbSpan(P.pLeg, (KNEE - LEG_BOT) / (LEG_TOP - LEG_BOT), 1),
  pLegShin: limbSpan(P.pLeg, 0, (KNEE + TUCK - LEG_BOT) / (LEG_TOP - LEG_BOT)),
});
const PLAYER_V2_LIMBS = [
  { pivot: [0.11, 0.7, 0], tag: 'legL', boxes: [[-0.105, KNEE, -0.105, 0.105, LEG_TOP, 0.105, 'pLegThigh']] },
  { pivot: [0.11, 0.7 + KNEE, 0], tag: 'shinL', parent: 'legL', boxes: [[-0.105 + INSET, LEG_BOT - KNEE, -0.105 + INSET, 0.105 - INSET, TUCK, 0.105 - INSET, 'pLegShin']] },
  { pivot: [-0.11, 0.7, 0], tag: 'legR', boxes: [[-0.105, KNEE, -0.105, 0.105, LEG_TOP, 0.105, 'pLegThigh']] },
  { pivot: [-0.11, 0.7 + KNEE, 0], tag: 'shinR', parent: 'legR', boxes: [[-0.105 + INSET, LEG_BOT - KNEE, -0.105 + INSET, 0.105 - INSET, TUCK, 0.105 - INSET, 'pLegShin']] },
  { pivot: [0.32, 1.3, 0], tag: 'armL', boxes: [[-0.1, ELBOW, -0.1, 0.1, ARM_TOP, 0.1, 'pArmUpper']] },
  { pivot: [0.32, 1.3 + ELBOW, 0], tag: 'foreL', parent: 'armL', boxes: [[-0.1 + INSET, ARM_BOT - ELBOW, -0.1 + INSET, 0.1 - INSET, TUCK, 0.1 - INSET, 'pArmFore']] },
  { pivot: [-0.32, 1.3, 0], tag: 'armR', boxes: [[-0.1, ELBOW, -0.1, 0.1, ARM_TOP, 0.1, 'pArmUpper']] },
  { pivot: [-0.32, 1.3 + ELBOW, 0], tag: 'foreR', parent: 'armR', boxes: [[-0.1 + INSET, ARM_BOT - ELBOW, -0.1 + INSET, 0.1 - INSET, TUCK, 0.1 - INSET, 'pArmFore']] },
];
// ── the villagers, v2 (Godot only; painted after the v2 player, so no older patch moves) ──
// Six people instead of six recolours: each trade has its own face, build, clothes and the tool it works with. The arms
// bend at the elbow, and the tool ("prop") hangs off the right forearm, its handle along +z, so a bent arm holds it up.
// Godot builds "villager_x" from geo.villager_x_v2 when it has it (MobModel.source_model). All about as tall as before.
const VQ = (() => {
  const T = {
    farmer: { skin: '#b9835a', hair: '#8a6a44', eyes: '#5a7a4a', coat: '#7f8a45', coat2: '#626c34', under: '#d9ceb2', legs: '#5a4a38', boots: '#3c2c20', belt: '#6a4a2c', hat: '#d9bd68', accent: '#b0493a' },
    smith: { skin: '#a8714e', hair: '#2b2421', eyes: '#4a5c70', coat: '#5b5f6b', coat2: '#43464f', under: '#8b4a3a', legs: '#34333a', boots: '#241e1b', belt: '#3f2c1e', hat: '#7a5434', accent: '#7a5434' },
    builder: { skin: '#d8a67f', hair: '#a8572c', eyes: '#3f7a86', coat: '#c08a4a', coat2: '#96682f', under: '#e6dcc4', legs: '#5d6a78', boots: '#5a4028', belt: '#5a3a20', hat: '#3f7f8c', accent: '#d8b04a' },
    shepherd: { skin: '#e2b48e', hair: '#d8c08c', eyes: '#5a6ea0', coat: '#6d7f94', coat2: '#54637a', under: '#ece4d2', legs: '#8a7a62', boots: '#5c4430', belt: '#7a5a38', hat: '#6d7f94', accent: '#ece4d2' },
    butcher: { skin: '#cc9470', hair: '#4a3426', eyes: '#5c4630', coat: '#e6e0d2', coat2: '#9c3f38', under: '#e6e0d2', legs: '#4c4650', boots: '#2e2622', belt: '#4a3020', hat: '#f0ece2', accent: '#a8443a' },
    // John's colours: an ink-blue coat, a green cap, a strap to the map case on the back
    mapmaker: { skin: '#c99a76', hair: '#5a3a24', eyes: '#4f6f58', coat: '#3f5480', coat2: '#28365a', under: '#e2d8c0', legs: '#5a5148', boots: '#3a2c22', belt: '#70482a', hat: '#4a6e48', accent: '#c4a04e' },
  };
  for (const t of Object.values(T)) for (const k in t) t[k] = rgbOf(t[k]);
  // 13 x 13 faces, one character a texel (s skin, S shade, c cheek, b brow, W/w eye white, I iris, P pupil, m/M mouth, h/H hair,
  // f freckle, k soot, e a tired line under the eye). The nose is a box of its own, so the maps leave it out.
  const faces = {
    farmer: ['hhhhhhhhhhhhh', 'hhhhhhhhhhhhh', 'hhsssssssssHh', 'HsssssssssssH', 'sbbbbsssbbbbs', 'ssWIWsssWIWss', 'seWPwsssWPwes', 'sceeesssseecs', 'sccsssSssscs' + 's', 'ssssssssssssS', 'SxsmmmmmmsxxS', 'SxxxsMMsxxxxS', 'SSxxxxxxxxxSS'],
    smith: ['sssssssssssss', 'sssssssssssss', 'sssssssssssss', 'sSSssssssSSss', 'bbbbbsssbbbbb', 'ssWIWsssWIWss', 'skWPwsssWPwss', 'kkcssssssscss', 'HkssssSsssssH', 'HhhhhhhhhhhhH', 'HhhHmmmmmHhhH', 'hhhhhMMMhhhhh', 'hhhhhhhhhhhhh'],
    builder: ['hhhhhhhhhhhhh', 'hhhhhhhhhhhhh', 'hhhssssssshhh', 'hhssssssssshh', 'hsbbbsssbbbsh', 'hsWIWsssWIWsh', 'hsWPwsssWPwsh', 'hfcfssssfcfsh', 'hscfssSssfcsh', 'hssssssssssSh', 'hSssmmmmmssSh', 'hSsssnnnsssSh', 'hSSSSSSSSSSSh'],
    shepherd: ['hhhhhhhhhhhhh', 'hhhhhhhhhhhhh', 'hhhhhhhhssshh', 'hhhhhsssssshh', 'hsbbssssssbbs', 'hsWIWsssWIWsh', 'ssWPwsssWPwss', 'sccssssssccss', 'sccsssSssccss', 'sssssssssssss', 'ssssmmmmmssss', 'SsssssnssssSs', 'SSSSSSSSSSSSS'],
    butcher: ['sssssssssssss', 'hssssssssssSh', 'hssssssssssSh', 'hsssssssssssh', 'sbbbbsssbbbbs', 'ssWIWsssWIWss', 'ssWPwsssWPwss', 'cccsssssssccc', 'cccsssSssscc' + 'c', 'sshhhhhhhhhss', 'shhhsmmmshhhs', 'shssnMMMnsshs', 'SSSSSSSSSSSSS'],
    mapmaker: ['hhhhhhhhhhhhh', 'hhhhhhhhhhhhh', 'hhhhssssssshh', 'hhssssssssssh', 'hsbbssssbbbsh', 'sGGGGGsGGGGGs', 'sGWIGGGGGWIGs', 'sGWPGsssGWPGs', 'scGGGsSssGGGc', 'sssssssssssss', 'sssshhshhssss', 'sSssmmmmmssSs', 'SSSSshhhsSSSS'],
  };
  const pals = {};
  for (const [p, t] of Object.entries(T)) pals[p] = {
    S: k3(t.skin, 0.84), n: k3(t.skin, 0.9), c: mix3(t.skin, [214, 104, 92], p === 'butcher' ? 0.34 : 0.22), b: k3(t.hair, 0.86), W: [240, 238, 232], w: [212, 210, 204],
    I: mix3(t.eyes, [130, 170, 200], 0.25), P: [24, 24, 32], m: mix3(k3(t.skin, 0.72), [150, 70, 64], 0.45), M: [104, 50, 46], h: t.hair, H: k3(t.hair, 0.78),
    f: mix3(t.skin, [150, 84, 48], 0.4), k: mix3(t.skin, [40, 36, 36], 0.45), e: k3(t.skin, 0.88), G: [186, 150, 74], x: mix3(t.skin, t.hair, 0.38),
  };
  const lit = (c, f, ny) => pLit(c, f, ny);
  const cloth = (c, f, px, py, ny, seed) => k3(pLit(c, f, ny), 0.92 + vn(px, py, 3, seed + f) * 0.1 + (hash3(px, py, f, seed) - 0.5) * 0.05);
  const wood = (px, py, f) => k3([128, 92, 56], 0.84 + ((px * 3 + py) % 4) * 0.05 + hash3(px, py, f, 905) * 0.08);
  const iron = (px, py, f) => k3([150, 154, 162], (f === 2 ? 1.12 : f === 3 ? 0.72 : 0.92) + hash3(px, py, f, 906) * 0.1);
  return { T, faces, pals, lit, cloth, wood, iron };
})();
Object.assign(P, {
  vqWood(f, nx, ny, nz, px, py) { return VQ.wood(px, py, f); },
  vqIron(f, nx, ny, nz, px, py, W, H) { return (px === 0 || py === 0) && f !== 3 ? k3([196, 200, 206], 1) : VQ.iron(px, py, f); },
  vqStraw(f, nx, ny, nz, px, py) { return k3(VQ.T.farmer.hat, (((px + py) % 4 < 2) === (py % 2 === 0) ? 0.86 : 1.03) * (f === 3 ? 0.72 : 1) * (0.95 + hash3(px, py, f, 907) * 0.08)); },
  vqBand(f, nx, ny, nz, px, py) { return k3(VQ.T.farmer.accent, 0.86 + (px % 3 === 0 ? 0 : 0.12)); },
  vqPencil(f, nx, ny, nz, px, py, W, H) { return nz > 0.86 ? [60, 52, 46] : nz < 0.14 ? [196, 104, 92] : k3([222, 178, 70], f === 3 ? 0.8 : 1); },
  vqHot(f, nx, ny, nz, px, py) { return nz < 0.4 ? VQ.iron(px, py, f) : mix3([236, 110, 40], [255, 206, 110], Math.min(1, (nz - 0.4) * 2)); },
  vqLeather(f, nx, ny, nz, px, py, W, H) { return k3([112, 76, 46], (px === 0 || px === W - 1 || py === 0 || py === H - 1 ? 0.72 : 0.94) + vn(px, py, 3, 908 + f) * 0.14); },
  vqFleece(f, nx, ny, nz, px, py) { const n = vn(px, py, 2, 909 + f); return k3([236, 229, 212], (f === 3 ? 0.74 : 0.84) + n * 0.18); },
  vqRope(f, nx, ny, nz, px, py) { return k3([188, 164, 116], (px + py) % 3 === 0 ? 0.76 : 1); },
  vqGreen(f, nx, ny, nz, px, py) { return k3([112, 146, 62], 0.82 + hash3(px, py, f, 910) * 0.26); },
  // the map on the board: paper, a coast, a river, a road in dashes and a red cross at its end
  vqMap(f, nx, ny, nz, px, py, W, H) {
    if (f !== 4) return f === 5 ? k3([124, 88, 54], 0.86 + hash3(px, py, f, 912) * 0.1) : k3([112, 78, 46], 0.8);
    if (px === 0 || py === 0 || px === W - 1 || py === H - 1) return k3([124, 88, 54], 0.95);
    const coast = 0.3 + 0.1 * Math.sin(ny * 9) + 0.04 * Math.sin(ny * 23);
    if (Math.abs(nx - 0.78) < 0.09 && Math.abs(Math.abs(nx - 0.78) - Math.abs(ny - 0.76)) < 0.035) return [178, 58, 46];
    if (Math.abs(nx - coast) < 0.04) return [66, 60, 74];
    if (nx < coast) return k3([150, 172, 176], py % 3 === 0 ? 0.92 : 1);
    if (Math.abs(ny - (0.2 + (nx - 0.4) * 1.35)) < 0.04 && px % 2 === 0) return [104, 78, 56];
    return k3([228, 212, 172], 0.95 + vn(px, py, 3, 913) * 0.07);
  },
  vqFeather(f, nx, ny, nz, px, py, W, H) { return nz < 0.12 ? [40, 44, 66] : k3([240, 238, 230], (py % 3 === 0 || px % 3 === 0 ? 0.86 : 1) * (f === 3 ? 0.8 : 1)); },
  vqCase(f, nx, ny, nz, px, py) {
    if (ny < 0.08 || ny > 0.92 || f === 2 || f === 3) return k3([196, 160, 78], 0.88 + hash3(px, py, f, 914) * 0.2);
    return k3([112, 72, 40], (Math.abs(ny - 0.3) < 0.03 || Math.abs(ny - 0.7) < 0.03 ? 0.66 : 0.88) + vn(px, py, 3, 915 + f) * 0.16);
  },
  vqWhite(f, nx, ny, nz, px, py) { return k3([240, 236, 226], (f === 3 ? 0.72 : px % 4 === 3 ? 0.88 : 0.98) + hash3(px, py, f, 911) * 0.03); },
});
function villagerV2Painters(prof) {
  const t = VQ.T[prof], pal = VQ.pals[prof], map = VQ.faces[prof];
  const hairy = (f, px, py, ny) => k3(t.hair, (0.84 + ((px * 5 + (py >> 1)) % 4) * 0.05 + hash3(px, py, f, 921) * 0.06) * (f === 2 ? 1.05 : 0.86 + 0.14 * ny));
  const skin = (f, px, py, ny) => VQ.lit(k3(t.skin, 0.96 + vn(px, py, 4, 922) * 0.06), f, ny);
  return {
    head(f, nx, ny, nz, px, py, W, H) {
      if (f === 4) { const ch = map[Math.min(12, Math.floor(py * 13 / H))][Math.min(12, Math.floor(px * 13 / W))]; return ch === 's' ? skin(f, px, py, ny) : ch === 'h' || ch === 'H' ? k3(hairy(f, px, py, ny), ch === 'H' ? 0.86 : 1) : pal[ch]; }
      if (f === 0 || f === 1) {
        const ex = Math.abs(nz - 0.5), ey = Math.abs(ny - 0.48);
        if (ex < 0.12 && ey < 0.13) return ex < 0.05 && ey < 0.08 ? k3(t.skin, 0.74) : k3(t.skin, 0.88);      // the ear
        if (prof === 'smith') return ny < 0.36 && nz > 0.3 ? hairy(f, px, py, ny) : skin(f, px, py, ny);      // bald: only the beard comes round
        if (prof === 'butcher') return ny > 0.5 && ny < 0.84 && nz < 0.4 ? hairy(f, px, py, ny) : (nz > 0.36 && nz < 0.46 && ny > 0.6 && ny < 0.84 ? hairy(f, px, py, ny) : skin(f, px, py, ny));
        return ny > 0.62 || nz < 0.3 ? hairy(f, px, py, ny) : skin(f, px, py, ny);
      }
      if (f === 3) return k3(t.skin, 0.68);
      if (prof === 'smith') return f === 5 && ny < 0.42 ? hairy(f, px, py, ny) : k3(skin(f, px, py, ny), f === 2 && Math.abs(nx - 0.35) < 0.16 && nz > 0.4 && nz < 0.7 ? 1.12 : 1);   // a shine on the bald crown
      if (prof === 'butcher' && f === 5) return ny > 0.84 || ny < 0.24 ? skin(f, px, py, ny) : hairy(f, px, py, ny);
      return f === 5 && ny < 0.14 ? skin(f, px, py, ny) : hairy(f, px, py, ny);
    },
    nose(f, nx, ny, nz, px, py) { return f === 3 ? k3(t.skin, 0.72) : k3(prof === 'butcher' || prof === 'farmer' ? mix3(t.skin, [206, 98, 84], 0.2) : t.skin, f === 2 ? 1.08 : f === 4 ? 1.02 : 0.88); },
    hair(f, nx, ny, nz, px, py) { return f === 3 ? k3(t.hair, 0.6) : hairy(f, px, py, ny); },
    hat(f, nx, ny, nz, px, py) { return f === 3 ? k3(t.hat, 0.6) : VQ.cloth(t.hat, f, px, py, ny, 931); },
    // the shirt, coat or jacket over the chest
    top(f, nx, ny, nz, px, py, W, H) {
      const edge = (f === 4 || f === 5) ? Math.min(nx, 1 - nx) : Math.min(nz, 1 - nz), ao = 0.9 + Math.min(0.1, edge * 0.5);
      let c = VQ.cloth(t.coat, f, px, py, ny, 940);
      if (prof === 'butcher' && f !== 2) c = px % 4 < 1 ? VQ.cloth(t.coat2, f, px, py, ny, 941) : c;                           // a striped shirt
      if (f === 2) return Math.abs(nx - 0.5) < 0.2 ? k3(t.skin, 0.8) : k3(c, 0.98);
      if (prof === 'mapmaker' && (f === 4 || f === 5)) {                                                                          // the strap of the map case, and a blot of ink
        const s = Math.abs(ny - (f === 4 ? 0.98 - nx * 0.8 : 0.18 + nx * 0.8));
        if (s < 0.05) return k3(t.belt, 1.05);
        if (s < 0.075) return k3(t.coat2, 0.7);
        if (f === 4 && nx > 0.66 && nx < 0.82 && ny > 0.6 && ny < 0.72) return hash3(px, py, 4, 942) < 0.6 ? [30, 34, 58] : k3(c, 0.8);
      }
      if (f === 4) {
        const v = (ny - 0.72) / 0.28;                                                                                         // an open collar with the undershirt in it
        if (prof !== 'butcher' && v > 0 && Math.abs(nx - 0.5) < v * 0.24) return v > 0.72 && Math.abs(nx - 0.5) < 0.1 ? k3(t.skin, 0.88) : k3(t.under, 0.9 + (py % 2) * 0.05);
        if (prof !== 'butcher' && v > 0 && Math.abs(nx - 0.5) < v * 0.24 + 0.09) return k3(t.coat2, 1);
        if (prof === 'smith' && Math.abs(Math.abs(nx - 0.5) - 0.24) < 0.05) return k3(t.belt, 1.15);                             // the apron's straps
        if (prof === 'builder' && Math.abs(nx - 0.5) < 0.04) return py % 4 === 1 ? t.accent : k3(t.coat2, 0.9);
        if (prof === 'farmer' && Math.abs(Math.abs(nx - 0.5) - 0.26) < 0.05) return k3(t.legs, 1.1);                            // braces
      }
      if (f === 5) {
        if (prof === 'smith' && Math.abs(Math.abs(nx - 0.5) - Math.abs(ny - 0.5) * 0.6) < 0.05) return k3(t.belt, 1.1);          // straps crossed on the back
        if (prof === 'farmer' && Math.abs(nx - 0.5) < 0.05 + 0.24 * Math.max(0, ny - 0.4) && Math.abs(nx - 0.5) > 0.24 * Math.max(0, ny - 0.4) - 0.05) return k3(t.legs, 1.1);
        if (ny > 0.76 && ny < 0.8) return k3(c, 0.84);
        if (Math.abs(nx - 0.5) < 0.03 && ny < 0.7) return k3(c, 0.86);
      }
      if ((f === 4 || f === 5) && ny < 0.4 && ((px + (py >> 1)) % 6 === 0)) c = k3(c, 0.9);                                    // creases above the belt
      return k3(c, ao);
    },
    // the skirt of it, below the belt: open in front, a stitched hem
    skirt(f, nx, ny, nz, px, py, W, H) {
      if (f === 3) return k3(t.legs, 0.55);
      let c = VQ.cloth(prof === 'butcher' ? t.under : t.coat, f, px, py, ny, 950);
      if ((px + (hash3(px >> 1, f, 1, 951) * 2 | 0)) % 4 === 0) c = k3(c, 0.88);                                                // hanging folds
      if (ny < 0.12) return k3(prof === 'butcher' ? c : t.coat2, 0.94);
      if (ny > 0.13 && ny < 0.2 && px % 2 === 0) return k3(t.coat2, 0.86);
      if (f === 4 && Math.abs(nx - 0.5) < 0.05) return k3(t.legs, 0.62);
      if (prof === 'farmer' && f === 4 && nx > 0.62 && nx < 0.88 && ny > 0.25 && ny < 0.6) return ny > 0.54 || nx < 0.66 || nx > 0.84 || ny < 0.31 ? [92, 70, 44] : [150, 116, 72];   // a sewn-on patch
      return k3(c, 0.86 + 0.14 * ny);
    },
    belt(f, nx, ny, nz, px, py) { return f === 4 && Math.abs(nx - 0.5) < 0.08 ? (Math.abs(nx - 0.5) < 0.035 ? k3(t.belt, 0.7) : k3([206, 170, 86], 1)) : k3(t.belt, (py % 3 === 1 ? 1.05 : 0.86) + hash3(px, py, f, 960) * 0.1); },
    apron(f, nx, ny, nz, px, py, W, H) {
      const base = prof === 'smith' ? [122, 82, 50] : prof === 'butcher' ? [232, 226, 212] : t.accent;
      let c = k3(VQ.lit(base, f, ny), 0.9 + vn(px, py, 4, 970 + f) * 0.14);
      if (px === 0 || px === W - 1 || py === H - 1) return k3(c, 0.76);
      if (prof === 'smith' && f === 4) { if (vn(px, py, 2, 971) > 0.8) return [58, 42, 32]; if (hash3(px, py, 4, 972) < 0.03) return [226, 132, 52]; }     // scorch marks and a live spark or two
      if (prof === 'butcher' && f === 4 && ny < 0.72) { const s = vn(px, py * 0.6, 3, 973); if (s > 0.68) return mix3(c, [116, 80, 52], Math.min(0.7, (s - 0.62) * 5)); }                // smears
      return c;
    },
    armUp(f, nx, ny, nz, px, py) {
      if (f === 2) return k3(prof === 'butcher' ? t.coat2 : t.coat, 1);
      if (prof === 'butcher' && ny >= 0.12) return py % 4 === 0 ? VQ.cloth(t.coat2, f, px, py, ny, 980) : VQ.cloth(t.coat, f, px, py, ny, 980);
      if (prof === 'smith' && ny < 0.45) return k3(skin(f, px, py, ny), 0.96);                                                    // bare arms: the sleeves are torn off
      return ny < 0.12 ? k3(t.coat2, 0.9) : k3(VQ.cloth(t.coat, f, px, py, ny, 981), 0.94);
    },
    armLow(f, nx, ny, nz, px, py, W, H) {
      const glove = prof === 'smith';
      if (f === 3) return k3(glove ? [96, 66, 42] : t.skin, 0.72);
      if (ny < 0.32) {                                                                                                            // the hand: a thumb line and finger gaps
        const c = glove ? k3([112, 76, 46], 0.94) : k3(t.skin, 0.95);
        if (prof === 'mapmaker' && ny < 0.1 && hash3(px, py, f, 983) < 0.7) return [58, 60, 86];                                  // ink on the fingertips
        return (f === 4 || f === 5) && ny < 0.12 && px % 2 === 1 ? k3(c, 0.84) : c;
      }
      if (glove) return ny < 0.58 ? k3([96, 64, 40], ny > 0.52 ? 1.2 : 0.95) : k3(skin(f, px, py, ny), 0.96);                     // a cuffed leather glove
      if (prof === 'butcher' || prof === 'farmer') return ny > 0.86 ? k3(prof === 'butcher' ? t.under : t.coat, 0.84) : k3(skin(f, px, py, ny), 0.97);   // sleeves rolled to the elbow
      if (prof === 'builder' && ny < 0.46) return py % 2 ? [226, 218, 198] : [204, 194, 170];                                      // a wrapped wrist
      return ny < 0.42 ? k3(t.coat2, 0.95) : k3(VQ.cloth(t.coat, f, px, py, ny, 982), 0.92);
    },
    leg(f, nx, ny, nz, px, py) {
      let c = VQ.cloth(t.legs, f, px, py, ny, 990);
      if (prof === 'farmer' && f === 4 && ny > 0.42 && ny < 0.62) c = mix3(c, [124, 100, 66], 0.5);                               // muddy knees
      if ((f === 0 || f === 1) && Math.abs(nz - 0.5) < 0.09) c = k3(c, 0.84);
      return k3(c, 0.84 + 0.12 * (1 - ny));
    },
    boot(f, nx, ny, nz, px, py) {
      if (f === 3 || ny < 0.16) return k3(t.boots, 0.6);
      if (ny > 0.8) return k3(t.boots, 1.4);
      if (prof === 'farmer' && ny < 0.5 && hash3(px, py, f, 991) < 0.45) return [104, 78, 50];                                      // field mud
      return k3(t.boots, (f === 4 && py % 2 ? 1.12 : 0.96) + hash3(px, py, f, 992) * 0.12);
    },
  };
}
const VILLAGERS_V2 = {};
for (const prof of Object.keys(VQ.T)) {
  for (const [k, fn] of Object.entries(villagerV2Painters(prof))) P['vq_' + prof + '_' + k] = fn;
  const n = (k) => 'vq_' + prof + '_' + k;
  const wide = prof === 'smith' ? 0.03 : prof === 'butcher' ? 0.02 : prof === 'shepherd' ? -0.02 : 0;                               // broad smith, slight shepherd
  const deep = prof === 'butcher' ? 0.05 : prof === 'smith' ? 0.02 : 0;                                                          // the butcher's belly
  const w = 0.215 + wide, d = 0.13 + deep, a = 0.075 + (prof === 'smith' ? 0.015 : 0), sx = w + a + 0.005;
  const torso = [[-w, 0.32, -0.13, w, 0.92, d, n('top')], [-w - 0.025, 0, -0.16, w + 0.025, 0.34, d + 0.03, n('skirt')], [-w - 0.012, 0.31, -0.145, w + 0.012, 0.39, d + 0.015, n('belt')]];
  const head = [[-0.205, 0, -0.205, 0.205, 0.41, 0.205, n('head')], [-0.035, 0.11, 0.2, 0.035, 0.21, 0.255, n('nose')]];
  const prop = [], piece = [];                                                                                                  // piece: what the left hand holds while it works
  if (prof === 'farmer') {
    head.push([-0.32, 0.32, -0.33, 0.32, 0.355, 0.33, 'vqStraw'], [-0.215, 0.355, -0.215, 0.215, 0.41, 0.215, 'vqBand'], [-0.21, 0.41, -0.21, 0.21, 0.5, 0.21, 'vqStraw'], [-0.13, 0.5, -0.13, 0.13, 0.54, 0.13, 'vqStraw'],
      [0.05, 0.07, 0.2, 0.17, 0.09, 0.3, 'vqGreen']);                                                                               // a stalk between the teeth
    torso.push([-0.24, 0.86, -0.15, 0.24, 0.95, 0.15, 'vqBand'], [-0.05, 0.74, 0.13, 0.05, 0.88, 0.16, 'vqBand']);                    // a knotted neckerchief
    torso.push([0.2, 0.1, -0.08, 0.31, 0.3, 0.1, 'vqLeather'], [0.22, 0.3, -0.04, 0.28, 0.36, 0.05, 'vqGreen']);                        // a seed pouch, sprouting
    prop.push([-0.025, -0.025, -0.72, 0.025, 0.025, 0.72, 'vqWood'], [-0.12, -0.03, 0.68, 0.12, 0.03, 0.74, 'vqIron'], [-0.12, -0.16, 0.7, 0.12, -0.03, 0.73, 'vqIron']);   // the hoe
  } else if (prof === 'smith') {
    head.push([-0.215, -0.13, 0.02, 0.215, 0.13, 0.235, n('hair')], [-0.14, -0.22, 0.06, 0.14, -0.13, 0.225, n('hair')], [-0.07, 0.085, 0.234, 0.07, 0.11, 0.24, n('nose')]);        // the beard and lip
    head.push([-0.215, 0.29, -0.215, 0.215, 0.34, 0.215, 'vqLeather'], [-0.15, 0.27, 0.21, -0.03, 0.36, 0.25, 'vqIron'], [0.03, 0.27, 0.21, 0.15, 0.36, 0.25, 'vqIron']);        // goggles pushed up
    torso.push([-0.16, 0.36, 0.15, 0.16, 0.74, 0.175, n('apron')], [-0.2, -0.12, 0.17, 0.2, 0.36, 0.2, n('apron')], [-0.31, 0.12, -0.06, -0.24, 0.32, 0.02, 'vqIron']);
    prop.push([-0.025, -0.025, -0.1, 0.025, 0.025, 0.34, 'vqWood'], [-0.055, -0.13, 0.3, 0.055, 0.11, 0.42, 'vqIron']);                    // the hammer
    piece.push([-0.02, -0.02, -0.08, 0.02, 0.02, 0.42, 'vqHot']);                                                                 // a glowing bar
  } else if (prof === 'builder') {
    head.push([-0.22, 0.26, -0.22, 0.22, 0.44, 0.215, n('hat')], [-0.06, 0.16, -0.27, 0.06, 0.32, -0.2, n('hat')], [-0.21, -0.08, -0.215, 0.21, 0.28, -0.13, n('hair')], [0.205, 0.17, -0.02, 0.235, 0.2, 0.18, 'vqPencil']);  // a headscarf knotted behind, hair below it, a pencil
    torso.push([-0.3, 0.12, -0.1, -0.22, 0.33, 0.12, 'vqLeather'], [0.22, 0.14, -0.1, 0.3, 0.33, 0.1, 'vqLeather'], [0.24, 0.28, -0.04, 0.27, 0.44, 0, 'vqWood'], [0.235, 0.28, 0.03, 0.275, 0.4, 0.06, 'vqIron']);  // tool pouches
    torso.push([-0.17, 0.4, -0.2, 0.17, 0.46, -0.13, 'vqRope'], [-0.14, 0.46, -0.19, 0.14, 0.6, -0.13, 'vqRope']);                       // a coil of rope on the back
    prop.push([-0.022, -0.022, -0.09, 0.022, 0.022, 0.3, 'vqWood'], [-0.07, -0.12, 0.26, 0.07, 0.12, 0.4, 'vqWood']);                      // the mallet
    piece.push([-0.02, -0.02, -0.06, 0.02, 0.02, 0.3, 'vqPencil']);                                                                // a peg to drive
  } else if (prof === 'shepherd') {
    head.push([-0.235, 0.0, -0.235, 0.235, 0.46, -0.06, n('hat')], [-0.235, 0.36, -0.06, 0.235, 0.46, 0.18, n('hat')], [-0.235, 0.06, -0.06, -0.2, 0.36, 0.1, n('hat')], [0.2, 0.06, -0.06, 0.235, 0.36, 0.1, n('hat')],
      [0.1, -0.3, 0.1, 0.19, 0.08, 0.19, n('hair')], [0.105, -0.22, 0.095, 0.185, -0.18, 0.195, 'vqBand']);                               // a hood, and a tied braid over the shoulder
    torso.push([-0.25, 0.76, -0.18, 0.25, 0.95, 0.17, 'vqFleece'], [-0.24, 0.42, -0.17, 0.24, 0.76, -0.12, n('hat')]);                   // a fleece collar over a short cloak
    torso.push([-0.3, 0.08, -0.08, -0.2, 0.28, 0.12, 'vqFleece']);                                                                    // a bag of wool
    prop.push([-0.022, -0.022, -0.95, 0.022, 0.022, 0.86, 'vqWood'], [-0.022, 0.022, 0.82, 0.022, 0.2, 0.86, 'vqWood'], [-0.022, 0.16, 0.66, 0.022, 0.2, 0.82, 'vqWood']);          // the crook
  } else if (prof === 'mapmaker') {
    head.push([-0.235, 0.34, -0.25, 0.235, 0.44, 0.215, n('hat')], [-0.19, 0.44, -0.23, 0.215, 0.5, 0.15, n('hat')], [-0.04, 0.5, -0.09, 0.0, 0.525, -0.05, 'vqBand'],
      [-0.215, 0.02, -0.215, 0.215, 0.34, -0.12, n('hair')], [-0.235, 0.17, -0.06, -0.205, 0.2, 0.17, 'vqPencil']);                    // a soft cap worn to one side, a pencil behind the ear
    torso.push([-0.08, 0.2, -0.27, 0.08, 1.0, -0.13, 'vqCase'], [0.2, 0.08, -0.08, 0.3, 0.28, 0.1, 'vqLeather'], [0.225, 0.28, -0.03, 0.275, 0.33, 0.03, 'vqIron']);   // the map case, an ink bottle in a pouch
    prop.push([-0.012, -0.012, -0.13, 0.012, 0.012, 0.06, 'vqFeather'], [-0.008, -0.035, 0.02, 0.008, 0.035, 0.24, 'vqFeather']);       // the pen
    piece.push([-0.2, -0.36, 0.05, 0.2, 0.12, 0.075, 'vqMap']);                                                                        // the board it's drawn on
  } else {
    head.push([-0.22, 0.33, -0.22, 0.22, 0.45, 0.22, 'vqWhite'], [-0.24, 0.45, -0.24, 0.24, 0.55, 0.2, 'vqWhite']);                      // a cook's cap
    head.push([-0.13, 0.075, 0.2, 0.13, 0.115, 0.232, n('hair')], [-0.17, 0.05, 0.2, -0.12, 0.1, 0.228, n('hair')], [0.12, 0.05, 0.2, 0.17, 0.1, 0.228, n('hair')]);           // a moustache with drooping ends
    torso.push([-0.15, 0.38, 0.18, 0.15, 0.8, 0.2, n('apron')], [-0.21, -0.1, 0.21, 0.21, 0.38, 0.235, n('apron')], [0.24, 0.08, -0.05, 0.27, 0.32, 0.01, 'vqIron']);
    prop.push([-0.022, -0.022, -0.09, 0.022, 0.022, 0.12, 'vqWood'], [-0.012, -0.12, 0.12, 0.012, 0.06, 0.38, 'vqIron']);                  // the cleaver
    piece.push([-0.022, -0.022, -0.08, 0.022, 0.022, 0.08, 'vqWood'], [-0.01, -0.01, 0.08, 0.01, 0.01, 0.4, 'vqIron']);              // the steel it's honed on
  }
  const elbow = -0.29, bot = -0.62, tuck = 0.03, i = 0.004;
  VILLAGERS_V2['villager_' + prof + '_v2'] = [
    { pivot: [0.1, 0.45, 0], tag: 'legL', boxes: [[-0.085, -0.28, -0.085, 0.085, 0, 0.085, n('leg')], [-0.095, -0.45, -0.095, 0.095, -0.24, 0.13, n('boot')]] },
    { pivot: [-0.1, 0.45, 0], tag: 'legR', boxes: [[-0.085, -0.28, -0.085, 0.085, 0, 0.085, n('leg')], [-0.095, -0.45, -0.095, 0.095, -0.24, 0.13, n('boot')]] },
    { pivot: [0, 0.4, 0], tag: 'torso', boxes: torso },
    { pivot: [0, 1.32, 0], tag: 'head', boxes: head },
    { pivot: [sx, 1.24, 0], tag: 'armL', boxes: [[-a, elbow, -a, a, 0.05, a, n('armUp')]] },
    { pivot: [sx, 1.24 + elbow, 0], tag: 'foreL', parent: 'armL', boxes: [[-a + i, bot - elbow, -a + i, a - i, tuck, a - i, n('armLow')]] },
    { pivot: [-sx, 1.24, 0], tag: 'armR', boxes: [[-a, elbow, -a, a, 0.05, a, n('armUp')]] },
    { pivot: [-sx, 1.24 + elbow, 0], tag: 'foreR', parent: 'armR', boxes: [[-a + i, bot - elbow, -a + i, a - i, tuck, a - i, n('armLow')]] },
    { pivot: [-sx, 1.24 + bot + 0.06, 0], tag: 'prop', parent: 'foreR', boxes: prop },
    ...(piece.length ? [{ pivot: [sx, 1.24 + bot + 0.06, 0], tag: 'piece', parent: 'foreL', boxes: piece }] : []),
  ];
}
// ── the player's extras (Godot only): what sticks out of the body's plain outline. Each box hangs off a part (in that
// part's own space) and is drawn with the armour, so armour worn over it takes its place ("under": 0 helmet, 1 chestplate,
// 2 leggings, 3 boots). The body's own boxes, and so its outline, stay exactly as they are.
const PLAYER_EXTRAS = [
  // a cowlick lifting the hair at the crown
  { tag: 'head', under: [0], box: [-0.1, 0.46, -0.16, 0.08, 0.5, 0.04, 'pxTuft'] },
  // a leather pouch on the belt at the left hip, its flap buckled
  { tag: 'torso', under: [1, 2], box: [0.1, 0.0, 0.11, 0.2, 0.13, 0.16, 'pxPouch'] },
  // the shirt sleeves' roll, standing proud just above each elbow
  { tag: 'armL', under: [1], box: [-0.112, -0.29, -0.112, 0.112, -0.235, 0.112, 'pxRoll'] },
  { tag: 'armR', under: [1], box: [-0.112, -0.29, -0.112, 0.112, -0.235, 0.112, 'pxRoll'] },
  // the boots' folded-down cuffs
  { tag: 'shinL', under: [3], box: [-0.116, -0.165, -0.116, 0.116, -0.11, 0.116, 'pxCuff'] },
  { tag: 'shinR', under: [3], box: [-0.116, -0.165, -0.116, 0.116, -0.11, 0.116, 'pxCuff'] },
];
Object.assign(P, {
  pxLock(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return k3(C.hair, 0.6);
    if (f === 4 && ny < 0.3 && (px % 2 === 1 || ny < 0.12)) return HOLE;                    // the lock ends in strands
    return k3(C.hair, (0.82 + ((px * 5 + (py >> 1)) % 4) * 0.05) * (f === 2 ? 1.04 : 0.86 + 0.14 * ny));
  },
  pxTuft(f, nx, ny, nz, px, py, W, H) {
    if (f === 3) return k3(C.hair, 0.6);
    if (f !== 2 && ny > 0.5 && (nx < 0.15 || nx > 0.85 || nz < 0.15 || nz > 0.85)) return HOLE;   // rounded off at the ends
    return k3(C.hair, (0.86 + ((px * 3 + py) % 3) * 0.05) * (f === 2 ? 1.06 : 0.9));
  },
  pxPouch(f, nx, ny, nz, px, py, W, H) {
    const lea = [112, 74, 42];
    if (f === 3) return k3(lea, 0.6);
    if (f === 4 && ny > 0.5) {                                                              // the flap, a shade darker, with a brass stud
      if (Math.abs(nx - 0.5) < 0.17 && Math.abs(ny - 0.6) < 0.1) return k3(C.buckle, 1.0);
      return k3(lea, ny > 0.92 ? 0.95 : 0.78);
    }
    if (f === 4 && ny > 0.44) return k3(lea, 0.6);                                          // the flap's shadow
    const stitch = (f === 4 || f === 5) && (nx < 0.12 || nx > 0.88) && py % 2 === 0;
    return pLit(k3(lea, (stitch ? 1.15 : 0.92) + hash3(px, py, f, 801) * 0.08), f, ny);
  },
  pxRoll(f, nx, ny, nz, px, py, W, H) {
    if (f === 2 || f === 3) return HOLE;                                                     // a ring: the arm shows through top and bottom
    return k3(C.shirt, ny > 0.55 ? 1.02 : ny > 0.3 ? 0.86 : 0.74);                          // folded cloth, lit on top
  },
  pxCuff(f, nx, ny, nz, px, py, W, H) {
    if (f === 2 || f === 3) return HOLE;
    const c = mix3(C.boots, [150, 112, 76], 0.45);                                           // the lining folded out, lighter than the boot
    return k3(c, ny > 0.6 ? 1.05 : ny < 0.25 ? 0.7 : 0.9 + hash3(px, py, f, 802) * 0.08);
  },
});
const LATER_MODELS = {
  // facing +z; knuckles near the ground, about 3.6 to the top of the hump
  warden: [
    { pivot: [0.44, 1.2, -0.1], tag: 'legL', boxes: [[-0.3, -1.2, -0.3, 0.3, 0, 0.3, 'mwLeg'], [-0.36, -1.2, -0.24, 0.36, -0.95, 0.46, 'mwLeg']] },
    { pivot: [-0.44, 1.2, -0.1], tag: 'legR', boxes: [[-0.3, -1.2, -0.3, 0.3, 0, 0.3, 'mwLeg'], [-0.36, -1.2, -0.24, 0.36, -0.95, 0.46, 'mwLeg']] },
    { pivot: [0, 1.1, 0], tag: 'torso', boxes: [[-0.82, 0.1, -0.58, 0.82, 1.5, 0.58, 'mwCoat'], [-0.9, -0.1, -0.64, 0.9, 0.42, 0.64, 'mwCoat'],
      [-0.96, 1.2, -0.7, 0.96, 2.3, 0.7, 'mwStone'], [-0.6, 2.3, -0.5, 0.6, 2.5, 0.3, 'mwStone']] },
    // the lantern hangs from a hooked spine over its brow, in front of its face: head and lantern stay above the water
    // when it floats (2.7 of its 4 blocks under)
    { pivot: [0, 3.0, 0.62], tag: 'head', boxes: [[-0.46, -0.38, 0, 0.46, 0.34, 0.8, 'mwHead'], [-0.42, -0.62, 0.06, 0.42, -0.38, 0.84, 'mwJaw'],
      [-0.05, 0.34, 0.5, 0.05, 0.62, 0.6, 'mwClaw'], [-0.05, 0.54, 0.6, 0.05, 0.62, 0.92, 'mwClaw']] },
    { pivot: [0, 3.6, 1.5], tag: 'lantern', boxes: [[-0.03, -0.24, -0.03, 0.03, 0, 0.03, 'mwChain'], [-0.17, -0.58, -0.17, 0.17, -0.22, 0.17, 'mwLantern']] },
    { pivot: [1.08, 3.0, 0.2], tag: 'armL', boxes: [[-0.26, -1.5, -0.26, 0.26, 0.1, 0.26, 'mwArm'], [-0.32, -2.5, -0.3, 0.32, -1.44, 0.34, 'mwHand'],
      [-0.28, -2.78, 0, 0.28, -2.5, 0.32, 'mwClaw']] },
    { pivot: [-1.08, 3.0, 0.2], tag: 'armR', boxes: [[-0.26, -1.5, -0.26, 0.26, 0.1, 0.26, 'mwArm'], [-0.32, -2.5, -0.3, 0.32, -1.44, 0.34, 'mwHand'],
      [-0.28, -2.78, 0, 0.28, -2.5, 0.32, 'mwClaw']] },
  ],
};

// ── the farm animals, quality pass (Dec 24): "<name>_v2" models (Godot only; the web keeps the ones above) ──
// Painted after everything else, so no older patch moves. Their painters know where on the ANIMAL a texel is (x, y, z in
// blocks, feet at 0), not only where on its box, so a coat's patches and shading run on across body, neck and legs.
//   paint(f, at, px, py, W, H, n): f the face, at [x, y, z], px/py/W/H the texel on its face, n [nx, ny, nz] in the box
const FARM = (() => {
  // smooth 3D value noise, 0..1
  const vn3 = (x, y, z, sc, seed) => {
    const g = [x / sc, y / sc, z / sc], i = g.map(Math.floor), t = g.map((v, k) => { const d = v - i[k]; return d * d * (3 - 2 * d); });
    const h = (a, b, c) => hash3(i[0] + a, i[1] + b, i[2] + c, seed);
    const l = (b, c) => lerp(h(0, b, c), h(1, b, c), t[0]);
    return lerp(lerp(l(0, 0), l(1, 0), t[1]), lerp(l(0, 1), l(1, 1), t[1]), t[2]);
  };
  // how far a point is from a blob's edge: under 1 is inside; the noise makes the edge ragged
  const blob = (at, c, rad, wob) => Math.hypot((at[0] - c[0]) / rad[0], (at[1] - c[1]) / rad[1], (at[2] - c[2]) / rad[2]) + wob;
  // baked light: the sky above, the ground's shade below
  const lit = (f, y, lo, hi) => f === 2 ? 1.08 : f === 3 ? 0.66 : 0.82 + 0.24 * clamp((y - lo) / (hi - lo), 0, 1);
  // short fur: little strokes that lie downward, and soft clumps
  const fur = (f, px, py, at, seed) => 1 + (hash3(px, (py + (px % 2) * 2) >> 2, f, seed) - 0.5) * 0.13 + (hash3(px, py, f, seed + 1) - 0.5) * 0.05 + (vn3(at[0], at[1], at[2], 0.16, seed + 2) - 0.5) * 0.16;
  const mapAt = (rows, px, py, W, H) => { const w = rows[0].length, h = rows.length; return rows[Math.min(h - 1, Math.floor(py * h / H))][Math.min(w - 1, Math.floor(px * w / W))]; };
  return { vn3, blob, lit, fur, mapAt };
})();
const COW = (() => {
  const { vn3, blob, lit, fur, mapAt } = FARM;
  const RUST = [134, 78, 44], DARK = [84, 47, 29], CREAM = [234, 222, 198], PINK = [224, 164, 152], HOOF = [66, 54, 47], MUD = [92, 72, 50];
  const PATCHES = [[[0.38, 1.1, 0.0], [0.3, 0.13, 0.2]], [[0.38, 0.84, -0.12], [0.3, 0.09, 0.13]], [[0.38, 1.0, -0.33], [0.3, 0.12, 0.08]],
    [[-0.38, 1.0, -0.22], [0.3, 0.15, 0.13]], [[-0.38, 0.84, 0.0], [0.3, 0.08, 0.1]], [[-0.36, 1.12, 0.3], [0.24, 0.13, 0.13]],
    [[0.06, 1.24, -0.46], [0.2, 0.14, 0.14]], [[0.36, 0.86, 0.36], [0.2, 0.12, 0.09]]];
  const coat = (f, at, px, py, lo = 0.6, hi = 1.25, belly = true) => {
    const wob = (vn3(at[0], at[1], at[2], 0.1, 401) - 0.5) * 1.15, k = lit(f, at[1], lo, hi) * fur(f, px, py, at, 410);
    let d = 9; for (const [c, rad] of PATCHES) d = Math.min(d, blob(at, c, rad, wob));
    // a pale belly and brisket
    if (belly) d = Math.min(d, 1 + (at[1] - (Math.abs(at[2]) < 0.44 ? 0.75 : 0.66)) * 4 + wob * 1.1);
    if (d < 1) return k3(mix3(CREAM, [206, 184, 152], d > 0.86 ? 0.5 : 0), k);
    return k3(mix3(RUST, DARK, d < 1.16 ? 0.45 : clamp(0.16 + (vn3(at[0], at[1], at[2], 0.3, 420) - 0.5) * 0.9, 0, 0.6)), k);
  };
  const FACE = [
    'rrrrrrrrrrrrr',
    'rlrrrrrrrrrlr',
    'rrrrrrwrrrrrr',
    'kkkrrrwrrrkkk',
    'egerrwwwrrege',
    'eeedrwwwrdeee',
    'lrrrwwwwwrrrl',
    'rrrwwwwwwwrrr',
  ];
  const NOSE = ['cccppppccc', 'pnnppppnnp', 'pnNppppNnp', 'ppppPPpppp', 'PPPPPPPPPP', 'mmmmmmmmmm'];
  return {
    body: (f, at, px, py) => coat(f, at, px, py),
    // the neck: darker, with a lighter ridge of longer hair on top and folds underneath
    neck: (f, at, px, py) => { const c = coat(f, at, px, py, 0.7, 1.3); return k3(c, f === 2 ? 0.94 : (Math.floor(at[2] * 20) % 3 === 0 && at[1] < 1.0 ? 0.88 : 1)); },
    dewlap: (f, at, px, py) => k3(mix3(CREAM, RUST, clamp((at[1] - 0.72) * 5, 0, 1)), lit(f, at[1], 0.5, 1.1) * fur(f, px, py, at, 430)),
    // the haunch or shoulder at the top of the leg, darker toward the knee
    thigh: (f, at, px, py) => k3(coat(f, at, px, py, 0.3, 1.0, false), 0.86 + 0.16 * clamp((at[1] - 0.3) / 0.4, 0, 1)),
    // the shin: a dark knee, a ragged pale sock, a little mud
    shin: (f, at, px, py) => {
      const edge = 0.25 + (hash3(px, 3, f, 441) - 0.5) * 0.1, k = lit(f, at[1], 0.0, 0.7) * fur(f, px, py, at, 440) * (f === 5 ? 0.94 : 1);
      const c = at[1] < edge ? CREAM : mix3(RUST, DARK, at[1] > 0.3 ? 0.55 : 0.3);
      return k3(vn3(at[0], at[1], at[2], 0.07, 442) > 0.6 + at[1] * 1.6 ? mix3(c, MUD, 0.7) : c, k);
    },
    hoof: (f, at, px, py, W, H, n) => f === 4 && Math.abs(px + 0.5 - W / 2) < 0.6 ? [34, 27, 24] : k3(HOOF, (0.8 + n[1] * 0.4) * (0.94 + hash3(px, py, f, 445) * 0.12)),
    skull: (f, at, px, py, W, H, n) => {
      const k = lit(f, at[1], 0.85, 1.4) * fur(f, px, py, at, 450);
      if (f === 4 && py < 8) {
        const ch = mapAt(FACE, px, Math.min(7, py), W, 8);
        if (ch === 'e') return [22, 15, 14]; if (ch === 'g') return [232, 232, 238]; if (ch === 'k') return k3(DARK, 0.62);
        if (ch === 'w') return k3(CREAM, k); if (ch === 'l') return k3(mix3(RUST, [190, 130, 82], 0.5), k); if (ch === 'd') return k3(DARK, k);
      }
      if (f === 0 || f === 1) {
        // the eyes sit on the corners, so they show from the side as well; a lid above, a soft fold below
        if (n[2] > 0.8 && py === 3) return k3(DARK, 0.62);
        if (n[2] > 0.8 && (py === 4 || py === 5)) return [22, 15, 14];
        if (n[2] > 0.66 && py >= 3 && py <= 6) return k3(DARK, k);
        if (Math.hypot((n[2] - 0.3) * 1.1, n[1] - 0.3) < 0.3) return k3(mix3(RUST, [176, 116, 72], 0.4), k);   // the cheek
      }
      return k3(mix3(RUST, DARK, f === 5 ? 0.4 : 0.18), k);
    },
    nose: (f, at, px, py, W, H, n) => {
      const k = lit(f, at[1], 0.9, 1.14) * (0.96 + hash3(px, py, f, 455) * 0.08);
      if (f === 4) { const ch = mapAt(NOSE, px, py, W, H);
        if (ch === 'n') return [70, 42, 42]; if (ch === 'N') return [112, 72, 68]; if (ch === 'm') return [120, 82, 76];
        if (ch === 'P') return k3(mix3(PINK, [186, 128, 120], 0.6), k); if (ch === 'c') return k3(CREAM, k); return k3(PINK, k); }
      if (f === 3) return [120, 82, 76];
      if (f < 2 && py === H - 1) return [120, 82, 76];                                  // the line of the mouth
      return k3(mix3(CREAM, PINK, clamp(n[2] * 1.4 - 0.1 + (hash3(px, py, f, 456) - 0.5) * 0.3, 0, 1)), k);
    },
    jaw: (f, at, px, py, W, H, n) => f === 2 ? (n[2] > 0.72 && py < 2 ? [226, 216, 196] : [150, 92, 88]) : k3(mix3(CREAM, PINK, n[2] > 0.7 ? 0.7 : 0.15), (f === 3 ? 0.7 : 0.88) * fur(f, px, py, at, 460)),
    // a shaggy fringe: strands of their own shade, ragged at the ends
    fringe: (f, at, px, py, W, H) => {
      if ((f === 4 || f === 5) && py >= H - 1 - (hash3(px, 1, 9, 466) > 0.45 ? 1 : 0) && hash3(px, 2, 9, 466) > 0.4) return HOLE;
      return k3(mix3([158, 98, 56], mix3(RUST, DARK, 0.35), hash3(px, 5, f, 465)), (0.86 + hash3(px, py >> 1, f, 467) * 0.22) * (f === 2 ? 1.08 : 1));
    },
    horn: (f, at, px, py) => { const t = clamp((at[1] - 1.26) / 0.26, 0, 1); return k3(mix3([226, 214, 186], [84, 70, 60], t * t), (0.92 + hash3(px, py, f, 470) * 0.1) * ((Math.floor(at[1] * 32) % 3) ? 1 : 0.93)); },
    ear: (f, at, px, py, W, H, n) => f === 4 && n[1] > 0.12 && n[1] < 0.88 && Math.abs(n[0] - 0.5) < 0.36 ? k3(PINK, 0.86 + n[1] * 0.12) : k3(f === 3 ? CREAM : mix3(RUST, DARK, 0.35), fur(f, px, py, at, 475)),
    udder: (f, at, px, py) => k3(PINK, (f === 3 ? 0.8 : 0.9) + hash3(px, py, f, 480) * 0.08),
    tail: (f, at, px, py) => k3(mix3(RUST, DARK, 0.3), (0.8 + 0.25 * clamp((at[1] - 0.7) / 0.5, 0, 1)) * fur(f, px, py, at, 485)),
    tuft: (f, at, px, py, W, H) => (f !== 2 && py === H - 1 && hash3(px, 1, f, 488) > 0.55) ? HOLE : k3([58, 38, 27], 0.8 + hash3(px, py >> 1, f, 487) * 0.4),
  };
})();
const SHEEP = (() => {
  const { vn3, lit, fur, mapAt } = FARM;
  const WOOL = [242, 234, 216], DEEP = [176, 154, 130], FACE = [78, 66, 62], SKIN = [226, 196, 178], HOOF = [40, 34, 32];
  // wool in tufts: each texel belongs to the nearest of a scatter of curl centres; a tuft is bright on top, dark where it
  // meets the next, with a turn of the curl inside
  const wool = (f, at, px, py, lo = 0.5, hi = 1.15) => {
    const G = 0.125, i = at.map((v) => Math.floor(v / G)); let d1 = 9, d2 = 9, best = null;
    for (let a = -1; a < 2; a++) for (let b = -1; b < 2; b++) for (let c = -1; c < 2; c++) {
      const g = [i[0] + a, i[1] + b, i[2] + c], h = (k) => (hash3(g[0], g[1], g[2], 500 + k) * 0.8 + 0.1);
      const q = [(g[0] + h(0)) * G, (g[1] + h(1)) * G, (g[2] + h(2)) * G], d = Math.hypot(at[0] - q[0], at[1] - q[1], at[2] - q[2]) / G;
      if (d < d1) { d2 = d1; d1 = d; best = [q, h(3)]; } else if (d < d2) d2 = d;
    }
    const rim = clamp((d2 - d1) * 2.6, 0, 1), above = clamp((at[1] - best[0][1]) / G + 0.5, 0, 1);
    const turn = Math.sin(d1 * 9 + best[1] * 6) * 0.05;
    const dirt = clamp((0.56 - at[1]) * 1.6 + (vn3(at[0], at[1], at[2], 0.2, 510) - 0.5) * 0.5, 0, 0.45);
    const c = mix3(mix3(DEEP, WOOL, 0.35 + 0.65 * rim), [166, 142, 108], dirt);
    if (hash3(px, py, f, 511) > 0.997) return [116, 128, 62];                          // a bit of grass caught in it
    return k3(c, lit(f, at[1], lo, hi) * (0.9 + above * 0.13 + turn) * (0.97 + best[1] * 0.06));
  };
  const face = (f, at, px, py, k = 1) => k3(mix3(FACE, [44, 37, 36], (vn3(at[0], at[1], at[2], 0.12, 520) - 0.3) * 0.7), lit(f, at[1], 0.8, 1.25) * fur(f, px, py, at, 521) * k);
  const FRONT = ['ffffffffff', 'ffffffffff', 'llllffllll', 'lwpfllfpwl', 'lapfllfpal', 'fllfllfllf', 'ffffllffff', 'ffffllffff', 'ffffffffff', 'ffffffffff', 'ffffffffff'];
  const NOSE = ['fllllf', 'nnppnn', 'fNppNf', 'mmmmmm'];
  return {
    wool, cuff: (f, at, px, py) => wool(f, at, px, py, 0.2, 0.7), body: (f, at, px, py) => {
      // shorn: pink-cream skin with the shears' tracks along it and a little stubble
      const track = Math.floor(at[1] * 32 + Math.sin(at[2] * 9) * 1.2) % 4 === 0 ? 0.93 : 1;
      return k3(mix3(SKIN, [240, 226, 208], vn3(at[0], at[1], at[2], 0.1, 530) * 0.8), lit(f, at[1], 0.5, 1.05) * track * (0.95 + hash3(px, py, f, 531) * 0.08));
    },
    neck: (f, at, px, py, W, H, n) => { const t = clamp((n[2] - 0.55) * 4 + (hash3(px, py, f, 532) - 0.5) * 0.6, 0, 1); return mix3(SHEEP.body(f, at, px, py), face(f, at, px, py), t); },
    skull: (f, at, px, py, W, H, n) => {
      if (f === 4) { const ch = mapAt(FRONT, px, py, W, H);
        if (ch === 'a') return [206, 148, 62]; if (ch === 'w') return [244, 214, 150]; if (ch === 'p') return [16, 13, 13]; if (ch === 'l') return face(f, at, px, py, 1.4); }
      if (f < 2 && n[2] > 0.75 && (py === 3 || py === 4)) return n[2] > 0.88 ? [206, 148, 62] : [16, 13, 13];   // the eyes, from the side, in a paler ring
      if (f < 2 && n[2] > 0.62 && py >= 2 && py <= 5) return face(f, at, px, py, 1.4);
      return face(f, at, px, py);
    },
    nose: (f, at, px, py, W, H) => {
      if (f === 4) { const ch = mapAt(NOSE, px, py, W, H);
        if (ch === 'n') return [26, 20, 20]; if (ch === 'N') return [48, 36, 36]; if (ch === 'm') return [36, 28, 28]; if (ch === 'p') return [150, 112, 106]; if (ch === 'l') return face(f, at, px, py, 1.3); }
      if (f < 2 && py === H - 1) return [36, 28, 28];
      return face(f, at, px, py, 1.12);
    },
    jaw: (f, at, px, py, W, H, n) => f === 2 ? (n[2] > 0.7 && py < 2 ? [226, 216, 196] : [150, 92, 92]) : face(f, at, px, py, 1.1),
    ear: (f, at, px, py, W, H, n) => f === 4 && n[1] > 0.15 && n[1] < 0.85 && Math.abs(n[0] - 0.5) < 0.38 ? k3([176, 128, 120], 0.86 + n[1] * 0.14) : face(f, at, px, py),
    thigh: (f, at, px, py) => at[1] < 0.4 + (hash3(px, 4, f, 533) - 0.5) * 0.08 ? SHEEP.shin(f, at, px, py) : k3(SHEEP.body(f, at, px, py), 0.94),
    shin: (f, at, px, py) => k3(face(f, [at[0], at[1] + 0.7, at[2]], px, py), at[1] > 0.24 ? 1.12 : 1),
    hoof: (f, at, px, py, W, H, n) => f === 4 && Math.abs(px + 0.5 - W / 2) < 0.6 ? [18, 15, 15] : k3(HOOF, 0.85 + n[1] * 0.4),
  };
})();
const PIG = (() => {
  const { vn3, blob, lit, fur, mapAt } = FARM;
  const PINK = [232, 174, 158], WARM = [208, 136, 120], SPOT = [70, 54, 54], MUD = [112, 82, 56], SNOUT = [226, 134, 130], HOOF = [82, 62, 56];
  const SPOTS = [[[0.34, 0.7, -0.24], [0.2, 0.13, 0.13]], [[-0.34, 0.62, 0.08], [0.2, 0.12, 0.15]], [[0.1, 0.9, 0.12], [0.13, 0.1, 0.11]], [[-0.16, 0.86, -0.4], [0.14, 0.12, 0.12]], [[0.34, 0.54, 0.24], [0.15, 0.06, 0.06]], [[0.18, 0.86, 0.62], [0.1, 0.12, 0.1]]];
  const hide = (f, at, px, py, lo = 0.28, hi = 0.92) => {
    const wob = (vn3(at[0], at[1], at[2], 0.09, 601) - 0.5) * 0.6, k = lit(f, at[1], lo, hi) * fur(f, px, py, at, 610);
    let d = 9; for (const [c, rad] of SPOTS) d = Math.min(d, blob(at, c, rad, wob));
    let c = d < 1 ? SPOT : mix3(PINK, WARM, d < 1.2 ? 0.6 : clamp(vn3(at[0], at[1], at[2], 0.22, 620) * 0.9 - 0.2, 0, 0.6));
    // mud: splashed up from the ground
    const m = clamp((0.4 - at[1]) * 3.2 + (vn3(at[0], at[1], at[2], 0.07, 630) - 0.45) * 1.5, 0, 0.85);
    c = mix3(c, MUD, m > 0.3 ? m : 0);
    if (hash3(px, py, f, 640) > 0.975) c = k3(c, 0.88);                                 // bristles
    return k3(c, k);
  };
  const FRONT = ['fffffffffffff', 'fffffffffffff', 'fkkfffffffkkf', 'kgekfffffkegk', 'keekfwfwfkeek', 'fwwfffwfffwwf', 'ffffffwffffff', 'wfffffffffffw', 'wwfffffffffww', 'wwfffffffffww', 'fwwfffffffwwf', 'fffffffffffff', 'fffffffffffff'];
  const NOSE = ['.pppppp.', 'pppppppp', 'pnnppnnp', 'pnNppNnp', 'pnNppNnp', 'pppppppp', '.PPPPPP.'];
  return {
    body: (f, at, px, py) => hide(f, at, px, py),
    // the ridge of the back: longer, darker bristles
    ridge: (f, at, px, py, W, H) => (f !== 2 && f !== 3 && py < H - 1 && hash3(px, 1, f, 650) > 0.55) ? HOLE : k3(mix3(WARM, SPOT, 0.35), 0.8 + hash3(px, py, f, 651) * 0.3),
    skull: (f, at, px, py, W, H, n) => {
      const c = hide(f, at, px, py, 0.4, 0.9);
      if (f === 4) { const ch = mapAt(FRONT, px, py, W, H);
        if (ch === 'e') return [30, 20, 22]; if (ch === 'g') return [240, 238, 240]; if (ch === 'k') return k3(WARM, 0.74); if (ch === 'w') return k3(c, 0.86); if (ch === 'b') return k3(WARM, 0.8); }
      return c;
    },
    nose: (f, at, px, py, W, H) => (f < 2 && py === H - 2) ? [124, 72, 70] : k3(mix3(hide(f, at, px, py, 0.4, 0.8), SNOUT, 0.55), (f === 2 && py % 3 === 0) ? 0.86 : 1),     // creases across the snout
    disc: (f, at, px, py, W, H) => {
      if (f === 4) { const ch = mapAt(NOSE, px, py, W, H);
        if (ch === '.') return k3(SNOUT, 0.78); if (ch === 'n') return [70, 34, 38]; if (ch === 'N') return [104, 54, 56]; if (ch === 'P') return k3(SNOUT, 0.8);
        return k3(mix3(SNOUT, [250, 190, 184], py < 2 ? 0.45 : 0.1), 0.98 + hash3(px, py, f, 660) * 0.06); }
      return k3(SNOUT, f === 2 ? 1.02 : f === 3 ? 0.66 : 0.84);
    },
    jaw: (f, at, px, py, W, H, n) => f === 2 ? (n[2] > 0.72 && py < 2 ? [228, 216, 196] : [158, 88, 88]) : k3(hide(f, at, px, py, 0.4, 0.8), 0.9),
    ear: (f, at, px, py, W, H, n) => f === 4 && n[1] < 0.8 && Math.abs(n[0] - 0.5) < 0.36 ? k3([206, 118, 116], 0.86 + n[1] * 0.16) : k3(hide(f, at, px, py, 0.5, 1.0), 0.95),
    thigh: (f, at, px, py) => k3(hide(f, at, px, py, 0.1, 0.7), 0.97),
    shin: (f, at, px, py) => k3(hide(f, at, px, py, 0, 0.4), 0.95),
    hoof: (f, at, px, py, W, H, n) => f === 4 && Math.abs(px + 0.5 - W / 2) < 0.6 ? [40, 30, 28] : k3(HOOF, 0.8 + n[1] * 0.4),
    tail: (f, at, px, py) => k3(mix3(PINK, WARM, 0.4), 0.85 + hash3(px, py, f, 670) * 0.15),
  };
})();
// the Mossling, your companion: a badger's striped face with big amber eyes, tall ears, a garden growing on its back
const MOSS = (() => {
  const { vn3, lit, fur, mapAt } = FARM;
  const FUR = [146, 110, 80], DARK = [98, 72, 54], CREAM = [230, 208, 170], AMBER = [240, 172, 48], LEAF = [122, 176, 66];
  const coat = (f, at, px, py, lo = 0.12, hi = 0.6) => {
    const d = clamp((at[1] - 0.2) * -9 + (vn3(at[0], at[1], at[2], 0.08, 701) - 0.5) * 1.4, 0, 1);    // a pale belly, ragged where it meets the fur
    return k3(mix3(mix3(FUR, DARK, clamp(vn3(at[0], at[1], at[2], 0.14, 702) * 1.3 - 0.45, 0, 0.8)), CREAM, d * 0.85), lit(f, at[1], lo, hi) * fur(f, px, py, at, 703));
  };
  // moss: small cushions, bright on top and dark between, with a few dewy tips
  const moss = (f, at, px, py) => {
    const a = vn3(at[0], at[1], at[2], 0.055, 710), b = vn3(at[0], at[1], at[2], 0.17, 711), h = hash3(px, py, f, 712);
    let c = mix3([54, 86, 38], [126, 172, 70], clamp(a * 0.95 + b * 0.35 - 0.12, 0, 1));
    if (h > 0.96) c = [182, 212, 112]; else if (h < 0.04) c = [40, 66, 32];
    return k3(c, lit(f, at[1], 0.35, 0.6));
  };
  const FACE = ['dfffssssfffd', 'fdaadssdaadf', 'fageassageaf', 'faeeassaeeaf', 'ffaafssfaaff', 'llfffssfffll', 'llfffssfffll', 'lllfssssflll', 'lllfssssflll', 'llllssssllll'];
  return {
    body: (f, at, px, py) => coat(f, at, px, py), neck: (f, at, px, py) => coat(f, at, px, py), thigh: (f, at, px, py) => k3(coat(f, [at[0], at[1] + 0.12, at[2]], px, py), 0.95),
    moss, fringe: (f, at, px, py, W, H) => (f !== 2 && f !== 3 && py >= H - 1 - Math.floor(hash3(px >> 1, 1, f, 715) * 3)) || (f === 3) ? HOLE : k3(moss(f, at, px, py), 1 - 0.18 * py / H),
    skull: (f, at, px, py, W, H, n) => {
      const c = coat(f, [at[0], at[1] + 0.1, at[2]], px, py, 0.3, 0.7);
      if (f === 4) { const ch = mapAt(FACE, px, py, W, H);
        if (ch === 'g') return [255, 250, 236]; if (ch === 'a') return k3(AMBER, py > H * 0.45 ? 0.86 : 1.02); if (ch === 'e' || ch === 'E') return [26, 18, 16];
        if (ch === 's') return k3(CREAM, 0.94 + hash3(px, py, f, 720) * 0.08); if (ch === 'd') return k3(DARK, 0.82); if (ch === 'l') return k3(mix3(FUR, CREAM, 0.6), 0.95); }
      if (f === 2 && Math.abs(n[0] - 0.5) < 0.17) return k3(CREAM, 0.95);
      // the badger's dark band runs from the eye back to the ear
      if (f < 2 && n[1] > 0.42 && n[1] < 0.78) return k3(DARK, 0.86 + hash3(px, py, f, 721) * 0.14);
      return c;
    },
    cheek: (f, at, px, py, W, H) => (f === 3 || (f !== 2 && py === H - 1 && hash3(px, 1, f, 724) > 0.5)) ? HOLE : k3(mix3(FUR, CREAM, 0.45), 0.84 + hash3(px, py >> 1, f, 725) * 0.18),
    snout: (f, at, px, py, W, H) => f < 2 && py === H - 1 ? k3(DARK, 0.7) : k3(CREAM, (f === 3 ? 0.72 : f === 2 ? 1.04 : 0.94) * (0.96 + hash3(px, py, f, 728) * 0.06)),
    nose: (f, at, px, py) => f === 2 || (f === 4 && py === 0 && px === 0) ? [104, 84, 82] : [44, 32, 32],
    jaw: (f, at, px, py, W, H, n) => f === 2 ? (n[2] > 0.55 ? [226, 120, 124] : [150, 78, 80]) : k3(CREAM, f === 3 ? 0.7 : 0.86),
    ear: (f, at, px, py, W, H, n) => f === 4 && n[1] < 0.84 && n[0] > 0.2 && n[0] < 0.8 ? k3([222, 146, 130], 0.82 + n[1] * 0.2) : k3(DARK, 0.92 + hash3(px, py, f, 730) * 0.16), tip: (f, at, px, py) => k3(CREAM, 0.9 + hash3(px, py, f, 731) * 0.1),
    shin: (f, at, px, py) => k3(DARK, (0.8 + at[1] * 1.6) * fur(f, px, py, at, 733)),
    hoof: (f, at, px, py, W, H, n) => (f === 4 || (f === 2 && n[2] > 0.7)) && px % 2 === 1 ? [226, 210, 180] : k3(DARK, f === 3 ? 0.5 : 0.7),   // digging claws
    tail: (f, at, px, py) => coat(f, [at[0], 0.4, at[2]], px, py), brush: (f, at, px, py, W, H, n) => n[2] < 0.42 + (hash3(px, 3, f, 735) - 0.5) * 0.3 ? k3(mix3(CREAM, FUR, 0.15), 0.86 + hash3(px, py, f, 736) * 0.16) : k3(mix3(FUR, DARK, 0.4), 0.88 + hash3(px >> 1, py, f, 737) * 0.2),
    stem: (f, at, px, py) => k3([88, 134, 54], 0.9 + hash3(px, py, f, 740) * 0.2),
    leaf: (f, at, px, py, W, H, n) => k3(LEAF, (f === 3 ? 0.72 : 1) * (Math.abs(n[2] - 0.5) < 0.17 ? 1.22 : 0.94)),
    bloom: (col, heart) => (f, at, px, py, W, H, n) => f === 2 && Math.abs(n[0] - 0.5) < 0.3 && Math.abs(n[2] - 0.5) < 0.3 ? heart : k3(col, f === 3 ? 0.7 : 0.92 + hash3(px, py, f, 742) * 0.12),
  };
})();
// a jointed leg: the upper part turns at the hip or shoulder, the lower part at the knee, with a hoof
const farmLeg = (name, x, z, hip, knee, up, low, foot, A) => [
  { pivot: [x, hip, z], tag: 'leg' + name, boxes: [[up[0], knee - hip - 0.02, up[1], up[2], up[3], up[4], A.thigh]] },
  { pivot: [x, knee, z], tag: 'shin' + name, parent: 'leg' + name, boxes: [[-low, foot[1] - knee, -low, low, 0.03, low, A.shin], [-foot[0], -knee, -foot[0], foot[0], foot[1] - knee, foot[0] + 0.02, A.hoof]] },
];
const FARM_MODELS = {
  cow_v2: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.36, 0.68, -0.6, 0.36, 1.2, 0.48, COW.body], [-0.21, 1.2, 0.08, 0.21, 1.27, 0.46, COW.body], [-0.25, 1.2, -0.58, 0.25, 1.235, -0.28, COW.body],
      [-0.28, 0.62, -0.26, 0.28, 0.68, 0.36, COW.body], [-0.14, 0.54, -0.42, 0.14, 0.68, -0.18, COW.udder],
      [0.05, 0.47, -0.27, 0.09, 0.54, -0.23, COW.udder], [-0.09, 0.47, -0.27, -0.05, 0.54, -0.23, COW.udder], [0.05, 0.47, -0.37, 0.09, 0.54, -0.33, COW.udder], [-0.09, 0.47, -0.37, -0.05, 0.54, -0.33, COW.udder]] },
    { pivot: [0, 1.04, 0.4], tag: 'neck', boxes: [[-0.2, -0.22, -0.06, 0.2, 0.18, 0.36, COW.neck], [-0.045, -0.4, 0.06, 0.045, -0.22, 0.26, COW.dewlap]] },
    { pivot: [0, 1.17, 0.68], tag: 'head', parent: 'neck', boxes: [[-0.2, -0.2, 0, 0.2, 0.2, 0.3, COW.skull], [-0.155, -0.2, 0.3, 0.155, -0.01, 0.44, COW.nose],
      [-0.15, 0.17, 0.06, 0.15, 0.25, 0.33, COW.fringe], [-0.1, 0.07, 0.3, 0.1, 0.25, 0.345, COW.fringe],
      [0.18, 0.1, 0.05, 0.33, 0.18, 0.13, COW.horn], [0.28, 0.18, 0.055, 0.345, 0.3, 0.125, COW.horn], [0.26, 0.3, 0.065, 0.31, 0.37, 0.115, COW.horn],
      [-0.33, 0.1, 0.05, -0.18, 0.18, 0.13, COW.horn], [-0.345, 0.18, 0.055, -0.28, 0.3, 0.125, COW.horn], [-0.31, 0.3, 0.065, -0.26, 0.37, 0.115, COW.horn]] },
    { pivot: [0.19, 1.21, 0.81], tag: 'earL', parent: 'head', boxes: [[0, -0.05, -0.03, 0.18, 0.05, 0.02, COW.ear]] },
    { pivot: [-0.19, 1.21, 0.81], tag: 'earR', parent: 'head', boxes: [[-0.18, -0.05, -0.03, 0, 0.05, 0.02, COW.ear]] },
    { pivot: [0, 0.97, 0.74], tag: 'jaw', parent: 'head', boxes: [[-0.135, -0.06, 0, 0.135, 0, 0.36, COW.jaw]] },
    { pivot: [0, 1.17, -0.59], tag: 'tail', boxes: [[-0.03, -0.44, -0.05, 0.03, 0.01, 0.01, COW.tail]] },
    { pivot: [0, 0.74, -0.61], tag: 'tailtip', parent: 'tail', boxes: [[-0.055, -0.24, -0.055, 0.055, 0.02, 0.055, COW.tuft]] },
    ...farmLeg('FL', 0.23, 0.33, 0.72, 0.38, [-0.125, -0.155, 0.125, 0.12, 0.15], 0.085, [0.1, 0.09], COW), ...farmLeg('FR', -0.23, 0.33, 0.72, 0.38, [-0.125, -0.155, 0.125, 0.12, 0.15], 0.085, [0.1, 0.09], COW),
    ...farmLeg('BL', 0.24, -0.43, 0.74, 0.38, [-0.13, -0.16, 0.13, 0.24, 0.16], 0.085, [0.1, 0.09], COW), ...farmLeg('BR', -0.24, -0.43, 0.74, 0.38, [-0.13, -0.16, 0.13, 0.24, 0.16], 0.085, [0.1, 0.09], COW),
  ],
  // the skin is always there under the wool (a part that bends others can't be hidden), and the wool's parts share its tags
  sheep_v2: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.27, 0.54, -0.46, 0.27, 0.98, 0.4, SHEEP.body]] },
    { pivot: [0, 0, 0], tag: 'body', wool: true, boxes: [[-0.36, 0.54, -0.52, 0.36, 1.1, 0.43, SHEEP.wool], [-0.42, 0.62, -0.42, 0.42, 1.02, 0.33, SHEEP.wool], [-0.27, 1.1, -0.43, 0.27, 1.17, 0.34, SHEEP.wool],
      [-0.27, 0.62, -0.58, 0.27, 1.02, -0.52, SHEEP.wool], [-0.25, 0.58, 0.43, 0.25, 1.0, 0.5, SHEEP.wool], [-0.28, 0.47, -0.4, 0.28, 0.54, 0.34, SHEEP.wool]] },
    { pivot: [0, 0.9, 0.34], tag: 'neck', boxes: [[-0.115, -0.17, -0.06, 0.115, 0.13, 0.32, SHEEP.neck]] },
    { pivot: [0, 0.9, 0.34], tag: 'neck', wool: true, boxes: [[-0.19, -0.22, -0.04, 0.19, 0.2, 0.24, SHEEP.wool]] },
    { pivot: [0, 1.05, 0.55], tag: 'head', parent: 'neck', boxes: [[-0.155, -0.17, 0, 0.155, 0.17, 0.25, SHEEP.skull], [-0.1, -0.17, 0.25, 0.1, -0.035, 0.37, SHEEP.nose]] },
    { pivot: [0, 1.05, 0.55], tag: 'head', parent: 'neck', wool: true, boxes: [[-0.18, 0.08, -0.06, 0.18, 0.26, 0.15, SHEEP.wool], [-0.12, 0.13, 0.15, 0.12, 0.23, 0.27, SHEEP.wool], [-0.17, -0.18, -0.03, 0.17, 0.06, 0.07, SHEEP.wool]] },
    { pivot: [0.14, 1.09, 0.65], tag: 'earL', parent: 'head', boxes: [[0, -0.045, -0.025, 0.19, 0.045, 0.02, SHEEP.ear]] },
    { pivot: [-0.14, 1.09, 0.65], tag: 'earR', parent: 'head', boxes: [[-0.19, -0.045, -0.025, 0, 0.045, 0.02, SHEEP.ear]] },
    { pivot: [0, 0.88, 0.6], tag: 'jaw', parent: 'head', boxes: [[-0.095, -0.045, 0, 0.095, 0, 0.3, SHEEP.jaw]] },
    { pivot: [0, 1.0, -0.54], tag: 'tail', boxes: [[-0.075, -0.17, -0.09, 0.075, 0.03, 0.02, SHEEP.wool], [-0.045, -0.08, 0.02, 0.045, 0.02, 0.12, SHEEP.body]] },
    { pivot: [0, 0.84, -0.575], tag: 'tailtip', parent: 'tail', boxes: [[-0.055, -0.13, -0.045, 0.055, 0.02, 0.045, SHEEP.wool]] },
    ...farmLeg('FL', 0.18, 0.28, 0.58, 0.32, [-0.08, -0.09, 0.08, 0.06, 0.09], 0.058, [0.068, 0.07], SHEEP), ...farmLeg('FR', -0.18, 0.28, 0.58, 0.32, [-0.08, -0.09, 0.08, 0.06, 0.09], 0.058, [0.068, 0.07], SHEEP),
    ...farmLeg('BL', 0.18, -0.36, 0.58, 0.32, [-0.085, -0.1, 0.085, 0.1, 0.12], 0.058, [0.068, 0.07], SHEEP), ...farmLeg('BR', -0.18, -0.36, 0.58, 0.32, [-0.085, -0.1, 0.085, 0.1, 0.12], 0.058, [0.068, 0.07], SHEEP),
    ...[['FL', 0.18, 0.28], ['FR', -0.18, 0.28], ['BL', 0.18, -0.36], ['BR', -0.18, -0.36]].map(([n, x, z]) => ({ pivot: [x, 0.58, z], tag: 'leg' + n, wool: true, boxes: [[-0.115, -0.2, -0.125, 0.115, 0.08, z < 0 ? 0.15 : 0.12, SHEEP.cuff]] })),
  ],
  mossling_v2: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.22, 0.16, -0.31, 0.22, 0.44, 0.22, MOSS.body], [-0.245, 0.19, -0.29, 0.245, 0.4, -0.05, MOSS.body], [-0.18, 0.13, -0.22, 0.18, 0.16, 0.16, MOSS.body],
      [-0.25, 0.41, -0.33, 0.25, 0.5, 0.22, MOSS.moss], [-0.19, 0.5, -0.27, 0.19, 0.555, 0.14, MOSS.moss], [-0.11, 0.555, -0.2, 0.13, 0.59, 0.02, MOSS.moss], [-0.262, 0.31, -0.3, 0.262, 0.47, 0.16, MOSS.fringe]] },
    { pivot: [0, 0.34, 0.16], tag: 'neck', boxes: [[-0.165, -0.14, -0.04, 0.165, 0.11, 0.13, MOSS.neck]] },
    { pivot: [0, 0.4, 0.25], tag: 'head', parent: 'neck', boxes: [[-0.19, -0.15, 0, 0.19, 0.16, 0.24, MOSS.skull], [-0.225, -0.13, 0.05, 0.225, 0.015, 0.17, MOSS.cheek], [-0.085, -0.12, 0.24, 0.085, -0.01, 0.34, MOSS.snout],
      [-0.04, -0.045, 0.34, 0.04, 0.01, 0.365, MOSS.nose], [-0.1, 0.16, 0.01, 0.1, 0.195, 0.15, MOSS.moss]] },
    { pivot: [0.13, 0.54, 0.31], tag: 'earL', parent: 'head', boxes: [[-0.05, -0.01, -0.03, 0.09, 0.17, 0.015, MOSS.ear], [-0.025, 0.17, -0.03, 0.065, 0.21, 0.015, MOSS.tip]] },
    { pivot: [-0.13, 0.54, 0.31], tag: 'earR', parent: 'head', boxes: [[-0.09, -0.01, -0.03, 0.05, 0.17, 0.015, MOSS.ear], [-0.065, 0.17, -0.03, 0.025, 0.21, 0.015, MOSS.tip]] },
    { pivot: [0, 0.28, 0.34], tag: 'jaw', parent: 'head', boxes: [[-0.07, -0.03, 0, 0.07, 0, 0.23, MOSS.jaw]] },
    { pivot: [0, 0.36, -0.31], tag: 'tail', boxes: [[-0.04, -0.035, -0.12, 0.04, 0.045, 0.02, MOSS.tail]] },
    { pivot: [0, 0.365, -0.42], tag: 'tailtip', parent: 'tail', boxes: [[-0.07, -0.06, -0.17, 0.07, 0.075, 0.01, MOSS.brush], [-0.04, -0.03, -0.22, 0.04, 0.05, -0.17, MOSS.brush]] },
    { pivot: [0.02, 0.59, 0.33], tag: 'sprout', parent: 'head', boxes: [[-0.014, 0, -0.014, 0.014, 0.1, 0.014, MOSS.stem], [0.01, 0.09, -0.035, 0.12, 0.112, 0.035, MOSS.leaf], [-0.1, 0.075, -0.03, -0.01, 0.097, 0.03, MOSS.leaf]] },
    { pivot: [0.12, 0.54, -0.18], tag: 'bloomA', boxes: [[-0.012, 0, -0.012, 0.012, 0.09, 0.012, MOSS.stem], [-0.045, 0.085, -0.045, 0.045, 0.115, 0.045, MOSS.bloom([240, 158, 186], [250, 214, 92])]] },
    { pivot: [-0.13, 0.54, 0.02], tag: 'bloomB', boxes: [[-0.012, 0, -0.012, 0.012, 0.06, 0.012, MOSS.stem], [-0.04, 0.055, -0.04, 0.04, 0.085, 0.04, MOSS.bloom([246, 238, 220], [240, 190, 70])]] },
    ...farmLeg('FL', 0.14, 0.13, 0.22, 0.12, [-0.07, -0.075, 0.07, 0.05, 0.075], 0.055, [0.066, 0.05], MOSS), ...farmLeg('FR', -0.14, 0.13, 0.22, 0.12, [-0.07, -0.075, 0.07, 0.05, 0.075], 0.055, [0.066, 0.05], MOSS),
    ...farmLeg('BL', 0.15, -0.2, 0.22, 0.12, [-0.08, -0.09, 0.08, 0.06, 0.1], 0.055, [0.066, 0.05], MOSS), ...farmLeg('BR', -0.15, -0.2, 0.22, 0.12, [-0.08, -0.09, 0.08, 0.06, 0.1], 0.055, [0.066, 0.05], MOSS),
  ],
  pig_v2: [
    { pivot: [0, 0, 0], tag: 'body', boxes: [[-0.3, 0.33, -0.48, 0.3, 0.86, 0.42, PIG.body], [-0.345, 0.41, -0.38, 0.345, 0.77, 0.3, PIG.body], [-0.21, 0.86, -0.38, 0.21, 0.91, 0.24, PIG.body],
      [-0.24, 0.27, -0.34, 0.24, 0.33, 0.28, PIG.body], [-0.22, 0.42, -0.53, 0.22, 0.8, -0.48, PIG.body], [-0.03, 0.9, -0.2, 0.03, 0.96, 0.24, PIG.ridge]] },
    { pivot: [0, 0.62, 0.36], tag: 'neck', boxes: [[-0.235, -0.24, -0.06, 0.235, 0.23, 0.17, PIG.body]] },
    { pivot: [0, 0.66, 0.5], tag: 'head', parent: 'neck', boxes: [[-0.21, -0.2, 0, 0.21, 0.21, 0.25, PIG.skull], [-0.11, -0.14, 0.25, 0.11, 0.05, 0.38, PIG.nose], [-0.125, -0.155, 0.38, 0.125, 0.065, 0.43, PIG.disc]] },
    { pivot: [0.13, 0.85, 0.66], tag: 'earL', parent: 'head', boxes: [[-0.05, -0.02, -0.02, 0.11, 0.13, 0.02, PIG.ear], [-0.03, 0.09, 0.02, 0.09, 0.13, 0.09, PIG.ear]] },
    { pivot: [-0.13, 0.85, 0.66], tag: 'earR', parent: 'head', boxes: [[-0.11, -0.02, -0.02, 0.05, 0.13, 0.02, PIG.ear], [-0.09, 0.09, 0.02, 0.03, 0.13, 0.09, PIG.ear]] },
    { pivot: [0, 0.52, 0.56], tag: 'jaw', parent: 'head', boxes: [[-0.1, -0.05, 0, 0.1, 0, 0.29, PIG.jaw]] },
    { pivot: [0, 0.74, -0.52], tag: 'tail', boxes: [[-0.02, -0.02, -0.09, 0.02, 0.02, 0, PIG.tail], [-0.02, 0.02, -0.09, 0.02, 0.09, -0.05, PIG.tail]] },
    { pivot: [0, 0.81, -0.59], tag: 'tailtip', parent: 'tail', boxes: [[0.0, -0.02, -0.02, 0.08, 0.02, 0.02, PIG.tail], [0.05, -0.07, -0.02, 0.085, 0.0, 0.015, PIG.tail]] },
    ...farmLeg('FL', 0.18, 0.27, 0.42, 0.22, [-0.1, -0.11, 0.1, 0.05, 0.11], 0.075, [0.082, 0.07], PIG), ...farmLeg('FR', -0.18, 0.27, 0.42, 0.22, [-0.1, -0.11, 0.1, 0.05, 0.11], 0.075, [0.082, 0.07], PIG),
    ...farmLeg('BL', 0.18, -0.34, 0.42, 0.22, [-0.115, -0.13, 0.115, 0.14, 0.14], 0.075, [0.082, 0.07], PIG), ...farmLeg('BR', -0.18, -0.34, 0.42, 0.22, [-0.115, -0.13, 0.115, 0.14, 0.14], 0.075, [0.082, 0.07], PIG),
  ],
};

// ── the stalker (Dec 24): a gaunt storm heron of the Skyreach, in a ragged mantle of feathers behind a mask of bone ──
// It takes the place of the first stalker (whose patch on the skin is left empty). Parts are loose, in the model's space;
// StalkerMoves in Godot strings them together.
const HERON = (() => {
  const { vn3, mapAt } = FARM;
  const SLATE = [84, 112, 136], DEEP = [46, 64, 88], TIP = [186, 172, 138], BONE = [206, 198, 178], LEG = [148, 108, 62], EYE = [120, 255, 214];
  const lit = (f, y) => f === 2 ? 1.08 : f === 3 ? 0.6 : 0.78 + 0.26 * clamp((y - 0.6) / 1.3, 0, 1);
  // rows of overlapping feathers, each with a dark shaft and a worn pale tip
  const plume = (f, at, px, py, worn = 0.5) => {
    // (neighbouring columns sit half a feather lower, so the rows interlock instead of making bands)
    const q = Math.floor(px / 4), yy = py + (q % 2) * 3 + Math.floor(hash3(q, 5, f, 800) * 2), row = Math.floor(yy / 6), c = px % 4, l = yy % 6, id = hash3(q, row, f, 801);
    let col = mix3(SLATE, DEEP, 0.25 + 0.55 * vn3(at[0], at[1], at[2], 0.35, 802) + (id - 0.5) * 0.3);
    if (l === 5 && (c === 1 || c === 2)) col = mix3(col, TIP, id < worn ? 0.7 : 0.2); else if (l === 5 || (l === 0 && row > 0)) col = k3(col, 0.72); else if (c === 0) col = k3(col, 0.8); else if (c === 1) col = k3(col, 1.12);
    return k3(col, lit(f, at[1]) * (0.95 + hash3(px, py, f, 803) * 0.08));
  };
  const FACE = ['.bbbb.', 'bBbbBb', 'eBbbBe', 'bbBBbb', 'BebbeB'];
  return {
    body: (f, at, px, py) => plume(f, at, px, py, 0.35),
    // the mantle ends in long torn feathers
    mantle: (f, at, px, py, W, H) => {
      const cut = Math.floor(hash3(px >> 1, 7, f >> 1, 806) * 9);
      if (f !== 2 && f !== 3 && (py >= H - cut || (py > H * 0.6 && px % 4 === 3 && hash3(px >> 2, py >> 3, f >> 1, 807) > 0.45))) return HOLE;
      if (f === 3) return HOLE;
      return k3(plume(f, at, px, py, 0.6), 1 - 0.22 * (py / H));
    },
    neck: (f, at, px, py) => k3(mix3([128, 142, 150], SLATE, clamp(vn3(at[0], at[1], at[2], 0.09, 810) * 1.5 - 0.3, 0, 1)), lit(f, at[1]) * (f === 4 && px % 3 === 1 && py % 4 < 2 ? 0.7 : 0.96 + hash3(px, py, f, 811) * 0.08)),
    // a mask of old bone, cracked, with small sea-green eyes: two on the front, a third below each on the side
    mask: (f, at, px, py, W, H, n) => {
      if (f === 5 || f === 3) return plume(f, at, px, py);
      const c = k3(BONE, (f === 2 ? 0.86 : 0.7 + 0.16 * n[1]) * (0.94 + hash3(px, py, f, 815) * 0.08));
      if (f === 4) { const ch = mapAt(FACE, px, py, W, H); return ch === 'e' ? EYE : ch === 'B' ? k3(BONE, 0.5) : c; }
      if (f < 2) {
        if (n[2] < 0.3 + (hash3(py, 3, f, 816) - 0.5) * 0.2) return plume(f, at, px, py);    // where feathers grow over its edge
        if (py === 2 && Math.abs(n[2] - 0.8) < 0.09) return EYE; if (py === 4 && Math.abs(n[2] - 0.62) < 0.08) return EYE;
        if ((py === 2 || py === 1 || py === 3) && Math.abs(n[2] - 0.8) < 0.2) return k3(BONE, 0.46);
      }
      return c;
    },
    beak: (f, at, px, py, W, H, n) => k3(mix3(BONE, [44, 42, 48], clamp((n[2] - 0.45) * 2.6 + (hash3(px, py, f, 820) - 0.5) * 0.3, 0, 1)), f === 3 ? 0.55 : f === 2 ? 0.95 : 0.76),
    crest: (f, at, px, py, W, H, n) => n[2] < 0.22 ? k3(TIP, 0.9) : k3(mix3(DEEP, SLATE, n[1]), 0.95 + hash3(px, py, f, 822) * 0.1),
    leg: (f, at, px, py, W, H) => k3(LEG, (py % 4 === 3 ? 0.68 : 0.92) * (f === 5 ? 0.82 : 1) * (0.92 + hash3(px, py, f, 825) * 0.14)),
    thigh: (f, at, px, py, W, H) => py > H * 0.72 + hash3(px, 2, f, 826) * 4 ? HERON.leg(f, at, px, py, W, H) : k3(plume(f, at, px, py, 0.3), 0.92),
    toe: (f, at, px, py, W, H, n) => n[2] > 0.84 ? [42, 36, 36] : k3(LEG, f === 2 ? (py % 3 ? 0.9 : 0.7) : 0.66),
  };
})();
const heronLeg = (n, x) => [
  { pivot: [x, 1.26, 0], tag: 'leg' + n, boxes: [[-0.055, -0.3, -0.065, 0.055, 0.04, 0.065, HERON.thigh], [-0.03, -0.63, -0.03, 0.03, -0.28, 0.03, HERON.leg]] },
  { pivot: [x, 0.64, 0], tag: 'shin' + n, boxes: [[-0.038, -0.05, -0.038, 0.038, 0.035, 0.038, HERON.leg], [-0.025, -0.6, -0.025, 0.025, -0.05, 0.025, HERON.leg]] },
  { pivot: [x, 0.04, 0], tag: 'foot' + n, boxes: [[-0.02, -0.04, -0.12, 0.02, 0, 0.22, HERON.toe], [0.035, -0.04, 0.0, 0.07, -0.005, 0.17, HERON.toe], [-0.07, -0.04, 0.0, -0.035, -0.005, 0.17, HERON.toe]] },
];
FARM_MODELS.stalker = [
  { pivot: [0, 1.28, 0], tag: 'torso', boxes: [[-0.16, -0.08, -0.22, 0.16, 0.38, 0.16, HERON.body], [-0.19, 0.12, -0.14, 0.19, 0.48, 0.21, HERON.body], [-0.12, 0.46, -0.1, 0.12, 0.53, 0.14, HERON.body]] },
  { pivot: [0.18, 1.74, 0.02], tag: 'capeL', boxes: [[-0.03, -0.86, -0.27, 0.05, 0.04, 0.15, HERON.mantle], [0.05, -0.55, -0.2, 0.08, 0.02, 0.1, HERON.mantle]] },
  { pivot: [-0.18, 1.74, 0.02], tag: 'capeR', boxes: [[-0.05, -0.86, -0.27, 0.03, 0.04, 0.15, HERON.mantle], [-0.08, -0.55, -0.2, -0.05, 0.02, 0.1, HERON.mantle]] },
  { pivot: [0, 1.74, -0.2], tag: 'train', boxes: [[-0.19, -1.05, -0.05, 0.19, 0.03, 0.02, HERON.mantle], [-0.12, -0.7, -0.09, 0.12, 0.0, -0.05, HERON.mantle]] },
  { pivot: [0, 1.76, 0.06], tag: 'neckA', boxes: [[-0.07, -0.04, -0.075, 0.07, 0.27, 0.075, HERON.neck]] },
  { pivot: [0, 2.0, 0.06], tag: 'neckB', boxes: [[-0.055, -0.03, -0.055, 0.055, 0.28, 0.055, HERON.neck]] },
  { pivot: [0, 2.26, 0.06], tag: 'head', boxes: [[-0.095, -0.06, -0.12, 0.095, 0.1, 0.14, HERON.mask], [-0.035, -0.025, 0.14, 0.035, 0.035, 0.36, HERON.beak], [-0.02, -0.025, 0.36, 0.02, 0.012, 0.52, HERON.beak]] },
  { pivot: [0, 2.225, 0.18], tag: 'jaw', boxes: [[-0.026, -0.03, 0, 0.026, 0.0, 0.33, HERON.beak]] },
  { pivot: [0, 2.35, 0.0], tag: 'crest', boxes: [[-0.012, -0.03, -0.46, 0.012, 0.03, 0.02, HERON.crest], [0.02, -0.03, -0.32, 0.04, 0.015, 0.0, HERON.crest], [-0.04, -0.03, -0.32, -0.02, 0.015, 0.0, HERON.crest]] },
  ...heronLeg('L', 0.11), ...heronLeg('R', -0.11),
];

// ── the ember imp (Dec 24): a little furnace on wings. A burnt, cracked crust around a real fire, which shows between its
// ribs, behind its teeth and along the torn edges of its wings; a flame for a tail tip. ImpMoves in Godot strings its loose
// parts together. The bright texels glow (self_glow), and go out when it dies.
const CINDER = (() => {
  const { vn3, mapAt } = FARM;
  const CRUST = [74, 58, 54], CHAR = [38, 31, 33], RUST = [128, 58, 38], HOT = [255, 214, 112], FIRE = [255, 144, 44], EMBER = [214, 74, 24];
  const lit = (f, y) => f === 2 ? 1.12 : f === 3 ? 0.62 : 0.8 + 0.3 * clamp((y - 0.25) / 0.7, 0, 1);
  // cooled crust: ash-dark plates, rust where it's thin, and hairline cracks with the fire behind them
  const crust = (f, at, px, py, open = 0.045) => {
    // a crack runs where the plate next door (one texel on) is another one, so it's never wider than a line
    const plate = (x, y, z) => vn3(x, y, z, 0.12, 902) > 0.5, here = plate(at[0], at[1], at[2]), T = 1 / 32, a = Math.abs(vn3(at[0], at[1], at[2], 0.12, 902) - 0.5);
    const next = plate(at[0] + (f > 1 ? T : 0), at[1], at[2] + (f < 2 ? T : 0)) !== here || plate(at[0], at[1] - (f === 2 || f === 3 ? 0 : T), at[2] + (f === 2 || f === 3 ? T : 0)) !== here;
    if (open > 0 && here && next && vn3(at[0], at[1], at[2], 0.2, 901) > 0.62 - open * 4) return mix3(FIRE, EMBER, hash3(px, py, f, 903));
    let c = mix3(CHAR, CRUST, clamp(vn3(at[0], at[1], at[2], 0.07, 904) * 1.6 - 0.3, 0, 1));
    c = mix3(c, RUST, clamp(1 - a / 0.16, 0, 1) * 0.55);
    return k3(c, lit(f, at[1]) * (0.9 + hash3(px, py, f, 905) * 0.18));
  };
  const fire = (t, px, py, f) => t < 0.5 ? mix3(HOT, FIRE, t * 2 + (hash3(px, py, f, 910) - 0.5) * 0.3) : mix3(FIRE, EMBER, (t - 0.5) * 2 + (hash3(px, py, f, 911) - 0.5) * 0.3);
  const FACE = ['kccccccccck', 'cddcccccddc', 'dhhhdcdhhhd', 'dfhehdhehfd', 'cdffdcdffdc', 'ccccckccccc', 'chhhhhhhhhc', 'ctftftftftc'];
  return {
    crust,
    // the grate: a breastbone, ribs, and gaps the fire shows through
    ribs: (f, at, px, py, W, H) => {
      if (f === 2 || f === 3) return crust(f, at, px, py);
      const edge = px === 0 || px === W - 1, mid = f === 4 && Math.abs(px - (W - 1) / 2) < 1, rib = (py + (f === 4 && Math.abs(px - (W - 1) / 2) > 2 ? 1 : 0)) % 2 === 0;
      if (f !== 5 && py > 1 && py < H - 1 && !edge && !mid && !rib) return HOLE;
      return k3(crust(f, at, px, py, 0.02), mid || !rib ? 1 : 1.12);
    },
    core: (f, at, px, py, W, H, n) => fire(clamp(Math.hypot((f < 2 ? n[2] : n[0]) - 0.5, n[1] - 0.42) * 1.5, 0, 1), px, py, f),
    skull: (f, at, px, py, W, H) => {
      if (f !== 4) return crust(f, at, px, py, 0.03);
      const ch = mapAt(FACE, px, py, W, H);
      return ch === 'h' ? HOT : ch === 'f' ? FIRE : ch === 'e' ? [48, 20, 14] : ch === 'k' || ch === 'd' ? k3(CHAR, 0.85) : ch === 't' ? k3(CHAR, 1.25) : k3(crust(f, at, px, py, 0.0), 1.1);
    },
    jaw: (f, at, px, py, W, H, n) => f === 2 ? mix3(HOT, FIRE, n[2]) : f === 4 && py === 0 && px % 2 === 0 && px > 0 && px < W - 1 ? FIRE : k3(CHAR, f === 3 ? 0.7 : 1.1),
    // big bat's ears, thin enough for the glow to come through
    ear: (f, at, px, py, W, H, n) => {
      const taper = Math.abs(n[0] - 0.5) > 0.5 * (1.1 - n[1] * 0.85); if (f > 3 && taper) return HOLE; if (f < 4 && n[1] > 0.5) return HOLE;
      return f === 4 && Math.abs(n[0] - 0.5) < 0.28 * (1.1 - n[1]) ? mix3(EMBER, RUST, n[1]) : k3(CRUST, 0.75 + n[1] * 0.25);
    },
    // a spike of cooled slag
    slag: (f, at, px, py, W, H, n) => k3(mix3(CHAR, CRUST, n[1]), f === 2 ? 1.2 : 0.95),
    arm: (f, at, px, py) => crust(f, at, px, py, 0.02),
    claw: (f, at, px, py, W, H, n) => px % 2 && f !== 2 && n[1] < 0.6 ? HOLE : mix3([150, 128, 108], CHAR, clamp(n[1] * 1.3, 0, 1)),
    // a wing's leather between dark fingers: scalloped and torn along the bottom, the edge still smouldering
    wing: (outer) => (f, at, px, py, W, H, n) => {
      if (f < 4) return f === 2 ? k3(CHAR, 1.1) : HOLE;
      const u = outer ? n[0] : n[0], span = f === 5 ? 1 - n[0] : n[0], finger = Math.abs(((span * (outer ? 2 : 2) + 0.02) % 1) - 0.0);
      const x = px / Math.max(1, W - 1), k = (x * 2) % 1, dip = Math.sin(k * Math.PI) * 0.3 + (hash3(px, 4, 0, 920) > 0.75 ? 0.12 : 0), low = (outer ? 0.12 : 0.02) + dip + (outer ? (at[0] < 0 ? -at[0] - 0.4 : at[0] - 0.4) * 0.5 : 0);
      if (n[1] < low) return HOLE;
      if (hash3(px >> 1, py >> 1, outer ? 5 : 6, 921) > 0.965) return HOLE;
      if (py === 0) return k3(CHAR, 1.25);
      if (n[1] < low + 1.6 / H) return hash3(px, py, 0, 922) > 0.3 ? mix3(FIRE, EMBER, hash3(px, py, 0, 923)) : k3(CHAR, 0.9);
      if (k < 1.2 / W * 2 && py > 0) return k3(CHAR, 1.05);
      return k3(mix3([104, 42, 34], [150, 62, 40], clamp(vn3(at[0], at[1], 0, 0.09, 924) * 1.4 - 0.2, 0, 1)), 0.75 + 0.35 * (1 - n[1]));
    },
    foot: (f, at, px, py, W, H, n) => n[2] > 0.7 && (f !== 4 || px % 2 === 0) ? [146, 124, 104] : k3(CHAR, f === 2 ? 1.2 : 0.95),
    flame: (f, at, px, py, W, H, n) => {
      if (f === 3) return FIRE; if (f === 2) return HOLE;
      const off = Math.abs(px / Math.max(1, W - 1) - 0.5) * 2;
      return n[1] > 1.02 - off * 0.62 - (hash3(px, 2, f, 930) - 0.5) * 0.25 || (n[1] < 0.12 && off > 0.8) ? HOLE : fire(clamp(n[1] * 1.1, 0, 1), px, py, f);
    },
  };
})();
FARM_MODELS.imp_v2 = [
  { pivot: [0, 0.42, 0], tag: 'torso', boxes: [[-0.145, -0.1, -0.1, 0.145, 0.21, 0.1, CINDER.ribs], [-0.11, -0.06, -0.07, 0.11, 0.17, 0.07, CINDER.core], [-0.1, -0.17, -0.075, 0.1, -0.1, 0.075, CINDER.crust], [-0.17, 0.13, -0.11, 0.17, 0.225, 0.085, CINDER.crust]] },
  { pivot: [0, 0.64, 0.02], tag: 'head', boxes: [[-0.17, 0.02, -0.12, 0.17, 0.25, 0.14, CINDER.skull], [-0.035, 0.25, -0.02, 0.035, 0.31, 0.07, CINDER.slag], [-0.03, 0.25, -0.11, 0.03, 0.29, -0.04, CINDER.slag], [-0.1, 0.25, 0.0, -0.05, 0.28, 0.05, CINDER.slag], [0.05, 0.25, 0.0, 0.1, 0.28, 0.05, CINDER.slag]] },
  { pivot: [0, 0.665, 0.0], tag: 'jaw', boxes: [[-0.13, -0.05, -0.02, 0.13, 0.0, 0.135, CINDER.jaw]] },
  { pivot: [0.14, 0.82, -0.02], tag: 'earL', boxes: [[-0.05, 0, -0.012, 0.13, 0.27, 0.012, CINDER.ear]] },
  { pivot: [-0.14, 0.82, -0.02], tag: 'earR', boxes: [[-0.13, 0, -0.012, 0.05, 0.27, 0.012, CINDER.ear]] },
  { pivot: [0.17, 0.6, 0.02], tag: 'armL', boxes: [[-0.03, -0.17, -0.035, 0.035, 0.03, 0.035, CINDER.arm]] },
  { pivot: [0.172, 0.44, 0.02], tag: 'foreL', boxes: [[-0.035, -0.13, -0.04, 0.04, 0.02, 0.04, CINDER.arm], [-0.045, -0.21, -0.03, 0.05, -0.12, 0.045, CINDER.claw]] },
  { pivot: [-0.17, 0.6, 0.02], tag: 'armR', boxes: [[-0.035, -0.17, -0.035, 0.03, 0.03, 0.035, CINDER.arm]] },
  { pivot: [-0.172, 0.44, 0.02], tag: 'foreR', boxes: [[-0.04, -0.13, -0.04, 0.035, 0.02, 0.04, CINDER.arm], [-0.05, -0.21, -0.03, 0.045, -0.12, 0.045, CINDER.claw]] },
  { pivot: [0.07, 0.28, 0], tag: 'legL', boxes: [[-0.035, -0.17, -0.035, 0.035, 0.02, 0.035, CINDER.arm], [-0.04, -0.21, -0.03, 0.04, -0.165, 0.085, CINDER.foot]] },
  { pivot: [-0.07, 0.28, 0], tag: 'legR', boxes: [[-0.035, -0.17, -0.035, 0.035, 0.02, 0.035, CINDER.arm], [-0.04, -0.21, -0.03, 0.04, -0.165, 0.085, CINDER.foot]] },
  { pivot: [0, 0.29, -0.07], tag: 'tailA', boxes: [[-0.028, -0.028, -0.2, 0.028, 0.028, 0.02, CINDER.arm]] },
  { pivot: [0, 0.29, -0.26], tag: 'tailB', boxes: [[-0.02, -0.02, -0.19, 0.02, 0.02, 0.01, CINDER.arm]] },
  { pivot: [0, 0.28, -0.45], tag: 'flame', boxes: [[-0.07, -0.04, -0.012, 0.07, 0.2, 0.012, CINDER.flame], [-0.012, -0.04, -0.07, 0.012, 0.2, 0.07, CINDER.flame]] },
  { pivot: [0.08, 0.61, -0.11], tag: 'wingL', boxes: [[0, -0.26, -0.01, 0.32, 0.04, 0.01, CINDER.wing(false)], [0, 0.01, -0.02, 0.32, 0.045, 0.02, CINDER.slag]] },
  { pivot: [0.4, 0.61, -0.11], tag: 'tipL', boxes: [[0, -0.28, -0.009, 0.36, 0.04, 0.009, CINDER.wing(true)], [0, 0.01, -0.016, 0.3, 0.04, 0.016, CINDER.slag]] },
  { pivot: [-0.08, 0.61, -0.11], tag: 'wingR', boxes: [[-0.32, -0.26, -0.01, 0, 0.04, 0.01, CINDER.wing(false)], [-0.32, 0.01, -0.02, 0, 0.045, 0.02, CINDER.slag]] },
  { pivot: [-0.4, 0.61, -0.11], tag: 'tipR', boxes: [[-0.36, -0.28, -0.009, 0, 0.04, 0.009, CINDER.wing(true)], [-0.3, 0.01, -0.016, 0, 0.04, 0.016, CINDER.slag]] },
];

// ── the bog slime (Dec 24): a lump of the marsh that got up. Bottle-green jelly round an amber light, dark with silt at the
// bottom, with what it has swallowed showing in it, a cap of living moss with cattails, and two marsh lights adrift inside
// for eyes. Its whole top tips back to bite, and its light shows. SlimeMoves in Godot strings its loose parts together.
// The bright texels glow (self_glow).
const BOG = (() => {
  const { vn3 } = FARM;
  const SILT = [38, 44, 34], DEEP = [44, 82, 66], GLASS = [74, 124, 86], GOLD = [184, 158, 72], HEART = [236, 190, 84], BONE = [204, 208, 168];
  const MOSS = [84, 112, 44], FERN = [118, 142, 58], LOAM = [58, 74, 34];
  // what it swallowed: a fish, a boot and a key
  const FISH = ['.........b.', '..b.b.b.bb.', '.bobbbbbbb.', '..b.b.b.bb.', '.........b.'];
  const BOOT = ['.ddd...', '.ddd...', '.dhd...', '.ddddd.', '.ddddhd', '.bbbbbb'];
  const KEY = ['.bb......', 'b..b.....', 'b..bbbbbb', '.bb...b.b'];
  // jelly: the light in its middle fades out to green glass, darker toward the edges and the silt. Smooth: no grain,
  // only a few bubbles, a pale rim where the light catches the top, and a glint
  const jelly = (f, at, px, py, W, H) => {
    if (f === 3) return k3(DEEP, 0.6);
    const side = f < 2 ? at[2] : at[0], d = Math.hypot(side * 0.9, (at[1] - 0.34) * 1.1) + (vn3(at[0], at[1], at[2], 0.16, 951) - 0.5) * 0.12;
    let c = f === 2 ? mix3(GLASS, DEEP, clamp(Math.hypot(at[0], at[2]) * 1.6 - 0.2, 0, 1)) : d < 0.24 ? mix3(GOLD, GLASS, clamp(d / 0.24, 0, 1)) : mix3(GLASS, DEEP, clamp((d - 0.24) / 0.22, 0, 1));
    c = mix3(c, SILT, clamp(0.8 - at[1] / 0.13 + (vn3(at[0], at[1], at[2], 0.07, 952) - 0.5) * 0.8, 0, 0.8));
    if (hash3(px, py, f, 953) > 0.985) c = mix3(c, [168, 204, 150], 0.7);
    return k3(c, (f === 2 ? 1.18 : 1) * (0.985 + hash3(px, py, f, 954) * 0.03));
  };
  const swallowed = (rows, x0, y0, px, py, c) => {
    const x = px - x0, y = py - y0;
    if (x < 0 || y < 0 || x >= rows[0].length || y >= rows.length) return c;
    const ch = rows[y][x];
    return ch === 'b' ? mix3(BONE, c, 0.42) : ch === 'o' ? k3(c, 0.4) : ch === 'd' ? mix3([46, 38, 30], c, 0.3) : ch === 'h' ? mix3([112, 88, 56], c, 0.35) : c;
  };
  const rim = (c, on) => on ? mix3(c, [164, 204, 146], 0.45) : c;
  return {
    foot: (f, at, px, py, W, H) => jelly(f, at, px, py, W, H),
    // `gulp`: the belly's broad box, which has the gullet on top and the swallowed things on its sides
    belly: (gulp) => (f, at, px, py, W, H, n) => {
      if (f === 2) {                                            // seen when the top tips back: a dark throat and the light down in it
        const r = Math.hypot(at[0], at[2]) / 0.4;
        return r > 0.95 ? k3(GLASS, 1.15) : r < 0.42 ? mix3([255, 226, 130], HEART, clamp(r / 0.42, 0, 1)) : mix3(HEART, [22, 34, 30], clamp((r - 0.42) / 0.24 + (hash3(px, py, f, 955) - 0.5) * 0.25, 0, 1));
      }
      let c = jelly(f, at, px, py, W, H);
      if (f === 0 && !gulp) c = swallowed(FISH, Math.round(W / 2) - 6, 2, px, py, c);
      if (f === 1 && !gulp) c = swallowed(BOOT, Math.round(W / 2) - 3, 2, px, py, c);
      if (f === 5 && gulp) c = swallowed(KEY, Math.round(W / 2) - 4, 3, px, py, c);
      return c;
    },
    crown: (f, at, px, py, W, H, n) => {
      if (f === 3) return mix3([120, 116, 60], [22, 34, 30], clamp(Math.hypot(n[0] - 0.5, n[2] - 0.5) * 2.4, 0, 1));
      if (f === 2) return jelly(f, at, px, py, W, H);
      return py === H - 1 ? k3(DEEP, 0.62) : rim(jelly(f, at, px, py, W, H), py === 0 && hash3(px >> 1, f, 0, 958) > 0.3);
    },
    // the lip: it sags over the belly in drips of different lengths
    lip: (f, at, px, py, W, H, n) => f === 2 || f === 3 ? HOLE : n[1] < 1 - [0.35, 0.9, 0.55, 0.2, 0.75, 1, 0.4, 0.15][(px + f * 3) % 8 >> 0] * (0.5 + 0.5 * hash3(px >> 1, f, 0, 956)) ? HOLE : k3(jelly(f, at, px, py, W, H), 1.12),
    string: (f, at, px, py) => f === 2 || f === 3 ? GLASS : mix3([150, 176, 104], GLASS, hash3(px, py >> 2, f, 957) * 0.8),
    // living moss, hanging over the edge in uneven drips
    moss: (f, at, px, py, W, H, n) => {
      const c = mix3(mix3(MOSS, LOAM, clamp(vn3(at[0], at[1], at[2], 0.09, 960) * 1.5 - 0.35, 0, 1)), FERN, hash3(px, py, f, 961) > 0.72 ? 0.75 : 0);
      if (f === 2) return hash3(px, py, f, 962) > 0.975 ? [186, 74, 84] : k3(c, 1.08);          // here and there a cranberry
      if (f === 3) return k3(LOAM, 0.7);
      if (n[1] < 0.72 - hash3(px >> 1, f, 0, 963) * 0.75) return HOLE;
      return k3(c, 0.72 + n[1] * 0.3);
    },
    reed: (f, at, px, py, W, H, n) => k3(mix3([92, 104, 48], [150, 146, 78], n[1]), f < 2 ? 0.85 : 1),
    tail: (f, at, px, py, W, H, n) => k3([104, 62, 34], (f === 2 ? 1.2 : f < 2 ? 0.82 : 0.98) * (0.92 + hash3(px, py, f, 966) * 0.16)),
    leaf: (f, at, px, py, W, H, n) => f < 4 ? HOLE : Math.abs(n[0] - 0.5) > 0.62 - n[1] * 0.6 ? HOLE : k3(mix3([74, 98, 42], [138, 144, 66], n[1]), 0.95),
    // a marsh light: round, brightest in the middle, with a dark speck that looks at you
    light: (big) => (f, at, px, py, W, H, n) => {
      if (f !== 4) return HOLE;
      const cx = px === 0 || px === W - 1, cy = py === 0 || py === H - 1;
      if (cx && cy) return big ? HOLE : [176, 200, 104];
      const pupil = big ? Math.abs(px - (W - 1) / 2) < 1 && Math.abs(py - (H - 1) / 2) < 1 : px === (W >> 1) && py === (H >> 1);
      return pupil ? [32, 46, 34] : cx || cy ? [206, 226, 122] : [244, 252, 184];
    },
  };
})();
const bogTier = (a, b, y0, y1, z, p, q = p) => [[-a, y0, z - b, a, y1, z + b, p], [-b, y0, z - a, b, y1 - 0.004, z + a, q]];          // two boxes crossed: a block with its corners taken off
FARM_MODELS.slime_v2 = [
  { pivot: [0, 0, 0], tag: 'foot', boxes: bogTier(0.44, 0.35, 0, 0.13, 0, BOG.foot) },
  { pivot: [0, 0.12, 0], tag: 'belly', boxes: bogTier(0.47, 0.37, 0, 0.32, 0, BOG.belly(false), BOG.belly(true)) },
  { pivot: [0, 0.44, -0.3], tag: 'crown', boxes: [...bogTier(0.43, 0.34, 0, 0.22, 0.3, BOG.crown), [-0.31, 0.22, -0.01, 0.31, 0.32, 0.61, BOG.crown], [-0.345, -0.13, -0.045, 0.345, 0.03, 0.74, BOG.lip], [-0.44, -0.11, -0.03, 0.44, 0.03, 0.63, BOG.lip]] },
  { pivot: [0, 0.44, 0.33], tag: 'strings', boxes: [[-0.25, 0, -0.02, -0.19, 1, 0.02, BOG.string], [-0.06, 0, -0.05, -0.03, 1, -0.02, BOG.string], [0.1, 0, -0.03, 0.15, 1, 0.01, BOG.string], [0.24, 0, -0.012, 0.27, 1, 0.012, BOG.string]] },
  { pivot: [0.15, 0.575, 0.435], tag: 'eyeL', boxes: [[-0.0625, -0.0625, -0.03, 0.0625, 0.0625, 0.012, BOG.light(true)]] },
  { pivot: [-0.155, 0.56, 0.435], tag: 'eyeR', boxes: [[-0.047, -0.047, -0.03, 0.047, 0.047, 0.012, BOG.light(false)]] },
  { pivot: [0, 0.76, -0.02], tag: 'moss', boxes: [[-0.33, -0.13, -0.31, 0.33, 0.03, 0.35, BOG.moss], [-0.2, 0.03, -0.22, 0.16, 0.08, 0.14, BOG.moss]] },
  { pivot: [-0.1, 0.82, -0.12], tag: 'reedA', boxes: [[-0.014, 0, -0.014, 0.014, 0.42, 0.014, BOG.reed], [-0.035, 0.22, -0.035, 0.035, 0.38, 0.035, BOG.tail], [-0.02, 0, 0.02, 0.1, 0.3, 0.022, BOG.leaf]] },
  { pivot: [0.05, 0.82, -0.17], tag: 'reedB', boxes: [[-0.012, 0, -0.012, 0.012, 0.29, 0.012, BOG.reed], [-0.03, 0.13, -0.03, 0.03, 0.26, 0.03, BOG.tail], [-0.11, 0, -0.022, 0.01, 0.24, -0.02, BOG.leaf]] },
];

// ── the skeleton (Dec 24, John): an archer of old bone. Ivory gone yellow and grey with age, stained darker where earth
// lay on it; knobbed joints, a ribcage you can see through, a skull with deep sockets and a faint cold light far inside,
// a jaw of uneven teeth, and the last rags of a burial cloth at the hips and one shoulder. Same parts as the first
// skeleton (A, B, torso, head, armL, armR), so every move it had still fits.
const SKEL = (() => {
  const { vn3, mapAt } = FARM;
  const IVORY = [226, 216, 190], AGED = [176, 162, 128], GREY = [150, 146, 134], SOIL = [96, 80, 60], DEEP = [30, 26, 24],
    GLOW = [110, 180, 220], CLOTH = [70, 64, 58], CLOTH2 = [96, 84, 66];
  const lit = (f, y) => f === 2 ? 1.1 : f === 3 ? 0.62 : 0.8 + 0.26 * clamp(y / 1.9, 0, 1);
  // old bone: the ivory goes yellow in patches and grey in others, earth-stained toward the feet, with fine pits
  const bone = (f, at, px, py, W, H, n, knob = false) => {
    const age = vn3(at[0], at[1], at[2], 0.14, 951), grey = vn3(at[0], at[1], at[2], 0.3, 952);
    let c = mix3(IVORY, AGED, clamp(age * 1.3 - 0.25, 0, 0.85));
    c = mix3(c, GREY, clamp(grey - 0.55, 0, 0.4));
    c = mix3(c, SOIL, clamp((0.45 - at[1]) * 1.4, 0, 0.55) * (0.6 + vn3(at[0], at[1], at[2], 0.08, 953) * 0.6));
    let k = lit(f, at[1]) * (0.9 + hash3(px, py, f, 954) * 0.14);
    if (hash3(px, py, f, 955) < 0.05) k *= 0.72;                  // pits
    if (knob) k *= 1.06;                                           // the rounded ends catch more light
    return k3(c, k);
  };
  // the face: brow ridge, two deep sockets with a pinpoint of cold light, the nose's hole, cheekbones
  const FACE = [
    'bbbbbbbbbbbb',
    'bBBBBBBBBBBb',
    'bBkkkbbkkkBb',
    'bkkKKkkKKkkb',
    'bkKgKkkKgKkb',
    'bkkKKkkKKkkb',
    'bbkkkbbkkkbb',
    'bcbbbnnbbbcb',
    'bcbbnnnnbbcb',
    'bbbbbnnbbbbb',
    'bbbbbbbbbbbb',
    'bsbbbbbbbbsb',
  ];
  return {
    bone: (f, at, px, py, W, H, n) => bone(f, at, px, py, W, H, n),
    knob: (f, at, px, py, W, H, n) => bone(f, at, px, py, W, H, n, true),
    // a shaft: darker along the seam where two bones of the forearm or shin lie side by side
    shaft: (f, at, px, py, W, H, n) => (f < 2 || f > 3) && Math.abs(n[f < 2 ? 2 : 0] - 0.5) < 0.12 ? k3(bone(f, at, px, py, W, H, n), 0.74) : bone(f, at, px, py, W, H, n),
    skull: (f, at, px, py, W, H, n) => {
      if (f === 4) {
        const ch = mapAt(FACE, px, py, W, H);
        if (ch === 'k') return k3(DEEP, 1.2);
        if (ch === 'K') return DEEP;
        if (ch === 'g') return GLOW;                               // the cold light far in each socket
        if (ch === 'n') return k3(DEEP, 1.1);
        const b = bone(f, at, px, py, W, H, n);
        return ch === 'B' ? k3(b, 1.1) : ch === 'c' ? k3(b, 1.08) : ch === 's' ? k3(b, 0.82) : b;
      }
      // a crack over the crown, and the seams of the skull's plates
      if (f === 2 && Math.abs(n[0] - 0.42 - (n[2] - 0.5) * 0.4) < 0.025 && n[2] > 0.25) return k3(DEEP, 2.4);
      if ((f === 0 || f === 1) && Math.abs(n[1] - 0.62 - Math.sin(n[2] * 12) * 0.02) < 0.02) return k3(bone(f, at, px, py, W, H, n), 0.7);
      if ((f === 0 || f === 1) && Math.hypot(n[2] - 0.62, n[1] - 0.45) < 0.09) return k3(DEEP, 1.5);   // the ear hole
      return bone(f, at, px, py, W, H, n);
    },
    // the jaw: a row of uneven teeth on the front and sides, one missing
    jaw: (f, at, px, py, W, H, n) => {
      if ((f === 4 || f < 2) && n[1] > 0.45) {
        const t = f === 4 ? px : px + 40;
        if (hash3(t, 0, f, 960) < 0.1) return k3(DEEP, 1.2);
        if (t % 2 === 1 && n[1] > 0.55) return k3(DEEP, 1.6);
        return k3(mix3(IVORY, [240, 232, 206], 0.5), 1.05 - n[1] * 0.1);
      }
      return bone(f, at, px, py, W, H, n);
    },
    // the ridge under the cheekbones: the upper teeth along its lower edge
    ridge: (f, at, px, py, W, H, n) => {
      if ((f === 4 || f < 2) && n[1] < 0.5) {
        const t = f === 4 ? px : px + 40;
        if (t % 2 === 0) return k3(DEEP, 1.6);
        return k3(mix3(IVORY, [240, 232, 206], 0.5), 0.95 + n[1] * 0.1);
      }
      return bone(f, at, px, py, W, H, n);
    },
    // a rib: thin and curved, so its top and bottom faces are narrow lines of bone
    rib: (f, at, px, py, W, H, n) => k3(bone(f, at, px, py, W, H, n), f === 3 ? 0.7 : 1),
    // the spine: a stack of vertebrae, a dark gap between each
    spine: (f, at, px, py, W, H, n) => (f !== 2 && f !== 3 && py % 3 === 2) ? k3(DEEP, 1.6) : bone(f, at, px, py, W, H, n, py % 3 === 0),
    // a hand: four finger bones with gaps between
    hand: (f, at, px, py, W, H, n) => (f === 2 || f === 3) && px % 2 === 1 && n[2] > 0.45 ? HOLE : bone(f, at, px, py, W, H, n),
    foot: (f, at, px, py, W, H, n) => f === 2 && px % 2 === 1 && n[2] > 0.55 ? k3(DEEP, 1.4) : bone(f, at, px, py, W, H, n),
    // the last of a burial cloth: dark, frayed at the bottom, worn through in holes
    rag: (f, at, px, py, W, H, n) => {
      if (f === 2 || f === 3) return f === 2 ? k3(CLOTH, 0.9) : HOLE;
      const fray = 0.18 + hash3(px, 0, f, 970) * 0.32;
      if (n[1] < fray) return HOLE;
      if (hash3(px >> 1, py >> 1, f, 971) > 0.9) return HOLE;
      const weave = (px + py) % 2 ? 0.92 : 1.05;
      return k3(mix3(CLOTH, CLOTH2, vn3(at[0], at[1], at[2], 0.1, 972)), lit(f, at[1]) * weave * (0.85 + n[1] * 0.2));
    },
    // the bow: dark old wood bound with cord where the hand grips
    wood: (f, at, px, py, W, H, n) => (Math.abs(n[1] - 0.5) < 0.12 && f !== 2 && f !== 3) ? k3([168, 148, 110], (py % 2 ? 0.9 : 1.05))
      : k3([96, 64, 38], (Math.floor(n[1] * 14) % 3 === 0 ? 0.8 : 1) * (0.9 + hash3(px, py, f, 975) * 0.14)),
    string: () => [214, 206, 184],
  };
})();
// a rib: a hoop of four thin bones round the chest, open between the ribs so you can see through
const skelRib = (y, w, d) => [
  [-w, y, -d, -w + 0.035, y + 0.03, d - 0.02, SKEL.rib], [w - 0.035, y, -d, w, y + 0.03, d - 0.02, SKEL.rib],
  [-w + 0.035, y, d - 0.035, -0.03, y + 0.03, d, SKEL.rib], [0.03, y, d - 0.035, w - 0.035, y + 0.03, d, SKEL.rib],
  [-w + 0.035, y, -d, w - 0.035, y + 0.03, -d + 0.03, SKEL.rib],
];
const skelLeg = (x, tag) => ({ pivot: [x, 0.78, 0], tag, boxes: [
  [-0.05, -0.08, -0.05, 0.05, 0.0, 0.05, SKEL.knob],                  // the head of the thigh bone
  [-0.035, -0.38, -0.035, 0.035, -0.08, 0.035, SKEL.bone],           // thigh bone
  [-0.055, -0.45, -0.05, 0.055, -0.37, 0.06, SKEL.knob],             // knee
  [-0.04, -0.73, -0.035, 0.04, -0.45, 0.035, SKEL.shaft],            // shin and its thin twin
  [-0.05, -0.78, -0.06, 0.05, -0.73, 0.06, SKEL.knob],               // heel and ankle
  [-0.045, -0.78, 0.06, 0.045, -0.75, 0.16, SKEL.foot],              // toes
] });
const skelArm = (x, tag, extra) => ({ pivot: [x, 1.44, 0], tag, boxes: [
  [-0.055, -0.055, -0.055, 0.055, 0.055, 0.05, SKEL.knob],           // shoulder
  [-0.032, -0.032, 0.05, 0.032, 0.032, 0.3, SKEL.bone],              // upper arm
  [-0.05, -0.05, 0.3, 0.05, 0.05, 0.37, SKEL.knob],                  // elbow
  [-0.04, -0.028, 0.37, 0.04, 0.028, 0.6, SKEL.shaft],               // forearm, two bones side by side
  [-0.045, -0.02, 0.6, 0.045, 0.025, 0.72, SKEL.hand],               // hand
  ...extra,
] });
FARM_MODELS.skeleton_v2 = [
  skelLeg(-0.1, 'A'), skelLeg(0.1, 'B'),
  { pivot: [0, 0.78, 0], tag: 'torso', boxes: [
    [-0.16, 0.0, -0.07, 0.16, 0.11, 0.07, SKEL.knob],                 // pelvis
    [-0.03, 0.11, -0.09, 0.03, 0.74, -0.04, SKEL.spine],              // the spine at the back
    ...skelRib(0.3, 0.17, 0.09), ...skelRib(0.38, 0.19, 0.1), ...skelRib(0.46, 0.2, 0.11), ...skelRib(0.54, 0.2, 0.11), ...skelRib(0.62, 0.18, 0.1),
    [-0.025, 0.36, 0.085, 0.025, 0.65, 0.11, SKEL.bone],             // breastbone
    [-0.21, 0.66, -0.01, 0.21, 0.7, 0.04, SKEL.bone],                 // collarbones
    [-0.18, 0.5, -0.12, -0.07, 0.66, -0.09, SKEL.bone], [0.07, 0.5, -0.12, 0.18, 0.66, -0.09, SKEL.bone],   // shoulder blades
    [-0.028, 0.7, -0.05, 0.028, 0.78, 0.01, SKEL.spine],              // neck
    [-0.18, -0.18, 0.06, 0.18, 0.08, 0.075, SKEL.rag], [-0.18, -0.14, -0.075, 0.18, 0.08, -0.06, SKEL.rag],   // the rag at the hips
    [0.12, 0.42, -0.12, 0.22, 0.72, 0.12, SKEL.rag],                   // and over one shoulder
  ] },
  { pivot: [0, 1.5, 0], tag: 'head', boxes: [
    [-0.19, 0.1, -0.2, 0.19, 0.44, 0.19, SKEL.skull],                 // the skull
    [-0.15, 0.04, -0.06, 0.15, 0.12, 0.2, SKEL.ridge],                // cheekbones and the upper teeth's ridge
    [-0.13, -0.03, -0.04, 0.13, 0.05, 0.18, SKEL.jaw],                // the jaw
  ] },
  skelArm(-0.3, 'armL', [
    [-0.03, -0.09, 0.62, 0.03, 0.09, 0.69, SKEL.wood], [-0.025, 0.09, 0.6, 0.025, 0.38, 0.65, SKEL.wood], [-0.025, -0.38, 0.6, 0.025, -0.09, 0.65, SKEL.wood],
    [-0.025, 0.36, 0.52, 0.025, 0.42, 0.6, SKEL.wood], [-0.025, -0.42, 0.52, 0.025, -0.36, 0.6, SKEL.wood], [-0.008, -0.37, 0.53, 0.008, 0.37, 0.545, SKEL.string],
  ]),
  skelArm(0.3, 'armR', []),
];

// ── the spider (Dec 24, John): a cave hunter the size of a dog. A low armoured front with a cluster of eight eyes, the two
// big ones glossy, heavy fangs with pale tips; a round soft abdomen with a pale chevron down its back and short bristles;
// eight jointed legs that rise to a knee and come down to the ground, banded at each joint. It moves by
// godot/entities/spider_moves.gd (Alex cut the legs at the knee for that).
const SPID = (() => {
  const { vn3 } = FARM;
  const CHITIN = [52, 40, 34], DARK = [26, 20, 18], RUST = [104, 62, 38], PALE = [176, 150, 112], SHINE = [150, 130, 118], RED = [190, 30, 26], FANG = [214, 196, 160];
  const lit = (f, y) => f === 2 ? 1.12 : f === 3 ? 0.55 : 0.78 + 0.3 * clamp((y - 0.2) / 0.7, 0, 1);
  // bristles: short pale hairs scattered over the dark, more along the edges
  const hair = (f, px, py, seed) => hash3(px, py, f, seed) < 0.09 ? 1.45 : hash3(px, py, f, seed + 1) < 0.2 ? 0.8 : 1;
  const chitin = (f, at, px, py, base = CHITIN) => {
    const c = mix3(base, RUST, clamp(vn3(at[0], at[1], at[2], 0.12, 1001) - 0.45, 0, 0.4));
    return k3(c, lit(f, at[1]) * hair(f, px, py, 1002) * (0.9 + hash3(px, py, f, 1003) * 0.12));
  };
  // the eyes on the front of the head, [across, up, how big] as fractions of it: two big glossy ones, six small round them
  const EYES = [[0.21, 0.52, 0.15], [0.13, 0.8, 0.07], [0.33, 0.8, 0.07], [0.42, 0.3, 0.07]];
  return {
    // the round abdomen: a pale chevron down the middle of the back, darker below
    abdomen: (f, at, px, py, W, H, n) => {
      if (f === 2) {
        const u = Math.abs(n[0] - 0.5), v = n[2];
        const chev = Math.abs(((v * 4 + u * 2.4) % 1) - 0.5) < 0.12 && u < 0.28 - v * 0.12;
        if (chev) return k3(PALE, 0.85 + hash3(px, py, f, 1010) * 0.2);
        if (u < 0.04) return k3(PALE, 0.7);
      }
      return chitin(f, at, px, py, f === 3 ? DARK : CHITIN);
    },
    // the armoured front: glossy plates, a groove down the middle
    thorax: (f, at, px, py, W, H, n) => {
      if (f === 2 && Math.abs(n[0] - 0.5) < 0.05) return k3(DARK, 1.2);
      const c = chitin(f, at, px, py, DARK);
      return f === 2 && vn3(at[0], at[1], at[2], 0.08, 1012) > 0.62 ? mix3(c, SHINE, 0.35) : c;
    },
    head: (f, at, px, py, W, H, n) => {
      if (f === 4) {
        for (const [ex, ey, r] of EYES) {
          const dx = Math.abs(n[0] - 0.5) - ex, dy = (n[1] - ey) * H / W, d = Math.hypot(dx, dy);
          if (d > r) continue;
          if (r > 0.1 && dx < 0 && dy > 0 && d < r * 0.75) return [255, 206, 190];                  // the gloss in a big eye
          return k3(RED, r > 0.1 ? (d > r * 0.75 ? 0.6 : 1.1) : 0.85);
        }
      }
      return chitin(f, at, px, py, DARK);
    },
    fang: (f, at, px, py, W, H, n) => n[1] < 0.4 ? k3(FANG, 0.9 + hash3(px, py, f, 1020) * 0.12) : chitin(f, at, px, py, DARK),
    // a leg's segments: dark with a pale band at each joint, bristled
    leg: (f, at, px, py, W, H, n) => {
      if (n[0] > 0.9 || n[0] < 0.08) return k3(PALE, 0.65 * lit(f, at[1]));
      return chitin(f, at, px, py, CHITIN);
    },
    knee: (f, at, px, py, W, H, n) => k3(PALE, 0.7 * lit(f, at[1]) * hair(f, px, py, 1030)),
    shin: (f, at, px, py, W, H, n) => n[1] < 0.12 ? k3(DARK, 0.9) : n[1] > 0.88 ? k3(PALE, 0.62 * lit(f, at[1])) : chitin(f, at, px, py, CHITIN),
  };
})();
// a leg in two parts, thigh (L) and shin (S), that spider_moves.gd in the game bends at the knee: THIGH out from the hip,
// SHIN down from the knee. All eight hang on the armoured front, as a spider's do; side is -1 or +1
const SPID_THIGH = 0.5, SPID_SHIN = 0.78;
const spidLeg = (i, s) => {
  const X = (a, b) => s > 0 ? [a, b] : [-b, -a], n = i * 2 + (s > 0 ? 1 : 0), hip = [s * 0.2, 0.52, 0.24 - i * 0.09];
  const [a0, a1] = X(0, SPID_THIGH - 0.04), [k0, k1] = X(SPID_THIGH - 0.06, SPID_THIGH + 0.04);
  const down = (w, y0, y1, p) => [-w, y0, -w, w, y1, w, p];
  return [
    { pivot: hip, tag: 'L' + n, side: s, boxes: [[a0, -0.045, -0.045, a1, 0.045, 0.045, SPID.leg], [k0, -0.055, -0.055, k1, 0.055, 0.055, SPID.knee]] },
    { pivot: [hip[0] + s * SPID_THIGH, hip[1], hip[2]], tag: 'S' + n, side: s, boxes: [
      down(0.04, -0.4, 0.02, SPID.leg), down(0.045, -0.45, -0.39, SPID.knee), down(0.028, -SPID_SHIN, -0.44, SPID.shin)] },
  ];
};
FARM_MODELS.spider_v2 = [
  { pivot: [0, 0.52, 0.1], tag: 'body', boxes: [
    [-0.12, -0.1, -0.24, 0.12, 0.1, -0.12, SPID.thorax],          // the waist
    [-0.24, -0.16, -0.14, 0.24, 0.16, 0.2, SPID.thorax], [-0.17, 0.16, -0.08, 0.17, 0.21, 0.14, SPID.thorax],
  ] },
  { pivot: [0, 0.56, -0.1], tag: 'abdomen', boxes: [
    [-0.34, -0.24, -0.7, 0.34, 0.26, -0.06, SPID.abdomen], [-0.26, -0.17, -0.8, 0.26, 0.19, -0.7, SPID.abdomen], [-0.26, 0.26, -0.62, 0.26, 0.33, -0.12, SPID.abdomen],
    [-0.27, -0.3, -0.6, 0.27, -0.24, -0.14, SPID.abdomen], [-0.07, -0.12, -0.88, 0.07, 0.0, -0.8, SPID.thorax],     // its belly, and the spinnerets
  ] },
  { pivot: [0, 0.54, 0.3], tag: 'head', boxes: [
    [-0.2, -0.15, 0, 0.2, 0.17, 0.26, SPID.head], [-0.15, 0.17, 0.03, 0.15, 0.21, 0.2, SPID.thorax],
    [-0.14, -0.3, 0.2, -0.03, -0.08, 0.33, SPID.fang], [0.03, -0.3, 0.2, 0.14, -0.08, 0.33, SPID.fang],
  ] },
  ...[0, 1, 2, 3].flatMap((i) => [-1, 1].flatMap((side) => spidLeg(i, side))),
];

// ── the shambler, shaped (Dec 25, John): the same face and clothes as the quality pass, now on a body with weight to it.
// Hunched shoulders and a head pushed forward, a jaw hanging a little open, sleeves torn off at the elbow so the thin
// forearms and long hands show, a rag hanging from the belt, trousers torn at the shin over worn shoes. Same parts as
// before (A, B, torso, head, armL, armR), so its walk and reach still fit.
const ZOMB = (() => {
  const w = (fn) => (f, at, px, py, W, H, n) => fn(f, n[0], n[1], n[2], px, py, W, H);
  const skin = (f, px, py, n) => ZQ.skin(f, px, py, n[1]);
  return {
    head: w(P.zHead), body: w(P.zBody), leg: w(P.zLeg),
    // the shoulders: tunic over the hunch, darker where the back bends
    hunch: (f, at, px, py, W, H, n) => f === 2 && Math.abs(n[0] - 0.5) < 0.18 && n[2] > 0.55 ? skin(f, px, py, n) : k3(ZQ.cloth(f, px, py, n[1], 175), f === 5 ? 0.86 : 1),
    jaw: (f, at, px, py, W, H, n) => {
      if (f === 2) return k3([30, 22, 20], 1);                                         // the dark inside of the mouth
      if (f === 4 && n[1] > 0.62) return ((px >> 1) % 3 === 2) ? ZQ.pal.T : ZQ.pal.t;   // lower teeth, a few missing
      return k3(ZQ.skin(f, px, py, n[1]), 0.88);
    },
    sleeve: (f, at, px, py, W, H, n) => {
      const edge = 0.78 + hash3(px >> 1, py, f, 191) * 0.18;                          // torn off short of the elbow
      if (n[2] > edge) return f === 4 ? k3([48, 38, 26], 1) : (n[2] > edge + 0.04 ? k3([48, 38, 26], 1) : ZQ.cloth(f, px, py, n[1], 182));
      return ZQ.cloth(f, px, py, n[1], 182);
    },
    forearm: (f, at, px, py, W, H, n) => {
      if ((f === 0 || f === 1) && Math.abs(n[1] - 0.5 - Math.sin(n[2] * 8) * 0.15) < 0.07) return k3(ZQ.pal.g, 0.72);   // a dark vein
      return f === 3 ? k3(ZQ.pal.g, 0.68) : skin(f, px, py, n);
    },
    hand: (f, at, px, py, W, H, n) => f === 4 ? P.zArm(4, n[0], n[1], n[2], px, py, W, H) : k3(skin(f, px, py, n), f === 3 ? 0.72 : 0.95),
    rag: (f, at, px, py, W, H, n) => n[1] < 0.22 && hash3(px, 1, f, 193) < 0.5 ? HOLE : k3(ZQ.cloth(f, px, py, n[1], 194), 0.82),
    shoe: (f, at, px, py, W, H, n) => {
      if (f === 4 && n[0] > 0.55 && n[0] < 0.8 && n[1] < 0.6) return skin(f, px, py, n);   // a toe through the front
      return k3([40, 34, 30], (f === 2 ? 1.05 : 0.88) + hash3(px, py, f, 195) * 0.16);
    },
  };
})();
const zombLeg = (x, tag, torn) => ({ pivot: [x, 0.75, 0], tag, boxes: [
  [-0.115, -0.66, -0.11, 0.115, 0, 0.11, ZOMB.leg],
  [-0.125, -0.75, -0.13, 0.125, -0.64, 0.16, ZOMB.shoe],
  ...(torn ? [[-0.12, -0.5, 0.1, 0.02, -0.34, 0.12, ZOMB.rag]] : []),   // a flap of trouser torn loose at the shin
] });
const zombArm = (x, tag) => ({ pivot: [x, 1.375, 0], tag, boxes: [
  [-0.125, -0.125, -0.07, 0.125, 0.125, 0.3, ZOMB.sleeve],
  [-0.09, -0.095, 0.3, 0.09, 0.085, 0.6, ZOMB.forearm],
  [-0.105, -0.12, 0.6, 0.105, 0.07, 0.76, ZOMB.hand],
  [-0.11, -0.2, 0.18, 0.11, -0.12, 0.3, ZOMB.rag],                      // the torn sleeve hangs below
] });
FARM_MODELS.zombie_v2 = [
  zombLeg(-0.125, 'A', true), zombLeg(0.125, 'B', false),
  { pivot: [0, 0.75, 0], tag: 'torso', boxes: [
    [-0.24, 0, -0.12, 0.24, 0.6, 0.12, ZOMB.body],
    [-0.265, 0.5, -0.16, 0.265, 0.74, 0.11, ZOMB.hunch],              // shoulders rounded forward, the back bent
    [-0.1, -0.16, 0.115, 0.05, 0.06, 0.135, ZOMB.rag],                 // a rag hanging from the belt
  ] },
  { pivot: [0, 1.48, 0.04], tag: 'head', boxes: [
    [-0.23, 0, -0.17, 0.23, 0.46, 0.29, ZOMB.head],                   // pushed forward of the shoulders
    [-0.16, -0.08, 0.04, 0.16, 0.02, 0.27, ZOMB.jaw],                  // the jaw, hanging a little open
  ] },
  zombArm(-0.375, 'armL'), zombArm(0.375, 'armR'),
];

// ── the map maker (Dec 25, John, for Alex's towns): a deep ink-blue coat with a darker hem, a leather strap across the
// chest to the map case on the back (brass caps at both ends), a soft green cap, ink on the fingertips and a pencil
// behind one ear. Built like the other five trades, after them so every older patch keeps its place on the skin.
VILLAGER_LOOK.mapmaker = { robe: '#34456a', trim: '#232e48', apron: null, hat: '#3d5a3c', hair: '#5a3a24', skin: '#c99a76' };
{
  const V = villagerPainters('mapmaker');
  const LEATHER = [112, 72, 40], BRASS = [196, 160, 78], INK = [34, 40, 70];
  const leather = (px, py, f, k = 1) => k3(LEATHER, k * (0.86 + vn(px, py, 3, 901 + f) * 0.18));
  Object.assign(P, {
    v_mapmaker_head(f, nx, ny, nz, px, py, W, H) {
      if (f === 1 && nz > 0.35 && nz < 0.75 && Math.abs(ny - 0.6 - (nz - 0.35) * 0.3) < 0.05) return nz < 0.42 ? [60, 52, 44] : [214, 182, 70];   // a pencil behind the ear
      return V.head(f, nx, ny, nz, px, py, W, H);
    },
    v_mapmaker_robe(f, nx, ny, nz, px, py, W, H) {
      if ((f === 4 && Math.abs(ny - (0.96 - nx * 0.62)) < 0.045) || (f === 5 && Math.abs(ny - (0.34 + nx * 0.62)) < 0.045)) return leather(px, py, f);   // the strap, across front and back
      if (f === 4 && Math.abs(ny - (0.96 - nx * 0.62)) < 0.06) return k3(LEATHER, 0.6);
      if (f === 4 && nx > 0.6 && nx < 0.74 && ny > 0.62 && ny < 0.74) return hash3(px, py, 4, 902) < 0.5 ? INK : k3(INK, 1.3);   // an ink blot on the coat
      return V.robe(f, nx, ny, nz, px, py, W, H);
    },
    v_mapmaker_arm(f, nx, ny, nz, px, py, W, H) {
      if (ny < 0.07 && f !== 2) return k3(INK, 0.9 + hash3(px, py, f, 903) * 0.3);              // ink on the fingertips
      return V.arm(f, nx, ny, nz, px, py, W, H);
    },
    v_mapmaker_leg: V.leg,
    v_mapmaker_hat(f, nx, ny, nz, px, py, W, H) {
      if (f === 2 && Math.abs(nx - 0.5) < 0.08 && Math.abs(nz - 0.5) < 0.08) return k3([60, 84, 56], 0.8);   // the cap's button
      return k3(rgbOf(VILLAGER_LOOK.mapmaker.hat), (f === 3 ? 0.7 : 0.9) + vn(px, py, 3, 904 + f) * 0.14);
    },
    v_mapmaker_case(f, nx, ny, nz, px, py, W, H) {
      if (ny < 0.07 || ny > 0.93 || f === 2 || f === 3) return k3(BRASS, 0.88 + hash3(px, py, f, 905) * 0.2);   // brass caps
      if (Math.abs(ny - 0.3) < 0.03 || Math.abs(ny - 0.7) < 0.03) return leather(px, py, f, 0.7);          // stitched bands
      return leather(px, py, f);
    },
  });
  MODELS.villager_mapmaker = [
    { pivot: [0.1, 0.45, 0], tag: 'legL', boxes: [[-0.09, -0.45, -0.09, 0.09, 0, 0.09, 'v_mapmaker_leg']] },
    { pivot: [-0.1, 0.45, 0], tag: 'legR', boxes: [[-0.09, -0.45, -0.09, 0.09, 0, 0.09, 'v_mapmaker_leg']] },
    { pivot: [0, 0.4, 0], tag: 'torso', boxes: [
      [-0.24, 0, -0.15, 0.24, 0.92, 0.15, 'v_mapmaker_robe'],
      [-0.07, 0.22, -0.25, 0.07, 0.98, -0.15, 'v_mapmaker_case'],      // the map case, slung on the back
    ] },
    { pivot: [0, 1.32, 0], tag: 'head', boxes: [
      [-0.21, 0, -0.21, 0.21, 0.42, 0.21, 'v_mapmaker_head'],
      [-0.235, 0.36, -0.25, 0.235, 0.47, 0.22, 'v_mapmaker_hat'],     // a soft cap, worn a little back
      [-0.17, 0.47, -0.2, 0.17, 0.52, 0.14, 'v_mapmaker_hat'],
    ] },
    { pivot: [0.32, 1.24, 0], tag: 'armL', boxes: [[-0.08, -0.62, -0.08, 0.08, 0.04, 0.08, 'v_mapmaker_arm']] },
    { pivot: [-0.32, 1.24, 0], tag: 'armR', boxes: [[-0.08, -0.62, -0.08, 0.08, 0.04, 0.08, 'v_mapmaker_arm']] },
  ];
}

// ── the Barrow Knight with knees (Dec 25, John, for Mike's kneeling end): the same knight, each leg split at the knee
// into a thigh (A, B: hip to knee) and a shin (KA, KB: knee to foot, pivot at the knee). Moved by
// godot/entities/knight_legs.gd; the web version keeps the first one. Same paint.
FARM_MODELS.knight_v2 = (() => {
  const base = MODELS.knight.filter((p) => p.tag !== 'A' && p.tag !== 'B');
  const leg = (x, thigh, shin) => [
    { pivot: [x, 0.95, 0], tag: thigh, boxes: [[-0.1, -0.47, -0.11, 0.1, 0, 0.11, 'knGreave']] },
    { pivot: [x, 0.48, 0], tag: shin, boxes: [[-0.1, -0.48, -0.11, 0.1, 0, 0.11, 'knGreave'],
      [-0.115, -0.04, -0.125, 0.115, 0.05, 0.125, 'knPlate']] },             // a knee plate over the joint
  ];
  // FARM models take painter functions, the old table takes names: turn each name into its painter
  const fn = (name) => (f, at, px, py, W, H, n) => P[name](f, n[0], n[1], n[2], px, py, W, H);
  return [...leg(-0.14, 'A', 'KA'), ...leg(0.14, 'B', 'KB'), ...base].map((p) => ({ ...p,
    boxes: p.boxes.map((b) => typeof b[6] === 'string' ? [...b.slice(0, 6), fn(b[6])] : b) }));
})();

// ── skin atlas: one patch per face, painted texel by texel ──
let SKINS = null;
let SKIN_USED = 0;   // rows of the skin painted so far (the exporter refuses a skin that overflows)
function buildSkins() {
  if (SKINS) return SKINS;
  const cv = document.createElement('canvas'); cv.width = SKIN_SIZE; cv.height = SKIN_ROWS;
  const ctx = cv.getContext('2d'), img = ctx.createImageData(SKIN_SIZE, SKIN_ROWS), D = img.data;
  let sx = 0, sy = 0, rowH = 0;
  const GUT = 2;
  // returns per-face uv rects [u0, vBottom, u1, vTop]
  // density: texels per block (SKIN_PX; LATER_MODELS' big creatures use half, so they fit in what's left)
  const paintBox = (box, painter, density = SKIN_PX) => {
    const [x0, y0, z0, x1, y1, z1] = box, ext = [x1 - x0, y1 - y0, z1 - z0], rects = [];
    for (let f = 0; f < 6; f++) {
      const ua = f < 2 ? 2 : 0, va = f === 2 || f === 3 ? 2 : 1;
      const W = Math.max(2, Math.round(ext[ua] * density)), H = Math.max(2, Math.round(ext[va] * density));
      if (sx + W + GUT * 2 > SKIN_SIZE) { sx = 0; sy += rowH; rowH = 0; }
      const ox = sx + GUT, oy = sy + GUT, F = FACES[f], c0 = F.c[0], c1 = F.c[1], c3 = F.c[3];
      for (let py = -GUT; py < H + GUT; py++) for (let px = -GUT; px < W + GUT; px++) {
        const qx = clamp(px, 0, W - 1), qy = clamp(py, 0, H - 1), u = (qx + 0.5) / W, v = 1 - (qy + 0.5) / H;
        const n = [0, 1, 2].map((a) => c0[a] + (c1[a] - c0[a]) * u + (c3[a] - c0[a]) * v);
        const c = painter(f, n[0], n[1], n[2], qx, qy, W, H);
        const o = ((oy + py) * SKIN_SIZE + ox + px) * 4;
        D[o] = clamp(c[0], 0, 255); D[o + 1] = clamp(c[1], 0, 255); D[o + 2] = clamp(c[2], 0, 255); D[o + 3] = c.length > 3 ? c[3] : 255;
      }
      rects.push([ox / SKIN_SIZE, 1 - (oy + H) / SKIN_ROWS, (ox + W) / SKIN_SIZE, 1 - oy / SKIN_ROWS]);
      sx += W + GUT * 2; rowH = Math.max(rowH, H + GUT * 2);
    }
    return rects;
  };
  const geo = {};
  for (const [type, parts] of Object.entries(MODELS)) {
    geo[type] = parts.map((p) => {
      const g = geoNew();
      for (const b of p.boxes) boxGeoSkin(g, b, paintBox(b, P[b[6]]));
      return { geo: g, pivot: p.pivot, tag: p.tag, wool: p.wool, skin: p.skin, side: p.side };
    });
  }
  const armor = [0, 1, 2, 3].map((mat) => ARMOR_PARTS.map((pieces) => pieces.map(([tag, b]) => {
    const g = geoNew(); boxGeoSkin(g, b, paintBox(b, armorPainter(mat, b[6]))); return { tag, geo: g };
  })));
  for (const [type, parts] of Object.entries(LATE_MODELS)) {
    geo[type] = parts.map((p) => {
      const g = geoNew();
      for (const b of p.boxes) boxGeoSkin(g, b, paintBox(b, P[b[6]]));
      return { geo: g, pivot: p.pivot, tag: p.tag, wool: p.wool, skin: p.skin, side: p.side };
    });
  }
  // LATE_ARMOR: armour materials added after the first four, painted last so nothing above moves
  for (const mat of LATE_ARMOR) armor.push(ARMOR_PARTS.map((pieces) => pieces.map(([tag, b]) => {
    const g = geoNew(); boxGeoSkin(g, b, paintBox(b, armorPainter(mat, b[6]))); return { tag, geo: g };
  })));
  // LATER_MODELS: creatures added after the late armour, painted last of all, at half density (chunkier texels
  // on a body twice the size reads about the same, and the skin has little room left)
  for (const [type, parts] of Object.entries(LATER_MODELS)) {
    geo[type] = parts.map((p) => {
      const g = geoNew();
      for (const b of p.boxes) boxGeoSkin(g, b, paintBox(b, P[b[6]], SKIN_PX / 2));
      return { geo: g, pivot: p.pivot, tag: p.tag, wool: p.wool, skin: p.skin, side: p.side };
    });
  }
  // LATER_ARMOR: armour added after the Warden, painted at full density after everything else
  for (const mat of LATER_ARMOR) armor.push(ARMOR_PARTS.map((pieces) => pieces.map(([tag, b]) => {
    const g = geoNew(); boxGeoSkin(g, b, paintBox(b, armorPainter(mat, b[6]))); return { tag, geo: g };
  })));
  // the v2 player: v1's legs, then the jointed limbs (painted here, last), then v1's torso and head, in v1's order
  // so every part keeps its place in the list; a child always comes after its parent
  const limb = (p) => { const g = geoNew(); for (const b of p.boxes) boxGeoSkin(g, b, paintBox(b, P[b[6]]));
    return { geo: g, pivot: p.pivot, tag: p.tag, wool: p.wool, skin: p.skin, side: p.side, parent: p.parent }; };
  const v2 = Object.fromEntries(PLAYER_V2_LIMBS.map((p) => [p.tag, limb(p)]));
  const v1 = Object.fromEntries(geo.player.map((p) => [p.tag, p]));
  geo.player_v2 = [v2.legL, v2.shinL, v2.legR, v2.shinR, v1.torso, v1.head, v2.armL, v2.foreL, v2.armR, v2.foreR];
  // the farm animals' own models, painted last; each painter is told where on the animal the texel is
  for (const [type, parts] of Object.entries(FARM_MODELS)) {
    geo[type] = parts.map((p) => {
      const g = geoNew();
      for (const b of p.boxes) {
        const at = (nx, ny, nz) => [p.pivot[0] + lerp(b[0], b[3], nx), p.pivot[1] + lerp(b[1], b[4], ny), p.pivot[2] + lerp(b[2], b[5], nz)];
        boxGeoSkin(g, b, paintBox(b, (f, nx, ny, nz, px, py, W, H) => b[6](f, at(nx, ny, nz), px, py, W, H, [nx, ny, nz])));
      }
      return { geo: g, pivot: p.pivot, tag: p.tag, wool: p.wool, skin: p.skin, side: p.side, parent: p.parent };
    });
  }
  // the v2 villagers, after everything else
  // (boxes of one size with one painter share a patch: left and right limbs, the wood and iron of the tools)
  const shared = new Map();
  const patch = (b) => { const k = b[6] + [b[3] - b[0], b[4] - b[1], b[5] - b[2]].map((v) => v.toFixed(3)); if (!shared.has(k)) shared.set(k, paintBox(b, P[b[6]])); return shared.get(k); };
  for (const [type, parts] of Object.entries(VILLAGERS_V2)) geo[type] = parts.map((p) => {
    const g = geoNew(); for (const b of p.boxes) boxGeoSkin(g, b, patch(b));
    return { geo: g, pivot: p.pivot, tag: p.tag, parent: p.parent };
  });
  // the player's extras, last of all (Godot only; drawn with the armour, see PLAYER_EXTRAS)
  const extras = PLAYER_EXTRAS.map((e) => { const g = geoNew(); boxGeoSkin(g, e.box, paintBox(e.box, P[e.box[6]])); return { tag: e.tag, geo: g, under: e.under }; });
  SKIN_USED = sy + rowH;
  ctx.putImageData(img, 0, 0);
  return (SKINS = { canvas: cv, geo, armor, extras });
}
function boxGeoSkin(geo, box, rects) {
  const [x0, y0, z0, x1, y1, z1] = box;
  for (let f = 0; f < 6; f++) {
    const F = FACES[f], b = geo.pos.length / 3, r = rects[f];
    F.c.forEach((c, k) => {
      geo.pos.push(c[0] ? x1 : x0, c[1] ? y1 : y0, c[2] ? z1 : z0);
      geo.uv.push(FACE_UV[k][0] ? r[2] : r[0], FACE_UV[k][1] ? r[3] : r[1]);
      geo.col.push(1, 1, 1);
    });
    geo.idx.push(b, b + 1, b + 2, b, b + 2, b + 3);
  }
}
// uploads the skins and part meshes into a GL instance (the main view or the inventory preview)
function buildModels(g) {
  const S = buildSkins(), gl = g.gl, tex = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, tex);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, S.canvas);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 1);
  gl.generateMipmap(gl.TEXTURE_2D);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST_MIPMAP_NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  if (g.tex) gl.bindTexture(gl.TEXTURE_2D, g.tex);
  const parts = {};
  for (const [type, list] of Object.entries(S.geo)) parts[type] = list.map((p) => Object.assign({}, p, { mesh: g.mesh(p.geo), geo: null }));
  const armor = S.armor.map((mat) => mat.map((pieces) => pieces.map((p) => ({ tag: p.tag, mesh: g.mesh(p.geo) }))));
  return { tex, parts, armor };
}

// ── animation ──
const wrapA = (a) => { while (a > Math.PI) a -= Math.PI * 2; while (a < -Math.PI) a += Math.PI * 2; return a; };
// eases render-only animation state toward what the entity is doing
function animate(e, dt, isPlayer) {
  const A = e._a || (e._a = { yaw: e.yaw || 0, walk: 0, look: 0, lookP: 0, lookT: 0, tLook: 0, tLookP: 0, graze: 0, grazeT: 4 + Math.random() * 6, t: Math.random() * 10 });
  A.t += dt;
  const target = isPlayer ? e.bodyYaw : e.yaw;
  A.yaw += wrapA(target - A.yaw) * Math.min(1, dt * (isPlayer ? 14 : 8));
  A.walk += ((e.walking && !e.dead ? 1 : 0) - A.walk) * Math.min(1, dt * 8);
  if (!isPlayer) {
    A.lookT -= dt;
    if (A.lookT <= 0) { A.lookT = 1.5 + Math.random() * 3; A.tLook = (Math.random() - 0.5) * 1.3; A.tLookP = (Math.random() - 0.5) * 0.5; }
    // grazing animals dip their heads now and then while standing still
    if (e.type === 'sheep' || e.type === 'cow') {
      A.grazeT -= dt;
      if (A.grazeT <= 0) { A.grazeT = 6 + Math.random() * 10; A.grazeUntil = A.t + 2 + Math.random() * 2; }
    }
    const grazing = A.grazeUntil > A.t && !e.walking;
    A.graze += ((grazing ? 1 : 0) - A.graze) * Math.min(1, dt * 4);
    A.look += (A.tLook - A.look) * Math.min(1, dt * 3);
    A.lookP += (A.tLookP - A.lookP) * Math.min(1, dt * 3);
  }
  return A;
}
// per-part model matrices for an entity, relative to the world
function poseModel(type, parts, e, A) {
  const out = [], walk = A.walk, ph = e.walkPhase || 0, t = A.t;
  const sw = Math.sin(ph) * 0.75 * walk, breathe = Math.sin(t * 2.1) * 0.012;
  let base = M4.chain(M4.trans(e.x, e.y + Math.abs(Math.cos(ph)) * 0.035 * walk, e.z), M4.rotY(A.yaw));
  if (type === 'slime') { // squash on landing, stretch in the air
    const sz = (e.size || 2) / 2, st = clamp((e.vy || 0) * 0.04, -0.25, 0.3);
    base = M4.mul(base, M4.scale(sz * (1 - st * 0.5), sz * (1 + st), sz * (1 - st * 0.5)));
  }
  if (e.dead > 0) base = M4.mul(base, M4.rotZ(Math.min(1, e.dead * 3) * Math.PI / 2));
  const isP = type === 'player', sneak = isP && e.sneak ? 1 : 0;
  for (const p of parts) {
    if ((p.wool && e.sheared) || (p.skin && !e.sheared)) continue;
    let rot = null, off = null;
    switch (type === 'stalker' ? '' : p.tag) {   // (its parts are strung together in the Godot version only; here it glides)
      case 'A': rot = M4.rotX(sw); break;
      case 'B': rot = M4.rotX(-sw); break;
      case 'body': off = [0, breathe, 0]; break;
      case 'torso': if (isP && sneak) rot = M4.rotX(0.35); off = [0, breathe * 0.6 - sneak * 0.08, 0]; break;
      case 'head':
        if (isP) rot = M4.chain(M4.rotY(wrapA(e.headYaw - A.yaw)), M4.rotX(-e.pitch * 0.9));
        else if (type === 'zombie' || e.chase) rot = M4.chain(M4.rotY(A.look * 0.4), M4.rotX(-0.1));
        else rot = M4.chain(M4.rotY(A.look), M4.rotX(A.lookP + A.graze * 0.9 + Math.sin(t * 9) * 0.04 * A.graze));
        if (isP) off = [0, -sneak * 0.12, sneak * 0.12];
        break;
      case 'armL': case 'armR': {
        const R = p.tag === 'armR', side = R ? -1 : 1;
        if (type === 'tyrant') rot = M4.chain(M4.rotX(-0.15 + Math.sin(t * 1.4 + (R ? 0 : 1)) * 0.12 - (e.cast || 0) * 1.6), M4.rotZ(side * (0.18 + (e.cast || 0) * 0.3)));
        else if (type === 'skeleton') rot = M4.chain(M4.rotX(Math.sin(t * 1.1 + (R ? 0 : 2)) * 0.05 + (R ? 0 : -0.15)), M4.rotY(R ? 0.25 : -0.4));
        else if (type === 'zombie') rot = M4.chain(M4.rotX(Math.sin(t * 1.3 + (R ? 0 : 1.7)) * 0.08 - sw * 0.2 * side), M4.rotY(side * 0.05));
        else {
          let ax = -sw * side + Math.sin(t * 1.7) * 0.03 + sneak * 0.3, az = side * (0.05 + Math.sin(t * 1.1) * 0.02);
          if (isP && e.ride) { ax = -0.1; az = side * (0.75 + Math.sin(t * 2.3 + side) * 0.08); } // arms out for balance
          if (isP && e.gun) { // aiming: the right arm points where you look, the left supports two-handed guns
            const aim = -Math.PI / 2 - (e.pitch || 0) * 0.9;
            if (R) { ax = aim; az = 0; } else if (e.gunTwo) { ax = aim + 0.1; az = 0; rot = M4.chain(M4.rotY(0.55), M4.rotX(ax)); break; } else { ax = -0.15; }
          }
          if (R && e.swing > 0) { const s = Math.sin(e.swing * Math.PI); ax = -1.5 * s - 0.2; az -= s * 0.3; }
          else if (R && e.held) ax -= 0.25;
          rot = M4.chain(M4.rotX(ax), M4.rotZ(az));
          if (sneak) off = [0, -0.08, 0.06];
        }
        break;
      }
      case 'wingL': case 'wingR': rot = M4.rotY((p.tag === 'wingL' ? -1 : 1) * (0.5 + Math.sin(t * 16) * 0.55)); break;
      case 'legL': case 'legR':
        if (isP && e.ride) { rot = M4.chain(M4.rotZ(p.tag === 'legL' ? 0.22 : -0.22), M4.rotX(0.12)); break; } // wide skating stance
        rot = M4.rotX((p.tag === 'legL' ? sw : -sw) * 1.05); if (sneak) off = [0, 0, -0.12]; break;
      default:
        if (p.tag && p.tag[0] === 'L') { const i = +p.tag.slice(1), lp = Math.sin(ph + i * 1.3) * 0.35 * Math.max(walk, 0.15); rot = M4.chain(M4.rotY(((i >> 1) - 1.5) * -0.35 * p.side + lp * p.side), M4.rotZ(p.side * (-0.45 + Math.abs(lp) * 0.3))); }
    }
    let m = M4.mul(base, M4.trans(p.pivot[0] + (off ? off[0] : 0), p.pivot[1] + (off ? off[1] : 0), p.pivot[2] + (off ? off[2] : 0)));
    if (rot) m = M4.mul(m, rot);
    out.push([p.mesh, m, p.tag]);
  }
  return out;
}

Object.assign(globalThis, { PLAYER_LOOK, ARMOR_TINT, MODELS, buildSkins, buildModels, animate, poseModel, SKIN_SIZE, SKIN_ROWS, skinUsed: () => SKIN_USED });
});
