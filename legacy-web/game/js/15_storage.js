VC.module('storage', function () {
// ───────────────────────── world saves: IndexedDB with localStorage fallback ─────────────────────────
const Store = {
  db: null, fallback: false,
  open() {
    return new Promise((resolve) => {
      let req;
      try { req = indexedDB.open('voxelcraft', 1); } catch (e) { this.fallback = true; resolve(); return; }
      req.onupgradeneeded = () => { const db = req.result; db.createObjectStore('meta', { keyPath: 'id' }); db.createObjectStore('data'); };
      req.onsuccess = () => { this.db = req.result; resolve(); };
      req.onerror = () => { this.fallback = true; resolve(); };
      req.onblocked = () => { this.fallback = true; resolve(); };
    });
  },
  tx(stores, mode, fn) {
    return new Promise((resolve, reject) => {
      const t = this.db.transaction(stores, mode); let out;
      t.oncomplete = () => resolve(out); t.onerror = () => reject(t.error); t.onabort = () => reject(t.error);
      out = fn(t);
    });
  },
  lsGet(k) { try { return JSON.parse(localStorage.getItem(k)); } catch (e) { return null; } },
  async list() {
    if (this.fallback) return (this.lsGet('voxelcraft.worlds') || []).sort((a, b) => b.lastPlayed - a.lastPlayed);
    const all = await this.tx(['meta'], 'readonly', (t) => { const r = t.objectStore('meta').getAll(); return r; });
    return (all.result || []).sort((a, b) => b.lastPlayed - a.lastPlayed);
  },
  async get(id) {
    if (this.fallback) return this.lsGet('voxelcraft.world.' + id);
    const r = await this.tx(['data'], 'readonly', (t) => t.objectStore('data').get(id));
    return r.result || null;
  },
  async put(meta, data) {
    if (this.fallback) {
      const list = (this.lsGet('voxelcraft.worlds') || []).filter((m) => m.id !== meta.id); list.push(meta);
      localStorage.setItem('voxelcraft.world.' + meta.id, JSON.stringify(data));
      localStorage.setItem('voxelcraft.worlds', JSON.stringify(list));
      return;
    }
    await this.tx(['meta', 'data'], 'readwrite', (t) => { t.objectStore('meta').put(meta); t.objectStore('data').put(data, meta.id); });
  },
  async del(id) {
    if (this.fallback) {
      localStorage.removeItem('voxelcraft.world.' + id);
      localStorage.setItem('voxelcraft.worlds', JSON.stringify((this.lsGet('voxelcraft.worlds') || []).filter((m) => m.id !== id)));
      return;
    }
    await this.tx(['meta', 'data'], 'readwrite', (t) => { t.objectStore('meta').delete(id); t.objectStore('data').delete(id); });
  },
  // brings a v1 single-slot save into the world list once
  async migrateV1() {
    try {
      if (localStorage.getItem('voxelcraft.migrated.v2')) return;
      const raw = localStorage.getItem('voxelcraft.save.v1');
      if (raw) {
        const s = JSON.parse(raw);
        const id = 'w' + Date.now().toString(36);
        await this.put({ id, name: 'My first world', seed: s.seed, mode: s.mode, lastPlayed: Date.now(), created: Date.now(), day: 1 }, s);
      }
      localStorage.setItem('voxelcraft.migrated.v2', '1');
    } catch (e) { console.warn('v1 migration skipped', e); }
  },
};
Object.assign(globalThis, { Store });
});
