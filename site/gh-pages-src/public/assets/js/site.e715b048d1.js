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
    { el.textContent = String(msg || ''); };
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

  const THEME_KEY = 'oryvex-site-theme-v2';
  const BOOT_CACHE_KEY = 'oryvex-boot-v12';

  // Auto-update: detect new GitHub Pages deploys without requiring Ctrl+Shift+R
  (function initAutoSiteUpdate() {
    try {
      const u = new URL(window.location.href);
      if (u.searchParams.has('_v')) {
        u.searchParams.delete('_v');
        window.history.replaceState(null, '', u.pathname + u.search + u.hash);
      }
    } catch (_) {}

    const metaEl = document.querySelector('meta[name="ox-build"]');
    const currentBuild = metaEl ? String(metaEl.getAttribute('content') || '').trim() : '';
    if (!currentBuild) return;

    let checking = false;
    async function checkSiteUpdate() {
      if (checking) return;
      checking = true;
      try {
        const res = await fetch(`/version.json?_=${Date.now()}`, { cache: 'no-store' });
        if (!res.ok) return;
        const info = await res.json();
        const remoteBuild = String(info?.build || '').trim();
        if (!remoteBuild || remoteBuild === currentBuild) return;

        // Guard against reload loop for the same build
        const reloadKey = `oryvex-reloaded-${remoteBuild}`;
        if (sessionStorage.getItem(reloadKey) === '1') return;
        sessionStorage.setItem(reloadKey, '1');

        // Purge stale boot caches, Cache Storage & legacy Service Workers
        try {
          Object.keys(localStorage).forEach((k) => {
            if (k.startsWith('oryvex-boot-')) localStorage.removeItem(k);
          });
        } catch (_) {}
        if ('caches' in window && caches.keys) {
          try {
            const keys = await caches.keys();
            await Promise.all(keys.map((k) => caches.delete(k)));
          } catch (_) {}
        }
        if (navigator.serviceWorker && navigator.serviceWorker.getRegistrations) {
          try {
            const regs = await navigator.serviceWorker.getRegistrations();
            await Promise.all(regs.map((r) => r.unregister()));
          } catch (_) {}
        }

        const nextUrl = new URL(window.location.href);
        nextUrl.searchParams.set('_v', remoteBuild);
        window.location.replace(nextUrl.toString());
      } catch (_) {
        // Offline or transient network error — stay silent
      } finally {
        checking = false;
      }
    }

    checkSiteUpdate();
    window.addEventListener('pageshow', (ev) => {
      if (ev.persisted) window.location.reload();
      else checkSiteUpdate();
    });
    document.addEventListener('visibilitychange', () => {
      if (document.visibilityState === 'visible') checkSiteUpdate();
    });
  })();


  const BOOT_CACHE_TTL_MS = 0;
  const BYPASS_CACHE_PREFIX = 'oryvex-bypass-v1:';
  const SVG_NS = 'http://www.w3.org/2000/svg';

  const COUNTRY_LATLON = {
    US:[39.8,-98.6], CA:[56.1,-106.3], MX:[23.6,-102.5], CR:[9.7,-83.8], PA:[8.5,-80.8], VG:[18.4,-64.6],
    BR:[-14.2,-51.9], AR:[-38.4,-63.6], CL:[-35.7,-71.5], CO:[4.6,-74.3], PE:[-9.2,-75.0], UY:[-32.5,-55.8], EC:[-1.8,-78.2],
    GB:[54.0,-2.0], IE:[53.4,-8.2], NL:[52.2,5.3], DE:[51.2,10.4], FR:[46.2,2.2], BE:[50.8,4.4], LU:[49.8,6.1],
    CH:[46.8,8.2], AT:[47.5,14.5], IT:[42.5,12.5], ES:[40.4,-3.7], PT:[39.4,-8.2], SE:[60.1,18.6],
    NO:[60.5,8.5], DK:[56.2,9.5], FI:[61.9,25.7], IS:[64.9,-19.0], PL:[52.0,19.1], CZ:[49.8,15.5],
    SK:[48.7,19.7], HU:[47.2,19.5], RO:[45.9,24.9], BG:[42.7,25.5], GR:[39.1,21.8], UA:[48.4,31.2],
    MD:[47.4,28.4], RS:[44.0,21.0], HR:[45.1,15.2], SI:[46.1,14.9], EE:[58.6,25.0], LV:[56.9,24.6],
    LT:[55.2,23.9], AL:[41.1,20.2], MK:[41.6,21.7], BA:[43.9,17.7], ME:[42.7,19.4], MT:[35.9,14.4],
    EU:[50.8,4.4], BY:[53.7,27.9], GE:[42.3,43.4], AM:[40.1,45.0], AZ:[40.1,47.6], KZ:[48.0,66.9],
    TR:[39.0,35.2], RU:[61.5,105.3], AE:[23.4,53.8], IL:[31.0,34.8], CY:[35.1,33.4], SA:[23.9,45.1], QA:[25.3,51.2],
    SG:[1.35,103.8], MY:[4.2,101.9], ID:[-0.8,113.9], VN:[14.1,108.3], TH:[15.9,100.9], PH:[12.9,121.8],
    JP:[36.2,138.2], KR:[35.9,127.8], HK:[22.3,114.2], TW:[23.7,121.0], IN:[20.6,78.9], PK:[30.4,69.3],
    AU:[-25.3,133.8], NZ:[-40.9,174.9], ZA:[-30.6,22.9], SC:[-4.7,55.5], EG:[26.8,30.8], MA:[31.8,-7.1], NG:[9.1,8.7], KE:[-0.0,37.9],
  };

  function nocacheUrl(path, bust = true) {
    if (!bust) return path;
    const sep = path.includes('?') ? '&' : '?';
    return `${path}${sep}_t=${Date.now()}`;
  }

  const MIRROR_BASES = [
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main',
  ];
  const GH_RELEASES_API = 'https://api.github.com/repos/TernuxPJ/OryvexVirtualVP/releases';
  const GH_MAIN_RELEASES_API = 'https://api.github.com/repos/TernuxPJ/OryvexVPN/releases';
  function releaseSemverKey(tag) {
    const m = String(tag || '').match(/(\d+)\.(\d+)\.(\d+)/);
    return m ? Number(m[1]) * 1e8 + Number(m[2]) * 1e4 + Number(m[3]) : 0;
  }

  function readCachedJson(key, ttlMs) {
    try {
      const raw = localStorage.getItem(key) || sessionStorage.getItem(key);
      if (!raw) return null;
      const parsed = JSON.parse(raw);
      if (parsed && parsed.data && Date.now() - Number(parsed.ts || 0) < ttlMs) {
        return parsed.data;
      }
    } catch {}
    return null;
  }

  function writeCachedJson(key, data) {
    const payload = JSON.stringify({ ts: Date.now(), data });
    try { localStorage.setItem(key, payload); } catch {}
    try { sessionStorage.setItem(key, payload); } catch {}
  }

  function fetchJson(path, { bust = false, method = 'GET', body = undefined } = {}) {
    const shouldBust = Boolean(bust) || method !== 'GET';
    const headers = { Accept: 'application/json' };
    if (shouldBust) headers['Cache-Control'] = 'no-cache';
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    return fetch(nocacheUrl(path, shouldBust && method === 'GET'), {
      method,
      cache: shouldBust ? 'no-store' : 'default',
      headers,
      body,
    });
  }

  async function readJsonStrict(res) {
    if (!res || !res.ok) throw new Error(`HTTP ${res ? res.status : 0}`);
    const text = await res.text();
    const trimmed = text.trim();
    if (!trimmed || trimmed.startsWith('<')) {
      throw new Error('Non-JSON response');
    }
    return JSON.parse(trimmed);
  }

  async function fetchMirrorText(relPath) {
    for (const base of MIRROR_BASES) {
      try {
        const res = await fetch(`${base}/${relPath}`, { cache: 'no-cache' });
        if (res.ok) {
          const txt = await res.text();
          if (txt && !txt.trim().startsWith('<!doctype') && !txt.trim().startsWith('<html')) {
            return txt;
          }
        }
      } catch {}
    }
    return null;
  }

  async function fetchMirrorJson(urls) {
    for (const u of urls) {
      const ctrl = typeof AbortController === 'function' ? new AbortController() : null;
      const timer = ctrl ? setTimeout(() => ctrl.abort(), 4500) : null;
      try {
        const res = await fetch(u, {
          headers: { Accept: 'application/json' },
          cache: 'no-cache',
          signal: ctrl ? ctrl.signal : undefined,
        });
        const data = await readJsonStrict(res);
        if (data) return data;
      } catch {} finally {
        if (timer) clearTimeout(timer);
      }
    }
    return null;
  }

  function parseChangelogTxt(content) {
    const entries = [];
    let cur = null;
    const flush = () => {
      if (cur && cur.version && cur.items.length) entries.push(cur);
    };
    for (const raw of String(content || '').split(/\r?\n/)) {
      const line = raw.trim();
      if (!line) continue;
      const m = line.match(/^\[([^\]]+)\](?:\s+(.*))?$/);
      if (m) {
        flush();
        const rest = (m[2] || '').trim();
        const dateMatch = rest.match(/(\d{4}-\d{2}-\d{2})/);
        const date = dateMatch ? dateMatch[1] : '';
        const title = rest.replace(/\d{4}-\d{2}-\d{2}/, '').replace(/^[-—–\s]+/, '').trim() || 'Release';
        cur = { version: m[1].trim(), title, date, items: [] };
        continue;
      }
      if (!cur) continue;
      const pfx = line[0];
      if (pfx === '+' || pfx === '*' || pfx === '-') {
        cur.items.push({ prefix: pfx, text: line.slice(1).trim() });
      } else {
        cur.items.push({ prefix: '*', text: line });
      }
    }
    flush();
    return entries;
  }

  function parseBypassTxt(content) {
    const out = [];
    for (const raw of String(content || '').split(/\r?\n/)) {
      const line = raw.trim();
      if (!line || line.startsWith('#')) continue;
      const idx = line.indexOf(' - ');
      if (idx > 0) {
        out.push({ name: line.slice(0, idx).trim(), description: line.slice(idx + 3).trim() });
      } else {
        out.push({ name: line, description: 'Verified compatible service' });
      }
    }
    return out;
  }

  function parseNoticeTxt(content) {
    const lines = String(content || '').split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
    if (!lines.length) return [];
    const text = lines.join(' — ');
    return [{ id: 'mirror-notice', title: 'Notice', message: text, kind: 'info' }];
  }

  function isStableRelease(r) {
    if (!r || r.draft === true || r.prerelease === true) return false;
    if (typeof r.prerelease === 'boolean' && r.prerelease !== false) return false;
    const t = String(r.tag_name || r.tag || '').trim();
    return Boolean(t) && !/-(alpha|beta|rc|pre|dev|nightly|canary|snapshot)/i.test(t);
  }

  async function fetchMirrorChangelogs() {
    // Strictly query GitHub Releases API first so pre-releases are NEVER shown
    const gh = await fetchMirrorJson([`${GH_RELEASES_API}?per_page=30`]);
    if (Array.isArray(gh)) {
      const stable = gh.filter((r) => r && r.draft === false && r.prerelease === false && isStableRelease(r));
      if (stable.length) {
        return stable.map((rel) => {
          const bodyLines = String(rel.body || '')
            .split(/\r?\n/)
            .map((l) => l.trim().replace(/^[-*•]\s*/, ''))
            .filter((l) => l && !l.startsWith('#') && !l.startsWith('**Full Changelog'));
          const items = (bodyLines.length ? bodyLines.slice(0, 12) : ['Published on GitHub Releases.']).map((line) => {
            const lower = line.toLowerCase();
            const prefix = /^(add|new|feat)/.test(lower) ? '+' : /^(fix|bug|patch|resolv)/.test(lower) ? '-' : '*';
            return { prefix, text: line };
          });
          return {
            version: String(rel.tag_name || 'v4.0.0'),
            title: String(rel.name || rel.tag_name || 'Release'),
            date: String(rel.published_at || '').slice(0, 10),
            items,
          };
        });
      }
      return [];
    }
    const txt = await fetchMirrorText('changelogs/changelog.txt');
    return parseChangelogTxt(txt || '').filter((e) => !/-(alpha|beta|rc|pre|dev|nightly|canary|snapshot)/i.test(String(e.version || '')));
  }

  async function fetchMirrorRelease() {
    // Query static site release metadata + live GitHub Releases in parallel and pick highest stable semver.
    const endpoints = [
      `/api/release?_=${Date.now()}`,
      `/version.json?_=${Date.now()}`,
      `${GH_RELEASES_API}/latest`,
      `${GH_RELEASES_API}?per_page=15`,
      `${GH_MAIN_RELEASES_API}/latest`,
      `${GH_MAIN_RELEASES_API}?per_page=15`,
    ];
    const settled = await Promise.allSettled(
      endpoints.map(async (u) => {
        const ctrl = typeof AbortController === 'function' ? new AbortController() : null;
        const timer = ctrl ? setTimeout(() => ctrl.abort(), 4500) : null;
        try {
          const isGh = u.startsWith('https://api.github.com/');
          const res = await fetch(u, {
            headers: isGh ? { Accept: 'application/vnd.github+json' } : { Accept: 'application/json' },
            cache: 'no-store',
            signal: ctrl ? ctrl.signal : undefined,
          });
          if (!res.ok) return null;
          return await res.json();
        } finally {
          if (timer) clearTimeout(timer);
        }
      })
    );
    const candidates = [];
    for (const s of settled) {
      if (s.status !== 'fulfilled' || !s.value) continue;
      const raw = s.value;
      if (Array.isArray(raw)) {
        for (const r of raw) {
          if (r && r.draft === false && r.prerelease === false && isStableRelease(r)) candidates.push(r);
        }
      } else if (raw && typeof raw === 'object') {
        const normalizedTag = String(raw.tag_name || raw.tag || raw.release || '').trim();
        const isLocalStatic = !('draft' in raw) && !('prerelease' in raw) && Boolean(normalizedTag);
        if (isLocalStatic && isStableRelease({ tag_name: normalizedTag, draft: false, prerelease: false })) {
          candidates.push({
            tag_name: normalizedTag,
            published_at: raw.published_at || raw.publishedAt || '',
            assets: Array.isArray(raw.assets) ? raw.assets : [],
          });
        } else if (raw.draft === false && raw.prerelease === false && isStableRelease(raw)) {
          candidates.push(raw);
        }
      }
    }
    candidates.sort((a, b) => {
      const diff = releaseSemverKey(b.tag_name || b.tag) - releaseSemverKey(a.tag_name || a.tag);
      if (diff !== 0) return diff;
      const aHas = Array.isArray(a.assets) && a.assets.some((x) => /\.(exe|msi|apk)$/i.test(x?.name || '')) ? 1 : 0;
      const bHas = Array.isArray(b.assets) && b.assets.some((x) => /\.(exe|msi|apk)$/i.test(x?.name || '')) ? 1 : 0;
      return bHas - aHas;
    });
    const data = candidates[0] || null;
    if (data) {
      const assets = Array.isArray(data.assets)
        ? data.assets.map((a) => {
            const u = a.browser_download_url || a.downloadUrl || a.download_url || a.url || '';
            return {
              name: a.name || '',
              size: Number(a.size || 0),
              url: u,
              downloadUrl: u,
              download_url: u,
              browser_download_url: u,
            };
          })
        : [];
      return {
        tag: String(data.tag_name || data.tag || ''),
        publishedAt: String(data.published_at || data.publishedAt || ''),
        assets,
      };
    }
    // Fallback if GitHub API is rate-limited in browser: read /api/release or CDN version.json
    const fallback = await fetchMirrorJson([
      `/api/release?_=${Date.now()}`,
      `https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@gh-pages/api/release`,
      `/version.json?_=${Date.now()}`,
    ]);
    if (fallback) {
      const fTag = String(fallback.tag_name || fallback.tag || fallback.release || '').trim();
      if (fTag && fTag !== '…' && isStableRelease({ tag_name: fTag, draft: false, prerelease: false })) {
        return {
          tag: fTag,
          publishedAt: String(fallback.published_at || fallback.publishedAt || ''),
          assets: Array.isArray(fallback.assets) ? fallback.assets : [],
        };
      }
    }
    return null;
  }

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
    const valid = list.filter((a) => a && a.name && safeHref(a.downloadUrl || a.download_url || a.browser_download_url || a.url));
    const downloads = valid.filter((a) => !isChecksumOrSource(a.name) && /\.(exe|msi|apk)$/i.test(a.name));
    const checksums = valid.filter((a) => /\.(sha256|sha512|sig|asc)$/i.test(a.name));
    const win = downloads.find((a) => /\.(exe|msi)$/i.test(a.name)) || null;
    const android = downloads.find((a) => /universal.*\.apk$/i.test(a.name)) || downloads.find((a) => /arm64.*\.apk$/i.test(a.name)) || downloads.find((a) => /\.apk$/i.test(a.name)) || null;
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

  // 1. Theme toggle (App Ink Dark default, Paper Light optional)
  function initTheme() {
    const btn = document.getElementById('ox-theme-btn');
    if (!btn) return;
    btn.addEventListener('click', () => {
      const isLight = document.documentElement.classList.toggle('light');
      document.documentElement.classList.toggle('dark', !isLight);
      document.documentElement.setAttribute('data-theme', isLight ? 'light' : 'dark');
      try { localStorage.setItem(THEME_KEY, isLight ? 'light' : 'dark'); } catch {}
      if (window.OxAlert) window.OxAlert.announce(isLight ? 'Light theme enabled' : 'Dark theme enabled');
    });
  }

  // 2. Accessible Mobile Drawer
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

  // 3. Desktop Dropdowns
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

  // 6. Client-side search filters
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

  // 7. System Notice & Maintenance Bars (Rich Markdown, CTA Pill, EN/FA Switcher, Smooth IN/OUT)
  function isPersianText(str) {
    return /[\u0600-\u06FF]/.test(String(str || ''));
  }

  function extractNoticeParts(rawTitle, rawBody) {
    let title = String(rawTitle || '').trim();
    let body = String(rawBody || '').trim();
    let cta = null;

    // Extract primary markdown link [Label](https://...) into a dedicated pill button
    const mdLinkRe = /\[([^\]]+)\]\((https?:\/\/[^)\s]+)\)/;
    const m = mdLinkRe.exec(body);
    if (m) {
      cta = { label: m[1].trim(), href: m[2].trim() };
      body = (body.slice(0, m.index) + body.slice(m.index + m[0].length))
        .replace(/\s*[:—–-]\s*$/, '')
        .replace(/\s{2,}/g, ' ')
        .trim();
    }
    return { title, body, cta, rtl: isPersianText(title + ' ' + body) };
  }

  function makeSysBarSvg(kind) {
    const ns = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 20 20');
    svg.setAttribute('fill', 'none');
    svg.setAttribute('aria-hidden', 'true');
    if (kind === 'telegram') {
      svg.setAttribute('width', '14');
      svg.setAttribute('height', '14');
      const p = document.createElementNS(ns, 'path');
      p.setAttribute('d', 'M17.5 3.4L2.6 9.2c-1 .4-1 1.1-.2 1.3l3.8 1.2 1.4 4.4c.2.5.4.7.8.7.4 0 .6-.2.9-.5l1.9-1.8 3.9 2.9c.7.4 1.2.2 1.4-.6l2.5-11.9c.2-1-.4-1.5-1.5-1.5zM8.3 11.9l6.7-4.2-5.1 5.3-.3 2.3-1.3-3.4z');
      p.setAttribute('fill', 'currentColor');
      svg.appendChild(p);
    } else if (kind === 'arrow') {
      svg.setAttribute('width', '13');
      svg.setAttribute('height', '13');
      const p = document.createElementNS(ns, 'path');
      p.setAttribute('d', 'M5 10h10M11 6l4 4-4 4');
      p.setAttribute('stroke', 'currentColor');
      p.setAttribute('stroke-width', '1.8');
      p.setAttribute('stroke-linecap', 'round');
      p.setAttribute('stroke-linejoin', 'round');
      svg.appendChild(p);
    } else if (kind === 'close') {
      svg.setAttribute('width', '14');
      svg.setAttribute('height', '14');
      const p = document.createElementNS(ns, 'path');
      p.setAttribute('d', 'M5 5l10 10M15 5L5 15');
      p.setAttribute('stroke', 'currentColor');
      p.setAttribute('stroke-width', '1.9');
      p.setAttribute('stroke-linecap', 'round');
      svg.appendChild(p);
    }
    return svg;
  }

  function renderSystemBars(boot) {
    const slot = document.getElementById('ox-bar-slot');
    if (!slot || !boot) return;

    const bars = [];
    if (boot.maintenance?.active) {
      bars.push({
        id: 'maint-' + (boot.maintenance.title || 'on'),
        tone: 'warn',
        badge: 'Maintenance',
        title: boot.maintenance.title || 'Maintenance',
        body: boot.maintenance.message || 'Scheduled maintenance is currently active.',
      });
    }

    const rawNotices = (Array.isArray(boot.notices) ? boot.notices : [])
      .filter((n) => n && (n.body || n.message))
      .map((n) => {
        const body = n.body || n.message || '';
        const title = n.title || '';
        const tone = ['info', 'success', 'ok', 'warn', 'error', 'danger'].includes(n.type || n.kind)
          ? (n.type || n.kind)
          : 'info';
        return {
          id: 'notice-' + String(n.id || title || body).slice(0, 32),
          tone,
          title,
          body,
          rtl: isPersianText(title + ' ' + body),
        };
      });

    // Pair bilingual EN + FA notices into a single sleek bar with an instant EN / FA switcher
    const enNotices = rawNotices.filter((n) => !n.rtl);
    const faNotices = rawNotices.filter((n) => n.rtl);
    if (enNotices.length === 1 && faNotices.length === 1 && enNotices[0].tone === faNotices[0].tone) {
      bars.push({
        id: 'notice-bilingual-' + enNotices[0].id,
        tone: enNotices[0].tone,
        variants: { en: enNotices[0], fa: faNotices[0] },
      });
    } else {
      rawNotices.forEach((n) => bars.push(n));
    }

    slot.innerHTML = '';
    bars.forEach((b) => {
      try { if (sessionStorage.getItem('ox-dismiss-' + b.id) === '1') return; } catch {}

      let activeLang = 'en';
      if (b.variants) {
        try {
          const saved = sessionStorage.getItem('ox-notice-lang');
          if (saved === 'fa' || saved === 'en') activeLang = saved;
          else if ((navigator.language || '').toLowerCase().startsWith('fa')) activeLang = 'fa';
        } catch {}
      }

      const bar = document.createElement('div');
      bar.className = 'sys-bar';
      bar.setAttribute('data-tone', b.tone);
      bar.setAttribute('role', 'status');

      const inner = document.createElement('div');
      inner.className = 'wrap sys-bar-inner';

      const content = document.createElement('div');
      content.className = 'sys-bar-content';

      const actions = document.createElement('div');
      actions.className = 'sys-bar-actions';

      const renderContent = () => {
        const cur = b.variants ? b.variants[activeLang] : b;
        const parts = extractNoticeParts(cur.title, cur.body);
        content.innerHTML = '';
        content.setAttribute('dir', parts.rtl ? 'rtl' : 'ltr');
        content.classList.toggle('is-rtl', parts.rtl);

        // Status / channel pill badge
        const badge = document.createElement('span');
        badge.className = 'sys-bar-badge';
        const dot = document.createElement('span');
        dot.className = 'sys-bar-dot';
        dot.setAttribute('aria-hidden', 'true');
        badge.appendChild(dot);
        const badgeLabel = b.badge
          || (parts.cta && /t\.me|telegram/i.test(parts.cta.href) ? (parts.rtl ? 'تلگرام' : 'Telegram')
          : (parts.rtl ? 'اطلاعیه' : 'Notice'));
        badge.appendChild(document.createTextNode(badgeLabel));
        content.appendChild(badge);

        // Message body with parsed bold/code/links
        const msg = document.createElement('span');
        msg.className = 'sys-bar-msg';
        if (parts.title && !/^notice$/i.test(parts.title)) {
          const tStrong = document.createElement('strong');
          tStrong.className = 'sys-bar-title';
          appendFormattedInline(tStrong, parts.title);
          msg.appendChild(tStrong);
          msg.appendChild(document.createTextNode(parts.rtl ? ' — ' : ' — '));
        }
        appendFormattedInline(msg, parts.body);
        content.appendChild(msg);

        // Dedicated clickable CTA pill button
        if (parts.cta) {
          const a = document.createElement('a');
          a.href = parts.cta.href;
          a.target = '_blank';
          a.rel = 'noopener noreferrer';
          a.className = 'sys-bar-cta';
          const isTg = /t\.me|telegram/i.test(parts.cta.href);
          a.appendChild(makeSysBarSvg(isTg ? 'telegram' : 'arrow'));
          const lbl = document.createElement('span');
          lbl.textContent = parts.cta.label;
          a.appendChild(lbl);
          content.appendChild(a);
        }
      };

      renderContent();

      if (b.variants) {
        const langBtn = document.createElement('button');
        langBtn.type = 'button';
        langBtn.className = 'sys-bar-lang';
        const syncLangBtn = () => {
          langBtn.textContent = activeLang === 'en' ? 'فارسی' : 'EN';
          langBtn.setAttribute('aria-label', activeLang === 'en' ? 'Switch notice to Persian' : 'Switch notice to English');
        };
        syncLangBtn();
        langBtn.addEventListener('click', () => {
          activeLang = activeLang === 'en' ? 'fa' : 'en';
          try { sessionStorage.setItem('ox-notice-lang', activeLang); } catch {}
          syncLangBtn();
          renderContent();
        });
        actions.appendChild(langBtn);
      }

      const closeBtn = document.createElement('button');
      closeBtn.type = 'button';
      closeBtn.className = 'sys-bar-close';
      closeBtn.setAttribute('aria-label', 'Dismiss notice');
      closeBtn.appendChild(makeSysBarSvg('close'));
      closeBtn.addEventListener('click', () => {
        bar.setAttribute('data-closing', 'true');
        try { sessionStorage.setItem('ox-dismiss-' + b.id, '1'); } catch {}
        window.setTimeout(() => bar.remove(), 220);
      });
      actions.appendChild(closeBtn);

      inner.append(content, actions);
      bar.appendChild(inner);
      slot.appendChild(bar);
    });
  }

  function appendFormattedInline(parent, rawText) {
    const text = String(rawText ?? '');
    if (!text) return;
    const tokenRe = /\*\*(.+?)\*\*|__(.+?)__|`([^`]+)`|\[([^\]]+)\]\((https?:\/\/[^)\s]+)\)|(https?:\/\/[^\s<>\[\]()]+)|~~(.+?)~~|\*([^*\s][^*]*?)\*|(?<![A-Za-z0-9_])_([^_\s][^_]*?)_(?![A-Za-z0-9_])/g;
    let cursor = 0;
    let match;
    while ((match = tokenRe.exec(text)) !== null) {
      if (match.index > cursor) {
        parent.appendChild(document.createTextNode(text.slice(cursor, match.index)));
      }
      if (match[1] !== undefined || match[2] !== undefined) {
        const strong = document.createElement('strong');
        appendFormattedInline(strong, match[1] ?? match[2]);
        parent.appendChild(strong);
      } else if (match[3] !== undefined) {
        const code = document.createElement('code');
        code.className = 'ox-inline-code';
        code.textContent = match[3];
        parent.appendChild(code);
      } else if (match[4] !== undefined && match[5] !== undefined) {
        const a = document.createElement('a');
        a.href = match[5];
        a.target = '_blank';
        a.rel = 'noopener noreferrer';
        a.className = 'ox-inline-link';
        a.textContent = match[4];
        parent.appendChild(a);
      } else if (match[6] !== undefined) {
        let rawUrl = match[6];
        let trailing = '';
        while (rawUrl.length > 0 && /[.,;:!?]/.test(rawUrl[rawUrl.length - 1])) {
          trailing = rawUrl[rawUrl.length - 1] + trailing;
          rawUrl = rawUrl.slice(0, -1);
        }
        if (rawUrl) {
          const a = document.createElement('a');
          a.href = rawUrl;
          a.target = '_blank';
          a.rel = 'noopener noreferrer';
          a.className = 'ox-inline-link';
          a.textContent = rawUrl;
          parent.appendChild(a);
        }
        if (trailing) parent.appendChild(document.createTextNode(trailing));
      } else if (match[7] !== undefined) {
        const del = document.createElement('del');
        appendFormattedInline(del, match[7]);
        parent.appendChild(del);
      } else if (match[8] !== undefined || match[9] !== undefined) {
        const em = document.createElement('em');
        appendFormattedInline(em, match[8] ?? match[9]);
        parent.appendChild(em);
      }
      cursor = tokenRe.lastIndex;
    }
    if (cursor < text.length) {
      parent.appendChild(document.createTextNode(text.slice(cursor)));
    }
  }

  function renderChangelogEntries(timeline, list) {
    if (!timeline) return;
    timeline.innerHTML = '';
    if (!Array.isArray(list) || !list.length) {
      timeline.innerHTML = '<div class="card"><p class="t-small">No changelog entries are published yet.</p></div>';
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
      h2.setAttribute('dir', 'auto');
      const a = document.createElement('a');
      a.href = `#${anchor}`;
      a.textContent = ver;
      h2.append(a, document.createTextNode(' — '));
      appendFormattedInline(h2, entry.title || 'Release');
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
        li.setAttribute('dir', 'auto');
        const [cls, lbl] = tagMap[it.prefix] || tagMap['*'];
        const b = document.createElement('span');
        b.className = cls;
        b.textContent = lbl;
        const tx = document.createElement('span');
        tx.className = 'cl-item-text';
        appendFormattedInline(tx, String(it.text || ''));
        li.append(b, tx);
        ul.appendChild(li);
      });
      art.append(top, ul);
      timeline.appendChild(art);
    });
  }

  function applyLiveChangelogs(boot) {
    const timeline = document.getElementById('ox-changelog-list');
    if (!timeline) return;
    if (Array.isArray(boot?.changelogs) && boot.changelogs.length) {
      renderChangelogEntries(timeline, boot.changelogs);
    }
  }

  async function initLiveChangelogPage() {
    const timeline = document.getElementById('ox-changelog-list');
    if (!timeline) return;
    const cachedBoot = readCachedJson(BOOT_CACHE_KEY, BOOT_CACHE_TTL_MS);
    if (Array.isArray(cachedBoot?.changelogs) && cachedBoot.changelogs.length) {
      renderChangelogEntries(timeline, cachedBoot.changelogs);
      return;
    }
    try {
      const res = await fetchJson('/api/changelogs', { bust: false });
      const data = await readJsonStrict(res);
      const list = Array.isArray(data?.entries) ? data.entries : [];
      if (list.length) {
        renderChangelogEntries(timeline, list);
        return;
      }
      throw new Error('Empty primary changelog');
    } catch (primaryErr) {
      console.debug('[site:changelogs:primary]', primaryErr);
      try {
        const fallbackList = await fetchMirrorChangelogs();
        if (fallbackList.length) {
          renderChangelogEntries(timeline, fallbackList);
          return;
        }
      } catch (mirrorErr) {
        console.debug('[site:changelogs:mirror]', mirrorErr);
      }
      if (timeline.querySelector('.skel')) {
        timeline.innerHTML = '<div class="card"><p class="t-small">Unable to load changelog right now. Please refresh to retry.</p></div>';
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
      img.width = 34;
      img.height = 34;
      img.loading = 'lazy';
      return img;
    }
    const av = document.createElement('span');
    av.className = 'svc-avatar';
    av.setAttribute('aria-hidden', 'true');
    av.textContent = String(name || '?').trim().slice(0, 2).toUpperCase();
    return av;
  }

  const DEFAULT_FAQS = [
    { id: 1, question: 'Why does OryvexVPN include 14 routing engines instead of just one?', answer: 'Different ISPs and firewalls block different protocols. By bundling Auto, WireGuard, MASQUE (HTTP/3), MASQUE² (MIM), Gool, Astral Core, Towix Core, DPI Bypass v2, Veylo, Fox, Xray, SHARD, MITM Domain Fronting, and SNI Spoofing in one client, OryvexVPN adapts automatically when a single transport is throttled or blocked.' },
    { id: 2, question: 'Do I need an account, email, or subscription to use OryvexVPN?', answer: 'No. OryvexVPN requires zero accounts, zero email addresses, and zero subscriptions. All configuration stays strictly local on your Windows or Android device with zero third-party analytics or tracking SDKs.' },
    { id: 3, question: 'What happens if oryvex.top is blocked on my network?', answer: 'OryvexVPN uses a Mirror-First architecture with automatic failover to the public OryvexVirtualVP mirror and a complete compiled-in built-in fallback. Even if both domains are unreachable before connecting, the app connects using built-in endpoints and automatically syncs fresh mirror configs through the active tunnel.' },
    { id: 4, question: 'How can I verify that my Windows installer or Android APK is authentic?', answer: 'Every official release publishes a signed SHA-256 checksum on the Downloads page and GitHub Releases. You can compare the hash locally before installing to confirm the binary has not been modified.' },
    { id: 5, question: 'When should I use Auto vs. Astral Core or Towix Core?', answer: 'Start with Auto for fast daily browsing—it races WireGuard, MASQUE, MASQUE², and Gool to lock onto the best route. Choose Astral Core when standard Cloudflare routes are heavily restricted, or Towix Core when you need to select a specific exit country across 53+ locations.' },
    { id: 6, question: 'Does OryvexVPN support Full Tunnel (TUN Mode) on Windows?', answer: 'Yes. Enable Full Tunnel (TUN) in Settings or on the Home screen to route all Windows apps, games, and DNS through OryvexTUN (sing-box + Wintun) across every routing engine, with automatic physical-gateway bypass routes and zero DNS leaks.' },
    { id: 7, question: 'How does Discord Rich Presence work in OryvexVPN?', answer: 'Discord Rich Presence is enabled by default on Windows via official local Discord IPC (zero login required) and optionally on Android via Settings. It displays your live connection status, active protocol, exit city/country, country flag badge, and session timer — and can be toggled or customized anytime under Settings -> System.' },
  ];

  function applyLiveFaqs(boot) {
    const rawFaqs = Array.isArray(boot?.faqs) ? boot.faqs : [];
    const faqs = rawFaqs.length ? rawFaqs : DEFAULT_FAQS;
    const fullList = document.getElementById('ox-faq-list');
    if (fullList) {
      fullList.innerHTML = '';
      if (!faqs.length) {
        fullList.innerHTML = '<div class="card"><p class="t-small">No FAQ entries published yet.</p></div>';
      } else {
        faqs.forEach((f, idx) => {
          const det = document.createElement('details');
          det.className = 'faq-item';
          det.id = `faq-${f.id}`;
          det.setAttribute('data-faq-card', '');
          det.setAttribute('data-search', `${f.question || ''} ${f.answer || ''}`);
          const sum = document.createElement('summary');
          sum.setAttribute('dir', 'auto');
          sum.textContent = String(f.question || '');
          const body = document.createElement('div');
          body.className = 'faq-body';
          const ans = document.createElement('p');
          ans.setAttribute('dir', 'auto');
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
        preview.forEach((f, idx) => {
          const det = document.createElement('details');
          det.className = 'faq-item';
          const sum = document.createElement('summary');
          sum.setAttribute('dir', 'auto');
          sum.textContent = String(f.question || '');
          const body = document.createElement('div');
          body.className = 'faq-body';
          const p = document.createElement('p');
          p.setAttribute('dir', 'auto');
          p.textContent = String(f.answer || '');
          body.appendChild(p);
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
    // Website-only static bypass list: if prerendered cards are already in the DOM, keep them directly.
    if (grid.querySelector('[data-bypass-card]')) return;
    const route = grid.getAttribute('data-bypass-route') || 'Auto';
    try {
      const cachedBoot = readCachedJson(BOOT_CACHE_KEY, BOOT_CACHE_TTL_MS);
      const services =
        route.toLowerCase() === 'auto' && Array.isArray(cachedBoot?.bypassServices)
          ? cachedBoot.bypassServices
          : [];
      let knownSet = null;
      if (Array.isArray(cachedBoot?.serviceIcons)) knownSet = new Set(cachedBoot.serviceIcons);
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
        h2.setAttribute('dir', 'auto');
        h2.textContent = String(svc.name || '');
        const cap = document.createElement('span');
        cap.className = 't-cap';
        cap.textContent = `${route} Route`;
        meta.append(h2, cap);
        head.appendChild(meta);
        const p = document.createElement('p');
        p.className = 't-small';
        p.setAttribute('dir', 'auto');
        p.textContent = String(svc.description || 'Verified compatible service');
        art.append(head, p);
        grid.appendChild(art);
      });
    } catch (err) {
      console.debug('[site:bypass]', err);
      grid.innerHTML = '<div class="card"><p class="t-small">Unable to load bypass list from API right now.</p></div>';
    }
  }

  function hydrateWorldMap(countries) {
    const dotsLayer = document.getElementById('ox-map-dots');
    const tipName = document.getElementById('ox-map-name');
    const tipMeta = document.getElementById('ox-map-meta');
    const tipLink = document.getElementById('ox-map-link');
    const allCount = document.getElementById('ox-map-all-count');
    if (!dotsLayer) return;

    const mapped = countries
      .map((c) => {
        const cc = String(c.cc || '').toUpperCase();
        const coords = COUNTRY_LATLON[cc];
        if (!coords) return null;
        const nodes = Number(c.relays ?? c.nodes ?? 0);
        const cities = Array.isArray(c.cities) ? c.cities : [];
        return { cc, name: String(c.name || cc), nodes, citiesCount: cities.length, lat: coords[0], lon: coords[1] };
      })
      .filter(Boolean);

    if (allCount) allCount.textContent = String(mapped.length);
    if (!mapped.length) {
      if (tipName) tipName.textContent = 'Live exit directory temporarily unavailable';
      return;
    }

    const maxNodes = Math.max(1, ...mapped.map((c) => c.nodes || 1));
    dotsLayer.innerHTML = '';

    const show = (c) => {
      if (tipName) tipName.textContent = `${c.name} (${c.cc})`;
      if (tipMeta) tipMeta.textContent = ` · ${c.nodes.toLocaleString()} live exit relays`;
      if (tipLink) {
        tipLink.href = `/locations/${c.cc.toLowerCase()}/`;
        tipLink.textContent = 'View country →';
      }
    };

    mapped.forEach((c) => {
      const x = (((c.lon + 180) / 360) * 1000).toFixed(1);
      const y = (((90 - c.lat) / 180) * 500).toFixed(1);
      const r = (4 + Math.sqrt((c.nodes || 1) / maxNodes) * 7.5).toFixed(1);
      const g = document.createElementNS(SVG_NS, 'g');
      g.setAttribute('class', 'map-marker');

      const halo = document.createElementNS(SVG_NS, 'circle');
      halo.setAttribute('class', 'map-dot-halo');
      halo.setAttribute('cx', x);
      halo.setAttribute('cy', y);
      halo.setAttribute('r', (Number(r) + 6).toFixed(1));

      const dot = document.createElementNS(SVG_NS, 'circle');
      dot.setAttribute('class', 'map-dot');
      dot.setAttribute('cx', x);
      dot.setAttribute('cy', y);
      dot.setAttribute('r', r);
      dot.setAttribute('tabindex', '0');
      dot.setAttribute('role', 'button');
      dot.setAttribute('aria-label', `${c.name}: ${c.nodes} relays`);

      dot.addEventListener('mouseenter', () => show(c));
      dot.addEventListener('focus', () => show(c));
      dot.addEventListener('click', () => show(c));

      g.append(halo, dot);
      dotsLayer.appendChild(g);
    });

    show(mapped[0]);
  }

  async function initLiveExits() {
    const locGrid = document.getElementById('ox-loc-grid');
    const countrySec = document.querySelector('[data-live-country]');
    const statCountries = document.getElementById('ox-stat-countries');
    const homeInline = document.getElementById('ox-home-exits-inline');
    const mapDots = document.getElementById('ox-map-dots');
    if (!locGrid && !countrySec && !statCountries && !homeInline && !mapDots) return;

    const fetchExitsDirectory = async () => {
      const urls = [
        'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json',
        'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/tor-exits-cities.json',
      ];
      for (const u of urls) {
        try {
          const r = await fetch(u, { headers: { Accept: 'application/json' } });
          if (r.ok) return await r.json();
        } catch {}
      }
      throw new Error('Exit directory unavailable');
    };

    if (countrySec) {
      const cc = (countrySec.getAttribute('data-live-country') || '').toUpperCase();
      try {
        const data = await fetchExitsDirectory();
        const countries = Array.isArray(data?.countries) ? data.countries : [];
        const c = countries.find((x) => String(x?.cc || x?.code || '').toUpperCase() === cc);
        if (!c) throw new Error('Missing country payload');
        const relays = Number(c.relays ?? c.nodes ?? 0);
        const cities = Array.isArray(c.cities) ? c.cities : [];
        const updated = String(data.updated_iso || data.updated_at || '').slice(0, 10) || 'Live';
        const pill = document.getElementById('ox-country-pill');
        if (pill) pill.textContent = `${String(c.cc || cc).toUpperCase()} · ${relays.toLocaleString()} Relays`;
        const cCount = document.getElementById('ox-country-relay-count') || document.getElementById('ox-country-city-count');
        if (cCount) cCount.textContent = Number(c.nodes || 0).toLocaleString();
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
      const data = await fetchExitsDirectory();
      const countries = (Array.isArray(data?.countries) ? data.countries : []).map((x) => ({
        ...x,
        cc: String(x.cc || x.code || '').toUpperCase(),
        relays: Number(x.relays ?? x.nodes ?? 0),
        cities: Array.isArray(x.cities) ? x.cities : [],
      }));
      const totalCountries = Number(data?.total_countries || countries.length || 0);
      const totalCities = Number(data?.total_cities || countries.reduce((acc, c) => acc + c.cities.length, 0));
      const totalRelays = Number(data?.total_relays || countries.reduce((acc, c) => acc + c.relays, 0));
      const updated = String(data?.updated_iso || data?.updated_at || '').slice(0, 10) || 'Live';

      if (statCountries) statCountries.textContent = totalCountries.toLocaleString();
      const statCities = document.getElementById('ox-stat-cities');
      if (statCities) statCities.textContent = totalCities.toLocaleString();
      const statRelays = document.getElementById('ox-stat-relays');
      if (statRelays) statRelays.textContent = totalRelays.toLocaleString();
      if (homeInline) homeInline.textContent = `${totalCountries} Towix exit countries · ${totalCities} cities`;
      document.querySelectorAll('[data-live-countries-count]').forEach((el) => { el.textContent = String(totalCountries); });

      if (mapDots) hydrateWorldMap(countries);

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
        el.setAttribute('dir', 'auto');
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
    const relPageUrl = 'https://github.com/TernuxPJ/OryvexVirtualVP/releases/latest';
    document.querySelectorAll('[data-live-version]').forEach((el) => {
      const cur = String(el.textContent || '').trim();
      if (!tag) return;
      if (!cur || cur === '…' || releaseSemverKey(tag) >= releaseSemverKey(cur)) {
        el.textContent = tag;
      }
    });
    const pubDate = String(rel.publishedAt || rel.published_at || '').slice(0, 10);
    if (pubDate) {
      document.querySelectorAll('[data-live-release-date]').forEach((el) => { el.textContent = ` · ${pubDate}`; });
    }
    const { win, android, checksums } = pickDownloadAssets(rel.assets);
    const os = detectOS();
    const assetHref = (a) => safeHref(a?.downloadUrl || a?.download_url || a?.browser_download_url || a?.url);

    const heroBtn = document.getElementById('ox-hero-dl');
    const heroNote = document.getElementById('ox-hero-os-note');
    if (heroBtn) {
      if (os === 'windows' && win && assetHref(win)) {
        heroBtn.href = assetHref(win);
        heroBtn.textContent = `Download for Windows ${tag ? `(${tag})` : ''}`.trim();
      } else if (os === 'android' && android && assetHref(android)) {
        heroBtn.href = assetHref(android);
        heroBtn.textContent = `Download for Android ${tag ? `(${tag})` : ''}`.trim();
      } else {
        heroBtn.href = '/downloads/';
        heroBtn.textContent = 'Download OryvexVPN';
        if (heroNote) {
          heroNote.hidden = false;
          const verSpan = heroNote.querySelector('[data-live-version]');
          if (verSpan) {
            verSpan.textContent = tag || 'Latest';
          } else {
            heroNote.textContent = `Official builds for Windows 10/11 x64 & Android 7.0+${tag ? ` · Release ${tag}` : ''}`;
          }
        }
      }
    }

    const winBtn = document.getElementById('ox-dl-win');
    const winMeta = document.getElementById('ox-dl-win-meta');
    if (winBtn) {
      winBtn.href = assetHref(win) || relPageUrl;
      winBtn.textContent = win ? `Download ${win.name}` : `Download Windows Installer (${tag || 'Latest'})`;
    }
    if (winMeta) {
      winMeta.textContent = win
        ? [tag, fmtBytes(win.size)].filter(Boolean).join(' · ')
        : [tag, 'Windows x64 installer'].filter(Boolean).join(' · ');
    }

    const andBtn = document.getElementById('ox-dl-android');
    const andMeta = document.getElementById('ox-dl-android-meta');
    if (andBtn) {
      andBtn.href = assetHref(android) || relPageUrl;
      andBtn.textContent = android ? `Download ${android.name}` : `Download Android APK (${tag || 'Latest'})`;
    }
    if (andMeta) {
      andMeta.textContent = android
        ? [tag, fmtBytes(android.size)].filter(Boolean).join(' · ')
        : [tag, 'Android ARM64 / universal APK'].filter(Boolean).join(' · ');
    }

    const chkList = document.getElementById('ox-checksum-list');
    if (chkList && checksums.length) {
      chkList.innerHTML = '';
      checksums.forEach((c) => {
        const href = assetHref(c);
        if (!href) return;
        const a = document.createElement('a');
        a.className = 'btn btn-ghost btn-sm';
        a.href = href;
        a.textContent = c.name;
        chkList.appendChild(a);
      });
    }
  }

  function applyBootPayload(data) {
    if (!data) return;
    renderSystemBars(data);
    applyLiveSettings(data);
    applyLiveChangelogs(data);
    applyLiveFaqs(data);
    applyLiveMarquee(data);
    applyLiveRelease(data);
  }

  async function hydrateBoot() {
    const cachedBoot = readCachedJson(BOOT_CACHE_KEY, BOOT_CACHE_TTL_MS);
    if (cachedBoot && cachedBoot?.release?.tag) {
      applyBootPayload(cachedBoot);
      fetchMirrorRelease()
        .then((liveRel) => {
          if (liveRel && liveRel.tag && liveRel.tag !== cachedBoot?.release?.tag) {
            const updated = { ...cachedBoot, release: liveRel };
            writeCachedJson(BOOT_CACHE_KEY, updated);
            applyBootPayload(updated);
          }
        })
        .catch(() => {});
      return;
    }
    try {
      const [bootRes, liveRel] = await Promise.all([
        fetchJson('/api/boot', { bust: false }).then(readJsonStrict),
        fetchMirrorRelease().catch(() => null),
      ]);
      const data = bootRes || {};
      if (liveRel && liveRel.tag) {
        data.release = liveRel;
      } else if (data.release && !isStableRelease(data.release)) {
        data.release = null;
      }
      writeCachedJson(BOOT_CACHE_KEY, data);
      applyBootPayload(data);
      return;
    } catch (err) {
      console.debug('[site:boot:primary]', err);
    }
    try {
      const [release, noticeTxt] = await Promise.all([
        fetchMirrorRelease(),
        fetchMirrorText('notice/info.txt'),
      ]);
      const bypassServices = [];
      const fallbackData = {
        release: release || undefined,
        bypassServices: bypassServices || [],
        notices: parseNoticeTxt(noticeTxt || ''),
        maintenance: { active: false },
        source: 'mirror',
      };
      writeCachedJson(BOOT_CACHE_KEY, fallbackData);
      applyBootPayload(fallbackData);
    } catch (mirrorErr) {
      console.debug('[site:boot:mirror]', mirrorErr);
    }
  }

  // 8. System Status (/status/)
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

    const renderStatusCards = (list, summaryText, summaryCls) => {
      grid.innerHTML = '';
      list.forEach((info) => {
        const rawSt = String(info?.status || 'unknown').toLowerCase();
        const normSt = rawSt === 'operational' || rawSt === 'ok' ? 'ok' : (rawSt === 'degraded' ? 'degraded' : 'unknown');
        const b = badgeFor(normSt);
        const card = document.createElement('article');
        card.className = 'card status-card';
        const top = document.createElement('div');
        top.className = 'card-top';
        const h3 = document.createElement('h2');
        h3.className = 't-h3';
        h3.textContent = String(info?.name || 'Component');
        const pill = document.createElement('span');
        pill.className = b.cls;
        const dot = document.createElement('span');
        dot.className = 'dot';
        dot.setAttribute('aria-hidden', 'true');
        pill.append(dot, document.createTextNode(String(info?.statusLabel || b.label)));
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
        summaryEl.className = summaryCls;
        summaryEl.textContent = summaryText;
      }
      if (updatedEl) updatedEl.textContent = `Last checked: ${new Date().toLocaleTimeString()}`;
    };

    const probeUrl = async (url, expectJson = false) => {
      const t0 = performance.now();
      try {
        const res = await fetch(url, { cache: 'no-cache' });
        if (!res.ok) return { ok: false, ms: Math.round(performance.now() - t0), status: res.status };
        if (expectJson) {
          const data = await readJsonStrict(res);
          return { ok: true, ms: Math.round(performance.now() - t0), data };
        }
        const txt = await res.text();
        return { ok: Boolean(txt), ms: Math.round(performance.now() - t0), size: txt.length };
      } catch {
        return { ok: false, ms: Math.round(performance.now() - t0), status: 0 };
      }
    };

    const loadHealth = async (bust = false) => {
      if (recheckBtn) recheckBtn.disabled = true;
      let primaryStatus = 0;
      try {
        const res = await fetchJson('/api/health', { bust });
        primaryStatus = res.status;
        const data = await readJsonStrict(res);
        const list = Array.isArray(data.components) ? data.components : [];
        if (list.length) {
          const allOk = list.every((i) => {
            const st = String(i?.status || '').toLowerCase();
            return st === 'operational' || st === 'ok';
          });
          renderStatusCards(
            list,
            allOk ? 'All monitored systems operational' : 'Some systems report degraded or unknown status',
            allOk ? 'pill pill-ok' : 'pill pill-warn'
          );
          return;
        }
      } catch (err) {
        console.debug('[status:primary]', err);
      }

      const probeFirst = async (urls, expectJson = false) => {
        let last = { ok: false, ms: 0, status: 0 };
        for (const u of urls) {
          const r = await probeUrl(u, expectJson);
          if (r.ok) return r;
          last = r;
        }
        return last;
      };

      const semverKey = (tag) => {
        const m = String(tag || '').match(/(\d+)\.(\d+)\.(\d+)/);
        return m ? (+m[1] * 1e6 + +m[2] * 1e3 + +m[3]) : 0;
      };

      const probeLatestRelease = async () => {
        const endpoints = [
          `/api/release?_=${Date.now()}`,
          `/version.json?_=${Date.now()}`,
          `${GH_RELEASES_API}/latest`,
          'https://api.github.com/repos/TernuxPJ/OryvexVPN/releases/latest',
        ];
        const results = await Promise.all(endpoints.map((u) => probeUrl(u, true)));
        let best = null;
        for (const r of results) {
          if (!r.ok || !r.data) continue;
          const raw = r.data;
          const item = Array.isArray(raw)
            ? raw.find(isStableRelease)
            : (isStableRelease({
                tag_name: raw?.tag_name || raw?.tag || raw?.release || '',
                draft: Boolean(raw?.draft),
                prerelease: Boolean(raw?.prerelease),
              }) ? raw : null);
          if (!item) continue;
          const tag = item?.tag_name || item?.tag || item?.release || '';
          if (!best || semverKey(tag) > semverKey(best.tag)) {
            best = { ok: true, ms: r.ms, tag: tag || 'Latest' };
          }
        }
        return best || { ok: false, ms: results[0]?.ms || 0, tag: '' };
      };

      try {
        const [exitsP, astralP, releaseP, homeP] = await Promise.all([
          probeFirst([
            `${MIRROR_BASES[0]}/tor-exits-cities.json`,
            `${MIRROR_BASES[1]}/tor-exits-cities.json`,
            'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVPN@main/mirror/tor-exits-cities.json',
          ], true),
          probeFirst([
            `${MIRROR_BASES[0]}/astral-countries.json`,
            `${MIRROR_BASES[1]}/astral-countries.json`,
            'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVPN@main/mirror/astral-countries.json',
            'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/astral-countries.json',
            'https://fastly.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/astral-countries.json',
          ], true),
          probeLatestRelease(),
          primaryStatus >= 200 && primaryStatus < 400 ? Promise.resolve({ ok: true, ms: 0 }) : probeUrl('/api/status', true),
        ]);
        const primaryOk = (primaryStatus >= 200 && primaryStatus < 400) || homeP.ok;
        const relayCount = exitsP.data?.total_relays || exitsP.data?.countries?.length || 0;
        const astralCountries = Array.isArray(astralP.data?.countries) ? astralP.data.countries.length : 0;
        const astralServers = astralP.data?.total_servers || 0;
        const relTag = releaseP.tag || 'Latest';
        const liveList = [
          {
            name: 'Primary Edge & Static API (oryvex.top)',
            status: primaryOk ? 'operational' : 'degraded',
            statusLabel: primaryOk ? 'Operational' : 'Degraded',
            description: 'Static web frontend, manifests, notices, and changelogs served via GitHub Pages & Cloudflare Edge.',
            detail: primaryOk ? `HTTP ${primaryStatus || 200} · Edge CDN live` : 'Edge probe failed',
          },
          {
            name: 'Astral Core Directory (jsDelivr Mirror)',
            status: astralP.ok ? 'operational' : 'degraded',
            statusLabel: astralP.ok ? 'Operational' : 'Degraded',
            description: 'Automated 12-hour Astral Core country & server directory mirrored across jsDelivr & GitHub CDN.',
            detail: astralP.ok && astralCountries ? `${astralCountries} countries · ${astralServers} servers` : 'Mirror feed',
            latencyMs: astralP.ms,
          },
          {
            name: 'Towix Exit Directory (jsDelivr Mirror)',
            status: exitsP.ok ? 'operational' : 'degraded',
            statusLabel: exitsP.ok ? 'Operational' : 'Degraded',
            description: 'Global Towix exit node directory served directly from jsDelivr CDN with GitHub fallback.',
            detail: exitsP.ok && relayCount ? `${relayCount} relays synced` : 'Mirror feed',
            latencyMs: exitsP.ms,
          },
          {
            name: 'Release & Download Feed (GitHub)',
            status: releaseP.ok ? 'operational' : 'degraded',
            statusLabel: releaseP.ok ? 'Operational' : 'Degraded',
            description: 'Direct Windows & Android release metadata and installers from GitHub Releases.',
            detail: releaseP.ok ? `Release ${relTag}` : 'GitHub Releases API',
            latencyMs: releaseP.ms,
          },
        ];
        const allOk = primaryOk && exitsP.ok && astralP.ok && releaseP.ok;
        renderStatusCards(
          liveList,
          allOk ? 'All monitored systems operational' : 'Some mirror feeds are syncing',
          allOk ? 'pill pill-ok' : 'pill pill-warn'
        );
      } catch (err) {
        console.error('[status:mirror]', err);
        if (summaryEl) {
          summaryEl.className = 'pill pill-danger';
          summaryEl.textContent = 'Health endpoints unreachable';
        }
      } finally {
        if (recheckBtn) recheckBtn.disabled = false;
      }
    };

    recheckBtn?.addEventListener('click', () => loadHealth(true));
    loadHealth(true);
  }

  // 9. Proton-style Platform Selector & Why-Choose Accordion (Zero Network Calls)
  function initProtonWidgets() {
    const platBtns = [...document.querySelectorAll('[data-platform-btn]')];
    const platNote = document.getElementById('ox-platform-note');
    if (platBtns.length) {
      platBtns.forEach((btn) => {
        btn.addEventListener('click', () => {
          platBtns.forEach((b) => b.setAttribute('aria-pressed', String(b === btn)));
          if (platNote) {
            const desc = btn.getAttribute('data-platform-desc') || '';
            if (desc) {
              platNote.textContent = desc;
            }
          }
        });
      });
    }

    const accItems = [...document.querySelectorAll('[data-pv-acc]')];
    accItems.forEach((item) => {
      const btn = item.querySelector('.pv-acc-btn');
      if (!btn) return;
      btn.addEventListener('click', () => {
        const wasOpen = item.getAttribute('data-open') === 'true';
        accItems.forEach((other) => {
          other.setAttribute('data-open', 'false');
          other.querySelector('.pv-acc-btn')?.setAttribute('aria-expanded', 'false');
        });
        if (!wasOpen) {
          item.setAttribute('data-open', 'true');
          btn.setAttribute('aria-expanded', 'true');
        }
      });
    });
  }

  // 10. Motion preference toggle + Scroll Reveal + Counters + Header Sentinel
  function isReducedMotion() {
    return (
      document.documentElement.getAttribute('data-motion') === 'reduced' ||
      (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches)
    );
  }

  // Static FAQ Hash Opener & Header Scroll State (Zero Animations)
  function initFaqAccordions() {
    const openFromHash = () => {
      if (!location.hash || !location.hash.startsWith('#faq-')) return;
      const target = document.getElementById(location.hash.slice(1));
      if (target && target.matches('details.faq-item')) {
        target.open = true;
      }
    };
    window.addEventListener('hashchange', openFromHash);
    openFromHash();
  }

  function initMotionAndReveal() {
    const header = document.querySelector('.site-header');
    const sentinel = document.getElementById('ox-top-sentinel');
    if (header && sentinel && 'IntersectionObserver' in window) {
      new IntersectionObserver((entries) => {
        header.setAttribute('data-scrolled', String(!entries[0].isIntersecting));
      }).observe(sentinel);
    }

    const reduced = isReducedMotion();
    const reveals = [...document.querySelectorAll('[data-reveal]')];
    if (reduced || !('IntersectionObserver' in window)) {
      reveals.forEach((el) => el.setAttribute('data-reveal', 'visible'));
    } else {
      const revObs = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            if (entry.isIntersecting) {
              entry.target.setAttribute('data-reveal', 'visible');
              revObs.unobserve(entry.target);
            }
          });
        },
        { rootMargin: '0px 0px -8% 0px', threshold: 0.06 }
      );
      reveals.forEach((el) => revObs.observe(el));
    }

    document.querySelectorAll('[data-count-to]').forEach((el) => {
      const target = Number(el.getAttribute('data-count-to') || 0);
      if (target) el.textContent = target.toLocaleString();
    });
  }

  // 11. Hero Connection Preview
  function initHeroDemo() {
    const box = document.getElementById('ox-demo-conn');
    if (!box) return;
    const stateLbl = document.getElementById('ox-demo-state');
    const subLbl = document.getElementById('ox-demo-sub');
    const toggleBtn = document.getElementById('ox-demo-toggle');
    const states = [
      { id: 'connected', title: 'Connected · MASQUE HTTP/3', sub: 'Encrypted tunnel active (interactive preview)' },
      { id: 'disconnected', title: 'Ready · Auto Engine', sub: 'Tap to race 11 adaptive routes (preview)' },
      { id: 'connecting', title: 'Probing fastest route…', sub: 'Racing WireGuard, MASQUE, Gool (preview)' },
    ];
    let idx = 0;
    let paused = isReducedMotion();
    const apply = () => {
      const st = states[idx];
      box.setAttribute('data-state', st.id);
      if (stateLbl) stateLbl.textContent = st.title;
      if (subLbl) subLbl.textContent = st.sub;
      if (toggleBtn) toggleBtn.textContent = paused ? 'Play' : 'Pause';
    };
    apply();
    toggleBtn?.addEventListener('click', () => {
      paused = !paused;
      apply();
    });
    // Static mode: auto-cycling disabled
  }

  // 12. Protocol Showcase Tabs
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
        if (e.key === 'ArrowDown' || e.key === 'ArrowRight') {
          e.preventDefault();
          const n = btns[(i + 1) % btns.length];
          n.focus();
          select(n.getAttribute('data-showcase-tab'));
        }
        if (e.key === 'ArrowUp' || e.key === 'ArrowLeft') {
          e.preventDefault();
          const p = btns[(i - 1 + btns.length) % btns.length];
          p.focus();
          select(p.getAttribute('data-showcase-tab'));
        }
      });
    });
  }

  // 13. Map Region Zoom Controls
  function initMapRegions() {
    const mapGroup = document.getElementById('ox-map-group');
    const regBtns = [...document.querySelectorAll('[data-map-region]')];
    if (!mapGroup || !regBtns.length) return;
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
        mapGroup.style.transform = TRANSFORMS[reg] || TRANSFORMS.all;
      });
    });
  }

  // 14. Subtle pointer tilt on desktop
  function initPointerTilt() {
    // Animations disabled
  }

  // 15. Smooth App-Style Page Transitions & Progress Bar
  function initSmoothTransitions() {
    if (isReducedMotion()) return;
    let bar = document.getElementById('ox-nav-progress');
    if (!bar) {
      bar = document.createElement('div');
      bar.id = 'ox-nav-progress';
      bar.className = 'ox-nav-progress';
      bar.setAttribute('aria-hidden', 'true');
      document.body.appendChild(bar);
    }
    window.addEventListener('pageshow', () => {
      
      bar.removeAttribute('data-active');
    });
    document.addEventListener('click', (e) => {
      if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
      const a = e.target.closest('a[href]');
      if (!a || a.target === '_blank' || a.hasAttribute('download')) return;
      let u;
      try { u = new URL(a.href, location.href); } catch { return; }
      if (u.origin !== location.origin) return;
      if (u.pathname === location.pathname && u.search === location.search) return;
      if (u.pathname.startsWith('/download/') || u.pathname.startsWith('/api/')) return;
      e.preventDefault();
      bar.setAttribute('data-active', 'true');
      
      setTimeout(() => { location.href = u.href; }, 165);
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    initTheme();
    initDrawer();
    initDropdowns();
    initPrefetch();
    initCopy();
    initFilters();
    hydrateBoot();
    initLiveChangelogPage();
    initLiveBypassPage();
    initLiveExits();
    initStatusPage();
    initProtonWidgets();
    initFaqAccordions();
    initMotionAndReveal();
    initHeroDemo();
    initProtocolShowcase();
    initMapRegions();
    initPointerTilt();
    initSmoothTransitions();
  });
})();
