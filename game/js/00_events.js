VC.module('events', function () {
// ───────────────────────── event bus ─────────────────────────
// Gameplay announces what happened ("player:hurt", "block:broken", …); the HUD, audio and
// effects listen. Gameplay code never reaches into the DOM or the mixer itself.
// Listeners run in the order they were added. A listener may set data.stop = true to keep
// later listeners from seeing the event (used by menus that swallow a key).
const Events = {
  map: new Map(),
  on(name, fn) {
    let l = this.map.get(name);
    if (!l) this.map.set(name, (l = []));
    l.push(fn);
    return () => this.off(name, fn);
  },
  once(name, fn) { const off = this.on(name, (d) => { off(); fn(d); }); return off; },
  off(name, fn) {
    const l = this.map.get(name); if (!l) return;
    const i = l.indexOf(fn); if (i >= 0) l.splice(i, 1);
  },
  emit(name, data) {
    const l = this.map.get(name);
    if (!l || !l.length) return data;
    for (const fn of l.slice()) {
      try { fn(data); } catch (e) { console.error(`[events] ${name}:`, e); }
      if (data && data.stop) break;
    }
    return data;
  },
  has(name) { const l = this.map.get(name); return !!(l && l.length); },
};

Object.assign(globalThis, { Events });
});
