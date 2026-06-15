// Voxelcraft main game orchestrator: Three.js setup, chunk streaming,
// input, mining/placing, mobs, day/night, crafting/furnace logic, HUD,
// menus, and saving (including 5-minute autosave + on-exit save).
import * as THREE from "../vendor/three.module.js";
import { World, CHUNK_SIZE, WORLD_HEIGHT, SEA_LEVEL } from "./engine/world.js";
import { BLOCKS, AIR, byName, MAT, TOOL } from "./engine/blocks.js";
import { TextureAtlas } from "./engine/textures.js";
import { Player } from "./engine/player.js";
import { Inventory } from "./engine/inventory.js";
import { Sounds } from "./engine/sounds.js";
import { MobManager } from "./engine/mobs.js";
import { SaveManager } from "./engine/save.js";
import { SMELTING, matchRecipe } from "./engine/crafting.js";
import * as I from "./engine/items.js";
import { UI } from "./ui.js";

const DAY_LENGTH = 600; // seconds for a full day/night cycle

export class Game {
  constructor() {
    this.canvas = document.getElementById("game");
    this.renderer = new THREE.WebGLRenderer({ canvas: this.canvas, antialias: true });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(72, 1, 0.1, 1000);
    this.atlas = new TextureAtlas();
    this.sounds = new Sounds();
    this.saver = new SaveManager();
    this.inventory = new Inventory();
    this.renderDistance = 7;
    this.loadedChunks = new Map(); // key -> {opaque, trans}
    this.furnaces = {}; // "x,y,z" -> furnace state
    this.running = false;
    this.worldName = null;
    this.time = 0.25; // start at morning
    this.keys = {};
    this.mining = null; // {x,y,z, progress, total}
    this._buildHighlight();
    this._clock = new THREE.Clock();
    this._chunkBudget = 2;
    this._lastHungerTick = 0;
    this._stepDistance = 0;
  }

  async init() {
    await this.atlas.load();
    this.materials = World.createMaterials(THREE, this.atlas);
    await this.sounds.init();
    this._setupLights();
    this._setupInput();
    this.ui = new UI(this);
    this.mobs = new MobManager(null, this.scene);
    // Debug/console handles (also used by automated tests)
    this.__items = I;
    this.__BLOCKS = BLOCKS;
    this.__byName = byName;
    this.__matchRecipe = matchRecipe;
    window.addEventListener("resize", () => this._resize());
    this._resize();
    // Show main menu
    this.showMenu();
    // Continuous render so menu/scene is alive
    this._loop();
  }

  _setupLights() {
    this.ambient = new THREE.AmbientLight(0xffffff, 0.7);
    this.scene.add(this.ambient);
    this.sun = new THREE.DirectionalLight(0xffffff, 0.8);
    this.sun.position.set(50, 100, 30);
    this.scene.add(this.sun);
  }

