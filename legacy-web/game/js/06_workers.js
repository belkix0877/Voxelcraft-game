VC.module('workers', function () {
// ───────────────────────── worker pool (falls back to the main thread) ─────────────────────────
const Workers = {
  pool: [], idle: [], queue: [], pending: new Map(), seq: 1, sync: false, count: 0, busy: 0,
  init() {
    const n = clamp((navigator.hardwareConcurrency || 2) - 1, 1, 4);
    try {
      const D = Object.assign({}, VC.D); delete D.sounds; delete D.audio; // workers don't need the audio data
      const src = 'const VC = { D: ' + JSON.stringify(D) + ', module(n, f) { f(); } };\n' + VC.shared.map((f) => '(' + f.toString() + ')();').join('\n') +
        '\nonmessage = (e) => { const { id, type, d } = e.data; let r, err = null; try { r = handleJob(type, d); } catch (x) { err = String(x && x.stack || x); }' +
        ' postMessage({ id, r, err }, r ? transfersOf(r) : []); };';
      const url = URL.createObjectURL(new Blob([src], { type: 'text/javascript' }));
      for (let i = 0; i < n; i++) {
        const w = new Worker(url);
        w.onmessage = (e) => this.done(w, e.data);
        w.onerror = (e) => { console.warn('worker error', e.message); this.fallback(); };
        this.pool.push(w); this.idle.push(w);
      }
      this.count = n;
    } catch (e) { console.warn('Workers unavailable, using main thread:', e.message); this.sync = true; this.count = 0; }
  },
  fallback() {
    if (this.sync) return;
    this.sync = true;
    for (const w of this.pool) w.terminate();
    this.pool = []; this.idle = [];
    // re-run whatever was in flight on the main thread
    for (const [id, job] of this.pending) this.queue.unshift(job);
    this.pending.clear(); this.busy = 0;
  },
  // prio: lower runs first
  run(type, d, prio, cb) {
    this.queue.push({ id: this.seq++, type, d, prio, cb });
  },
  pump(budgetMs) {
    if (!this.queue.length) return;
    this.queue.sort((a, b) => a.prio - b.prio);
    if (this.sync) {
      const t0 = performance.now();
      while (this.queue.length && performance.now() - t0 < budgetMs) {
        const job = this.queue.shift();
        let r = null; try { r = handleJob(job.type, job.d); } catch (e) { console.error(e); }
        job.cb(r);
      }
      return;
    }
    while (this.idle.length && this.queue.length) {
      const job = this.queue.shift(), w = this.idle.pop();
      this.pending.set(job.id, job); this.busy++;
      w.postMessage({ id: job.id, type: job.type, d: job.d });
    }
  },
  done(w, msg) {
    const job = this.pending.get(msg.id);
    this.pending.delete(msg.id); this.busy--;
    this.idle.push(w);
    if (msg.err) console.error('job failed', msg.err);
    if (job) job.cb(msg.err ? null : msg.r);
  },
  // drop queued (not yet started) jobs matching a predicate
  cancel(pred) { this.queue = this.queue.filter((j) => !pred(j)); },
};
Object.assign(globalThis, { Workers });
});
