VC.module('ui', function () {
// ───────────────────────── DOM user interface ─────────────────────────
const $ = (id) => document.getElementById(id);
const magOf_ = (s) => s.mag ?? magCap(s);
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
// graphics APIs the launchers can ask the browser for (the game itself always draws the same way)
const API_NAMES = { opengl: 'OpenGL', directx: 'DirectX 11', vulkan: 'Vulkan', metal: 'Metal', software: 'Software (CPU)' };
const apiKey = (gi) => (gi.software ? 'software' : { 'Direct3D 11': 'directx', 'Direct3D 9': 'directx', OpenGL: 'opengl', Vulkan: 'vulkan', Metal: 'metal' }[gi.api] || '');
const apiLabel = (gi) => API_NAMES[apiKey(gi)] || 'Automatic';
const requestedApi = () => { const m = /[#&]api=([a-z]+)/.exec(location.hash); return m ? m[1] : ''; };
const UI = {
  glyph: {},
  init(atlas) {
    this.atlas = atlas;
    // every menu button clicks (segmented choices and settings tabs make their own sound)
    document.addEventListener('click', (e) => { const b = e.target.closest && e.target.closest('button.btn'); if (b && !b.closest('.seg')) Events.emit('sfx', { name: 'click', opts: { vol: 0.6 } }); });
    // desktop app: the graphics API can be switched from the settings (it restarts the game)
    if (window.voxelcraftDesktop) window.voxelcraftDesktop.graphics().then((g) => { this.desktopApis = g.apis; Settings.d.gfxApi = g.api; }).catch(() => {});
    // menu keys: the UI hears input first and swallows what belongs to its screens
    Input.capture = (code) => this.captureKey(code);
    Events.on('input:text', ({ code }) => { if (code === 'Enter' && this.current === 'scr-create') $('btnCreateGo').click(); });
    Events.on('input:key', (ev) => {
      if (ev.code !== 'Escape') return;
      if (this.current === 'scr-settings') { $('btnSettingsDone').click(); ev.stop = true; }
      else if (this.current === 'scr-create') { this.show('scr-worlds'); ev.stop = true; }
      else if (this.current === 'scr-worlds') { this.show('scr-title'); ev.stop = true; }
    });
    this.bindHud();
    const red = '#d8432f', dark = '#3b1712', ink = '#160b08';
    this.glyph.heart = [glyphURL(HEART_ROWS, { x: ink, a: red, b: red }), glyphURL(HEART_ROWS, { x: ink, a: red, b: dark }), glyphURL(HEART_ROWS, { x: ink, a: dark, b: dark })];
    const meat = '#b8692a', bone = '#efe6d2', fd = '#3a2414';
    this.glyph.food = [glyphURL(FOOD_ROWS, { x: ink, a: meat, b: meat, w: bone }), glyphURL(FOOD_ROWS, { x: ink, a: fd, b: meat, w: bone }), glyphURL(FOOD_ROWS, { x: ink, a: fd, b: fd, w: '#6b6458' })];
    const steel = '#d9dde3', sd = '#3a3d44';
    this.glyph.armor = [glyphURL(ARMOR_ROWS, { x: ink, a: steel, b: steel }), glyphURL(ARMOR_ROWS, { x: ink, a: steel, b: sd }), glyphURL(ARMOR_ROWS, { x: ink, a: sd, b: sd })];
    this.glyph.bubble = glyphURL(['.xxx.', 'xwbbx', 'xbbbx', 'xbbbx', '.xxx.'], { x: '#1d3d7a', w: '#ffffff', b: '#7fb2ff' }, 4);
    const hb = $('hotbar');
    this.hotSlots = [];
    for (let i = 0; i < 9; i++) { const s = this.slotEl(); hb.appendChild(s); this.hotSlots.push(s); }
    drawLogo($('logo'), atlas);
    const inv = $('scr-inv');
    inv.addEventListener('contextmenu', (e) => e.preventDefault());
    inv.addEventListener('mousemove', (e) => this.moveCursor(e.clientX, e.clientY));
    inv.addEventListener('mousedown', (e) => {
      const el = e.target.closest('.slot');
      if (!el || !el._ref) return;
      e.preventDefault();
      if (e.detail >= 2 && e.button === 0 && !e.shiftKey && G.cursor && ['inv', 'chest', 'grid'].includes(el._ref.k)) this.gather();
      else this.slotClick(el._ref, e.button === 0 && e.ctrlKey ? 2 : e.button, e.shiftKey);
      Sound.play('click', { vol: 0.5 });
      this.renderInv(); this.hoverSlot(el);
    });
    inv.addEventListener('mouseover', (e) => this.hoverSlot(e.target.closest('.slot')));
    $('btnSort').onclick = () => { this.sortInventory(); Sound.play('click'); this.renderInv(); };
  },
  show(id) { for (const s of document.querySelectorAll('.screen')) s.classList.toggle('hidden', s.id !== id); this.current = id; },
  slotEl(ref) {
    const d = document.createElement('div'); d.className = 'slot';
    d.innerHTML = '<img alt=""><span class="n"></span><div class="dur hidden"><i></i></div>';
    d._img = d.firstChild; d._n = d.children[1]; d._dur = d.children[2];
    d._img.style.visibility = 'hidden';
    if (ref) d._ref = ref;
    return d;
  },
  fillSlot(el, st, ghost) {
    const id = st ? st.id : ghost || 0;
    if (el._id !== id) {
      el._id = id;
      if (id) { el._img.src = iconURL(id, this.atlas); el._img.style.visibility = 'visible'; } else el._img.style.visibility = 'hidden';
    }
    el.classList.toggle('ghost', !st && !!ghost);
    el._n.textContent = st && st.count > 1 ? st.count : '';
    const info = st && ITEMS[st.id];
    if (info && info.dur && st.dur < info.dur) {
      const f = st.dur / info.dur;
      el._dur.classList.remove('hidden');
      el._dur.firstChild.style.width = f * 100 + '%';
      el._dur.firstChild.style.background = `hsl(${Math.round(f * 120)},80%,45%)`;
    } else el._dur.classList.add('hidden');
  },
  renderHotbar() { for (let i = 0; i < 9; i++) { this.fillSlot(this.hotSlots[i], G.inv.slots[i]); this.hotSlots[i].classList.toggle('sel', i === G.sel); } },
  renderVitals() {
    const surv = G.mode === 'survival';
    $('vitals').style.visibility = surv ? 'visible' : 'hidden';
    if (!surv || !G.player) return;
    const P = G.player, armor = G.inv.armorPoints();
    const key = `${Math.ceil(P.health)}|${Math.ceil(P.hunger)}|${Math.ceil(P.air)}|${armor}`;
    if (key === this._vkey) return;
    this._vkey = key;
    const row = (el, val, set, n = 10) => { let h = ''; for (let i = 0; i < n; i++) { const v = val - i * 2; h += `<img alt="" src="${set[v >= 2 ? 0 : v >= 1 ? 1 : 2]}">`; } el.innerHTML = h; };
    row($('hearts'), Math.ceil(P.health), this.glyph.heart);
    row($('food'), Math.ceil(P.hunger), this.glyph.food);
    if (armor > 0) row($('armorbar'), armor, this.glyph.armor); else $('armorbar').innerHTML = '';
    const b = $('bubbles');
    b.innerHTML = P.air < P.maxAir ? `<img alt="" src="${this.glyph.bubble}">`.repeat(Math.max(0, Math.ceil((P.air / P.maxAir) * 10))) : '';
  },
  toast(text, id, warn) {
    const t = document.createElement('div'); t.className = 'toast' + (warn ? ' warn' : '');
    t.innerHTML = (id ? `<img alt="" src="${iconURL(id, this.atlas)}">` : '') + '<span></span>';
    t.lastChild.textContent = text;
    const box = $('toasts'); box.appendChild(t);
    while (box.children.length > 5) box.firstChild.remove();
    setTimeout(() => t.remove(), 2600);
  },
  itemName(name) {
    const el = $('itemname'); el.textContent = name; el.style.opacity = name ? 1 : 0;
    clearTimeout(this._inT); this._inT = setTimeout(() => (el.style.opacity = 0), 1600);
  },
  flash(id, hold = 0) {
    const h = $(id); h.style.transition = 'none'; h.style.opacity = 1;
    clearTimeout(h._ft); h._ft = setTimeout(() => { h.style.transition = ''; h.style.opacity = 0; }, hold * 1000 + 16);
  },

  // ── containers ──
  openContainer(type, extra = {}) {
    const C = { type, grid: [], w: 0, ...extra };
    if (type === 'inv' && G.mode === 'creative') C.type = 'creative';
    if (C.type === 'inv') { C.w = 2; C.grid = new Array(4).fill(null); }
    if (C.type === 'table' || C.type === 'gunsmith') { C.w = 3; C.grid = new Array(9).fill(null); }
    C.station = C.type === 'gunsmith' ? 'bench' : null;
    G.container = C;
    const top = $('invTop'); top.innerHTML = ''; this.topSlots = [];
    const addSlot = (parent, ref, cls) => { const s = this.slotEl(ref); if (cls) s.classList.add(cls); parent.appendChild(s); this.topSlots.push(s); return s; };
    const title = (t) => { const p = document.createElement('p'); p.className = 'top-title'; p.textContent = t; return p; };
    if (C.type === 'inv' || C.type === 'creative') {
      // a live preview of your character, wearing your armor
      if (!G.doll && G.renderer) G.doll = new Doll(G.renderer.atlas);
      if (G.doll && G.doll.g) top.appendChild(G.doll.cv);
      const arm = document.createElement('div'); arm.className = 'armor-col';
      for (let i = 0; i < 4; i++) addSlot(arm, { k: 'armor', i }, 'armor');
      top.appendChild(arm);
    }
    if (C.type === 'inv' || C.type === 'table' || C.type === 'gunsmith') {
      const wrap = document.createElement('div');
      wrap.appendChild(title(C.type === 'gunsmith' ? 'Gunsmith bench · guns, ammo, attachments (gun + attachment fits it)' : C.type === 'table' ? 'Crafting table' : 'Crafting'));
      const g = document.createElement('div'); g.className = 'craft'; g.style.gridTemplateColumns = `repeat(${C.w}, var(--slot-size))`;
      for (let i = 0; i < C.w * C.w; i++) addSlot(g, { k: 'grid', i });
      wrap.appendChild(g); top.appendChild(wrap);
      const ar = document.createElement('div'); ar.className = 'arrow'; top.appendChild(ar);
      addSlot(top, { k: 'out' }, 'out');
      const rb = document.createElement('button'); rb.className = 'btn small rb-toggle'; rb.type = 'button'; rb.textContent = 'Recipes';
      rb.onclick = () => { this.recipesOpen = !this.recipesOpen; this.renderRecipes(); };
      top.appendChild(rb);
    } else if (C.type === 'furnace') {
      const wrap = document.createElement('div'); wrap.appendChild(title('Furnace'));
      const f = document.createElement('div'); f.className = 'furnace';
      addSlot(f, { k: 'f', slot: 'input' });
      const ar = document.createElement('div'); ar.className = 'arrow'; ar.style.gridRow = '2'; ar.style.gridColumn = '2'; ar.innerHTML = '<div class="fill"></div>'; f.appendChild(ar);
      const out = addSlot(f, { k: 'f', slot: 'output' }, 'out'); out.style.gridRow = '1 / 4'; out.style.gridColumn = '3';
      const fl = document.createElement('div'); fl.className = 'flame'; fl.style.gridRow = '2'; fl.style.gridColumn = '1'; fl.innerHTML = '<i></i>'; f.appendChild(fl);
      const fu = addSlot(f, { k: 'f', slot: 'fuel' }); fu.style.gridRow = '3'; fu.style.gridColumn = '1';
      wrap.appendChild(f); top.appendChild(wrap);
      this.furnaceArrow = ar.firstChild; this.furnaceFlame = fl.firstChild;
    } else if (C.type === 'chest') {
      const wrap = document.createElement('div'); wrap.appendChild(title('Chest'));
      const g = document.createElement('div'); g.className = 'grid9';
      for (let i = 0; i < 27; i++) addSlot(g, { k: 'chest', i });
      wrap.appendChild(g); top.appendChild(wrap);
    } else if (C.type === 'trade') {
      const m = C.villager, wrap = document.createElement('div'); wrap.className = 'trade-wrap';
      wrap.appendChild(title(`${PROF_NAMES[m.prof] || 'Villager'} · trades`));
      const list = document.createElement('div'); list.className = 'trades';
      wrap.appendChild(list); top.appendChild(wrap);
      this.tradeList = list; this.renderTrades();
    } else if (C.type === 'creative') {
      const wrap = document.createElement('div'); wrap.className = 'palette-wrap';
      wrap.innerHTML = '<div class="pal-head"><p class="top-title">All blocks and items</p><input id="palSearch" type="search" placeholder="Search" autocomplete="off" spellcheck="false"></div><p class="hint pal-hint">Click one to take a stack. Click the palette while holding a stack to delete it.</p>';
      const pal = document.createElement('div'); pal.className = 'palette';
      const ids = allItemIds();
      const fill = (q) => {
        pal.innerHTML = '';
        for (const id of ids) {
          if (q && !itemName(id).toLowerCase().includes(q)) continue;
          const s = this.slotEl({ k: 'pal', id }); pal.appendChild(s); this.fillSlot(s, mkStack(id, 1));
        }
      };
      fill('');
      wrap.appendChild(pal); top.appendChild(wrap);
      const si = wrap.querySelector('#palSearch');
      si.addEventListener('input', () => fill(si.value.trim().toLowerCase()));
      si.addEventListener('keydown', (e) => e.stopPropagation());
    }
    const main = $('invMain'), hot = $('invHot');
    main.innerHTML = ''; hot.innerHTML = ''; this.invSlots = [];
    for (let i = 9; i < 36; i++) { const s = this.slotEl({ k: 'inv', i }); main.appendChild(s); this.invSlots[i] = s; }
    for (let i = 0; i < 9; i++) { const s = this.slotEl({ k: 'inv', i }); hot.appendChild(s); this.invSlots[i] = s; }
    G.cursor = null;
    this.renderInv(); this.renderRecipes();
  },
  // offers: what it costs on the left, what you get on the right; greyed out until you can afford it
  renderTrades() {
    const C = G.container, list = this.tradeList;
    if (!C || C.type !== 'trade' || !list) return;
    const icon = (id, n) => `<span class="ic" title="${esc(itemName(id))}"><img alt="" src="${iconURL(id, this.atlas)}"><b>${n > 1 ? n : ''}</b></span>`;
    list.innerHTML = '';
    for (const [cid, cn, rid, rn] of C.villager.trades || []) {
      const row = document.createElement('div'), ok = G.inv.count(cid) >= cn;
      row.className = 'trade' + (ok ? '' : ' cant');
      row.innerHTML = `${icon(cid, cn)}<span class="tarrow">→</span>${icon(rid, rn)}<span class="tname">${esc(itemName(rid))}</span>`;
      const btn = document.createElement('button'); btn.type = 'button'; btn.className = 'btn small'; btn.textContent = 'Trade'; btn.disabled = !ok;
      btn.onclick = () => {
        if (G.inv.count(cid) < cn) return;
        G.inv.take(cid, cn);
        const left = G.inv.add(rid, rn);
        if (left) G.dropItem(rid, left);
        Sound.play('pop'); Sound.play('villager', { vol: 0.6 });
        this.renderInv(); this.renderHotbar();
      };
      row.appendChild(btn); list.appendChild(row);
    }
  },
  closeContainer() {
    const C = G.container; if (!C) return;
    const back = (st) => { if (!st) return; const left = G.inv.add(st.id, st.count, st.dur); if (left) G.dropItem(st.id, left, st.dur); };
    C.grid.forEach(back); back(G.cursor);
    G.cursor = null; G.container = null;
    $('tip').classList.add('hidden');
    this.renderHotbar(); this.renderVitals();
  },
  refGet(r) {
    const C = G.container;
    switch (r.k) {
      case 'inv': return G.inv.slots[r.i];
      case 'armor': return G.inv.armor[r.i];
      case 'grid': return C.grid[r.i];
      case 'f': return C.f[r.slot];
      case 'chest': return C.chest.slots[r.i];
      case 'out': { const m = matchRecipe(C.grid, C.w, C.station); return m ? m.stack || mkStack(m.id, m.count) : null; }
      case 'pal': return mkStack(r.id, 1);
    }
    return null;
  },
  refSet(r, st) {
    if (st && st.count <= 0) st = null;
    const C = G.container;
    if (r.k === 'inv') G.inv.slots[r.i] = st;
    else if (r.k === 'armor') G.inv.armor[r.i] = st;
    else if (r.k === 'grid') C.grid[r.i] = st;
    else if (r.k === 'f') C.f[r.slot] = st;
    else if (r.k === 'chest') C.chest.slots[r.i] = st;
  },
  moveInto(st, getS, setS, idxs) {
    const max = maxStack(st.id);
    if (max > 1) for (const i of idxs) { const s = getS(i); if (s && s.id === st.id && s.count < max) { const t = Math.min(st.count, max - s.count); s.count += t; st.count -= t; if (!st.count) return 0; } }
    for (const i of idxs) if (!getS(i)) { setS(i, { ...st }); st.count = 0; return 0; }
    return st.count;
  },
  armorFits(r, st) { const a = st && ITEMS[st.id] && ITEMS[st.id].armor; return !!a && a.slot === r.i; },
  slotClick(r, button, shift) {
    const C = G.container, cur = G.cursor;
    if (r.k === 'pal') {
      if (cur) { G.cursor = null; return; }
      if (shift) G.inv.add(r.id, maxStack(r.id)); else G.cursor = mkStack(r.id, maxStack(r.id));
      return;
    }
    if (r.k === 'out') {
      const m = matchRecipe(C.grid, C.w, C.station); if (!m) return;
      if (m.stack) { // fitting an attachment hands back the same gun, modified
        if (cur) return;
        G.cursor = m.stack; consumeGrid(C.grid); Sound.play('magin'); G.stats.crafted++; return;
      }
      if (shift) {
        for (let guard = 0; guard < 64; guard++) {
          const mm = matchRecipe(C.grid, C.w, C.station);
          if (!mm || mm.id !== m.id || G.inv.room(mm.id) < mm.count) break;
          G.inv.add(mm.id, mm.count); consumeGrid(C.grid);
        }
      } else if (!cur) { G.cursor = mkStack(m.id, m.count); consumeGrid(C.grid); }
      else if (cur.id === m.id && cur.count + m.count <= maxStack(m.id)) { cur.count += m.count; consumeGrid(C.grid); }
      G.stats.crafted++;
      return;
    }
    const st = this.refGet(r);
    if (r.k === 'armor') {
      if (cur && !this.armorFits(r, cur)) return;
      if (shift && st) { if (!G.inv.add(st.id, 1, st.dur)) this.refSet(r, null); return; }
      this.refSet(r, cur || null); G.cursor = st || null; return;
    }
    const takeOnly = r.k === 'f' && r.slot === 'output';
    if (shift && st) {
      let left = st.count;
      if (r.k === 'inv') {
        const arm = ITEMS[st.id] && ITEMS[st.id].armor;
        if (arm && !G.inv.armor[arm.slot]) { G.inv.armor[arm.slot] = st; this.refSet(r, null); return; }
        if (C.type === 'furnace' && SMELT[st.id] !== undefined) left = this.moveInto(st, (s) => C.f[s], (s, v) => (C.f[s] = v), ['input']);
        else if (C.type === 'furnace' && fuelOf(st.id)) left = this.moveInto(st, (s) => C.f[s], (s, v) => (C.f[s] = v), ['fuel']);
        else if (C.type === 'chest') left = this.moveInto(st, (i) => C.chest.slots[i], (i, v) => (C.chest.slots[i] = v), [...Array(27).keys()]);
        else {
          const dest = r.i < 9 ? [...Array(27).keys()].map((k) => k + 9) : [...Array(9).keys()];
          left = this.moveInto(st, (i) => G.inv.slots[i], (i, v) => (G.inv.slots[i] = v), dest);
        }
      } else left = G.inv.add(st.id, st.count, st.dur);
      st.count = left; this.refSet(r, left ? st : null);
      return;
    }
    if (takeOnly) {
      if (!st) return;
      if (!cur) { G.cursor = st; this.refSet(r, null); }
      else if (cur.id === st.id && cur.count + st.count <= maxStack(st.id)) { cur.count += st.count; this.refSet(r, null); }
      return;
    }
    if (button === 2) {
      if (!cur && st) { const half = Math.ceil(st.count / 2); G.cursor = { ...st, count: half }; st.count -= half; this.refSet(r, st.count ? st : null); }
      else if (cur && !st) { this.refSet(r, { ...cur, count: 1 }); cur.count--; if (!cur.count) G.cursor = null; }
      else if (cur && st && cur.id === st.id && st.count < maxStack(st.id)) { st.count++; cur.count--; if (!cur.count) G.cursor = null; }
      return;
    }
    if (!cur) { if (st) { G.cursor = st; this.refSet(r, null); } return; }
    if (!st) { this.refSet(r, cur); G.cursor = null; return; }
    if (st.id === cur.id && maxStack(st.id) > 1) { const t = Math.min(cur.count, maxStack(st.id) - st.count); st.count += t; cur.count -= t; if (!cur.count) G.cursor = null; return; }
    this.refSet(r, cur); G.cursor = st;
  },
  renderInv() {
    if (!G.container) return;
    for (let i = 0; i < 36; i++) this.fillSlot(this.invSlots[i], G.inv.slots[i]);
    if (G.container.type === 'trade' && !this._inTrades) { this._inTrades = true; this.renderTrades(); this._inTrades = false; }
    for (const s of this.topSlots) {
      if (s._ref.k === 'pal') continue;
      this.fillSlot(s, this.refGet(s._ref), s._ref.k === 'armor' ? armorId(0, s._ref.i) : 0);
    }
    const c = $('cursor'), cur = G.cursor;
    c.innerHTML = cur ? `<img alt="" src="${iconURL(cur.id, this.atlas)}"><span class="n">${cur.count > 1 ? cur.count : ''}</span>` : '';
    this.renderHotbar();
    if (this.recipesOpen) this.renderRecipes();
  },
  // double-click: pull matching items into the held stack
  gather() {
    const cur = G.cursor, max = maxStack(cur.id), C = G.container;
    if (max <= 1) return;
    const pools = [G.inv.slots]; if (C && C.type === 'chest') pools.push(C.chest.slots);
    for (const arr of pools) for (let i = 0; i < arr.length && cur.count < max; i++) {
      const s = arr[i]; if (!s || s.id !== cur.id) continue;
      const t = Math.min(s.count, max - cur.count); cur.count += t; s.count -= t; if (!s.count) arr[i] = null;
    }
  },
  sortInventory() {
    const items = G.inv.slots.slice(9).filter(Boolean); G.inv.slots.fill(null, 9);
    const merged = [];
    for (const s of items) {
      const max = maxStack(s.id), m = max > 1 && merged.find((x) => x.id === s.id && x.count < max);
      if (m) { const t = Math.min(s.count, max - m.count); m.count += t; s.count -= t; }
      if (s.count) merged.push(s);
    }
    const cat = (id) => (isBlockId(id) ? 0 : ITEMS[id].tool ? 1 : ITEMS[id].armor ? 2 : ITEMS[id].food ? 3 : 4);
    merged.sort((a, b) => cat(a.id) - cat(b.id) || a.id - b.id || b.count - a.count);
    merged.forEach((s, i) => { G.inv.slots[9 + i] = s; });
  },
  swapHotbar(n) {
    const r = this.hoverRef; if (!r || (r.k === 'inv' && r.i === n)) return;
    const a = this.refGet(r), b = G.inv.slots[n];
    if (r.k === 'armor' && b && !this.armorFits(r, b)) return;
    if (r.k === 'f' && r.slot === 'output' && b) return;
    this.refSet(r, b || null); G.inv.slots[n] = a || null;
    Sound.play('click', { vol: 0.5 }); this.renderInv();
  },
  // ── recipe book ──
  renderRecipes() {
    const box = $('recipes'), C = G.container;
    const show = this.recipesOpen && C && (C.type === 'inv' || C.type === 'table' || C.type === 'gunsmith');
    box.classList.toggle('hidden', !show);
    if (!show) return;
    const onlyCraftable = $('rbCraftable').checked, w = C.w;
    const list = $('rbList');
    const seen = new Set(), frag = document.createDocumentFragment();
    for (const r of RECIPES) {
      if (!!r.bench !== (C.station === 'bench')) continue; // the bench shows gun recipes, other grids the rest
      const key = r.out[0] + ':' + r.idx;
      if (seen.has(r.out[0]) && !r.rows) continue;
      seen.add(r.out[0]);
      const can = canCraft(r, G.inv, w), fits = !r.table || w >= 3;
      if (onlyCraftable && !can) continue;
      const s = this.slotEl(); s.classList.add('rb'); s.classList.toggle('no', !can); s.classList.toggle('needs-table', !fits);
      this.fillSlot(s, mkStack(r.out[0], r.out[1]));
      s.title = itemName(r.out[0]) + (r.out[1] > 1 ? ` ×${r.out[1]}` : '') + (!fits ? ' · needs a crafting table' : !can ? ' · missing ingredients' : '');
      s.onclick = () => this.fillRecipe(r);
      s.onmouseenter = () => this.previewRecipe(r);
      frag.appendChild(s);
    }
    const sig = [...frag.children].map((s) => s.title).join('|');
    if (sig !== this._rbSig) { list.innerHTML = ''; list.appendChild(frag); this._rbSig = sig; }
  },
  previewRecipe(r) {
    const w = r.table ? 3 : 2, cells = recipeLayout(r, w) || [];
    const box = $('rbPreview');
    box.style.gridTemplateColumns = `repeat(${w}, 30px)`;
    box.innerHTML = cells.map((c) => `<span>${c !== null ? `<img alt="" src="${iconURL(firstId(c), this.atlas)}">` : ''}</span>`).join('');
    $('rbName').textContent = itemName(r.out[0]) + (r.out[1] > 1 ? ` ×${r.out[1]}` : '');
  },
  fillRecipe(r) {
    const C = G.container;
    const cells = recipeLayout(r, C.w);
    if (!cells) { this.toast('Needs a crafting table', r.out[0], true); return; }
    // put whatever is in the grid back first
    C.grid.forEach((st, i) => { if (st) { const left = G.inv.add(st.id, st.count, st.dur); C.grid[i] = left ? { ...st, count: left } : null; } });
    if (C.grid.some(Boolean) || !canCraft(r, G.inv, C.w)) { this.toast('Missing ingredients for ' + itemName(r.out[0]), r.out[0], true); this.renderInv(); return; }
    cells.forEach((want, i) => { if (want === null) return; const got = G.inv.take(want, 1); if (got.length) C.grid[i] = mkStack(got[0], 1); });
    Sound.play('click');
    this.renderInv();
  },
  updateFurnaceUI() {
    const C = G.container; if (!C || C.type !== 'furnace') return;
    const f = C.f;
    if (this.furnaceArrow) this.furnaceArrow.style.width = (f.cook / COOK_TIME) * 30 + 'px';
    if (this.furnaceFlame) this.furnaceFlame.style.height = (f.burnMax ? (f.burn / f.burnMax) * 26 : 0) + 'px';
    const k = JSON.stringify([f.input, f.fuel, f.output]);
    if (k !== this._fk) { this._fk = k; this.renderInv(); }
  },
  moveCursor(x, y) {
    const c = $('cursor'); c.style.left = x + 'px'; c.style.top = y + 'px';
    const t = $('tip'); t.style.left = x + 16 + 'px'; t.style.top = y - 34 + 'px';
  },
  hoverSlot(el) {
    this.hoverRef = el && el._ref && el._ref.k !== 'pal' && el._ref.k !== 'out' ? el._ref : null;
    const t = $('tip');
    const st = el && el._ref ? this.refGet(el._ref) : null;
    if (!st || G.cursor) { t.classList.add('hidden'); return; }
    const info = ITEMS[st.id];
    let sub = '';
    if (info && info.armor) sub = `+${info.armor.points} armor · Durability ${st.dur} / ${info.dur}`;
    else if (info && info.dur) sub = `Durability ${st.dur} / ${info.dur}`;
    else if (GUNS[st.id]) sub = `${magOf_(st)} / ${magCap(st)} loaded` + (st.att && st.att.length ? ` · ${st.att.map((k) => itemName(ATTACH_ITEM[k])).join(', ')}` : ' · no attachments');
    else if (info && info.desc) sub = info.desc;
    else if (info && info.food) sub = `Restores ${info.food / 2} food`;
    else if (fuelOf(st.id) && G.container && G.container.type === 'furnace') sub = `Fuel: smelts ${Math.max(1, Math.round(fuelOf(st.id) / COOK_TIME))} items`;
    t.innerHTML = '<span></span>' + (sub ? `<small>${esc(sub)}</small>` : '');
    t.firstChild.textContent = itemName(st.id);
    t.classList.remove('hidden');
  },

  // ── settings screen ──
  settingsTab: 'graphics',
  openSettings(back) {
    this.settingsBack = back;
    this.show('scr-settings');
    this.renderSettings();
  },
  renderSettings() {
    const S = Settings.d, box = $('setBody');
    for (const b of document.querySelectorAll('#setTabs button')) b.classList.toggle('on', b.dataset.tab === this.settingsTab);
    const rows = [];
    const sel = (k, label, opts, hint) => rows.push({ k, label, type: 'select', opts, hint });
    const rng = (k, label, min, max, step, fmt, hint) => rows.push({ k, label, type: 'range', min, max, step, fmt, hint });
    const tog = (k, label, hint) => rows.push({ k, label, type: 'toggle', hint });
    if (this.settingsTab === 'graphics') {
      const gi = G.gpu || {};
      rows.push({ type: 'info', html: `<b>${esc(gi.name || 'Unknown GPU')}</b> · ${esc(apiLabel(gi))}${gi.software ? ' · <span class="warn">software rendering (no GPU acceleration)</span>' : ''}` });
      // graphics API: the browser picks it at startup, so the launcher (or the desktop app) chooses it
      const want = requestedApi(), got = apiKey(gi);
      const fell = want && want !== 'software' && got && want !== got ? `<br><span class="warn">You chose ${esc(API_NAMES[want] || want)}, but your graphics driver couldn't start it, so the game is using ${esc(API_NAMES[got])}.</span>` : '';
      if (this.desktopApis) sel('gfxApi', 'Graphics API', this.desktopApis.map((a) => [a, API_NAMES[a]]), 'Switching restarts the game.');
      else rows.push({ type: 'info', html: `Graphics API: <b>${esc(API_NAMES[got] || apiLabel(gi))}</b>${fell}<br>${/Mac/.test(navigator.userAgent)
        ? 'To switch between Metal and OpenGL, or to open the game in a browser window instead of its own, hold <b>Option</b> while opening Voxelcraft.'
        : /Win/.test(navigator.userAgent) ? 'To switch between OpenGL, DirectX and Vulkan, or to open the game in a browser window instead of its own, close the game and run <b>Launcher Options.bat</b> in the game folder.'
        : 'Open the game with its launcher to choose the graphics API.'}` });
      sel('preset', 'Quality preset', [['low', 'Low'], ['medium', 'Medium'], ['high', 'High'], ['ultra', 'Ultra'], ['custom', 'Custom']], 'Pick a starting point, then fine-tune below.');
      rng('rd', 'Render distance', 2, 16, 1, (v) => `${v} chunks`);
      rng('simDist', 'Simulation distance', 2, 8, 1, (v) => `${v} chunks`, 'How far around you mobs move, crops grow and water flows. Further chunks are still drawn, just paused. Lower helps slower processors.');
      rng('entityDist', 'Entity distance', 16, 128, 16, (v) => `${v} blocks`, 'How far away creatures are drawn and animated.');
      rng('resScale', 'Resolution scale', 0.5, 1, 0.05, (v) => `${Math.round(v * 100)}%`, 'Lower renders fewer pixels for more speed.');
      sel('hidpi', 'High-resolution screens', [['full', 'Full sharpness'], ['balanced', 'Balanced'], ['fast', 'Performance']], 'On Retina and 4K screens, caps how many pixels are drawn before scaling up. Big speed-up on laptops.');
      tog('dynRes', 'Dynamic resolution', 'Lowers resolution automatically when FPS drops.');
      sel('fpsCap', 'Max frame rate', [[0, 'Match display (V-Sync)'], [30, '30 FPS'], [60, '60 FPS'], [120, '120 FPS'], [144, '144 FPS']]);
      sel('shading', 'Shading', [['fancy', 'Fancy (shadows, reflections)'], ['fast', 'Fast (for older or low-power GPUs)']], 'Fast skips shadows, water reflections and light through leaves for a big speed-up.');
      sel('shadows', 'Shadows', [['off', 'Off'], ['low', 'Low'], ['high', 'High'], ['ultra', 'Ultra']], 'Sun and moon shadows from terrain, trees and mobs. Higher reaches farther and looks sharper.');
      tog('post', 'Bloom and light shafts', 'Bright lights glow and sunbeams stream past hills and clouds.');
      tog('smooth', 'Smooth lighting'); tog('ao', 'Ambient occlusion', 'Soft shadows in corners and under overhangs.');
      sel('leaves', 'Leaves', [['fancy', 'Fancy (see-through)'], ['fast', 'Fast (solid)']]);
      tog('tufts', 'Leaf detail', 'Soft leafy tufts round tree crowns (needs fancy leaves). Costs some speed.');
      sel('clouds', 'Clouds', [['fancy', 'Fancy (3D)'], ['fast', 'Fast (flat)'], ['off', 'Off']]);
      sel('particles', 'Particles', [['all', 'All'], ['reduced', 'Reduced'], ['off', 'Off']]);
      tog('mipmaps', 'Mipmapping', 'Smooths distant textures and reduces shimmer.');
      tog('msaa', 'Anti-aliasing (MSAA)', 'Applies after restarting the game.');
      tog('wave', 'Waving plants and leaves'); tog('water', 'Animated water'); tog('weather', 'Weather (rain and snow)');
      rng('gamma', 'Brightness', 0, 1, 0.05, (v) => (v < 0.25 ? 'Moody' : v > 0.75 ? 'Bright' : 'Normal'));
      rng('fov', 'Field of view', 50, 110, 1, (v) => `${v}°`);
      tog('bob', 'View bobbing'); tog('vignette', 'Vignette');
    } else if (this.settingsTab === 'controls') {
      rng('sens', 'Mouse sensitivity', 1, 20, 1, (v) => v);
      tog('invertY', 'Invert mouse Y'); tog('autoJump', 'Auto-jump', 'Hop up one-block steps while walking.');
      rows.push({ type: 'keys' });
    } else if (this.settingsTab === 'audio') {
      rng('master', 'Master volume', 0, 100, 1, (v) => `${v}%`);
      rng('music', 'Music', 0, 100, 1, (v) => `${v}%`);
      rng('sfx', 'Sound effects', 0, 100, 1, (v) => `${v}%`);
      rng('ambient', 'Ambience and weather', 0, 100, 1, (v) => `${v}%`);
    } else {
      if (G.player) {
        rows.push({ type: 'world-sel', k: 'difficulty', label: 'Difficulty (this world)', opts: [['peaceful', 'Peaceful'], ['easy', 'Easy'], ['normal', 'Normal'], ['hard', 'Hard']] });
        rows.push({ type: 'world-tog', k: 'keepInventory', label: 'Keep inventory on death (this world)' });
      }
      tog('autoCollect', 'Auto-collect mined blocks', 'Mined blocks go straight to your inventory instead of dropping.');
      tog('showCoords', 'Show coordinates and day count');
      tog('showFps', 'Show FPS counter', 'Frames per second and frame time in the top corner.');
      sel('guiScale', 'Interface size', [['small', 'Small'], ['normal', 'Normal'], ['large', 'Large']]);
    }
    let h = '';
    rows.forEach((r, i) => {
      if (r.type === 'info') { h += `<p class="set-info">${r.html}</p>`; return; }
      if (r.type === 'keys') {
        h += '<div class="keylist">' + ACTIONS.map(([a, label]) => `<div class="keyrow"><span>${esc(label)}</span><button type="button" class="keybtn${this.capture === a ? ' cap' : ''}" data-act="${a}">${this.capture === a ? 'Press a key…' : esc(keyName(S.keys[a]))}</button></div>`).join('') + '</div><button type="button" class="btn small" id="keysReset">Reset all keys</button>';
        return;
      }
      const isWorld = r.type.startsWith('world');
      const v = isWorld ? G.rules[r.k] : S[r.k];
      const id = 'set_' + r.k;
      if (r.type === 'select' || r.type === 'world-sel') {
        const cur = r.k === 'preset' ? Settings.matchesPreset() : v;
        h += `<label class="set-row"><span>${esc(r.label)}${r.hint ? `<small>${esc(r.hint)}</small>` : ''}</span><select id="${id}" data-k="${r.k}" data-world="${isWorld ? 1 : ''}">${r.opts.map(([ov, ol]) => `<option value="${ov}"${String(ov) === String(cur) ? ' selected' : ''}>${esc(ol)}</option>`).join('')}</select></label>`;
      } else if (r.type === 'range') {
        h += `<label class="set-row"><span>${esc(r.label)} <b id="${id}_v">${esc(r.fmt(v))}</b>${r.hint ? `<small>${esc(r.hint)}</small>` : ''}</span><input id="${id}" type="range" min="${r.min}" max="${r.max}" step="${r.step}" value="${v}" data-k="${r.k}"></label>`;
        this['_fmt_' + r.k] = r.fmt;
      } else {
        h += `<label class="set-row tog"><span>${esc(r.label)}${r.hint ? `<small>${esc(r.hint)}</small>` : ''}</span><input id="${id}" type="checkbox"${v ? ' checked' : ''} data-k="${r.k}" data-world="${isWorld ? 1 : ''}"><i class="sw"></i></label>`;
      }
    });
    box.innerHTML = h;
    box.querySelectorAll('select, input').forEach((el) => {
      const k = el.dataset.k, world = el.dataset.world === '1';
      const handler = () => {
        let v = el.type === 'checkbox' ? el.checked : el.type === 'range' ? Number(el.value) : el.value;
        if (el.tagName === 'SELECT' && /^\d+$/.test(v)) v = Number(v);
        if (world) { G.rules[k] = v; return; }
        if (k === 'preset') { if (v !== 'custom') { Settings.applyPreset(v); G.applySettings(GRAPHICS_KEYS); this.renderSettings(); } return; }
        S[k] = v; Settings.save();
        if (el.type === 'range') { const o = $(el.id + '_v'); if (o) o.textContent = this['_fmt_' + k](v); }
        G.applySettings([k]);
        if (GRAPHICS_KEYS.includes(k)) { const p = $('set_preset'); if (p) p.value = Settings.matchesPreset(); }
      };
      el.addEventListener(el.type === 'range' ? 'input' : 'change', handler);
    });
    box.querySelectorAll('.keybtn').forEach((b) => b.onclick = (e) => { e.stopPropagation(); this.capture = b.dataset.act; this.renderSettings(); });
    const kr = $('keysReset'); if (kr) kr.onclick = () => { S.keys = { ...DEFAULT_KEYS }; Settings.save(); this.renderSettings(); };
  },
  // called by the game's input layer while waiting for a key to bind
  // the HUD reacts to gameplay events; gameplay never writes to the page itself
  bindHud() {
    const on = (n, fn) => Events.on(n, fn);
    const set = (el, prop, v) => { const k = '_' + prop; if (el[k] !== v) { el[k] = v; el.style[prop] = v; } };
    on('toast', ({ text, id, warn }) => this.toast(text, id, warn));
    on('hud:vitals', ({ force }) => { if (force) this._vkey = ''; this.renderVitals(); });
    on('hud:hotbar', () => this.renderHotbar());
    on('hud:furnace', () => this.updateFurnaceUI());
    on('hud:held', ({ name }) => this.itemName(name));
    on('hud:hurt', () => this.flash('hurt'));
    on('hud:saved', () => this.flash('savedot'));
    on('hud:biome', ({ name }) => { $('biomename').textContent = name; this.flash('biomename', 2.5); });
    on('hud:hidden', ({ on: hidden }) => { $('hud').style.visibility = hidden ? 'hidden' : ''; });
    on('hud:fade', ({ on: dark }) => { $('fade').style.opacity = dark ? 1 : 0; });
    on('hud:debug', ({ on: dbg }) => { $('debug').classList.toggle('hidden', !dbg); $('coords').classList.toggle('hidden', dbg || !Settings.d.showCoords); });
    on('hud:text', ({ debug, coords }) => { if (debug !== undefined) $('debug').textContent = debug; if (coords !== undefined) $('coords').textContent = coords; });
    on('hud:fps', ({ fps }) => { const el = $('fpsBox'); el.textContent = `${Math.round(fps)} FPS · ${(1000 / fps).toFixed(1)} ms`; el.className = fps < 30 ? 'bad' : fps < 50 ? 'warn' : ''; });
    on('hud:frame', (f) => {
      set($('underwater'), 'opacity', f.underwater ? '1' : '0');
      set($('lavaover'), 'opacity', String(f.lava));
      const pfx = $('portalfx');
      set(pfx, 'opacity', String(f.portal ? f.portal.amount : 0));
      if (f.portal && f.portal.amount > 0) set(pfx, 'background', f.portal.sky ? 'radial-gradient(circle, rgba(140,100,255,.2), rgba(70,30,160,.9))' : 'radial-gradient(circle, rgba(255,160,60,.2), rgba(200,60,10,.9))');
      const am = $('ammo'), ak = f.ammo ? `<b>${f.ammo.mag}</b> / ${f.ammo.reserve}<span>${esc(f.ammo.note)}</span>` : '';
      am.classList.toggle('hidden', !f.ammo);
      if (am._k !== ak) { am._k = ak; am.innerHTML = ak; }
      $('bossbar').classList.toggle('hidden', !f.boss);
      if (f.boss) { const bn = $('bossName'); if (bn.textContent !== f.boss.name) bn.textContent = f.boss.name; set($('bossFill'), 'width', f.boss.frac * 100 + '%'); }
    });
    on('player:died', ({ cause, at, kept }) => {
      $('deathNote').textContent = kept ? 'Your inventory is kept.' : 'Your items were dropped where you died.';
      $('deathCause').textContent = `${cause} (at ${at.x}, ${at.y}, ${at.z})`;
      this.show('scr-dead');
    });
  },
  captureKey(code) {
    if (!this.capture) return false;
    if (code !== 'Escape') {
      const S = Settings.d;
      // swap with any action already using this input
      const other = Settings.actionFor(code);
      if (other && other !== this.capture) S.keys[other] = S.keys[this.capture];
      S.keys[this.capture] = code;
      Settings.save();
    }
    this.capture = null; this.renderSettings();
    return true;
  },

  // ── world list ──
  async renderWorlds() {
    const list = await Store.list();
    const box = $('worldList');
    if (!list.length) { box.innerHTML = '<p class="empty">No worlds yet. Create one to start playing.</p>'; this.selWorld = null; }
    else {
      if (!list.some((m) => m.id === this.selWorld)) this.selWorld = list[0].id;
      box.innerHTML = list.map((m) => `<button type="button" class="world${m.id === this.selWorld ? ' sel' : ''}" data-id="${esc(m.id)}"><b>${esc(m.name)}</b><span>${m.mode === 'creative' ? 'Creative' : 'Survival'} · Day ${m.day || 1} · ${esc(timeAgo(m.lastPlayed))}</span><small>Seed ${esc(m.seed)}</small></button>`).join('');
      box.querySelectorAll('.world').forEach((b) => {
        b.onclick = () => { this.selWorld = b.dataset.id; box.querySelectorAll('.world').forEach((x) => x.classList.toggle('sel', x === b)); this.updateWorldButtons(); };
        b.ondblclick = () => G.playWorld(b.dataset.id);
      });
    }
    this.updateWorldButtons();
  },
  updateWorldButtons() { for (const id of ['btnPlayWorld', 'btnDeleteWorld', 'btnExportWorld']) $(id).disabled = !this.selWorld; },
  confirm(text, okLabel) {
    return new Promise((resolve) => {
      $('confirmText').textContent = text; $('btnConfirmOk').textContent = okLabel || 'OK';
      const prev = this.current;
      this.show('scr-confirm');
      $('btnConfirmOk').onclick = () => { this.show(prev); resolve(true); };
      $('btnConfirmCancel').onclick = () => { this.show(prev); resolve(false); };
    });
  },
};
function timeAgo(t) {
  const s = (Date.now() - t) / 1000;
  if (s < 90) return 'just now'; if (s < 3600) return `${Math.round(s / 60)} min ago`; if (s < 86400) return `${Math.round(s / 3600)} h ago`;
  return new Date(t).toLocaleDateString();
}

// ── block-built logo ──
const LOGO_GLYPHS = {
  V: ['X...X', 'X...X', 'X...X', 'X...X', '.X.X.', '.X.X.', '..X..'], O: ['.XXX.', 'X...X', 'X...X', 'X...X', 'X...X', 'X...X', '.XXX.'],
  X: ['X...X', 'X...X', '.X.X.', '..X..', '.X.X.', 'X...X', 'X...X'], E: ['XXXXX', 'X....', 'X....', 'XXXX.', 'X....', 'X....', 'XXXXX'],
  L: ['X....', 'X....', 'X....', 'X....', 'X....', 'X....', 'XXXXX'], C: ['.XXXX', 'X....', 'X....', 'X....', 'X....', 'X....', '.XXXX'],
  R: ['XXXX.', 'X...X', 'X...X', 'XXXX.', 'X.X..', 'X..X.', 'X...X'], A: ['.XXX.', 'X...X', 'X...X', 'XXXXX', 'X...X', 'X...X', 'X...X'],
  F: ['XXXXX', 'X....', 'X....', 'XXXX.', 'X....', 'X....', 'X....'], T: ['XXXXX', '..X..', '..X..', '..X..', '..X..', '..X..', '..X..'],
};
function drawLogo(cv, atlas) {
  const word = 'VOXELCRAFT', px = 12, ctx = cv.getContext('2d');
  ctx.imageSmoothingEnabled = false;
  ctx.clearRect(0, 0, cv.width, cv.height);
  const lit = (g, x, y) => y >= 0 && y < 7 && x >= 0 && x < 5 && g[y][x] === 'X';
  for (const pass of [0, 1]) {
    [...word].forEach((ch, li) => {
      const g = LOGO_GLYPHS[ch];
      for (let y = 0; y < 7; y++) for (let x = 0; x < 5; x++) {
        if (!lit(g, x, y)) continue;
        const X = (li * 6 + x) * px + 6, Y = y * px + 8;
        if (pass === 0) { ctx.fillStyle = 'rgba(20,16,10,.85)'; ctx.fillRect(X + 4, Y + 6, px, px); continue; }
        const exposed = !lit(g, x, y - 1);
        const tile = exposed ? TILE.grass_side : y >= 4 ? (hash3(li, x, y, 5) < 0.18 ? TILE.iron_ore : TILE.stone) : TILE.dirt;
        const [sx, sy] = tileSrc(tile);
        ctx.drawImage(atlas, sx, sy, TILE_PX, TILE_PX, X, Y, px, px);
        ctx.fillStyle = 'rgba(0,0,0,.18)'; ctx.fillRect(X, Y + px - 2, px, 2); ctx.fillRect(X + px - 2, Y, 2, px);
      }
    });
  }
}
Object.assign(globalThis, { $, esc, UI, drawLogo, API_NAMES, apiKey, apiLabel, requestedApi });
});