  _buildHighlight() {
    const geo = new THREE.BoxGeometry(1.002, 1.002, 1.002);
    const edges = new THREE.EdgesGeometry(geo);
    this.highlight = new THREE.LineSegments(
      edges,
      new THREE.LineBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.5 })
    );
    this.highlight.visible = false;
    this.scene.add(this.highlight);
  }

  _resize() {
    const w = window.innerWidth;
    const h = window.innerHeight;
    this.renderer.setSize(w, h);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
  }

  // ---------------- world lifecycle ----------------
  showMenu() {
    this.running = false;
    document.exitPointerLock && document.exitPointerLock();
    this.ui.showMainMenu(this.saver.listWorlds(), {
      newWorld: (seed, mode) => this.newWorld(seed, mode),
      loadWorld: (name) => this.loadWorld(name),
      deleteWorld: (name) => {
        this.saver.deleteLocal(name);
        this.showMenu();
      },
      importWorld: (file) => this.importWorld(file),
    });
  }

  _hashSeed(str) {
    if (!str) return (Math.random() * 0xffffffff) >>> 0;
    if (/^-?\d+$/.test(str)) return parseInt(str, 10) >>> 0;
    let h = 2166136261;
    for (let i = 0; i < str.length; i++) {
      h ^= str.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    return h >>> 0;
  }

  newWorld(seedStr, mode) {
    const seed = this._hashSeed(seedStr);
    this.world = new World(seed);
    this.mobs.world = this.world;
    this.player = new Player(this.world, this.camera);
    this.player.gameMode = mode || "survival";
    this.inventory = new Inventory();
    if (mode === "creative") this._fillCreative();
    else this._starterKit();
    this.furnaces = {};
    this.worldName = this._uniqueName("New World");
    // place player on surface at spawn
    this._spawnPlayer(0, 0);
    this._startGame();
  }

  _uniqueName(base) {
    const existing = new Set(this.saver.listWorlds().map((w) => w.name));
    if (!existing.has(base)) return base;
    let i = 2;
    while (existing.has(base + " " + i)) i++;
    return base + " " + i;
  }

  _starterKit() {
    // survival starts empty (authentic), but give a crafting table to help
    this.inventory.add(byName("Crafting Table"), 1);
  }

  _fillCreative() {
    const palette = [
      byName("Grass Block"), byName("Dirt"), byName("Stone"), byName("Cobblestone"),
      byName("Oak Log"), byName("Oak Planks"), byName("Oak Leaves"), byName("Sand"),
      byName("Glass"), byName("Bricks"), byName("Crafting Table"), byName("Furnace"),
      byName("TNT"), byName("Glowstone"), byName("Obsidian"), byName("White Wool"),
      byName("Red Wool"), byName("Blue Wool"),
    ];
    palette.forEach((id, i) => {
      if (i < 36) this.inventory.slots[i] = { id, count: 64 };
    });
  }

  _spawnPlayer(x, z) {
    // ensure chunk exists then find top
    this.world.getChunk(Math.floor(x / CHUNK_SIZE), Math.floor(z / CHUNK_SIZE));
    let top = this.world.columnTop(x, z);
    if (top < SEA_LEVEL) top = SEA_LEVEL;
    this.player.pos.set(x + 0.5, top + 2, z + 0.5);
  }

  loadWorld(name) {
    const snap = this.saver.loadLocal(name);
    if (!snap) {
      this.ui.toast("Failed to load world");
      return;
    }
    this._applySnapshot(snap, name);
  }

  async importWorld(file) {
    try {
      const snap = await this.saver.importFile(file);
      const name = this._uniqueName(snap.name || "Imported World");
      // persist imported world locally so it shows in the list
      snap.name = name;
      this.saver.saveLocal(name, snap);
      this._applySnapshot(snap, name);
      this.ui.toast("Imported: " + name);
    } catch (e) {
      this.ui.toast("Import failed: " + e.message);
    }
  }

  _applySnapshot(snap, name) {
    this.world = new World(snap.seed);
    this.world.load(snap.world);
    this.mobs.world = this.world;
    this.player = new Player(this.world, this.camera);
    this.player.load(snap.player);
    this.inventory = new Inventory();
    this.inventory.load(snap.inventory);
    this.furnaces = (snap.world && snap.world.furnaces) || {};
    this.worldName = name;
    if (!snap.player) this._spawnPlayer(0, 0);
    this._startGame();
  }

  _startGame() {
    this.ui.hideMenu();
    this.mobs.clear();
    this._clearChunks();
    this.running = true;
    this.scene.background = new THREE.Color(0x9fc4ff);
    this.scene.fog = new THREE.Fog(0x9fc4ff, this.renderDistance * CHUNK_SIZE * 0.55, this.renderDistance * CHUNK_SIZE * 0.95);
    this.updateHotbarUI();
    this.ui.updateHUD(this.player);
    // autosave every 5 minutes
    this.saver.startAutosave(() => {
      if (this.running) {
        this.saveWorld(true);
      }
    });
    this._lockPointer();
  }

  saveWorld(isAuto) {
    if (!this.world) return;
    // attach furnace state into world serialization
    const worldData = this.world.serialize();
    worldData.furnaces = this.furnaces;
    const snap = this.saver.snapshot(this.worldName, this.world, this.player, this.inventory);
    snap.world = worldData;
    this.saver.saveLocal(this.worldName, snap);
    this.ui.toast(isAuto ? "Auto-saved" : "World saved");
  }

  exportWorld() {
    const worldData = this.world.serialize();
    worldData.furnaces = this.furnaces;
    const snap = this.saver.snapshot(this.worldName, this.world, this.player, this.inventory);
    snap.world = worldData;
    this.saver.exportFile(snap);
  }

  quitToMenu() {
    this.saveWorld(false);
    this.saver.stopAutosave();
    this.running = false;
    this._clearChunks();
    this.mobs.clear();
    this.showMenu();
  }

  // ---------------- input ----------------
  _setupInput() {
    document.addEventListener("keydown", (e) => this._onKey(e, true));
    document.addEventListener("keyup", (e) => this._onKey(e, false));
    this.canvas.addEventListener("mousedown", (e) => this._onMouseDown(e));
    document.addEventListener("mouseup", (e) => this._onMouseUp(e));
    document.addEventListener("mousemove", (e) => this._onMouseMove(e));
    this.canvas.addEventListener("click", () => {
      if (this.running && !this.ui.isOpen()) {
        this._lockPointer();
        this.sounds.resume();
      }
    });
    document.addEventListener("wheel", (e) => {
      if (!this.running || this.ui.isOpen()) return;
      const dir = Math.sign(e.deltaY);
      this.inventory.selected = (this.inventory.selected + dir + 9) % 9;
      this.updateHotbarUI();
    });
    document.addEventListener("contextmenu", (e) => e.preventDefault());
  }

  _onKey(e, down) {
    const k = e.key.toLowerCase();
    if (down && k === "e") {
      if (this.ui.screen === "inventory" || this.ui.screen === "furnace") this.ui.closeScreen();
      else if (!this.ui.isOpen() && this.running) this._openInventory();
      return;
    }
    if (down && k === "escape") {
      if (this.ui.screen === "inventory" || this.ui.screen === "furnace") this.ui.closeScreen();
      else if (this.ui.screen === "pause") this._resume();
      else if (this.running) this._pause();
      return;
    }
    if (this.ui.isOpen()) return;
    this.keys[k] = down;
    if (this.player) this.player.keys = this.keys;
    if (this.player) this.player.sprint = !!this.keys["control"] || this._doubleW;
    // hotbar number keys
    if (down && k >= "1" && k <= "9") {
      this.inventory.selected = parseInt(k, 10) - 1;
      this.updateHotbarUI();
    }
    // creative fly toggle (double space handled simply with 'f')
    if (down && k === "f" && this.player && this.player.gameMode === "creative") {
      this.player.fly = !this.player.fly;
      this.ui.toast(this.player.fly ? "Flying: ON" : "Flying: OFF");
    }
    if (down && k === "g" && this.player) {
      // toggle game mode (debug/convenience)
      this.player.gameMode = this.player.gameMode === "creative" ? "survival" : "creative";
      this.ui.toast("Mode: " + this.player.gameMode);
      this.ui.updateHUD(this.player);
    }
  }

  _openInventory() {
    document.exitPointerLock();
    // detect adjacent crafting table within reach for 3x3
    const hit = this.player.raycast();
    let hasTable = false;
    if (hit && BLOCKS[hit.id].interactive === "crafting") hasTable = true;
    this.ui.openInventory(hasTable);
  }

  _pause() {
    document.exitPointerLock();
    this.ui.showPauseMenu({
      resume: () => this._resume(),
      save: () => this.saveWorld(false),
      exportWorld: () => this.exportWorld(),
      quit: () => this.quitToMenu(),
      getRenderDistance: () => this.renderDistance,
      setRenderDistance: (v) => this._setRenderDistance(v),
      getVolume: () => this.sounds.volume,
      setVolume: (v) => this.sounds.setVolume(v),
    });
  }

  _resume() {
    this.ui.hideMenu();
    this._lockPointer();
  }

  // Pointer lock can reject (window not focused / not user-gesture). Swallow
  // the rejection so it never surfaces as an uncaught error.
  _lockPointer() {
    if (!this.canvas.requestPointerLock) return;
    try {
      const r = this.canvas.requestPointerLock();
      if (r && typeof r.catch === "function") r.catch(() => {});
    } catch (e) {
      /* ignore */
    }
  }

  _setRenderDistance(v) {
    this.renderDistance = v;
    this.scene.fog.near = v * CHUNK_SIZE * 0.55;
    this.scene.fog.far = v * CHUNK_SIZE * 0.95;
  }

  _onMouseMove(e) {
    if (!this.running || this.ui.isOpen()) return;
    if (document.pointerLockElement !== this.canvas) return;
    const s = 0.0025;
    this.player.addLook(e.movementX * s, e.movementY * s);
  }

  _onMouseDown(e) {
    if (!this.running || this.ui.isOpen()) return;
    if (document.pointerLockElement !== this.canvas) return;
    if (e.button === 0) this._leftDown = true;
    if (e.button === 2) this._rightClick();
  }

  _onMouseUp(e) {
    if (e.button === 0) {
      this._leftDown = false;
      this.mining = null;
    }
  }

  // ---------------- block interaction ----------------
  _rightClick() {
    const hit = this.player.raycast();
    if (!hit) return;
    const block = BLOCKS[hit.id];
    // interactive blocks (unless sneaking)
    if (block.interactive && !this.keys["shift"]) {
      if (block.interactive === "crafting") {
        document.exitPointerLock();
        this.ui.openInventory(true);
      } else if (block.interactive === "furnace") {
        document.exitPointerLock();
        const key = hit.block.join(",");
        if (!this.furnaces[key]) this.furnaces[key] = this._newFurnace();
        this.ui.openFurnace(this.furnaces[key]);
      }
      return;
    }
    // eat food
    const sel = this.inventory.selectedItem();
    if (sel && I.itemDef(sel.id) && I.itemDef(sel.id).food && this.player.gameMode !== "creative") {
      if (this.player.hunger < 20) {
        this.player.hunger = Math.min(20, this.player.hunger + I.itemDef(sel.id).food);
        this.inventory.removeFromSlot(this.inventory.selected, 1);
        this.sounds.play("eat");
        this.updateHotbarUI();
        return;
      }
    }
    // place block
    this._placeBlock(hit);
  }

  _newFurnace() {
    return { input: null, fuel: null, output: null, cook: 0, cookMax: 10, fuelLeft: 0, fuelMax: 0 };
  }

  _placeBlock(hit) {
    const sel = this.inventory.selectedItem();
    if (!sel || !I.isBlock(sel.id)) return;
    const [px, py, pz] = hit.place;
    const target = this.world.getBlock(px, py, pz);
    if (target !== AIR && !BLOCKS[target].liquid) return;
    // don't place inside the player
    const feetX = Math.floor(this.player.pos.x);
    const feetZ = Math.floor(this.player.pos.z);
    const feetY = Math.floor(this.player.pos.y);
    for (let dy = 0; dy < 2; dy++) {
      if (px === feetX && pz === feetZ && py === feetY + dy) return;
    }
    this.world.setBlock(px, py, pz, sel.id);
    if (BLOCKS[sel.id].interactive === "furnace") {
      this.furnaces[px + "," + py + "," + pz] = this._newFurnace();
    }
    if (this.player.gameMode !== "creative") {
      this.inventory.removeFromSlot(this.inventory.selected, 1);
    }
    this.sounds.dig(BLOCKS[sel.id].sound);
    this.updateHotbarUI();
    this._refreshChunkAt(px, pz);
  }

  _miningTime(block, toolItem) {
    if (block.unbreakable) return Infinity;
    if (this.player.gameMode === "creative") return 0;
    let time = block.hardness * 1.5;
    let toolTier = TOOL.NONE;
    let toolKind = MAT.NONE;
    if (toolItem && I.itemDef(toolItem.id) && I.itemDef(toolItem.id).tool) {
      const td = I.itemDef(toolItem.id);
      toolTier = td.tier;
      toolKind = td.kind;
    }
    const correctTool = block.tool !== MAT.NONE && toolKind === block.tool;
    if (correctTool) {
      const mult = [1, 1.5, 2.5, 4, 5, 8][toolTier] || 1;
      time /= mult;
    } else if (block.tool !== MAT.NONE) {
      time *= 1.5; // wrong tool penalty
    }
    return Math.max(0.05, time);
  }

  _canHarvest(block, toolItem) {
    if (block.needs === TOOL.NONE) return true;
    if (this.player.gameMode === "creative") return true;
    if (!toolItem || !I.itemDef(toolItem.id) || !I.itemDef(toolItem.id).tool) return false;
    const td = I.itemDef(toolItem.id);
    return td.kind === block.tool && td.tier >= block.needs;
  }

  _updateMining(dt) {
    if (!this._leftDown || this.ui.isOpen()) {
      this.mining = null;
      return;
    }
    const hit = this.player.raycast();
    if (!hit) {
      this.mining = null;
      return;
    }
    // attack mob if one is in the way and close
    const mob = this.mobs.hitMob(this.player, 4);
    if (mob) {
      // single swing per click handled via cooldown
      if (!this._swung) {
        const sel = this.inventory.selectedItem();
        let dmg = 1;
        if (sel && I.itemDef(sel.id) && I.itemDef(sel.id).damage) dmg = I.itemDef(sel.id).damage;
        mob.hurt(dmg, this.sounds);
        this._swung = true;
        setTimeout(() => (this._swung = false), 350);
      }
      this.mining = null;
      return;
    }
    const block = BLOCKS[hit.id];
    const key = hit.block.join(",");
    if (!this.mining || this.mining.key !== key) {
      const tool = this.inventory.selectedItem();
      this.mining = { key, pos: hit.block, progress: 0, total: this._miningTime(block, tool) };
    }
    this.mining.progress += dt;
    // dig sound throttle
    this._digSoundT = (this._digSoundT || 0) - dt;
    if (this._digSoundT <= 0) {
      this.sounds.dig(block.sound);
      this._digSoundT = 0.28;
    }
    if (this.mining.progress >= this.mining.total) {
      this._breakBlock(hit.block, block);
      this.mining = null;
    }
  }

  _breakBlock(pos, block) {
    const [x, y, z] = pos;
    if (block.unbreakable) return;
    const tool = this.inventory.selectedItem();
    // explosive
    if (block.explosive) {
      this._explode(x, y, z, 4);
      return;
    }
    this.world.setBlock(x, y, z, AIR);
    // furnace cleanup + drops
    const key = x + "," + y + "," + z;
    if (this.furnaces[key]) {
      const f = this.furnaces[key];
      for (const it of [f.input, f.fuel, f.output]) {
        if (it) this.inventory.add(it.id, it.count);
      }
      delete this.furnaces[key];
    }
    // drops (survival)
    if (this.player.gameMode !== "creative") {
      if (this._canHarvest(block, tool)) {
        const dropId = this._resolveDrop(block);
        if (dropId !== null) {
          const left = this.inventory.add(dropId, 1);
          if (left === 0) this.sounds.play("pickup", { gain: 0.5 });
        }
      }
      // damage tool durability
      if (tool && I.itemDef(tool.id) && I.itemDef(tool.id).tool) {
        tool.dur = (tool.dur === undefined ? I.itemDef(tool.id).durability : tool.dur) - 1;
        if (tool.dur <= 0) {
          this.inventory.removeFromSlot(this.inventory.selected, 1);
        }
      }
    }
    this.sounds.dig(block.sound);
    this.updateHotbarUI();
    this._refreshChunkAt(x, z);
    // gravity: drop sand/gravel above
    this._applyGravity(x, y + 1, z);
  }

  _resolveDrop(block) {
    // map block drop names to item/block ids
    const name = block.drop;
    const special = {
      "Coal": I.COAL, "Diamond": I.DIAMOND, "Redstone": I.REDSTONE, "Emerald": I.EMERALD,
    };
    if (special[name] !== undefined) return special[name];
    const bid = byName(name);
    if (bid !== undefined) return bid;
    return block.id;
  }

  _applyGravity(x, y, z) {
    // make stacked sand/gravel fall one block if air below
    for (let yy = y; yy < WORLD_HEIGHT; yy++) {
      const id = this.world.getBlock(x, yy, z);
      if (id === AIR) break;
      if (!BLOCKS[id].gravity) break;
      // find resting spot
      let ny = yy;
      while (ny > 0 && this.world.getBlock(x, ny - 1, z) === AIR) ny--;
      if (ny !== yy) {
        this.world.setBlock(x, yy, z, AIR);
        this.world.setBlock(x, ny, z, id);
        this._refreshChunkAt(x, z);
      }
    }
  }

  _explode(cx, cy, cz, radius) {
    this.sounds.play("explode");
    for (let x = -radius; x <= radius; x++) {
      for (let y = -radius; y <= radius; y++) {
        for (let z = -radius; z <= radius; z++) {
          if (x * x + y * y + z * z > radius * radius) continue;
          const bx = cx + x, by = cy + y, bz = cz + z;
          const id = this.world.getBlock(bx, by, bz);
          if (id !== AIR && !BLOCKS[id].unbreakable) {
            this.world.setBlock(bx, by, bz, AIR);
            delete this.furnaces[bx + "," + by + "," + bz];
          }
        }
      }
    }
    // refresh affected chunks
    for (let x = -radius - 1; x <= radius + 1; x += CHUNK_SIZE) {
      for (let z = -radius - 1; z <= radius + 1; z += CHUNK_SIZE) {
        this._refreshChunkAt(cx + x, cz + z);
      }
    }
    this._refreshChunkAt(cx, cz);
    // damage player if close
    const d = this.player.pos.distanceTo(new THREE.Vector3(cx, cy, cz));
    if (d < radius + 2) this.player.damage(Math.floor((radius + 2 - d) * 4));
  }

  // ---------------- chunk streaming ----------------
  _chunkKey(cx, cz) {
    return cx + "," + cz;
  }

  _refreshChunkAt(x, z) {
    const cx = Math.floor(x / CHUNK_SIZE);
    const cz = Math.floor(z / CHUNK_SIZE);
    const c = this.world.getChunk(cx, cz);
    if (c) c.dirty = true;
    // neighbors handled by world.setBlock dirty marks
  }

  _streamChunks() {
    if (!this.player) return;
    const pcx = Math.floor(this.player.pos.x / CHUNK_SIZE);
    const pcz = Math.floor(this.player.pos.z / CHUNK_SIZE);
    const R = this.renderDistance;
    let built = 0;
    // build/refresh nearest-first
    const candidates = [];
    for (let dx = -R; dx <= R; dx++) {
      for (let dz = -R; dz <= R; dz++) {
        const dist = dx * dx + dz * dz;
        if (dist > R * R) continue;
        candidates.push({ cx: pcx + dx, cz: pcz + dz, d: dist });
      }
    }
    candidates.sort((a, b) => a.d - b.d);
    for (const c of candidates) {
      if (built >= this._chunkBudget) break;
      const key = this._chunkKey(c.cx, c.cz);
      const chunk = this.world.getChunk(c.cx, c.cz);
      const existing = this.loadedChunks.get(key);
      if (!existing || chunk.dirty) {
        this.world.buildMesh(chunk, this.atlas, this.materials);
        // remove old meshes
        if (existing) {
          if (existing.opaque) this.scene.remove(existing.opaque);
          if (existing.trans) this.scene.remove(existing.trans);
        }
        if (chunk.opaqueMesh) this.scene.add(chunk.opaqueMesh);
        if (chunk.transMesh) this.scene.add(chunk.transMesh);
        this.loadedChunks.set(key, { opaque: chunk.opaqueMesh, trans: chunk.transMesh });
        built++;
      }
    }
    // unload far chunks
    const maxD = (R + 2) * (R + 2);
    for (const [key, meshes] of this.loadedChunks) {
      const [cx, cz] = key.split(",").map(Number);
      const dx = cx - pcx;
      const dz = cz - pcz;
      if (dx * dx + dz * dz > maxD) {
        if (meshes.opaque) this.scene.remove(meshes.opaque);
        if (meshes.trans) this.scene.remove(meshes.trans);
        if (meshes.opaque) meshes.opaque.geometry.dispose();
        if (meshes.trans) meshes.trans.geometry.dispose();
        this.loadedChunks.delete(key);
        // free chunk data far away to limit memory
        this.world.chunks.delete(key);
      }
    }
  }

  _clearChunks() {
    for (const [, meshes] of this.loadedChunks) {
      if (meshes.opaque) {
        this.scene.remove(meshes.opaque);
        meshes.opaque.geometry.dispose();
      }
      if (meshes.trans) {
        this.scene.remove(meshes.trans);
        meshes.trans.geometry.dispose();
      }
    }
    this.loadedChunks.clear();
    if (this.world) this.world.chunks.clear();
  }

  // ---------------- day/night ----------------
  _updateDayNight(dt) {
    this.time = (this.time + dt / DAY_LENGTH) % 1;
    // sun angle
    const angle = this.time * Math.PI * 2;
    const sunY = Math.sin(angle - Math.PI / 2);
    this.sun.position.set(Math.cos(angle - Math.PI / 2) * 100, sunY * 100, 40);
    // daylight 0..1 (night floor 0.15)
    const daylight = Math.max(0.15, sunY * 0.5 + 0.55);
    this.daylight = daylight;
    // tint shared materials
    const d = daylight;
    this.materials.opaque.color.setRGB(d, d, d);
    this.materials.trans.color.setRGB(d, d, d);
    this.ambient.intensity = 0.3 + daylight * 0.6;
    this.sun.intensity = daylight * 0.7;
    // sky color
    const day = new THREE.Color(0x9fc4ff);
    const night = new THREE.Color(0x0a0e1f);
    const sky = night.clone().lerp(day, Math.max(0, (daylight - 0.15) / 0.85));
    this.scene.background = sky;
    if (this.scene.fog) this.scene.fog.color = sky;
  }

  isNight() {
    return this.daylight !== undefined && this.daylight < 0.35;
  }

  // ---------------- furnace logic ----------------
  _updateFurnaces(dt) {
    for (const key in this.furnaces) {
      const f = this.furnaces[key];
      const recipe = f.input ? SMELTING[f.input.id] : null;
      const canCook = recipe && (!f.output || (f.output.id === recipe.id && f.output.count < 64));
      // consume fuel if needed
      if (f.fuelLeft <= 0 && canCook && f.fuel) {
        const burn = this._fuelValue(f.fuel.id);
        if (burn > 0) {
          f.fuelLeft = burn;
          f.fuelMax = burn;
          f.fuel.count -= 1;
          if (f.fuel.count <= 0) f.fuel = null;
        }
      }
      if (f.fuelLeft > 0) {
        f.fuelLeft -= dt;
        if (canCook) {
          f.cook += dt;
          if (f.cook >= f.cookMax) {
            f.cook = 0;
            // produce output
            if (!f.output) f.output = { id: recipe.id, count: recipe.count };
            else f.output.count += recipe.count;
            f.input.count -= 1;
            if (f.input.count <= 0) f.input = null;
          }
        } else {
          f.cook = Math.max(0, f.cook - dt);
        }
      } else {
        f.cook = Math.max(0, f.cook - dt);
      }
    }
    // Keep the open furnace UI (if any) in sync with progress/output.
    this.ui.furnaceTick();
  }

  _fuelValue(id) {
    const def = I.itemDef(id);
    if (def && def.fuel) return def.fuel * 10; // coal: 8 -> 80s
    if (id === byName("Oak Planks")) return 15;
    if (id === byName("Oak Log")) return 15;
    if (id === I.STICK) return 5;
    return 0;
  }

  // ---------------- HUD ----------------
  selectHotbar(i) {
    this.inventory.selected = i;
    this.updateHotbarUI();
  }

  updateHotbarUI() {
    this.ui.updateHotbar(this.inventory);
  }

  _updateSurvival(dt) {
    if (this.player.gameMode === "creative") return;
    // hunger drain
    this._lastHungerTick += dt;
    // step sounds + hunger from movement
    const moving = (this.keys["w"] || this.keys["a"] || this.keys["s"] || this.keys["d"]) && this.player.onGround;
    if (moving) {
      this.sounds.step();
      this._stepDistance += dt;
    }
    if (this._lastHungerTick > 4) {
      this._lastHungerTick = 0;
      if (this._stepDistance > 2) {
        this.player.hunger = Math.max(0, this.player.hunger - 1);
        this._stepDistance = 0;
      }
    }
    // regen / starve
    this._regenTick = (this._regenTick || 0) + dt;
    if (this._regenTick > 4) {
      this._regenTick = 0;
      if (this.player.hunger >= 18 && this.player.health < 20) {
        this.player.heal(1);
      } else if (this.player.hunger <= 0 && this.player.health > 1) {
        this.player.damage(1);
      }
    }
    // cactus / contact damage
    const bx = Math.floor(this.player.pos.x);
    const bz = Math.floor(this.player.pos.z);
    for (let dy = 0; dy < 2; dy++) {
      const b = this.world.getBlock(bx, Math.floor(this.player.pos.y) + dy, bz);
      if (b !== AIR && BLOCKS[b].damage) {
        this._cactusT = (this._cactusT || 0) + dt;
        if (this._cactusT > 0.5) {
          this.player.damage(1);
          this._cactusT = 0;
        }
      }
    }
    // death
    if (this.player.health <= 0 && !this._dead) {
      this._dead = true;
      this.sounds.play("hurt");
      this.ui.toast("You died! Respawning...");
      setTimeout(() => {
        this.player.health = 20;
        this.player.hunger = 20;
        this._spawnPlayer(0, 0);
        this._dead = false;
      }, 1500);
    }
  }

  // ---------------- main loop ----------------
  _loop() {
    requestAnimationFrame(() => this._loop());
    const dt = Math.min(this._clock.getDelta(), 0.1);
    this._lastDt = dt;
    if (this.running && !this.ui.isOpen()) {
      this.player.update(dt);
    }
    if (this.running) {
      this._updateDayNight(dt);
      this._streamChunks();
      this._updateMining(dt);
      this._updateFurnaces(dt);
      this.mobs.update(dt, this.player, this.sounds, this.isNight());
      // collect mob drops
      const drops = this.mobs.collectDrops();
      for (const d of drops) this.inventory.add(d, 1);
      if (drops.length) this.updateHotbarUI();
      this._updateSurvival(dt);
      // block highlight
      const hit = this.ui.isOpen() ? null : this.player.raycast();
      if (hit) {
        this.highlight.visible = true;
        this.highlight.position.set(hit.block[0] + 0.5, hit.block[1] + 0.5, hit.block[2] + 0.5);
      } else {
        this.highlight.visible = false;
      }
      this.ui.updateHUD(this.player);
      this._updateDebug();
    }
    this.renderer.render(this.scene, this.camera);
  }

  _updateDebug() {
    if (!this._dbgT) this._dbgT = 0;
    this._dbgT++;
    if (this._dbgT % 10 !== 0) return;
    const p = this.player.pos;
    const fps = Math.round(1 / Math.max(0.0001, this._lastDt || 0.016));
    const t = Math.floor(this.time * 24);
    this.ui.setDebug(
      `Voxelcraft | FPS ${fps} | XYZ ${p.x.toFixed(1)} ${p.y.toFixed(1)} ${p.z.toFixed(1)} | ` +
      `chunks ${this.loadedChunks.size} | mobs ${this.mobs.mobs.length} | ` +
      `time ${t}:00 ${this.isNight() ? "🌙" : "☀"} | ${this.player.gameMode}`
    );
  }
}
