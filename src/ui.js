// UI layer: builds and updates all DOM overlays (HUD, hotbar, health/hunger,
// inventory + crafting grid, furnace, main menu, pause menu, world list,
// toasts). Talks to the Game via a small set of callbacks/state.
import { BLOCKS } from "./engine/blocks.js";
import { isBlock, ITEMS, itemName, itemDef } from "./engine/items.js";
import { matchRecipe, SMELTING } from "./engine/crafting.js";

function iconTexture(id) {
  if (isBlock(id)) {
    const t = BLOCKS[id].tex;
    return t.all || t.side || t.top || "stone";
  }
  return ITEMS[id] ? ITEMS[id].icon : "stone";
}
export function iconUrl(id) {
  return "assets/textures/" + iconTexture(id) + ".png";
}

function el(tag, cls, parent) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (parent) parent.appendChild(e);
  return e;
}

export class UI {
  constructor(game) {
    this.game = game;
    this.root = document.getElementById("ui");
    this.screen = null; // "inventory" | "furnace" | null
    this.cursor = null; // {id, count} being dragged
    this.craftGrid = new Array(9).fill(null);
    this.activeFurnace = null;
    this._build();
  }

  _build() {
    this.root.innerHTML = "";
    // crosshair
    this.crosshair = el("div", "crosshair", this.root);
    // hand / break overlay handled in 3D
    // HUD container
    this.hud = el("div", "hud", this.root);
    this.healthBar = el("div", "stat-bar health", this.hud);
    this.hungerBar = el("div", "stat-bar hunger", this.hud);
    this.hotbar = el("div", "hotbar", this.hud);
    this.hotbarSlots = [];
    for (let i = 0; i < 9; i++) {
      const slot = el("div", "slot hotbar-slot", this.hotbar);
      slot.dataset.index = i;
      this.hotbarSlots.push(slot);
      slot.addEventListener("click", () => this.game.selectHotbar(i));
    }
    this.itemLabel = el("div", "item-label", this.root);
    this.debug = el("div", "debug", this.root);
    this.toastBox = el("div", "toast-box", this.root);

    // Modal overlay (inventory/furnace/menus)
    this.overlay = el("div", "overlay hidden", this.root);
    this.overlay.addEventListener("mousedown", (e) => {
      if (e.target === this.overlay) this.closeScreen();
    });
    this.panel = el("div", "panel", this.overlay);

    // global cursor item follower
    this.cursorEl = el("div", "cursor-item hidden", this.root);
    window.addEventListener("mousemove", (e) => {
      this.cursorEl.style.left = e.clientX + "px";
      this.cursorEl.style.top = e.clientY + "px";
    });
  }

  // ---------- HUD ----------
  updateHUD(player) {
    // hearts
    const hp = player.health;
    let html = "";
    for (let i = 0; i < 10; i++) {
      const full = hp >= (i + 1) * 2;
      const half = !full && hp >= i * 2 + 1;
      html += `<span class="heart ${full ? "full" : half ? "half" : "empty"}">${full ? "❤" : half ? "❤" : "🖤"}</span>`;
    }
    if (player.gameMode === "creative") html = '<span class="creative-tag">Creative</span>';
    this.healthBar.innerHTML = html;
    // hunger
    let hu = "";
    const hg = player.hunger;
    for (let i = 0; i < 10; i++) {
      const full = hg >= (i + 1) * 2;
      hu += `<span class="food ${full ? "full" : "empty"}">🍖</span>`;
    }
    this.hungerBar.innerHTML = player.gameMode === "creative" ? "" : hu;
  }

  updateHotbar(inventory) {
    for (let i = 0; i < 9; i++) {
      const slot = this.hotbarSlots[i];
      slot.classList.toggle("selected", i === inventory.selected);
      this._renderSlot(slot, inventory.slots[i]);
    }
    const sel = inventory.slots[inventory.selected];
    if (sel) {
      this.itemLabel.textContent = itemName(sel.id);
      this.itemLabel.classList.add("show");
      clearTimeout(this._labelTimer);
      this._labelTimer = setTimeout(() => this.itemLabel.classList.remove("show"), 1500);
    }
  }

  _renderSlot(slotEl, item) {
    slotEl.innerHTML = "";
    if (!item) return;
    const img = el("img", "slot-icon", slotEl);
    img.src = iconUrl(item.id);
    img.draggable = false;
    if (item.count > 1) {
      const c = el("span", "slot-count", slotEl);
      c.textContent = item.count;
    }
    // durability bar for tools
    const def = itemDef(item.id);
    if (def && def.tool && item.dur !== undefined && item.dur < def.durability) {
      const bar = el("div", "dura-bar", slotEl);
      const fill = el("div", "dura-fill", bar);
      const pct = item.dur / def.durability;
      fill.style.width = pct * 100 + "%";
      fill.style.background = pct > 0.5 ? "#5d5" : pct > 0.25 ? "#dd5" : "#d55";
    }
  }

