VC.module('physics', function () {
// ───────────────────────── entity physics, mobs, dropped items ─────────────────────────
const GRAVITY = VC.D.player.gravity, TERMINAL = VC.D.player.terminalVelocity;

// ent: {x,y,z, vx,vy,vz, w,h}; y is the feet. Collides with real block boxes.
function sweepAxis(world, e, axis, d) {
  if (d === 0) return false;
  const hw = e.w / 2;
  if (axis === 0) e.x += d; else if (axis === 1) e.y += d; else e.z += d;
  const minX = e.x - hw, maxX = e.x + hw, minY = e.y, maxY = e.y + e.h, minZ = e.z - hw, maxZ = e.z + hw;
  const x0 = Math.floor(minX), x1 = Math.floor(maxX - 1e-7), y0 = Math.floor(minY), y1 = Math.floor(maxY - 1e-7), z0 = Math.floor(minZ), z1 = Math.floor(maxZ - 1e-7);
  let best = null;
  for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) for (let x = x0; x <= x1; x++) {
    const b = world.box(x, y, z);
    if (!b) continue;
    if (!(minX < b[3] - 1e-7 && maxX > b[0] + 1e-7 && minY < b[4] - 1e-7 && maxY > b[1] + 1e-7 && minZ < b[5] - 1e-7 && maxZ > b[2] + 1e-7)) continue;
    const v = d > 0 ? b[axis] : b[axis + 3];
    if (best === null || (d > 0 ? v < best : v > best)) best = v;
  }
  if (best === null) return false;
  const eps = 1e-4;
  if (axis === 0) { e.x = d > 0 ? best - hw - eps : best + hw + eps; e.vx = 0; }
  else if (axis === 1) { e.y = d > 0 ? best - e.h - eps : best; e.vy = 0; if (d < 0) e.onGround = true; }
  else { e.z = d > 0 ? best - hw - eps : best + hw + eps; e.vz = 0; }
  return true;
}
function moveEntity(world, e, dt, stepH = 0) {
  e.onGround = false; e.hitWall = false;
  const steps = Math.max(1, Math.ceil(Math.max(Math.abs(e.vx), Math.abs(e.vy), Math.abs(e.vz)) * dt / 0.35));
  const sdt = dt / steps;
  for (let i = 0; i < steps; i++) {
    sweepAxis(world, e, 1, e.vy * sdt);
    const sx = e.x, sz = e.z, dx = e.vx * sdt, dz = e.vz * sdt;
    const hx = sweepAxis(world, e, 0, dx), hz = sweepAxis(world, e, 2, dz);
    if ((hx || hz) && stepH > 0 && e.onGround) {
      // try climbing a low step (slabs, beds, farmland)
      const keep = { x: e.x, y: e.y, z: e.z, vx: e.vx, vz: e.vz };
      const vy = e.vy;
      e.x = sx; e.z = sz;
      sweepAxis(world, e, 1, stepH);
      const sxh = sweepAxis(world, e, 0, dx), szh = sweepAxis(world, e, 2, dz);
      sweepAxis(world, e, 1, -stepH - 0.01);
      const gained = Math.hypot(e.x - sx, e.z - sz) > Math.hypot(keep.x - sx, keep.z - sz) + 1e-3;
      if (!gained) Object.assign(e, keep);
      else { e.vx = sxh ? 0 : dx / sdt; e.vz = szh ? 0 : dz / sdt; e.onGround = true; }
      e.vy = vy;
      if (!gained) e.hitWall = true;
    } else if (hx || hz) e.hitWall = true;
  }
  if (!e.onGround && e.vy <= 0) {
    // resting contact check (vy may be exactly 0)
    const t = { x: e.x, y: e.y, z: e.z, w: e.w, h: e.h, vx: 0, vy: 0, vz: 0, onGround: false };
    sweepAxis(world, t, 1, -0.02);
    if (t.onGround) e.onGround = true;
  }
}
function supportedAt(world, e, x, z) {
  const t = { x, y: e.y, z, w: e.w, h: e.h, vx: 0, vy: 0, vz: 0, onGround: false };
  sweepAxis(world, t, 1, -0.6);
  return t.onGround;
}
function liquidAt(world, e, dy = 0.4) {
  const id = world.getBlock(Math.floor(e.x), Math.floor(e.y + dy), Math.floor(e.z));
  return id === B.WATER ? 'water' : id === B.LAVA ? 'lava' : null;
}
function boxOverlapsBlock(e, bx, by, bz) {
  const hw = e.w / 2;
  return e.x + hw > bx && e.x - hw < bx + 1 && e.y + e.h > by && e.y < by + 1 && e.z + hw > bz && e.z - hw < bz + 1;
}
function rayEntity(ox, oy, oz, dx, dy, dz, e) {
  const hw = e.w / 2, h = rayAABB(ox, oy, oz, dx, dy, dz, e.x - hw, e.y, e.z - hw, e.x + hw, e.y + e.h, e.z + hw);
  return h ? h.t : null;
}

// creature stats and drop tables come from data/mobs.js
// a drop entry is [item, min, max, chance, condition]; conditions: "unsheared", "small" (slimes)
function dropsFn(list) {
  const table = list.map(([item, min, max, chance = 1, cond]) => [itemRef(item), min, max, chance, cond]);
  return (r, m) => {
    const out = [];
    for (const [id, min, max, chance, cond] of table) {
      if (cond === 'small' && m && m.size > 1) continue;
      let n = chance >= 1 || r() < chance ? min + Math.floor(r() * (max - min + 1)) : 0;
      if (cond === 'unsheared' && m && m.sheared) n = 0;
      out.push([id, n]);
    }
    return out;
  };
}
const MOB_TYPES = {};
for (const [k, d] of Object.entries(VC.D.mobs)) MOB_TYPES[k] = Object.assign({}, d, { drops: dropsFn(d.drops) });
let mobSerial = 1;
function makeMob(type, x, y, z) {
  const T = MOB_TYPES[type];
  return {
    kind: 'mob', id: mobSerial++, type, x, y, z, vx: 0, vy: 0, vz: 0, w: T.w, h: T.h, hp: T.hp, yaw: Math.random() * Math.PI * 2,
    onGround: false, hitWall: false, liquid: null, hurt: 0, dead: 0, ai: 0, walking: false, attackCd: 0, walkPhase: 0,
    kbx: 0, kbz: 0, burn: 0, panic: 0, angry: 0, sheared: false, regrow: 0, soundT: 4 + Math.random() * 12, state: 'idle', stateT: 0,
  };
}
// ── creature brains: an explicit state machine per mob ──
//   idle ⇄ wander            (timers pick a new heading every few seconds)
//   idle/wander → chase      (hostile, can see/reach you) · → kite for archers, who keep their distance
//   any → flee               (struck animals bolt for a few seconds) · chase/kite/flee → wander/idle when it ends
//   any → dead
const MOB_STATES = ['idle', 'wander', 'flee', 'chase', 'kite', 'dead'];
function setMobState(m, s) { if (m.state !== s) { m.state = s; m.stateT = 0; } }
// returns 'attack' when the mob hits the player this step, 'shoot' when an archer fires
function updateMob(world, m, dt, player, ctx) {
  const T = MOB_TYPES[m.type];
  let result = null;
  m.stateT = (m.stateT || 0) + dt;
  if (m.dead > 0) { setMobState(m, 'dead'); m.dead += dt; m.vx *= 0.9; m.vz *= 0.9; }
  else {
    m.ai -= dt; m.attackCd -= dt; m.panic -= dt; m.angry -= dt;
    if (m.sheared) { m.regrow -= dt; if (m.regrow <= 0) m.sheared = false; }
    const dx = player.x - m.x, dz = player.z - m.z, dist = Math.hypot(dx, dz);
    // transitions
    const hostileNow = T.hostile && (m.type !== 'spider' || ctx.dark || m.angry > 0);
    const sensed = hostileNow && ctx.canTarget && dist < (m.type === 'spider' ? 16 : 24) && Math.abs(player.y - m.y) < 8;
    if (sensed) setMobState(m, T.ranged ? 'kite' : 'chase');
    else if (m.panic > 0) setMobState(m, 'flee');
    else if (m.state !== 'idle' && m.state !== 'wander') setMobState(m, m.walking ? 'wander' : 'idle');
    // behaviour for the current state
    switch (m.state) {
      case 'kite': // archers keep their distance and shoot when they can see you
        m.yaw = Math.atan2(dx, dz); m.walking = dist > 10 || (dist < 5 && Math.random() < 0.5);
        if (dist < 5) m.yaw += Math.PI;
        if (dist < 17 && m.attackCd <= 0 && ctx.sees) { m.attackCd = 1.8 + Math.random() * 0.8; result = 'shoot'; }
        break;
      case 'chase': {
        m.yaw = Math.atan2(dx, dz); m.walking = dist > 0.8;
        if (m.type === 'spider' && m.onGround && dist < 4 && dist > 1.5 && m.attackCd <= 0.3 && Math.random() < dt * 2) { m.vy = 6.5; m.kbx = (dx / dist) * 5; m.kbz = (dz / dist) * 5; }
        const reach = m.type === 'spider' ? 1.6 : 1.4;
        if (dist < reach && Math.abs(player.y - m.y) < 1.7 && m.attackCd <= 0) { m.attackCd = 1.0; result = 'attack'; }
        break;
      }
      case 'flee':
        if (m.ai <= 0) { m.yaw += (Math.random() - 0.5) * 2; m.ai = 0.5; }
        m.walking = true;
        break;
      default: // idle / wander
        if (m.ai <= 0) {
          m.ai = 2 + Math.random() * 4;
          m.walking = Math.random() < 0.55;
          if (m.walking) m.yaw = Math.random() * Math.PI * 2;
          // villagers potter about their village and head home if they stray
          if (m.home) {
            const hx = m.home[0] - m.x, hz = m.home[1] - m.z;
            if (Math.hypot(hx, hz) > 14) { m.walking = true; m.yaw = Math.atan2(hx, hz) + (Math.random() - 0.5) * 0.6; }
            if (player && Math.hypot(player.x - m.x, player.z - m.z) < 3) { m.walking = false; m.yaw = Math.atan2(player.x - m.x, player.z - m.z); }
          }
          setMobState(m, m.walking ? 'wander' : 'idle');
        }
    }
    const chase = m.state === 'chase' || m.state === 'kite';
    // don't wander off cliffs
    if (m.walking && !chase && m.onGround) {
      const fx = Math.floor(m.x + Math.sin(m.yaw) * 0.9), fz = Math.floor(m.z + Math.cos(m.yaw) * 0.9), fy = Math.floor(m.y);
      const cliff = !world.isSolid(fx, fy - 1, fz) && !world.isSolid(fx, fy - 2, fz) && !world.isSolid(fx, fy - 3, fz) && !world.isSolid(fx, fy, fz);
      const lava = world.getBlock(fx, fy, fz) === B.LAVA || world.getBlock(fx, fy - 1, fz) === B.LAVA;
      if (cliff || lava) { m.yaw += Math.PI * (0.6 + Math.random() * 0.8); }
    }
    let sp = (m.walking ? T.speed : 0) * (m.panic > 0 ? 1.9 : 1) * (m.liquid ? 0.6 : 1);
    if (T.hops) { // slimes move in hops: still on the ground, gliding in the air
      if (m.onGround) { sp = 0; m.hopT = (m.hopT || 0) - ctx.dt; if (m.walking && m.hopT <= 0) { m.vy = 6 + (m.size || 1) * 0.6; m.hopT = 0.6 + Math.random() * 0.8; } }
      else sp *= 1.3;
    }
    m.vx = Math.sin(m.yaw) * sp + m.kbx; m.vz = Math.cos(m.yaw) * sp + m.kbz;
  }
  m.kbx *= Math.pow(0.02, dt); m.kbz *= Math.pow(0.02, dt);
  m.liquid = liquidAt(world, m, Math.min(0.6, m.h * 0.5));
  if (T.flies && !m.dead) { // hover at head height when hunting, drift gently otherwise
    const ty = (player && ctx.canTarget && Math.hypot(player.x - m.x, player.z - m.z) < 24 ? player.y + 1.1 : m.y + Math.sin((m.walkPhase || 0) * 0.3) * 0.3);
    m.vy += ((ty - m.y) * 3 - m.vy) * Math.min(1, dt * 4);
  } else if (m.liquid) m.vy = Math.min(m.vy + 18 * dt, 2.2); else m.vy = Math.max(m.vy - GRAVITY * dt, -TERMINAL);
  moveEntity(world, m, dt, 0.6);
  if (m.hitWall && m.onGround && m.walking && !m.dead) m.vy = 8.2;
  else if (m.type === 'spider' && m.hitWall && m.walking && !m.dead) m.vy = Math.max(m.vy, 3.2); // spiders climb walls
  if (m.walking && !m.dead) m.walkPhase += dt * (m.type === 'spider' ? 14 : 9); else m.walkPhase *= 0.8;
  if (m.hurt > 0) m.hurt -= dt;
  return result;
}

function makeDrop(id, count, x, y, z, dur, toss) {
  const a = Math.random() * Math.PI * 2, s = toss ? 0 : 1.6;
  return { kind: 'item', id, count, dur, x, y, z, w: 0.25, h: 0.25, vx: Math.cos(a) * s * Math.random(), vy: 3.5, vz: Math.sin(a) * s * Math.random(), age: 0, delay: toss ? 1.2 : 0.4, spin: Math.random() * 6 };
}
function updateDrop(world, d, dt, player, canTake) {
  d.age += dt; d.delay -= dt; d.spin += dt * 2;
  const dx = player.x - d.x, dy = player.y + 0.8 - d.y, dz = player.z - d.z, dist = Math.hypot(dx, dy, dz);
  if (d.delay <= 0 && dist < 3 && canTake) { const k = 9 * dt / Math.max(dist, 0.3); d.vx += dx * k; d.vy += dy * k; d.vz += dz * k; }
  if (liquidAt(world, d, 0.1)) {
    d.vy = Math.min(d.vy + 20 * dt, 1.2);
    const f = world.flowAt && world.flowAt(Math.floor(d.x), Math.floor(d.y + 0.1), Math.floor(d.z));
    if (f) { d.vx += (f[0] * 2 - d.vx) * Math.min(1, dt * 3); d.vz += (f[2] * 2 - d.vz) * Math.min(1, dt * 3); }
  } else d.vy = Math.max(d.vy - GRAVITY * 0.8 * dt, -20);
  moveEntity(world, d, dt);
  if (d.onGround) { d.vx *= Math.pow(0.002, dt); d.vz *= Math.pow(0.002, dt); }
  return d.delay <= 0 && dist < 1.3;
}
Object.assign(globalThis, { GRAVITY, TERMINAL, sweepAxis, moveEntity, supportedAt, liquidAt, boxOverlapsBlock, rayEntity, MOB_TYPES, MOB_STATES, setMobState, makeMob, updateMob, makeDrop, updateDrop });
});
