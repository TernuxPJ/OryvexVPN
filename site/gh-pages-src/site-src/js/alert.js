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