  setDebug(text) {
    this.debug.textContent = text;
  }

  toast(msg) {
    const t = el("div", "toast", this.toastBox);
    t.textContent = msg;
    setTimeout(() => t.classList.add("show"), 10);
    setTimeout(() => {
      t.classList.remove("show");
      setTimeout(() => t.remove(), 400);
    }, 2500);
  }

  // ---------- cursor item ----------
  _renderCursor() {
    if (!this.cursor) {
      this.cursorEl.classList.add("hidden");
      return;
    }
    this.cursorEl.classList.remove("hidden");
    this.cursorEl.innerHTML = "";
    const img = el("img", "slot-icon", this.cursorEl);
    img.src = iconUrl(this.cursor.id);
    if (this.cursor.count > 1) {
      const c = el("span", "slot-count", this.cursorEl);
      c.textContent = this.cursor.count;
    }
  }

  // ---------- inventory / crafting ----------
  openInventory(hasTable) {
    this.screen = "inventory";
    this.hasTable = hasTable;
    this.overlay.classList.remove("hidden");
    this._renderInventoryPanel();
  }

  _renderInventoryPanel() {
    const inv = this.game.inventory;
    const dim = this.hasTable ? 3 : 2;
    this.panel.innerHTML = "";
    this.panel.className = "panel inventory-panel";
    const title = el("h2", null, this.panel);
    title.textContent = this.hasTable ? "Crafting Table" : "Inventory";

    // crafting area
    const craftArea = el("div", "craft-area", this.panel);
    const grid = el("div", "craft-grid", craftArea);
    grid.style.gridTemplateColumns = `repeat(${dim}, 48px)`;
    this.craftSlots = [];
    for (let i = 0; i < dim * dim; i++) {
      const s = el("div", "slot", grid);
      this.craftSlots.push(s);
      this._wireSlot(s, () => this.craftGrid, i, dim);
    }
    el("div", "craft-arrow", craftArea).textContent = "➜";
    const outWrap = el("div", "craft-output", craftArea);
    this.craftOutSlot = el("div", "slot output-slot", outWrap);
    this.craftOutSlot.addEventListener("click", () => this._takeCraftOutput(dim));

    // main inventory (3 rows of 9, slots 9..35)
    const main = el("div", "inv-grid", this.panel);
    this.mainSlots = [];
    for (let i = 9; i < 36; i++) {
      const s = el("div", "slot", main);
      this.mainSlots.push({ el: s, idx: i });
      this._wireSlot(s, () => inv.slots, i);
    }
    // hotbar row (slots 0..8)
    const hb = el("div", "inv-hotbar", this.panel);
    this.invHotbarSlots = [];
    for (let i = 0; i < 9; i++) {
      const s = el("div", "slot", hb);
      this.invHotbarSlots.push({ el: s, idx: i });
      this._wireSlot(s, () => inv.slots, i);
    }
    this._refreshInventory(dim);
  }

  _wireSlot(slotEl, getArray, index, craftDim) {
    slotEl.addEventListener("mousedown", (e) => {
      e.preventDefault();
      const arr = getArray();
      const right = e.button === 2;
      this._slotClick(arr, index, right, craftDim);
    });
    slotEl.addEventListener("contextmenu", (e) => e.preventDefault());
  }

  _slotClick(arr, index, right, craftDim) {
    const slot = arr[index];
    if (this.cursor) {
      if (!slot) {
        // place
        const n = right ? 1 : this.cursor.count;
        arr[index] = { id: this.cursor.id, count: n };
        this.cursor.count -= n;
        if (this.cursor.count <= 0) this.cursor = null;
      } else if (slot.id === this.cursor.id) {
        const add = right ? 1 : this.cursor.count;
        const space = 64 - slot.count;
        const give = Math.min(space, add);
        slot.count += give;
        this.cursor.count -= give;
        if (this.cursor.count <= 0) this.cursor = null;
      } else {
        // swap
        arr[index] = this.cursor;
        this.cursor = slot;
      }
    } else if (slot) {
      if (right) {
        const half = Math.ceil(slot.count / 2);
        this.cursor = { id: slot.id, count: half };
        slot.count -= half;
        if (slot.count <= 0) arr[index] = null;
      } else {
        this.cursor = slot;
        arr[index] = null;
      }
    }
    this._refreshInventory(craftDim || (this.hasTable ? 3 : 2));
  }

