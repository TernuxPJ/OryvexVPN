(function (global) {
  'use strict';

  function hidePageLoader() {
    const el = document.getElementById('ox-page-loader') || document.getElementById('ox-loader');
    if (el && !el.classList.contains('done')) {
      el.classList.add('leaving'); setTimeout(() => { el.classList.add('done'); }, 180);
      setTimeout(() => { try { el.remove(); } catch (_) {} }, 260);
    }
  }
  global.hidePageLoader = hidePageLoader;
  setTimeout(hidePageLoader, 1600);

  const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const ICONS = {
    success: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline class="ox-swal-draw" points="20 6 9 17 4 12"/></svg>',
    warn: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    danger: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><line class="ox-swal-draw" x1="15" y1="9" x2="9" y2="15"/><line class="ox-swal-draw" x1="9" y1="9" x2="15" y2="15"/></svg>',
    info: '<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
  };
  function fire(opts) {
    return new Promise((resolve) => {
      const type = (opts && opts.type) || 'info';
      const backdrop = document.createElement('div');
      backdrop.className = 'ox-swal-backdrop';
      backdrop.innerHTML =
        '<div class="ox-swal-box" role="alertdialog" aria-modal="true">' +
          '<div class="ox-swal-ring ' + esc(type) + '">' + (ICONS[type] || ICONS.info) + '</div>' +
          '<h3 class="ox-swal-title">' + esc(opts.title || '') + '</h3>' +
          (opts.text ? '<p class="ox-swal-text">' + esc(opts.text) + '</p>' : '') +
          '<div class="ox-swal-actions">' +
            (opts.showCancel ? '<button type="button" class="btn btn-sm" data-swal="cancel">' + esc(opts.cancelText || 'Cancel') + '</button>' : '') +
            '<button type="button" class="btn btn-sm ' + (type === 'danger' ? 'btn-danger' : 'btn-primary') + '" data-swal="confirm">' + esc(opts.confirmText || 'OK') + '</button>' +
          '</div>' +
        '</div>';
      let closed = false;
      const close = (ok) => {
        if (closed) return;
        closed = true;
        backdrop.classList.add('leaving');
        window.removeEventListener('keydown', onKey);
        setTimeout(() => { backdrop.remove(); resolve(ok); }, 215);
      };
      const onKey = (ev) => { if (ev.key === 'Escape') close(false); };
      backdrop.addEventListener('click', (e) => {
        if (e.target === backdrop) { close(false); return; }
        const btn = e.target && e.target.closest ? e.target.closest('[data-swal]') : null;
        if (btn) close(btn.getAttribute('data-swal') === 'confirm');
      });
      window.addEventListener('keydown', onKey);
      document.body.appendChild(backdrop);
    });
  }
  function toast(title, type) {
    const t = type || 'success';
    let stack = document.getElementById('ox-toast-stack');
    if (!stack) {
      stack = document.createElement('div');
      stack.id = 'ox-toast-stack';
      stack.className = 'ox-toast-stack';
      document.body.appendChild(stack);
    }
    const item = document.createElement('div');
    item.className = 'ox-toast-item ' + t;
    const color = t === 'danger' ? 'var(--red)' : t === 'info' ? 'var(--link)' : 'var(--green)';
    item.innerHTML = '<span style="color:' + color + ';display:inline-flex">' + (ICONS[t] || ICONS.success).replace(/28/g, '16') + '</span><span>' + esc(title) + '</span>';
    stack.appendChild(item);
    setTimeout(() => { item.classList.add('leaving'); setTimeout(() => item.remove(), 230); }, 2400);
  }
  global.OxAlert = { fire, confirm: (o) => fire(Object.assign({ showCancel: true }, o)), toast };
})(window);

