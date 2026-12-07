(function (global) {
  'use strict';

  function hidePageLoader() {
    const el = document.getElementById('ox-page-loader');
    if (el && !el.classList.contains('done')) {
      el.classList.add('done');
      setTimeout(() => { try { el.remove(); } catch (_) {} }, 260);
    }
  }
  global.hidePageLoader = hidePageLoader;
  setTimeout(hidePageLoader, 1600);
})(window);

/* === OryvexVPN OxAlert v91 — Guaranteed Smooth IN & Web-Animations OUT === */
(function initOxAlertFallback(global) {
  if (global.__OX_REACT_TSX_READY__ || global.__OX_ALERT_V91_READY__) return;
  global.__OX_ALERT_V91_READY__ = true;

  var SVG_NS = "http://www.w3.org/2000/svg";
  var SVG_TAGS = { svg: 1, path: 1, circle: 1, line: 1, polyline: 1, rect: 1, g: 1 };

  function h(type, props) {
    var children = [];
    for (var i = 2; i < arguments.length; i++) {
      var c = arguments[i];
      if (Array.isArray(c)) {
        for (var j = 0; j < c.length; j++) if (c[j] != null && c[j] !== false) children.push(c[j]);
      } else if (c != null && c !== false) children.push(c);
    }
    return { type: type, props: props || {}, children: children };
  }

  function render(vnode) {
    if (vnode == null || typeof vnode === "boolean") return document.createTextNode("");
    if (typeof vnode === "string" || typeof vnode === "number") return document.createTextNode(String(vnode));
    if (typeof vnode.type === "function") return render(vnode.type(Object.assign({}, vnode.props, { children: vnode.children })));
    var isSvg = !!SVG_TAGS[vnode.type];
    var el = isSvg ? document.createElementNS(SVG_NS, vnode.type) : document.createElement(vnode.type);
    var p = vnode.props || {};
    Object.keys(p).forEach(function (k) {
      var v = p[k];
      if (k === "children" || v == null || v === false) return;
      if (k === "className") { if (isSvg) el.setAttribute("class", String(v)); else el.className = String(v); }
      else if (k === "style" && typeof v === "object") Object.assign(el.style, v);
      else if (k === "ref" && typeof v === "function") v(el);
      else if (k.indexOf("on") === 0 && typeof v === "function") el.addEventListener(k.slice(2).toLowerCase(), v);
      else if (k === "autoFocus" && v) el.setAttribute("data-ox-autofocus", "1");
      else if (v === true) el.setAttribute(k, "");
      else el.setAttribute(k, String(v));
    });
    vnode.children.forEach(function (c) { el.appendChild(render(c)); });
    return el;
  }

  function norm(t) {
    if (t === "error" || t === "danger") return "danger";
    if (t === "warning" || t === "warn") return "warn";
    if (t === "success") return "success";
    return "info";
  }

  function iconSvg(kind, size) {
    var t = norm(kind);
    var s = size || 22;
    var base = { width: s, height: s, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "2.5", "stroke-linecap": "round", "stroke-linejoin": "round", className: "ox-status-svg" };
    if (t === "success") return h("svg", base, h("path", { d: "M5 13l4 4L19 7", className: "ox-icon-draw" }));
    if (t === "danger") return h("svg", base, h("path", { d: "M7 7l10 10", className: "ox-icon-draw" }), h("path", { d: "M17 7L7 17", className: "ox-icon-draw ox-icon-draw-delay" }));
    if (t === "warn") return h("svg", base, h("path", { d: "M12 7v6.5", className: "ox-icon-draw" }), h("circle", { cx: "12", cy: "17.2", r: "1.25", fill: "currentColor", stroke: "none" }));
    return h("svg", base, h("circle", { cx: "12", cy: "7.2", r: "1.25", fill: "currentColor", stroke: "none" }), h("path", { d: "M12 11v6.5", className: "ox-icon-draw" }));
  }

  function closeSvg(size) {
    return h("svg", { width: size || 15, height: size || 15, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": "2.25", "stroke-linecap": "round", "stroke-linejoin": "round" }, h("path", { d: "M18 6L6 18M6 6l12 12" }));
  }

  var activeCtrl = null;
  function fire(opts) {
    opts = opts || {};
    if (activeCtrl) activeCtrl.forceClose(false);
    return new Promise(function (resolve) {
      var t = norm(opts.type);
      var settled = false, closing = false, timerId = null, boxEl = null;
      function cleanup(res) {
        if (settled) return;
        settled = true;
        if (el.parentNode) el.parentNode.removeChild(el);
        if (activeCtrl && activeCtrl.el === el) activeCtrl = null;
        resolve(Boolean(res));
      }
      function dismiss(res) {
        if (closing || settled) return;
        closing = true;
        if (timerId) { clearTimeout(timerId); timerId = null; }
        document.removeEventListener("keydown", onKey, true);
        el.style.pointerEvents = "none";
        el.setAttribute("data-phase", "out");
        if (boxEl) boxEl.setAttribute("data-phase", "out");
        if (typeof el.animate === "function") {
          try {
            el.animate([{ opacity: 1 }, { opacity: 0 }], {
              duration: 380,
              easing: "cubic-bezier(0.22, 1, 0.36, 1)",
              fill: "forwards"
            });
          } catch (_) {}
        }
        if (boxEl && typeof boxEl.animate === "function") {
          try {
            boxEl.animate([
              { opacity: 1, transform: "scale(1)" },
              { opacity: 0, transform: "scale(0.90)" }
            ], {
              duration: 360,
              easing: "cubic-bezier(0.22, 1, 0.36, 1)",
              fill: "forwards"
            });
          } catch (_) {}
        }
        setTimeout(function () { cleanup(res); }, 400);
      }
      function forceClose(res) {
        if (settled) return;
        closing = true;
        if (timerId) { clearTimeout(timerId); timerId = null; }
        document.removeEventListener("keydown", onKey, true);
        cleanup(res);
      }
      function onKey(e) {
        if (e.key === "Escape") { e.preventDefault(); dismiss(false); }
        else if (e.key === "Enter" && ((document.activeElement && document.activeElement.tagName) || "") !== "BUTTON") { e.preventDefault(); dismiss(true); }
      }
      var el = render(h("div", {
        className: "ox-swal-backdrop", "data-phase": "enter", "data-type": t, role: "dialog", "aria-modal": "true",
        onClick: function (e) { if (e.target === e.currentTarget && opts.allowOutsideClick !== false) dismiss(false); }
      },
        h("div", { className: "ox-swal-box", "data-phase": "enter", "data-type": t, ref: function (n) { boxEl = n; } },
          h("div", { className: "ox-swal-bar ox-swal-bar-" + t }),
          h("button", { type: "button", className: "ox-swal-close", "aria-label": "Close", onClick: function () { dismiss(false); } }, closeSvg(15)),
          h("div", { className: "ox-swal-head" },
            h("div", { className: "ox-swal-ring ox-swal-ring-" + t }, iconSvg(t, 23)),
            h("div", { className: "ox-swal-copy" },
              h("h3", { className: "ox-swal-title" }, opts.title || "Notice"),
              opts.text ? h("p", { className: "ox-swal-text" }, opts.text) : null
            )
          ),
          h("div", { className: "ox-swal-actions" },
            opts.showCancel ? h("button", { type: "button", className: "ox-swal-btn ox-swal-btn-cancel", onClick: function () { dismiss(false); } }, opts.cancelText || "Cancel") : null,
            h("button", { type: "button", autoFocus: true, className: "ox-swal-btn ox-swal-btn-confirm ox-swal-btn-" + t, onClick: function () { dismiss(true); } }, opts.confirmText || "OK")
          )
        )
      ));
      activeCtrl = { el: el, dismiss: dismiss, forceClose: forceClose };
      document.body.appendChild(el);
      void el.offsetWidth;
      document.addEventListener("keydown", onKey, true);
      requestAnimationFrame(function () {
        requestAnimationFrame(function () {
          if (!closing) {
            el.setAttribute("data-phase", "in");
            if (boxEl) boxEl.setAttribute("data-phase", "in");
            el.querySelectorAll(".ox-icon-draw").forEach(function (n) { n.classList.add("ox-icon-drawn"); });
            var b = el.querySelector("[data-ox-autofocus]");
            if (b) try { b.focus({ preventScroll: true }); } catch (_) {}
          }
        });
      });
      if (opts.timer && Number(opts.timer) > 0) timerId = setTimeout(function () { dismiss(true); }, Number(opts.timer));
    });
  }

  var toastRoot = null;
  function getToastRoot() {
    if (toastRoot && document.body.contains(toastRoot)) return toastRoot;
    toastRoot = document.getElementById("ox-toast-root");
    if (!toastRoot) {
      toastRoot = render(h("div", { id: "ox-toast-root", className: "ox-toast-stack", "aria-live": "polite" }));
      document.body.appendChild(toastRoot);
    }
    return toastRoot;
  }

  function toast(title, type, opts) {
    opts = opts || {};
    var t = norm(type || "info");
    var msgText = String(title || "");
    var duration = Number(opts.duration) > 0 ? Number(opts.duration) : 3400;
    var root = getToastRoot();
    for (var i = 0; i < root.children.length; i++) {
      var existing = root.children[i];
      if (existing && !existing.__oxClosed && existing.__oxKey === (t + "|" + msgText) && existing.__oxRefresh) {
        existing.__oxRefresh(duration);
        return { close: existing.__oxDismiss || function () {} };
      }
    }
    var active = [];
    for (var j = 0; j < root.children.length; j++) {
      var node = root.children[j];
      if (node && !node.__oxClosed) active.push(node);
    }
    while (active.length >= 3) {
      var victim = active.shift();
      if (victim && victim.__oxDismiss) victim.__oxDismiss();
    }
    while (root.children.length >= 6) {
      var oldestDom = root.firstElementChild;
      if (oldestDom) root.removeChild(oldestDom);
      else break;
    }
    var remaining = duration, startedAt = Date.now(), timer = null, closed = false, progEl = null;
    function dismiss() {
      if (closed) return;
      closed = true;
      wrapEl.__oxClosed = true;
      if (timer) { clearTimeout(timer); timer = null; }
      itemEl.style.pointerEvents = "none";
      wrapEl.setAttribute("data-phase", "out");
      itemEl.setAttribute("data-phase", "out");
      if (itemEl && typeof itemEl.animate === "function") {
        try {
          itemEl.animate([
            { opacity: 1, transform: "scale(1)" },
            { opacity: 0, transform: "scale(0.90)" }
          ], {
            duration: 360,
            easing: "cubic-bezier(0.22, 1, 0.36, 1)",
            fill: "forwards"
          });
        } catch (_) {}
      }
      if (wrapEl && typeof wrapEl.animate === "function") {
        try {
          wrapEl.animate([{ opacity: 1 }, { opacity: 0 }], {
            duration: 380,
            easing: "cubic-bezier(0.22, 1, 0.36, 1)",
            fill: "forwards"
          });
        } catch (_) {}
      }
      setTimeout(function () { if (wrapEl.parentNode) wrapEl.parentNode.removeChild(wrapEl); }, 400);
    }
    function start() {
      if (closed) return;
      if (timer) { clearTimeout(timer); timer = null; }
      startedAt = Date.now();
      timer = setTimeout(dismiss, remaining);
      if (progEl) { progEl.style.transition = "transform " + remaining + "ms linear"; progEl.style.transform = "scaleX(0)"; }
    }
    function refresh(newDuration) {
      if (closed) return;
      if (timer) { clearTimeout(timer); timer = null; }
      remaining = newDuration || duration;
      if (progEl) {
        progEl.style.transition = "none";
        progEl.style.transform = "scaleX(1)";
        void progEl.offsetWidth;
      }
      start();
    }
    function pause() {
      if (closed || !timer) return;
      clearTimeout(timer); timer = null;
      remaining = Math.max(250, remaining - (Date.now() - startedAt));
      if (progEl) { progEl.style.transition = "none"; progEl.style.transform = "scaleX(" + Math.max(0, Math.min(1, remaining / duration)) + ")"; }
    }
    var itemEl = null;
    var wrapEl = render(h("div", { className: "ox-toast-wrap", "data-phase": "enter" },
      h("div", { className: "ox-toast-clip" },
        h("div", {
          className: "ox-toast-item ox-toast-" + t, "data-phase": "enter", role: "status",
          ref: function (n) { itemEl = n; }, onMouseenter: pause, onMouseleave: start
        },
          h("span", { className: "ox-toast-icon ox-toast-icon-" + t }, iconSvg(t, 15)),
          h("span", { className: "ox-toast-msg" }, String(title || "")),
          h("button", { type: "button", className: "ox-toast-x", "aria-label": "Dismiss", onClick: dismiss }, closeSvg(14)),
          h("div", { className: "ox-toast-prog-track" }, h("div", { className: "ox-toast-prog-fill ox-toast-prog-" + t, ref: function (n) { progEl = n; } }))
        )
      )
    ));
    wrapEl.__oxDismiss = dismiss;
    wrapEl.__oxRefresh = refresh;
    wrapEl.__oxKey = t + "|" + msgText;
    wrapEl.__oxClosed = false;
    root.appendChild(wrapEl);
    void wrapEl.offsetWidth;
    requestAnimationFrame(function () {
      requestAnimationFrame(function () {
        if (!closed) {
          wrapEl.setAttribute("data-phase", "in");
          itemEl.setAttribute("data-phase", "in");
          itemEl.querySelectorAll(".ox-icon-draw").forEach(function (n) { n.classList.add("ox-icon-drawn"); });
          start();
        }
      });
    });
    return { close: dismiss };
  }

  global.OxAlert = {
    fire: fire,
    confirm: function (o) { return fire(Object.assign({ showCancel: true }, o || {})); },
    toast: toast,
    close: function () { if (activeCtrl) activeCtrl.dismiss(false); }
  };
})(window);


(function () {
  'use strict';

  const RTL_RE = /[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/;
  const isRtl = (t) => RTL_RE.test(t || '');
  const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const fmtDate = (ts) => (ts ? new Date(ts * 1000).toLocaleString() : '');
  const fmtBytes = (b) => (!b || b <= 0 ? '' : (b / (1024 * 1024)).toFixed(1) + ' MB');

  const SVG = {
    lock: '<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>',
    eye: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z"/><circle cx="12" cy="12" r="3"/></svg>',
    eyeOff: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17.94 17.94A10.07 10.07 0 0 1 12 20c-7 0-11-8-11-8a18.45 18.45 0 0 1 5.06-5.94M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a18.5 18.5 0 0 1-2.16 3.19m-6.72-1.07a3 3 0 1 1-4.24-4.24"/><line x1="1" y1="1" x2="23" y2="23"/></svg>',
    sun: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
    moon: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    ext: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/></svg>',
    logout: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><polyline points="16 17 21 12 16 7"/><line x1="21" y1="12" x2="9" y2="12"/></svg>',
    grid: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/></svg>',
    type: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 7 4 4 20 4 20 7"/><line x1="9" y1="20" x2="15" y2="20"/><line x1="12" y1="4" x2="12" y2="20"/></svg>',
    user: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>',
    bell: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>',
    help: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    dl: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>',
    tag: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><circle cx="7" cy="7" r="1.5"/></svg>',
    copy: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    key: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="7.5" cy="15.5" r="5.5"/><path d="m21 2-9.6 9.6"/><path d="m15.5 7.5 3 3L22 7l-3-3"/></svg>',
    check: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#34C759" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
  };

  let cachedAdm = null;
  try {
    const raw = sessionStorage.getItem('oryvex-adm-cache');
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && parsed.ts && Date.now() - parsed.ts < 300000 && parsed.data) {
        cachedAdm = parsed.data;
      }
    }
  } catch (_) {}

  const state = {
    dark: !document.documentElement.classList.contains('light'),
    loading: false,
    authed: Boolean(cachedAdm),
    meta: cachedAdm ? { dbConfigured: true, tokenConfigured: true, passwordConfigured: true } : {},
    tab: (document.body && document.body.dataset.adminPage) || 'overview',
    settings: (cachedAdm && cachedAdm.settings) || {},
    notices: (cachedAdm && cachedAdm.notices) || [],
    changelogs: (cachedAdm && cachedAdm.changelogs) || [],
    bypassServices: (cachedAdm && cachedAdm.bypassServices) || [],
    faqs: (cachedAdm && cachedAdm.faqs) || [],
    logs: (cachedAdm && cachedAdm.logs) || [],
    system: (cachedAdm && cachedAdm.system) || { tokenConfigured: false, tokenSource: 'none', tokenMask: '', repo: 'TernuxPJ/OryvexVPN', branch: 'main', cacheTtl: 60, hideSourceZip: true, hideSha256: true },
    release: (cachedAdm && cachedAdm.release) || { tag: '', assets: [] },
    error: '',
  };

  async function withBusy(btn, label, fn) {
    if (!btn) return await fn();
    if (btn.disabled) return;
    const origHtml = btn.innerHTML;
    btn.disabled = true;
    btn.classList.add('is-busy');
    btn.innerHTML = `<span class="ox-spinner-sm" aria-hidden="true"></span><span>${esc(label)}</span>`;
    try {
      return await fn();
    } finally {
      if (btn.isConnected) {
        btn.disabled = false;
        btn.classList.remove('is-busy');
        btn.innerHTML = origHtml;
      }
    }
  }

  function showToast(msg, type) {
    if (window.OxAlert && window.OxAlert.toast) { window.OxAlert.toast(msg, type || 'success'); return; }
  }
  function renderAdminFooter() {
    return '<div class="footer-wrap"><footer class="site-footer site-footer-compact"><div class="wrap"><div class="foot-bottom" style="padding-top:0;border-top:0"><span class="mono">OryvexVPN Admin Console · Created by <span class="creator-by">Muvixo</span></span><div class="foot-links"><a href="https://oryvex.top" target="_blank" rel="noreferrer">Public Site</a><a href="https://oryvex.top/downloads" target="_blank" rel="noreferrer">Downloads</a><a href="https://oryvex.top/changelog" target="_blank" rel="noreferrer">Changelog</a></div></div></div></footer></div>';
  }

  async function copyText(text, msg) {
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) await navigator.clipboard.writeText(text);
      else { const ta = document.createElement('textarea'); ta.value = text; document.body.appendChild(ta); ta.select(); document.execCommand('copy'); document.body.removeChild(ta); }
      showToast(msg || 'Copied');
    } catch (_) { showToast('Copy unavailable'); }
  }

  function toggleThemeAnimated(triggerEl) {
    const apply = () => {
      state.dark = !state.dark;
      document.documentElement.classList.toggle('light', !state.dark);
      try { localStorage.setItem('oryvex-site-theme', state.dark ? 'dark' : 'light'); } catch (_) {}
    };
    const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (!reduced && typeof document.startViewTransition === 'function') {
      const rect = triggerEl ? triggerEl.getBoundingClientRect() : null;
      const x = rect ? rect.left + rect.width / 2 : window.innerWidth - 40;
      const y = rect ? rect.top + rect.height / 2 : 40;
      const endRadius = Math.hypot(Math.max(x, window.innerWidth - x), Math.max(y, window.innerHeight - y));
      const vt = document.startViewTransition(() => apply());
      vt.ready.then(() => {
        document.documentElement.animate(
          { clipPath: [`circle(0px at ${x}px ${y}px)`, `circle(${endRadius}px at ${x}px ${y}px)`] },
          { duration: 460, easing: 'cubic-bezier(0.22, 1, 0.36, 1)', pseudoElement: '::view-transition-new(root)' }
        );
      }).catch(() => {});
    } else {
      document.documentElement.classList.add('theme-animating');
      apply();
      setTimeout(() => document.documentElement.classList.remove('theme-animating'), 350);
    }
  }

  async function api(path, opts = {}) {
    const res = await fetch(path, {
      credentials: 'same-origin',
      headers: { 'Content-Type': 'application/json', ...(opts.headers || {}) },
      ...opts,
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || `HTTP ${res.status}`);
    return data;
  }

  function renderTopbar(authed) {
    return `
      <div class="topbar-wrap">
        <header class="topbar">
          <div class="nav-row">
            <div class="brand-group">
              <div class="brand">
                <img class="brand-icon" src="/assets/icons/icon-256.png" alt="OryvexVPN">
                <span class="brand-name">OryvexVPN</span>
              </div>
              <span class="ver-pill">Admin Console</span>
            </div>
            <div class="nav-actions">
              <button class="theme-switch" id="adm-theme" aria-label="Toggle theme">
                <span class="theme-ic theme-ic-sun">${SVG.sun}</span>
                <span class="theme-ic theme-ic-moon">${SVG.moon}</span>
              </button>
              <a class="btn btn-sm" href="https://oryvex.top" target="_blank" rel="noreferrer">${SVG.ext} <span class="adm-btn-lbl">Open Site</span></a>
              ${authed ? `<button class="btn btn-sm" id="btn-logout">${SVG.logout} <span class="adm-btn-lbl">Sign Out</span></button>` : ''}
            </div>
          </div>
        </header>
      </div>`;
  }

  function bindHeader() {
    const tBtn = document.getElementById('adm-theme');
    if (tBtn) tBtn.addEventListener('click', () => toggleThemeAnimated(tBtn));
    const loBtn = document.getElementById('btn-logout');
    if (loBtn) loBtn.addEventListener('click', async () => {
      const ok = window.OxAlert ? await window.OxAlert.confirm({ type: 'warn', title: 'Sign out of Admin Console?', text: 'You will need your password to sign back in.', confirmText: 'Sign Out' }) : true;
      if (!ok) return;
      await withBusy(loBtn, 'Signing out...', async () => {
        await api('/api/admin/logout', { method: 'POST' });
        state.authed = false;
        showToast('Signed out', 'info');
        render();
      });
    });
  }

  function switchTab(next) {
    if (next === state.tab) return;
    state.tab = next;
    try { const prefix = location.pathname.startsWith('/admin') ? '/admin' : ''; history.pushState({}, '', next === 'overview' ? (prefix || '/') : (prefix + '/' + next)); } catch (_) {}
    document.querySelectorAll('[data-adm-tab]').forEach((x) => x.classList.toggle('active', x.getAttribute('data-adm-tab') === next));
    const stage = document.getElementById('adm-stage');
    if (stage) {
      stage.classList.remove('scale-in');
      stage.classList.add('scale-out');
      setTimeout(() => {
        stage.innerHTML = renderPanelBody();
        stage.classList.remove('scale-out');
        void stage.offsetWidth;
        stage.classList.add('scale-in');
        bindFormHandlers();
      }, 160);
    }
  }

  async function loadAll() {
    try {
      // Check auth + D1 state without waiting for GitHub /api/release
      const [meRes, stRes] = await Promise.allSettled([
        api('/api/admin/me'),
        api('/api/admin/state'),
      ]);
      if (meRes.status === 'fulfilled') {
        state.meta = meRes.value;
        state.authed = Boolean(meRes.value.authenticated);
      } else {
        state.authed = false;
      }
      if (!state.authed) {
        try { sessionStorage.removeItem('oryvex-adm-cache'); } catch (_) {}
        renderLogin();
        return;
      }
      if (stRes.status === 'fulfilled' && stRes.value) {
        state.settings = stRes.value.settings || {};
        state.notices = stRes.value.notices || [];
        state.changelogs = stRes.value.changelogs || [];
        state.bypassServices = stRes.value.bypassServices || [];
        state.faqs = stRes.value.faqs || [];
        state.logs = stRes.value.logs || [];
        if (stRes.value.system) state.system = stRes.value.system;
      }
      try {
        sessionStorage.setItem('oryvex-adm-cache', JSON.stringify({
          ts: Date.now(),
          data: { settings: state.settings, notices: state.notices, changelogs: state.changelogs, bypassServices: state.bypassServices, faqs: state.faqs, logs: state.logs, release: state.release },
        }));
      } catch (_) {}
      render();

      // Hydrate release info silently in background so GitHub never blocks Admin UI
      fetch('/api/release').then((r) => (r.ok ? r.json() : null)).then((rel) => {
        if (rel && rel.tag) {
          state.release = rel; const dlBadge = document.querySelector('[data-cnt-id="downloads"]'); if (dlBadge) dlBadge.textContent = String((rel.assets || []).length);
          try {
            sessionStorage.setItem('oryvex-adm-cache', JSON.stringify({
              ts: Date.now(),
              data: { settings: state.settings, notices: state.notices, changelogs: state.changelogs, bypassServices: state.bypassServices, faqs: state.faqs, logs: state.logs, release: state.release },
            }));
          } catch (_) {}
          if (state.tab === 'overview' || state.tab === 'downloads') {
            const stage = document.getElementById('adm-stage');
            if (stage) { stage.innerHTML = renderPanelBody(); bindFormHandlers(); }
          }
        }
      }).catch(() => {});
    } catch (err) {
      state.error = err.message;
      render();
    }
  }

  function renderLogin() {
    const root = document.getElementById('admin-root');
    root.innerHTML = `
      ${renderTopbar(false)}
      <div class="adm-login-wrap">
        <div class="card adm-login scale-in">
          <div class="adm-badge-icon">${SVG.lock}</div>
          <h1 style="font-size:26px;margin:0 0 8px">Welcome back</h1>
          <p style="font-size:14px;color:var(--muted);margin:0 0 24px">Sign in to manage OryvexVPN content, live notices, maintenance mode, and FAQs.</p>
          ${!state.meta.passwordConfigured ? '<div class="err-pill">Admin password is not configured on this Worker yet.</div>' : ''}
          ${state.error ? `<div class="err-pill">${esc(state.error)}</div>` : ''}
          <form id="login-form">
            <div class="field">
              <label for="adm-pass">Password</label>
              <div class="pass-wrap">
                <input id="adm-pass" type="password" autocomplete="current-password" placeholder="Enter your admin password" required>
                <button type="button" class="icon-btn pass-eye" id="btn-eye" aria-label="Show password">${SVG.eye}</button>
              </div>
            </div>
            <button class="btn btn-primary btn-lg" style="width:100%" type="submit">Sign In to Console</button>
          </form>
        </div>
      </div>${renderAdminFooter()}`;
    bindHeader();
    if (window.hidePageLoader) window.hidePageLoader();

    const eyeBtn = document.getElementById('btn-eye');
    const passInput = document.getElementById('adm-pass');
    if (eyeBtn && passInput) {
      eyeBtn.addEventListener('click', () => {
        const show = passInput.type === 'password';
        passInput.type = show ? 'text' : 'password';
        eyeBtn.innerHTML = show ? SVG.eyeOff : SVG.eye;
      });
    }
    const form = document.getElementById('login-form');
    if (form) form.addEventListener('submit', async (e) => {
      e.preventDefault();
      const submitBtn = form.querySelector('button[type="submit"]');
      state.error = '';
      await withBusy(submitBtn, 'Logging in...', async () => {
        showToast('Logging in...', 'info');
        try {
          await api('/api/admin/login', { method: 'POST', body: JSON.stringify({ password: passInput.value }) });
          showToast('Signed in successfully', 'success');
          await loadAll();
        } catch (err) {
          state.error = err.message || 'Sign in failed';
          showToast(state.error, 'danger');
          renderLogin();
        }
      });
    });
  }

  function switchBox(name, label, checked) {
    return `
      <label class="toggle-row">
        <span style="font-size:13.5px;font-weight:600">${label}</span>
        <span class="ox-switch">
          <input type="checkbox" name="${name}" ${checked ? 'checked' : ''}>
          <span class="ox-slider"></span>
        </span>
      </label>`;
  }

  function renderPanelBody() {
    const s = state.settings;
    if (state.tab === 'overview') {
      return `
        <div class="card sec-card">
          <div class="adm-hero-bar" style="margin-bottom:0">
            <div>
              <h2 style="font-size:22px;margin:0 0 4px">Control Center</h2>
              <p style="margin:0;font-size:13.5px;color:var(--muted)">Manage live website texts, announcements, maintenance status, and FAQs from Cloudflare D1.</p>
            </div>
            <div class="adm-quick">
              <a class="btn btn-primary btn-sm" href="${(location.hostname.startsWith('admin.') ? '' : '/admin') + '/notices'}">${SVG.bell} Publish Notice</a>
              <a class="btn btn-sm" href="${(location.hostname.startsWith('admin.') ? '' : '/admin') + '/texts'}">${SVG.type} Edit Texts</a>
              <a class="btn btn-sm" href="${(location.hostname.startsWith('admin.') ? '' : '/admin') + '/settings'}">${SVG.key} System &amp; Token</a>
            </div>
          </div>
        </div>

        <div class="stat-row">
          <div class="kpi-card"><div class="kpi-ic">${SVG.tag}</div><div><div class="kpi-val">${esc(state.release.tag || '—')}</div><div class="kpi-lbl">Active Release</div></div></div>
          <div class="kpi-card"><div class="kpi-ic">${SVG.dl}</div><div><div class="kpi-val">${(state.release.assets || []).length}</div><div class="kpi-lbl">Public Builds</div></div></div>
          <div class="kpi-card"><div class="kpi-ic">${SVG.bell}</div><div><div class="kpi-val">${state.notices.filter((n) => n.enabled).length}</div><div class="kpi-lbl">Active Notices</div></div></div>
          <div class="kpi-card"><div class="kpi-ic">${SVG.help}</div><div><div class="kpi-val">${state.faqs.filter((f) => f.enabled).length}</div><div class="kpi-lbl">Published FAQs</div></div></div>
        </div>

        <div class="grid-2">
          <div class="card">
            <div class="sec-card-head"><div><h3>System Health</h3><p>Live Worker bindings &amp; status</p></div></div>
            <div class="toggle-row" style="cursor:default"><span>Cloudflare D1 Database</span><span class="badge ${state.meta.dbConfigured ? 'badge-success' : 'badge-error'}">${state.meta.dbConfigured ? 'Connected' : 'Not Bound'}</span></div>
            <div class="toggle-row" style="cursor:default"><span>Release Access Token</span><span class="badge ${state.meta.tokenConfigured ? 'badge-success' : 'badge-warn'}">${state.meta.tokenConfigured ? 'Active' : 'Missing'}</span></div>
            <div class="toggle-row" style="cursor:default;margin-bottom:0"><span>Maintenance Banner</span><span class="badge ${s.maintenance_enabled === '1' ? 'badge-warn' : 'badge-success'}">${s.maintenance_enabled === '1' ? 'Active' : 'Off'}</span></div>
          </div>

          <div class="card">
            <div class="sec-card-head"><div><h3>Recent Activity</h3><p>Latest admin changes</p></div></div>
            <div style="max-height:276px;overflow-y:auto;padding-right:4px">
              ${state.logs.length ? state.logs.slice(0, 8).map((l) => `<div class="list-item" style="padding:10px 12px"><div><span class="badge badge-info mono" style="margin-bottom:4px">${esc(l.action)}</span><div style="font-size:12.5px;color:var(--muted)">${esc(l.detail)}</div></div><span class="mono" style="font-size:11px;color:var(--soft);flex-shrink:0">${esc(fmtDate(l.created_at))}</span></div>`).join('') : '<p style="font-size:13px;color:var(--soft);margin:0">No activity recorded yet.</p>'}
            </div>
          </div>
        </div>
        <div class="card sec-card" id="ox-traffic-card" style="margin-top:16px">
          <div class="sec-card-head" style="flex-wrap:wrap;gap:10px">
            <div>
              <h3>Incoming Request IPs (Live Traffic Monitor)</h3>
              <p>Real-time IPs hitting oryvex.top pages &amp; APIs — spot bots/scrapers and block them in one click</p>
            </div>
            <div style="display:flex;flex-wrap:wrap;gap:8px;align-items:center">
              <button type="button" class="btn btn-sm" id="btn-traffic-sort">Sort: Top Hits</button>
              <button type="button" class="btn btn-sm" id="btn-traffic-auto">Auto: Off</button>
              <button type="button" class="btn btn-sm btn-primary" id="btn-traffic-refresh">Refresh</button>
              <button type="button" class="btn btn-sm btn-danger" id="btn-traffic-clear">Clear Stats</button>
            </div>
          </div>

          <div class="stat-row" style="margin-bottom:14px">
            <div class="kpi-card"><div><div class="kpi-val" id="trf-unique">—</div><div class="kpi-lbl">Unique IPs</div></div></div>
            <div class="kpi-card"><div><div class="kpi-val" id="trf-hits">—</div><div class="kpi-lbl">Tracked Hits</div></div></div>
            <div class="kpi-card"><div><div class="kpi-val" id="trf-blocked">—</div><div class="kpi-lbl">Blocked IPs</div></div></div>
          </div>

          <div style="margin-bottom:10px"><input id="trf-search" type="search" placeholder="Filter by IP, country, path, or User-Agent..." style="width:100%;padding:8px 12px;border-radius:10px;border:1px solid var(--border);background:var(--subtle);color:var(--text);font-size:12.5px"></div>
          <form id="traffic-block-form" style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:14px">
            <input id="trf-manual-ip" type="text" placeholder="Enter IP to block (e.g. 1.2.3.4)" style="flex:1;min-width:180px;padding:8px 12px;border-radius:10px;border:1px solid var(--border);background:var(--subtle);color:var(--text);font-family:monospace;font-size:12.5px">
            <input id="trf-manual-reason" type="text" placeholder="Reason (optional)" style="flex:1;min-width:160px;padding:8px 12px;border-radius:10px;border:1px solid var(--border);background:var(--subtle);color:var(--text);font-size:12.5px">
            <button type="submit" class="btn btn-sm btn-danger">Block IP</button>
          </form>

          <div style="overflow-x:auto;max-height:420px;overflow-y:auto;border:1px solid var(--border);border-radius:12px">
            <table style="width:100%;border-collapse:collapse;font-size:12.5px;text-align:left">
              <thead>
                <tr style="border-bottom:1px solid var(--border);background:var(--subtle);color:var(--muted)">
                  <th style="padding:10px 12px">IP Address</th>
                  <th style="padding:10px 12px">Hits</th>
                  <th style="padding:10px 12px">Country / ASN</th>
                  <th style="padding:10px 12px">Last Path</th>
                  <th style="padding:10px 12px">User-Agent</th>
                  <th style="padding:10px 12px">Last Seen</th>
                  <th style="padding:10px 12px;text-align:right">Action</th>
                </tr>
              </thead>
              <tbody id="ox-traffic-tbody">
                <tr><td colspan="7" style="padding:18px;text-align:center;color:var(--soft)">Loading live request IPs...</td></tr>
              </tbody>
            </table>
          </div>
        </div>`;
    }

    if (state.tab === 'texts') {
      const f = (k, label, ph, multi = false) => `
        <div class="field">
          <label for="f-${k}">${label}</label>
          ${multi ? `<textarea id="f-${k}" name="${k}" placeholder="${ph}">${esc(s[k] || '')}</textarea>` : `<input id="f-${k}" name="${k}" type="text" placeholder="${ph}" value="${esc(s[k] || '')}">`}
        </div>`;
      return `
        <form id="settings-form">
          <div class="card sec-card">
            <div class="sec-card-head">
              <div><h3>Hero &amp; Brand Copy</h3><p>Main headline and subtitle shown on the home page</p></div>
              <button class="btn btn-primary btn-sm" type="submit">Save All Changes</button>
            </div>
            ${f('brand_name', 'Brand Name', 'OryvexVPN')}
            <div class="grid-2">
              ${f('hero_title', 'Hero Headline (Line 1)', 'High-speed VPN built for')}
              ${f('hero_accent', 'Hero Accent Headline', 'privacy and freedom.')}
            </div>
            ${f('hero_subtitle', 'Hero Subtitle', 'Describe OryvexVPN in one concise paragraph…', true)}
            <div class="grid-3">
              ${f('trust_1', 'Trust Badge 1', 'Strict no-logs policy')}
              ${f('trust_2', 'Trust Badge 2', '10 built-in protocols')}
              ${f('trust_3', 'Trust Badge 3', 'Direct edge downloads')}
            </div>
          </div>

          <div class="card sec-card">
            <div class="sec-card-head"><div><h3>About Our Site Section</h3><p>Mission and edge platform highlights shown on the Home page</p></div></div>
            <div class="grid-2">
              ${f('about_eyebrow', 'About Eyebrow', 'About Our Platform')}
              ${f('about_title', 'About Heading', 'Built for resilient, independent access')}
            </div>
            ${f('about_subtitle', 'About Subtitle', 'Explain your platform mission…', true)}
            <div class="grid-3">
              ${f('about_card1_title', 'Card 1 Title', 'Global Edge Delivery')}
              ${f('about_card2_title', 'Card 2 Title', 'Privacy-First Architecture')}
              ${f('about_card3_title', 'Card 3 Title', 'Continuous Protocol Evolution')}
            </div>
            <div class="grid-3">
              ${f('about_card1_desc', 'Card 1 Text', 'Card 1 details…', true)}
              ${f('about_card2_desc', 'Card 2 Text', 'Card 2 details…', true)}
              ${f('about_card3_desc', 'Card 3 Text', 'Card 3 details…', true)}
            </div>
          </div>

          <div class="card sec-card">
            <div class="sec-card-head"><div><h3>Closing Banner &amp; Footer</h3><p>Bottom download callout and footer subtitle</p></div></div>
            <div class="grid-2">
              ${f('cta_title', 'Closing Banner Title', 'Take back your privacy today')}
              ${f('footer_tagline', 'Footer Tagline', 'Private multi-route VPN for Windows & Android')}
            </div>
            ${f('cta_subtitle', 'Closing Banner Subtitle', 'Short closing call-to-action subtitle…')}
            <div style="text-align:right;margin-top:8px"><button class="btn btn-primary" type="submit">Save All Site Texts</button></div>
          </div>
        </form>`;
    }

    if (state.tab === 'creator') {
      return `
        <form id="creator-form">
          <div class="card sec-card">
            <div class="sec-card-head">
              <div><h3>Creator Spotlight</h3><p>Displayed on the Home page and footer credit (no email shown)</p></div>
              <button class="btn btn-primary btn-sm" type="submit">Save Settings</button>
            </div>
            <div class="grid-2">
              <div class="field"><label>Creator Name</label><input name="creator_name" placeholder="Muvixo" value="${esc(s.creator_name || 'Muvixo')}"></div>
              <div class="field"><label>Role Badge</label><input name="creator_badge" placeholder="Creator & Lead Developer" value="${esc(s.creator_badge || 'Creator & Lead Developer')}"></div>
            </div>
            <div class="field"><label>Creator Bio</label><textarea name="creator_bio" placeholder="Short bio displayed in the Creator card…">${esc(s.creator_bio || '')}</textarea></div>
            <div class="field"><label>Skill Chips (comma-separated)</label><input name="creator_chips" placeholder="Multi-Route Core, Windows & Android, Cloudflare Edge" value="${esc(s.creator_chips || '')}"></div>
          </div>

          <div class="card sec-card">
            <div class="sec-card-head"><div><h3>Section Visibility</h3><p>Show or hide sections across the site instantly</p></div></div>
            ${switchBox('show_about', 'Show About Our Site Section', s.show_about !== '0')}
            ${switchBox('show_steps', 'Show 3-Step Quick Start Section', s.show_steps !== '0')}
            ${switchBox('show_creator', 'Show Creator Spotlight Section', s.show_creator !== '0')}
            ${switchBox('show_faq', 'Show FAQ Accordion Section', s.show_faq !== '0')}
            ${switchBox('show_marquee', 'Show Country Flag Marquee', s.show_marquee !== '0')}
            <div style="text-align:right;margin-top:12px"><button class="btn btn-primary" type="submit">Save Creator &amp; Visibility</button></div>
          </div>
        </form>`;
    }

    if (state.tab === 'notices') {
      return `
        <form id="maint-form" class="card sec-card">
          <div class="sec-card-head">
            <div><h3>Maintenance Mode Banner</h3><p>Overrides site maintenance state immediately across all pages</p></div>
            <button class="btn btn-primary btn-sm" type="submit">Save Maintenance</button>
          </div>
          ${switchBox('maintenance_enabled', 'Enable Site Maintenance Banner', s.maintenance_enabled === '1')}
          <div class="field"><label>Banner Title (EN or Persian RTL)</label><input name="maintenance_title" placeholder="e.g. Scheduled Maintenance" value="${esc(s.maintenance_title || '')}"></div>
          <div class="field"><label>Banner Message</label><textarea name="maintenance_message" placeholder="We are upgrading servers and will return shortly…">${esc(s.maintenance_message || '')}</textarea></div>
        </form>

        <form id="notice-create-form" class="card sec-card">
          <div class="sec-card-head"><div><h3>Publish Live Notice</h3><p>Auto-detects Persian RTL and English LTR badges</p></div></div>
          <div id="notice-live-preview" class="preview-box" style="display:none"></div>
          <div class="grid-2">
            <div class="field"><label>Severity</label><select id="np-type" name="type"><option value="info">Info</option><option value="success">Success</option><option value="warn">Warning</option><option value="error">Alert</option></select></div>
            <div class="field"><label>Notice Title</label><input id="np-title" name="title" required placeholder="e.g. New v1.1.53 Release Available"></div>
          </div>
          <div class="field"><label>Notice Body</label><textarea id="np-body" name="body" placeholder="Write announcement details in English or Persian…"></textarea></div>
          <button class="btn btn-primary btn-sm" type="submit">Publish Notice</button>
        </form>

        <div class="card">
          <div class="sec-card-head"><div><h3>Active Database Notices (${state.notices.length})</h3><p>Manage notices stored in Cloudflare D1</p></div></div>
          ${state.notices.length ? state.notices.map((n) => `
            <div class="list-item">
              <div class="${isRtl(n.title + ' ' + n.body) ? 'rtl-text' : ''}" dir="${isRtl(n.title + ' ' + n.body) ? 'rtl' : 'ltr'}">
                <div style="display:flex;align-items:center;gap:8px;margin-bottom:4px">
                  <span class="badge badge-${esc(n.type)}">${esc(n.type)}</span>
                  <strong>${esc(n.title)}</strong>
                </div>
                <div style="font-size:13px;color:var(--muted)">${esc(n.body)}</div>
              </div>
              <button class="btn btn-sm" data-del-notice="${n.id}" style="color:var(--red);flex-shrink:0">Delete</button>
            </div>`).join('') : '<p style="font-size:13px;color:var(--soft);margin:0">No custom notices published yet.</p>'}
        </div>`;
    }

    if (state.tab === 'changelogs') {
      return `
        <form id="chg-create-form" class="card sec-card">
          <div class="sec-card-head"><div><h3>Add / Update Release Changelog</h3><p>Publishes live to both /changelog and the app's /changelogs/changelog.txt</p></div></div>
          <div class="grid-3">
            <div class="field"><label>Version</label><input name="version" required placeholder="e.g. 1.1.54"></div>
            <div class="field"><label>Release Date</label><input name="release_date" placeholder="e.g. 2026-11-21"></div>
            <div class="field"><label>Title</label><input name="title" placeholder="Release 1.1.54"></div>
          </div>
          <div class="field"><label>Changes (one per line: + Added, * Improved, - Fixed)</label><textarea name="items_text" required style="min-height:130px" placeholder="+ Added new feature&#10;* Improved speed&#10;- Fixed bug"></textarea></div>
          <button class="btn btn-primary btn-sm" type="submit">Save Changelog</button>
        </form>
        <div class="card">
          <div class="sec-card-head"><div><h3>Published Changelogs (${state.changelogs.length})</h3><p>Stored in Cloudflare D1</p></div></div>
          ${state.changelogs.length ? state.changelogs.map((c) => `
            <div class="list-item">
              <div>
                <div style="display:flex;align-items:center;gap:8px;margin-bottom:4px">
                  <span class="badge badge-info mono">v${esc(c.version)}</span>
                  <strong>${esc(c.title || 'Release ' + c.version)}</strong>
                  <span class="mono" style="font-size:11.5px;color:var(--soft)">${esc(c.release_date || '')}</span>
                </div>
                <pre class="mono" style="margin:6px 0 0;font-size:12px;color:var(--muted);white-space:pre-wrap">${esc(c.items_text)}</pre>
              </div>
              <button class="btn btn-sm" data-del-chg="${c.id}" style="color:var(--red);flex-shrink:0">Delete</button>
            </div>`).join('') : '<p style="font-size:13px;color:var(--soft);margin:0">No changelogs yet.</p>'}
        </div>`;
    }

    if (state.tab === 'bypass') {
      const routeOpts = ['Auto', 'WireGuard', 'MASQUE', 'MASQUE2', 'Gool', 'Bypass', 'Fox', 'Towix'];
      return `
        <form id="byp-create-form" class="card sec-card">
          <div class="sec-card-head"><div><h3>Add Bypass List Service</h3><p>Publishes live to both /bypass and the app's /bypasslist/&lt;Route&gt;/bypass.txt</p></div></div>
          <div class="grid-2">
            <div class="field"><label>Route</label><select name="route">${routeOpts.map((r) => `<option value="${r}">${r}</option>`).join('')}</select></div>
            <div class="field"><label>Service Name</label><input name="name" required placeholder="e.g. YouTube, Telegram, Discord"></div>
          </div>
          <div class="field"><label>Description</label><input name="description" required placeholder="e.g. Full access: Site, App and media"></div>
          <button class="btn btn-primary btn-sm" type="submit">Add Service</button>
        </form>
        <div class="card">
          <div class="sec-card-head"><div><h3>Bypass List Services (${state.bypassServices.length})</h3><p>All routes synced from D1</p></div></div>
          <div style="max-height:460px;overflow-y:auto">
            ${state.bypassServices.length ? state.bypassServices.map((b) => `
              <div class="list-item" style="padding:10px 14px">
                <div>
                  <div style="display:flex;align-items:center;gap:8px">
                    <span class="badge badge-info mono">${esc(b.route)}</span>
                    <strong style="font-size:13.5px">${esc(b.name)}</strong>
                  </div>
                  <div style="font-size:12.5px;color:var(--muted);margin-top:3px">${esc(b.description)}</div>
                </div>
                <button class="btn btn-sm" data-del-byp="${b.id}" style="color:var(--red);flex-shrink:0">Delete</button>
              </div>`).join('') : '<p style="font-size:13px;color:var(--soft);margin:0">No bypass services yet.</p>'}
          </div>
        </div>`;
    }

    if (state.tab === 'faqs') {
      return `
        <form id="faq-create-form" class="card sec-card">
          <div class="sec-card-head"><div><h3>Add FAQ Entry</h3><p>Published immediately on the Home page FAQ accordion</p></div></div>
          <div class="field"><label>Question</label><input name="question" required placeholder="e.g. How do I update OryvexVPN on Android?"></div>
          <div class="field"><label>Answer</label><textarea name="answer" required placeholder="Write a clear, helpful answer…"></textarea></div>
          <button class="btn btn-primary btn-sm" type="submit">Add FAQ</button>
        </form>
        <div class="card">
          <div class="sec-card-head"><div><h3>Published FAQs (${state.faqs.length})</h3><p>Click Delete to remove an item</p></div></div>
          ${state.faqs.length ? state.faqs.map((f) => `
            <div class="list-item">
              <div>
                <strong style="font-size:14px">${esc(f.question)}</strong>
                <div style="font-size:13px;color:var(--muted);margin-top:4px">${esc(f.answer)}</div>
              </div>
              <button class="btn btn-sm" data-del-faq="${f.id}" style="color:var(--red);flex-shrink:0">Delete</button>
            </div>`).join('') : '<p style="font-size:13px;color:var(--soft);margin:0">No FAQs added yet.</p>'}
        </div>`;
    }

    if (state.tab === 'settings') {
      const sys = state.system || {};
      const srcLabel = sys.tokenSource === 'db' ? 'Active (Admin D1)' : (sys.tokenSource === 'secret' ? 'Active (Wrangler Secret)' : 'Not Configured');
      const srcBadge = sys.tokenConfigured ? 'badge-success' : 'badge-warn';
      return `
        <form id="system-form">
          <div class="card sec-card">
            <div class="sec-card-head">
              <div>
                <h3>GitHub Access Token</h3>
                <p>Used by the Worker to fetch releases and stream private binaries from your repository</p>
              </div>
              <span class="badge ${srcBadge}">${srcLabel}</span>
            </div>
            ${sys.tokenMask ? `<div class="preview-box" style="display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap"><span style="font-size:13px;color:var(--muted)">Current token: <strong class="mono" style="color:var(--text)">${esc(sys.tokenMask)}</strong></span><div style="display:flex;gap:8px;flex-wrap:wrap"><button type="button" class="btn btn-sm" id="btn-test-gh">Test Connection</button>${sys.tokenSource === 'db' ? '<button type="button" class="btn btn-sm" id="btn-clear-tok" style="color:var(--red)">Clear DB Token</button>' : ''}</div></div>` : `<div class="preview-box" style="display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap"><span style="font-size:13px;color:var(--muted)">No token configured yet. Paste a fine-grained PAT with <strong>Contents: Read-only</strong> below.</span><button type="button" class="btn btn-sm" id="btn-test-gh">Test Connection</button></div>`}
            <div class="field">
              <label for="sys-token">New GitHub Token (leave blank to keep current)</label>
              <div class="pass-wrap">
                <input id="sys-token" name="github_token" type="password" autocomplete="off" placeholder="github_pat_...">
                <button type="button" class="icon-btn pass-eye" id="btn-sys-eye" aria-label="Show token">${SVG.eye}</button>
              </div>
            </div>
          </div>

          <div class="card sec-card">
            <div class="sec-card-head">
              <div>
                <h3>Repository &amp; Release Engine</h3>
                <p>Configure live GitHub repository, branch, edge cache TTL, and download filters</p>
              </div>
              <button class="btn btn-primary btn-sm" type="submit">Save System Options</button>
            </div>
            <div class="grid-2">
              <div class="field"><label for="sys-repo">GitHub Repository (owner/repo)</label><input id="sys-repo" name="repo" type="text" required value="${esc(sys.repo || 'TernuxPJ/OryvexVPN')}" placeholder="TernuxPJ/OryvexVPN"></div>
              <div class="field"><label for="sys-branch">Default Branch</label><input id="sys-branch" name="branch" type="text" required value="${esc(sys.branch || 'main')}" placeholder="main"></div>
            </div>
            <div class="field"><label for="sys-ttl">Release Cache TTL (seconds, 0-3600)</label><input id="sys-ttl" name="cacheTtl" type="number" min="0" max="3600" value="${esc(String(sys.cacheTtl ?? 60))}"></div>
            ${switchBox('hideSourceZip', 'Hide & Block Source Archives (*source*.zip — returns 403)', sys.hideSourceZip !== false)}
            ${switchBox('hideSha256', 'Hide & Block Checksum Files (.sha256 / SHA256SUMS)', sys.hideSha256 !== false)}
          </div>
        </form>`;
    }

    return `
      <div class="card">
        <div class="sec-card-head"><div><h3>Live Public Downloads (${esc(state.release.tag || 'No release yet')})</h3><p>Source archives and checksums are hidden and blocked (403)</p></div></div>
        ${(state.release.assets || []).map((a) => `
          <div class="asset-row">
            <span class="mono" style="overflow:hidden;text-overflow:ellipsis">${esc(a.name)}</span>
            <div style="display:flex;align-items:center;gap:10px;flex-shrink:0">
              <span class="mono" style="font-size:12px;color:var(--soft)">${fmtBytes(a.size)}</span>
              <button class="icon-btn" style="font-size:12px" data-copy-dl="${esc(a.downloadUrl)}">${SVG.copy} Copy</button>
              <a class="btn btn-primary btn-sm" href="${esc(a.downloadUrl)}">${SVG.dl} Download</a>
            </div>
          </div>`).join('') || '<p style="font-size:13px;color:var(--soft)">No release assets found.</p>'}
      </div>`;
  }

  function render() {
    const root = document.getElementById('admin-root');
    if (!root || state.loading) return;
    if (!state.authed) { renderLogin(); return; }

    const basePrefix = location.hostname.startsWith('admin.') ? '' : '/admin';
    const pageHref = (id) => (id === 'overview' ? (basePrefix || '/') : (basePrefix + '/' + id));
    const tabs = [
      ['overview', SVG.grid, 'Overview', null],
      ['texts', SVG.type, 'Site Texts', null],
      ['creator', SVG.user, 'Creator & Sections', null],
      ['notices', SVG.bell, 'Notices & Maint.', state.notices.length],
      ['changelogs', SVG.tag, 'Changelogs', state.changelogs.length],
      ['bypass', SVG.grid, 'Bypass List', state.bypassServices.length],
      ['faqs', SVG.help, 'FAQ Manager', state.faqs.length],
      ['downloads', SVG.dl, 'Downloads', (state.release.assets || []).length],
      ['settings', SVG.key, 'System & Token', null],
    ];

    root.innerHTML = `
      ${renderTopbar(true)}
      <div class="adm-wrap">
        <div class="adm-grid">
          <aside class="card adm-side">
            <div class="adm-side-lbl">Workspace</div>
            ${tabs.map(([id, ic, label, cnt]) => `<a href="${pageHref(id)}" class="adm-nav-btn ${state.tab === id ? 'active' : ''}"><span class="adm-nav-left">${ic}<span>${label}</span></span>${cnt !== null ? `<span class="adm-count" data-cnt-id="${id}">${cnt}</span>` : ''}</a>`).join('')}
          </aside>
          <section id="adm-stage">${renderPanelBody()}</section>
        </div>
      </div>${renderAdminFooter()}`;

    bindHeader();
    document.querySelectorAll('[data-adm-tab]').forEach((b) => {
      b.addEventListener('click', () => switchTab(b.getAttribute('data-adm-tab')));
    });
    bindFormHandlers();
    if (window.hidePageLoader) window.hidePageLoader();
  }

  function bindFormHandlers() {
    document.querySelectorAll('[data-jump]').forEach((b) => {
      b.addEventListener('click', () => switchTab(b.getAttribute('data-jump')));
    });

    document.querySelectorAll('[data-copy-dl]').forEach((b) => {
      b.addEventListener('click', () => copyText('https://oryvex.top' + b.getAttribute('data-copy-dl'), 'Copied public download URL'));
    });

    // Live notice preview as user types
    const npType = document.getElementById('np-type');
    const npTitle = document.getElementById('np-title');
    const npBody = document.getElementById('np-body');
    const npBox = document.getElementById('notice-live-preview');
    if (npType && npTitle && npBody && npBox) {
      const updatePreview = () => {
        const t = npTitle.value.trim();
        const b = npBody.value.trim();
        if (!t && !b) { npBox.style.display = 'none'; return; }
        const rtl = isRtl(t + ' ' + b);
        const type = npType.value;
        const lbl = ({ info: 'Notice', success: 'Update', warn: 'Warning', error: 'Alert' })[type];
        npBox.style.display = 'block';
        npBox.innerHTML = `<div class="${rtl ? 'rtl-text' : ''}" dir="${rtl ? 'rtl' : 'ltr'}"><div style="display:flex;align-items:center;gap:8px"><span class="badge badge-${esc(type)}">${esc(lbl)}</span><strong style="font-size:13.5px">${esc(t)}</strong></div>${b ? `<p style="margin:4px 0 0;font-size:12.5px;color:var(--muted)">${esc(b)}</p>` : ''}</div>`;
      };
      npType.addEventListener('change', updatePreview);
      npTitle.addEventListener('input', updatePreview);
      npBody.addEventListener('input', updatePreview);
    }


    const sysEye = document.getElementById('btn-sys-eye');
    const sysTok = document.getElementById('sys-token');
    if (sysEye && sysTok) {
      sysEye.addEventListener('click', () => {
        const show = sysTok.type === 'password';
        sysTok.type = show ? 'text' : 'password';
        sysEye.innerHTML = show ? SVG.eyeOff : SVG.eye;
      });
    }
    const sysForm = document.getElementById('system-form');
    if (sysForm) sysForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(sysForm);
      const payload = {
        repo: String(fd.get('repo') || '').trim(),
        branch: String(fd.get('branch') || '').trim(),
        cacheTtl: Number(fd.get('cacheTtl') || 60),
        hideSourceZip: Boolean(fd.get('hideSourceZip')),
        hideSha256: Boolean(fd.get('hideSha256')),
      };
      const rawTok = String(fd.get('github_token') || '').trim();
      if (rawTok) payload.github_token = rawTok;
      try {
        const res = await api('/api/admin/system', { method: 'PUT', body: JSON.stringify(payload) });
        if (res.system) state.system = res.system;
        showToast('Saved system & token settings');
        render();
      } catch (err) { showToast(err.message, 'danger'); }
    });
    const clearTokBtn = document.getElementById('btn-clear-tok');
    if (clearTokBtn) clearTokBtn.addEventListener('click', async () => {
      const ok = window.OxAlert ? await window.OxAlert.confirm({ type: 'danger', title: 'Clear saved D1 GitHub token?', text: 'The Worker will fall back to the Wrangler GITHUB_TOKEN secret if one is set.', confirmText: 'Clear Token' }) : true;
      if (!ok) return;
      try {
        const res = await api('/api/admin/system', { method: 'PUT', body: JSON.stringify({ clear_github_token: true }) });
        if (res.system) state.system = res.system;
        showToast('Cleared D1 token', 'info');
        render();
      } catch (err) { showToast(err.message, 'danger'); }
    });
    const testGhBtn = document.getElementById('btn-test-gh');
    if (testGhBtn) testGhBtn.addEventListener('click', async () => {
      testGhBtn.disabled = true;
      testGhBtn.textContent = 'Testing...';
      try {
        const r = await api('/api/admin/github/test', { method: 'POST' });
        if (r.ok) {
          if (window.OxAlert) window.OxAlert.fire({ type: 'success', title: 'GitHub Connected', text: `Repo: ${r.repo} · Latest: ${r.tag || 'No releases yet'} · Public Builds: ${r.assetCount} (Source: ${r.tokenSource})${r.note ? ' · ' + r.note : ''}`, confirmText: 'Done' });
          else showToast(`Connected: ${r.tag}`);
        } else {
          if (window.OxAlert) window.OxAlert.fire({ type: 'danger', title: 'GitHub Check Failed', text: `${r.error || 'Unknown error'} on ${r.repo} (Token source: ${r.tokenSource}). Verify your PAT has Contents: Read-only.`, confirmText: 'OK' });
          else showToast(r.error || 'Failed', 'danger');
        }
      } catch (err) {
        showToast(err.message, 'danger');
      } finally {
        testGhBtn.disabled = false;
        testGhBtn.textContent = 'Test Connection';
      }
    });

    const settingsForm = document.getElementById('settings-form');
    if (settingsForm) settingsForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const payload = {};
      new FormData(settingsForm).forEach((v, k) => { payload[k] = String(v); });
      try {
        await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings: payload }) });
        Object.assign(state.settings, payload);
        showToast('Saved all site texts');
      } catch (err) { showToast(err.message); }
    });

    const creatorForm = document.getElementById('creator-form');
    if (creatorForm) creatorForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(creatorForm);
      const payload = {
        creator_name: String(fd.get('creator_name') || ''),
        creator_badge: String(fd.get('creator_badge') || ''),
        creator_bio: String(fd.get('creator_bio') || ''),
        creator_chips: String(fd.get('creator_chips') || ''),
        show_about: fd.get('show_about') ? '1' : '0',
        show_steps: fd.get('show_steps') ? '1' : '0',
        show_creator: fd.get('show_creator') ? '1' : '0',
        show_faq: fd.get('show_faq') ? '1' : '0',
        show_marquee: fd.get('show_marquee') ? '1' : '0',
      };
      try {
        await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings: payload }) });
        Object.assign(state.settings, payload);
        showToast('Saved creator & visibility settings');
      } catch (err) { showToast(err.message); }
    });

    const maintForm = document.getElementById('maint-form');
    if (maintForm) {
      const saveMaint = async (toastMsg) => {
        const fd = new FormData(maintForm);
        const payload = {
          maintenance_enabled: fd.get('maintenance_enabled') ? '1' : '0',
          maintenance_title: String(fd.get('maintenance_title') || ''),
          maintenance_message: String(fd.get('maintenance_message') || ''),
        };
        try {
          await api('/api/admin/settings', { method: 'PUT', body: JSON.stringify({ settings: payload }) });
          Object.assign(state.settings, payload);
          try { sessionStorage.removeItem('oryvex-adm-cache'); } catch (_) {}
          showToast(toastMsg || (payload.maintenance_enabled === '1' ? 'Maintenance enabled' : 'Maintenance disabled'));
        } catch (err) { showToast(err.message, 'danger'); }
      };
      maintForm.addEventListener('submit', (e) => { e.preventDefault(); saveMaint('Saved maintenance settings'); });
      const maintToggle = maintForm.querySelector('input[name="maintenance_enabled"]');
      if (maintToggle) maintToggle.addEventListener('change', () => saveMaint());
    }

    const noticeForm = document.getElementById('notice-create-form');
    if (noticeForm) noticeForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(noticeForm);
      try {
        await api('/api/admin/notices', { method: 'POST', body: JSON.stringify({ type: fd.get('type'), title: fd.get('title'), body: fd.get('body') }) });
        showToast('Notice published');
        await loadAll();
      } catch (err) { showToast(err.message); }
    });

    document.querySelectorAll('[data-del-notice]').forEach((b) => {
      b.addEventListener('click', async () => {
        const ok = window.OxAlert ? await window.OxAlert.confirm({ type: 'danger', title: 'Delete this notice?', text: 'This announcement will immediately disappear from the live site.', confirmText: 'Delete' }) : true;
        if (!ok) return;
        try {
          await api('/api/admin/notices/' + b.getAttribute('data-del-notice'), { method: 'DELETE' });
          showToast('Notice deleted', 'success');
          await loadAll();
        } catch (err) { showToast(err.message, 'danger'); }
      });
    });

    const chgForm = document.getElementById('chg-create-form');
    if (chgForm) chgForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(chgForm);
      try {
        await api('/api/admin/changelogs', { method: 'POST', body: JSON.stringify({ version: fd.get('version'), release_date: fd.get('release_date'), title: fd.get('title'), items_text: fd.get('items_text') }) });
        showToast('Changelog saved', 'success');
        await loadAll();
      } catch (err) { showToast(err.message, 'danger'); }
    });
    document.querySelectorAll('[data-del-chg]').forEach((b) => {
      b.addEventListener('click', async () => {
        const ok = window.OxAlert ? await window.OxAlert.confirm({ type: 'danger', title: 'Delete this changelog?', text: 'It will be removed from both the website and app.', confirmText: 'Delete' }) : true;
        if (!ok) return;
        try {
          await api('/api/admin/changelogs/' + b.getAttribute('data-del-chg'), { method: 'DELETE' });
          showToast('Changelog deleted', 'success');
          await loadAll();
        } catch (err) { showToast(err.message, 'danger'); }
      });
    });

    const bypForm = document.getElementById('byp-create-form');
    if (bypForm) bypForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(bypForm);
      try {
        await api('/api/admin/bypass', { method: 'POST', body: JSON.stringify({ route: fd.get('route'), name: fd.get('name'), description: fd.get('description') }) });
        showToast('Service added to Bypass List', 'success');
        await loadAll();
      } catch (err) { showToast(err.message, 'danger'); }
    });
    document.querySelectorAll('[data-del-byp]').forEach((b) => {
      b.addEventListener('click', async () => {
        const ok = window.OxAlert ? await window.OxAlert.confirm({ type: 'danger', title: 'Remove this service?', text: 'It will be removed from the live Bypass List.', confirmText: 'Delete' }) : true;
        if (!ok) return;
        try {
          await api('/api/admin/bypass/' + b.getAttribute('data-del-byp'), { method: 'DELETE' });
          showToast('Service removed', 'success');
          await loadAll();
        } catch (err) { showToast(err.message, 'danger'); }
      });
    });

    const faqForm = document.getElementById('faq-create-form');
    if (faqForm) faqForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      const fd = new FormData(faqForm);
      try {
        await api('/api/admin/faqs', { method: 'POST', body: JSON.stringify({ question: fd.get('question'), answer: fd.get('answer') }) });
        showToast('FAQ added');
        await loadAll();
      } catch (err) { showToast(err.message); }
    });

    document.querySelectorAll('[data-del-faq]').forEach((b) => {
      b.addEventListener('click', async () => {
        const ok = window.OxAlert ? await window.OxAlert.confirm({ type: 'danger', title: 'Delete this FAQ?', text: 'This question will be removed from the live Home page.', confirmText: 'Delete' }) : true;
        if (!ok) return;
        try {
          await api('/api/admin/faqs/' + b.getAttribute('data-del-faq'), { method: 'DELETE' });
          showToast('FAQ deleted', 'success');
          await loadAll();
        } catch (err) { showToast(err.message, 'danger'); }
      });
    });
  }

  if (cachedAdm) {
    render();
  } else {
    // Paint instant floating header + sidebar shell at t=0ms while /api/admin/me resolves
    const root = document.getElementById('admin-root');
    if (root) {
      root.innerHTML = renderTopbar(false) + '<div class="adm-wrap" style="text-align:center;padding-top:90px;color:var(--muted);font-size:14px">Verifying session…</div>';
      bindHeader();
    }
  }
  loadAll();

  /* Global instant feedback for every admin form submit & action button */
  document.addEventListener('submit', (e) => {
    const f = e.target;
    if (!f || f.id === 'login-form') return;
    const btn = f.querySelector('button[type="submit"]');
    if (!btn || btn.disabled) return;
    const orig = btn.innerHTML;
    const txt = (btn.textContent || '').toLowerCase();
    const verb = txt.includes('publish') ? 'Publishing...' : txt.includes('add') ? 'Adding...' : 'Saving...';
    btn.disabled = true;
    btn.classList.add('is-busy');
    btn.innerHTML = `<span class="ox-spinner-sm" aria-hidden="true"></span><span>${verb}</span>`;
    setTimeout(() => {
      if (btn.isConnected && btn.classList.contains('is-busy')) {
        btn.disabled = false;
        btn.classList.remove('is-busy');
        btn.innerHTML = orig;
      }
    }, 3500);
  }, true);

})();

