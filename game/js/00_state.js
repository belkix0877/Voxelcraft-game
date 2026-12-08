VC.module('state', function () {
// ───────────────────────── game state machine ─────────────────────────
//   title (Menu) → loading → play (Playing) ⇄ paused / inv (Inventory) → dead (GameOver) → play
// Every change goes through GameState.set, which refuses moves the table doesn't allow and
// announces the change on the event bus as "state" { from, to }.
const STATE_NAMES = { title: 'Menu', loading: 'Loading', play: 'Playing', paused: 'Paused', inv: 'Inventory', dead: 'GameOver' };
const TRANSITIONS = {
  title: ['loading'],
  loading: ['play'],
  play: ['paused', 'inv', 'dead', 'loading'],
  paused: ['play', 'loading'],
  inv: ['play', 'paused', 'dead', 'loading'],
  dead: ['play', 'loading', 'paused'],
};
// any state may return to the menu (quit, failed load)
for (const s in TRANSITIONS) if (s !== 'title') TRANSITIONS[s].push('title');

const GameState = {
  current: 'title',
  names: STATE_NAMES,
  can(to) { return to === this.current || (TRANSITIONS[this.current] || []).includes(to); },
  set(to) {
    const from = this.current;
    if (to === from) return true;
    if (!(to in STATE_NAMES)) throw new Error(`Unknown game state "${to}"`);
    if (!this.can(to)) { console.warn(`[state] ${from} → ${to} is not allowed`); return false; }
    this.current = to;
    Events.emit('state', { from, to });
    return true;
  },
  is(...states) { return states.includes(this.current); },
  // the world simulates in these states (the inventory doesn't pause the game)
  get simulating() { return this.current === 'play' || this.current === 'inv' || this.current === 'dead'; },
};

Object.assign(globalThis, { GameState });
});
