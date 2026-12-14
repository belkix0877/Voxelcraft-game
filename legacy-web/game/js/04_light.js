VC.module('light', function () {
// ───────────────────────── light engine ─────────────────────────
// Works on a padded 48×48×64 volume (the chunk and its 8 neighbours). Light travels at most
// 15 blocks, so this is exact for the centre chunk.
const PW = 48, PA = PW * PW, PVOL = PA * CH;

function buildVolume(chunks) {
  const vol = new Uint8Array(PVOL);
  for (let ci = 0; ci < 9; ci++) {
    const src = chunks[ci]; if (!src) continue;
    const ox = (ci % 3) * CS, oz = Math.floor(ci / 3) * CS;
    for (let y = 0; y < CH; y++) for (let lz = 0; lz < CS; lz++) {
      const s = lz * CS + y * CS * CS;
      vol.set(src.subarray(s, s + CS), ox + (oz + lz) * PW + y * PA);
    }
  }
  return vol;
}

function computeLight(vol) {
  const sky = new Uint8Array(PVOL), blk = new Uint8Array(PVOL);
  const Q = PVOL; const q = new Int32Array(Q);
  let head = 0, tail = 0, n = 0;
  // sunlight straight down each column
  for (let z = 0; z < PW; z++) for (let x = 0; x < PW; x++) {
    let l = 15, i = x + z * PW + (CH - 1) * PA;
    for (let y = CH - 1; y >= 0; y--, i -= PA) {
      const id = vol[i];
      if (T_OPAQUE[id]) break; // everything below stays 0
      if (T_ATT[id]) l = l > T_ATT[id] + 1 ? l - T_ATT[id] - 1 : 0;
      sky[i] = l;
    }
  }
  // seed spreading where a lit cell borders a darker see-through cell
  for (let y = 0; y < CH; y++) for (let z = 0; z < PW; z++) {
    let i = z * PW + y * PA;
    for (let x = 0; x < PW; x++, i++) {
      const l = sky[i];
      if (l < 2) continue;
      const t = l - 1;
      if ((x > 0 && sky[i - 1] < t && !T_OPAQUE[vol[i - 1]]) || (x < PW - 1 && sky[i + 1] < t && !T_OPAQUE[vol[i + 1]]) ||
          (z > 0 && sky[i - PW] < t && !T_OPAQUE[vol[i - PW]]) || (z < PW - 1 && sky[i + PW] < t && !T_OPAQUE[vol[i + PW]]) ||
          (y > 0 && sky[i - PA] < t && !T_OPAQUE[vol[i - PA]])) { q[tail++] = i; if (tail === Q) tail = 0; n++; }
    }
  }
  function spread(L) {
    while (n > 0) {
      const i = q[head++]; if (head === Q) head = 0; n--;
      const l = L[i]; if (l <= 1) continue;
      const x = i % PW, z = ((i / PW) | 0) % PW, y = (i / PA) | 0;
      for (let d = 0; d < 6; d++) {
        let j;
        if (d === 0) { if (x === 0) continue; j = i - 1; } else if (d === 1) { if (x === PW - 1) continue; j = i + 1; }
        else if (d === 2) { if (z === 0) continue; j = i - PW; } else if (d === 3) { if (z === PW - 1) continue; j = i + PW; }
        else if (d === 4) { if (y === 0) continue; j = i - PA; } else { if (y === CH - 1) continue; j = i + PA; }
        const id = vol[j];
        if (T_OPAQUE[id]) continue;
        const nl = l - 1 - T_ATT[id];
        if (nl > L[j]) { L[j] = nl; q[tail++] = j; if (tail === Q) tail = 0; n++; }
      }
    }
  }
  spread(sky);
  head = tail = n = 0;
  for (let i = 0; i < PVOL; i++) { const e = T_EMIT[vol[i]]; if (e) { blk[i] = e; q[tail++] = i; if (tail === Q) tail = 0; n++; } }
  spread(blk);
  return { sky, blk };
}
// centre chunk light packed as (sky << 4) | block, chunk index order
function packCenterLight(sky, blk) {
  const out = new Uint8Array(VOL);
  for (let y = 0; y < CH; y++) for (let z = 0; z < CS; z++) for (let x = 0; x < CS; x++) {
    const i = x + CS + (z + CS) * PW + y * PA;
    out[x + z * CS + y * CS * CS] = (sky[i] << 4) | blk[i];
  }
  return out;
}
Object.assign(globalThis, { PW, PA, PVOL, buildVolume, computeLight, packCenterLight });
}, true);