(function () {
  'use strict';

  const PAGE = (document.body && document.body.dataset.page) || 'home';
  const RTL_RE = /[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]/;
  const isRtl = (t) => RTL_RE.test(t || '');
  const esc = (s) => String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const fmtBytes = (b) => (!b || b <= 0 ? '' : (b / (1024 * 1024)).toFixed(1) + ' MB');

  const SVG = {
    shieldCheck: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/></svg>',
    dl: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>',
    win: '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M3 3h8.5v8.5H3V3zm9.5 0H21v8.5h-8.5V3zM3 12.5h8.5V21H3v-8.5zm9.5 0H21V21h-8.5v-8.5z"/></svg>',
    android: '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M17.523 15.341a.85.85 0 1 1 0-1.7.85.85 0 0 1 0 1.7zm-11.046 0a.85.85 0 1 1 0-1.7.85.85 0 0 1 0 1.7zm11.405-6.02 1.9-3.29a.4.4 0 0 0-.146-.546.4.4 0 0 0-.546.146l-1.924 3.332A11.79 11.79 0 0 0 12 7.82c-1.85 0-3.6.42-5.162 1.143L4.914 5.631a.4.4 0 0 0-.546-.146.4.4 0 0 0-.146.546l1.9 3.29C2.852 11.077.674 14.37.3 18.25h23.4c-.374-3.88-2.552-7.173-5.818-8.929z"/></svg>',
    sun: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
    moon: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    close: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
    copy: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    chev: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 18 15 12 9 6"/></svg>',
    calendar: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="18" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>',
    tag: '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20.59 13.41 13.42 20.58a2 2 0 0 1-2.83 0L2 12V2h10l8.59 8.59a2 2 0 0 1 0 2.82z"/><circle cx="7" cy="7" r="1.5"/></svg>',
    add: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><line x1="12" y1="8" x2="12" y2="16"/><line x1="8" y1="12" x2="16" y2="12"/></svg>',
    imp: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>',
    fix: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"><path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z"/></svg>',
    check: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#34C759" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
    lock: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>',
    layers: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/></svg>',
    zap: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>',
    globe: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><line x1="2" y1="12" x2="22" y2="12"/><path d="M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/></svg>',
    cloud: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/></svg>',
    spark: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3 9.5 9.5 3 12l6.5 2.5L12 21l2.5-6.5L21 12l-6.5-2.5Z"/></svg>',
    info: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
    warn: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    mail: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="4" width="20" height="16" rx="2"/><path d="m22 7-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 7"/></svg>',
    creatorMark: '<svg width="30" height="30" viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M6 24V8l10 10L26 8v16"/></svg>',
    menu: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><line x1="4" y1="7" x2="20" y2="7"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="17" x2="20" y2="17"/></svg>',
  };

  function detectDevice() {
    const ua = (navigator.userAgent || '').toLowerCase();
    const plat = ((navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || '').toLowerCase();
    if (ua.includes('android') || plat.includes('android')) {
      const verMatch = ua.match(/android\s+(\d+)/i);
      const androidVer = verMatch ? parseInt(verMatch[1], 10) : 0;
      const isArmv7 = ua.includes('armv7') || ua.includes('armeabi');
      if (isArmv7) {
        return { tab: 'android', tier: 'full', arch: 'armv7', label: 'Android (ARMv7a · 32-bit)', cta: 'Download for Android (ARMv7)', shortcut: '/download/latest/android-armv7', icon: SVG.android };
      }
      if (ua.includes('arm64') || ua.includes('aarch64') || androidVer >= 8) {
        return { tab: 'android', tier: 'full', arch: 'arm64', label: 'Android (ARM64-v8a)', cta: 'Download for Android (ARM64)', shortcut: '/download/latest/android-arm64', icon: SVG.android };
      }
      return { tab: 'android', tier: 'full', arch: 'universal', label: 'Android (Universal APK)', cta: 'Download for Android (APK)', shortcut: '/download/latest/android-universal', icon: SVG.android };
    }
    if (ua.includes('win') || plat.includes('win')) {
      return { tab: 'windows', tier: 'full', arch: 'x64', label: 'Windows 10 / 11 (x64)', cta: 'Download for Windows (x64)', shortcut: '/download/latest/windows-installer', icon: SVG.win };
    }
    return { tab: 'windows', tier: 'full', arch: 'x64', label: 'Windows & Android', cta: 'Download for Windows', shortcut: '/download/latest/windows-installer', icon: SVG.dl };
  }
  const DETECTED = detectDevice();

  const NAV_ITEMS = [
    ['home', '/', 'Home'],
    ['downloads', '/downloads', 'Downloads'],
    ['protocols', '/protocols', 'Protocols'],
    ['locations', '/locations', 'Locations'],
    ['bypass', '/bypass', 'Bypass List'],
    ['changelog', '/changelog', 'Changelog'],
  ];

  const ROUTES = [
    { id: 'auto', folder: 'Auto', name: 'Auto', icon: '/assets/protocols/auto.svg', tag: 'Recommended', summary: 'Probes WireGuard first, then cascades through MASQUE, MASQUE² and Gool until a clean encrypted tunnel locks in.', bestFor: ['open', 'dpi'], speed: 96, stealth: 88 },
    { id: 'wg', folder: 'WireGuard', name: 'WireGuard', icon: '/assets/protocols/wg.svg', tag: 'Fastest', summary: 'Minimal-overhead kernel-grade UDP tunnel with modern cryptography for low-latency browsing, calls, and streaming.', bestFor: ['open'], speed: 100, stealth: 62 },
    { id: 'masque', folder: 'MASQUE', name: 'MASQUE', icon: '/assets/protocols/masque.svg', tag: 'HTTP/3 TLS', summary: 'Encapsulates VPN packets inside standard HTTP/3 TLS streams so connections blend into normal web traffic.', bestFor: ['open', 'dpi'], speed: 91, stealth: 92 },
    { id: 'astral', folder: 'Astral', name: 'Astral', icon: '/assets/protocols/astral.svg', tag: '25 Countries', summary: 'Adaptive multi-hop stealth core with automatic country routing, domain-fronted CDN fallback, and 25+ exit regions.', bestFor: ['dpi', 'geo'], speed: 84, stealth: 96 },
    { id: 'mim', folder: 'MASQUE2', name: 'MASQUE²', icon: '/assets/protocols/mim.svg', tag: 'Double Hop', summary: 'Chains two encrypted MASQUE relays so neither the entry nor exit node sees both your IP and final destination.', bestFor: ['dpi'], speed: 82, stealth: 95 },
    { id: 'gool', folder: 'Gool', name: 'Gool', icon: '/assets/protocols/gool.svg', tag: 'Noise-Tuned', summary: 'Adds handshake noise and multi-hop routing to bypass stateless UDP throttling and restrictive network filters.', bestFor: ['dpi'], speed: 86, stealth: 90 },
    { id: 'bypass', folder: 'Bypass', name: 'Bypass', icon: '/assets/protocols/bypass.svg', tag: 'Zero-Hop DPI', summary: 'Reshapes initial TLS ClientHello packets locally for services on the live Bypass List with near-zero added latency.', bestFor: ['blocked', 'open'], speed: 99, stealth: 84 },
    { id: 'fox', folder: 'Fox', name: 'Fox', icon: '/assets/protocols/fox.svg', tag: 'Personal Relay', summary: 'Connects with your Mozilla VPN account and optional personal Cloudflare relay so sign-in and location lists stay reachable.', bestFor: ['mozilla'], speed: 94, stealth: 89 },
  ];

  const ALL_COUNTRIES = [["de","Germany","Europe"],["nl","Netherlands","Europe"],["us","United States","Americas"],["gb","United Kingdom","Europe"],["ch","Switzerland","Europe"],["se","Sweden","Europe"],["fi","Finland","Europe"],["fr","France","Europe"],["ca","Canada","Americas"],["jp","Japan","Asia-Pacific"],["sg","Singapore","Asia-Pacific"],["au","Australia","Asia-Pacific"],["no","Norway","Europe"],["dk","Denmark","Europe"],["at","Austria","Europe"],["be","Belgium","Europe"],["es","Spain","Europe"],["it","Italy","Europe"],["pl","Poland","Europe"],["cz","Czechia","Europe"],["ro","Romania","Europe"],["tr","Türkiye","MEA"],["ae","United Arab Emirates","MEA"],["kr","South Korea","Asia-Pacific"],["hk","Hong Kong","Asia-Pacific"],["in","India","Asia-Pacific"],["br","Brazil","Americas"],["af","Afghanistan","Asia-Pacific"],["al","Albania","Europe"],["dz","Algeria","MEA"],["as","American Samoa","Asia-Pacific"],["ad","Andorra","Europe"],["ao","Angola","MEA"],["ai","Anguilla","Americas"],["aq","Antarctica","Asia-Pacific"],["ag","Antigua and Barbuda","Americas"],["ar","Argentina","Americas"],["am","Armenia","MEA"],["aw","Aruba","Americas"],["ac","Ascension Island","MEA"],["az","Azerbaijan","MEA"],["bs","Bahamas","Americas"],["bh","Bahrain","MEA"],["bd","Bangladesh","Asia-Pacific"],["bb","Barbados","Americas"],["by","Belarus","Europe"],["bz","Belize","Americas"],["bj","Benin","MEA"],["bm","Bermuda","Americas"],["bt","Bhutan","Asia-Pacific"],["bo","Bolivia","Americas"],["ba","Bosnia and Herzegovina","Europe"],["bw","Botswana","MEA"],["bv","Bouvet Island","Asia-Pacific"],["io","British Indian Ocean Territory","Asia-Pacific"],["vg","British Virgin Islands","Americas"],["bn","Brunei","Asia-Pacific"],["bg","Bulgaria","Europe"],["bf","Burkina Faso","MEA"],["bi","Burundi","MEA"],["kh","Cambodia","Asia-Pacific"],["cm","Cameroon","MEA"],["ic","Canary Islands","MEA"],["cv","Cape Verde","MEA"],["bq","Caribbean Netherlands","Americas"],["ky","Cayman Islands","Americas"],["cf","Central African Republic","MEA"],["ea","Ceuta & Melilla","MEA"],["td","Chad","MEA"],["cl","Chile","Americas"],["cn","China","Asia-Pacific"],["cx","Christmas Island","Asia-Pacific"],["cp","Clipperton Island","Americas"],["cc","Cocos Islands","Asia-Pacific"],["co","Colombia","Americas"],["km","Comoros","MEA"],["cg","Congo","MEA"],["ck","Cook Islands","Asia-Pacific"],["cr","Costa Rica","Americas"],["hr","Croatia","Europe"],["cu","Cuba","Americas"],["cw","Curaçao","Americas"],["cy","Cyprus","Europe"],["ci","Côte d'Ivoire","MEA"],["dg","Diego Garcia","MEA"],["dj","Djibouti","MEA"],["dm","Dominica","Americas"],["do","Dominican Republic","Americas"],["cd","DR Congo","MEA"],["ec","Ecuador","Americas"],["eg","Egypt","MEA"],["sv","El Salvador","Americas"],["gq","Equatorial Guinea","MEA"],["er","Eritrea","MEA"],["ee","Estonia","Europe"],["sz","Eswatini","MEA"],["et","Ethiopia","MEA"],["eu","European Union","Europe"],["fk","Falkland Islands","Americas"],["fo","Faroe Islands","Europe"],["fj","Fiji","Asia-Pacific"],["gf","French Guiana","Americas"],["pf","French Polynesia","Asia-Pacific"],["tf","French Southern Territories","Asia-Pacific"],["ga","Gabon","MEA"],["gm","Gambia","MEA"],["ge","Georgia","MEA"],["gh","Ghana","MEA"],["gi","Gibraltar","Europe"],["gr","Greece","Europe"],["gl","Greenland","Americas"],["gd","Grenada","Americas"],["gp","Guadeloupe","Americas"],["gu","Guam","Asia-Pacific"],["gt","Guatemala","Americas"],["gg","Guernsey","Europe"],["gn","Guinea","MEA"],["gw","Guinea-Bissau","MEA"],["gy","Guyana","Americas"],["ht","Haiti","Americas"],["hm","Heard & McDonald Islands","Asia-Pacific"],["hn","Honduras","Americas"],["hu","Hungary","Europe"],["is","Iceland","Europe"],["id","Indonesia","Asia-Pacific"],["ir","Iran","MEA"],["iq","Iraq","MEA"],["ie","Ireland","Europe"],["im","Isle of Man","Europe"],["il","Israel","MEA"],["jm","Jamaica","Americas"],["je","Jersey","Europe"],["jo","Jordan","MEA"],["kz","Kazakhstan","Asia-Pacific"],["ke","Kenya","MEA"],["ki","Kiribati","Asia-Pacific"],["xk","Kosovo","Europe"],["kw","Kuwait","MEA"],["kg","Kyrgyzstan","Asia-Pacific"],["la","Laos","Asia-Pacific"],["lv","Latvia","Europe"],["lb","Lebanon","MEA"],["ls","Lesotho","MEA"],["lr","Liberia","MEA"],["ly","Libya","MEA"],["li","Liechtenstein","Europe"],["lt","Lithuania","Europe"],["lu","Luxembourg","Europe"],["mo","Macao","Asia-Pacific"],["mg","Madagascar","MEA"],["mw","Malawi","MEA"],["my","Malaysia","Asia-Pacific"],["mv","Maldives","Asia-Pacific"],["ml","Mali","MEA"],["mt","Malta","Europe"],["mh","Marshall Islands","Asia-Pacific"],["mq","Martinique","Americas"],["mr","Mauritania","MEA"],["mu","Mauritius","MEA"],["yt","Mayotte","MEA"],["mx","Mexico","Americas"],["fm","Micronesia","Asia-Pacific"],["md","Moldova","Europe"],["mc","Monaco","Europe"],["mn","Mongolia","Asia-Pacific"],["me","Montenegro","Europe"],["ms","Montserrat","Americas"],["ma","Morocco","MEA"],["mz","Mozambique","MEA"],["mm","Myanmar","Asia-Pacific"],["na","Namibia","MEA"],["nr","Nauru","Asia-Pacific"],["np","Nepal","Asia-Pacific"],["nc","New Caledonia","Asia-Pacific"],["nz","New Zealand","Asia-Pacific"],["ni","Nicaragua","Americas"],["ne","Niger","MEA"],["ng","Nigeria","MEA"],["nu","Niue","Asia-Pacific"],["nf","Norfolk Island","Asia-Pacific"],["kp","North Korea","Asia-Pacific"],["mk","North Macedonia","Europe"],["mp","Northern Mariana Islands","Asia-Pacific"],["om","Oman","MEA"],["pk","Pakistan","Asia-Pacific"],["pw","Palau","Asia-Pacific"],["ps","Palestine","MEA"],["pa","Panama","Americas"],["pg","Papua New Guinea","Asia-Pacific"],["py","Paraguay","Americas"],["pe","Peru","Americas"],["ph","Philippines","Asia-Pacific"],["pn","Pitcairn Islands","Asia-Pacific"],["pt","Portugal","Europe"],["pr","Puerto Rico","Americas"],["qa","Qatar","MEA"],["ru","Russia","Europe"],["rw","Rwanda","MEA"],["re","Réunion","MEA"],["kn","Saint Kitts and Nevis","Americas"],["lc","Saint Lucia","Americas"],["ws","Samoa","Asia-Pacific"],["sm","San Marino","Europe"],["sa","Saudi Arabia","MEA"],["sn","Senegal","MEA"],["rs","Serbia","Europe"],["sc","Seychelles","MEA"],["sl","Sierra Leone","MEA"],["sx","Sint Maarten","Americas"],["sk","Slovakia","Europe"],["si","Slovenia","Europe"],["sb","Solomon Islands","Asia-Pacific"],["so","Somalia","MEA"],["za","South Africa","MEA"],["gs","South Georgia","Americas"],["ss","South Sudan","MEA"],["lk","Sri Lanka","Asia-Pacific"],["bl","St. Barthélemy","Americas"],["sh","St. Helena","MEA"],["mf","St. Martin","Americas"],["pm","St. Pierre & Miquelon","Americas"],["vc","St. Vincent & Grenadines","Americas"],["sd","Sudan","MEA"],["sr","Suriname","Americas"],["sj","Svalbard & Jan Mayen","Europe"],["sy","Syria","MEA"],["st","São Tomé & Príncipe","MEA"],["tw","Taiwan","Asia-Pacific"],["tj","Tajikistan","Asia-Pacific"],["tz","Tanzania","MEA"],["th","Thailand","Asia-Pacific"],["tl","Timor-Leste","Asia-Pacific"],["tg","Togo","MEA"],["tk","Tokelau","Asia-Pacific"],["to","Tonga","Asia-Pacific"],["tt","Trinidad and Tobago","Americas"],["ta","Tristan da Cunha","MEA"],["tn","Tunisia","MEA"],["tm","Turkmenistan","Asia-Pacific"],["tc","Turks & Caicos","Americas"],["tv","Tuvalu","Asia-Pacific"],["um","U.S. Outlying Islands","Americas"],["vi","U.S. Virgin Islands","Americas"],["ug","Uganda","MEA"],["ua","Ukraine","Europe"],["uy","Uruguay","Americas"],["uz","Uzbekistan","Asia-Pacific"],["vu","Vanuatu","Asia-Pacific"],["va","Vatican City","Europe"],["ve","Venezuela","Americas"],["vn","Vietnam","Asia-Pacific"],["wf","Wallis & Futuna","Asia-Pacific"],["eh","Western Sahara","MEA"],["ye","Yemen","MEA"],["zm","Zambia","MEA"],["zw","Zimbabwe","MEA"],["ax","Åland Islands","Europe"]];
  const REGIONS = ['All', 'Europe', 'Americas', 'Asia-Pacific', 'MEA'];
  const MARQUEE_COUNTRIES = [
    ['de','Germany'],['nl','Netherlands'],['se','Sweden'],['ch','Switzerland'],['fi','Finland'],
    ['at','Austria'],['us','United States'],['gb','United Kingdom'],['ca','Canada'],['fr','France'],
    ['jp','Japan'],['sg','Singapore'],['au','Australia'],['no','Norway'],['pl','Poland'],
    ['es','Spain'],['it','Italy'],['ie','Ireland'],['be','Belgium'],['kr','South Korea'],
  ];

  const SCENARIOS = [
    { id: 'open', label: 'Everyday Speed', pick: 'Auto or WireGuard', detail: 'Let Auto test WireGuard first and fall back to MASQUE seamlessly. Switch to Bypass when you only need direct DPI reshaping.' },
    { id: 'dpi', label: 'ISP Throttling / DPI', pick: 'MASQUE, MASQUE² or Gool', detail: 'MASQUE wraps traffic inside standard HTTP/3 TLS sessions. If connections still reset, step up to MASQUE² or Gool.' },
    { id: 'blocked', label: 'Strict Censorship', pick: 'MASQUE², Fox or Bypass', detail: 'Double-hop MASQUE² and Fox with a personal Cloudflare relay keep traffic reachable on heavily filtered networks, while Bypass unblocks services directly.' },
    { id: 'mozilla', label: 'Mozilla VPN Account', pick: 'Fox + Personal Relay', detail: 'Deploy your own Cloudflare relay right inside Fox settings so authentication and server updates never get blocked.' },
  ];

  const PILLARS = [
    { icon: SVG.lock, title: 'Strict No-Logs Privacy', desc: 'Zero browsing history, zero connection logs, and zero analytics or crash telemetry. Your activity stays on your device.' },
    { icon: SVG.layers, title: 'Built to Beat Censorship', desc: 'Eight distinct transport engines—including WireGuard, HTTP/3 MASQUE, double-hop MASQUE², Gool, Fox, Towix Core, and local DPI Bypass.' },
    { icon: SVG.zap, title: 'Fast Native Performance', desc: 'Lightweight native clients for Windows x64 and Android 7.0+ with instant reconnect, system proxy, and split tunneling.' },
    { icon: SVG.globe, title: 'Live Bypass List Sync', desc: 'Automatically refreshes per-route Bypass List services and network advisories with seamless offline fallback.' },
    { icon: SVG.cloud, title: 'One-Click Personal Relay', desc: 'Launch a private Cloudflare Worker relay for Fox right from the app—your API token stays strictly in memory.' },
    { icon: SVG.spark, title: 'Bilingual EN & Persian UI', desc: 'Bundled Inter and Noto Sans Arabic fonts render both English LTR and Persian RTL notices and release notes cleanly offline.' },
  ];

  const FAQS = [
    { q: 'Which devices does OryvexVPN support?', a: 'OryvexVPN provides native builds for Windows 10/11 (x64) and Android 7.0+ (ARM64, ARMv7, and Universal APK).' },
    { q: 'Does OryvexVPN keep any logs or require an account?', a: 'No. Core routes work immediately with zero sign-up, zero browsing logs, and zero analytics or crash telemetry.' },
    { q: 'Which protocol should I pick if my network blocks VPNs?', a: 'Start with Auto. If your ISP throttles UDP or uses deep packet inspection, try MASQUE, MASQUE², Gool, Fox, or local Bypass.' },
    { q: 'How does the personal Cloudflare Relay work for Fox?', a: 'You can deploy a private Cloudflare Worker directly from Fox settings so Mozilla VPN authentication stays reachable. Your API token stays in memory and is never written to disk.' },
  ];

  const state = {
    dark: !document.documentElement.classList.contains('light'),
    routeId: 'auto',
    scenarioId: 'open',
    platform: DETECTED.tab,
    bypassRoute: 'Auto',
    bypassServices: [],
    bypassQuery: '',
    flagQuery: '',
    flagRegion: 'All',
    release: { tag: 'v2.0.0', publishedAt: '', assets: [] },
    changelogs: [{
      version: '2.0.0',
      date: '2026-11-23',
      title: 'Release 2.0.0 — 3D Earth Connect, Live Fox Quota & Flat Matte Site',
      items: [
        { prefix: '+', text: 'Upgraded the Connect button to a 3D Earth globe with live crackling electric arc animation' },
        { prefix: '+', text: 'Added universal exit country flags across all 8 routes (Auto, WireGuard, MASQUE, MASQUE², Gool, Bypass, Fox, Towix)' },
        { prefix: '*', text: 'Fixed real-time Fox Data Allowance usage tracking with live polling and Guardian refresh' },
        { prefix: '-', text: 'Streamlined builds cleanly for Windows 10/11 (x64) and Android 7.0+ (ARM64, ARMv7, Universal)' }
      ]
    }],
    openVersion: '2.0.0',
    changelogsLoaded: false,

  };

  let toastTimer = null;
  const swapTimers = new WeakMap();

  function showToast(msg, type) {
    if (window.OxAlert && window.OxAlert.toast) { window.OxAlert.toast(msg, type || 'success'); return; }
  }

  async function copyText(text, msg) {
    try {
      if (navigator.clipboard && navigator.clipboard.writeText) {
        await navigator.clipboard.writeText(text);
      } else {
        const ta = document.createElement('textarea');
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        document.execCommand('copy');
        document.body.removeChild(ta);
      }
      showToast(msg || 'Copied');
    } catch (_) { showToast('Copy unavailable'); }
  }

  function swapWithScale(el, renderFn) {
    if (!el) return;
    if (swapTimers.has(el)) clearTimeout(swapTimers.get(el));
    el.classList.remove('scale-in');
    void el.offsetWidth;
    el.classList.add('scale-out');
    const tid = setTimeout(() => {
      swapTimers.delete(el);
      renderFn();
      el.classList.remove('scale-out');
      void el.offsetWidth;
      el.classList.add('scale-in');
    }, 175);
    swapTimers.set(el, tid);
  }

  // Smooth Circular Ripple Theme Transition (View Transitions API + silky fallback)
  function toggleThemeAnimated(triggerEl) {
    const apply = () => {
      state.dark = !state.dark;
      document.documentElement.classList.toggle('light', !state.dark); document.documentElement.setAttribute('data-theme', state.dark ? 'dark' : 'light');
      try { localStorage.setItem('oryvex-site-theme', state.dark ? 'dark' : 'light'); } catch (_) {}
      const drBtn = document.querySelector('[data-toggle-theme]');
      if (drBtn) drBtn.innerHTML = state.dark ? (SVG.sun + '<span>Switch to Light Theme</span>') : (SVG.moon + '<span>Switch to Dark Theme</span>');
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
          { duration: 480, easing: 'cubic-bezier(0.22, 1, 0.36, 1)', pseudoElement: '::view-transition-new(root)' }
        );
      }).catch(() => {});
    } else {
      document.documentElement.classList.add('theme-animating');
      apply();
      setTimeout(() => document.documentElement.classList.remove('theme-animating'), 360);
    }
  }

  function findAsset(pred) {
    return (state.release.assets || []).find((a) => pred((a.name || '').toLowerCase()));
  }

  function getPrimaryUrl() {
    const winFullInst = findAsset((n) => !n.includes('lite') && (n.endsWith('.exe') || n.includes('setup')));
    const apkFull64 = findAsset((n) => !n.includes('lite') && n.includes('arm64') && n.endsWith('.apk'));
    const apkFull32 = findAsset((n) => !n.includes('lite') && (n.includes('armeabi') || n.includes('armv7')) && n.endsWith('.apk'));
    const apkFullUni = findAsset((n) => !n.includes('lite') && (n.includes('universal') || (!n.includes('arm64') && !n.includes('armeabi') && !n.includes('armv7'))) && n.endsWith('.apk'));
    if (DETECTED.tab === 'windows' && winFullInst) return winFullInst.downloadUrl;
    if (DETECTED.arch === 'arm64' && apkFull64) return apkFull64.downloadUrl;
    if (DETECTED.arch === 'armv7' && apkFull32) return apkFull32.downloadUrl;
    if (DETECTED.arch === 'universal' && apkFullUni) return apkFullUni.downloadUrl;
    return DETECTED.shortcut;
  }

  function updatePrimaryLinks() {
    const url = getPrimaryUrl();
    document.querySelectorAll('[data-primary-dl]').forEach((a) => a.setAttribute('href', url));
    document.querySelectorAll('[data-release-tag]').forEach((el) => { el.textContent = state.release.tag; });
    const dlEyebrow = document.getElementById('dl-eyebrow');
    if (dlEyebrow) {
      dlEyebrow.textContent = 'Direct Downloads · ' + state.release.tag + (state.release.publishedAt ? ' · ' + state.release.publishedAt : '');
    }
  }

  function renderDownloads() {
    const stage = document.getElementById('dl-stage');
    const allSlot = document.getElementById('dl-all-slot');
    if (!stage) return;

    const winInst = findAsset((n) => !n.includes('lite') && (n.endsWith('.exe') || n.includes('setup')));
    const winPort = findAsset((n) => !n.includes('lite') && n.includes('win') && n.endsWith('.zip'));
    const apk64 = findAsset((n) => !n.includes('lite') && n.includes('arm64') && n.endsWith('.apk'));
    const apk32 = findAsset((n) => !n.includes('lite') && (n.includes('armeabi') || n.includes('armv7')) && n.endsWith('.apk'));
    const apkUni = findAsset((n) => !n.includes('lite') && (n.includes('universal') || (!n.includes('arm64') && !n.includes('armeabi') && !n.includes('armv7'))) && n.endsWith('.apk'));

    if (state.platform === 'windows') {
      stage.innerHTML = `<div class="grid-2">
        <div class="dl-card featured">
          <div>
            <div class="dl-meta">
              <h3 style="margin:0;font-size:18px;font-weight:800;display:flex;align-items:center;gap:8px">${SVG.win} Windows 10/11 Setup</h3>
              <span class="badge badge-info">${DETECTED.tab === 'windows' ? 'Recommended for your PC' : 'Setup (.exe)'}</span>
            </div>
            <p style="font-size:13.5px;color:var(--muted);margin:0">Complete Windows 10/11 (x64) installer with all 7 routing engines, live Fox quota tracking, system proxy, and clean in-place upgrades.</p>
            <div class="dl-file mono">
              <span style="overflow:hidden;text-overflow:ellipsis">${esc(winInst ? winInst.name : 'OryvexVPN-Setup-2.0.0-x64.exe')}</span>
              <span style="flex-shrink:0">${winInst ? fmtBytes(winInst.size) : state.release.tag}</span>
            </div>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap">
            <a class="btn btn-primary" href="${winInst ? esc(winInst.downloadUrl) : '/download/latest/windows-installer'}">${SVG.dl} Setup (.exe)</a>
            <button class="btn btn-sm" aria-label="Copy Windows installer link" data-copy-link="${winInst ? esc(winInst.downloadUrl) : '/download/latest/windows-installer'}">${SVG.copy}</button>
          </div>
        </div>
        <div class="dl-card">
          <div>
            <div class="dl-meta">
              <h3 style="margin:0;font-size:18px;font-weight:800;display:flex;align-items:center;gap:8px">${SVG.win} Windows Portable ZIP</h3>
              <span class="badge" style="background:var(--subtle);color:var(--soft)">Portable (.zip)</span>
            </div>
            <p style="font-size:13.5px;color:var(--muted);margin:0">Zero-install Windows 10/11 (x64) archive with all 8 routing engines — extract anywhere and connect immediately.</p>
            <div class="dl-file mono">
              <span style="overflow:hidden;text-overflow:ellipsis">${esc(winPort ? winPort.name : 'OryvexVPN-windows-x64.zip')}</span>
              <span style="flex-shrink:0">${winPort ? fmtBytes(winPort.size) : state.release.tag}</span>
            </div>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap">
            <a class="btn btn-contrast" href="${winPort ? esc(winPort.downloadUrl) : '/download/latest/windows-portable'}">${SVG.dl} Portable (.zip)</a>
            <button class="btn btn-sm" aria-label="Copy Windows portable link" data-copy-link="${winPort ? esc(winPort.downloadUrl) : '/download/latest/windows-portable'}">${SVG.copy}</button>
          </div>
        </div>
      </div>`;
    } else {
      stage.innerHTML = `<div class="grid-2">
        <div class="dl-card ${DETECTED.arch === 'arm64' || DETECTED.tab !== 'android' ? 'featured' : ''}">
          <div>
            <div class="dl-meta">
              <h3 style="margin:0;font-size:18px;font-weight:800;display:flex;align-items:center;gap:8px">${SVG.android} Android ARM64</h3>
              <span class="badge badge-info">${DETECTED.arch === 'arm64' ? 'For your phone' : 'Recommended'}</span>
            </div>
            <p style="font-size:13.5px;color:var(--muted);margin:0">Optimized for modern 64-bit Android 7.0+ phones with native VpnService and per-app split tunneling.</p>
            <div class="dl-file mono">
              <span style="overflow:hidden;text-overflow:ellipsis">${esc(apk64 ? apk64.name : 'OryvexVPN-android-arm64-v8a.apk')}</span>
              <span style="flex-shrink:0">${apk64 ? fmtBytes(apk64.size) : ''}</span>
            </div>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap">
            <a class="btn btn-primary" href="${apk64 ? esc(apk64.downloadUrl) : '/download/latest/android-arm64'}">${SVG.dl} ARM64 APK</a>
            <button class="btn btn-sm" data-copy-link="${apk64 ? esc(apk64.downloadUrl) : '/download/latest/android-arm64'}">${SVG.copy}</button>
          </div>
        </div>
        <div class="dl-card ${DETECTED.arch === 'armv7' ? 'featured' : ''}">
          <div>
            <div class="dl-meta">
              <h3 style="margin:0;font-size:18px;font-weight:800;display:flex;align-items:center;gap:8px">${SVG.android} Android ARMv7</h3>
              <span class="badge" style="background:var(--subtle);color:var(--soft)">32-bit</span>
            </div>
            <p style="font-size:13.5px;color:var(--muted);margin:0">Lightweight APK tailored for older 32-bit Android phones and tablets.</p>
            <div class="dl-file mono">
              <span style="overflow:hidden;text-overflow:ellipsis">${esc(apk32 ? apk32.name : 'OryvexVPN-android-armeabi-v7a.apk')}</span>
              <span style="flex-shrink:0">${apk32 ? fmtBytes(apk32.size) : ''}</span>
            </div>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap">
            <a class="btn" href="${apk32 ? esc(apk32.downloadUrl) : '/download/latest/android-armv7'}">${SVG.dl} ARMv7 APK</a>
            <button class="btn btn-sm" data-copy-link="${apk32 ? esc(apk32.downloadUrl) : '/download/latest/android-armv7'}">${SVG.copy}</button>
          </div>
        </div>
        <div class="dl-card ${DETECTED.arch === 'universal' ? 'featured' : ''}">
          <div>
            <div class="dl-meta">
              <h3 style="margin:0;font-size:18px;font-weight:800;display:flex;align-items:center;gap:8px">${SVG.android} Android Universal</h3>
              <span class="badge" style="background:var(--subtle);color:var(--soft)">All Devices</span>
            </div>
            <p style="font-size:13.5px;color:var(--muted);margin:0">Bundles both ARM64 and ARMv7 cores in one package if you are unsure of your architecture.</p>
            <div class="dl-file mono">
              <span style="overflow:hidden;text-overflow:ellipsis">${esc(apkUni ? apkUni.name : 'OryvexVPN-android-universal.apk')}</span>
              <span style="flex-shrink:0">${apkUni ? fmtBytes(apkUni.size) : ''}</span>
            </div>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap">
            <a class="btn" href="${apkUni ? esc(apkUni.downloadUrl) : '/download/latest/android-universal'}">${SVG.dl} Universal APK</a>
            <button class="btn btn-sm" data-copy-link="${apkUni ? esc(apkUni.downloadUrl) : '/download/latest/android-universal'}">${SVG.copy}</button>
          </div>
        </div>
      </div>`;
    }

    if (allSlot) {
      allSlot.innerHTML = (state.release.assets && state.release.assets.length)
        ? `<div class="card dl-all-wrap"><div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px"><strong style="font-size:14px">All Direct Downloads (${esc(state.release.tag)})</strong><span class="mono" style="font-size:12px;color:var(--soft)">${state.release.assets.length} builds</span></div>${state.release.assets.map((a) => `<div class="asset-row"><span class="mono" style="overflow:hidden;text-overflow:ellipsis">${esc(a.name)}</span><div style="display:flex;align-items:center;gap:12px;flex-shrink:0"><span class="mono" style="font-size:12px;color:var(--soft)">${fmtBytes(a.size)}</span><button class="icon-btn" style="font-size:12px" data-copy-link="${esc(a.downloadUrl)}">${SVG.copy} Copy URL</button><a class="btn btn-primary btn-sm" href="${esc(a.downloadUrl)}">${SVG.dl} Download</a></div></div>`).join('')}</div>`
        : '';
    }
  }

  function renderScenario() {
    const scenario = SCENARIOS.find((s) => s.id === state.scenarioId) || SCENARIOS[0];
    const recBox = document.getElementById('rec-stage');
    if (recBox) {
      recBox.innerHTML = `<div class="eyebrow" style="margin-bottom:4px">Recommended for ${esc(scenario.label)}</div><div style="font-size:18px;font-weight:800">${esc(scenario.pick)}</div><p style="margin:6px auto 0;font-size:14px;color:var(--muted);max-width:600px">${esc(scenario.detail)}</p>`;
    }
    document.querySelectorAll('[data-pick-route]').forEach((card) => {
      const rid = card.getAttribute('data-pick-route');
      const r = ROUTES.find((x) => x.id === rid);
      if (!r) return;
      const isRec = r.bestFor.includes(state.scenarioId);
      card.classList.toggle('rec', isRec);
      const badge = card.querySelector('.route-tag');
      if (badge) {
        badge.className = 'badge route-tag ' + (isRec ? 'badge-info' : '');
        badge.style.cssText = isRec ? '' : 'background:var(--subtle);color:var(--soft)';
      }
    });
  }

  function renderFlags() {
    const fq = state.flagQuery.trim().toLowerCase();
    const list = ALL_COUNTRIES.filter(([c, n, reg]) => {
      if (state.flagRegion !== 'All' && reg !== state.flagRegion) return false;
      if (fq && !n.toLowerCase().includes(fq) && !c.toLowerCase().includes(fq)) return false;
      return true;
    });
    const grid = document.getElementById('flags-grid');
    const countEl = document.getElementById('flags-count');
    if (countEl) countEl.textContent = list.length + ' / ' + ALL_COUNTRIES.length;
    if (grid) {
      grid.innerHTML = list.length
        ? list.map(([code, name]) => `<div class="flag-pill" data-earth-cc="${code}"><span class="flag-left"><img loading="lazy" src="/assets/flags/${code}.png" alt="${esc(name)}"><span>${esc(name)}</span></span><span class="flag-code">${code.toUpperCase()}</span></div>`).join('')
        : '<p style="font-size:13px;color:var(--soft);margin:18px auto;grid-column:1/-1;text-align:center">No countries match your filter.</p>';
    }
  }

  const SERVICE_ICON_MAP = {
    youtube: 'YouTube.svg', 'youtube music': 'YouTube.svg', yt: 'YouTube.svg',
    google: 'Google.svg', 'google search': 'Google.svg', 'google drive': 'Google.svg',
    gmail: 'Gmail.svg', 'google play': 'GooglePlay.svg', playstore: 'GooglePlay.svg', 'play store': 'GooglePlay.svg',
    telegram: 'Telegram.svg', instagram: 'Instagram.svg', whatsapp: 'WhatsApp.svg',
    x: 'X.svg', twitter: 'X.svg', 'x (twitter)': 'X.svg', 'x / twitter': 'X.svg',
    facebook: 'Facebook.svg', messenger: 'Facebook.svg', discord: 'Discord.svg',
    reddit: 'Reddit.svg', twitch: 'Twitch.svg', spotify: 'Spotify.svg',
    tiktok: 'TikTok.svg', netflix: 'Netflix.svg', github: 'GitHub.svg',
    gitlab: 'GitLab.svg', chatgpt: 'ChatGPT.svg', openai: 'ChatGPT.svg', 'openai / chatgpt': 'ChatGPT.svg',
    claude: 'Claude.svg', anthropic: 'Claude.svg', gemini: 'Gemini.svg',
    signal: 'Signal.svg', soundcloud: 'SoundCloud.svg', wikipedia: 'Wikipedia.svg',
    apple: 'Apple.svg', icloud: 'Apple.svg', amazon: 'Amazon.svg', binance: 'Binance.svg',
    cloudflare: 'Cloudflare.svg', dropbox: 'Dropbox.svg', 'epic games': 'EpicGames.svg', epicgames: 'EpicGames.svg',
    figma: 'Figma.svg', linkedin: 'LinkedIn.svg', medium: 'Medium.svg', microsoft: 'Microsoft.svg',
    notion: 'Notion.svg', patreon: 'Patreon.svg', paypal: 'PayPal.svg', pinterest: 'Pinterest.svg',
    playstation: 'PlayStation.svg', psn: 'PlayStation.svg', slack: 'Slack.svg', snapchat: 'Snapchat.svg',
    steam: 'Steam.svg', vimeo: 'Vimeo.svg', xbox: 'Xbox.svg', zoom: 'Zoom.svg',
    'stack overflow': 'StackOverflow.svg', stackoverflow: 'StackOverflow.svg',
    roblox: 'Roblox.svg', 'riot games': 'RiotGames.svg', riot: 'RiotGames.svg', valorant: 'RiotGames.svg'
  };

  function resolveServiceIcon(name) {
    const raw = String(name || '').trim();
    const low = raw.toLowerCase();
    if (SERVICE_ICON_MAP[low]) return '/assets/services/' + SERVICE_ICON_MAP[low];
    const compact = low.replace(/[^a-z0-9]+/g, '');
    for (const [k, v] of Object.entries(SERVICE_ICON_MAP)) {
      const ck = k.replace(/[^a-z0-9]+/g, '');
      if (compact === ck || (ck.length >= 4 && compact.includes(ck))) return '/assets/services/' + v;
    }
    return '/assets/services/' + encodeURIComponent(raw) + '.svg';
  }

  function renderBypassServices() {
    const q = state.bypassQuery.trim().toLowerCase();
    const list = q ? state.bypassServices.filter((s) => (s.name + ' ' + s.description).toLowerCase().includes(q)) : state.bypassServices;
    const stage = document.getElementById('svc-stage');
    const countEl = document.getElementById('svc-count');
    if (countEl) countEl.textContent = list.length + ' platforms';
    if (stage) {
      stage.innerHTML = list.length
        ? list.map((s) => {
            const iconSrc = resolveServiceIcon(s.name);
            const letter = esc((s.name || '?').trim().charAt(0).toUpperCase());
            return `<div class="svc-card"><div class="svc-icon-wrap"><img class="svc-icon" src="${iconSrc}" alt="${esc(s.name)} icon" loading="lazy" onerror="this.outerHTML='<span class=svc-mono>${letter}</span>'"></div><div class="svc-meta"><div class="svc-head-row"><div class="svc-name">${esc(s.name)}</div><span class="svc-status"><span class="svc-status-dot"></span>Active</span></div><div class="svc-desc">${esc(s.description)}</div></div></div>`;
          }).join('')
        : `<p style="font-size:13px;color:var(--soft);margin:20px auto;grid-column:1/-1;text-align:center">No matching platforms for ${esc(state.bypassRoute)}.</p>`;
    }
  }

  async function loadBypassRoute(routeFolder, animate) {
    state.bypassRoute = routeFolder;
    document.querySelectorAll('[data-bypass-route]').forEach((b) => {
      b.classList.toggle('active', b.getAttribute('data-bypass-route') === routeFolder);
    });
    try {
      const res = await fetch('/api/bypasslist?route=' + encodeURIComponent(routeFolder));
      if (res.ok) {
        const data = await res.json();
        if (Array.isArray(data.services)) state.bypassServices = data.services;
      }
    } catch (_) {}
    const stage = document.getElementById('svc-stage');
    if (animate && stage) swapWithScale(stage, renderBypassServices);
    else renderBypassServices();
  }

  function renderChangelogs() {
    const slot = document.getElementById('changelog-slot');
    if (!slot) return;
    const chgTag = (prefix, rtl) => {
      if (prefix === '+') return `<span class="chg-tag chg-tag-add">${SVG.add}<span>Added</span></span>`;
      if (prefix === '-') return `<span class="chg-tag chg-tag-fix">${SVG.fix}<span>Fixed</span></span>`;
      return `<span class="chg-tag chg-tag-imp">${SVG.imp}<span>Improved</span></span>`;
    };
    slot.innerHTML = state.changelogs.length ? state.changelogs.map((entry) => {
      const open = state.openVersion === entry.version;
      const count = (entry.items || []).length;
      return `<div class="chg-item ${open ? 'is-open' : ''}">
        <button class="chg-btn" data-ver="${esc(entry.version)}">
          <span class="chg-title-wrap">
            <span class="badge badge-info mono">${SVG.tag} v${esc(entry.version)}</span>
            <strong style="font-size:14.5px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${esc(entry.title || 'Release ' + entry.version)}</strong>
          </span>
          <span class="chg-meta">
            ${entry.date ? `<span class="mono" style="display:inline-flex;align-items:center;gap:5px">${SVG.calendar} ${esc(entry.date)}</span>` : ''}
            <span class="badge" style="background:var(--subtle);color:var(--muted)">${count}</span>
            <span class="chg-chev">${SVG.chev}</span>
          </span>
        </button>
        <div class="chg-panel ${open ? 'open' : ''}"><div><div class="chg-body">${(entry.items || []).map((it) => {
          const p = typeof it === 'string' ? '+' : (it.prefix || '*');
          const t = typeof it === 'string' ? it : it.text;
          const rtl = isRtl(t);
          return `<div class="chg-row ${rtl ? 'rtl-text' : ''}" dir="${rtl ? 'rtl' : 'ltr'}">${chgTag(p, rtl)}<span>${esc(t)}</span></div>`;
        }).join('')}</div></div></div>
      </div>`;
    }).join('') : (state.changelogsLoaded
      ? `<div class="card" style="text-align:center;padding:28px"><p style="margin:0 0 12px;font-size:14px;color:var(--muted)">No changelog entries published yet.</p><button class="btn btn-sm" onclick="location.reload()">Refresh</button></div>`
      : `<div class="card" style="text-align:center;padding:28px"><p style="margin:0;font-size:13.5px;color:var(--soft)">Loading changelog…</p></div>`);
  }

  function renderNotices() {
    // Public site keeps the top navbar clean; notices remain live for OryvexVPN apps via /notice/*.txt.
    const slot = document.getElementById('notices-slot');
    if (slot) slot.innerHTML = '';
  }

  function buildPageMain() {
    if (PAGE === 'downloads') {
      return `
        <section class="subpage-hero">
          <div class="wrap">
            <div class="sec-center" style="margin-bottom:0">
              <div id="dl-eyebrow" class="eyebrow">Direct Downloads · ${esc(state.release.tag)}</div>
              <h1>Download OryvexVPN</h1>
              <p class="sec-sub">Fast, direct builds auto-matched for ${esc(DETECTED.label)}—ready to install with zero accounts required.</p>
              <div class="pill-tabs">
                <button class="pill-tab ${state.platform === 'windows' ? 'active' : ''}" data-platform="windows">${SVG.win} Windows (x64)</button>
                <button class="pill-tab ${state.platform === 'android' ? 'active' : ''}" data-platform="android">${SVG.android} Android (APK)</button>
              </div>
            </div>
          </div>
        </section>
        <section class="sec" style="border-top:0;padding-top:20px">
          <div class="wrap">
            <div id="dl-stage"></div>
            <div id="dl-all-slot"></div>
          </div>
        </section>`;
    }

    if (PAGE === 'protocols') {
      return `
        <section class="subpage-hero">
          <div class="wrap">
            <div class="sec-center" style="margin-bottom:0">
              <div class="eyebrow">Censorship-Resistant Architecture</div>
              <h1>Eight resilient protocols</h1>
              <p class="sec-sub">Select your network condition below to highlight the ideal OryvexVPN transport.</p>
              <div class="pill-tabs">
                ${SCENARIOS.map((s) => `<button class="pill-tab ${s.id === state.scenarioId ? 'active' : ''}" data-scenario="${s.id}">${esc(s.label)}</button>`).join('')}
              </div>
            </div>
          </div>
        </section>
        <section class="sec" style="border-top:0;padding-top:20px">
          <div class="wrap">
            <div id="rec-stage" class="rec-box-center"></div>
            <div class="grid-4">
              ${ROUTES.map((r) => `<button class="route-card ${r.id === state.routeId ? 'selected' : ''}" data-pick-route="${r.id}">
                <div>
                  <div style="display:flex;justify-content:space-between;align-items:center;gap:6px">
                    <span style="display:inline-flex;align-items:center;gap:9px"><img class="proto-ic-lg" src="${esc(r.icon)}" alt=""><h3>${esc(r.name)}</h3></span>
                    <span class="badge route-tag">${esc(r.tag)}</span>
                  </div>
                  <p>${esc(r.summary)}</p>
                </div>
                <div style="margin-top:16px;padding-top:12px;border-top:1px solid var(--line)">
                  <div class="bar-row"><span>Speed</span><div class="bar-track"><div class="bar-fill-blue" style="width:${r.speed}%"></div></div></div>
                  <div class="bar-row"><span>Stealth</span><div class="bar-track"><div class="bar-fill-green" style="width:${r.stealth}%"></div></div></div>
                </div>
              </button>`).join('')}
            </div>
          </div>
        </section>`;
    }

    if (PAGE === 'locations') {
      return `
        <section class="subpage-hero">
          <div class="wrap">
            <div class="sec-center" style="margin-bottom:0">
              <div class="eyebrow">Verified Exit Network</div>
              <h1>${ALL_COUNTRIES.length} supported countries</h1>
              <p class="sec-sub">Every exit country supported by OryvexVPN across Europe, Americas, Asia-Pacific, and Middle East &amp; Africa.</p>
              <div class="pill-tabs">
                ${REGIONS.map((reg) => `<button class="pill-tab ${state.flagRegion === reg ? 'active' : ''}" style="padding:7px 14px;font-size:12.5px" data-flag-region="${reg}">${reg === 'MEA' ? 'Middle East &amp; Africa' : reg}</button>`).join('')}
              </div>
            </div>
          </div>
        </section>
        <section class="sec" style="border-top:0;padding-top:20px">
          <div class="wrap">
            <div class="flag-marquee" aria-hidden="true">
              <div class="flag-track">
                ${[...MARQUEE_COUNTRIES, ...MARQUEE_COUNTRIES].map(([c, n]) => `<span class="flag-chip-m"><img src="/assets/flags/${c}.png" alt="">${esc(n)}</span>`).join('')}
              </div>
            </div>
            <div class="search-center">
              <input id="flag-search" class="search-input" type="text" placeholder="Search ${ALL_COUNTRIES.length} countries…">
              <span id="flags-count" class="badge badge-info mono" style="flex-shrink:0">${ALL_COUNTRIES.length} / ${ALL_COUNTRIES.length}</span>
            </div>
            <div class="card"><div class="flags-scroll"><div id="flags-grid" class="flags-grid"></div></div></div>
          </div>
        </section>`;
    }

    if (PAGE === 'bypass') {
      return `
        <section class="subpage-hero">
          <div class="wrap">
            <div class="sec-center" style="margin-bottom:0">
              <div class="eyebrow">Live Service Coverage</div>
              <h1>Live Bypass List</h1>
              <p class="sec-sub">Explore which apps and websites are supported across each OryvexVPN route in real time.</p>
              <div class="pill-tabs">
                ${ROUTES.map((r) => `<button class="pill-tab ${state.bypassRoute === r.folder ? 'active' : ''}" data-bypass-route="${r.folder}"><img class="pill-tab-ic" src="${esc(r.icon)}" alt="" aria-hidden="true"><span>${esc(r.name)}</span></button>`).join('')}
              </div>
            </div>
          </div>
        </section>
        <section class="sec" style="border-top:0;padding-top:20px">
          <div class="wrap">
            <div class="narrow-wrap card">
              <div class="search-row">
                <input id="bypass-input" class="search-input" type="text" placeholder="Search services (YouTube, Telegram, Discord…)">
                <span id="svc-count" class="badge badge-info mono" style="flex-shrink:0">0 services</span>
              </div>
              <div id="svc-stage" class="svc-grid"></div>
            </div>
          </div>
        </section>`;
    }

    if (PAGE === 'changelog') {
      return `
        <section class="subpage-hero">
          <div class="wrap">
            <div class="sec-center" style="margin-bottom:0">
              <div class="eyebrow">Release Notes · <span data-release-tag>${esc(state.release.tag)}</span></div>
              <h1>Changelog</h1>
              <p class="sec-sub">Every new feature, performance upgrade, and reliability fix shipped to Windows and Android.</p>
            </div>
          </div>
        </section>
        <section class="sec" style="border-top:0;padding-top:20px">
          <div class="wrap">
            <div id="changelog-slot" class="narrow-wrap"></div>
          </div>
        </section>`;
    }

    if (PAGE === 'privacy') {
      return `
        <section class="subpage-hero">
          <div class="wrap">
            <div class="sec-center" style="margin-bottom:0">
              <div class="eyebrow">Zero-Log Commitment</div>
              <h1>Privacy Policy</h1>
              <p class="sec-sub">Simple, verifiable privacy guarantees built into every OryvexVPN release.</p>
            </div>
          </div>
        </section>
        <section class="sec" style="border-top:0;padding-top:20px">
          <div class="wrap">
            <div class="card privacy-card">
              <div class="privacy-block">
                <h3>Zero Browsing or Connection Logs</h3>
                <p>OryvexVPN does not collect, store, or transmit your browsing history, DNS queries, traffic destinations, IP addresses, or session timestamps.</p>
              </div>
              <div class="privacy-block">
                <h3>No Analytics or Crash Telemetry</h3>
                <p>Neither the Windows desktop client nor the Android app embeds third-party analytics SDKs, advertising trackers, or background crash reporters. All preferences remain strictly on your device.</p>
              </div>
              <div class="privacy-block">
                <h3>Personal Cloudflare Relay Security</h3>
                <p>When deploying a personal Cloudflare Worker relay for Fox, your Cloudflare API token is kept strictly in memory during deployment and is never written to disk or transmitted anywhere except Cloudflare's API.</p>
              </div>
            </div>
          </div>
        </section>`;
    }

    // Default: HOME PAGE
    return `
      <section class="hero">
        <div class="wrap">
          <div class="hero-center">
            <img class="hero-logo" src="/assets/icons/icon-256.png" alt="" aria-hidden="true">
            <div class="detected-row">
              <span class="eyebrow-pill"><span class="dot"></span>OryvexVPN <span data-release-tag>${esc(state.release.tag)}</span></span>
              <span class="detect-pill">${DETECTED.icon} Detected: ${esc(DETECTED.label)}</span>
            </div>
            <h1><span data-cfg="hero_title">High-speed VPN built for</span> <span class="accent-text" data-cfg="hero_accent">privacy and freedom.</span></h1>
            <p class="lead" data-cfg="hero_subtitle">Protect your connection and bypass network restrictions on Windows and Android with eight resilient protocols—including WireGuard, HTTP/3 MASQUE, double-hop MASQUE², Gool, Fox, Towix Core, and zero-hop DPI Bypass.</p>
            <div class="hero-ctas">
              <a class="btn btn-primary btn-lg" data-primary-dl href="${esc(DETECTED.shortcut)}">${DETECTED.icon} ${esc(DETECTED.cta)}</a>
              <a class="btn btn-lg" href="/downloads">All Platforms &amp; Links</a>
            </div>
            <div class="trust-strip">
              <span class="trust-item">${SVG.check} Strict no-logs policy</span>
              <span class="trust-item">${SVG.check} 8 built-in protocols</span>
              <span class="trust-item">${SVG.check} Direct edge downloads</span>
            </div>
          </div>

          <div class="metrics-band">
            <a href="/protocols" class="metric-tile"><div class="metric-num">7</div><div class="metric-lbl">Resilient VPN &amp; DPI Protocols</div></a>
            <a href="/locations" class="metric-tile"><div class="metric-num">${ALL_COUNTRIES.length}</div><div class="metric-lbl">Supported Exit Countries</div></a>
            <a href="/privacy" class="metric-tile"><div class="metric-num">0</div><div class="metric-lbl">Logs, Trackers, or Telemetry</div></a>
          </div>
        </div>
      </section>

            <section id="about" class="sec sec-alt">
        <div class="wrap reveal">
          <div class="sec-center">
            <div class="eyebrow" data-cfg="about_eyebrow">About Our Platform</div>
            <h2 data-cfg="about_title">Built for resilient, independent access</h2>
            <p class="sec-sub" data-cfg="about_subtitle">OryvexVPN combines a lightweight native client with a Cloudflare Edge backend so updates, notices, changelogs, and Bypass Lists stay fast and reachable everywhere.</p>
          </div>
          <div class="grid-3">
            <div class="card stagger-item">
              <div class="feat-ic">${SVG.globe}</div>
              <h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800" data-cfg="about_card1_title">Global Edge Delivery</h3>
              <p style="margin:0;font-size:13.8px;color:var(--muted)" data-cfg="about_card1_desc">Downloads, live notices, and Bypass Lists are served directly from Cloudflare Edge with zero third-party mirrors or tracking scripts.</p>
            </div>
            <div class="card stagger-item">
              <div class="feat-ic">${SVG.shieldCheck}</div>
              <h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800" data-cfg="about_card2_title">Privacy-First Architecture</h3>
              <p style="margin:0;font-size:13.8px;color:var(--muted)" data-cfg="about_card2_desc">Zero user accounts required for core routes, zero analytics SDKs, and strictly local configuration across Windows and Android.</p>
            </div>
            <div class="card stagger-item">
              <div class="feat-ic">${SVG.layers}</div>
              <h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800" data-cfg="about_card3_title">Continuous Protocol Evolution</h3>
              <p style="margin:0;font-size:13.8px;color:var(--muted)" data-cfg="about_card3_desc">From WireGuard and HTTP/3 MASQUE to double-hop MASQUE², Gool, Fox, and DPI Bypass—designed to adapt as network filters change.</p>
            </div>
          </div>
        </div>
      </section>

      <section id="steps-sec" class="sec">
        <div class="wrap reveal">
          <div class="sec-center">
            <div class="eyebrow">Simple Setup</div>
            <h2>Protected in three steps</h2>
            <p class="sec-sub">No accounts required for core routes, no complex configs—install and connect in seconds.</p>
          </div>
          <div class="steps-grid">
            <div class="step-card stagger-item">
              <div class="step-num">01</div>
              <h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800">Download for your OS</h3>
              <p style="margin:0;font-size:13.5px;color:var(--muted)">Grab the direct Windows x64 installer or Android APK matched to your device.</p>
            </div>
            <div class="step-card stagger-item">
              <div class="step-num">02</div>
              <h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800">Select Auto or a Route</h3>
              <p style="margin:0;font-size:13.5px;color:var(--muted)">Stay on Auto for smart failover, or pick WireGuard, MASQUE, MASQUE², Gool, Bypass, or Fox.</p>
            </div>
            <div class="step-card stagger-item">
              <div class="step-num">03</div>
              <h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800">Tap Connect &amp; Go</h3>
              <p style="margin:0;font-size:13.5px;color:var(--muted)">Enjoy encrypted, zero-log browsing with automatic live Bypass List updates.</p>
            </div>
          </div>
        </div>
      </section>

      <section class="sec">
        <div class="wrap reveal">
          <div class="sec-center">
            <div class="eyebrow">Why OryvexVPN</div>
            <h2>Privacy by design, speed without compromise</h2>
            <p class="sec-sub">Built from the ground up with matte simplicity, zero tracking, and resilient multi-route connectivity.</p>
          </div>
          <div class="grid-3">
            ${PILLARS.map((c) => `<div class="card stagger-item"><div class="feat-ic">${c.icon}</div><h3 style="margin:0 0 8px;font-size:16.5px;font-weight:800">${esc(c.title)}</h3><p style="margin:0;font-size:13.8px;color:var(--muted)">${esc(c.desc)}</p></div>`).join('')}
          </div>
        </div>
      </section>

      <section id="faq" class="sec sec-alt">
        <div class="wrap reveal">
          <div class="sec-center">
            <div class="eyebrow">Questions &amp; Answers</div>
            <h2>Frequently asked questions</h2>
            <p class="sec-sub">Quick answers about downloads, privacy, and multi-route connectivity.</p>
          </div>
          <div id="faq-slot" class="narrow-wrap">
            ${FAQS.map((item, idx) => `<div class="chg-item ${idx === 0 ? 'is-open' : ''}">
              <button class="chg-btn" data-faq="${idx}">
                <strong style="font-size:14.5px">${esc(item.q)}</strong>
                <span class="chg-chev">${SVG.chev}</span>
              </button>
              <div class="chg-panel ${idx === 0 ? 'open' : ''}"><div><div class="chg-body"><p style="margin:0;font-size:13.8px;color:var(--muted);line-height:1.68">${esc(item.a)}</p></div></div></div>
            </div>`).join('')}
          </div>
        </div>
      </section>

      <section id="creator" class="sec">
        <div class="wrap reveal">
          <div class="sec-center">
            <div class="eyebrow">Creator &amp; Maintainer</div>
            <h2>Built with focus on privacy</h2>
            <p class="sec-sub">Designed, engineered, and maintained independently for fast, reliable access without corporate tracking.</p>
          </div>
          <div class="creator-card stagger-item">
            <div class="creator-left">
              <div class="creator-avatar" aria-hidden="true">${SVG.creatorMark}</div>
              <div>
                <div style="display:flex;align-items:center;gap:9px;flex-wrap:wrap">
                  <h3 style="margin:0;font-size:20px;font-weight:800" data-cfg="creator_name">Muvixo</h3>
                  <span class="badge badge-info" data-cfg="creator_badge">Creator &amp; Lead Developer</span>
                </div>
                <p style="margin:6px 0 0;font-size:13.8px;color:var(--muted);max-width:460px">
                  <span data-cfg="creator_bio">Creator of OryvexVPN—crafting resilient multi-route networking, clean matte interfaces, and edge-accelerated privacy tools for Windows and Android.</span>
                </p>
                <div class="creator-chips">
                  <span class="creator-chip">Multi-Route Core</span>
                  <span class="creator-chip">Windows &amp; Android</span>
                  <span class="creator-chip">Cloudflare Edge</span>
                  <span class="creator-chip">Zero-Log Design</span>
                </div>
              </div>
            </div>
            <div class="creator-actions">
              <a class="btn btn-primary btn-sm" data-primary-dl href="${esc(DETECTED.shortcut)}">${DETECTED.icon} Download App</a>
              <a class="btn btn-sm" href="/protocols">Explore Protocols</a>
            </div>
          </div>
        </div>
      </section>

      <section class="sec sec-alt">
        <div class="wrap reveal">
          <div class="cta-banner stagger-item">
            <img class="hero-logo" style="width:52px;height:52px;margin-bottom:16px" src="/assets/icons/icon-256.png" alt="" aria-hidden="true">
            <h2 style="margin-bottom:10px" data-cfg="cta_title">Take back your privacy today</h2>
            <p class="sec-sub" style="margin:0 auto 24px">Download OryvexVPN <span data-release-tag>${esc(state.release.tag)}</span> directly for ${esc(DETECTED.label)} and stay connected on any network.</p>
            <div class="hero-ctas" style="margin-bottom:0">
              <a class="btn btn-primary btn-lg" data-primary-dl href="${esc(DETECTED.shortcut)}">${DETECTED.icon} ${esc(DETECTED.cta)}</a>
              <a class="btn btn-lg" href="/downloads">View All Builds</a>
            </div>
          </div>
        </div>
      </section>`;
  }

  function mountShell() {
    const root = document.getElementById('root') || document.getElementById('app');
    if (!root) return;

    root.innerHTML = `
      <div id="maint-slot"></div>
      <div id="notices-slot"></div>
      <div class="topbar-wrap">
        <header class="topbar">
          <div class="nav-row">
            <div class="brand-group">
              <a class="brand" href="/">
                <img class="brand-icon" src="/assets/icons/icon-256.png" alt="" aria-hidden="true">
                <span class="brand-name">OryvexVPN</span>
              </a>
              <span class="ver-pill mono hide-sm" data-release-tag>${esc(state.release.tag)}</span>
            </div>
            <nav class="nav-links" aria-label="Primary navigation">
              ${NAV_ITEMS.map(([id, href, label]) => `<a href="${href}" class="${PAGE === id ? 'is-active' : ''}">${label}</a>`).join('')}
            </nav>
            <div class="nav-actions">
              <button class="theme-switch" id="btn-theme" aria-label="Toggle theme">
                <span class="theme-ic theme-ic-sun">${SVG.sun}</span>
                <span class="theme-ic theme-ic-moon">${SVG.moon}</span>
              </button>
              <a class="btn btn-contrast btn-sm hide-sm" data-primary-dl href="${esc(DETECTED.shortcut)}">${DETECTED.icon} Download</a>
              <button class="icon-btn mobile-toggle" id="btn-menu" aria-label="Open menu">${SVG.menu}</button>
            </div>
          </div>
        </header>
      </div>

      <div id="drawer-root" class="drawer-root" aria-hidden="true">
        <div class="drawer-backdrop" data-close-drawer="1"></div>
        <aside class="side-drawer" role="dialog" aria-label="Navigation menu">
          <div>
            <div class="drawer-head">
              <a class="brand" href="/"><img class="brand-icon" src="/assets/icons/icon-256.png" alt="" aria-hidden="true"><span class="brand-name">OryvexVPN</span></a>
              <button class="icon-btn" data-close-drawer="1" aria-label="Close menu">${SVG.close}</button>
            </div>
            <div class="drawer-nav">
              ${NAV_ITEMS.map(([id, href, label]) => `<a href="${href}" class="drawer-link ${PAGE === id ? 'is-active' : ''}"><span>${label}</span>${SVG.chev}</a>`).join('')}
              <a href="/privacy" class="drawer-link ${PAGE === 'privacy' ? 'is-active' : ''}"><span>Privacy Policy</span>${SVG.chev}</a>
            </div>
          </div>
          <div class="drawer-foot">
            <a class="btn btn-primary" style="width:100%" data-primary-dl href="${esc(DETECTED.shortcut)}">${DETECTED.icon} ${esc(DETECTED.cta)}</a>
            <button class="btn btn-sm" style="width:100%" data-toggle-theme="1">${state.dark ? SVG.sun + '<span>Switch to Light Theme</span>' : SVG.moon + '<span>Switch to Dark Theme</span>'}</button>
          </div>
        </aside>
      </div>

      <main id="top">${buildPageMain()}</main>

      <div class="footer-wrap">
        <footer class="site-footer">
          <div class="wrap">
            <div class="foot-grid">
              <div class="foot-brand-col">
                <a class="brand" href="/">
                  <img class="brand-icon" src="/assets/icons/icon-256.png" alt="" aria-hidden="true">
                  <span class="brand-name">OryvexVPN</span>
                </a>
                <p class="foot-tagline" data-cfg="footer_tagline">Private multi-route VPN for Windows &amp; Android with 8 built-in connection engines and zero tracking.</p>
                <div class="foot-tags">
                  <span class="ver-pill">Windows x64</span>
                  <span class="ver-pill">Android 7.0+</span>
                  <span class="ver-pill mono" data-release-tag>${esc(state.release.tag)}</span>
                </div>
              </div>
              <div class="foot-col">
                <div class="foot-col-title">Platform</div>
                <a href="/">Home</a>
                <a href="/downloads">Downloads</a>
                <a href="/protocols">Protocols</a>
                <a href="/locations">Locations</a>
              </div>
              <div class="foot-col">
                <div class="foot-col-title">Resources</div>
                <a href="/bypass">Bypass List</a>
                <a href="/changelog">Changelog</a>
                <a href="/privacy">Privacy Policy</a>
              </div>
              <div class="foot-col">
                <div class="foot-col-title">Direct Builds</div>
                <a href="/download/latest/windows-installer">Windows Installer (.exe)</a>
                <a href="/download/latest/windows-portable">Windows Portable (.zip)</a>
                <a href="/download/latest/android-arm64">Android ARM64 (.apk)</a>
                <a href="/download/latest/android-armv7">Android ARMv7 (.apk)</a>
                <a href="/download/latest/android-universal">Android Universal (.apk)</a>
              </div>
            </div>
            <div class="foot-bottom">
              <span class="mono">OryvexVPN · Created by <span class="creator-by" data-cfg="creator_name">Muvixo</span></span>
              <div class="foot-status-row">
                <span class="status-pill"><span class="status-dot"></span>All systems operational</span>
                <a class="btn btn-contrast btn-sm" data-primary-dl href="${esc(DETECTED.shortcut)}">${DETECTED.icon} Get OryvexVPN</a>
              </div>
            </div>
          </div>
        </footer>
      </div>
    `;

    // Render page-specific dynamic sections
    if (PAGE === 'downloads') renderDownloads();
    if (PAGE === 'protocols') renderScenario();
    if (PAGE === 'locations') renderFlags();
    if (PAGE === 'bypass') renderBypassServices();
    if (PAGE === 'changelog') renderChangelogs();
    if (window.hidePageLoader) window.hidePageLoader();

    const closeSideDrawer = () => {
      const dr = document.getElementById('drawer-root');
      if (dr) { dr.classList.remove('open'); dr.setAttribute('aria-hidden', 'true'); }
      document.body.style.overflow = '';
    };
    const openSideDrawer = () => {
      const dr = document.getElementById('drawer-root');
      if (dr) { dr.classList.add('open'); dr.setAttribute('aria-hidden', 'false'); }
      document.body.style.overflow = 'hidden';
    };

    root.addEventListener('click', (e) => {
      if (e.target.closest('[data-close-drawer]')) { closeSideDrawer(); return; }

      const themeTrigger = e.target.closest('#btn-theme') || e.target.closest('[data-toggle-theme]');
      if (themeTrigger) { toggleThemeAnimated(themeTrigger); return; }

      if (e.target.closest('#btn-menu')) {
        const dr = document.getElementById('drawer-root');
        if (dr && dr.classList.contains('open')) closeSideDrawer();
        else openSideDrawer();
        return;
      }

      const platBtn = e.target.closest('[data-platform]');
      if (platBtn) {
        const next = platBtn.getAttribute('data-platform');
        if (next === state.platform) return;
        state.platform = next;
        document.querySelectorAll('[data-platform]').forEach((b) => b.classList.toggle('active', b.getAttribute('data-platform') === next));
        swapWithScale(document.getElementById('dl-stage'), renderDownloads);
        return;
      }

      const scenBtn = e.target.closest('[data-scenario]');
      if (scenBtn) {
        const next = scenBtn.getAttribute('data-scenario');
        if (next === state.scenarioId) return;
        state.scenarioId = next;
        document.querySelectorAll('[data-scenario]').forEach((b) => b.classList.toggle('active', b.getAttribute('data-scenario') === next));
        swapWithScale(document.getElementById('rec-stage'), renderScenario);
        return;
      }

      const routeCard = e.target.closest('[data-pick-route]');
      if (routeCard) {
        state.routeId = routeCard.getAttribute('data-pick-route');
        document.querySelectorAll('[data-pick-route]').forEach((c) => c.classList.toggle('selected', c.getAttribute('data-pick-route') === state.routeId));
        const r = ROUTES.find((x) => x.id === state.routeId);
        if (r) showToast('Selected ' + r.name);
        return;
      }

      const regBtn = e.target.closest('[data-flag-region]');
      if (regBtn) {
        const next = regBtn.getAttribute('data-flag-region');
        if (next === state.flagRegion) return;
        state.flagRegion = next;
        document.querySelectorAll('[data-flag-region]').forEach((b) => b.classList.toggle('active', b.getAttribute('data-flag-region') === next));
        swapWithScale(document.getElementById('flags-grid'), renderFlags);
        return;
      }

      const bypBtn = e.target.closest('[data-bypass-route]');
      if (bypBtn) {
        const next = bypBtn.getAttribute('data-bypass-route');
        if (next === state.bypassRoute) return;
        loadBypassRoute(next, true);
        return;
      }

      const verBtn = e.target.closest('[data-ver]');
      if (verBtn) {
        const v = verBtn.getAttribute('data-ver');
        state.openVersion = state.openVersion === v ? '' : v;
        document.querySelectorAll('.chg-item').forEach((item) => {
          const btn = item.querySelector('[data-ver]');
          const panel = item.querySelector('.chg-panel');
          const isOpen = btn && btn.getAttribute('data-ver') === state.openVersion;
          item.classList.toggle('is-open', Boolean(isOpen));
          if (panel) panel.classList.toggle('open', Boolean(isOpen));
        });
        return;
      }

      const faqBtn = e.target.closest('[data-faq]');
      if (faqBtn) {
        const item = faqBtn.closest('.chg-item');
        const panel = item ? item.querySelector('.chg-panel') : null;
        if (item && panel) {
          const willOpen = !item.classList.contains('is-open');
          item.classList.toggle('is-open', willOpen);
          panel.classList.toggle('open', willOpen);
        }
        return;
      }

      const copyTxtBtn = e.target.closest('[data-copy-text]');
      if (copyTxtBtn) {
        copyText(copyTxtBtn.getAttribute('data-copy-text'), 'Copied email address');
        return;
      }

      const copyBtn = e.target.closest('[data-copy-link]');
      if (copyBtn) {
        const relPath = copyBtn.getAttribute('data-copy-link');
        const fullUrl = relPath.startsWith('http') ? relPath : (window.location.origin + relPath);
        copyText(fullUrl, 'Copied download link');
        return;
      }

      const dismissBtn = e.target.closest('[data-dismiss]');
      if (dismissBtn) {
        const card = dismissBtn.closest('.notice-card');
        if (card) {
          card.classList.add('leaving');
          setTimeout(() => {
            card.remove();
            const stack = document.querySelector('.notices-stack');
            if (stack && stack.children.length === 0) {
              const slot = document.getElementById('notices-slot');
              if (slot) slot.innerHTML = '';
            }
          }, 260);
        }
        return;
      }
    });

    const flagInput = document.getElementById('flag-search');
    if (flagInput) flagInput.addEventListener('input', (e) => { state.flagQuery = e.target.value; renderFlags(); });
    const bypInput = document.getElementById('bypass-input');
    if (bypInput) bypInput.addEventListener('input', (e) => { state.bypassQuery = e.target.value; renderBypassServices(); });

    window.addEventListener('keydown', (ev) => {
      if (ev.key === 'Escape') closeSideDrawer();
    });
  }

  function initScrollPolish() {
    const header = document.querySelector('header.topbar');
    const reveals = document.querySelectorAll('.reveal');
    if ('IntersectionObserver' in window) {
      const io = new IntersectionObserver((entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('in-view');
            io.unobserve(entry.target);
          }
        });
      }, { threshold: 0.08, rootMargin: '0px 0px -30px 0px' });
      reveals.forEach((el) => io.observe(el));
    } else {
      reveals.forEach((el) => el.classList.add('in-view'));
    }
    const onScroll = () => {
      if (header) header.classList.toggle('scrolled', window.scrollY > 12);
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();
  }

  function cleanLegacyText(val) {
    return String(val || '')
      .replace(/eight resilient protocols—including WireGuard, HTTP\/3 MASQUE, Tor bridges, and zero-hop DPI Bypass\.?/gi, 'seven resilient protocols—including WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, and zero-hop DPI Bypass.')
      .replace(/8 built-in protocols/gi, '8 built-in protocols')
      .replace(/8 built-in connection engines/gi, '8 built-in connection engines')
      .replace(/Tor bridges,\s*/gi, 'Gool, Fox, ')
      .replace(/,\s*Tor with bridges/gi, ', Gool, Fox')
      .replace(/\bTor\b\s*(?:bridges|with bridges)?/gi, 'Gool');
  }

  function applyBootstrap(data) {
    if (!data) return;
    if (data.release && data.release.tag) {
      state.release = data.release;
      updatePrimaryLinks();
      if (PAGE === 'downloads') renderDownloads();
    }
    if (Array.isArray(data.notices)) {
      renderNotices(data.notices);
    }
    if (data.maintenance && data.maintenance.active) {
      const slot = document.getElementById('maint-slot');
      if (slot) {
        const rtl = isRtl(data.maintenance.title + ' ' + data.maintenance.message);
        slot.innerHTML = `<div class="maint-bar"><div class="wrap rtl-text" dir="${rtl ? 'rtl' : 'ltr'}" style="display:flex;justify-content:space-between;gap:12px;flex-wrap:wrap"><span style="display:inline-flex;align-items:center;gap:7px">${SVG.warn}<strong>${esc(data.maintenance.title || 'Maintenance Active')}</strong></span><span>${esc(data.maintenance.message)}</span></div></div>`;
      }
    }
    if (data.settings) {
      const s = data.settings;
      document.querySelectorAll('[data-cfg]').forEach((el) => {
        const k = el.getAttribute('data-cfg');
        if (s[k]) el.textContent = cleanLegacyText(s[k]);
      });
      if (s.creator_chips) {
        const box = document.querySelector('.creator-chips');
        if (box) {
          box.innerHTML = s.creator_chips.split(',').map((c) => c.trim()).filter(Boolean)
            .map((c) => `<span class="creator-chip">${esc(c)}</span>`).join('');
        }
      }
      const toggleVis = (id, flag) => { const el = document.getElementById(id); if (el && flag === '0') el.style.display = 'none'; };
      toggleVis('about', s.show_about);
      toggleVis('steps-sec', s.show_steps);
      toggleVis('creator', s.show_creator);
      toggleVis('faq', s.show_faq);
      if (s.show_marquee === '0') {
        const mq = document.querySelector('.flag-marquee');
        if (mq) mq.style.display = 'none';
      }
    }
    if (Array.isArray(data.faqs) && data.faqs.length) {
      const fSlot = document.getElementById('faq-slot');
      if (fSlot) {
        fSlot.innerHTML = data.faqs.map((item, idx) => `<div class="chg-item ${idx === 0 ? 'is-open' : ''}"><button class="chg-btn" data-faq="${idx}"><strong style="font-size:14.5px">${esc(item.question)}</strong><span class="chg-chev">${SVG.chev}</span></button><div class="chg-panel ${idx === 0 ? 'open' : ''}"><div><div class="chg-body"><p style="margin:0;font-size:13.8px;color:var(--muted);line-height:1.68">${esc(cleanLegacyText(item.answer))}</p></div></div></div></div>`).join('');
      }
    }
    if (PAGE === 'bypass' && Array.isArray(data.bypassServices)) {
      state.bypassServices = data.bypassServices;
      renderBypassServices();
    }
    if (PAGE === 'changelog') {
      if (Array.isArray(data.changelogs) && data.changelogs.length) {
        state.changelogs = data.changelogs;
        state.openVersion = data.changelogs[0].version;
      } else if (!state.changelogs.length) {
        state.changelogs = [{
          version: (state.release && state.release.tag || '2.0.0').replace(/^v/, ''),
          release_date: '2026-11-23',
          title: 'Release 2.0.0 — 3D Earth Connect, Live Fox Quota & Material 3 Site',
          items: [
            { prefix: '+', text: 'Upgraded the Connect button to a 3D Earth globe with live crackling electric arc animation' },
            { prefix: '+', text: 'Added universal exit country flags across all 8 routes (Auto, WireGuard, MASQUE, MASQUE², Gool, Bypass, Fox, Towix)' },
            { prefix: '*', text: 'Fixed real-time Fox Data Allowance usage tracking with live polling and Guardian refresh' },
            { prefix: '-', text: 'Focused unified Full-edition builds for a faster, unified Windows 10/11 & Android 7.0+ release' }
          ]
        }];
        state.openVersion = state.changelogs[0].version;
      }
      state.changelogsLoaded = true;
      renderChangelogs();
    }
  }

  async function hydrateFromWorker() {
    const cacheKey = 'oryvex-boot-v2:' + PAGE;
    try {
      const raw = sessionStorage.getItem(cacheKey);
      if (raw) {
        const cached = JSON.parse(raw);
        if (cached && cached.ts && Date.now() - cached.ts < 60000 && cached.data) {
          applyBootstrap(cached.data);
          return;
        }
      }
    } catch (_) {}

    try {
      const res = await fetch('/api/bootstrap?page=' + encodeURIComponent(PAGE));
      if (!res.ok) return;
      const data = await res.json();
      applyBootstrap(data);
      try { sessionStorage.setItem(cacheKey, JSON.stringify({ ts: Date.now(), data })); } catch (_) {}
    } catch (_) {
      if (PAGE === 'changelog' && !state.changelogsLoaded) {
        applyBootstrap({ changelogs: [] });
      }
    }
  }

  // Pre-hydrate state synchronously from 60s sessionStorage cache BEFORE mountShell() so zero double-render occurs
  let hasFreshCache = false;
  let cachedBoot = null;
  try {
    const raw = sessionStorage.getItem('oryvex-boot-v2:' + PAGE);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && parsed.ts && Date.now() - parsed.ts < 60000 && parsed.data) {
        cachedBoot = parsed.data;
        hasFreshCache = true;
        if (cachedBoot.release && cachedBoot.release.tag) state.release = cachedBoot.release;
        if (PAGE === 'bypass' && Array.isArray(cachedBoot.bypassServices)) state.bypassServices = cachedBoot.bypassServices;
        if (PAGE === 'changelog' && Array.isArray(cachedBoot.changelogs) && cachedBoot.changelogs.length) {
          state.changelogs = cachedBoot.changelogs;
          state.openVersion = cachedBoot.changelogs[0].version;
        }
      }
    }
  } catch (_) {}


  /* =========================================================================
     INTERACTIVE 3D EARTH MODEL WITH STAMPED COUNTRY FLAGS (Flat Matte Canvas)
     Zero gradients, zero shadows, zero glow — crisp vector continents + real flags
     ========================================================================= */
  const EARTH_COORDS = {
    de: [51.1, 10.4, 'Germany'], nl: [52.1, 5.3, 'Netherlands'], fr: [46.2, 2.2, 'France'],
    se: [60.1, 18.6, 'Sweden'], ch: [46.8, 8.2, 'Switzerland'], fi: [61.9, 25.7, 'Finland'],
    ro: [45.9, 24.9, 'Romania'], at: [47.5, 14.5, 'Austria'], lu: [49.8, 6.1, 'Luxembourg'],
    no: [60.5, 8.5, 'Norway'], gb: [55.3, -3.4, 'United Kingdom'], pl: [51.9, 19.1, 'Poland'],
    cz: [49.8, 15.5, 'Czechia'], is: [64.9, -19.0, 'Iceland'], es: [40.4, -3.7, 'Spain'],
    it: [41.8, 12.6, 'Italy'], ua: [48.4, 31.2, 'Ukraine'], hu: [47.2, 19.5, 'Hungary'],
    be: [50.5, 4.5, 'Belgium'], ie: [53.4, -8.2, 'Ireland'], pt: [39.4, -8.2, 'Portugal'],
    gr: [39.1, 21.8, 'Greece'], dk: [56.2, 9.5, 'Denmark'], ru: [61.5, 95.0, 'Russia'],
    us: [39.8, -98.5, 'United States'], ca: [56.1, -106.3, 'Canada'], br: [-14.2, -51.9, 'Brazil'],
    ar: [-38.4, -63.6, 'Argentina'], cl: [-35.7, -71.5, 'Chile'], mx: [23.6, -102.5, 'Mexico'],
    co: [4.6, -74.3, 'Colombia'], pe: [-9.2, -75.0, 'Peru'],
    sg: [1.35, 103.8, 'Singapore'], jp: [36.2, 138.2, 'Japan'], hk: [22.3, 114.2, 'Hong Kong'],
    au: [-25.3, 133.8, 'Australia'], in: [20.6, 78.9, 'India'], tw: [23.7, 121.0, 'Taiwan'],
    kr: [35.9, 127.8, 'South Korea'], nz: [-40.9, 174.9, 'New Zealand'], th: [15.9, 100.9, 'Thailand'],
    my: [4.2, 101.9, 'Malaysia'], id: [-0.8, 113.9, 'Indonesia'], vn: [14.1, 108.3, 'Vietnam'],
    za: [-30.6, 22.9, 'South Africa'], tr: [38.9, 35.2, 'Turkey'], ae: [23.4, 53.8, 'UAE'],
    il: [31.0, 34.8, 'Israel'], ge: [42.3, 43.3, 'Georgia'], kz: [48.0, 66.9, 'Kazakhstan']
  };

  // Simplified 12-continent polygon outlines [lat, lon]
  const EARTH_CONTINENTS = [
    [[70,-162],[68,-135],[60,-125],[55,-130],[48,-124],[34,-118],[22,-106],[15,-92],[9,-79],[20,-87],[28,-81],[36,-76],[44,-66],[52,-56],[60,-65],[68,-82],[71,-120]],
    [[11,-74],[10,-62],[2,-50],[-6,-35],[-22,-41],[-35,-57],[-54,-68],[-46,-74],[-18,-71],[-4,-81]],
    [[70,25],[60,30],[54,20],[52,5],[44,-9],[36,-6],[42,5],[44,14],[38,24],[45,30],[52,38],[64,40]],
    [[36,-6],[37,10],[31,32],[12,44],[2,45],[-10,40],[-26,33],[-34,19],[-18,12],[4,9],[6,-8],[15,-17],[28,-13]],
    [[68,42],[72,95],[68,140],[60,162],[45,142],[35,128],[22,114],[10,106],[1,104],[15,97],[22,88],[8,77],[24,68],[26,56],[36,36],[42,42],[54,48]],
    [[-12,130],[-14,142],[-26,153],[-38,146],[-35,136],[-34,115],[-22,114]],
    [[76,-42],[72,-22],[61,-44],[68,-54]],
    [[58,-5],[54,-2],[50,-5],[51,1],[55,0]],
    [[44,144],[36,140],[31,131],[34,136],[40,141]]
  ];

  function initEarthGlobe() {
    const canvas = document.getElementById('earth-canvas');
    if (!canvas || !canvas.getContext) return;
    const ctx = canvas.getContext('2d');
    const stage = document.getElementById('earth-stage');
    const flagImgs = {};
    const featuredPins = ['de','nl','us','gb','jp','sg','ch','ca','au','fr','se','br','tr','ae','za','kr','in','pl'];
    featuredPins.forEach((cc) => {
      const im = new Image();
      im.src = '/assets/flags/' + cc + '.png';
      flagImgs[cc] = im;
    });

    let rotLon = -10.4 * Math.PI / 180;
    let rotLat = 32 * Math.PI / 180;
    let targetLon = null;
    let targetLat = null;
    let activeCC = 'de';
    let dragging = false;
    let lastX = 0, lastY = 0;
    let hovered = false;
    let electricAngle = 0;

    function focusCountry(cc) {
      const code = String(cc || '').toLowerCase();
      const info = EARTH_COORDS[code];
      if (!info) return;
      activeCC = code;
      if (!flagImgs[code]) {
        const im = new Image();
        im.src = '/assets/flags/' + code + '.png';
        flagImgs[code] = im;
      }
      targetLat = Math.max(-0.95, Math.min(0.95, info[0] * Math.PI / 180));
      targetLon = -info[1] * Math.PI / 180;
      const af = document.getElementById('earth-active-flag');
      const an = document.getElementById('earth-active-name');
      if (af) af.src = '/assets/flags/' + code + '.png';
      if (an) an.textContent = info[2] + ' · ' + code.toUpperCase();
      document.querySelectorAll('[data-earth-cc]').forEach((b) => {
        b.classList.toggle('is-active', b.getAttribute('data-earth-cc') === code);
      });
    }

    document.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-earth-cc]');
      if (btn) focusCountry(btn.getAttribute('data-earth-cc'));
    });

    if (stage) {
      stage.addEventListener('mouseenter', () => { hovered = true; });
      stage.addEventListener('mouseleave', () => { hovered = false; dragging = false; });
      stage.addEventListener('pointerdown', (e) => {
        dragging = true;
        targetLon = null;
        targetLat = null;
        lastX = e.clientX;
        lastY = e.clientY;
        stage.setPointerCapture(e.pointerId);
      });
      stage.addEventListener('pointermove', (e) => {
        if (!dragging) return;
        const dx = e.clientX - lastX;
        const dy = e.clientY - lastY;
        lastX = e.clientX;
        lastY = e.clientY;
        rotLon += dx * 0.0075;
        rotLat = Math.max(-1.05, Math.min(1.05, rotLat + dy * 0.0065));
      });
      stage.addEventListener('pointerup', () => { dragging = false; });
    }

    function project(latDeg, lonDeg, cx, cy, r) {
      const lat = latDeg * Math.PI / 180;
      const lon = lonDeg * Math.PI / 180 + rotLon;
      const cosLat = Math.cos(lat), sinLat = Math.sin(lat);
      const cosLon = Math.cos(lon), sinLon = Math.sin(lon);
      const cosR = Math.cos(rotLat), sinR = Math.sin(rotLat);
      const x = r * cosLat * sinLon;
      const y0 = -r * sinLat;
      const z0 = r * cosLat * cosLon;
      const y = y0 * cosR + z0 * sinR;
      const z = -y0 * sinR + z0 * cosR;
      return { x: cx + x, y: cy + y, z };
    }

    function drawFrame() {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const rect = canvas.getBoundingClientRect();
      const size = Math.max(240, Math.round(rect.width || 380));
      if (canvas.width !== size * dpr || canvas.height !== size * dpr) {
        canvas.width = size * dpr;
        canvas.height = size * dpr;
      }
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, size, size);

      const isLight = !state.dark;
      const cx = size / 2;
      const cy = size / 2 - 10;
      const r = size * 0.37;

      // Smooth auto-spin or target easing
      if (targetLon !== null && targetLat !== null) {
        let dLon = targetLon - rotLon;
        while (dLon > Math.PI) dLon -= Math.PI * 2;
        while (dLon < -Math.PI) dLon += Math.PI * 2;
        rotLon += dLon * 0.085;
        rotLat += (targetLat - rotLat) * 0.085;
        if (Math.abs(dLon) < 0.003 && Math.abs(targetLat - rotLat) < 0.003) {
          targetLon = null; targetLat = null;
        }
      } else if (!dragging && !hovered) {
        rotLon += 0.0032;
      }
      electricAngle += 0.025;

      // Flat solid ocean sphere
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.fillStyle = isLight ? '#DCE8FF' : '#0A162B';
      ctx.fill();

      // Clip interior for graticule + continents + stamped flags
      ctx.save();
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.clip();

      // Subtle flat latitude/longitude grid lines
      ctx.strokeStyle = isLight ? '#C5D8FA' : '#132442';
      ctx.lineWidth = 1;
      for (let lat = -60; lat <= 60; lat += 30) {
        ctx.beginPath();
        let started = false;
        for (let lon = -180; lon <= 180; lon += 6) {
          const p = project(lat, lon, cx, cy, r);
          if (p.z > 0) {
            if (!started) { ctx.moveTo(p.x, p.y); started = true; }
            else ctx.lineTo(p.x, p.y);
          } else { started = false; }
        }
        ctx.stroke();
      }
      for (let lon = -150; lon <= 180; lon += 30) {
        ctx.beginPath();
        let started = false;
        for (let lat = -84; lat <= 84; lat += 6) {
          const p = project(lat, lon, cx, cy, r);
          if (p.z > 0) {
            if (!started) { ctx.moveTo(p.x, p.y); started = true; }
            else ctx.lineTo(p.x, p.y);
          } else { started = false; }
        }
        ctx.stroke();
      }

      // Flat matte continents
      ctx.fillStyle = isLight ? '#9BBBF7' : '#1A345E';
      ctx.strokeStyle = isLight ? '#7BA3F0' : '#24467A';
      ctx.lineWidth = 1;
      for (const poly of EARTH_CONTINENTS) {
        let visCount = 0;
        const pts = poly.map(([la, lo]) => {
          const p = project(la, lo, cx, cy, r);
          if (p.z > -r * 0.15) visCount++;
          return p;
        });
        if (visCount < 2) continue;
        ctx.beginPath();
        pts.forEach((p, idx) => {
          if (idx === 0) ctx.moveTo(p.x, p.y);
          else ctx.lineTo(p.x, p.y);
        });
        ctx.closePath();
        ctx.fill();
        ctx.stroke();
      }

      // Draw stamped country flags directly onto the visible hemisphere of the Earth
      const pinsToDraw = new Set(featuredPins);
      if (EARTH_COORDS[activeCC]) pinsToDraw.add(activeCC);
      const projectedPins = [];
      pinsToDraw.forEach((cc) => {
        const info = EARTH_COORDS[cc];
        if (!info) return;
        const p = project(info[0], info[1], cx, cy, r);
        if (p.z > r * 0.12) projectedPins.push({ cc, info, ...p });
      });
      projectedPins.sort((a, b) => a.z - b.z);

      for (const pin of projectedPins) {
        const isAct = pin.cc === activeCC;
        const depthScale = 0.72 + 0.28 * (pin.z / r);
        const fw = (isAct ? 28 : 20) * depthScale;
        const fh = (isAct ? 20 : 14) * depthScale;
        const x = pin.x - fw / 2;
        const y = pin.y - fh / 2;

        // Flat stamped frame
        ctx.fillStyle = isAct ? '#0A6CFF' : (isLight ? '#FFFFFF' : '#0F131A');
        ctx.beginPath();
        ctx.roundRect(x - 2, y - 2, fw + 4, fh + 4, 4);
        ctx.fill();

        const im = flagImgs[pin.cc];
        if (im && im.complete && im.naturalWidth > 0) {
          ctx.save();
          ctx.beginPath();
          ctx.roundRect(x, y, fw, fh, 2.5);
          ctx.clip();
          ctx.drawImage(im, x, y, fw, fh);
          ctx.restore();
        }
        if (isAct) {
          ctx.strokeStyle = '#0A6CFF';
          ctx.lineWidth = 2;
          ctx.beginPath();
          ctx.arc(pin.x, pin.y, Math.max(fw, fh) * 0.78, 0, Math.PI * 2);
          ctx.stroke();
        }
      }
      ctx.restore();

      // Crisp flat 1.5px Earth rim + electric orbital arc segments (ZERO glow/shadow)
      ctx.beginPath();
      ctx.arc(cx, cy, r, 0, Math.PI * 2);
      ctx.strokeStyle = isLight ? '#0A6CFF' : '#24467A';
      ctx.lineWidth = 1.5;
      ctx.stroke();

      ctx.strokeStyle = '#0A6CFF';
      ctx.lineWidth = 2.2;
      ctx.lineCap = 'round';
      for (let i = 0; i < 3; i++) {
        const a0 = electricAngle + i * (Math.PI * 2 / 3);
        ctx.beginPath();
        ctx.arc(cx, cy, r + 9, a0, a0 + 0.72);
        ctx.stroke();
      }

      requestAnimationFrame(drawFrame);
    }

    requestAnimationFrame(drawFrame);
  }

  mountShell();
  initScrollPolish();
  initEarthGlobe();
  if (hasFreshCache && cachedBoot) {
    applyBootstrap(cachedBoot);
  } else {
    hydrateFromWorker();
  }
})();
