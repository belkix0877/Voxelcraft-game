VC.module('input', function () {
// ───────────────────────── input wrapper ─────────────────────────
// Owns the browser's keyboard/mouse listeners, tracks what is held, maps keys to actions
// (Settings.d.keys) and re-announces everything on the event bus:
//   input:key {code, action, repeat, event}   input:keyup {code}
//   input:text {code, event}                  (a key typed into a text box)
//   input:button {code, button, ctrl, onCanvas, event}   input:buttonup {code, button}
//   input:look {dx, dy}   input:wheel {dir}   input:blur   input:lock {locked}   input:lockerror
// Gameplay reads Input.held('jump'); listeners decide whether a press counts (Input.hold).
// Keys the browser would otherwise act on (F5 reloads the page, Space scrolls).
const BROWSER_KEYS = new Set(['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'F1', 'F2', 'F3', 'F5', 'Tab']);
const isField = (t) => t && (t.tagName === 'INPUT' || t.tagName === 'SELECT') && t.type !== 'checkbox' && t.type !== 'range';

const Input = {
  keys: new Set(),
  // presses since the last simulation step: a tap shorter than one step still counts once
  taps: new Set(),
  capture: null, // fn(code) → true when it took the key (key rebinding in the settings screen)
  canvas: null,
  init(canvas) {
    this.canvas = canvas;
    document.addEventListener('pointerlockchange', () => Events.emit('input:lock', { locked: this.locked }));
    document.addEventListener('pointerlockerror', () => Events.emit('input:lockerror', {}));
    addEventListener('mousemove', (e) => { if (e.movementX || e.movementY) Events.emit('input:look', { dx: e.movementX, dy: e.movementY }); });
    addEventListener('mousedown', (e) => {
      const code = e.ctrlKey && e.button === 0 ? 'Mouse2' : 'Mouse' + e.button; // Ctrl-click = right click on a Mac trackpad
      if (this.capture && this.capture('Mouse' + e.button)) { e.preventDefault(); return; }
      Events.emit('input:button', { code, button: e.button, ctrl: e.ctrlKey && e.button === 0, onCanvas: e.target === canvas, event: e });
      if (e.button === 1 && e.target === canvas) e.preventDefault();
    });
    addEventListener('mouseup', (e) => {
      this.keys.delete('Mouse' + e.button);
      if (e.button === 0 && this.ctrlClick) { this.keys.delete('Mouse2'); this.ctrlClick = false; }
      Events.emit('input:buttonup', { code: 'Mouse' + e.button, button: e.button });
    });
    addEventListener('contextmenu', (e) => e.preventDefault());
    addEventListener('wheel', (e) => Events.emit('input:wheel', { dir: e.deltaY > 0 ? 1 : -1 }), { passive: true });
    addEventListener('keydown', (e) => {
      if (this.capture && this.capture(e.code)) { e.preventDefault(); return; }
      if (isField(e.target)) { Events.emit('input:text', { code: e.code, event: e }); return; }
      if (BROWSER_KEYS.has(e.code)) e.preventDefault();
      Events.emit('input:key', { code: e.code, action: Settings.actionFor(e.code), repeat: e.repeat, event: e });
    });
    addEventListener('keyup', (e) => { this.keys.delete(e.code); Events.emit('input:keyup', { code: e.code }); });
    addEventListener('blur', () => { this.clear(); Events.emit('input:blur', {}); });
  },
  held(action) { const c = Settings.d.keys[action]; return this.keys.has(c) || this.taps.has(c); },
  holding(code) { return this.keys.has(code) || this.taps.has(code); },
  hold(code, ctrlClick) { this.keys.add(code); this.taps.add(code); if (ctrlClick) { this.ctrlClick = true; this.taps.add('Mouse2'); } },
  // called after every fixed simulation step
  endStep() { this.taps.clear(); },
  release(code) { this.keys.delete(code); this.taps.delete(code); },
  clear() { this.keys.clear(); this.taps.clear(); this.ctrlClick = false; },
  // lets go of the mouse; true if it was grabbed
  unlock() { if (!document.pointerLockElement) return false; document.exitPointerLock(); return true; },
  get locked() { return !!this.canvas && document.pointerLockElement === this.canvas; },
};

Object.assign(globalThis, { Input });
});
