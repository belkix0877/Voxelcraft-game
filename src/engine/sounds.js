// Lightweight sound manager built on the WebAudio API. Loads the generated
// WAV files, decodes them once, and plays one-shot instances with optional
// pitch variation. Mapped to the block "sound" categories used in blocks.js.
const SOUND_FILES = [
  "dig_grass", "dig_dirt", "dig_stone", "dig_wood", "dig_sand", "dig_glass",
  "place", "step", "click", "hurt", "splash", "zombie", "mob_hurt",
  "eat", "craft", "pickup", "explode",
];

export class Sounds {
  constructor(basePath = "assets/sounds/") {
    this.basePath = basePath;
    this.ctx = null;
    this.buffers = {};
    this.enabled = true;
    this.volume = 0.7;
    this._lastStep = 0;
  }

  async init() {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) {
      this.enabled = false;
      return;
    }
    this.ctx = new AC();
    this.master = this.ctx.createGain();
    this.master.gain.value = this.volume;
    this.master.connect(this.ctx.destination);
    await Promise.all(
      SOUND_FILES.map(async (name) => {
        try {
          const res = await fetch(this.basePath + name + ".wav");
          const arr = await res.arrayBuffer();
          this.buffers[name] = await this.ctx.decodeAudioData(arr);
        } catch (e) {
          /* missing sound: skip silently */
        }
      })
    );
  }

  resume() {
    if (this.ctx && this.ctx.state === "suspended") this.ctx.resume();
  }

  setVolume(v) {
    this.volume = v;
    if (this.master) this.master.gain.value = v;
  }

  play(name, { pitch = 1, gain = 1 } = {}) {
    if (!this.enabled || !this.ctx || !this.buffers[name]) return;
    const src = this.ctx.createBufferSource();
    src.buffer = this.buffers[name];
    src.playbackRate.value = pitch * (0.92 + Math.random() * 0.16);
    const g = this.ctx.createGain();
    g.gain.value = gain;
    src.connect(g);
    g.connect(this.master);
    src.start();
  }

  // Map block "sound" category to dig/place clips.
  dig(category) {
    const map = {
      grass: "dig_grass", dirt: "dig_dirt", stone: "dig_stone",
      wood: "dig_wood", sand: "dig_sand", glass: "dig_glass", splash: "splash",
    };
    this.play(map[category] || "dig_stone");
  }

  place() {
    this.play("place");
  }

  step() {
    const now = performance.now();
    if (now - this._lastStep > 320) {
      this._lastStep = now;
      this.play("step", { gain: 0.6 });
    }
  }
}
