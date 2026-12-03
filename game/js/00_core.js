'use strict';
// ───────────────────────── module registry ─────────────────────────
// Shared modules run on the page AND inside Web Workers (their source is re-used via
// Function.prototype.toString), so they must only touch globals they export themselves.
const VC = {
  version: '4.0.0',
  shared: [],
  module(name, fn, shared) { if (shared) this.shared.push(fn); fn(); },
};
