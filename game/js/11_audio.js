VC.module('audio', function () {
// ───────────────────────── audio: recorded effects + live synthesis (WebAudio) ──────────────────────
// Recorded CC0 effects come from data/sounds.js (decoded once audio starts) and are chosen by
// data/audio.js; everything else, and anything that fails to decode, is synthesized live.───
const Sound = {
  ctx: null, ready: false, vol: { master: 0.8, music: 0.5, sfx: 0.8, ambient: 0.6 },
  init() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    const c = this.ctx = new AC();
    this.master = c.createGain();
    const comp = c.createDynamicsCompressor(); comp.threshold.value = -14; comp.ratio.value = 3;
    this.master.connect(comp); comp.connect(c.destination);
    this.underwater = c.createBiquadFilter(); this.underwater.type = 'lowpass'; this.underwater.frequency.value = 22000;
    this.underwater.connect(this.master);
    this.bus = {};
    for (const k of ['music', 'sfx', 'ambient']) { const g = c.createGain(); g.connect(k === 'music' ? this.master : this.underwater); this.bus[k] = g; }
    // shared noise + reverb impulse
    const len = c.sampleRate * 2, nb = c.createBuffer(1, len, c.sampleRate), d = nb.getChannelData(0);
    for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    this.noise = nb;
    const il = c.sampleRate * 3, ir = c.createBuffer(2, il, c.sampleRate);
    for (let ch = 0; ch < 2; ch++) { const x = ir.getChannelData(ch); for (let i = 0; i < il; i++) x[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / il, 2.6); }
    this.reverb = c.createConvolver(); this.reverb.buffer = ir;
    this.reverbGain = c.createGain(); this.reverbGain.gain.value = 0.35;
    this.reverb.connect(this.reverbGain); this.reverbGain.connect(this.bus.music);
    // echo for sound effects underground
    this.sfxVerb = c.createConvolver(); this.sfxVerb.buffer = ir;
    this.sfxSend = c.createGain(); this.sfxSend.gain.value = 0.04;
    this.bus.sfx.connect(this.sfxSend); this.sfxSend.connect(this.sfxVerb); this.sfxVerb.connect(this.underwater);
    this.ready = true;
    this.loadSamples();
    this.apply();
    this.startAmbient();
    this.nextMusic = c.currentTime + 20 + Math.random() * 40;
  },
  apply() {
    if (!this.ready) return;
    this.master.gain.value = this.vol.master;
    this.bus.music.gain.value = this.vol.music * 0.7;
    this.bus.sfx.gain.value = this.vol.sfx;
    this.bus.ambient.gain.value = this.vol.ambient;
  },
  setVolumes(v) { Object.assign(this.vol, v); this.apply(); },
  // decodes the embedded recordings in the background; until one is ready its synth version plays
  loadSamples() {
    this.samples = {}; this.voices = {};
    const bank = (VC.D && VC.D.sounds) || {};
    for (const [name, list] of Object.entries(bank)) for (const b64 of list) {
      try {
        const bin = atob(b64), buf = new Uint8Array(bin.length);
        for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
        const done = (ab) => { (this.samples[name] || (this.samples[name] = [])).push(ab); };
        const p = this.ctx.decodeAudioData(buf.buffer, done, () => {});
        if (p && p.catch) p.catch(() => {});
      } catch (e) { /* bad entry: the synth covers it */ }
    }
  },
  // plays a random take of a recording; false if it isn't loaded
  sample(name, dest, t, rate = 1, vol = 1, muffled = false) {
    const takes = this.samples && this.samples[name];
    if (!takes || !takes.length) return false;
    const A = VC.D.audio || {}, c = this.ctx;
    let pick = Math.floor(Math.random() * takes.length);
    if (takes.length > 1 && pick === this.lastTake?.[name]) pick = (pick + 1) % takes.length; // never the same take twice in a row
    (this.lastTake || (this.lastTake = {}))[name] = pick;
    const src = c.createBufferSource(); src.buffer = takes[pick];
    src.playbackRate.value = rate * (1 + (Math.random() * 2 - 1) * (A.pitchJitter || 0));
    const g = c.createGain(); g.gain.value = vol;
    let node = src;
    if (muffled) { const f = c.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 900; src.connect(f); node = f; }
    node.connect(g); g.connect(dest); src.start(t);
    // voice limit: stop the oldest copy of this recording
    const cap = (A.voices && A.voices[name]) || 8, list = this.voices[name] || (this.voices[name] = []);
    list.push(src); src.onended = () => { const i = list.indexOf(src); if (i >= 0) list.splice(i, 1); };
    if (list.length > cap) { const old = list.shift(); try { old.stop(); } catch (e) {} }
    return true;
  },
  // the recording for a game sound, if data/audio.js names one: [recording, rate, volume]
  sampleFor(name, opts) {
    const A = VC.D.audio; if (!A) return null;
    if (name === 'step' || name === 'dig' || name === 'break' || name === 'place') {
      const r = A.materials[name] && A.materials[name][opts.mat || 'stone'];
      return r ? [r, name === 'break' && r.startsWith('step_') ? 0.8 : 1, (A.volume && A.volume[name]) || 1] : null;
    }
    if (name === 'door') return [opts.open ? A.doors.open : A.doors.close, 1, 0.9];
    return A.names[name] || null;
  },
  // spatial helper: returns a destination node with pan/gain for a world position
  out(opts) {
    const c = this.ctx, g = c.createGain();
    let gain = opts && opts.vol !== undefined ? opts.vol : 1;
    let node = g;
    if (opts && opts.pos && this.listener) {
      const L = this.listener, dx = opts.pos[0] - L.x, dy = opts.pos[1] - L.y, dz = opts.pos[2] - L.z;
      const dist = Math.hypot(dx, dy, dz);
      gain *= clamp(1 - dist / 24, 0, 1) ** 1.5;
      if (c.createStereoPanner) {
        const p = c.createStereoPanner();
        const rightX = Math.cos(L.yaw), rightZ = -Math.sin(L.yaw);
        p.pan.value = clamp((dx * rightX + dz * rightZ) / Math.max(dist, 1), -1, 1) * 0.8;
        g.connect(p); p.connect(this.bus[(opts && opts.bus) || 'sfx']); node = g;
      } else g.connect(this.bus[(opts && opts.bus) || 'sfx']);
    } else g.connect(this.bus[(opts && opts.bus) || 'sfx']);
    g.gain.value = gain;
    return gain > 0.001 ? node : null;
  },
  burst(dest, t, dur, type, freq, q, vol, attack = 0.004) {
    const c = this.ctx, s = c.createBufferSource(); s.buffer = this.noise;
    s.playbackRate.value = 0.8 + Math.random() * 0.4;
    const f = c.createBiquadFilter(); f.type = type; f.frequency.value = freq; f.Q.value = q;
    const g = c.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + attack); g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    s.connect(f); f.connect(g); g.connect(dest);
    s.start(t, Math.random() * 1.5); s.stop(t + dur + 0.05);
  },
  tone(dest, t, dur, type, f0, f1, vol, attack = 0.005) {
    const c = this.ctx, o = c.createOscillator(); o.type = type;
    o.frequency.setValueAtTime(f0, t); if (f1 !== f0) o.frequency.exponentialRampToValueAtTime(Math.max(20, f1), t + dur);
    const g = c.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + attack); g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    o.connect(g); g.connect(dest); o.start(t); o.stop(t + dur + 0.05);
    return o;
  },
  // many tiny noise grains = realistic crunch for gravel, grass, sand, snow
  grains(dest, t, n, span, type, f0, f1, q, vol) {
    for (let i = 0; i < n; i++) {
      const tt = t + Math.random() * span, f = f0 + Math.random() * (f1 - f0);
      this.burst(dest, tt, 0.008 + Math.random() * 0.025, type, f, q, vol * (0.4 + Math.random() * 0.8), 0.001);
    }
  },
  // resonant body: filtered noise through narrow bands (wood knocks, stone clacks)
  body(dest, t, dur, freqs, q, vol) { for (const f of freqs) this.burst(dest, t, dur, 'bandpass', f * (0.94 + Math.random() * 0.12), q, vol, 0.001); },
  partials(dest, t, base, ratios, dur, vol) { ratios.forEach((r, i) => this.tone(dest, t, dur / (1 + i * 0.5), 'sine', base * r, base * r, vol / (1 + i * 0.6), 0.001)); },
  material(mat, t, dest, kind) {
    const brk = kind === 'break', step = kind === 'step';
    const k = brk ? 1.2 : step ? 0.55 : kind === 'place' ? 0.85 : 0.75;
    const thump = (f, v) => this.burst(dest, t, 0.06, 'lowpass', f, 0.7, v * k, 0.002);
    switch (mat) {
      case 'wood':
        this.burst(dest, t, 0.012, 'highpass', 2500, 0.7, 0.25 * k, 0.001);
        this.body(dest, t, brk ? 0.18 : 0.11, [220 + Math.random() * 60, 640, 1150], 9, 0.55 * k);
        if (brk) this.grains(dest, t + 0.04, 8, 0.2, 'bandpass', 600, 1800, 1.5, 0.25);
        break;
      case 'grass':
        this.grains(dest, t, brk ? 22 : step ? 9 : 14, brk ? 0.18 : 0.09, 'bandpass', 2200, 5200, 0.8, 0.3 * k);
        thump(260, 0.25);
        break;
      case 'gravel':
        this.grains(dest, t, brk ? 30 : step ? 13 : 18, brk ? 0.22 : 0.11, 'bandpass', 1000, 3600, 1, 0.38 * k);
        thump(220, 0.3);
        break;
      case 'sand': this.grains(dest, t, brk ? 30 : 16, brk ? 0.22 : 0.14, 'highpass', 2600, 6000, 0.6, 0.18 * k); thump(300, 0.12); break;
      case 'snow': this.grains(dest, t, brk ? 22 : 12, brk ? 0.2 : 0.13, 'bandpass', 700, 1700, 1.6, 0.36 * k); thump(200, 0.22); break;
      case 'cloth': this.burst(dest, t, 0.14, 'lowpass', 800, 0.5, 0.3 * k, 0.03); this.grains(dest, t, 5, 0.1, 'lowpass', 1200, 2000, 0.5, 0.08 * k); break;
      case 'glass':
        if (brk) { for (let i = 0; i < 9; i++) this.partials(dest, t + Math.random() * 0.12, 1800 + Math.random() * 3200, [1, 2.32, 3.9], 0.35, 0.05); this.grains(dest, t, 20, 0.25, 'highpass', 3500, 8000, 0.7, 0.25); }
        else this.partials(dest, t, 2200 + Math.random() * 400, [1, 2.32], 0.15, 0.1 * k);
        break;
      case 'metal':
        this.burst(dest, t, 0.01, 'highpass', 3000, 0.7, 0.3 * k, 0.001);
        this.partials(dest, t, 520 + Math.random() * 120, [1, 2.76, 5.4, 8.93], brk ? 0.9 : 0.5, 0.16 * k);
        break;
      default: // stone
        this.burst(dest, t, 0.01, 'highpass', 3500, 0.7, 0.35 * k, 0.001);
        this.body(dest, t, brk ? 0.12 : 0.07, [1400 + Math.random() * 700, 2600 + Math.random() * 900], 7, 0.4 * k);
        thump(180, 0.3);
        if (brk) this.grains(dest, t + 0.03, 22, 0.25, 'bandpass', 900, 3200, 1.2, 0.3);
    }
  },
  formant(dest, t, dur, f0, f1, formants, vol, vib = 0) {
    const c = this.ctx, o = c.createOscillator(); o.type = 'sawtooth';
    o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(f1, t + dur);
    if (vib) { const l = c.createOscillator(), lg = c.createGain(); l.frequency.value = vib; lg.gain.value = f0 * 0.05; l.connect(lg); lg.connect(o.frequency); l.start(t); l.stop(t + dur + 0.05); }
    const g = c.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + 0.04); g.gain.setValueAtTime(vol, t + dur * 0.6); g.gain.exponentialRampToValueAtTime(0.0008, t + dur);
    for (const [f, q, a] of formants) { const bp = c.createBiquadFilter(); bp.type = 'bandpass'; bp.frequency.value = f; bp.Q.value = q; const fg = c.createGain(); fg.gain.value = a; o.connect(bp); bp.connect(fg); fg.connect(g); }
    g.connect(dest); o.start(t); o.stop(t + dur + 0.05);
  },
  play(name, opts = {}) {
    if (!this.ready) return;
    const c = this.ctx, t = c.currentTime + 0.005;
    const dest = this.out(opts); if (!dest) return;
    const rec = this.sampleFor(name, opts);
    if (rec && this.sample(rec[0], dest, t, rec[1], rec[2], opts.muffled) && !(VC.D.audio.layer || []).includes(name)) return;
    switch (name) {
      case 'step': case 'dig': case 'break': case 'place': this.material(opts.mat || 'stone', t, dest, name); break;
      case 'hurt': this.burst(dest, t, 0.08, 'lowpass', 220, 0.8, 0.7, 0.002); this.formant(dest, t, 0.22, 240, 150, [[600, 5, 1], [1100, 6, 0.5]], 0.4); break;
      case 'pop': this.tone(dest, t, 0.07, 'sine', 600 + Math.random() * 200, 1300, 0.22); break;
      case 'click': this.tone(dest, t, 0.035, 'square', 1100, 900, 0.06); break;
      case 'eat': for (let i = 0; i < 4; i++) this.burst(dest, t + i * 0.13, 0.08, 'bandpass', 2500, 1, 0.4); break;
      case 'splash': this.burst(dest, t, 0.5, 'lowpass', 1400, 0.7, 0.6, 0.01); for (let i = 0; i < 5; i++) this.tone(dest, t + 0.05 + Math.random() * 0.3, 0.08, 'sine', 500 + Math.random() * 600, 1400, 0.06); break;
      case 'swim': this.burst(dest, t, 0.3, 'lowpass', 900, 0.6, 0.18, 0.08); break;
      case 'fizz': this.burst(dest, t, 0.35, 'highpass', 4000, 0.6, 0.35); break;
      case 'thunder': { const g = c.createGain(); g.connect(dest); g.gain.value = 1; this.burst(g, t, 0.4, 'lowpass', 900, 0.5, 0.9); for (let i = 0; i < 6; i++) this.burst(g, t + 0.2 + i * 0.35 + Math.random() * 0.2, 1.2, 'lowpass', 160 + Math.random() * 100, 0.6, 0.7, 0.08); break; }
      case 'chime': [0, 4, 7].forEach((n, i) => this.tone(dest, t + i * 0.12, 1.2, 'sine', 523 * 2 ** (n / 12), 523 * 2 ** (n / 12), 0.1)); break;
      case 'death': this.tone(dest, t, 0.9, 'sawtooth', 220, 70, 0.2); break;
      case 'pig': { const n = 2 + Math.floor(Math.random() * 2); for (let i = 0; i < n; i++) { this.formant(dest, t + i * 0.17, 0.13, 160 + Math.random() * 40, 110, [[500, 5, 1], [1300, 6, 0.5]], 0.35); this.burst(dest, t + i * 0.17, 0.1, 'bandpass', 700, 3, 0.12); } break; }
      case 'cow': this.formant(dest, t, 1.1, 128, 96, [[420, 5, 1], [800, 6, 0.6], [2400, 8, 0.15]], 0.4, 4); break;
      case 'bow': this.tone(dest, t, 0.18, 'triangle', 320, 140, 0.18); this.burst(dest, t, 0.12, 'bandpass', 1800, 1.5, 0.15); break;
      case 'skeleton': for (let i = 0; i < 5; i++) this.body(dest, t + i * 0.05 + Math.random() * 0.02, 0.03, [900 + Math.random() * 600, 2200], 12, 0.25); break;
      case 'slime': this.tone(dest, t, 0.18, 'sine', 180, 90, 0.3); this.burst(dest, t, 0.15, 'lowpass', 600, 1.2, 0.25); break;
      case 'imp': this.formant(dest, t, 0.35, 420 + Math.random() * 80, 600, [[900, 6, 1], [2200, 8, 0.4]], 0.22, 9); this.burst(dest, t, 0.2, 'bandpass', 1800, 2, 0.1); break;
      case 'stalker': this.formant(dest, t, 1.0, 70, 55, [[300, 3, 1], [700, 5, 0.4]], 0.3, 2); this.tone(dest, t + 0.2, 0.6, 'sine', 880, 420, 0.05); break;
      case 'roar': this.formant(dest, t, 1.6, 70, 45, [[260, 3, 1], [600, 4, 0.6], [1400, 6, 0.2]], 0.55, 3); this.burst(dest, t, 1.4, 'lowpass', 400, 0.8, 0.45, 0.2); break;
      case 'fireball': this.burst(dest, t, 0.5, 'bandpass', 700, 0.8, 0.4, 0.05); this.tone(dest, t, 0.4, 'sawtooth', 160, 60, 0.12); break;
      case 'boom': this.burst(dest, t, 0.9, 'lowpass', 300, 0.7, 0.8, 0.003); this.tone(dest, t, 0.6, 'sine', 90, 30, 0.4); break;
      case 'roll': this.burst(dest, t, 0.14, 'bandpass', 380 + Math.random() * 80, 1.2, 0.25, 0.02); break;
      case 'ollie': this.body(dest, t, 0.05, [900, 2400], 10, 0.6); this.body(dest, t + 0.03, 0.05, [600, 1700], 9, 0.4); break;
      case 'land': this.body(dest, t, 0.06, [500, 1300], 8, 0.7); this.burst(dest, t, 0.1, 'lowpass', 500, 0.8, 0.4, 0.004); break;
      case 'gun_sidearm': this.burst(dest, t, 0.09, 'highpass', 1400, 0.7, 0.9, 0.001); this.burst(dest, t, 0.22, 'lowpass', 420, 0.8, 0.7, 0.004); this.burst(dest, t + 0.05, 0.35, 'bandpass', 1800, 0.6, 0.12, 0.08); break;
      case 'gun_repeater': this.burst(dest, t, 0.06, 'highpass', 1800, 0.7, 0.75, 0.001); this.burst(dest, t, 0.14, 'lowpass', 520, 0.8, 0.55, 0.003); break;
      case 'gun_scatter': this.burst(dest, t, 0.12, 'highpass', 900, 0.6, 1, 0.001); this.burst(dest, t, 0.5, 'lowpass', 260, 0.7, 1, 0.006); this.burst(dest, t + 0.08, 0.6, 'bandpass', 1200, 0.5, 0.15, 0.12); break;
      case 'dryfire': this.body(dest, t, 0.03, [2400, 4200], 10, 0.4); break;
      case 'magout': this.body(dest, t, 0.05, [900, 1900], 9, 0.5); this.body(dest, t + 0.06, 0.04, [600, 1400], 8, 0.3); break;
      case 'magin': this.body(dest, t, 0.06, [700, 1600], 9, 0.6); this.body(dest, t + 0.04, 0.05, [1500, 3000], 10, 0.4); break;
      case 'slide': this.burst(dest, t, 0.08, 'bandpass', 2600, 2, 0.35, 0.01); this.body(dest, t + 0.1, 0.05, [1200, 2600], 10, 0.5); break;
      case 'shell': this.body(dest, t, 0.05, [800, 1700], 8, 0.45); break;
      case 'pump': this.burst(dest, t, 0.09, 'bandpass', 1300, 1.5, 0.45, 0.01); this.body(dest, t + 0.14, 0.06, [700, 1500], 9, 0.55); break;
      case 'hitmark': this.tone(dest, t, 0.05, 'square', 2200, 1800, 0.05); break;
      case 'headshot': this.tone(dest, t, 0.08, 'square', 2800, 2400, 0.07); this.tone(dest, t + 0.05, 0.08, 'square', 3400, 3000, 0.06); break;
      case 'villager': this.formant(dest, t, 0.42, 190 + Math.random() * 40, 150, [[560, 5, 1], [1250, 6, 0.45]], 0.26, 4); break;
      case 'sheep': this.formant(dest, t, 0.7, 330, 300, [[700, 5, 1], [1600, 7, 0.5]], 0.28, 7.5); break;
      case 'zombie': this.formant(dest, t, 1.2, 96, 74, [[350, 4, 1], [900, 5, 0.4]], 0.35, 3); this.burst(dest, t, 1.1, 'bandpass', 500, 2, 0.18, 0.25); break;
      case 'spider': this.burst(dest, t, 0.45, 'highpass', 3600, 0.8, 0.28, 0.06); this.grains(dest, t + 0.1, 10, 0.35, 'bandpass', 1500, 2600, 4, 0.3); break;
      case 'drip': this.tone(dest, t, 0.12, 'sine', 1600, 900, 0.05); break;
      case 'door':
        this.body(dest, t, 0.09, [180 + Math.random() * 40, 420], 8, 0.5);
        this.burst(dest, t + (opts.open ? 0.02 : 0.07), 0.14, 'bandpass', opts.open ? 900 : 600, 2, 0.18, 0.02);
        if (!opts.open) this.body(dest, t + 0.1, 0.06, [260, 700], 9, 0.4);
        break;
    }
  },
  // ── ambience ──
  loop(filterType, freq, q) {
    const c = this.ctx, s = c.createBufferSource(); s.buffer = this.noise; s.loop = true;
    const f = c.createBiquadFilter(); f.type = filterType; f.frequency.value = freq; f.Q.value = q;
    const g = c.createGain(); g.gain.value = 0;
    s.connect(f); f.connect(g); g.connect(this.bus.ambient); s.start();
    return { g, f };
  },
  startAmbient() {
    this.wind = this.loop('lowpass', 420, 0.8);
    this.cave = this.loop('lowpass', 110, 1.2);
    this.rain = this.loop('bandpass', 2600, 0.4);
    this.lava = this.loop('lowpass', 300, 1);
    this.stream = this.loop('bandpass', 1300, 0.5);
  },
  // state: {outdoor 0..1, depth 0..1, rain 0..1, underwater, height, lava 0..1}
  updateAmbient(st, dt, listener) {
    if (!this.ready) return;
    this.listener = listener;
    const c = this.ctx, t = c.currentTime;
    const set = (node, v) => node.g.gain.setTargetAtTime(v, t, 0.6);
    set(this.wind, st.outdoor * (0.05 + clamp((st.height - 34) / 30, 0, 1) * 0.12) * (1 + st.rain));
    this.wind.f.frequency.setTargetAtTime(300 + Math.sin(t * 0.3) * 120 + st.height * 4, t, 1);
    set(this.cave, st.depth * 0.25);
    set(this.rain, st.rain * (0.08 + st.outdoor * 0.25));
    set(this.lava, st.lava * 0.25);
    set(this.stream, (st.water || 0) * 0.12);
    if (st.lava > 0.1 && Math.random() < dt * 1.5 * st.lava) this.burst(this.bus.ambient, t + 0.02, 0.05, 'bandpass', 300 + Math.random() * 500, 3, 0.12 * st.lava, 0.004); // lava pops
    this.underwater.frequency.setTargetAtTime(st.underwater ? 700 : 22000, t, 0.08);
    this.sfxSend.gain.setTargetAtTime(0.04 + st.depth * 0.4, t, 0.5);
    if (st.depth > 0.5 && Math.random() < dt * 0.25) this.play('drip', { vol: 0.5 + Math.random() * 0.5 });
    const outdoorQuiet = st.outdoor > 0.7 && st.rain < 0.2 && !st.underwater;
    if (outdoorQuiet && st.daylight > 0.6 && Math.random() < dt * 0.22) this.bird();
    if (outdoorQuiet && st.daylight < 0.3 && Math.random() < dt * 0.5) this.cricket();
    if (st.rain > 0.3 && st.outdoor > 0.5) for (let i = 0; i < 3; i++) if (Math.random() < dt * 12 * st.rain) this.burst(this.bus.ambient, t + Math.random() * 0.05, 0.015, 'highpass', 3000 + Math.random() * 3000, 1, 0.05 * st.rain, 0.001);
    this.updateMusic(st);
  },
  pannedAmb(pan, vol) {
    const c = this.ctx, g = c.createGain(); g.gain.value = vol;
    if (c.createStereoPanner) { const p = c.createStereoPanner(); p.pan.value = pan; g.connect(p); p.connect(this.bus.ambient); } else g.connect(this.bus.ambient);
    return g;
  },
  bird() {
    const c = this.ctx, t = c.currentTime + 0.05, dest = this.pannedAmb(Math.random() * 1.6 - 0.8, 0.05 + Math.random() * 0.05);
    const base = 2200 + Math.random() * 2200, notes = 2 + Math.floor(Math.random() * 5);
    for (let i = 0; i < notes; i++) {
      const tt = t + i * (0.09 + Math.random() * 0.08), f = base * (0.85 + Math.random() * 0.4);
      this.tone(dest, tt, 0.07 + Math.random() * 0.05, 'sine', f, f * (Math.random() < 0.5 ? 1.35 : 0.75), 0.6, 0.004);
    }
  },
  cricket() {
    const c = this.ctx, t = c.currentTime + 0.05, dest = this.pannedAmb(Math.random() * 1.6 - 0.8, 0.025 + Math.random() * 0.02), f = 4200 + Math.random() * 600;
    for (let i = 0; i < 3 + Math.floor(Math.random() * 3); i++) this.tone(dest, t + i * 0.055, 0.03, 'sine', f, f, 0.8, 0.002);
  },
  // ── generative music: gentle, sparse, original ──
  updateMusic(st) {
    const c = this.ctx;
    if (this.vol.music <= 0.001 || c.currentTime < this.nextMusic) return;
    const scales = [[0, 2, 4, 7, 9], [0, 3, 5, 7, 10], [0, 2, 5, 7, 9]];
    const scale = scales[Math.floor(Math.random() * scales.length)];
    const root = [196, 220, 174.6, 207.6][Math.floor(Math.random() * 4)] * (st.depth > 0.5 ? 0.75 : 1);
    const beat = 0.62 + Math.random() * 0.25, bars = 12 + Math.floor(Math.random() * 8);
    const note = (deg, oct) => root * 2 ** oct * 2 ** (scale[((deg % 5) + 5) % 5] / 12 + Math.floor(deg / 5));
    let t = c.currentTime + 0.5, deg = Math.floor(Math.random() * 5);
    for (let b = 0; b < bars; b++) {
      const chordRoot = [0, 3, 1, 4][b % 4];
      [0, 2, 4].forEach((k, i) => this.piano(t + i * 0.02, note(chordRoot + k, -1), 3.2, 0.05));
      for (let s = 0; s < 4; s++) {
        if (Math.random() < 0.55) {
          deg += [-2, -1, -1, 0, 1, 1, 2][Math.floor(Math.random() * 7)];
          deg = clamp(deg, -2, 9);
          this.piano(t + s * beat + (Math.random() < 0.2 ? beat / 2 : 0), note(deg, 1), 2.2, 0.075);
        }
      }
      t += beat * 4;
    }
    this.nextMusic = t + 90 + Math.random() * 150;
  },
  piano(t, f, dur, vol) {
    const c = this.ctx, g = c.createGain();
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + 0.008); g.gain.exponentialRampToValueAtTime(vol * 0.3, t + 0.4); g.gain.exponentialRampToValueAtTime(0.0005, t + dur);
    const dry = c.createGain(); dry.gain.value = 0.7; g.connect(dry); dry.connect(this.bus.music); g.connect(this.reverb);
    for (const [mul, type, v] of [[1, 'triangle', 1], [2, 'sine', 0.35], [3.01, 'sine', 0.12]]) {
      const o = c.createOscillator(); o.type = type; o.frequency.value = f * mul; o.detune.value = (Math.random() - 0.5) * 6;
      const og = c.createGain(); og.gain.value = v; o.connect(og); og.connect(g); o.start(t); o.stop(t + dur + 0.1);
    }
  },
};
// gameplay announces sounds and the soundscape on the event bus; the mixer plays them
Events.on('sfx', ({ name, opts }) => Sound.play(name, opts));
Events.on('audio:ambient', ({ state, dt, listener }) => { if (Sound.ready) Sound.updateAmbient(state, dt, listener); });
Object.assign(globalThis, { Sound });
});