  _takeCraftOutput(dim) {
    const ids = this.craftGrid.slice(0, dim * dim);
    const rec = matchRecipe(ids, dim, this.hasTable);
    if (!rec) return;
    const result = { id: rec.out, count: rec.count };
    if (this.cursor) {
      if (this.cursor.id !== result.id) return; // can't stack different
      this.cursor.count += result.count;
    } else {
      this.cursor = result;
    }
    // consume one of each ingredient slot
    for (let i = 0; i < dim * dim; i++) {
      if (this.craftGrid[i]) {
        this.craftGrid[i].count -= 1;
        if (this.craftGrid[i].count <= 0) this.craftGrid[i] = null;
      }
    }
    this.game.sounds.play("craft");
    this._refreshInventory(dim);
  }

  _refreshInventory(dim) {
    const inv = this.game.inventory;
    for (let i = 0; i < this.craftSlots.length; i++) {
      this._renderSlot(this.craftSlots[i], this.craftGrid[i]);
    }
    // output preview
    const ids = this.craftGrid.slice(0, dim * dim);
    const rec = matchRecipe(ids, dim, this.hasTable);
    this.craftOutSlot.innerHTML = "";
    if (rec) {
      this._renderSlot(this.craftOutSlot, { id: rec.out, count: rec.count });
    }
    for (const m of this.mainSlots) this._renderSlot(m.el, inv.slots[m.idx]);
    for (const m of this.invHotbarSlots) this._renderSlot(m.el, inv.slots[m.idx]);
    this._renderCursor();
  }

  // Return any leftover craft-grid items to the inventory when closing.
  _returnCraftItems() {
    for (let i = 0; i < this.craftGrid.length; i++) {
      if (this.craftGrid[i]) {
        this.game.inventory.add(this.craftGrid[i].id, this.craftGrid[i].count);
        this.craftGrid[i] = null;
      }
    }
    if (this.cursor) {
      this.game.inventory.add(this.cursor.id, this.cursor.count);
      this.cursor = null;
    }
  }

  // ---------- furnace ----------
  openFurnace(furnace) {
    this.screen = "furnace";
    this.activeFurnace = furnace;
    this.overlay.classList.remove("hidden");
    this.panel.className = "panel furnace-panel";
    this.panel.innerHTML = "";
    el("h2", null, this.panel).textContent = "Furnace";
    const area = el("div", "furnace-area", this.panel);
    const left = el("div", "furnace-left", area);
    this.furnInput = el("div", "slot", left);
    this.fuelIcon = el("div", "fuel-flame", left);
    this.furnFuel = el("div", "slot", left);
    this.furnArrow = el("div", "furnace-arrow", area);
    this.furnArrow.textContent = "➜";
    this.furnOutput = el("div", "slot output-slot", area);

    this._wireFurnaceSlot(this.furnInput, "input");
    this._wireFurnaceSlot(this.furnFuel, "fuel");
    this.furnOutput.addEventListener("mousedown", (e) => {
      e.preventDefault();
      const f = this.activeFurnace;
      if (f.output) {
        if (!this.cursor) {
          this.cursor = f.output;
          f.output = null;
        } else if (this.cursor.id === f.output.id) {
          this.cursor.count += f.output.count;
          f.output = null;
        }
        this._refreshFurnace();
      }
    });

    // also render player inventory below
    const main = el("div", "inv-grid", this.panel);
    this.mainSlots = [];
    for (let i = 9; i < 36; i++) {
      const s = el("div", "slot", main);
      this.mainSlots.push({ el: s, idx: i });
      this._wireSlot(s, () => this.game.inventory.slots, i);
    }
    const hb = el("div", "inv-hotbar", this.panel);
    this.invHotbarSlots = [];
    for (let i = 0; i < 9; i++) {
      const s = el("div", "slot", hb);
      this.invHotbarSlots.push({ el: s, idx: i });
      this._wireSlot(s, () => this.game.inventory.slots, i);
    }
    this._refreshFurnace();
  }

  _wireFurnaceSlot(slotEl, key) {
    slotEl.addEventListener("mousedown", (e) => {
      e.preventDefault();
      const f = this.activeFurnace;
      const slot = f[key];
      if (this.cursor) {
        if (!slot) {
          f[key] = this.cursor;
          this.cursor = null;
        } else if (slot.id === this.cursor.id) {
          slot.count += this.cursor.count;
          this.cursor = null;
        } else {
          f[key] = this.cursor;
          this.cursor = slot;
        }
      } else if (slot) {
        this.cursor = slot;
        f[key] = null;
      }
      this._refreshFurnace();
    });
    slotEl.addEventListener("contextmenu", (e) => e.preventDefault());
  }

