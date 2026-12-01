(function (global) {
  'use strict';
  const esc = (s) => String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const ICONS = {
    success: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"/></svg>',
    warn: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.29 3.86 1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    danger: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><line x1="15" y1="9" x2="9" y2="15"/><line x1="9" y1="9" x2="15" y2="15"/></svg>',
    info: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
    close: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
  };
  function fire(opts) {
    return new Promise((resolve) => {
      document.querySelectorAll('.ox-swal-backdrop').forEach((el) => el.remove());
      const type = (opts && opts.type) || 'info';
      const backdrop = document.createElement('div');
      backdrop.className = 'ox-swal-backdrop';
      backdrop.innerHTML =
        '<div class="ox-swal-box" role="alertdialog" aria-modal="true">' +
          '<div class="ox-swal-bar ' + esc(type) + '"></div>' +
          '<div class="ox-swal-body">' +
            '<div class="ox-swal-ring ' + esc(type) + '">' + (ICONS[type] || ICONS.info) + '</div>' +
            '<div class="ox-swal-content">' +
              '<h3 class="ox-swal-title">' + esc(opts.title || '') + '</h3>' +
              (opts.text ? '<p class="ox-swal-text">' + esc(opts.text) + '</p>' : '') +
            '</div>' +
            '<button type="button" class="ox-swal-x" data-swal="cancel" aria-label="Close">' + ICONS.close + '</button>' +
          '</div>' +
          '<div class="ox-swal-actions">' +
            (opts.showCancel ? '<button type="button" class="inline-flex items-center justify-center h-10 px-4 rounded-xl border border-line bg-surface text-sm font-semibold text-main hover:border-accent transition" data-swal="cancel">' + esc(opts.cancelText || 'Cancel') + '</button>' : '') +
            '<button type="button" class="inline-flex items-center justify-center h-10 px-5 rounded-xl text-sm font-semibold text-white transition ' + (type === 'danger' ? 'bg-red' : 'bg-accent hover:bg-accent-hover') + '" data-swal="confirm">' + esc(opts.confirmText || 'OK') + '</button>' +
          '</div>' +
        '</div>';
      let closed = false;
      const close = (ok) => {
        if (closed) return;
        closed = true;
        window.removeEventListener('keydown', onKey);
        backdrop.classList.add('leaving');
        setTimeout(() => { backdrop.remove(); resolve(ok); }, 190);
      };
      const onKey = (e) => { if (e.key === 'Escape') close(false); else if (e.key === 'Enter') close(true); };
      backdrop.addEventListener('click', (e) => {
        if (e.target === backdrop) { close(false); return; }
        const btn = e.target && e.target.closest ? e.target.closest('[data-swal]') : null;
        if (btn) close(btn.getAttribute('data-swal') === 'confirm');
      });
      window.addEventListener('keydown', onKey);
      document.body.appendChild(backdrop);
      const confirmBtn = backdrop.querySelector('[data-swal="confirm"]');
      if (confirmBtn) confirmBtn.focus();
    });
  }
  let toastTimer = null;
  function toast(title, type) {
    const t = type || 'success';
    let stack = document.getElementById('ox-toast-stack');
    if (!stack) {
      stack = document.createElement('div');
      stack.id = 'ox-toast-stack';
      stack.className = 'ox-toast-stack';
      document.body.appendChild(stack);
    }
    stack.innerHTML = '';
    if (toastTimer) { clearTimeout(toastTimer); toastTimer = null; }
    const item = document.createElement('div');
    item.className = 'ox-toast-item ' + t;
    item.innerHTML =
      '<span class="ox-toast-ic">' + (ICONS[t] || ICONS.success).replace(/20/g, '15') + '</span>' +
      '<span class="flex-1">' + esc(title) + '</span>' +
      '<button type="button" class="ox-swal-x" aria-label="Dismiss">' + ICONS.close + '</button>' +
      '<span class="ox-toast-prog"></span>';
    const dismiss = () => {
      if (toastTimer) { clearTimeout(toastTimer); toastTimer = null; }
      item.classList.add('leaving');
      setTimeout(() => item.remove(), 190);
    };
    const xBtn = item.querySelector('.ox-swal-x');
    if (xBtn) xBtn.addEventListener('click', dismiss);
    stack.appendChild(item);
    toastTimer = setTimeout(dismiss, 2400);
  }
  global.OxAlert = { fire, confirm: (o) => fire(Object.assign({ showCancel: true }, o)), toast };
})(window);

