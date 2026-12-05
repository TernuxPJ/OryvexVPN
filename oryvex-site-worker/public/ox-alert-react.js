/* === OryvexVPN OxAlert v92 — Silky-Smooth Zero-Conflict IN & WAAPI OUT Animations === */
(function initOxAlertFallback(global) {
  if (global.__OX_REACT_TSX_READY__ || global.__OX_ALERT_V92_READY__) return;
  global.__OX_ALERT_V92_READY__ = true;

  var SVG_NS = "http://www.w3.org/2000/svg";
  var SVG_TAGS = { svg: 1, path: 1, circle: 1, line: 1, polyline: 1, rect: 1, g: 1 };

  function prefersReducedMotion() {
    try {
      return !!(global.matchMedia && global.matchMedia("(prefers-reduced-motion: reduce)").matches);
    } catch (_) {
      return false;
    }
  }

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

        if (prefersReducedMotion()) {
          cleanup(res);
          return;
        }

        // Freeze CSS transitions so Web Animations API owns 100% of the OUT motion (zero fighting/flicker)
        el.style.transition = "none";
        if (boxEl) boxEl.style.transition = "none";

        var anims = [];
        if (typeof el.animate === "function") {
          try {
            anims.push(el.animate(
              [{ opacity: 1 }, { opacity: 0 }],
              { duration: 240, easing: "cubic-bezier(0.32, 0, 0.67, 0)", fill: "forwards" }
            ));
          } catch (_) {}
        }
        if (boxEl && typeof boxEl.animate === "function") {
          try {
            anims.push(boxEl.animate(
              [
                { opacity: 1, transform: "translateY(0) scale(1)" },
                { opacity: 0, transform: "translateY(12px) scale(0.93)" }
              ],
              { duration: 220, easing: "cubic-bezier(0.32, 0, 0.67, 0)", fill: "forwards" }
            ));
          } catch (_) {}
        }

        if (anims.length > 0) {
          var fallback = setTimeout(function () { cleanup(res); }, 320);
          Promise.all(anims.map(function (a) { return a.finished ? a.finished.catch(function () {}) : Promise.resolve(); }))
            .then(function () { clearTimeout(fallback); cleanup(res); });
        } else {
          el.style.transition = "";
          if (boxEl) boxEl.style.transition = "";
          el.setAttribute("data-phase", "out");
          if (boxEl) boxEl.setAttribute("data-phase", "out");
          setTimeout(function () { cleanup(res); }, 230);
        }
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

    var remaining = duration, startedAt = Date.now(), timer = null, closed = false, progEl = null, itemEl = null;

    function removeWrap() {
      if (wrapEl.parentNode) wrapEl.parentNode.removeChild(wrapEl);
    }

    function dismiss() {
      if (closed) return;
      closed = true;
      wrapEl.__oxClosed = true;
      if (timer) { clearTimeout(timer); timer = null; }
      if (itemEl) itemEl.style.pointerEvents = "none";

      if (prefersReducedMotion()) {
        removeWrap();
        return;
      }

      var isRtl = (document.documentElement.getAttribute("dir") || "").toLowerCase() === "rtl";
      var slideX = isRtl ? "-20px" : "20px";

      if (itemEl && typeof itemEl.animate === "function") {
        itemEl.style.transition = "none";
        var itemAnim = null;
        try {
          itemAnim = itemEl.animate(
            [
              { opacity: 1, transform: "translateX(0) scale(1)" },
              { opacity: 0, transform: "translateX(" + slideX + ") scale(0.94)" }
            ],
            { duration: 210, easing: "cubic-bezier(0.32, 0, 0.67, 0)", fill: "forwards" }
          );
        } catch (_) {}

        // Collapse stack slot smoothly right after item starts fading out (no height clipping mid-fade)
        setTimeout(function () {
          wrapEl.setAttribute("data-phase", "out");
        }, 110);

        var doneTimer = setTimeout(removeWrap, 360);
        if (itemAnim && itemAnim.finished) {
          itemAnim.finished.catch(function () {}).then(function () {
            setTimeout(function () { clearTimeout(doneTimer); removeWrap(); }, 120);
          });
        }
      } else {
        wrapEl.setAttribute("data-phase", "out");
        if (itemEl) itemEl.setAttribute("data-phase", "out");
        setTimeout(removeWrap, 260);
      }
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