/* === Global Uniform Click Feedback & SweetAlert-Safe Slow Page Fade-In / Fade-Out (v49) === */
(function initOxPageTransitionsAndFeedback() {
  if (window.__OX_PAGE_FX_V49__) return;
  window.__OX_PAGE_FX_V49__ = true;

  var navTimer = null;
  var navigating = false;

  function cleanLabel(el) {
    if (!el) return "";
    var explicit =
      el.getAttribute("data-toast-label") ||
      el.getAttribute("aria-label") ||
      el.getAttribute("title");
    if (explicit && explicit.trim()) {
      return explicit.trim().replace(/\s+/g, " ").slice(0, 34);
    }
    var heading = el.querySelector(
      "h1, h2, h3, h4, .card-title, .proto-name, .proto-title, .dl-title, .nav-label, strong, b"
    );
    var raw = heading ? heading.textContent || "" : "";
    if (!raw.trim()) {
      var lines = (el.innerText || el.textContent || "")
        .split(/\r?\n/)
        .map(function (s) { return s.trim(); })
        .filter(Boolean);
      raw = lines[0] || "";
    }
    raw = raw.replace(/\s+/g, " ").trim();
    if (raw.length > 34) raw = raw.slice(0, 33).trim() + "…";
    return raw;
  }

  function showToast(msg, type) {
    if (window.OxAlert && typeof window.OxAlert.toast === "function") {
      window.OxAlert.toast(msg, type || "info");
    }
  }

  function hideLoader() {
    var loader = document.getElementById("ox-page-loader");
    if (loader) {
      loader.style.opacity = "0";
      loader.style.pointerEvents = "none";
      loader.classList.add("ox-loader-hidden");
    }
  }

  function showLoaderForExit() {
    var loader = document.getElementById("ox-page-loader");
    if (loader) {
      loader.classList.remove("ox-loader-hidden", "is-hidden", "hidden");
      loader.style.display = "";
      loader.style.pointerEvents = "auto";
      requestAnimationFrame(function () {
        if (navigating) loader.style.opacity = "1";
      });
    }
  }

  function cancelNavigation() {
    if (navTimer) {
      clearTimeout(navTimer);
      navTimer = null;
    }
    navigating = false;
    document.body.classList.remove("ox-page-leaving");
    document.body.classList.add("ox-page-entered");
    hideLoader();
  }
  window.__OX_CANCEL_NAV__ = cancelNavigation;

  (function markEnteredAfterAnim() {
    var apply = function () {
      setTimeout(function () {
        if (!navigating && !document.body.classList.contains("ox-page-leaving")) {
          document.body.classList.add("ox-page-entered");
        }
      }, 760);
    };
    if (document.readyState === "loading") {
      document.addEventListener("DOMContentLoaded", apply, { once: true });
    } else {
      apply();
    }
  })();

  window.addEventListener("pageshow", function () {
    cancelNavigation();
  });

  document.addEventListener("click", function (e) {
    if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    if (document.querySelector(".ox-swal-backdrop")) return;

    var el = e.target && e.target.closest ? e.target.closest("a, button") : null;
    if (!el || el.disabled || el.classList.contains("is-busy") || el.getAttribute("aria-disabled") === "true") return;
    if (el.closest(".ox-swal-backdrop") || el.closest(".ox-toast-stack")) return;

    var label = cleanLabel(el);
    var href = el.getAttribute("href") || "";

    if (el.tagName === "A") {
      if (!href || href === "#" || href.indexOf("javascript:") === 0) return;

      if (
        el.hasAttribute("onclick") ||
        el.hasAttribute("data-action") ||
        el.hasAttribute("data-confirm") ||
        el.hasAttribute("data-modal") ||
        el.getAttribute("role") === "button" ||
        href.indexOf("/api/") === 0
      ) {
        return;
      }

      var isDownload =
        href.indexOf("/dl/") !== -1 ||
        el.hasAttribute("download") ||
        /\.(exe|apk|msi|zip|dmg|deb|AppImage|tar\.gz)(\?|$)/i.test(href);

      if (isDownload) {
        var orig = el.innerHTML;
        el.classList.add("is-busy");
        el.innerHTML = '<span class="ox-spinner-sm" aria-hidden="true"></span> <span>Downloading…</span>';
        showToast("Downloading " + (label || "file"), "success");
        setTimeout(function () {
          if (el.isConnected) {
            el.classList.remove("is-busy");
            el.innerHTML = orig;
          }
        }, 2400);
        return;
      }

      if (href.charAt(0) === "#") {
        if (label) showToast("Viewing " + label, "info");
        return;
      }

      var target = (el.getAttribute("target") || "").toLowerCase();
      var isExternal = /^https?:\/\//i.test(href) && href.indexOf(window.location.origin) !== 0;
      if (target === "_blank" || isExternal || /^(mailto:|tel:)/i.test(href)) {
        if (label) showToast("Opening " + label, "info");
        return;
      }

      if (href === location.pathname + location.search) return;

      return;
    }

    if (el.classList.contains("pill-tab")) {
      if (label) showToast("Showing " + label, "info");
    } else if (el.classList.contains("theme-switch")) {
      setTimeout(function () {
        showToast(document.documentElement.classList.contains("light") ? "Light theme" : "Dark theme", "info");
      }, 60);
    }
  }, false);
})();

