// Inventory: a hotbar (9 slots) + main inventory (27 slots) + crafting grid.
// Each slot is { id, count } or null. Supports stacking, splitting, and
// add-to-first-available used by block pickups.
const MAX_STACK = 64;

export class Inventory {
  constructor() {
    this.size = 36; // 9 hotbar + 27 main
    this.slots = new Array(this.size).fill(null);
    this.selected = 0; // hotbar index 0..8
  }

  selectedItem() {
    return this.slots[this.selected];
  }

  // Add count of an item id; returns leftover that didn't fit.
  add(id, count = 1) {
    // first fill existing stacks
    for (let i = 0; i < this.size && count > 0; i++) {
      const s = this.slots[i];
      if (s && s.id === id && s.count < MAX_STACK) {
        const space = MAX_STACK - s.count;
        const take = Math.min(space, count);
        s.count += take;
        count -= take;
      }
    }
    // then empty slots
    for (let i = 0; i < this.size && count > 0; i++) {
      if (!this.slots[i]) {
        const take = Math.min(MAX_STACK, count);
        this.slots[i] = { id, count: take };
        count -= take;
      }
    }
    return count;
  }

  // Remove up to count of id; returns amount actually removed.
  remove(id, count = 1) {
    let removed = 0;
    for (let i = 0; i < this.size && removed < count; i++) {
      const s = this.slots[i];
      if (s && s.id === id) {
        const take = Math.min(s.count, count - removed);
        s.count -= take;
        removed += take;
        if (s.count <= 0) this.slots[i] = null;
      }
    }
    return removed;
  }

  removeFromSlot(i, count = 1) {
    const s = this.slots[i];
    if (!s) return;
    s.count -= count;
    if (s.count <= 0) this.slots[i] = null;
  }

  count(id) {
    let n = 0;
    for (const s of this.slots) if (s && s.id === id) n += s.count;
    return n;
  }

  has(id, count = 1) {
    return this.count(id) >= count;
  }

  serialize() {
    return { selected: this.selected, slots: this.slots };
  }

  load(s) {
    if (!s) return;
    this.selected = s.selected || 0;
    this.slots = (s.slots || []).slice(0, this.size);
    while (this.slots.length < this.size) this.slots.push(null);
  }
}

export { MAX_STACK };