  _refreshFurnace() {
    const f = this.activeFurnace;
    this._renderSlot(this.furnInput, f.input);
    this._renderSlot(this.furnFuel, f.fuel);
    this._renderSlot(this.furnOutput, f.output);
    this.fuelIcon.classList.toggle("burning", f.fuelLeft > 0);
    const prog = f.cookMax ? f.cook / f.cookMax : 0;
    this.furnArrow.style.opacity = 0.4 + prog * 0.6;
    if (this.mainSlots) for (const m of this.mainSlots) this._renderSlot(m.el, this.game.inventory.slots[m.idx]);
    if (this.invHotbarSlots) for (const m of this.invHotbarSlots) this._renderSlot(m.el, this.game.inventory.slots[m.idx]);
    this._renderCursor();
  }

  furnaceTick() {
    if (this.screen === "furnace") this._refreshFurnace();
  }

  closeScreen() {
    if (this.screen === "inventory") this._returnCraftItems();
    if (this.cursor) {
      this.game.inventory.add(this.cursor.id, this.cursor.count);
      this.cursor = null;
      this._renderCursor();
    }
    this.screen = null;
    this.activeFurnace = null;
    this.overlay.classList.add("hidden");
    this.game.updateHotbarUI();
  }

  isOpen() {
    return this.screen !== null;
  }

  // ---------- menus ----------
  showMainMenu(saves, callbacks) {
    this.screen = "menu";
    this.overlay.classList.remove("hidden");
    this.panel.className = "panel menu-panel";
    this.panel.innerHTML = "";
    el("h1", "game-title", this.panel).textContent = "VOXELCRAFT";
    el("p", "subtitle", this.panel).textContent = "An open-world voxel sandbox";

    const newRow = el("div", "menu-row", this.panel);
    const seedInput = el("input", "seed-input", newRow);
    seedInput.placeholder = "Seed (optional)";
    const modeSel = el("select", "mode-select", newRow);
    for (const m of ["survival", "creative"]) {
      const o = el("option", null, modeSel);
      o.value = m;
      o.textContent = m[0].toUpperCase() + m.slice(1);
    }
    const newBtn = el("button", "btn primary", this.panel);
    newBtn.textContent = "Create New World";
    newBtn.onclick = () => callbacks.newWorld(seedInput.value.trim(), modeSel.value);

    el("h3", null, this.panel).textContent = "Saved Worlds";
    const list = el("div", "world-list", this.panel);
    if (!saves.length) {
      el("div", "empty", list).textContent = "No saved worlds yet.";
    }
    for (const w of saves) {
      const row = el("div", "world-row", list);
      const info = el("div", "world-info", row);
      info.innerHTML = `<b>${w.name}</b><span>${new Date(w.savedAt).toLocaleString()}</span>`;
      const load = el("button", "btn small", row);
      load.textContent = "Play";
      load.onclick = () => callbacks.loadWorld(w.name);
      const del = el("button", "btn small danger", row);
      del.textContent = "✕";
      del.onclick = () => callbacks.deleteWorld(w.name);
    }

    const importRow = el("div", "menu-row", this.panel);
    const importBtn = el("button", "btn", importRow);
    importBtn.textContent = "Import World (.vcw)";
    const fileInput = el("input", "hidden", importRow);
    fileInput.type = "file";
    fileInput.accept = ".vcw,application/json";
    importBtn.onclick = () => fileInput.click();
    fileInput.onchange = () => {
      if (fileInput.files[0]) callbacks.importWorld(fileInput.files[0]);
    };
  }

  showPauseMenu(callbacks) {
    this.screen = "pause";
    this.overlay.classList.remove("hidden");
    this.panel.className = "panel menu-panel pause";
    this.panel.innerHTML = "";
    el("h1", "game-title", this.panel).textContent = "Paused";
    const mk = (label, fn, cls) => {
      const b = el("button", "btn " + (cls || ""), this.panel);
      b.textContent = label;
      b.onclick = fn;
      return b;
    };
    mk("Resume", callbacks.resume, "primary");
    mk("Save World", callbacks.save);
    mk("Export World (.vcw)", callbacks.exportWorld);
    // settings: render distance, volume
    const settings = el("div", "settings", this.panel);
    const rdRow = el("label", "setting-row", settings);
    rdRow.textContent = "Render distance ";
    const rd = el("input", null, rdRow);
    rd.type = "range";
    rd.min = 3;
    rd.max = 12;
    rd.value = callbacks.getRenderDistance();
    rd.oninput = () => callbacks.setRenderDistance(+rd.value);
    const volRow = el("label", "setting-row", settings);
    volRow.textContent = "Volume ";
    const vol = el("input", null, volRow);
    vol.type = "range";
    vol.min = 0;
    vol.max = 1;
    vol.step = 0.05;
    vol.value = callbacks.getVolume();
    vol.oninput = () => callbacks.setVolume(+vol.value);
    mk("Save & Quit to Menu", callbacks.quit, "danger");
  }

  hideMenu() {
    this.screen = null;
    this.overlay.classList.add("hidden");
  }
}
