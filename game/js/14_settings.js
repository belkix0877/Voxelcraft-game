VC.module('settings', function () {
// ───────────────────────── settings, presets, keybinds ─────────────────────────
const ACTIONS = [
  ['forward', 'Walk forward', 'KeyW'], ['back', 'Walk backward', 'KeyS'], ['left', 'Strafe left', 'KeyA'], ['right', 'Strafe right', 'KeyD'],
  ['jump', 'Jump · swim up · fly up', 'Space'], ['sprint', 'Sprint · fly down', 'ShiftLeft'], ['sneak', 'Sneak (won’t walk off edges)', 'KeyC'],
  ['attack', 'Break · attack', 'Mouse0'], ['use', 'Place · use · eat', 'Mouse2'], ['pick', 'Pick block', 'Mouse1'],
  ['inventory', 'Inventory', 'KeyE'], ['drop', 'Drop held item', 'KeyQ'], ['zoom', 'Zoom', 'KeyZ'], ['fly', 'Toggle flying (Creative)', 'KeyF'],
  ['hideHud', 'Hide HUD', 'F1'], ['screenshot', 'Screenshot', 'F2'], ['debug', 'Debug info', 'F3'], ['perspective', 'Change camera view', 'F5'], ['reload', 'Reload gun', 'KeyR'], ['inspect', 'Inspect held gun', 'KeyV'],
  ...[1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => ['hot' + n, 'Hotbar slot ' + n, 'Digit' + n]),
];
const DEFAULT_KEYS = Object.fromEntries(ACTIONS.map((a) => [a[0], a[2]]));

const PRESETS = {
  low: { rd: 4, resScale: 0.6, dynRes: true, smooth: false, ao: false, leaves: 'fast', clouds: 'off', particles: 'reduced', mipmaps: false, msaa: false, wave: false, water: false, weather: true, shadows: 'off', post: false },
  medium: { rd: 6, resScale: 0.85, dynRes: true, smooth: true, ao: true, leaves: 'fancy', clouds: 'fast', particles: 'all', mipmaps: true, msaa: false, wave: false, water: true, weather: true, shadows: 'low', post: false },
  high: { rd: 9, resScale: 1, dynRes: false, smooth: true, ao: true, leaves: 'fancy', clouds: 'fancy', particles: 'all', mipmaps: true, msaa: false, wave: true, water: true, weather: true, shadows: 'high', post: true },
  ultra: { rd: 12, resScale: 1, dynRes: false, smooth: true, ao: true, leaves: 'fancy', clouds: 'fancy', particles: 'all', mipmaps: true, msaa: true, wave: true, water: true, weather: true, shadows: 'ultra', post: true },
};
const GRAPHICS_KEYS = Object.keys(PRESETS.high);
const DEFAULTS = Object.assign({
  preset: 'auto', fpsCap: 0, gamma: 0.5, vignette: true, bob: true, fov: 75, guiScale: 'normal', showCoords: false, showFps: false, autoCollect: true,
  sens: 8, invertY: false, autoJump: false, master: 80, music: 50, sfx: 80, ambient: 60, keys: { ...DEFAULT_KEYS },
}, PRESETS.medium);

const KEY_NAMES = { Space: 'Space', ShiftLeft: 'Left Shift', ShiftRight: 'Right Shift', ControlLeft: 'Left Ctrl', ControlRight: 'Right Ctrl', AltLeft: 'Left Alt', AltRight: 'Right Alt',
  Mouse0: 'Left click', Mouse1: 'Middle click', Mouse2: 'Right click', Mouse3: 'Mouse 4', Mouse4: 'Mouse 5', Tab: 'Tab', Enter: 'Enter', Backspace: 'Backspace', CapsLock: 'Caps Lock',
  ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→', Backquote: '`', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/', Backslash: '\\' };
const keyName = (code) => KEY_NAMES[code] || (code ? code.replace(/^Key/, '').replace(/^Digit/, '').replace(/^Numpad/, 'Num ') : '—');

const Settings = {
  KEY: 'voxelcraft.settings.v2',
  d: JSON.parse(JSON.stringify(DEFAULTS)),
  load() {
    try {
      const raw = localStorage.getItem(this.KEY);
      if (raw) {
        const s = JSON.parse(raw); Object.assign(this.d, s); this.d.keys = Object.assign({ ...DEFAULT_KEYS }, s.keys || {});
        // settings saved before shadows existed: take the shadow level from the chosen preset
        if (s.shadows === undefined && PRESETS[s.preset]) this.d.shadows = PRESETS[s.preset].shadows;
        if (s.post === undefined && PRESETS[s.preset]) this.d.post = PRESETS[s.preset].post;
      }
      else { // carry over v1 basics
        const v1 = JSON.parse(localStorage.getItem('voxelcraft.settings.v1') || 'null');
        if (v1) { if (v1.fov) this.d.fov = v1.fov; if (v1.sens) this.d.sens = v1.sens; }
      }
    } catch (e) {}
    return this.d;
  },
  save() { try { localStorage.setItem(this.KEY, JSON.stringify(this.d)); } catch (e) {} },
  applyPreset(name) {
    const p = PRESETS[name]; if (!p) return;
    Object.assign(this.d, p); this.d.preset = name; this.save();
  },
  // picks a sensible preset from the GPU name the first time the game runs
  autoPreset(gpu) {
    const r = (gpu.renderer || '') + ' ' + (gpu.vendor || '');
    let p = 'medium';
    if (gpu.software || /Mali|Adreno|PowerVR|Basic Render/i.test(r)) p = 'low';
    else if (/RTX\s*[2-5]0|RX\s*[67]\d\d\d|Radeon Pro|Apple M[2-9]|Arc A7/i.test(r)) p = 'ultra';
    else if (/NVIDIA|GeForce|Radeon|AMD|Apple M|Arc/i.test(r)) p = 'high';
    else if (/Intel/i.test(r)) p = /Iris Xe|Arc/i.test(r) ? 'medium' : 'low';
    return p;
  },
  matchesPreset() {
    for (const [name, p] of Object.entries(PRESETS)) if (GRAPHICS_KEYS.every((k) => this.d[k] === p[k])) return name;
    return 'custom';
  },
  // which action does this input code trigger?
  actionFor(code) { for (const [a, c] of Object.entries(this.d.keys)) if (c === code) return a; return null; },
};
Object.assign(globalThis, { ACTIONS, DEFAULT_KEYS, PRESETS, GRAPHICS_KEYS, Settings, keyName });
});