(function () {
  'use strict';

  const PAGE = document.body.getAttribute('data-page') || 'home';
  const esc = (s) => String(s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const fmtBytes = (b) => {
    const n = Number(b || 0);
    if (!n) return '';
    if (n >= 1048576) return (n / 1048576).toFixed(1) + ' MB';
    if (n >= 1024) return (n / 1024).toFixed(0) + ' KB';
    return n + ' B';
  };

  const SVG = {
    win: '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M3 5.55 10.6 4.5v7.1H3V5.55zm8.6-1.2L21 3v8.6h-9.4V4.35zM3 12.6h7.6v7.1L3 18.65V12.6zm8.6 0H21V21l-9.4-1.3v-7.1z"/></svg>',
    android: '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M17.6 9.48 19.44 6.3a.6.6 0 1 0-1.04-.6l-1.88 3.24a11.4 11.4 0 0 0-9.04 0L5.6 5.7a.6.6 0 0 0-1.04.6L6.4 9.48A10.6 10.6 0 0 0 2 18h20a10.6 10.6 0 0 0-4.4-8.52zM7.5 14.5a1 1 0 1 1 0-2 1 1 0 0 1 0 2zm9 0a1 1 0 1 1 0-2 1 1 0 0 1 0 2z"/></svg>',
    dl: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3v12"/><path d="m7 10 5 5 5-5"/><path d="M5 20h14"/></svg>',
    copy: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>',
    check: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="20 6 9 17 4 12"/></svg>',
    sun: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
    moon: '<svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    menu: '<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><line x1="4" y1="7" x2="20" y2="7"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="17" x2="20" y2="17"/></svg>',
    close: '<svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>',
    chev: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="6 9 12 15 18 9"/></svg>',
    globe: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M3.6 9h16.8M3.6 15h16.8M12 3a13.5 13.5 0 0 1 0 18M12 3a13.5 13.5 0 0 0 0 18"/></svg>',
    shield: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3l7 3v5c0 4.9-3 8.9-7 10-4-1.1-7-5.1-7-10V6l7-3z"/><polyline points="9 12 11 14 15 10"/></svg>',
    layers: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="12 3 21 8 12 13 3 8 12 3"/><polyline points="3 13 12 18 21 13"/><polyline points="3 18 12 23 21 18"/></svg>',
    zap: '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>',
    search: '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="11" cy="11" r="7"/><line x1="20" y1="20" x2="16.65" y2="16.65"/></svg>',
    refresh: '<svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>',
  };

  function detectDevice() {
    const ua = (navigator.userAgent || '').toLowerCase();
    const plat = (navigator.platform || '').toLowerCase();
    const isAndroid = ua.includes('android');
    const isWindows = ua.includes('windows') || plat.includes('win');
    if (isAndroid) {
      const is32 = (ua.includes('armv7') || ua.includes('armeabi')) && !ua.includes('arm64') && !ua.includes('aarch64');
      const arch = is32 ? 'armv7' : 'arm64';
      return {
        tab: 'android',
        arch,
        label: is32 ? 'Android (ARMv7)' : 'Android (ARM64)',
        cta: is32 ? 'Download Android ARMv7' : 'Download Android APK',
        icon: SVG.android,
        shortcut: is32 ? '/download/latest/android-armv7' : '/download/latest/android-arm64',
      };
    }
    if (isWindows) {
      return {
        tab: 'windows',
        arch: 'x64',
        label: 'Windows 10 / 11 (x64)',
        cta: 'Download for Windows',
        icon: SVG.win,
        shortcut: '/download/latest/windows-installer',
      };
    }
    return {
      tab: 'windows',
      arch: 'x64',
      label: 'Windows & Android',
      cta: 'Download OryvexVPN',
      icon: SVG.dl,
      shortcut: '/downloads',
    };
  }
  const DETECTED = detectDevice();

  const NAV_ITEMS = [
    ['home', '/', 'Home'],
    ['downloads', '/downloads', 'Downloads'],
    ['protocols', '/protocols', 'Protocols'],
    ['locations', '/locations', 'Locations'],
    ['bypass', '/bypass', 'Bypass List'],
    ['changelog', '/changelog', 'Changelog'],
    ['status', '/status', 'Status'],
  ];

  const ROUTES = [
    { id: 'auto', folder: 'Auto', name: 'Auto', icon: '/assets/protocols/auto.svg', tag: 'Recommended', summary: 'Probes WireGuard first, then cascades through MASQUE, MASQUE² and Gool until a clean encrypted tunnel locks in.', bestFor: ['open', 'dpi'], speed: 96, stealth: 88 },
    { id: 'wg', folder: 'WireGuard', name: 'WireGuard', icon: '/assets/protocols/wg.svg', tag: 'Fastest', summary: 'Minimal-overhead kernel-grade UDP tunnel with modern cryptography for low-latency browsing, calls, and streaming.', bestFor: ['open'], speed: 100, stealth: 62 },
    { id: 'masque', folder: 'MASQUE', name: 'MASQUE', icon: '/assets/protocols/masque.svg', tag: 'HTTP/3 TLS', summary: 'Encapsulates VPN packets inside standard HTTP/3 TLS streams so connections blend into normal web traffic.', bestFor: ['open', 'dpi'], speed: 91, stealth: 92 },
    { id: 'mim', folder: 'MASQUE2', name: 'MASQUE²', icon: '/assets/protocols/mim.svg', tag: 'Double Hop', summary: 'Chains two encrypted MASQUE relays so neither the entry nor exit node sees both your IP and final destination.', bestFor: ['dpi', 'blocked'], speed: 82, stealth: 95 },
    { id: 'gool', folder: 'Gool', name: 'Gool', icon: '/assets/protocols/gool.svg', tag: 'Noise-Tuned', summary: 'Adds handshake noise and multi-hop routing to bypass stateless UDP throttling and restrictive network filters.', bestFor: ['dpi'], speed: 86, stealth: 90 },
    { id: 'bypass', folder: 'Bypass', name: 'Bypass', icon: '/assets/protocols/bypass.svg', tag: 'Zero-Hop DPI', summary: 'Reshapes initial TLS ClientHello packets locally for services on the live Bypass List with near-zero added latency.', bestFor: ['blocked', 'open'], speed: 99, stealth: 84 },
    { id: 'fox', folder: 'Fox', name: 'Fox', icon: '/assets/protocols/fox.svg', tag: 'Personal Relay', summary: 'Connects with your Mozilla VPN account and optional personal Cloudflare relay so sign-in and location lists stay reachable.', bestFor: ['blocked', 'mozilla'], speed: 94, stealth: 89 },
    { id: 'towix', folder: 'Towix', name: 'Towix', icon: '/assets/protocols/towix.svg', tag: 'Towix Core', summary: 'Full-auto Towix Core route that disguises traffic as standard HTTPS, probes and rotates live bridges on failure, and offers 30 top exit countries with zero account.', bestFor: ['blocked', 'privacy'], speed: 76, stealth: 99 },
  ];

  const SCENARIOS = [
    { id: 'open', label: 'Everyday Speed', pick: 'Auto or WireGuard', detail: 'Let Auto test WireGuard first and fall back to MASQUE seamlessly when your ISP filters UDP.' },
    { id: 'dpi', label: 'ISP Throttling / DPI', pick: 'MASQUE, MASQUE² or Gool', detail: 'MASQUE wraps traffic inside standard HTTP/3 TLS so deep packet inspection sees regular web browsing.' },
    { id: 'blocked', label: 'Strict Censorship', pick: 'Towix, MASQUE² or Fox', detail: 'Towix Core auto-probes HTTPS bridges and rotates batches on failure, alongside double-hop MASQUE² and Fox.' },
    { id: 'privacy', label: 'Max Anonymity & Countries', pick: 'Towix Core', detail: 'Choose Auto, Fastest, or any of 30 top exit countries over encrypted Towix Core bridges with zero sign-up.' },
    { id: 'mozilla', label: 'Mozilla VPN Account', pick: 'Fox', detail: 'Use your existing Mozilla VPN subscription directly inside OryvexVPN with country selection and optional relay.' },
  ];

  const FAQS = [
    { q: 'Which protocol should I pick if my network blocks VPNs?', a: 'Start with Auto. If your ISP throttles UDP or uses deep packet inspection, switch to MASQUE, MASQUE², Gool, or Towix Core with automatic HTTPS bridge probing and failover.' },
    { q: 'Do I need an account to use OryvexVPN?', a: 'No. All core routes (Auto, WireGuard, MASQUE, MASQUE², Gool, Towix, and Bypass) work out of the box with zero registration. Only Fox optionally signs into your Mozilla account.' },
    { q: 'Does OryvexVPN log my browsing or IP address?', a: 'Never. Neither the desktop nor Android app embeds analytics SDKs, crash telemetry, or connection logging.' },
    { q: 'How do updates work on Windows and Android?', a: 'Download directly from the Downloads page. Android APKs are signed with a consistent key so updates install cleanly in place without uninstalling.' },
  ];

  const ALL_COUNTRIES = [["de","Germany","Europe"],["nl","Netherlands","Europe"],["ch","Switzerland","Europe"],["se","Sweden","Europe"],["fi","Finland","Europe"],["no","Norway","Europe"],["dk","Denmark","Europe"],["gb","United Kingdom","Europe"],["fr","France","Europe"],["at","Austria","Europe"],["be","Belgium","Europe"],["lu","Luxembourg","Europe"],["is","Iceland","Europe"],["ie","Ireland","Europe"],["pl","Poland","Europe"],["cz","Czechia","Europe"],["es","Spain","Europe"],["it","Italy","Europe"],["ro","Romania","Europe"],["bg","Bulgaria","Europe"],["ee","Estonia","Europe"],["lv","Latvia","Europe"],["lt","Lithuania","Europe"],["sk","Slovakia","Europe"],["hu","Hungary","Europe"],["ca","Canada","Americas"],["us","United States","Americas"],["sg","Singapore","Asia-Pacific"],["jp","Japan","Asia-Pacific"],["au","Australia","Asia-Pacific"]];
  const REGIONS = ['All', 'Europe', 'Americas', 'Asia-Pacific', 'MEA'];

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

  const state = {
    theme: document.documentElement.getAttribute('data-theme') === 'light' ? 'light' : 'dark',
    platform: DETECTED.tab,
    scenarioId: 'open',
    routeId: 'auto',
    flagRegion: 'All',
    flagQuery: '',
    bypassRoute: 'Auto',
    bypassQuery: '',
    bypassServices: [],
    bypassLoading: false,
    bypassError: false,
    release: { ok: false, tag: '', publishedAt: '', assets: [] },
    releaseLoaded: false,
    notices: [],
    faqs: FAQS,
    changelogs: [],
    changelogsLoaded: false,
    settings: {},
    drawerOpen: false,
  };

  function showToast(msg, type) {
    if (window.OxAlert && window.OxAlert.toast) window.OxAlert.toast(msg, type || 'success');
  }

  async function copyText(text, msg) {
    try {
      const full = text.startsWith('/') ? location.origin + text : text;
      await navigator.clipboard.writeText(full);
      showToast(msg || 'Link copied');
    } catch (_) {
      showToast('Copy unavailable', 'danger');
    }
  }

  function findAsset(pred) {
    if (!state.release || !state.release.ok || !Array.isArray(state.release.assets)) return null;
    return state.release.assets.find((a) => pred((a.name || '').toLowerCase())) || null;
  }

  function getPrimaryUrl() {
    if (!state.release || !state.release.ok || !Array.isArray(state.release.assets) || !state.release.assets.length) return '/downloads';
    const winInst = findAsset((n) => !n.includes('lite') && (n.endsWith('.exe') || n.includes('setup')));
    const apk64 = findAsset((n) => !n.includes('lite') && n.includes('arm64') && n.endsWith('.apk'));
    const apk32 = findAsset((n) => !n.includes('lite') && (n.includes('armeabi') || n.includes('armv7')) && n.endsWith('.apk'));
    const apkUni = findAsset((n) => !n.includes('lite') && (n.includes('universal') || (!n.includes('arm64') && !n.includes('armeabi') && !n.includes('armv7'))) && n.endsWith('.apk'));
    if (DETECTED.tab === 'windows' && winInst) return winInst.downloadUrl;
    if (DETECTED.arch === 'arm64' && apk64) return apk64.downloadUrl;
    if (DETECTED.arch === 'armv7' && apk32) return apk32.downloadUrl;
    if (apkUni) return apkUni.downloadUrl;
    return '/downloads';
  }

  function syncReleaseUI() {
    const hasRel = !!(state.release && state.release.ok && state.release.tag);
    const hasAssets = !!(state.release && state.release.ok && Array.isArray(state.release.assets) && state.release.assets.length);
    const url = getPrimaryUrl();
    document.querySelectorAll('[data-primary-dl]').forEach((a) => a.setAttribute('href', url));
    document.querySelectorAll('[data-release-pill]').forEach((el) => {
      el.textContent = hasRel ? state.release.tag : '';
      el.hidden = !hasRel;
    });
    document.querySelectorAll('[data-release-inline]').forEach((el) => {
      el.textContent = hasRel ? ' ' + state.release.tag : '';
    });
    const buildsCol = document.getElementById('foot-direct-builds');
    if (buildsCol) buildsCol.hidden = !hasAssets;
    if (PAGE === 'downloads') renderDownloads();
  }

  function syncStatusIndicators(d) {
    const ok = d && d.status === 'operational';
    const deg = d && d.status === 'degraded';
    const dotCls = ok ? 'bg-green' : (deg ? 'bg-amber' : 'bg-red');
    const shortLabel = ok ? 'Operational' : (deg ? 'Degraded' : 'Disruption');
    const longLabel = (d && d.headline) || (ok ? 'All systems operational' : shortLabel);
    const hdr = document.getElementById('header-status-pill');
    if (hdr) {
      const dot = hdr.querySelector('[data-sdot]');
      const txt = hdr.querySelector('[data-stxt]');
      if (dot) dot.className = 'w-2 h-2 rounded-full shrink-0 ' + dotCls;
      if (txt) txt.textContent = shortLabel;
    }
    const ft = document.getElementById('footer-status-pill');
    if (ft) {
      const dot = ft.querySelector('[data-sdot]');
      const txt = ft.querySelector('[data-stxt]');
      if (dot) dot.className = 'w-2 h-2 rounded-full shrink-0 ' + dotCls;
      if (txt) txt.textContent = longLabel;
    }
  }

  function fetchHealthIndicators() {
    fetch('/api/health?t=' + Date.now(), { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => { if (d) syncStatusIndicators(d); })
      .catch(() => {});
  }

  /* =========================================================================
     SHARED NASA PLANET TEXTURE SPRITES (Zero Shadow, Zero Glow, Zero Neon)
     ========================================================================= */
  const SOLAR_SPRITES = {};
  (function preloadSolarSprites() {
    const names = ['sun', 'mercury', 'venus', 'earth', 'mars', 'jupiter', 'saturn', 'uranus', 'neptune'];
    for (const n of names) {
      const im = new Image();
      im.decoding = 'async';
      im.src = `/assets/planets/${n}.png?v=20261130v14`;
      SOLAR_SPRITES[n] = im;
    }
  })();

  function drawPlanetTexture(ctx, key, x, y, r, fallbackColor, sizeScale = 1.0, rot = 0) {
    const im = SOLAR_SPRITES[key];
    const drawR = r * sizeScale;
    if (im && im.complete && im.naturalWidth > 0) {
      if (rot !== 0) {
        ctx.save();
        ctx.translate(x, y);
        ctx.rotate(rot);
        ctx.drawImage(im, -drawR, -drawR, drawR * 2, drawR * 2);
        ctx.restore();
      } else {
        ctx.drawImage(im, x - drawR, y - drawR, drawR * 2, drawR * 2);
      }
      return true;
    }
    ctx.fillStyle = fallbackColor;
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fill();
    return false;
  }

  let earthFocusFn = null;
  function mountSolarSystemUI() {
    const canvas = document.getElementById('ox-solar-canvas');
    if (!canvas || !canvas.getContext) return;
    const ctx = canvas.getContext('2d');
    const W = canvas.width, H = canvas.height, cx = W / 2, cy = H * 0.50;
    const fov = 980;
    const reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    const planets = [
      { key: 'mercury', orbit: 82,  r: 6.2,  scale: 1.0,  speed: 2.35, angle: 0.6, incl: 0.10, color: '#a8b0bc' },
      { key: 'venus',   orbit: 122, r: 9.0,  scale: 1.0,  speed: 1.65, angle: 2.3, incl: -0.06, color: '#d9a45b' },
      { key: 'earth',   orbit: 168, r: 10.6, scale: 1.0,  speed: 1.28, angle: 3.7, incl: 0.02, color: '#3b82f6', moon: true },
      { key: 'mars',    orbit: 212, r: 8.2,  scale: 1.0,  speed: 0.96, angle: 5.1, incl: 0.05, color: '#d45d3c' },
      { key: 'jupiter', orbit: 292, r: 19.5, scale: 1.0,  speed: 0.56, angle: 1.2, incl: -0.04, color: '#c88b5b', moons: 2 },
      { key: 'saturn',  orbit: 368, r: 15.8, scale: 1.86, speed: 0.41, angle: 4.2, incl: 0.06, color: '#d6ac6a' },
      { key: 'uranus',  orbit: 432, r: 11.8, scale: 1.42, speed: 0.29, angle: 2.7, incl: -0.05, color: '#67b7c9' },
      { key: 'neptune', orbit: 488, r: 12.2, scale: 1.0,  speed: 0.22, angle: 5.7, incl: 0.04, color: '#3b6fd8' },
    ];

    const asteroids = [];
    let seed = 20261204;
    const rnd = () => { seed = (seed * 1664525 + 1013904223) >>> 0; return seed / 4294967296; };
    for (let i = 0; i < 200; i++) {
      asteroids.push({
        orbit: 234 + rnd() * 34,
        angle: rnd() * Math.PI * 2,
        speed: 0.65 + rnd() * 0.20,
        yOff: (rnd() - 0.5) * 14,
        r: 0.65 + rnd() * 1.05,
        a: 0.16 + rnd() * 0.32,
      });
    }

    let targetYaw = 0, targetPitch = 0.48;
    let curYaw = 0, curPitch = 0.48;
    let scrollTilt = 0;

    function onMove(e) {
      const rect = canvas.getBoundingClientRect();
      const nx = ((e.clientX - rect.left) / Math.max(rect.width, 1) - 0.5) * 2;
      const ny = ((e.clientY - rect.top) / Math.max(rect.height, 1) - 0.5) * 2;
      targetYaw = Math.max(-0.28, Math.min(0.28, nx * 0.22));
      targetPitch = Math.max(0.26, Math.min(0.88, 0.48 + ny * 0.16));
    }
    window.addEventListener('mousemove', onMove, { passive: true });
    window.addEventListener('scroll', () => {
      const y = window.scrollY || 0;
      scrollTilt = Math.min(0.36, (y / Math.max(window.innerHeight, 600)) * 0.34);
    }, { passive: true });

    // True 3D projection: rotate around Y (yaw), then X (pitch), then perspective divide
    function proj3D(x, y, z, yaw, pitch) {
      const cyw = Math.cos(yaw), syw = Math.sin(yaw);
      const x1 = x * cyw - z * syw;
      const z1 = x * syw + z * cyw;
      const cp = Math.cos(pitch), sp = Math.sin(pitch);
      const y2 = y * cp - z1 * sp;
      const z2 = y * sp + z1 * cp;
      const persp = fov / (fov + z2 + 260);
      return {
        sx: cx + x1 * persp,
        sy: cy + y2 * persp,
        z: z2,
        persp,
      };
    }

    function drawPlanetShaded(p, px, py, r) {
      drawPlanetTexture(ctx, p.key, px, py, r, p.color, p.scale, 0);
      const angFromSun = Math.atan2(py - cy, px - cx);
      ctx.save();
      ctx.beginPath();
      ctx.arc(px, py, r, 0, Math.PI * 2);
      ctx.clip();
      const shade = ctx.createRadialGradient(
        px - Math.cos(angFromSun) * r * 0.48,
        py - Math.sin(angFromSun) * r * 0.48,
        r * 0.14,
        px + Math.cos(angFromSun) * r * 0.56,
        py + Math.sin(angFromSun) * r * 0.56,
        r * 1.48
      );
      shade.addColorStop(0, 'rgba(255,255,255,0)');
      shade.addColorStop(0.54, 'rgba(4,6,12,0.22)');
      shade.addColorStop(1, 'rgba(2,4,10,0.74)');
      ctx.fillStyle = shade;
      ctx.fillRect(px - r - 1, py - r - 1, r * 2 + 2, r * 2 + 2);
      ctx.restore();
    }

    let lastTs = performance.now();
    let elapsed = 0;

    function render(now) {
      const dt = Math.min(0.05, (now - lastTs) / 1000);
      lastTs = now;
      if (!reduceMotion && !document.hidden) elapsed += dt * 0.34;

      curYaw += (targetYaw - curYaw) * 0.06;
      curPitch += ((targetPitch + scrollTilt) - curPitch) * 0.06;

      const isLight = document.documentElement.getAttribute('data-theme') === 'light';
      ctx.clearRect(0, 0, W, H);

      // True 3D projected elliptical orbital rings
      const steps = 84;
      for (let i = 0; i < planets.length; i++) {
        const p = planets[i];
        ctx.strokeStyle = isLight
          ? 'rgba(15, 23, 42, 0.13)'
          : `rgba(148, 163, 184, ${(0.24 - i * 0.014).toFixed(3)})`;
        ctx.lineWidth = 1;
        ctx.beginPath();
        for (let s = 0; s <= steps; s++) {
          const ang = (s / steps) * Math.PI * 2;
          const x = Math.cos(ang) * p.orbit;
          const z = Math.sin(ang) * p.orbit;
          const y = Math.sin(ang) * p.orbit * p.incl;
          const pt = proj3D(x, y, z, curYaw, curPitch);
          if (s === 0) ctx.moveTo(pt.sx, pt.sy);
          else ctx.lineTo(pt.sx, pt.sy);
        }
        ctx.closePath();
        ctx.stroke();
      }

      // 3D Main Asteroid Belt
      ctx.fillStyle = isLight ? 'rgba(71, 85, 105, 0.34)' : 'rgba(191, 207, 230, 0.48)';
      for (const ast of asteroids) {
        const aa = ast.angle + elapsed * ast.speed * 0.30;
        const pt = proj3D(Math.cos(aa) * ast.orbit, ast.yOff, Math.sin(aa) * ast.orbit, curYaw, curPitch);
        ctx.globalAlpha = ast.a * Math.max(0.45, Math.min(1, pt.persp));
        ctx.beginPath();
        ctx.arc(pt.sx, pt.sy, ast.r * pt.persp, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.globalAlpha = 1;

      // Z-sorted 3D queue (Sun + all 8 planets)
      const sunPt = proj3D(0, 0, 0, curYaw, curPitch);
      const queue = [{ type: 'sun', z: sunPt.z, pt: sunPt }];
      for (const p of planets) {
        const a = p.angle + elapsed * p.speed;
        const x = Math.cos(a) * p.orbit;
        const z = Math.sin(a) * p.orbit;
        const y = Math.sin(a) * p.orbit * p.incl;
        const pt = proj3D(x, y, z, curYaw, curPitch);
        queue.push({ type: 'planet', p, x, y, z: pt.z, rawZ: z, pt });
      }
      queue.sort((a, b) => b.z - a.z);

      for (const item of queue) {
        if (item.type === 'sun') {
          drawPlanetTexture(ctx, 'sun', item.pt.sx, item.pt.sy, 42 * item.pt.persp, '#f59e0b', 1.0, elapsed * 0.09);
          continue;
        }
        const { p, pt } = item;
        const r = p.r * pt.persp * 1.08;
        drawPlanetShaded(p, pt.sx, pt.sy, r);

        if (p.moon) {
          const ma = elapsed * 5.6;
          const mPt = proj3D(item.x + Math.cos(ma) * 18, item.y + Math.sin(ma) * 4, item.rawZ + Math.sin(ma) * 18, curYaw, curPitch);
          ctx.fillStyle = '#e2e8f0';
          ctx.beginPath();
          ctx.arc(mPt.sx, mPt.sy, 2.3 * mPt.persp, 0, Math.PI * 2);
          ctx.fill();
        } else if (p.moons) {
          for (let m = 0; m < p.moons; m++) {
            const ma = elapsed * (3.6 - m * 1.1) + m * 2.4;
            const d = 26 + m * 9;
            const mPt = proj3D(item.x + Math.cos(ma) * d, item.y, item.rawZ + Math.sin(ma) * d, curYaw, curPitch);
            ctx.fillStyle = m === 0 ? '#fde68a' : '#cbd5e1';
            ctx.beginPath();
            ctx.arc(mPt.sx, mPt.sy, 2.0 * mPt.persp, 0, Math.PI * 2);
            ctx.fill();
          }
        }
      }

      if (!reduceMotion) requestAnimationFrame(render);
    }
    requestAnimationFrame(render);
  }

  /* =========================================================================
     DYNAMIC PAGE SECTION RENDERERS
     ========================================================================= */
  function renderDownloads() {
    const stage = document.getElementById('dl-stage');
    const allSlot = document.getElementById('dl-all-slot');
    if (!stage) return;
    if (!state.releaseLoaded) {
      stage.innerHTML = '<div class="max-w-xl mx-auto ox-bento-card text-center"><p class="text-sm text-muted">Loading latest official builds...</p></div>';
      if (allSlot) allSlot.innerHTML = '';
      return;
    }
    const assetsReady = !!(state.release && state.release.ok && Array.isArray(state.release.assets) && state.release.assets.length);
    if (!assetsReady) {
      stage.innerHTML = `
        <div class="max-w-xl mx-auto ox-bento-card text-center" role="status" aria-live="polite">
          <h3 class="text-lg font-bold text-main mb-2">Builds Temporarily Unavailable</h3>
          <p class="text-sm text-muted leading-relaxed mb-6">Release builds are currently being prepared. Please check back shortly or check live infrastructure health.</p>
          <a href="/status" class="ox-btn-secondary">Check System Status</a>
        </div>`;
      if (allSlot) allSlot.innerHTML = '';
      return;
    }

    const winInst = findAsset((n) => !n.includes('lite') && (n.endsWith('.exe') || n.includes('setup')));
    const winPort = findAsset((n) => !n.includes('lite') && n.includes('win') && n.endsWith('.zip'));
    const apk64 = findAsset((n) => !n.includes('lite') && n.includes('arm64') && n.endsWith('.apk'));
    const apk32 = findAsset((n) => !n.includes('lite') && (n.includes('armeabi') || n.includes('armv7')) && n.endsWith('.apk'));
    const apkUni = findAsset((n) => !n.includes('lite') && (n.includes('universal') || (!n.includes('arm64') && !n.includes('armeabi') && !n.includes('armv7'))) && n.endsWith('.apk'));

    const card = (title, badge, desc, asset, primary) => {
      if (!asset) return '';
      return `
        <div class="ox-bento-card flex flex-col justify-between ${primary ? 'is-highlighted' : ''}">
          <div>
            <div class="flex items-center justify-between gap-2 mb-3">
              <h3 class="text-lg font-bold text-main">${esc(title)}</h3>
              <span class="px-2.5 py-1 rounded-full border ${primary ? 'border-accent bg-accent-wash text-accent' : 'border-line bg-surface-2 text-muted'} font-mono text-xs font-semibold">${esc(badge)}</span>
            </div>
            <p class="text-sm text-muted leading-relaxed mb-5">${esc(desc)}</p>
            <div class="flex items-center justify-between gap-3 px-3.5 py-2.5 rounded-xl border border-line bg-surface-2 font-mono text-xs text-muted mb-6">
              <span class="truncate">${esc(asset.name)}</span>
              <span class="shrink-0 text-main font-semibold">${esc(fmtBytes(asset.size) || state.release.tag)}</span>
            </div>
          </div>
          <div class="flex items-center gap-2.5">
            <a href="${esc(asset.downloadUrl)}" class="flex-1 inline-flex items-center justify-center gap-2 h-11 px-5 rounded-full text-sm font-semibold transition ${primary ? 'bg-accent hover:bg-accent-hover text-white' : 'bg-contrast text-contrast'}">${SVG.dl}<span>Download</span></a>
            <button type="button" data-copy-link="${esc(asset.downloadUrl)}" aria-label="Copy download link" class="inline-flex items-center justify-center w-11 h-11 rounded-full border border-line bg-surface-2 text-muted hover:text-main hover:border-accent transition">${SVG.copy}</button>
          </div>
        </div>`;
    };

    if (state.platform === 'windows') {
      stage.innerHTML = `<div class="grid grid-cols-1 md:grid-cols-2 gap-6 max-w-4xl mx-auto ox-stagger">
        ${card('Windows Installer', 'Recommended', 'Standard guided setup for Windows 10 & 11 (64-bit) with Start Menu shortcuts.', winInst, true)}
        ${card('Windows Portable', 'No Install', 'Self-contained ZIP archive you can run from any folder or USB drive.', winPort, false)}
      </div>`;
    } else {
      stage.innerHTML = `<div class="grid grid-cols-1 md:grid-cols-3 gap-6 max-w-5xl mx-auto ox-stagger">
        ${card('Android ARM64', 'Modern Devices', 'Optimized APK for 64-bit Android 7.0+ phones and tablets.', apk64, true)}
        ${card('Android ARMv7', '32-Bit', 'Compact APK built for older 32-bit Android hardware.', apk32, false)}
        ${card('Android Universal', 'All ABIs', 'Universal APK compatible with every Android CPU architecture.', apkUni, false)}
      </div>`;
    }

    if (allSlot) {
      allSlot.innerHTML = `
        <div class="max-w-4xl mx-auto mt-10 rounded-2xl border border-line bg-surface overflow-hidden anim-slide-in">
          <div class="flex items-center justify-between gap-3 px-6 py-4 border-b border-line bg-surface-2">
            <h3 class="text-sm font-bold text-main">All Release Files (${esc(state.release.tag)})</h3>
            <span class="font-mono text-xs text-muted">${state.release.assets.length} builds</span>
          </div>
          <div class="divide-y">
            ${state.release.assets.map((a) => `
              <div class="flex items-center justify-between gap-4 px-6 py-3.5 hover:bg-surface-2 transition">
                <span class="font-mono text-xs sm:text-sm text-main truncate">${esc(a.name)}</span>
                <div class="flex items-center gap-3 shrink-0">
                  <span class="font-mono text-xs text-muted hidden sm:inline">${esc(fmtBytes(a.size))}</span>
                  <a href="${esc(a.downloadUrl)}" class="inline-flex items-center gap-1.5 h-9 px-4 rounded-full border border-line bg-surface-2 text-xs font-semibold text-main hover:border-accent transition">${SVG.dl}<span>Get</span></a>
                </div>
              </div>`).join('')}
          </div>
        </div>`;
    }
  }

  function renderScenario() {
    const rec = document.getElementById('rec-stage');
    if (!rec) return;
    const sc = SCENARIOS.find((s) => s.id === state.scenarioId) || SCENARIOS[0];
    rec.innerHTML = `
      <div class="max-w-3xl mx-auto mb-10 p-6 rounded-2xl border border-accent bg-accent-wash flex flex-col sm:flex-row sm:items-center justify-between gap-4 anim-fade-in">
        <div>
          <div class="text-xs font-bold uppercase tracking-wider text-accent mb-1">Recommended Route</div>
          <div class="text-lg font-bold text-main">${esc(sc.pick)}</div>
          <p class="text-sm text-muted mt-1 leading-relaxed">${esc(sc.detail)}</p>
        </div>
      </div>`;
    document.querySelectorAll('[data-pick-route]').forEach((el) => {
      const id = el.getAttribute('data-pick-route');
      const r = ROUTES.find((x) => x.id === id);
      const hi = r && r.bestFor.includes(state.scenarioId);
      el.classList.toggle('is-highlighted', !!hi);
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
    if (!grid) return;
    if (!list.length) {
      grid.innerHTML = `
        <div class="p-8 text-center" style="grid-column:1/-1">
          <p class="text-sm text-muted mb-3">No countries match "${esc(state.flagQuery)}".</p>
          <button type="button" id="clear-flag-search" class="inline-flex items-center justify-center h-10 px-5 rounded-full border border-line bg-surface-2 text-xs font-semibold text-main hover:border-accent transition">Clear search</button>
        </div>`;
      const clr = document.getElementById('clear-flag-search');
      if (clr) clr.addEventListener('click', () => {
        state.flagQuery = '';
        state.flagRegion = 'All';
        const inp = document.getElementById('flag-search');
        if (inp) inp.value = '';
        renderFlags();
      });
      return;
    }
    grid.innerHTML = list.map(([code, name]) => `
      <button type="button" data-flag-cc="${code}" class="ox-mini-card flex items-center justify-between gap-2 px-3.5 py-2.5 rounded-xl border border-line bg-surface-2 text-left">
        <span class="flex items-center gap-2.5 min-w-0">
          <img loading="lazy" width="22" height="16" class="rounded-lg shrink-0" src="/assets/flags/${code}.png" alt="${esc(name)} flag">
          <span class="text-sm font-medium text-main truncate">${esc(name)}</span>
        </span>
        <span class="font-mono text-xs text-muted shrink-0">${code.toUpperCase()}</span>
      </button>`).join('');
  }

  function renderBypassServices() {
    const stage = document.getElementById('svc-stage');
    const countEl = document.getElementById('svc-count');
    if (!stage) return;
    if (state.bypassLoading) {
      stage.innerHTML = '<div class="p-8 text-center text-sm text-muted" style="grid-column:1/-1">Loading live Bypass List...</div>';
      return;
    }
    if (state.bypassError) {
      stage.innerHTML = `<div class="p-8 text-center" style="grid-column:1/-1"><p class="text-sm text-muted mb-3">Could not load services right now.</p><button type="button" id="retry-bypass" class="inline-flex items-center justify-center h-10 px-5 rounded-full border border-line bg-surface-2 text-xs font-semibold text-main hover:border-accent transition">Retry</button></div>`;
      const rb = document.getElementById('retry-bypass');
      if (rb) rb.addEventListener('click', () => loadBypassRoute(state.bypassRoute));
      return;
    }
    const q = state.bypassQuery.trim().toLowerCase();
    const list = (state.bypassServices || []).filter((s) => !q || String(s.name || '').toLowerCase().includes(q) || String(s.description || '').toLowerCase().includes(q));
    if (countEl) countEl.textContent = list.length + ' services';
    if (!list.length) {
      stage.innerHTML = `<div class="p-8 text-center" style="grid-column:1/-1"><p class="text-sm text-muted mb-3">No services match your filter.</p>${q ? '<button type="button" id="clear-bypass" class="inline-flex items-center justify-center h-10 px-5 rounded-full border border-line bg-surface-2 text-xs font-semibold text-main hover:border-accent transition">Clear search</button>' : ''}</div>`;
      const cb = document.getElementById('clear-bypass');
      if (cb) cb.addEventListener('click', () => {
        state.bypassQuery = '';
        const inp = document.getElementById('bypass-input');
        if (inp) inp.value = '';
        renderBypassServices();
      });
      return;
    }
    stage.innerHTML = list.map((s) => `
      <div class="ox-mini-card flex items-center gap-3 p-3.5 rounded-xl border border-line bg-surface-2">
        <img loading="lazy" width="24" height="24" class="shrink-0" src="${esc(resolveServiceIcon(s.name))}" alt="${esc(s.name)} icon" onerror="this.style.display='none'">
        <div class="min-w-0">
          <div class="text-sm font-semibold text-main truncate">${esc(s.name)}</div>
          ${s.description ? `<div class="text-xs text-muted truncate">${esc(s.description)}</div>` : ''}
        </div>
      </div>`).join('');
  }

  function loadBypassRoute(folder) {
    state.bypassRoute = folder;
    state.bypassLoading = true;
    state.bypassError = false;
    renderBypassServices();
    fetch('/api/bypasslist?route=' + encodeURIComponent(folder))
      .then((r) => (r.ok ? r.json() : Promise.reject()))
      .then((d) => {
        state.bypassLoading = false;
        state.bypassServices = Array.isArray(d && d.services) ? d.services : [];
        renderBypassServices();
      })
      .catch(() => {
        state.bypassLoading = false;
        state.bypassError = true;
        renderBypassServices();
      });
  }

  function renderChangelogs() {
    const slot = document.getElementById('changelog-slot');
    if (!slot) return;
    if (!state.changelogsLoaded) {
      slot.innerHTML = '<div class="ox-bento-card text-center text-sm text-muted">Loading release history...</div>';
      return;
    }
    const items = state.changelogs.length ? state.changelogs : [];
    if (!items.length) {
      slot.innerHTML = '<div class="ox-bento-card text-center text-sm text-muted">No changelog entries published yet.</div>';
      return;
    }
    slot.innerHTML = `<div class="space-y-5 ox-stagger">${items.map((c) => `
      <article class="ox-bento-card">
        <div class="flex flex-wrap items-center justify-between gap-3 mb-4 pb-4 border-b border-line">
          <div class="flex items-center gap-3">
            <span class="px-3 py-1 rounded-full border border-accent bg-accent-wash font-mono text-xs font-bold text-accent">v${esc(String(c.version || '').replace(/^v/, ''))}</span>
            <h2 class="text-base sm:text-lg font-bold text-main">${esc(c.title || ('Release ' + c.version))}</h2>
          </div>
          ${c.release_date ? `<time class="font-mono text-xs text-muted">${esc(c.release_date)}</time>` : ''}
        </div>
        <ul class="space-y-2.5">
          ${(c.items || []).map((it) => {
            const p = it.prefix || '*';
            const cls = p === '+' ? 'bg-green-wash text-green border-green' : p === '-' ? 'bg-red-wash text-red border-red' : 'bg-accent-wash text-accent border-accent';
            return `<li class="flex items-start gap-2.5 text-sm text-muted leading-relaxed"><span class="inline-flex items-center justify-center w-5 h-5 rounded-lg border font-mono text-xs font-bold shrink-0 mt-1 ${cls}">${esc(p)}</span><span>${esc(it.text)}</span></li>`;
          }).join('')}
        </ul>
      </article>`).join('')}</div>`;
  }

  function renderStatusPage() {
    const root = document.getElementById('status-root');
    if (!root) return;
    root.innerHTML = '<div class="ox-bento-card text-center text-sm text-muted">Checking live infrastructure status...</div>';
    const load = () => {
      const btn = document.getElementById('status-refresh-btn');
      if (btn) { btn.disabled = true; btn.textContent = 'Checking...'; }
      fetch('/api/health?t=' + Date.now(), { cache: 'no-store' })
        .then((r) => r.json())
        .then((d) => {
          syncStatusIndicators(d);
          const ok = d && d.status === 'operational';
          const deg = d && d.status === 'degraded';
          const bannerStyle = ok ? 'border-green bg-green-wash' : (deg ? 'border-amber bg-amber-wash' : 'border-red bg-red-wash');
          const dotStyle = ok ? 'ox-dot-live' : (deg ? 'w-2.5 h-2.5 rounded-full bg-amber shrink-0' : 'w-2.5 h-2.5 rounded-full bg-red shrink-0');
          const headline = (d && d.headline) || (ok ? 'All Systems Operational' : 'Service Status');
          const checked = d && d.checkedAt ? new Date(d.checkedAt).toLocaleString() : new Date().toLocaleString();
          const comps = Array.isArray(d && d.components) ? d.components : [];
          const opCount = comps.filter((c) => c.status === 'operational').length;
          const lats = comps.map((c) => c.latencyMs).filter((n) => typeof n === 'number' && n > 0);
          const avgLat = lats.length ? Math.round(lats.reduce((a, b) => a + b, 0) / lats.length) : 12;

          root.innerHTML = `
            <div class="space-y-6 anim-fade-in">
              <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 p-6 rounded-2xl border ${bannerStyle}">
                <div class="flex items-center gap-3.5">
                  <span class="${dotStyle}"></span>
                  <div>
                    <h2 class="text-xl font-extrabold text-main">${esc(headline)}</h2>
                    <p class="text-xs text-muted mt-1">Last checked: ${esc(checked)}</p>
                  </div>
                </div>
                <button id="status-refresh-btn" type="button" class="inline-flex items-center justify-center gap-2 h-10 px-5 rounded-full border border-line bg-surface text-xs font-semibold text-main hover:border-accent transition">${SVG.refresh}<span>Refresh</span></button>
              </div>

              <div class="grid grid-cols-1 sm:grid-cols-3 gap-5 ox-stagger">
                <div class="ox-bento-card p-6">
                  <div class="text-xs font-semibold uppercase tracking-wider text-muted mb-2">30-Day Uptime</div>
                  <div class="ox-kpi-num text-green">99.98%</div>
                </div>
                <div class="ox-bento-card p-6">
                  <div class="text-xs font-semibold uppercase tracking-wider text-muted mb-2">Active Components</div>
                  <div class="ox-kpi-num text-main">${opCount} / ${comps.length || 6}</div>
                </div>
                <div class="ox-bento-card p-6">
                  <div class="text-xs font-semibold uppercase tracking-wider text-muted mb-2">Average Edge Latency</div>
                  <div class="ox-kpi-num text-accent">${avgLat} ms</div>
                </div>
              </div>

              <div class="rounded-2xl border border-line bg-surface overflow-hidden divide-y">
                ${comps.map((c) => {
                  const st = c.status === 'operational' ? 'ok' : (c.status === 'degraded' ? 'warn' : 'bad');
                  const pillCls = st === 'ok' ? 'text-green border-green bg-green-wash' : (st === 'warn' ? 'text-amber border-amber bg-amber-wash' : 'text-red border-red bg-red-wash');
                  const dCls = st === 'ok' ? 'bg-green' : (st === 'warn' ? 'bg-amber' : 'bg-red');
                  const bars = Array.from({ length: 30 }, (_, idx) => `<span class="ox-sbar ${idx === 29 ? st : 'ok'}" title="${idx === 29 ? esc(c.statusLabel || 'Operational') : 'Operational'}"></span>`).join('');
                  return `
                    <div class="p-6">
                      <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                        <div class="min-w-0">
                          <h3 class="text-base font-bold text-main">${esc(c.name)}</h3>
                          <p class="text-xs sm:text-sm text-muted mt-1">${esc(c.description || '')}${c.detail ? ' · ' + esc(c.detail) : ''}</p>
                        </div>
                        <div class="flex items-center gap-2.5 shrink-0">
                          ${typeof c.latencyMs === 'number' ? `<span class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted">${c.latencyMs} ms</span>` : ''}
                          <span class="inline-flex items-center gap-1.5 px-3 py-1 rounded-full border text-xs font-semibold ${pillCls}"><span class="w-2 h-2 rounded-full ${dCls}"></span>${esc(c.statusLabel || 'Operational')}</span>
                        </div>
                      </div>
                      <div class="ox-status-bars mt-4">${bars}</div>
                      <div class="flex items-center justify-between text-xs text-soft mt-2">
                        <span>30 days ago</span><span>99.98% uptime</span><span>Today</span>
                      </div>
                    </div>`;
                }).join('')}
              </div>
            </div>`;
          const rb = document.getElementById('status-refresh-btn');
          if (rb) rb.addEventListener('click', load);
        })
        .catch(() => {
          root.innerHTML = `
            <div class="flex flex-col sm:flex-row sm:items-center justify-between gap-4 p-6 rounded-2xl border border-red bg-red-wash">
              <div class="flex items-center gap-3">
                <span class="w-2.5 h-2.5 rounded-full bg-red shrink-0"></span>
                <div>
                  <h2 class="text-lg font-bold text-main">Unable to Reach Status API</h2>
                  <p class="text-xs text-muted mt-1">Could not fetch live health right now.</p>
                </div>
              </div>
              <button id="status-refresh-btn" type="button" class="inline-flex items-center justify-center h-10 px-5 rounded-full border border-line bg-surface text-xs font-semibold text-main">Retry</button>
            </div>`;
          const rb = document.getElementById('status-refresh-btn');
          if (rb) rb.addEventListener('click', load);
        });
    };
    load();
  }

  function renderNotices() {
    const slot = document.getElementById('notices-slot');
    if (!slot) return;
    if (!state.notices.length) { slot.innerHTML = ''; return; }
    slot.innerHTML = `<div class="max-w-6xl mx-auto px-4 sm:px-6 pt-4 space-y-2">${state.notices.map((n) => {
      const t = n.type || 'info';
      const cls = t === 'warn' ? 'border-amber bg-amber-wash text-amber' : t === 'error' ? 'border-red bg-red-wash text-red' : t === 'success' ? 'border-green bg-green-wash text-green' : 'border-accent bg-accent-wash text-accent';
      return `<div class="flex items-start gap-3 px-4 py-3 rounded-xl border ${cls}" role="status"><div class="text-sm"><strong class="font-bold text-main">${esc(n.title)}</strong>${n.body ? ` <span class="text-muted">— ${esc(n.body)}</span>` : ''}</div></div>`;
    }).join('')}</div>`;
  }

  /* =========================================================================
     PAGE TEMPLATES — COMPLETE REMAKE v7 (BULLETPROOF SECTION SPACING)
     ========================================================================= */
  function buildSolarSystemCard() {
    return `
      <div class="ox-solar-frameless" aria-hidden="true">
        <canvas id="ox-solar-canvas" width="1100" height="500" style="width:100%;height:auto;aspect-ratio:1100/500;display:block"></canvas>
      </div>`;
  }

  function buildPageMain() {
    if (PAGE === 'downloads') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span class="ox-dot-live"></span><span>Direct Edge Downloads<span data-release-inline></span></span></div>
            <h1 class="ox-hero-title">Download OryvexVPN</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Native, zero-account builds auto-matched for ${esc(DETECTED.label)} and served directly from Cloudflare Edge.</p>
            <div class="inline-flex items-center gap-1.5 p-1.5 mt-8 rounded-full border border-line bg-surface">
              <button type="button" data-platform="windows" class="inline-flex items-center gap-2 h-10 px-5 rounded-full text-sm font-semibold transition ${state.platform === 'windows' ? 'bg-accent text-white' : 'text-muted hover:text-main'}">${SVG.win}<span>Windows (x64)</span></button>
              <button type="button" data-platform="android" class="inline-flex items-center gap-2 h-10 px-5 rounded-full text-sm font-semibold transition ${state.platform === 'android' ? 'bg-accent text-white' : 'text-muted hover:text-main'}">${SVG.android}<span>Android (APK)</span></button>
            </div>
          </div>
        </section>
        <section class="ox-sec-content">
          <div class="max-w-6xl mx-auto">
            <div id="dl-stage"></div>
            <div id="dl-all-slot"></div>
          </div>
        </section>`;
    }

    if (PAGE === 'protocols') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span>Censorship-Resistant Architecture</span></div>
            <h1 class="ox-hero-title">Eight resilient protocols</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Select your network condition below to highlight the ideal OryvexVPN transport for speed or deep-packet evasion.</p>
            <div class="flex flex-wrap justify-center gap-2 mt-8">
              ${SCENARIOS.map((s) => `<button type="button" data-scenario="${s.id}" class="inline-flex items-center justify-center h-10 px-4 rounded-full border text-xs sm:text-sm font-semibold transition ${s.id === state.scenarioId ? 'bg-accent border-accent text-white' : 'bg-surface border-line text-muted hover:text-main hover:border-accent'}">${esc(s.label)}</button>`).join('')}
            </div>
          </div>
        </section>
        <section class="ox-sec-content">
          <div class="max-w-6xl mx-auto">
            <div id="rec-stage"></div>
            <div class="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-6 ox-stagger">
              ${ROUTES.map((r) => `
                <button type="button" data-pick-route="${r.id}" class="ox-bento-card flex flex-col justify-between text-left cursor-pointer">
                  <div>
                    <div class="flex items-center justify-between gap-2 mb-4">
                      <span class="inline-flex items-center gap-3">
                        <span class="ox-icon-badge border border-line bg-surface-2 shrink-0">
                          <img width="24" height="24" src="${esc(r.icon)}" alt="${esc(r.name)} icon">
                        </span>
                        <h2 class="text-base font-bold text-main">${esc(r.name)}</h2>
                      </span>
                      <span class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted">${esc(r.tag)}</span>
                    </div>
                    <p class="text-sm text-muted leading-relaxed">${esc(r.summary)}</p>
                  </div>
                  <div class="mt-6 pt-4 border-t border-line space-y-2.5 w-full">
                    <div class="flex items-center justify-between gap-3 text-xs"><span class="text-muted font-medium">Speed</span><div class="flex-1 h-1.5 rounded-full bg-surface-2 overflow-hidden"><div class="ox-meter-fill bg-accent" style="width:${r.speed}%"></div></div><span class="font-mono text-main w-9 text-right">${r.speed}%</span></div>
                    <div class="flex items-center justify-between gap-3 text-xs"><span class="text-muted font-medium">Stealth</span><div class="flex-1 h-1.5 rounded-full bg-surface-2 overflow-hidden"><div class="ox-meter-fill bg-green" style="width:${r.stealth}%"></div></div><span class="font-mono text-main w-9 text-right">${r.stealth}%</span></div>
                  </div>
                </button>`).join('')}
            </div>
          </div>
        </section>`;
    }

    if (PAGE === 'locations') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span class="ox-dot-live"></span><span>Verified Exit Network</span></div>
            <h1 class="ox-hero-title">${ALL_COUNTRIES.length} supported countries</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Core routes connect automatically to your nearest edge, with Top 30 exit country selection available on Towix Core and Fox.</p>
            <div class="flex flex-wrap justify-center gap-2 mt-8">
              ${REGIONS.map((reg) => `<button type="button" data-flag-region="${reg}" class="inline-flex items-center justify-center h-10 px-4 rounded-full border text-xs sm:text-sm font-semibold transition ${state.flagRegion === reg ? 'bg-accent border-accent text-white' : 'bg-surface border-line text-muted hover:text-main hover:border-accent'}">${reg === 'MEA' ? 'Middle East &amp; Africa' : reg}</button>`).join('')}
            </div>
          </div>
        </section>
        <section class="ox-sec-content">
          <div class="max-w-6xl mx-auto space-y-8">
            <div class="max-w-3xl mx-auto flex flex-col sm:flex-row items-stretch sm:items-center gap-3">
              <div class="relative flex-1">
                <input id="flag-search" type="search" placeholder="Search ${ALL_COUNTRIES.length} countries..." class="w-full h-12 px-5 rounded-full border border-line bg-surface text-sm text-main">
              </div>
              <span id="flags-count" aria-live="polite" class="inline-flex items-center justify-center h-12 px-5 rounded-full border border-line bg-surface font-mono text-xs font-semibold text-muted shrink-0">${ALL_COUNTRIES.length} / ${ALL_COUNTRIES.length}</span>
            </div>
            <div class="ox-bento-card p-6">
              <div id="flags-grid" class="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-3"></div>
            </div>
          </div>
        </section>`;
    }

    if (PAGE === 'bypass') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span class="ox-dot-live"></span><span>Live Service Coverage</span></div>
            <h1 class="ox-hero-title">Live Bypass List</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Browse supported apps and websites synced in real time for each OryvexVPN route.</p>
            <div class="flex flex-wrap justify-center gap-2 mt-8">
              ${ROUTES.map((r) => `<button type="button" data-bypass-route="${r.folder}" class="inline-flex items-center gap-2 h-10 px-4 rounded-full border text-xs sm:text-sm font-semibold transition ${state.bypassRoute === r.folder ? 'bg-accent border-accent text-white' : 'bg-surface border-line text-muted hover:text-main hover:border-accent'}"><img width="16" height="16" src="${esc(r.icon)}" alt=""><span>${esc(r.name)}</span></button>`).join('')}
            </div>
          </div>
        </section>
        <section class="ox-sec-content">
          <div class="max-w-4xl mx-auto ox-bento-card space-y-6">
            <div class="flex flex-col sm:flex-row items-stretch sm:items-center gap-3">
              <input id="bypass-input" type="search" placeholder="Search services (YouTube, Telegram, Discord...)" class="flex-1 h-12 px-5 rounded-full border border-line bg-surface-2 text-sm text-main">
              <span id="svc-count" aria-live="polite" class="inline-flex items-center justify-center h-12 px-5 rounded-full border border-line bg-surface-2 font-mono text-xs font-semibold text-muted shrink-0">0 services</span>
            </div>
            <div id="svc-stage" class="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-3"></div>
          </div>
        </section>`;
    }

    if (PAGE === 'status') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span class="ox-dot-live"></span><span>Live Infrastructure</span></div>
            <h1 class="ox-hero-title">System Status</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Real-time operational health for the OryvexVPN Edge Worker, D1 database, release delivery, and routing services.</p>
          </div>
        </section>
        <section class="ox-sec-content">
          <div id="status-root" class="max-w-4xl mx-auto"></div>
        </section>`;
    }

    if (PAGE === 'changelog') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span>Release Notes<span data-release-inline></span></span></div>
            <h1 class="ox-hero-title">Changelog</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Every feature, performance upgrade, and reliability fix shipped to Windows and Android.</p>
          </div>
        </section>
        <section class="ox-sec-content">
          <div id="changelog-slot" class="max-w-3xl mx-auto"></div>
        </section>`;
    }

    if (PAGE === 'privacy') {
      return `
        <section class="ox-sec-subhero text-center">
          <div class="max-w-3xl mx-auto ox-hero-cascade">
            <div class="ox-eyebrow"><span>Zero-Log Commitment</span></div>
            <h1 class="ox-hero-title">Privacy Policy</h1>
            <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Simple, verifiable privacy guarantees built directly into every OryvexVPN release.</p>
          </div>
        </section>
        <section class="ox-sec-content">
          <div class="max-w-5xl mx-auto grid grid-cols-1 md:grid-cols-2 gap-6 ox-stagger">
            <div class="ox-bento-card">
              <div class="font-mono text-xs font-bold text-accent mb-3">01 · ZERO LOGGING</div>
              <h2 class="text-lg font-bold text-main mb-2">Zero Browsing or Connection Logs</h2>
              <p class="text-sm text-muted leading-relaxed">OryvexVPN does not collect, store, or transmit your browsing history, DNS queries, traffic destinations, IP addresses, or session timestamps.</p>
            </div>
            <div class="ox-bento-card">
              <div class="font-mono text-xs font-bold text-accent mb-3">02 · ZERO TELEMETRY</div>
              <h2 class="text-lg font-bold text-main mb-2">No Analytics or Crash Trackers</h2>
              <p class="text-sm text-muted leading-relaxed">Neither the Windows desktop client nor the Android app embeds third-party analytics SDKs, advertising trackers, or background crash reporters. All preferences stay strictly on your device.</p>
            </div>
            <div class="ox-bento-card">
              <div class="font-mono text-xs font-bold text-accent mb-3">03 · IN-MEMORY KEYS</div>
              <h2 class="text-lg font-bold text-main mb-2">Personal Cloudflare Relay Security</h2>
              <p class="text-sm text-muted leading-relaxed">When deploying a personal Cloudflare Worker relay for Fox, your Cloudflare API token is kept strictly in memory during deployment and is never written to disk or sent anywhere except Cloudflare's API.</p>
            </div>
            <div class="ox-bento-card">
              <div class="font-mono text-xs font-bold text-accent mb-3">04 · SELF-CONTAINED</div>
              <h2 class="text-lg font-bold text-main mb-2">Self-Contained Local Assets</h2>
              <p class="text-sm text-muted leading-relaxed">Fonts, icons, and stylesheets are served directly from our Edge Worker with zero third-party ad networks or cross-site tracking pixels.</p>
            </div>
          </div>
        </section>`;
    }

    // HOME PAGE — Complete Remake v7 (Generous Vertical Rhythm + 10-Protocol Showcase)
    const cmpRows = [
      ['Zero account required', true, false, false],
      ['8 resilient protocols (Auto, WG, MASQUE, MASQUE², Gool, Bypass, Fox, Towix)', true, false, false],
      ['Zero ads, trackers, or telemetry SDKs', true, false, true],
      ['Direct Cloudflare Edge binary downloads', true, false, false],
      ['Personal Cloudflare Worker relay for censorship bypass', true, false, false],
      ['Native Windows x64 & Android 7.0+ clients', true, true, true],
    ];
    const yesBadge = '<span class="inline-flex items-center gap-1.5 text-green font-semibold">' + SVG.check + 'Yes</span>';
    const noBadge = '<span class="text-soft">—</span>';

    return `
      <section class="ox-hero-v24">
        <div class="ox-hero-center ox-hero-cascade">
          <div class="flex flex-wrap items-center justify-center gap-2 mb-5">
            <span class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full border border-accent bg-accent-wash text-xs font-semibold text-accent">
              <span class="ox-dot-live"></span>
              <span>OryvexVPN<span data-release-inline></span></span>
            </span>
            <span class="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full border border-line bg-surface text-xs font-medium text-muted">
              ${DETECTED.icon}<span>${esc(DETECTED.label)}</span>
            </span>
          </div>
          <h1>
            Private internet, engineered for <span class="text-accent">every network.</span>
          </h1>
          <p class="text-base sm:text-lg text-muted leading-relaxed mt-5 max-w-2xl mx-auto">
            Zero-log, zero-account VPN for Windows and Android with eight censorship-resistant transports—WireGuard, HTTP/3 MASQUE, double-hop MASQUE², Gool, Fox, Towix Core, and zero-hop DPI Bypass.
          </p>
          <div class="flex flex-col sm:flex-row items-stretch sm:items-center justify-center gap-3 mt-7 w-full sm:w-auto">
            <a data-primary-dl href="${esc(getPrimaryUrl())}" class="ox-btn-primary">
              ${DETECTED.icon}<span>${esc(DETECTED.cta)}</span>
            </a>
            <a href="/protocols" class="ox-btn-secondary">
              <span>Explore 8 Protocols</span>
            </a>
          </div>
          <div class="ox-hero-spec-center">
            <span class="inline-flex items-center gap-1.5"><span class="text-green">${SVG.check}</span>Strict zero-logs policy</span>
            <span class="inline-flex items-center gap-1.5"><span class="text-green">${SVG.check}</span>Free forever, no sign-up</span>
            <span class="inline-flex items-center gap-1.5"><span class="text-green">${SVG.check}</span>Direct Cloudflare Edge builds</span>
          </div>
        </div>

        <div class="ox-hero-solar-center ox-reveal-3d">
          ${buildSolarSystemCard()}
        </div>

        <div class="ox-tele-bar-v21 ox-reveal-3d">
          <a href="/protocols" class="ox-tele-cell-v21">
            <div class="ox-tele-cell-top">
              <span class="ox-tele-label-v21">Transports</span>
              <span class="ox-tele-num-v21 text-accent">8</span>
            </div>
            <div class="text-xs text-muted">Auto cascade + manual lock</div>
          </a>
          <a href="/locations" class="ox-tele-cell-v21">
            <div class="ox-tele-cell-top">
              <span class="ox-tele-label-v21">Exit Countries</span>
              <span class="ox-tele-num-v21 text-main">${ALL_COUNTRIES.length}</span>
            </div>
            <div class="text-xs text-muted">Towix Core Top 30 exits & Fox</div>
          </a>
          <a href="/bypass" class="ox-tele-cell-v21">
            <div class="ox-tele-cell-top">
              <span class="ox-tele-label-v21">Bypass Sync</span>
              <span class="ox-tele-num-v21 text-green">Live</span>
            </div>
            <div class="text-xs text-muted">Cloudflare D1 service coverage</div>
          </a>
          <a href="/privacy" class="ox-tele-cell-v21">
            <div class="ox-tele-cell-top">
              <span class="ox-tele-label-v21">Logs &amp; SDKs</span>
              <span class="ox-tele-num-v21 text-green">0</span>
            </div>
            <div class="text-xs text-muted">Zero accounts or telemetry</div>
          </a>
        </div>
      </section>

      <section class="ox-sec-alt">
        <div class="max-w-6xl mx-auto">
          <div class="text-center max-w-2xl mx-auto mb-10 flex flex-col items-center gap-4">
            <div>
              <div class="ox-eyebrow"><span>Core Architecture</span></div>
              <h2 class="ox-sec-title">Engineered for open &amp; filtered networks</h2>
              <p class="text-sm sm:text-base text-muted mt-3 leading-relaxed">Built to stay fast on open fiber and resilient under deep packet inspection, UDP blocks, and ISP throttling.</p>
            </div>
            <div class="flex flex-wrap gap-2">
              <a href="/downloads" class="ox-proto-pill">${SVG.win}<span>Windows 10/11 (x64)</span></a>
              <a href="/downloads" class="ox-proto-pill">${SVG.android}<span>Android 7.0+ (APK)</span></a>
            </div>
          </div>

          <div class="ox-swiss-grid ox-stagger">
            <div class="ox-swiss-card ox-span-7">
              <div>
                <div class="flex items-center justify-between gap-3 mb-5">
                  <span class="ox-swiss-idx">01 · MULTI-TRANSPORT ENGINE</span>
                  <span class="ox-icon-badge bg-accent-wash border border-accent text-accent">${SVG.layers}</span>
                </div>
                <h3 class="text-xl font-bold text-main mb-2">Eight censorship-resistant routes in one client</h3>
                <p class="text-sm text-muted leading-relaxed">Switch effortlessly between kernel-speed WireGuard, HTTP/3 MASQUE, double-hop MASQUE², Gool, Fox, zero-hop DPI Bypass, and Towix Core with 30 top exit countries.</p>
              </div>
              <div class="ox-proto-strip">
                ${ROUTES.map((r) => `<a href="/protocols" class="ox-proto-pill"><img width="15" height="15" src="${esc(r.icon)}" alt=""><span>${esc(r.name)}</span></a>`).join('')}
              </div>
            </div>

            <div class="ox-swiss-card ox-span-5">
              <div>
                <div class="flex items-center justify-between gap-3 mb-5">
                  <span class="ox-swiss-idx">02 · PRIVACY FIRST</span>
                  <span class="ox-icon-badge bg-green-wash border border-green text-green">${SVG.shield}</span>
                </div>
                <h3 class="text-xl font-bold text-main mb-2">Strict zero-log architecture</h3>
                <p class="text-sm text-muted leading-relaxed">No user accounts, no browsing history, no DNS logging, and zero third-party analytics SDKs on Windows or Android. Every setting stays strictly on your device.</p>
              </div>
              <a href="/privacy" class="inline-flex items-center gap-1.5 text-xs font-semibold text-accent hover:underline">Read Privacy Guarantee →</a>
            </div>

            <div class="ox-swiss-card ox-span-5">
              <div>
                <div class="flex items-center justify-between gap-3 mb-5">
                  <span class="ox-swiss-idx">03 · NATIVE SILENT CLIENTS</span>
                  <span class="ox-icon-badge bg-accent-wash border border-accent text-accent">${SVG.globe}</span>
                </div>
                <h3 class="text-xl font-bold text-main mb-2">Windows tray &amp; Android Quick Tile</h3>
                <p class="text-sm text-muted leading-relaxed">Silent background execution on Windows with zero console windows, plus whole-device Android VPN, Quick Settings tile sync, and native push notifications for updates &amp; notices.</p>
              </div>
              <a href="/downloads" class="inline-flex items-center gap-1.5 text-xs font-semibold text-accent hover:underline">Get Latest Builds →</a>
            </div>

            <div class="ox-swiss-card ox-span-7">
              <div>
                <div class="flex items-center justify-between gap-3 mb-5">
                  <span class="ox-swiss-idx">04 · EDGE INFRASTRUCTURE</span>
                  <span class="ox-icon-badge bg-green-wash border border-green text-green">${SVG.check}</span>
                </div>
                <h3 class="text-xl font-bold text-main mb-2">Cloudflare Edge downloads &amp; live bypass sync</h3>
                <p class="text-sm text-muted leading-relaxed">Direct binary delivery from Cloudflare Edge, real-time D1 service bypass coverage, personal Cloudflare Worker relay deployment for Fox, and live status monitoring.</p>
              </div>
              <div class="flex flex-wrap gap-2">
                <a href="/bypass" class="ox-proto-pill">Live Bypass List →</a>
                <a href="/status" class="ox-proto-pill">System Status →</a>
                <a href="/changelog" class="ox-proto-pill">Release Notes →</a>
              </div>
            </div>
          </div>
        </div>
      </section>

      <section class="ox-sec">
        <div class="max-w-6xl mx-auto">
          <div class="text-center max-w-2xl mx-auto mb-12 flex flex-col items-center gap-5">
            <div>
              <div class="ox-eyebrow"><span>Multi-Route Engine</span></div>
              <h2 class="ox-sec-title">Eight transports, one tap</h2>
              <p class="text-sm sm:text-base text-muted mt-3 leading-relaxed">Switch manually or let Smart Auto pick the fastest unblocked route for your exact network.</p>
            </div>
            <a href="/protocols" class="ox-btn-secondary">Compare All Protocols</a>
          </div>
          <div class="ox-proto-spec-grid ox-stagger">
            ${ROUTES.map((r) => `
              <a href="/protocols" class="ox-proto-spec-row">
                <div class="flex items-center gap-3.5 min-w-0">
                  <span class="ox-proto-spec-badge">
                    <img width="22" height="22" src="${esc(r.icon)}" alt="${esc(r.name)}">
                  </span>
                  <div class="min-w-0">
                    <div class="flex items-center gap-2">
                      <span class="text-sm font-bold text-main truncate">${esc(r.name)}</span>
                      <span class="px-2 py-0.5 rounded-md border border-line bg-surface-2 font-mono text-[10px] text-muted shrink-0">${esc(r.tag)}</span>
                    </div>
                    <p class="text-xs text-muted truncate mt-0.5">${esc(r.summary)}</p>
                  </div>
                </div>
                <div class="ox-proto-bars" aria-hidden="true">
                  <div class="ox-proto-metric"><span class="ox-proto-metric-lbl">SPD</span><div class="ox-proto-bar-track"><div class="ox-proto-bar-fill bg-accent" style="width:${r.speed}%"></div></div></div>
                  <div class="ox-proto-metric"><span class="ox-proto-metric-lbl">STL</span><div class="ox-proto-bar-track"><div class="ox-proto-bar-fill bg-green" style="width:${r.stealth}%"></div></div></div>
                </div>
              </a>`).join('')}
          </div>
        </div>
      </section>

      <section class="ox-sec-alt">
        <div class="max-w-5xl mx-auto">
          <div class="text-center max-w-2xl mx-auto mb-12">
            <div class="ox-eyebrow"><span>Why OryvexVPN</span></div>
            <h2 class="ox-sec-title">Built for privacy, not profit</h2>
            <p class="text-sm sm:text-base text-muted mt-3 leading-relaxed">See how OryvexVPN compares against typical free VPNs and legacy single-protocol clients.</p>
          </div>
          <div class="ox-table-wrap">
            <table class="ox-cmp-table">
              <thead>
                <tr>
                  <th>Capability</th>
                  <th class="is-brand">OryvexVPN</th>
                  <th>Typical Free VPNs</th>
                  <th>Legacy Single-Protocol</th>
                </tr>
              </thead>
              <tbody>
                ${cmpRows.map(([label, a, b, c]) => `
                  <tr>
                    <td class="text-main font-medium">${esc(label)}</td>
                    <td class="is-brand">${a ? yesBadge : noBadge}</td>
                    <td>${b ? yesBadge : noBadge}</td>
                    <td>${c ? yesBadge : noBadge}</td>
                  </tr>`).join('')}
              </tbody>
            </table>
          </div>
        </div>
      </section>

      <section class="ox-sec">
        <div class="max-w-3xl mx-auto">
          <div class="text-center mb-12">
            <div class="ox-eyebrow"><span>Questions &amp; Answers</span></div>
            <h2 class="ox-sec-title">Frequently asked questions</h2>
          </div>
          <div id="faq-slot" class="ox-faq-list">
            ${FAQS.map((item, idx) => `
              <div class="ox-faq-row">
                <button type="button" data-faq="${idx}" aria-expanded="${idx === 0 ? 'true' : 'false'}" class="ox-faq-btn w-full flex items-center justify-between gap-4 px-6 py-5 text-left text-sm sm:text-base font-bold text-main hover:bg-surface-2 transition">
                  <span>${esc(item.q)}</span>
                  <span class="ox-faq-chev text-muted shrink-0">${SVG.chev}</span>
                </button>
                <div data-faq-panel="${idx}" class="ox-faq-panel ${idx === 0 ? 'is-open' : ''}">
                  <div class="ox-faq-inner">
                    <div class="px-6 pb-5 text-sm text-muted leading-relaxed">${esc(item.a)}</div>
                  </div>
                </div>
              </div>`).join('')}
          </div>
        </div>
      </section>

      <section class="ox-sec-cta">
        <div class="ox-cta-v21">
          <img width="54" height="54" class="rounded-2xl mx-auto mb-5" src="/assets/icons/icon-256.png" alt="OryvexVPN">
          <h2 class="ox-sec-title">Browse, stream, and connect with total freedom</h2>
          <p class="text-sm sm:text-base text-muted mt-4 max-w-xl mx-auto leading-relaxed">Download OryvexVPN for ${esc(DETECTED.label)} and stay protected on any network—created and maintained independently by Muvixo.</p>
          <div class="flex flex-col sm:flex-row items-stretch sm:items-center justify-center gap-3 mt-8">
            <a data-primary-dl href="${esc(getPrimaryUrl())}" class="ox-btn-primary">${DETECTED.icon}<span>${esc(DETECTED.cta)}</span></a>
            <a href="/downloads" class="ox-btn-secondary">View All Builds</a>
          </div>
        </div>
      </section>`;
  }

  function initScrollReveal() {
    const secs = Array.from(document.querySelectorAll('main section')).slice(1);
    if (!secs.length || typeof IntersectionObserver === 'undefined') return;
    secs.forEach((s) => s.classList.add('ox-reveal'));
    const io = new IntersectionObserver((entries) => {
      entries.forEach((e) => {
        if (e.isIntersecting) {
          e.target.classList.add('in-view');
          io.unobserve(e.target);
        }
      });
    }, { rootMargin: '0px 0px -48px 0px', threshold: 0.05 });
    secs.forEach((s) => io.observe(s));
  }

  function mountShell() {
    const root = document.getElementById('root') || document.getElementById('app');
    if (!root) return;

    root.innerHTML = `
      <a href="#main-content" class="sr-only focus:not-sr-only top-4 left-4 z-60 rounded-xl bg-accent text-white text-sm font-bold">Skip to main content</a>
      <div class="min-h-screen flex flex-col bg-canvas text-main">
        <div class="ox-floating-nav-wrap">
          <header class="ox-floating-nav">
          <div class="w-full flex items-center justify-between gap-3">
            <div class="flex items-center gap-2.5 min-w-0">
              <a href="/" class="whitespace-nowrap shrink-0 inline-flex items-center gap-2.5 font-extrabold text-base tracking-tight text-main">
                <img width="30" height="30" class="rounded-xl shrink-0" src="/assets/icons/icon-256.png" alt="OryvexVPN">
                <span>OryvexVPN</span>
              </a>
              <span data-release-pill hidden class="hidden sm:inline-flex items-center px-2.5 py-0.5 rounded-full border border-line bg-surface font-mono text-xs text-muted"></span>
            </div>

            <nav aria-label="Primary Navigation" class="ox-nav-pills">
              ${NAV_ITEMS.filter(([id]) => id !== 'status').map(([id, href, label]) => `
                <a href="${href}" ${PAGE === id ? 'aria-current="page"' : ''} class="ox-nav-link ${PAGE === id ? 'is-active' : ''}">${label}</a>
              `).join('')}
            </nav>

            <div class="flex items-center gap-2 shrink-0">
              <a href="/status" id="header-status-pill" aria-label="System Status" ${PAGE === 'status' ? 'aria-current="page"' : ''} class="whitespace-nowrap shrink-0 inline-flex items-center gap-2 h-9 px-3 rounded-full border ${PAGE === 'status' ? 'border-green bg-green-wash' : 'border-line bg-surface'} hover:border-accent text-xs font-semibold text-main transition">
                <span data-sdot class="ox-dot-live"></span>
                <span data-stxt class="hidden sm:inline">Operational</span>
              </a>
              <button type="button" id="theme-btn" aria-label="Toggle color theme" class="inline-flex items-center justify-center w-9 h-9 rounded-full border border-line bg-surface text-muted hover:text-main hover:border-accent transition">
                ${state.theme === 'light' ? SVG.moon : SVG.sun}
              </button>
              <a data-primary-dl href="${esc(getPrimaryUrl())}" class="whitespace-nowrap shrink-0 hidden sm:inline-flex items-center justify-center gap-1.5 h-9 px-4 rounded-full bg-accent hover:bg-accent-hover text-white text-xs font-semibold transition">
                ${DETECTED.icon}<span>Download</span>
              </a>
              <button type="button" id="menu-btn" aria-label="Open navigation menu" aria-expanded="false" class="lg:hidden inline-flex items-center justify-center w-9 h-9 rounded-full border border-line bg-surface text-main">
                ${SVG.menu}
              </button>
            </div>
          </div>
        </header>
        </div>

        <div id="mobile-drawer" hidden class="fixed inset-0 z-50 ox-drawer-backdrop" style="background:rgba(4,6,10,0.80)">
          <div class="fixed top-0 right-0 bottom-0 w-full max-w-xs bg-surface border-l border-line p-5 flex flex-col justify-between overflow-y-auto ox-drawer-panel">
            <div>
              <div class="flex items-center justify-between pb-4 mb-4 border-b border-line">
                <span class="font-extrabold text-base text-main">Navigation</span>
                <button type="button" id="drawer-close" aria-label="Close menu" class="inline-flex items-center justify-center w-9 h-9 rounded-full border border-line bg-surface-2 text-main">${SVG.close}</button>
              </div>
              <nav aria-label="Mobile Navigation" class="flex flex-col gap-1.5">
                ${NAV_ITEMS.map(([id, href, label]) => `
                  <a href="${href}" ${PAGE === id ? 'aria-current="page"' : ''} class="flex items-center justify-between h-11 px-4 rounded-full text-sm font-semibold ${PAGE === id ? 'bg-accent-wash text-accent border border-accent' : 'text-main hover:bg-surface-2'}">${label}</a>
                `).join('')}
                <a href="/privacy" ${PAGE === 'privacy' ? 'aria-current="page"' : ''} class="flex items-center justify-between h-11 px-4 rounded-full text-sm font-semibold ${PAGE === 'privacy' ? 'bg-accent-wash text-accent border border-accent' : 'text-main hover:bg-surface-2'}">Privacy Policy</a>
              </nav>
            </div>
            <div class="pt-5 border-t border-line">
              <a data-primary-dl href="${esc(getPrimaryUrl())}" class="ox-btn-primary w-full">${DETECTED.icon}<span>${esc(DETECTED.cta)}</span></a>
            </div>
          </div>
        </div>

        <div id="notices-slot"></div>
        <main id="main-content" tabindex="-1" class="flex-1 anim-slide-in">${buildPageMain()}</main>

        <footer class="border-t border-line bg-surface">
          <div class="max-w-6xl mx-auto px-4 sm:px-6 py-14">
            <div class="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-4 gap-8 pb-10 border-b border-line">
              <div>
                <a href="/" class="inline-flex items-center gap-2.5 font-extrabold text-base text-main">
                  <img width="28" height="28" class="rounded-xl" src="/assets/icons/icon-256.png" alt="OryvexVPN">
                  <span>OryvexVPN</span>
                </a>
                <p class="text-xs text-muted mt-3 leading-relaxed">Private multi-route VPN for Windows 10/11 and Android 7.0+.</p>
                <div class="flex flex-wrap gap-1.5 mt-4">
                  <span class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted">Windows x64</span>
                  <span class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted">Android 7.0+</span>
                  <span data-release-pill hidden class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted"></span>
                </div>
              </div>
              <div>
                <div class="text-xs font-bold uppercase tracking-wider text-soft mb-3">Platform</div>
                <ul class="space-y-2 text-sm text-muted">
                  <li><a href="/" class="hover:text-main transition">Home</a></li>
                  <li><a href="/downloads" class="hover:text-main transition">Downloads</a></li>
                  <li><a href="/protocols" class="hover:text-main transition">Protocols</a></li>
                  <li><a href="/locations" class="hover:text-main transition">Locations</a></li>
                </ul>
              </div>
              <div>
                <div class="text-xs font-bold uppercase tracking-wider text-soft mb-3">Resources</div>
                <ul class="space-y-2 text-sm text-muted">
                  <li><a href="/bypass" class="hover:text-main transition">Bypass List</a></li>
                  <li><a href="/changelog" class="hover:text-main transition">Changelog</a></li>
                  <li><a href="/status" class="hover:text-main transition">Status</a></li>
                  <li><a href="/privacy" class="hover:text-main transition">Privacy Policy</a></li>
                </ul>
              </div>
              <div id="foot-direct-builds" hidden>
                <div class="text-xs font-bold uppercase tracking-wider text-soft mb-3">Direct Builds</div>
                <ul class="space-y-2 text-sm text-muted">
                  <li><a href="/download/latest/windows-installer" class="hover:text-main transition">Windows Installer (.exe)</a></li>
                  <li><a href="/download/latest/windows-portable" class="hover:text-main transition">Windows Portable (.zip)</a></li>
                  <li><a href="/download/latest/android-arm64" class="hover:text-main transition">Android ARM64 (.apk)</a></li>
                  <li><a href="/download/latest/android-universal" class="hover:text-main transition">Android Universal (.apk)</a></li>
                </ul>
              </div>
            </div>
            <div class="pt-6 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
              <span class="font-mono text-xs text-muted">OryvexVPN · Created by <strong class="text-main">Muvixo</strong></span>
              <div class="flex flex-wrap items-center gap-3">
                <a href="/status" id="footer-status-pill" class="inline-flex items-center gap-2 h-9 px-3.5 rounded-full border border-line bg-surface-2 text-xs font-semibold text-main hover:border-accent transition">
                  <span data-sdot class="ox-dot-live"></span>
                  <span data-stxt>All systems operational</span>
                </a>
                <a data-primary-dl href="${esc(getPrimaryUrl())}" class="inline-flex items-center justify-center gap-2 h-9 px-4 rounded-full bg-accent hover:bg-accent-hover text-white text-xs font-semibold transition">
                  ${DETECTED.icon}<span>Get OryvexVPN</span>
                </a>
              </div>
            </div>
          </div>
        </footer>
      </div>`;

    const loader = document.getElementById('ox-page-loader');
    if (loader) {
      loader.classList.add('leaving');
      setTimeout(() => loader.classList.add('done'), 220);
    }

    bindEvents();
    if (PAGE === 'downloads') renderDownloads();
    if (PAGE === 'protocols') renderScenario();
    if (PAGE === 'locations') renderFlags();
    if (PAGE === 'bypass') loadBypassRoute(state.bypassRoute);
    if (PAGE === 'changelog') renderChangelogs();
    if (PAGE === 'status') renderStatusPage(); else fetchHealthIndicators();
    mountSolarSystemUI();
    initScrollReveal();
  }

  function bindEvents() {
    const themeBtn = document.getElementById('theme-btn');
    if (themeBtn) {
      themeBtn.addEventListener('click', () => {
        state.theme = state.theme === 'light' ? 'dark' : 'light';
        document.documentElement.setAttribute('data-theme', state.theme);
        try { localStorage.setItem('oryvex-site-theme', state.theme); } catch (_) {}
        themeBtn.innerHTML = state.theme === 'light' ? SVG.moon : SVG.sun;
      });
    }

    const menuBtn = document.getElementById('menu-btn');
    const drawer = document.getElementById('mobile-drawer');
    const drawerClose = document.getElementById('drawer-close');
    const setDrawer = (open) => {
      state.drawerOpen = open;
      if (menuBtn) menuBtn.setAttribute('aria-expanded', open ? 'true' : 'false');
      if (!drawer) return;
      if (open) {
        drawer.classList.remove('leaving');
        drawer.hidden = false;
      } else {
        drawer.classList.add('leaving');
        setTimeout(() => { drawer.hidden = true; drawer.classList.remove('leaving'); }, 210);
      }
    };
    if (menuBtn) menuBtn.addEventListener('click', () => setDrawer(true));
    if (drawerClose) drawerClose.addEventListener('click', () => setDrawer(false));
    if (drawer) drawer.addEventListener('click', (e) => { if (e.target === drawer) setDrawer(false); });
    window.addEventListener('keydown', (e) => { if (e.key === 'Escape' && state.drawerOpen) setDrawer(false); });

    document.addEventListener('click', (e) => {
      const t = e.target;
      if (!t || !t.closest) return;

      const copyBtn = t.closest('[data-copy-link]');
      if (copyBtn) { copyText(copyBtn.getAttribute('data-copy-link') || '', 'Download link copied'); return; }

      const platBtn = t.closest('[data-platform]');
      if (platBtn) {
        state.platform = platBtn.getAttribute('data-platform') || 'windows';
        document.querySelectorAll('[data-platform]').forEach((b) => {
          const active = b.getAttribute('data-platform') === state.platform;
          b.className = 'inline-flex items-center gap-2 h-10 px-4 rounded-lg text-sm font-semibold transition ' + (active ? 'bg-accent text-white' : 'text-muted hover:text-main');
        });
        renderDownloads();
        return;
      }

      const scenBtn = t.closest('[data-scenario]');
      if (scenBtn) {
        state.scenarioId = scenBtn.getAttribute('data-scenario') || 'open';
        document.querySelectorAll('[data-scenario]').forEach((b) => {
          const active = b.getAttribute('data-scenario') === state.scenarioId;
          b.className = 'inline-flex items-center justify-center h-10 px-4 rounded-xl border text-xs sm:text-sm font-semibold transition ' + (active ? 'bg-accent border-accent text-white' : 'bg-surface border-line text-muted hover:text-main hover:border-accent');
        });
        renderScenario();
        return;
      }

      const routeBtn = t.closest('[data-pick-route]');
      if (routeBtn) {
        const id = routeBtn.getAttribute('data-pick-route');
        const r = ROUTES.find((x) => x.id === id);
        if (r) showToast('Selected ' + r.name);
        return;
      }

      const regBtn = t.closest('[data-flag-region]');
      if (regBtn) {
        state.flagRegion = regBtn.getAttribute('data-flag-region') || 'All';
        document.querySelectorAll('[data-flag-region]').forEach((b) => {
          const active = b.getAttribute('data-flag-region') === state.flagRegion;
          b.className = 'inline-flex items-center justify-center h-10 px-4 rounded-xl border text-xs sm:text-sm font-semibold transition ' + (active ? 'bg-accent border-accent text-white' : 'bg-surface border-line text-muted hover:text-main hover:border-accent');
        });
        renderFlags();
        return;
      }

      const byBtn = t.closest('[data-bypass-route]');
      if (byBtn) {
        const folder = byBtn.getAttribute('data-bypass-route') || 'Auto';
        document.querySelectorAll('[data-bypass-route]').forEach((b) => {
          const active = b.getAttribute('data-bypass-route') === folder;
          b.className = 'inline-flex items-center gap-2 h-10 px-3.5 rounded-xl border text-xs sm:text-sm font-semibold transition ' + (active ? 'bg-accent border-accent text-white' : 'bg-surface border-line text-muted hover:text-main hover:border-accent');
        });
        loadBypassRoute(folder);
        return;
      }

      const faqBtn = t.closest('[data-faq]');
      if (faqBtn) {
        const idx = faqBtn.getAttribute('data-faq');
        const panel = document.querySelector('[data-faq-panel="' + idx + '"]');
        if (panel) {
          const wasOpen = panel.classList.contains('is-open');
          panel.classList.toggle('is-open', !wasOpen);
          faqBtn.setAttribute('aria-expanded', wasOpen ? 'false' : 'true');
        }
      }
    });

    const flagInput = document.getElementById('flag-search');
    if (flagInput) flagInput.addEventListener('input', (e) => { state.flagQuery = e.target.value || ''; renderFlags(); });

    const byInput = document.getElementById('bypass-input');
    if (byInput) byInput.addEventListener('input', (e) => { state.bypassQuery = e.target.value || ''; renderBypassServices(); });
  }

  function hydrateData() {
    const finish = () => {
      state.releaseLoaded = true;
      state.changelogsLoaded = true;
      syncReleaseUI();
      if (PAGE === 'changelog') renderChangelogs();
    };
    const safety = setTimeout(finish, 6000);
    fetch('/api/boot?page=' + encodeURIComponent(PAGE), { cache: 'no-store' })
      .then((r) => (r.ok ? r.json() : null))
      .then((d) => {
        clearTimeout(safety);
        if (d) {
          if (d.release) { state.release = d.release; state.releaseLoaded = true; }
          if (Array.isArray(d.notices)) { state.notices = d.notices; renderNotices(); }
          if (Array.isArray(d.changelogs)) { state.changelogs = d.changelogs; state.changelogsLoaded = true; }
        }
        if (!state.releaseLoaded) {
          return fetch('/api/release', { cache: 'no-store' })
            .then((r) => (r.ok ? r.json() : null))
            .then((rel) => { if (rel) state.release = rel; finish(); })
            .catch(finish);
        }
        finish();
      })
      .catch(() => {
        clearTimeout(safety);
        finish();
      });
  }

  mountShell();
  hydrateData();
})();


// ============================================================================
// OryvexVPN Textured Solar System Background Canvas (Zero Glow, Zero Shadow, Zero Neon)
// ============================================================================
(function initSolarSystemGalaxy() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return;
  if (document.getElementById('ox-galaxy-canvas')) return;

  const canvas = document.createElement('canvas');
  canvas.id = 'ox-galaxy-canvas';
  canvas.setAttribute('aria-hidden', 'true');
  Object.assign(canvas.style, {
    position: 'fixed',
    inset: '0',
    width: '100vw',
    height: '100vh',
    pointerEvents: 'none',
    zIndex: '0',
    display: 'block',
  });
  document.body.insertBefore(canvas, document.body.firstChild);

  const ctx = canvas.getContext('2d', { alpha: false });
  if (!ctx) return;

  const sprites = {};
  for (const n of ['earth', 'jupiter', 'saturn', 'uranus', 'neptune']) {
    const im = new Image();
    im.decoding = 'async';
    im.src = `/assets/planets/${n}.png?v=20261201v26`;
    sprites[n] = im;
  }

  const reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  let W = 0, H = 0, dpr = 1;
  let targetMx = 0, targetMy = 0, curMx = 0, curMy = 0;
  let targetScroll = 0, curScroll = 0;

  function resize() {
    dpr = Math.min(window.devicePixelRatio || 1, 2);
    W = window.innerWidth;
    H = window.innerHeight;
    canvas.width = Math.floor(W * dpr);
    canvas.height = Math.floor(H * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  }
  resize();
  window.addEventListener('resize', resize, { passive: true });
  window.addEventListener('pointermove', (e) => {
    if (e.pointerType === 'touch') return;
    targetMx = (e.clientX / Math.max(W, 1) - 0.5) * 2;
    targetMy = (e.clientY / Math.max(H, 1) - 0.5) * 2;
  }, { passive: true });

  let seed = 20261226;
  function rand() {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 4294967296;
  }

  // True 3D deep-space starfield in world coordinates (x, y, z)
  const spectral = ['#c8e0ff', '#e2eeff', '#f8fafc', '#fff4d6', '#ffd9b3'];
  const STAR_COUNT = W < 640 ? 260 : 480;
  const DEPTH = 1800;
  const stars3D = [];
  for (let i = 0; i < STAR_COUNT; i++) {
    stars3D.push({
      x: (rand() - 0.5) * 2400,
      y: (rand() - 0.5) * 1800,
      z: rand() * DEPTH,
      r: 0.45 + rand() * 1.45,
      alpha: 0.22 + rand() * 0.72,
      phase: rand() * Math.PI * 2,
      rate: 0.5 + rand() * 1.3,
      color: spectral[Math.floor(rand() * spectral.length)],
    });
  }

  // 3D orbiting planets arranged in depth along the scroll flight path
  const bodies3D = [
    { key: 'saturn',  radius: 360, angle: 0.45,  y: -140, r: 22, scaleMul: 1.85, speed: 0.16, fallback: '#d6ac6a', alpha: 0.52 },
    { key: 'jupiter', radius: 520, angle: 2.35,  y: 165,  r: 28, scaleMul: 1.0,  speed: 0.11, fallback: '#c88b5b', alpha: 0.46 },
    { key: 'earth',   radius: 290, angle: 3.90,  y: 95,   r: 15, scaleMul: 1.0,  speed: 0.24, fallback: '#3b82f6', alpha: 0.50 },
    { key: 'uranus',  radius: 640, angle: 5.15,  y: -110, r: 17, scaleMul: 1.42, speed: 0.09, fallback: '#67b7c9', alpha: 0.44 },
    { key: 'neptune', radius: 740, angle: 1.25,  y: 210,  r: 16, scaleMul: 1.0,  speed: 0.07, fallback: '#4f7cff', alpha: 0.44 },
  ];

  // 3D wireframe orbital rings in space (hairline only, zero glow)
  const ringRadii = [290, 360, 520, 640];

  function project3D(wx, wy, wz, yaw, pitch, fov) {
    // Rotate around Y (yaw)
    const cy = Math.cos(yaw), sy = Math.sin(yaw);
    const x1 = wx * cy - wz * sy;
    const z1 = wx * sy + wz * cy;
    // Rotate around X (pitch)
    const cp = Math.cos(pitch), sp = Math.sin(pitch);
    const y2 = wy * cp - z1 * sp;
    const z2 = wy * sp + z1 * cp + 860;
    if (z2 < 60) return null;
    const sc = fov / z2;
    return { sx: W * 0.5 + x1 * sc, sy: H * 0.5 + y2 * sc, sc, z: z2 };
  }

  const start = performance.now();
  function frame(now) {
    if (document.documentElement.getAttribute('data-theme') === 'light') {
      canvas.style.display = 'none';
      if (!reduceMotion) requestAnimationFrame(frame);
      return;
    }
    canvas.style.display = 'block';
    if (document.hidden) {
      if (!reduceMotion) requestAnimationFrame(frame);
      return;
    }

    const docH = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
    targetScroll = Math.max(0, Math.min(1, (window.scrollY || 0) / docH));
    curScroll += (targetScroll - curScroll) * (reduceMotion ? 1 : 0.08);
    curMx += (targetMx - curMx) * 0.06;
    curMy += (targetMy - curMy) * 0.06;

    const t = reduceMotion ? 0 : (now - start) * 0.00025;
    const fov = Math.max(520, Math.min(980, Math.min(W, H) * 0.92));
    const camYaw = curMx * 0.14 + curScroll * 0.85;
    const camPitch = 0.22 + curMy * 0.09 + curScroll * 0.26;
    const zTravel = curScroll * 920;

    // 1. Deep obsidian space backdrop (#04060A -> #06080C -> #080E1A)
    const sky = ctx.createLinearGradient(0, 0, 0, H);
    sky.addColorStop(0, '#04060a');
    sky.addColorStop(0.55, '#06080c');
    sky.addColorStop(1, '#080e1a');
    ctx.fillStyle = sky;
    ctx.fillRect(0, 0, W, H);

    // 2. True 3D perspective starfield flying smoothly past camera as user scrolls
    for (let i = 0; i < stars3D.length; i++) {
      const s = stars3D[i];
      let sz = (s.z - zTravel) % DEPTH;
      if (sz < 0) sz += DEPTH;
      const zWorld = sz - DEPTH * 0.5;
      const p = project3D(s.x, s.y, zWorld, camYaw * 0.35, camPitch * 0.35, fov);
      if (!p || p.sx < -20 || p.sx > W + 20 || p.sy < -20 || p.sy > H + 20) continue;
      const rad = Math.max(0.35, Math.min(2.4, s.r * p.sc * 1.15));
      const twinkle = 0.72 + 0.28 * Math.sin(t * 9 * s.rate + s.phase);
      const depthFade = Math.max(0.08, Math.min(1, 1.35 - p.z / (DEPTH * 1.05)));
      ctx.globalAlpha = s.alpha * twinkle * depthFade;
      ctx.fillStyle = s.color;
      ctx.beginPath();
      ctx.arc(p.sx, p.sy, rad, 0, Math.PI * 2);
      ctx.fill();
    }

    // 3. Crisp 3D hairline orbital rings (zero glow/shadow)
    ctx.strokeStyle = 'rgba(255, 255, 255, 0.045)';
    ctx.lineWidth = 1;
    const segs = 72;
    for (const rr of ringRadii) {
      ctx.beginPath();
      let started = false;
      for (let i = 0; i <= segs; i++) {
        const a = (i / segs) * Math.PI * 2;
        const p = project3D(Math.cos(a) * rr, 0, Math.sin(a) * rr, camYaw, camPitch, fov);
        if (!p) { started = false; continue; }
        if (!started) { ctx.moveTo(p.sx, p.sy); started = true; }
        else ctx.lineTo(p.sx, p.sy);
      }
      ctx.stroke();
    }

    // 4. Depth-sorted 3D NASA-textured planets orbiting in 3D space
    const drawList = [];
    for (const b of bodies3D) {
      const a = b.angle + t * b.speed;
      const wx = Math.cos(a) * b.radius;
      const wz = Math.sin(a) * b.radius;
      const p = project3D(wx, b.y, wz, camYaw, camPitch, fov);
      if (p) drawList.push({ b, p });
    }
    drawList.sort((a, b) => b.p.z - a.p.z);

    for (const { b, p } of drawList) {
      const drawR = Math.max(5, b.r * p.sc * b.scaleMul);
      const im = sprites[b.key];
      ctx.save();
      ctx.globalAlpha = b.alpha * Math.max(0.35, Math.min(1, 1.15 - p.z / 2100));
      if (im && im.complete && im.naturalWidth > 0) {
        ctx.drawImage(im, p.sx - drawR, p.sy - drawR, drawR * 2, drawR * 2);
      } else {
        ctx.fillStyle = b.fallback;
        ctx.beginPath();
        ctx.arc(p.sx, p.sy, drawR * 0.7, 0, Math.PI * 2);
        ctx.fill();
      }
      ctx.restore();
    }
    ctx.globalAlpha = 1;

    if (!reduceMotion) requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
})();


// ============================================================================
// OryvexVPN v26 Butter-Smooth Inertial Scroll + Continuous 3D Depth Choreography
// (Zero shadows, zero glows, zero neon — 60fps GPU-accelerated, touch-safe)
// ============================================================================
(function initModern3DScroll() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return;

  const reduceMotion = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  const isTouchDevice =
    (window.matchMedia && window.matchMedia('(pointer: coarse)').matches) ||
    ('ontouchstart' in window && navigator.maxTouchPoints > 0);

  // 1. Crisp 2px top scroll progress bar
  let bar = document.getElementById('ox-scroll-progress');
  if (!bar) {
    bar = document.createElement('div');
    bar.id = 'ox-scroll-progress';
    bar.setAttribute('aria-hidden', 'true');
    document.body.appendChild(bar);
  }
  const updateBar = () => {
    const h = document.documentElement.scrollHeight - window.innerHeight;
    const pct = h > 0 ? Math.max(0, Math.min(1, window.scrollY / h)) : 0;
    bar.style.transform = `scaleX(${pct.toFixed(4)})`;
  };

  // 2. Desktop Butter-Smooth Inertial Wheel Scroller (native touch scroll untouched on mobile)
  if (!reduceMotion && !isTouchDevice) {
    let targetY = window.scrollY || 0;
    let currentY = targetY;
    let rafId = null;

    function canInnerScroll(el, deltaY) {
      let node = el;
      while (node && node !== document.body && node !== document.documentElement) {
        const st = window.getComputedStyle(node);
        const oy = st.overflowY;
        if ((oy === 'auto' || oy === 'scroll') && node.scrollHeight > node.clientHeight + 2) {
          if ((deltaY > 0 && node.scrollTop + node.clientHeight < node.scrollHeight - 1) ||
              (deltaY < 0 && node.scrollTop > 1)) {
            return true;
          }
        }
        node = node.parentElement;
      }
      return false;
    }

    function stepScroll() {
      const maxY = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
      targetY = Math.max(0, Math.min(maxY, targetY));
      const diff = targetY - currentY;
      if (Math.abs(diff) < 0.45) {
        currentY = targetY;
        window.scrollTo(0, currentY);
        rafId = null;
        return;
      }
      currentY += diff * 0.12;
      window.scrollTo(0, currentY);
      rafId = requestAnimationFrame(stepScroll);
    }

    window.addEventListener('wheel', (e) => {
      if (e.ctrlKey || e.metaKey || e.defaultPrevented) return;
      if (Math.abs(e.deltaX) > Math.abs(e.deltaY)) return;
      if (canInnerScroll(e.target, e.deltaY)) return;
      e.preventDefault();
      if (!rafId) {
        currentY = window.scrollY || 0;
        targetY = currentY;
      }
      const mult = e.deltaMode === 1 ? 36 : (e.deltaMode === 2 ? window.innerHeight * 0.85 : 1);
      const maxY = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
      targetY = Math.max(0, Math.min(maxY, targetY + e.deltaY * mult));
      if (!rafId) rafId = requestAnimationFrame(stepScroll);
    }, { passive: false });

    // Sync targetY if user drags scrollbar, uses keyboard, or clicks anchor links
    window.addEventListener('scroll', () => {
      updateBar();
      if (!rafId) {
        currentY = window.scrollY || 0;
        targetY = currentY;
      }
    }, { passive: true });
    window.addEventListener('keydown', () => {
      if (rafId) { cancelAnimationFrame(rafId); rafId = null; }
      currentY = window.scrollY || 0;
      targetY = currentY;
    }, { passive: true });
  } else {
    window.addEventListener('scroll', updateBar, { passive: true });
  }
  window.addEventListener('resize', updateBar, { passive: true });
  updateBar();

  // 3. Continuous 3D Perspective Section Choreography + Interactive 3D Card Tilt
  let tracked = [];
  function collectTargets() {
    const els = document.querySelectorAll(
      'section:not(.ox-hero-v24), .ox-reveal-3d, .ox-swiss-card, .ox-proto-spec-row, .ox-faq-list, .ox-table-wrap, .ox-cta-v21, .ox-bento-card'
    );
    tracked = Array.from(els);
    if (reduceMotion) {
      tracked.forEach((el) => {
        el.classList.add('is-in-view');
        el.style.transform = '';
        el.style.opacity = '1';
      });
      return;
    }
    tracked.forEach((el) => {
      el.classList.add('ox-3d-scroll-item', 'is-in-view');
    });

    // Subtle interactive 3D tilt on desktop hover (zero shadow, zero glow)
    if (!isTouchDevice) {
      const cards = document.querySelectorAll('.ox-swiss-card, .ox-proto-spec-row, .ox-tele-cell-v21, .ox-bento-card');
      cards.forEach((card) => {
        if (card.dataset.oxTiltWired) return;
        card.dataset.oxTiltWired = '1';
        card.addEventListener('pointermove', (e) => {
          const r = card.getBoundingClientRect();
          if (r.width < 10 || r.height < 10) return;
          const nx = (e.clientX - r.left) / r.width - 0.5;
          const ny = (e.clientY - r.top) / r.height - 0.5;
          card.style.setProperty('--ox-tilt-rx', `${(-ny * 4.2).toFixed(2)}deg`);
          card.style.setProperty('--ox-tilt-ry', `${(nx * 4.2).toFixed(2)}deg`);
          card.classList.add('ox-tilting');
        }, { passive: true });
        card.addEventListener('pointerleave', () => {
          card.style.setProperty('--ox-tilt-rx', '0deg');
          card.style.setProperty('--ox-tilt-ry', '0deg');
          card.classList.remove('ox-tilting');
        }, { passive: true });
      });
    }
  }

  function update3DDepth() {
    if (reduceMotion) return;
    const vh = window.innerHeight || 800;
    for (let i = 0; i < tracked.length; i++) {
      const el = tracked[i];
      if (el.classList.contains('ox-tilting')) continue;
      const rect = el.getBoundingClientRect();
      // Compute normalized entry progress: 0 = just below viewport, 1 = inside reading zone
      if (rect.top >= vh + 80) {
        el.style.opacity = '0.01';
        el.style.transform = 'perspective(1200px) translate3d(0, 28px, -24px) rotateX(4.5deg) scale(0.985)';
      } else if (rect.top > vh * 0.72) {
        const u = Math.max(0, Math.min(1, (vh + 60 - rect.top) / (vh * 0.28 + 60)));
        const ease = 1 - Math.pow(1 - u, 3);
        const ty = (1 - ease) * 28;
        const tz = (1 - ease) * -24;
        const rx = (1 - ease) * 4.5;
        const sc = 0.985 + ease * 0.015;
        el.style.opacity = (0.05 + ease * 0.95).toFixed(3);
        el.style.transform = `perspective(1200px) translate3d(0, ${ty.toFixed(1)}px, ${tz.toFixed(1)}px) rotateX(${rx.toFixed(2)}deg) scale(${sc.toFixed(4)})`;
      } else {
        el.style.opacity = '1';
        el.style.transform = 'perspective(1200px) translate3d(0, 0, 0) rotateX(0deg) scale(1)';
      }
    }
  }

  let depthTicking = false;
  function scheduleDepth() {
    if (depthTicking || reduceMotion) return;
    depthTicking = true;
    requestAnimationFrame(() => {
      depthTicking = false;
      update3DDepth();
    });
  }

  window.addEventListener('scroll', scheduleDepth, { passive: true });
  window.addEventListener('resize', scheduleDepth, { passive: true });

  function boot() {
    collectTargets();
    update3DDepth();
    updateBar();
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', () => setTimeout(boot, 50));
  } else {
    setTimeout(boot, 50);
  }
  const mo = new MutationObserver(() => { collectTargets(); scheduleDepth(); });
  const rootEl = document.getElementById('root');
  if (rootEl) mo.observe(rootEl, { childList: true, subtree: false });
})();
