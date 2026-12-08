/* === OxAlert 2 — Shared SweetAlert-Class Alert Library (Strict CSP, Zero Deps) === */
(() => {
  'use strict';

  const DURATIONS = { success: 3200, info: 4200, warning: 5200, error: 7000, question: 4500, neutral: 3600, loading: 0 };
  const activeToasts = new Map();
  const dedupMap = new Map();
  const modalQueue = [];
  let modalOpen = false;

  function ensureHost() {
    let host = document.getElementById('ox-toast-host');
    if (!host) {
      host = document.createElement('div');
      host.id = 'ox-toast-host';
      host.className = 'ox-toast-host';
      document.body.appendChild(host);
    }
    return host;
  }

  function announce(msg, assertive = false) {
    const id = assertive ? 'ox-live-assertive' : 'ox-live';
    let el = document.getElementById(id);
    if (!el) {
      el = document.createElement('div');
      el.id = id;
      el.className = 'sr-only';
      el.setAttribute('role', assertive ? 'alert' : 'status');
      el.setAttribute('aria-live', assertive ? 'assertive' : 'polite');
      el.setAttribute('aria-atomic', 'true');
      document.body.appendChild(el);
    }
    el.textContent = '';
    requestAnimationFrame(() => { el.textContent = String(msg || ''); });
  }

  function iconSvg(type, size = 20) {
    const paths = {
      success: '<path class="ox-glyph-path" d="M5 13l4 4L19 7"/>',
      error: '<path class="ox-glyph-path" d="M6 6l12 12M18 6L6 18"/>',
      warning: '<path class="ox-glyph-path" d="M12 8v5m0 4h.01"/>',
      info: '<path class="ox-glyph-path" d="M12 11v6m0-10h.01"/>',
      question: '<path class="ox-glyph-path" d="M9.5 9a2.5 2.5 0 0 1 5 0c0 2-2.5 2-2.5 4m0 4h.01"/>',
      loading: '<circle class="ox-spin" cx="12" cy="12" r="8" stroke-dasharray="32 18"/>',
      neutral: '<circle cx="12" cy="12" r="3"/>',
    };
    return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths[type] || paths.info}</svg>`;
  }

  function closeToast(id) {
    const rec = activeToasts.get(id);
    if (!rec) return;
    clearTimeout(rec.timer);
    rec.el.setAttribute('data-exit', 'true');
    setTimeout(() => {
      rec.el.remove();
      activeToasts.delete(id);
    }, 170);
  }

  function toast(opts = {}) {
    const type = opts.type || 'info';
    const title = String(opts.title || '').slice(0, 80);
    const text = String(opts.text || '').slice(0, 180);
    const key = `${type}|${title}|${text}`;
    const now = Date.now();
    const prev = dedupMap.get(key);
    if (prev && now - prev.ts < 2200 && activeToasts.has(prev.id)) {
      prev.count += 1;
      prev.ts = now;
      const badge = activeToasts.get(prev.id).el.querySelector('.ox-toast-dup');
      if (badge) { badge.textContent = `×${prev.count}`; badge.hidden = false; }
      return prev.id;
    }

    const host = ensureHost();
    while (activeToasts.size >= 3) {
      const oldest = activeToasts.keys().next().value;
      closeToast(oldest);
    }

    const id = opts.id || `t_${now}_${Math.random().toString(36).slice(2, 6)}`;
    dedupMap.set(key, { id, ts: now, count: 1 });

    const el = document.createElement('div');
    el.className = 'ox-toast-item';
    el.setAttribute('data-type', type);
    el.setAttribute('role', type === 'error' || type === 'warning' ? 'alert' : 'status');

    const ic = document.createElement('div');
    ic.className = 'ox-toast-ic';
    ic.innerHTML = iconSvg(type, 20);

    const body = document.createElement('div');
    body.className = 'ox-toast-body';
    const tEl = document.createElement('div');
    tEl.className = 'ox-toast-title';
    const tSpan = document.createElement('span');
    tSpan.textContent = title || text;
    const dup = document.createElement('span');
    dup.className = 'ox-toast-dup';
    dup.hidden = true;
    tEl.append(tSpan, dup);
    body.appendChild(tEl);
    if (title && text) {
      const pEl = document.createElement('div');
      pEl.className = 'ox-toast-text';
      pEl.textContent = text;
      body.appendChild(pEl);
    }

    const acts = document.createElement('div');
    acts.className = 'ox-toast-actions';
    if (opts.action && opts.action.label && typeof opts.action.onClick === 'function') {
      const ab = document.createElement('button');
      ab.type = 'button';
      ab.className = 'ox-toast-act';
      ab.textContent = opts.action.label;
      ab.addEventListener('click', () => { opts.action.onClick(); closeToast(id); });
      acts.appendChild(ab);
    }
    const cb = document.createElement('button');
    cb.type = 'button';
    cb.className = 'ox-toast-close';
    cb.setAttribute('aria-label', 'Dismiss notification');
    cb.textContent = '×';
    cb.addEventListener('click', () => closeToast(id));
    acts.appendChild(cb);

    el.append(ic, body, acts);

    const dur = opts.duration !== undefined ? opts.duration : (DURATIONS[type] ?? 4000);
    let remaining = dur;
    let startedAt = Date.now();
    let timer = null;

    if (dur > 0) {
      const bar = document.createElement('div');
      bar.className = 'ox-toast-bar';
      el.appendChild(bar);
      const startTimer = () => {
        startedAt = Date.now();
        timer = setTimeout(() => closeToast(id), remaining);
      };
      const pauseTimer = () => {
        clearTimeout(timer);
        remaining = Math.max(400, remaining - (Date.now() - startedAt));
      };
      el.addEventListener('mouseenter', pauseTimer);
      el.addEventListener('focusin', pauseTimer);
      el.addEventListener('mouseleave', startTimer);
      el.addEventListener('focusout', startTimer);
      startTimer();
    }

    // Horizontal swipe-to-dismiss
    let startX = null;
    el.addEventListener('pointerdown', (e) => { startX = e.clientX; });
    el.addEventListener('pointerup', (e) => {
      if (startX !== null && Math.abs(e.clientX - startX) > 72) closeToast(id);
      startX = null;
    });

    host.prepend(el);
    activeToasts.set(id, { el, timer });
    announce(title ? `${title}. ${text}` : text, type === 'error' || type === 'warning');
    return id;
  }

  function runNextModal() {
    if (modalOpen || !modalQueue.length) return;
    modalOpen = true;
    const { opts, resolve } = modalQueue.shift();
    const opener = document.activeElement;
    const type = opts.type || 'info';
    const d = document.createElement('dialog');
    d.className = 'ox-modal';
    d.setAttribute('data-type', type);
    if (opts.size) d.setAttribute('data-size', opts.size);

    const inner = document.createElement('div');
    inner.className = 'ox-modal-inner';

    const ring = document.createElement('div');
    ring.className = 'ox-modal-ring';
    ring.innerHTML = iconSvg(type, 30);

    const h = document.createElement('h2');
    h.className = 'ox-modal-title';
    h.textContent = String(opts.title || 'Notice');

    const p = document.createElement('p');
    p.className = 'ox-modal-text';
    p.textContent = String(opts.text || '');

    inner.append(ring, h);
    if (opts.text) inner.appendChild(p);

    let inputEl = null;
    let errEl = null;
    if (opts.input) {
      const wrap = document.createElement('div');
      wrap.className = 'ox-modal-input-wrap';
      if (opts.inputLabel) {
        const lbl = document.createElement('label');
        lbl.className = 'field-label';
        lbl.textContent = opts.inputLabel;
        wrap.appendChild(lbl);
      }
      inputEl = document.createElement(opts.input === 'textarea' ? 'textarea' : 'input');
      if (opts.input !== 'textarea') inputEl.type = opts.input;
      inputEl.className = 'field-input';
      if (opts.inputValue) inputEl.value = opts.inputValue;
      if (opts.inputPlaceholder) inputEl.placeholder = opts.inputPlaceholder;
      errEl = document.createElement('p');
      errEl.className = 'ox-modal-err';
      errEl.setAttribute('role', 'alert');
      errEl.hidden = true;
      wrap.append(inputEl, errEl);
      inner.appendChild(wrap);
    }

    const foot = document.createElement('div');
    foot.className = 'ox-modal-foot';

    const finish = (result) => {
      try { d.close(); } catch {}
      d.remove();
      modalOpen = false;
      if (opener && typeof opener.focus === 'function') { try { opener.focus(); } catch {} }
      resolve(result);
      runNextModal();
    };

    let cancelBtn = null;
    if (opts.showCancel) {
      cancelBtn = document.createElement('button');
      cancelBtn.type = 'button';
      cancelBtn.className = 'btn btn-secondary';
      cancelBtn.textContent = opts.cancelText || 'Cancel';
      cancelBtn.addEventListener('click', () => finish({ isConfirmed: false, isDenied: false, isDismissed: true, reason: 'cancel' }));
      foot.appendChild(cancelBtn);
    }

    const okBtn = document.createElement('button');
    okBtn.type = 'button';
    okBtn.className = type === 'error' || opts.danger ? 'btn btn-danger' : 'btn btn-primary';
    okBtn.textContent = opts.confirmText || 'OK';
    okBtn.addEventListener('click', async () => {
      const val = inputEl ? inputEl.value : true;
      if (typeof opts.inputValidator === 'function') {
        const msg = await opts.inputValidator(val);
        if (msg && errEl) { errEl.textContent = msg; errEl.hidden = false; inputEl?.focus(); return; }
      }
      if (typeof opts.preConfirm === 'function') {
        okBtn.disabled = true;
        try {
          const out = await opts.preConfirm(val);
          finish({ isConfirmed: true, isDenied: false, isDismissed: false, value: out });
        } catch (err) {
          okBtn.disabled = false;
          if (errEl) { errEl.textContent = err?.message || 'Action failed'; errEl.hidden = false; }
        }
        return;
      }
      finish({ isConfirmed: true, isDenied: false, isDismissed: false, value: val });
    });
    foot.appendChild(okBtn);
    inner.appendChild(foot);
    d.appendChild(inner);

    const allowEscape = opts.allowEscape !== false && type !== 'loading';
    d.addEventListener('cancel', (e) => {
      e.preventDefault();
      if (allowEscape) finish({ isConfirmed: false, isDenied: false, isDismissed: true, reason: 'escape' });
    });
    if (opts.allowOutsideClick !== false && type !== 'loading') {
      d.addEventListener('click', (e) => {
        if (e.target === d) finish({ isConfirmed: false, isDenied: false, isDismissed: true, reason: 'backdrop' });
      });
    }

    document.body.appendChild(d);
    d.showModal();
    if (inputEl) inputEl.focus();
    else if ((type === 'error' || opts.danger) && cancelBtn) cancelBtn.focus();
    else okBtn.focus();
  }

  function fire(opts = {}) {
    return new Promise((resolve) => {
      modalQueue.push({ opts, resolve });
      runNextModal();
    });
  }

  function fromError(err, retryFn) {
    const status = Number(err?.status || 0);
    if (!navigator.onLine) {
      return toast({ type: 'warning', title: 'You appear offline', text: 'Reconnect to refresh live data.' });
    }
    if (status === 401) {
      return fire({ type: 'warning', title: 'Session expired', text: 'Please sign in again to continue.', confirmText: 'Sign in' });
    }
    if (status === 429) {
      const wait = Number(err?.retryAfter || 60);
      return toast({ type: 'warning', title: 'Too many requests', text: `Please wait ${wait} seconds before trying again.` });
    }
    return toast({
      type: 'error',
      title: 'Request failed',
      text: String(err?.message || 'Could not reach the server. Please try again.'),
      action: typeof retryFn === 'function' ? { label: 'Retry', onClick: retryFn } : undefined,
    });
  }

  window.OxAlert = {
    toast,
    fire,
    confirm: async (opts = {}) => {
      const r = await fire({ type: opts.type || 'question', showCancel: true, confirmText: opts.confirmText || 'Confirm', cancelText: opts.cancelText || 'Cancel', ...opts });
      return r.isConfirmed;
    },
    prompt: (opts = {}) => fire({ type: 'question', showCancel: true, input: opts.input || 'text', ...opts }),
    loading: (title = 'Loading...') => {
      const id = toast({ type: 'loading', title, duration: 0 });
      return {
        update: (t) => { const rec = activeToasts.get(id); const sp = rec?.el.querySelector('.ox-toast-title span'); if (sp) sp.textContent = t; },
        close: () => closeToast(id),
      };
    },
    close: closeToast,
    closeAll: () => { [...activeToasts.keys()].forEach(closeToast); },
    fromError,
    announce,
  };
})();

(() => {
  'use strict';

  const THEME_KEY = 'oryvex-site-theme';
  const BOOT_CACHE_KEY = 'oryvex-boot-v4';
  const BOOT_TTL_MS = 30_000;

  function detectOS() {
    const ua = (navigator.userAgent || '').toLowerCase();
    if (/android/.test(ua)) return 'android';
    if (/win(dows|32|64|nt)/.test(ua)) return 'windows';
    return 'other';
  }

  function safeHref(raw) {
    const s = String(raw || '').trim();
    if (!s) return null;
    if (s.startsWith('/download/')) return s;
    try {
      const u = new URL(s, location.origin);
      if (u.protocol === 'https:') return u.toString();
    } catch {}
    return null;
  }

  function isChecksumOrSource(name) {
    return /\.(sha256|sha512|sig|asc|txt|tar\.gz|zip\.sig)$/i.test(name) || /^source\b/i.test(name);
  }

  function pickDownloadAssets(assets) {
    const list = Array.isArray(assets) ? assets : [];
    const valid = list.filter((a) => a && a.name && safeHref(a.downloadUrl || a.download_url));
    const downloads = valid.filter((a) => !isChecksumOrSource(a.name) && /\.(exe|msi|apk)$/i.test(a.name));
    const checksums = valid.filter((a) => /\.(sha256|sha512|sig|asc)$/i.test(a.name));
    const win = downloads.find((a) => /\.(exe|msi)$/i.test(a.name)) || null;
    const android = downloads.find((a) => /arm64.*\.apk$/i.test(a.name)) || downloads.find((a) => /\.apk$/i.test(a.name)) || null;
    return { win, android, downloads, checksums };
  }

  function fmtBytes(n) {
    const v = Number(n || 0);
    if (!v) return '';
    if (v >= 1024 * 1024) return `${(v / (1024 * 1024)).toFixed(1)} MB`;
    if (v >= 1024) return `${Math.round(v / 1024)} KB`;
    return `${v} B`;
  }

  function announce(msg) {
    const live = document.getElementById('ox-live');
    if (live) live.textContent = msg;
    const toast = document.getElementById('ox-toast');
    if (toast) {
      toast.textContent = msg;
      toast.setAttribute('data-show', 'true');
      clearTimeout(toast._t);
      toast._t = setTimeout(() => toast.removeAttribute('data-show'), 2600);
    }
  }

  // 1. Theme toggle
  function initTheme() {
    const btn = document.getElementById('ox-theme-btn');
    if (!btn) return;
    btn.addEventListener('click', () => {
      const isLight = document.documentElement.classList.toggle('light');
      document.documentElement.setAttribute('data-theme', isLight ? 'light' : 'dark');
      try { localStorage.setItem(THEME_KEY, isLight ? 'light' : 'dark'); } catch {}
      if (window.OxAlert) window.OxAlert.announce(isLight ? 'Light theme enabled' : 'Dark theme enabled');
    });
  }

  // 2. Accessible Mobile Drawer (focus trap, Escape, outside click, return focus)
  function initDrawer() {
    const btn = document.getElementById('ox-menu-btn');
    const drawer = document.getElementById('ox-drawer');
    const backdrop = document.getElementById('ox-drawer-backdrop');
    const closeBtn = document.getElementById('ox-drawer-close');
    if (!btn || !drawer || !backdrop) return;

    let lastFocus = null;
    const setOpen = (open) => {
      drawer.setAttribute('data-open', String(open));
      backdrop.setAttribute('data-open', String(open));
      btn.setAttribute('aria-expanded', String(open));
      if (open) {
        lastFocus = document.activeElement;
        (closeBtn || drawer.querySelector('a,button'))?.focus();
      } else if (lastFocus && typeof lastFocus.focus === 'function') {
        lastFocus.focus();
      }
    };

    btn.addEventListener('click', () => setOpen(drawer.getAttribute('data-open') !== 'true'));
    closeBtn?.addEventListener('click', () => setOpen(false));
    backdrop.addEventListener('click', () => setOpen(false));
    drawer.addEventListener('click', (e) => {
      if (e.target.closest('a')) setOpen(false);
    });
    document.addEventListener('keydown', (e) => {
      if (drawer.getAttribute('data-open') !== 'true') return;
      if (e.key === 'Escape') { setOpen(false); return; }
      if (e.key === 'Tab') {
        const focusables = [...drawer.querySelectorAll('a,button,[tabindex]:not([tabindex="-1"])')];
        if (!focusables.length) return;
        const first = focusables[0];
        const last = focusables[focusables.length - 1];
        if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
        else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
      }
    });
    window.addEventListener('resize', () => {
      if (window.innerWidth >= 960 && drawer.getAttribute('data-open') === 'true') setOpen(false);
    });
  }

  // 3. Desktop Dropdown Keyboard Support
  function initDropdowns() {
    document.querySelectorAll('.nav-drop').forEach((drop) => {
      const trigger = drop.querySelector('.nav-trigger');
      if (!trigger) return;
      trigger.addEventListener('click', () => {
        const open = drop.getAttribute('data-open') === 'true';
        document.querySelectorAll('.nav-drop').forEach((d) => {
          d.setAttribute('data-open', 'false');
          d.querySelector('.nav-trigger')?.setAttribute('aria-expanded', 'false');
        });
        drop.setAttribute('data-open', String(!open));
        trigger.setAttribute('aria-expanded', String(!open));
      });
    });
    document.addEventListener('click', (e) => {
      if (!e.target.closest('.nav-drop')) {
        document.querySelectorAll('.nav-drop').forEach((d) => {
          d.setAttribute('data-open', 'false');
          d.querySelector('.nav-trigger')?.setAttribute('aria-expanded', 'false');
        });
      }
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        document.querySelectorAll('.nav-drop').forEach((d) => {
          d.setAttribute('data-open', 'false');
          d.querySelector('.nav-trigger')?.setAttribute('aria-expanded', 'false');
        });
      }
    });
  }

  // 4. Same-origin hover/focus prefetch
  function initPrefetch() {
    const seen = new Set();
    const prefetch = (a) => {
      if (!a || !a.href) return;
      try {
        const u = new URL(a.href);
        if (u.origin !== location.origin || u.pathname === location.pathname || seen.has(u.pathname)) return;
        if (u.pathname.startsWith('/download/') || u.pathname.startsWith('/api/')) return;
        seen.add(u.pathname);
        const link = document.createElement('link');
        link.rel = 'prefetch';
        link.href = u.pathname;
        document.head.appendChild(link);
      } catch {}
    };
    document.addEventListener('pointerover', (e) => prefetch(e.target.closest('a[href]')), { passive: true });
    document.addEventListener('focusin', (e) => prefetch(e.target.closest('a[href]')));
  }

  // 5. Copy-to-clipboard buttons
  function initCopy() {
    document.addEventListener('click', async (e) => {
      const btn = e.target.closest('[data-copy]');
      if (!btn) return;
      const text = btn.getAttribute('data-copy') || '';
      if (!text) return;
      try {
        await navigator.clipboard.writeText(text);
        const prev = btn.textContent;
        btn.textContent = 'Copied';
        if (window.OxAlert) window.OxAlert.announce('Copied to clipboard');
        setTimeout(() => { btn.textContent = prev; }, 1600);
      } catch {
        announce('Copy failed — please copy manually');
      }
    });
  }

  // 6. Client-side search filters (/locations/, /bypass/, /faq/, /protocols/) — dynamic DOM safe
  function initFilters() {
    document.querySelectorAll('[data-filter-input]').forEach((input) => {
      const targetSel = input.getAttribute('data-filter-input');
      const emptyId = input.getAttribute('data-filter-empty');
      const run = () => {
        const items = [...document.querySelectorAll(targetSel)];
        const emptyEl = emptyId ? document.getElementById(emptyId) : null;
        if (!items.length) return;
        const q = (input.value || '').trim().toLowerCase();
        let shown = 0;
        items.forEach((el) => {
          const hay = (el.getAttribute('data-search') || el.textContent || '').toLowerCase();
          const match = !q || hay.includes(q);
          el.hidden = !match;
          if (match) shown++;
        });
        if (emptyEl) emptyEl.hidden = shown > 0;
      };
      input.addEventListener('input', run);
    });
  }

  // 7. Live /api/boot hydration (version pill, notice/maintenance bars, OS-aware downloads)
  function renderSystemBars(boot) {
    const slot = document.getElementById('ox-bar-slot');
    if (!slot || !boot) return;
    const bars = [];
    if (boot.maintenance?.active) {
      bars.push({
        id: 'maint-' + (boot.maintenance.title || 'on'),
        tone: 'warn',
        text: `${boot.maintenance.title || 'Maintenance'}: ${boot.maintenance.message || 'Scheduled maintenance is currently active.'}`,
      });
    }
    (Array.isArray(boot.notices) ? boot.notices : []).forEach((n) => {
      if (!n || !n.body) return;
      bars.push({
        id: 'notice-' + String(n.id || n.title || n.body).slice(0, 32),
        tone: ['info', 'success', 'warn', 'error'].includes(n.type) ? n.type : 'info',
        text: n.title ? `${n.title}: ${n.body}` : n.body,
      });
    });

    slot.innerHTML = '';
    bars.forEach((b) => {
      try { if (sessionStorage.getItem('ox-dismiss-' + b.id) === '1') return; } catch {}
      const bar = document.createElement('div');
      bar.className = 'sys-bar';
      bar.setAttribute('data-tone', b.tone);
      bar.setAttribute('role', 'status');
      const inner = document.createElement('div');
      inner.className = 'wrap sys-bar-inner';
      const span = document.createElement('span');
      span.textContent = b.text;
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'sys-bar-close';
      btn.setAttribute('aria-label', 'Dismiss notice');
      btn.textContent = '×';
      btn.addEventListener('click', () => {
        bar.remove();
        try { sessionStorage.setItem('ox-dismiss-' + b.id, '1'); } catch {}
      });
      inner.append(span, btn);
      bar.appendChild(inner);
      slot.appendChild(bar);
    });
  }



  function renderChangelogEntries(timeline, list) {
    if (!timeline) return;
    timeline.innerHTML = '';
    if (!Array.isArray(list) || !list.length) {
      const card = document.createElement('div');
      card.className = 'card';
      const p = document.createElement('p');
      p.className = 't-small';
      p.textContent = 'No changelog entries are published yet.';
      card.appendChild(p);
      timeline.appendChild(card);
      return;
    }
    const tagMap = { '+': ['cl-tag cl-tag-add', 'ADD'], '*': ['cl-tag cl-tag-imp', 'IMP'], '-': ['cl-tag cl-tag-fix', 'FIX'] };
    list.forEach((entry, idx) => {
      const rawV = String(entry.version || '').trim().replace(/^v+/i, '');
      const ver = rawV ? `v${rawV}` : 'v1.0.0';
      const anchor = ver.replace(/[^a-z0-9.-]/gi, '');
      const art = document.createElement('article');
      art.className = 'card cl-card';
      art.id = anchor;
      const top = document.createElement('div');
      top.className = 'card-top';
      const h2 = document.createElement('h2');
      h2.className = 't-h2';
      const a = document.createElement('a');
      a.href = `#${anchor}`;
      a.textContent = ver;
      h2.append(a, document.createTextNode(` — ${entry.title || 'Release'}`));
      const meta = document.createElement('div');
      if (idx === 0) {
        const lat = document.createElement('span');
        lat.className = 'pill pill-ok';
        lat.textContent = 'Latest';
        meta.appendChild(lat);
        meta.appendChild(document.createTextNode(' '));
      }
      const dateStr = String(entry.date || entry.release_date || '').trim();
      if (dateStr) {
        const dt = document.createElement('span');
        dt.className = 'pill mono';
        dt.textContent = dateStr;
        meta.appendChild(dt);
      }
      top.append(h2, meta);
      const ul = document.createElement('ul');
      ul.className = 'cl-items';
      (entry.items || []).forEach((it) => {
        const li = document.createElement('li');
        const [cls, lbl] = tagMap[it.prefix] || tagMap['*'];
        const b = document.createElement('span');
        b.className = cls;
        b.textContent = lbl;
        const tx = document.createElement('span');
        tx.textContent = String(it.text || '');
        li.append(b, tx);
        ul.appendChild(li);
      });
      art.append(top, ul);
      timeline.appendChild(art);
    });
  }

  function applyLiveChangelogs(boot) {
    const timeline = document.getElementById('ox-changelog-list') || document.querySelector('.timeline');
    if (!timeline) return;
    if (Array.isArray(boot?.changelogs)) {
      renderChangelogEntries(timeline, boot.changelogs);
    }
  }

  async function initLiveChangelogPage() {
    const timeline = document.getElementById('ox-changelog-list');
    if (!timeline) return;
    try {
      const res = await fetch('/api/changelogs', { headers: { Accept: 'application/json' }, cache: 'no-store' });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const data = await res.json();
      renderChangelogEntries(timeline, Array.isArray(data?.entries) ? data.entries : []);
    } catch (err) {
      console.debug('[site:changelogs]', err);
      if (timeline.textContent.includes('Loading live changelog')) {
        timeline.innerHTML = '<div class="card"><p class="t-small">Unable to load changelog from API right now. Please refresh to retry.</p></div>';
      }
    }
  }

  function makeServiceIconEl(name, knownSet) {
    const fn = `${String(name || '').replace(/\s+/g, '')}.svg`;
    if (knownSet && knownSet.has(fn)) {
      const img = document.createElement('img');
      img.className = 'svc-icon';
      img.src = `/assets/services/${fn}`;
      img.alt = '';
      img.width = 28;
      img.height = 28;
      img.loading = 'lazy';
      return img;
    }
    const av = document.createElement('span');
    av.className = 'svc-avatar';
    av.setAttribute('aria-hidden', 'true');
    av.textContent = String(name || '?').trim().slice(0, 2).toUpperCase();
    return av;
  }

  function applyLiveFaqs(boot) {
    const faqs = Array.isArray(boot?.faqs) ? boot.faqs : [];
    const fullList = document.getElementById('ox-faq-list');
    if (fullList) {
      fullList.innerHTML = '';
      if (!faqs.length) {
        fullList.innerHTML = '<div class="card"><p class="t-small">No FAQ entries published yet.</p></div>';
      } else {
        faqs.forEach((f) => {
          const det = document.createElement('details');
          det.className = 'faq-item';
          det.id = `faq-${f.id}`;
          det.setAttribute('data-faq-card', '');
          det.setAttribute('data-search', `${f.question || ''} ${f.answer || ''}`);
          const sum = document.createElement('summary');
          sum.textContent = String(f.question || '');
          const body = document.createElement('div');
          body.className = 'faq-body';
          const ans = document.createElement('p');
          ans.textContent = String(f.answer || '');
          const perm = document.createElement('p');
          perm.className = 't-cap';
          const a = document.createElement('a');
          a.href = `#faq-${f.id}`;
          a.textContent = 'Permalink';
          perm.appendChild(a);
          body.append(ans, perm);
          det.append(sum, body);
          fullList.appendChild(det);
        });
      }
    }
    const homeList = document.getElementById('ox-home-faq-list');
    if (homeList) {
      homeList.innerHTML = '';
      const preview = faqs.slice(0, 5);
      if (!preview.length) {
        homeList.innerHTML = '<p class="t-small">No FAQ entries published yet.</p>';
      } else {
        preview.forEach((f) => {
          const det = document.createElement('details');
          det.className = 'faq-item';
          const sum = document.createElement('summary');
          sum.textContent = String(f.question || '');
          const body = document.createElement('div');
          body.className = 'faq-body';
          body.textContent = String(f.answer || '');
          det.append(sum, body);
          homeList.appendChild(det);
        });
      }
    }
  }

  function applyLiveMarquee(boot) {
    const track = document.getElementById('ox-home-marquee-track');
    if (!track) return;
    const list = (Array.isArray(boot?.bypassServices) ? boot.bypassServices : []).slice(0, 18);
    const knownSet = new Set(Array.isArray(boot?.serviceIcons) ? boot.serviceIcons : []);
    if (!list.length) {
      track.innerHTML = '';
      return;
    }
    const buildChips = () => {
      const frag = document.createDocumentFragment();
      list.forEach((svc) => {
        const chip = document.createElement('span');
        chip.className = 'svc-chip';
        const fn = `${String(svc.name || '').replace(/\s+/g, '')}.svg`;
        if (knownSet.has(fn)) {
          const img = document.createElement('img');
          img.src = `/assets/services/${fn}`;
          img.alt = '';
          img.width = 18;
          img.height = 18;
          img.loading = 'lazy';
          chip.appendChild(img);
        }
        chip.appendChild(document.createTextNode(String(svc.name || '')));
        frag.appendChild(chip);
      });
      return frag;
    };
    track.innerHTML = '';
    track.appendChild(buildChips());
    const dup = document.createElement('div');
    dup.className = 'marquee-dup';
    dup.setAttribute('aria-hidden', 'true');
    dup.appendChild(buildChips());
    track.appendChild(dup);
  }

  async function initLiveBypassPage() {
    const grid = document.getElementById('ox-bypass-grid');
    if (!grid) return;
    const route = grid.getAttribute('data-bypass-route') || 'Auto';
    try {
      const res = await fetch(`/api/bypasslist?route=${encodeURIComponent(route)}`, { headers: { Accept: 'application/json' } });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const data = await res.json();
      const services = Array.isArray(data?.services) ? data.services : [];
      let knownSet = null;
      try {
        const cached = JSON.parse(sessionStorage.getItem(BOOT_CACHE_KEY) || 'null');
        if (Array.isArray(cached?.data?.serviceIcons)) knownSet = new Set(cached.data.serviceIcons);
      } catch {}
      grid.innerHTML = '';
      if (!services.length) {
        grid.innerHTML = '<div class="card"><p class="t-small">No services listed for this route.</p></div>';
        return;
      }
      services.forEach((svc) => {
        const art = document.createElement('article');
        art.className = 'card';
        art.setAttribute('data-bypass-card', '');
        art.setAttribute('data-search', `${svc.name || ''} ${svc.description || ''}`);
        const head = document.createElement('div');
        head.className = 'proto-head';
        head.appendChild(makeServiceIconEl(svc.name, knownSet));
        const meta = document.createElement('div');
        const h2 = document.createElement('h2');
        h2.className = 't-h3';
        h2.textContent = String(svc.name || '');
        const cap = document.createElement('span');
        cap.className = 't-cap';
        cap.textContent = `${route} Route`;
        meta.append(h2, cap);
        head.appendChild(meta);
        const p = document.createElement('p');
        p.className = 't-small';
        p.textContent = String(svc.description || 'Verified compatible service');
        art.append(head, p);
        grid.appendChild(art);
      });
    } catch (err) {
      console.debug('[site:bypass]', err);
      grid.innerHTML = '<div class="card"><p class="t-small">Unable to load bypass list from API right now.</p></div>';
    }
  }

  async function initLiveExits() {
    const locGrid = document.getElementById('ox-loc-grid');
    const countrySec = document.querySelector('[data-live-country]');
    const statCountries = document.getElementById('ox-stat-countries');
    const homeInline = document.getElementById('ox-home-exits-inline');
    if (!locGrid && !countrySec && !statCountries && !homeInline) return;

    if (countrySec) {
      const cc = countrySec.getAttribute('data-live-country') || '';
      try {
        const res = await fetch(`/api/towix/exits?cc=${encodeURIComponent(cc)}`, { headers: { Accept: 'application/json' } });
        if (!res.ok) throw new Error(`HTTP ${res.status}`);
        const data = await res.json();
        const c = data?.country;
        if (!c) throw new Error('Missing country payload');
        const relays = Number(c.relays ?? c.nodes ?? 0);
        const cities = Array.isArray(c.cities) ? c.cities : [];
        const updated = String(data.updated_iso || data.updated_at || '').slice(0, 10) || 'Live';
        const pill = document.getElementById('ox-country-pill');
        if (pill) pill.textContent = `${String(c.cc || cc).toUpperCase()} · ${relays.toLocaleString()} Relays`;
        const cCount = document.getElementById('ox-country-city-count');
        if (cCount) cCount.textContent = String(cities.length);
        const updEl = document.getElementById('ox-country-updated');
        if (updEl) updEl.textContent = updated;

        const cityCounts = new Map();
        (Array.isArray(c.top) ? c.top : []).forEach((n) => {
          const cn = String(n?.city || '').trim();
          if (cn) cityCounts.set(cn, (cityCounts.get(cn) || 0) + 1);
        });
        const tbody = document.getElementById('ox-country-cities-body');
        if (tbody) {
          tbody.innerHTML = '';
          if (!cities.length) {
            tbody.innerHTML = '<tr><td colspan="2" class="t-small">Country-level relays available; no city metadata reported.</td></tr>';
          } else {
            cities.forEach((cityItem) => {
              const cityName = typeof cityItem === 'string' ? cityItem : String(cityItem?.name || '');
              const cnt = typeof cityItem === 'object' && cityItem?.nodes != null ? cityItem.nodes : (cityCounts.get(cityName) || null);
              const tr = document.createElement('tr');
              const td1 = document.createElement('td');
              td1.setAttribute('data-label', 'City');
              td1.textContent = cityName;
              const td2 = document.createElement('td');
              td2.setAttribute('data-label', 'Status / Exits');
              td2.className = 'mono';
              td2.textContent = cnt ? `${cnt} verified` : 'Active';
              tr.append(td1, td2);
              tbody.appendChild(tr);
            });
          }
        }
      } catch (err) {
        console.debug('[site:country-exits]', err);
        const tbody = document.getElementById('ox-country-cities-body');
        if (tbody) tbody.innerHTML = '<tr><td colspan="2" class="t-small">Unable to load live city list from API right now.</td></tr>';
      }
      return;
    }

    try {
      const res = await fetch('/api/towix/exits', { headers: { Accept: 'application/json' } });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const data = await res.json();
      const countries = Array.isArray(data?.countries) ? data.countries : [];
      const totalCountries = Number(data?.total_countries || countries.length || 0);
      const totalCities = Number(data?.total_cities || 0);
      const totalRelays = Number(data?.total_relays || 0);
      const updated = String(data?.updated_iso || data?.updated_at || '').slice(0, 10) || 'Live';

      if (statCountries) statCountries.textContent = totalCountries.toLocaleString();
      const statCities = document.getElementById('ox-stat-cities');
      if (statCities) statCities.textContent = totalCities.toLocaleString();
      const statRelays = document.getElementById('ox-stat-relays');
      if (statRelays) statRelays.textContent = totalRelays.toLocaleString();
      if (homeInline) homeInline.textContent = `${totalCountries} Towix exit countries · ${totalCities} cities`;
      document.querySelectorAll('[data-live-countries-count]').forEach((el) => { el.textContent = String(totalCountries); });

      if (locGrid) {
        const sumEl = document.getElementById('ox-loc-summary');
        if (sumEl) sumEl.textContent = `${totalCountries} Countries · ${totalCities} Cities · ${totalRelays.toLocaleString()} Relays`;
        const updEl = document.getElementById('ox-loc-updated');
        if (updEl) updEl.textContent = updated;
        locGrid.innerHTML = '';
        countries.forEach((c) => {
          const cc = String(c.cc || '').toUpperCase();
          const slug = cc.toLowerCase();
          const relays = Number(c.relays ?? c.nodes ?? 0);
          const cityNames = (Array.isArray(c.cities) ? c.cities : []).map((x) => (typeof x === 'string' ? x : String(x?.name || ''))).filter(Boolean);
          const a = document.createElement('a');
          a.className = 'card card-link';
          a.href = `/locations/${slug}/`;
          a.setAttribute('data-loc-card', '');
          a.setAttribute('data-search', `${c.name || ''} ${cc} ${cityNames.join(' ')}`);
          const top = document.createElement('div');
          top.className = 'card-top';
          const h2 = document.createElement('h2');
          h2.className = 't-h3';
          h2.textContent = String(c.name || cc);
          const pill = document.createElement('span');
          pill.className = 'pill pill-brand mono';
          pill.textContent = cc;
          top.append(h2, pill);
          const meta = document.createElement('p');
          meta.className = 't-small';
          meta.textContent = `${relays.toLocaleString()} relays · ${cityNames.length} cities`;
          const cap = document.createElement('p');
          cap.className = 't-cap';
          cap.textContent = cityNames.slice(0, 4).join(', ') || 'Country exit';
          a.append(top, meta, cap);
          locGrid.appendChild(a);
        });
      }
    } catch (err) {
      console.debug('[site:exits]', err);
      if (locGrid) locGrid.innerHTML = '<div class="card"><p class="t-small">Unable to load live exit directory from API right now.</p></div>';
    }
  }

  function applyLiveSettings(boot) {
    const s = boot?.settings;
    if (!s || typeof s !== 'object') return;
    document.querySelectorAll('[data-setting]').forEach((el) => {
      const k = el.getAttribute('data-setting');
      if (k && typeof s[k] === 'string' && s[k].trim()) {
        el.textContent = s[k].trim();
      }
    });
    document.querySelectorAll('[data-show]').forEach((el) => {
      const k = el.getAttribute('data-show');
      if (k && k in s) {
        const on = String(s[k]).trim() !== '0' && String(s[k]).trim().toLowerCase() !== 'false';
        el.hidden = !on;
      }
    });
  }

  function applyLiveRelease(boot) {
    const rel = boot?.release;
    if (!rel) return;
    const tag = rel.tag ? (rel.tag.startsWith('v') ? rel.tag : `v${rel.tag}`) : '';
    if (tag) {
      document.querySelectorAll('[data-live-version]').forEach((el) => { el.textContent = tag; });
    }
    const pubDate = String(rel.publishedAt || rel.published_at || '').slice(0, 10);
    if (pubDate) {
      document.querySelectorAll('[data-live-release-date]').forEach((el) => { el.textContent = ` · ${pubDate}`; });
    }
    const { win, android, checksums } = pickDownloadAssets(rel.assets);
    const os = detectOS();

    // Update OS-aware hero CTA
    const heroBtn = document.getElementById('ox-hero-dl');
    const heroNote = document.getElementById('ox-hero-os-note');
    if (heroBtn) {
      if (os === 'windows' && win) {
        const href = safeHref(win.downloadUrl || win.download_url);
        if (href) { heroBtn.href = href; heroBtn.textContent = `Download for Windows ${tag ? `(${tag})` : ''}`.trim(); }
      } else if (os === 'android' && android) {
        const href = safeHref(android.downloadUrl || android.download_url);
        if (href) { heroBtn.href = href; heroBtn.textContent = `Download for Android ${tag ? `(${tag})` : ''}`.trim(); }
      } else {
        heroBtn.href = '/downloads/';
        heroBtn.textContent = 'Download OryvexVPN';
        if (heroNote) {
          heroNote.hidden = false;
          heroNote.textContent = 'Official builds are available for Windows 10/11 x64 and Android 7.0+.';
        }
      }
    }

    // Hydrate /downloads/ cards with live links & sizes
    const winBtn = document.getElementById('ox-dl-win');
    const winMeta = document.getElementById('ox-dl-win-meta');
    if (winBtn && win) {
      const href = safeHref(win.downloadUrl || win.download_url);
      if (href) { winBtn.href = href; winBtn.textContent = `Download ${win.name}`; }
      if (winMeta) winMeta.textContent = [tag, fmtBytes(win.size)].filter(Boolean).join(' · ');
    }
    const andBtn = document.getElementById('ox-dl-android');
    const andMeta = document.getElementById('ox-dl-android-meta');
    if (andBtn && android) {
      const href = safeHref(android.downloadUrl || android.download_url);
      if (href) { andBtn.href = href; andBtn.textContent = `Download ${android.name}`; }
      if (andMeta) andMeta.textContent = [tag, fmtBytes(android.size)].filter(Boolean).join(' · ');
    }

    // Checksums list (secondary only)
    const chkList = document.getElementById('ox-checksum-list');
    if (chkList && checksums.length) {
      chkList.innerHTML = '';
      checksums.forEach((c) => {
        const href = safeHref(c.downloadUrl || c.download_url);
        if (!href) return;
        const a = document.createElement('a');
        a.className = 'btn btn-ghost btn-sm';
        a.href = href;
        a.textContent = c.name;
        chkList.appendChild(a);
      });
    }
  }

  async function hydrateBoot(force = false) {
    try {
      const url = force ? `/api/boot?_t=${Date.now()}` : '/api/boot';
      const res = await fetch(url, {
        headers: { Accept: 'application/json', 'Cache-Control': 'no-cache' },
        cache: 'no-store',
      });
      if (!res.ok) return;
      const data = await res.json();
      try { sessionStorage.setItem(BOOT_CACHE_KEY, JSON.stringify({ ts: Date.now(), data })); } catch {}
      renderSystemBars(data);
      applyLiveSettings(data);
      applyLiveChangelogs(data);
      applyLiveFaqs(data);
      applyLiveMarquee(data);
      applyLiveRelease(data);
    } catch (err) {
      console.debug('[site:boot]', err);
    }
  }

  // 8. Real /status/ live health checks + 60s auto-refresh + Recheck button
  function initStatusPage() {
    const grid = document.getElementById('ox-status-grid');
    if (!grid) return;
    const summaryEl = document.getElementById('ox-status-summary');
    const updatedEl = document.getElementById('ox-status-updated');
    const recheckBtn = document.getElementById('ox-status-recheck');

    const badgeFor = (state) => {
      if (state === 'ok') return { cls: 'pill pill-ok', label: 'Operational' };
      if (state === 'degraded') return { cls: 'pill pill-warn', label: 'Degraded' };
      return { cls: 'pill pill-danger', label: 'Unknown' };
    };

    const loadHealth = async () => {
      if (recheckBtn) recheckBtn.disabled = true;
      try {
        const res = await fetch('/api/health', { cache: 'no-store' });
        const data = await res.json();
        const list = Array.isArray(data.components) ? data.components : [];
        grid.innerHTML = '';
        let allOk = list.length > 0;
        list.forEach((info) => {
          const rawSt = String(info?.status || 'unknown').toLowerCase();
          const normSt = rawSt === 'operational' || rawSt === 'ok' ? 'ok' : (rawSt === 'degraded' ? 'degraded' : 'unknown');
          if (normSt !== 'ok') allOk = false;
          const b = badgeFor(normSt);
          const card = document.createElement('article');
          card.className = 'card';
          const top = document.createElement('div');
          top.className = 'card-top';
          const h3 = document.createElement('h2');
          h3.className = 't-h3';
          h3.textContent = String(info?.name || 'Component');
          const pill = document.createElement('span');
          pill.className = b.cls;
          pill.innerHTML = `<span class="dot" aria-hidden="true"></span>${String(info?.statusLabel || b.label)}`;
          top.append(h3, pill);
          const desc = document.createElement('p');
          desc.className = 't-small';
          desc.textContent = String(info?.description || '');
          const meta = document.createElement('p');
          meta.className = 't-cap mono';
          meta.textContent = [info?.detail, typeof info?.latencyMs === 'number' ? `${info.latencyMs} ms` : ''].filter(Boolean).join(' · ');
          card.append(top, desc, meta);
          grid.appendChild(card);
        });
        if (summaryEl) {
          summaryEl.className = allOk ? 'pill pill-ok' : 'pill pill-warn';
          summaryEl.textContent = allOk ? 'All monitored systems operational' : 'Some systems report degraded or unknown status';
        }
        if (updatedEl) updatedEl.textContent = `Last checked: ${new Date().toLocaleTimeString()}`;
      } catch (err) {
        console.error('[status]', err); if (window.OxAlert) window.OxAlert.fromError(err, loadHealth);
        if (summaryEl) {
          summaryEl.className = 'pill pill-danger';
          summaryEl.textContent = 'Health endpoint unreachable';
        }
      } finally {
        if (recheckBtn) recheckBtn.disabled = false;
      }
    };

    recheckBtn?.addEventListener('click', loadHealth);
    loadHealth();
    setInterval(loadHealth, 60_000);
  }


  // 9. Real-time anonymous live viewer counter (/api/presence, 45s heartbeat while visible)
  function initLivePresence() {
    const badges = [...document.querySelectorAll('[data-live-viewers]')];
    if (!badges.length) return;
    let vid = '';
    try {
      vid = sessionStorage.getItem('ox-vid') || '';
      if (!/^[a-zA-Z0-9_-]{8,48}$/.test(vid)) {
        const arr = new Uint8Array(12);
        (window.crypto || self.crypto).getRandomValues(arr);
        vid = Array.from(arr, (b) => b.toString(16).padStart(2, '0')).join('');
        sessionStorage.setItem('ox-vid', vid);
      }
    } catch {
      vid = 'v' + Math.random().toString(36).slice(2, 14);
    }

    const ping = async () => {
      if (document.visibilityState === 'hidden') return;
      try {
        const res = await fetch('/api/presence', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ vid }),
        });
        if (!res.ok) return;
        const data = await res.json();
        const n = Number(data?.online || 0);
        if (n > 0) {
          badges.forEach((el) => {
            const countEl = el.querySelector('[data-live-count]');
            if (countEl) countEl.textContent = String(n);
            el.hidden = false;
          });
        }
      } catch (err) {
        console.debug('[presence]', err);
      }
    };

    ping();
    setInterval(ping, 45_000);
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') ping();
    });
  }


  // 10. Motion preference toggle + 60fps Scroll Reveal + Counters + Header Sentinel
  function isReducedMotion() {
    return document.documentElement.getAttribute('data-motion') === 'reduced' ||
      (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
  }

  function initMotionAndReveal() {
    try {
      if (localStorage.getItem('oryvex-motion') === 'reduced') {
        document.documentElement.setAttribute('data-motion', 'reduced');
      }
    } catch {}

    const mBtn = document.getElementById('ox-motion-btn');
    const syncMotionLabel = () => {
      if (!mBtn) return;
      const red = document.documentElement.getAttribute('data-motion') === 'reduced';
      mBtn.textContent = red ? 'Motion: Reduced' : 'Motion: Smooth';
      mBtn.setAttribute('aria-pressed', String(red));
    };
    syncMotionLabel();
    mBtn?.addEventListener('click', () => {
      const next = document.documentElement.getAttribute('data-motion') === 'reduced' ? 'smooth' : 'reduced';
      if (next === 'reduced') document.documentElement.setAttribute('data-motion', 'reduced');
      else document.documentElement.removeAttribute('data-motion');
      try { localStorage.setItem('oryvex-motion', next); } catch {}
      syncMotionLabel();
      announce(next === 'reduced' ? 'Reduced motion enabled' : 'Smooth motion enabled');
    });

    // Header scroll sentinel (zero scroll-event reflow)
    const header = document.querySelector('.site-header');
    const sentinel = document.getElementById('ox-top-sentinel');
    if (header && sentinel && 'IntersectionObserver' in window) {
      new IntersectionObserver((entries) => {
        header.setAttribute('data-scrolled', String(!entries[0].isIntersecting));
      }).observe(sentinel);
    }

    if (isReducedMotion() || !('IntersectionObserver' in window)) return;
    document.documentElement.classList.add('js-anim');

    const io = new IntersectionObserver((entries, obs) => {
      entries.forEach((en) => {
        if (!en.isIntersecting) return;
        en.target.setAttribute('data-reveal', 'visible');
        obs.unobserve(en.target);
      });
    }, { threshold: 0.12 });
    document.querySelectorAll('[data-reveal]').forEach((el) => io.observe(el));

    // Tabular-nums counters (animate once on view)
    const cio = new IntersectionObserver((entries, obs) => {
      entries.forEach((en) => {
        if (!en.isIntersecting) return;
        const el = en.target;
        const target = Number(el.getAttribute('data-count-to') || 0);
        if (!target) return;
        const t0 = performance.now();
        const dur = 750;
        const step = (now) => {
          const p = Math.min(1, (now - t0) / dur);
          const eased = 1 - Math.pow(1 - p, 3);
          el.textContent = Math.round(target * eased).toLocaleString();
          if (p < 1) requestAnimationFrame(step);
        };
        requestAnimationFrame(step);
        obs.unobserve(el);
      });
    }, { threshold: 0.25 });
    document.querySelectorAll('[data-count-to]').forEach((el) => cio.observe(el));
  }

  // 11. Hero Live Connection Demo (pausable, stops when hidden or reduced motion)
  function initHeroDemo() {
    const box = document.getElementById('ox-demo-conn');
    if (!box) return;
    const stateLbl = document.getElementById('ox-demo-state');
    const subLbl = document.getElementById('ox-demo-sub');
    const toggleBtn = document.getElementById('ox-demo-toggle');
    const states = [
      { id: 'connected', title: 'Connected · MASQUE HTTP/3', sub: 'Encrypted tunnel active (interactive demo)' },
      { id: 'disconnected', title: 'Ready · Auto Engine', sub: 'Tap to race 9 adaptive routes (demo)' },
      { id: 'connecting', title: 'Probing fastest route...', sub: 'Racing WireGuard, MASQUE, Gool (demo)' },
    ];
    let idx = 0;
    let paused = isReducedMotion();
    const apply = () => {
      const st = states[idx];
      box.setAttribute('data-state', st.id);
      if (stateLbl) stateLbl.textContent = st.title;
      if (subLbl) subLbl.textContent = st.sub;
      if (toggleBtn) toggleBtn.textContent = paused ? 'Play demo' : 'Pause';
    };
    apply();
    toggleBtn?.addEventListener('click', () => {
      paused = !paused;
      apply();
    });
    setInterval(() => {
      if (paused || document.visibilityState === 'hidden' || isReducedMotion()) return;
      idx = (idx + 1) % states.length;
      apply();
    }, 3200);
  }

  // 12. Home Protocol Showcase (click & keyboard tabs, zero scroll jump)
  function initProtocolShowcase() {
    const btns = [...document.querySelectorAll('[data-showcase-tab]')];
    const panels = [...document.querySelectorAll('[data-showcase-panel]')];
    if (!btns.length || !panels.length) return;
    const select = (id) => {
      btns.forEach((b) => b.setAttribute('aria-selected', String(b.getAttribute('data-showcase-tab') === id)));
      panels.forEach((p) => { p.hidden = p.getAttribute('data-showcase-panel') !== id; });
    };
    btns.forEach((b, i) => {
      b.addEventListener('click', () => select(b.getAttribute('data-showcase-tab')));
      b.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowDown' || e.key === 'ArrowRight') { e.preventDefault(); const n = btns[(i + 1) % btns.length]; n.focus(); select(n.getAttribute('data-showcase-tab')); }
        if (e.key === 'ArrowUp' || e.key === 'ArrowLeft') { e.preventDefault(); const p = btns[(i - 1 + btns.length) % btns.length]; p.focus(); select(p.getAttribute('data-showcase-tab')); }
      });
    });
  }

  // 13. Interactive Towix World Map dots
  function initWorldMap() {
    const dots = [...document.querySelectorAll('.map-dot[data-cc]')];
    const tipName = document.getElementById('ox-map-name');
    const tipMeta = document.getElementById('ox-map-meta');
    const tipLink = document.getElementById('ox-map-link');
    if (!dots.length || !tipName) return;
    const show = (el) => {
      tipName.textContent = `${el.getAttribute('data-name')} (${el.getAttribute('data-cc')})`;
      if (tipMeta) tipMeta.textContent = `${el.getAttribute('data-nodes')} relays · ${el.getAttribute('data-cities')} cities`;
      if (tipLink) tipLink.href = `/locations/${el.getAttribute('data-cc').toLowerCase()}/`;
    };
    dots.forEach((d) => {
      d.addEventListener('mouseenter', () => show(d));
      d.addEventListener('focus', () => show(d));
      d.addEventListener('click', () => show(d));
    });
    const mapGroup = document.getElementById('ox-map-group');
    const regBtns = [...document.querySelectorAll('[data-map-region]')];
    const TRANSFORMS = {
      all: 'translate(0px, 0px) scale(1)',
      americas: 'translate(140px, -20px) scale(1.75)',
      europe: 'translate(-290px, 15px) scale(2.55)',
      asia: 'translate(-450px, -25px) scale(1.9)',
      africa: 'translate(-240px, -95px) scale(1.85)',
    };
    regBtns.forEach((btn) => {
      btn.addEventListener('click', () => {
        const reg = btn.getAttribute('data-map-region') || 'all';
        regBtns.forEach((b) => b.setAttribute('aria-pressed', String(b === btn)));
        if (mapGroup) mapGroup.style.transform = TRANSFORMS[reg] || TRANSFORMS.all;
      });
    });
  }

  // 14. Subtle pointer tilt on bento cards (desktop pointer only, max 3.5deg, transform only)
  function initPointerTilt() {
    if (isReducedMotion() || (window.matchMedia && window.matchMedia('(pointer: coarse)').matches)) return;
    document.querySelectorAll('[data-tilt]').forEach((card) => {
      card.addEventListener('pointermove', (e) => {
        if (isReducedMotion()) return;
        const r = card.getBoundingClientRect();
        const rx = ((e.clientY - r.top) / r.height - 0.5) * -6;
        const ry = ((e.clientX - r.left) / r.width - 0.5) * 6;
        card.style.transform = `perspective(700px) rotateX(${rx.toFixed(2)}deg) rotateY(${ry.toFixed(2)}deg) translateY(-2px)`;
      }, { passive: true });
      card.addEventListener('pointerleave', () => { card.style.transform = ''; });
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    initTheme();
    initDrawer();
    initDropdowns();
    initPrefetch();
    initCopy();
    initFilters();
    hydrateBoot(true);
    setInterval(() => { if (!document.hidden) hydrateBoot(false); }, 120_000);
    initLiveChangelogPage();
    initLiveBypassPage();
    initLiveExits();
    initStatusPage();
    initLivePresence();
    initMotionAndReveal();
    initHeroDemo();
    initProtocolShowcase();
    initWorldMap();
    initPointerTilt();
  });
})();
