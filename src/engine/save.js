// Save system. Persists worlds to localStorage and supports exporting/importing
// a portable .vcw (Voxelcraft World) JSON file so worlds carry across game
// versions. A stable SAVE_VERSION + forward-compatible loader keep old saves
// working: unknown fields are ignored, missing fields get defaults.
export const SAVE_VERSION = 1;
const KEY_PREFIX = "voxelcraft.world.";
const INDEX_KEY = "voxelcraft.index";

export class SaveManager {
  constructor() {
    this.autosaveInterval = 5 * 60 * 1000; // 5 minutes
    this._timer = null;
    this.currentName = null;
  }

  // Build a portable save object from the live game state.
  snapshot(name, world, player, inventory) {
    return {
      format: "voxelcraft-world",
      version: SAVE_VERSION,
      name,
      savedAt: new Date().toISOString(),
      seed: world.seed,
      world: world.serialize(),
      player: player.serialize(),
      inventory: inventory.serialize(),
    };
  }

  // Normalize any (possibly older/newer) save into the current shape.
  migrate(data) {
    if (!data || typeof data !== "object") throw new Error("Invalid save file");
    if (data.format !== "voxelcraft-world" && !data.world) {
      throw new Error("Not a Voxelcraft world file");
    }
    return {
      version: SAVE_VERSION,
      name: data.name || "Imported World",
      savedAt: data.savedAt || new Date().toISOString(),
      seed: data.seed !== undefined ? data.seed : (data.world && data.world.seed) || 1337,
      world: data.world || { seed: data.seed || 1337, edits: {} },
      player: data.player || null,
      inventory: data.inventory || null,
    };
  }

  listWorlds() {
    try {
      return JSON.parse(localStorage.getItem(INDEX_KEY) || "[]");
    } catch {
      return [];
    }
  }

  _updateIndex(name, meta) {
    const list = this.listWorlds().filter((w) => w.name !== name);
    list.push(Object.assign({ name }, meta));
    list.sort((a, b) => (b.savedAt || "").localeCompare(a.savedAt || ""));
    localStorage.setItem(INDEX_KEY, JSON.stringify(list));
  }

  saveLocal(name, snapshot) {
    try {
      localStorage.setItem(KEY_PREFIX + name, JSON.stringify(snapshot));
      this._updateIndex(name, { savedAt: snapshot.savedAt, seed: snapshot.seed });
      return true;
    } catch (e) {
      console.error("Save failed:", e);
      return false;
    }
  }

  loadLocal(name) {
    const raw = localStorage.getItem(KEY_PREFIX + name);
    if (!raw) return null;
    return this.migrate(JSON.parse(raw));
  }

  deleteLocal(name) {
    localStorage.removeItem(KEY_PREFIX + name);
    const list = this.listWorlds().filter((w) => w.name !== name);
    localStorage.setItem(INDEX_KEY, JSON.stringify(list));
  }

  // Export the snapshot as a downloadable .vcw file (works in browser).
  exportFile(snapshot) {
    const blob = new Blob([JSON.stringify(snapshot, null, 0)], {
      type: "application/json",
    });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    const safe = (snapshot.name || "world").replace(/[^a-z0-9_-]+/gi, "_");
    a.download = safe + ".vcw";
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  // Read an imported File object -> normalized snapshot (Promise).
  importFile(file) {
    return new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => {
        try {
          resolve(this.migrate(JSON.parse(reader.result)));
        } catch (e) {
          reject(e);
        }
      };
      reader.onerror = reject;
      reader.readAsText(file);
    });
  }

  startAutosave(callback) {
    this.stopAutosave();
    this._timer = setInterval(() => {
      try {
        callback();
      } catch (e) {
        console.error("Autosave error", e);
      }
    }, this.autosaveInterval);
  }

  stopAutosave() {
    if (this._timer) {
      clearInterval(this._timer);
      this._timer = null;
    }
  }
}