/* === OryvexVPN Standalone Live Request IP Monitor v3 (Event Delegation + MutationObserver) === */
(function () {
  'use strict';
  if (window.__oxTrafficMonitorV3) return;
  window.__oxTrafficMonitorV3 = true;

  var sortMode = 'hits';
  var autoOn = false;
  var autoTimer = null;
  var lastData = null;
  var loading = false;

  function escHtml(s) {
    return String(s == null ? '' : s)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;')
      .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  }

  function fmtAgo(sec) {
    if (!sec) return '—';
    var diff = Math.max(0, Math.floor(Date.now() / 1000) - Number(sec));
    if (diff < 60) return diff + 's ago';
    if (diff < 3600) return Math.floor(diff / 60) + 'm ago';
    if (diff < 86400) return Math.floor(diff / 3600) + 'h ago';
    return Math.floor(diff / 86400) + 'd ago';
  }

  function notify(msg, type) {
    try {
      if (window.OxAlert && typeof window.OxAlert.toast === 'function') {
        window.OxAlert.toast(msg, type || 'info');
      }
    } catch (_) {}
  }

  async function reqJson(url, opts) {
    var ctrl = new AbortController();
    var t = setTimeout(function () { ctrl.abort(); }, 10000);
    try {
      var res = await fetch(url, Object.assign({
        credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json' },
        signal: ctrl.signal
      }, opts || {}));
      var data = await res.json().catch(function () { return {}; });
      if (!res.ok) throw new Error(data.error || ('HTTP ' + res.status));
      return data;
    } finally {
      clearTimeout(t);
    }
  }

  function syncButtonLabels() {
    var sortBtn = document.getElementById('btn-traffic-sort');
    if (sortBtn) sortBtn.textContent = sortMode === 'recent' ? 'Sort: Most Recent' : 'Sort: Top Hits';
    var autoBtn = document.getElementById('btn-traffic-auto');
    if (autoBtn) autoBtn.textContent = autoOn ? 'Auto: 10s ON' : 'Auto: Off';
  }

  function renderTable(data) {
    var tbody = document.getElementById('ox-traffic-tbody');
    if (!tbody || !data) return;
    tbody.setAttribute('data-ox-loaded', '1');
    syncButtonLabels();

    var sum = data.summary || {};
    var uEl = document.getElementById('trf-unique');
    var hEl = document.getElementById('trf-hits');
    var bEl = document.getElementById('trf-blocked');
    if (uEl) uEl.textContent = String(sum.uniqueIps != null ? sum.uniqueIps : 0);
    if (hEl) hEl.textContent = String(sum.totalHits != null ? sum.totalHits : 0);
    if (bEl) bEl.textContent = String(sum.blockedCount != null ? sum.blockedCount : 0);

    var blockedList = data.blocked || [];
    var blockedSet = {};
    blockedList.forEach(function (x) { blockedSet[x.ip] = true; });

    var rows = (data.ips || []).slice();
    blockedList.forEach(function (b) {
      if (!rows.some(function (r) { return r.ip === b.ip; })) {
        rows.push({ ip: b.ip, hits: 0, country: '—', asn: '', org: b.reason || 'Blocked', last_path: '—', last_ua: '', last_seen: b.created_at });
      }
    });

    if (!rows.length) {
      tbody.innerHTML = '<tr><td colspan="7" style="padding:18px;text-align:center;color:var(--soft)">No requests recorded yet. Open oryvex.top in a tab and click Refresh.</td></tr>';
      return;
    }

    tbody.innerHTML = rows.map(function (r) {
      var isBlk = Boolean(blockedSet[r.ip]);
      var isSus = Number(r.hits) >= 40;
      var hitBadge = isBlk
        ? '<span class="badge badge-error mono">' + escHtml(r.hits) + ' • BLOCKED</span>'
        : (isSus ? '<span class="badge badge-warn mono">' + escHtml(r.hits) + ' • HIGH</span>' : '<span class="badge badge-info mono">' + escHtml(r.hits) + '</span>');
      var netInfo = [r.country || '—', r.asn, r.org].filter(Boolean).join(' · ');
      return '<tr style="border-bottom:1px solid var(--border)">' +
        '<td class="mono" style="padding:9px 12px;font-weight:600;white-space:nowrap">' + escHtml(r.ip) + '</td>' +
        '<td style="padding:9px 12px;white-space:nowrap">' + hitBadge + '</td>' +
        '<td style="padding:9px 12px;max-width:190px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap" title="' + escHtml(netInfo) + '">' + escHtml(netInfo) + '</td>' +
        '<td class="mono" style="padding:9px 12px;max-width:170px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap" title="' + escHtml(r.last_path) + '">' + escHtml(r.last_path || '/') + '</td>' +
        '<td style="padding:9px 12px;max-width:180px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--muted)" title="' + escHtml(r.last_ua) + '">' + escHtml(r.last_ua || '—') + '</td>' +
        '<td class="mono" style="padding:9px 12px;white-space:nowrap;color:var(--soft)">' + escHtml(fmtAgo(r.last_seen)) + '</td>' +
        '<td style="padding:9px 12px;text-align:right;white-space:nowrap">' +
          (isBlk
            ? '<button type="button" class="btn btn-sm" data-ox-unblock="' + escHtml(r.ip) + '">Unblock</button>'
            : '<button type="button" class="btn btn-sm btn-danger" data-ox-block="' + escHtml(r.ip) + '">Block</button>') +
        '</td>' +
      '</tr>';
    }).join('');
  }

  async function fetchTraffic(force) {
    var tbody = document.getElementById('ox-traffic-tbody');
    if (!tbody) return;
    if (loading && !force) return;
    loading = true;
    tbody.setAttribute('data-ox-loaded', '1');
    syncButtonLabels();
    try {
      var data = await reqJson('/api/admin/traffic?sort=' + encodeURIComponent(sortMode) + '&_t=' + Date.now());
      lastData = data;
      renderTable(data);
    } catch (err) {
      var liveTbody = document.getElementById('ox-traffic-tbody');
      if (liveTbody) {
        liveTbody.innerHTML = '<tr><td colspan="7" style="padding:18px;text-align:center;color:#ef4444">Error loading traffic: ' + escHtml(err && err.message || 'Unknown error') + '</td></tr>';
      }
    } finally {
      loading = false;
    }
  }

  // Document-level click delegation (works even after any innerHTML re-render!)
  document.addEventListener('click', async function (ev) {
    var el = ev.target && ev.target.closest ? ev.target.closest('button') : null;
    if (!el) return;

    if (el.id === 'btn-traffic-refresh') {
      ev.preventDefault();
      fetchTraffic(true);
      notify('Refreshing live IPs...', 'info');
      return;
    }

    if (el.id === 'btn-traffic-sort') {
      ev.preventDefault();
      sortMode = sortMode === 'hits' ? 'recent' : 'hits';
      syncButtonLabels();
      fetchTraffic(true);
      return;
    }

    if (el.id === 'btn-traffic-auto') {
      ev.preventDefault();
      autoOn = !autoOn;
      syncButtonLabels();
      if (autoTimer) { clearInterval(autoTimer); autoTimer = null; }
      if (autoOn) {
        /* Auto-polling disabled to conserve Cloudflare Worker request quota; use Refresh button. */
      }
      notify(autoOn ? 'Auto-refresh enabled (10s)' : 'Auto-refresh paused', 'info');
      return;
    }

    if (el.id === 'btn-traffic-clear') {
      ev.preventDefault();
      var okClr = window.OxAlert && window.OxAlert.confirm ? await window.OxAlert.confirm({ type: 'warn', title: 'Clear traffic stats?', text: 'This resets all recorded IP hit counters in D1.', confirmText: 'Clear' }) : confirm('Clear traffic stats?');
      if (!okClr) return;
      try {
        await reqJson('/api/admin/traffic/clear', { method: 'POST' });
        notify('Traffic stats cleared', 'success');
        fetchTraffic(true);
      } catch (err) { notify(err.message || 'Failed to clear stats', 'danger'); }
      return;
    }

    var blkIp = el.getAttribute('data-ox-block') || el.getAttribute('data-block-ip');
    if (blkIp) {
      ev.preventDefault();
      try {
        await reqJson('/api/admin/traffic/block', { method: 'POST', body: JSON.stringify({ ip: blkIp, reason: 'Blocked from Admin Console' }) });
        notify('Blocked ' + blkIp, 'warn');
        fetchTraffic(true);
      } catch (err) { notify(err.message || 'Failed to block IP', 'danger'); }
      return;
    }

    var unblkIp = el.getAttribute('data-ox-unblock') || el.getAttribute('data-unblock-ip');
    if (unblkIp) {
      ev.preventDefault();
      try {
        await reqJson('/api/admin/traffic/block?ip=' + encodeURIComponent(unblkIp), { method: 'DELETE' });
        notify('Unblocked ' + unblkIp, 'success');
        fetchTraffic(true);
      } catch (err) { notify(err.message || 'Failed to unblock IP', 'danger'); }
      return;
    }
  });

  // Document-level submit delegation for manual Block IP form
  document.addEventListener('submit', async function (ev) {
    if (!ev.target || ev.target.id !== 'traffic-block-form') return;
    ev.preventDefault();
    ev.stopPropagation();
    var ipEl = document.getElementById('trf-manual-ip');
    var rsEl = document.getElementById('trf-manual-reason');
    var ip = (ipEl && ipEl.value || '').trim();
    var reason = (rsEl && rsEl.value || '').trim() || 'Manual block';
    if (!ip) return;
    try {
      await reqJson('/api/admin/traffic/block', { method: 'POST', body: JSON.stringify({ ip: ip, reason: reason }) });
      if (ipEl) ipEl.value = '';
      if (rsEl) rsEl.value = '';
      notify('Blocked ' + ip, 'warn');
      fetchTraffic(true);
    } catch (err) { notify(err.message || 'Failed to block IP', 'danger'); }
  }, true);

    document.addEventListener('input', function (ev) {
    if (!ev.target || ev.target.id !== 'trf-search') return;
    var q = String(ev.target.value || '').trim().toLowerCase();
    var tb = document.getElementById('ox-traffic-tbody');
    if (!tb) return;
    tb.querySelectorAll('tr').forEach(function (tr) {
      tr.style.display = (!q || (tr.textContent || '').toLowerCase().indexOf(q) !== -1) ? '' : 'none';
    });
  });

  // Auto-hydrate whenever #ox-traffic-tbody appears or is re-rendered
  function checkAndHydrate() {
    var tbody = document.getElementById('ox-traffic-tbody');
    if (!tbody || tbody.getAttribute('data-ox-loaded') === '1') return;
    if (lastData) renderTable(lastData);
    fetchTraffic(false);
  }

  var mo = new MutationObserver(checkAndHydrate);
  if (document.body) mo.observe(document.body, { childList: true, subtree: true });
  document.addEventListener('DOMContentLoaded', function () {
    if (document.body) mo.observe(document.body, { childList: true, subtree: true });
    checkAndHydrate();
  });
  setTimeout(checkAndHydrate, 150);
})();

/* Swiss-Obsidian v2: Manual Edge Cache Purge button */
(function () {
  document.addEventListener('click', async function (ev) {
    var btn = ev.target && ev.target.closest ? ev.target.closest('#ox-purge-cache-btn') : null;
    if (!btn) return;
    btn.disabled = true;
    var oldTxt = btn.textContent;
    btn.textContent = 'Purging…';
    try {
      var res = await fetch('/api/admin/cache/purge', { method: 'POST', credentials: 'same-origin' });
      var data = await res.json().catch(function () { return {}; });
      btn.textContent = res.ok ? ('Purged (' + (data.purged || 0) + ')') : 'Purge failed';
    } catch (_) {
      btn.textContent = 'Purge failed';
    }
    setTimeout(function () { btn.textContent = oldTxt; btn.disabled = false; }, 2200);
  });
})();
