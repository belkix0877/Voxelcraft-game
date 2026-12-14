VC.module('spawn', function () {
// ───────────────────────── spawn manager ─────────────────────────
// Decides where and when creatures appear and disappear, from the rules in data/spawns.js.
// Gameplay calls Spawner.update(dt, ctx) once per step; ctx = { world, player, mobs,
// difficulty, bosses, light(x, y, z) }. New mobs are announced as "mob:spawned".
const R = VC.D.spawns;
const pick = (pairs) => { let r = Math.random(); for (const [t, p] of pairs) { if ((r -= p) <= 0) return t; } return pairs[0][0]; };
const around = (P, [d0, d1]) => { const a = Math.random() * Math.PI * 2, d = d0 + Math.random() * (d1 - d0); return [Math.floor(P.x + Math.cos(a) * d), Math.floor(P.z + Math.sin(a) * d)]; };

const Spawner = {
  timer: 0,
  // drops mobs that are dead, too far away or not allowed on this difficulty
  despawn(mobs, P, difficulty) {
    const D = R.despawn;
    return mobs.filter((m) => {
      const T = MOB_TYPES[m.type], d = Math.hypot(m.x - P.x, m.z - P.z);
      if (T.boss) return m.dead < 1.6 && d < D.boss;
      if (T.hostile && (difficulty === 'peaceful' || d > D.hostile)) return false;
      return m.dead < 0.8 && d < D.passive && m.y > -20;
    });
  },
  update(dt, ctx) {
    this.timer -= dt;
    if (this.timer > 0) return;
    this.timer = R.interval;
    const { world: w, player: P, mobs } = ctx;
    const add = (m, group) => { mobs.push(m); Events.emit('mob:spawned', { mob: m, group }); return m; };
    this.villagers(w, P, mobs, add);
    for (const b of R.bosses) {
      if (w.dim === b.dim && !ctx.bosses[b.type] && Math.hypot(P.x, P.z) < b.radius && !mobs.some((m) => m.type === b.type)) spawnBoss(b.type, ...b.at);
    }
    const count = (hostile) => { let n = 0; for (const m of mobs) if (!!MOB_TYPES[m.type].hostile === hostile) n++; return n; };
    for (const g of R.groups) {
      if (!g.dims.includes(w.dim || 'over')) continue;
      if (g.hostile && ctx.difficulty === 'peaceful') continue;
      if (count(g.hostile) >= g.cap) continue;
      for (let i = 0; i < g.tries; i++) if (this.tryGroup(g, w, P, ctx, add)) break;
    }
  },
  // one attempt at one random spot; true when something spawned
  tryGroup(g, w, P, ctx, add) {
    const [x, z] = around(P, g.dist);
    if (!w.isReady(x, z)) return false;
    const surf = w.surfaceY(x, z);
    if (g.where === 'grass') {
      if (w.getBlock(x, surf, z) !== B.GRASS || w.light(x, surf + 1, z).sky < g.minSky) return false;
      const type = pick(g.types), herd = g.herd[0] + Math.floor(Math.random() * (g.herd[1] - g.herd[0] + 1));
      for (let k = 0; k < herd; k++) {
        const hx = x + Math.floor(Math.random() * 3) - 1, hz = z + Math.floor(Math.random() * 3) - 1, hy = w.surfaceY(hx, hz);
        if (w.getBlock(hx, hy + 1, hz) === 0 && w.getBlock(hx, hy + 2, hz) === 0 && T_SOLID[w.getBlock(hx, hy, hz)]) add(makeMob(type, hx + 0.5, hy + 1, hz + 0.5), g.name);
      }
      return true;
    }
    if (g.where === 'dark') {
      const y = Math.random() < 1 - g.caveChance ? surf + 1 : clamp(Math.floor(P.y + (Math.random() - 0.5) * 32), 2, surf);
      if (w.getBlock(x, y, z) !== 0 || w.getBlock(x, y + 1, z) !== 0 || !T_SOLID[w.getBlock(x, y - 1, z)] || w.getBlock(x, y - 1, z) === B.LEAVES) return false;
      if (ctx.light(x, y, z) > g.maxLight) return false;
      const type = pick(g.types), m = makeMob(type, x + 0.5, y, z + 0.5);
      if (type === 'slime') setSlimeSize(m, 2);
      add(m, g.name);
      return true;
    }
    // surface: any solid ground that isn't lava
    const y = surf + 1, ground = w.getBlock(x, y - 1, z);
    if (y < 3 || w.getBlock(x, y, z) || w.getBlock(x, y + 1, z) || !T_SOLID[ground] || ground === B.LAVA) return false;
    const type = pick(g.types);
    add(makeMob(type, x + 0.5, MOB_TYPES[type].flies ? y + 1.5 : y, z + 0.5), g.name);
    return true;
  },
  // villagers live in their village: they appear when you come near and none are about
  villagers(w, P, mobs, add) {
    const r = R.villageRadius;
    if (!(w.genVer > 1 && w.dim === 'over')) return;
    for (const v of villagesNear(w.gen, P.x - r, P.z - r, P.x + r, P.z + r)) {
      if (Math.hypot(v.x - P.x, v.z - P.z) > r || !w.isReady(v.x, v.z) || mobs.some((m) => m.village === v.id)) continue;
      for (const res of villageResidents(v)) {
        const x = Math.floor(res.x), z = Math.floor(res.z);
        if (!w.isReady(x, z)) continue;
        const m = makeMob('villager', res.x, w.surfaceY(x, z) + 1, res.z);
        Object.assign(m, { prof: res.prof, home: [v.x, v.z], village: v.id, vi: res.vi, trades: villagerTrades(res.prof, v.id, res.vi) });
        add(m, 'village');
      }
    }
  },
};

Object.assign(globalThis, { Spawner });
});
