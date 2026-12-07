(() => {
  'use strict';

  const BOOT_CACHE_KEY = 'ox_boot_v2';
  const BOOT_TTL_MS = 5 * 60 * 1000;
  const EXITS_CACHE_KEY = 'ox_exits_v2';

  const PROTOCOLS = [
    { id: 'auto', name: 'Auto', icon: 'auto.svg', speed: 95, stealth: 90, hop: 'Adaptive', desc: 'Automatically races WireGuard, MASQUE, MASQUE², and Gool to lock onto the fastest reachable route.' },
    { id: 'wg', name: 'WireGuard', icon: 'wg.svg', speed: 98, stealth: 65, hop: 'Single-hop UDP', desc: 'Ultra-low latency modern kernel/userspace cryptography with endpoint scanning and Noise jitter.' },
    { id: 'masque', name: 'MASQUE', icon: 'masque.svg', speed: 90, stealth: 88, hop: 'HTTP/3 QUIC', desc: 'RFC 9298 CONNECT-UDP tunneling disguised inside standard HTTP/3 or HTTP/2 TLS traffic.' },
    { id: 'mim', name: 'MASQUE²', icon: 'mim.svg', speed: 82, stealth: 94, hop: 'Double-hop H3', desc: 'Nested MASQUE-in-MASQUE tunnel for networks with aggressive edge throttling or deep inspection.' },
    { id: 'gool', name: 'Gool', icon: 'gool.svg', speed: 86, stealth: 92, hop: 'Dual-edge', desc: 'Chained dual-edge Cloudflare warp carrier engineered to survive ISP edge blackholing.' },
    { id: 'bypass', name: 'DPI Bypass v2', icon: 'bypass.svg', speed: 100, stealth: 85, hop: 'Zero-hop local', desc: 'Local C11 engine with per-network strategy cache, Auto-TTL decoys, RFC 7685 TLS padding, and Multi-DoH race.' },
    { id: 'fox', name: 'Fox', icon: 'fox.svg', speed: 88, stealth: 86, hop: 'Relay + WG', desc: 'Firefox Account VPN bridge with optional personal Cloudflare Worker relay for control-plane resilience.' },
    { id: 'towix', name: 'Towix Core', icon: 'towix.svg', speed: 74, stealth: 98, hop: 'Strict City Onion', desc: 'Obfuscated multi-hop routing with verified strict country & city exit enforcement and warm bridge cache.' },
    { id: 'xray', name: 'Xray', icon: 'xray.svg', speed: 91, stealth: 96, hop: 'VLESS / Reality', desc: 'Custom VLESS, VMess, Trojan, and Reality URI importer with TLS ClientHello fragmentation.' },
  ];

  const BYPASS_ROUTES = ['Auto', 'WireGuard', 'MASQUE', 'MASQUE2', 'Gool', 'Bypass', 'Fox', 'Towix', 'Xray'];

  let bootData = null;
  let exitsData = null;
  let bypassRouteCache = {};
  let activeProtoId = 'bypass';
  let activeBypassRoute = 'Auto';

  const $ = (sel, root = document) => root.querySelector(sel);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  function toast(msg) {
    const stack = $('#ox-toast-stack');
    if (!stack) return;
    const el = document.createElement('div');
    el.className = 'toast';
    el.textContent = msg;
    stack.appendChild(el);
    setTimeout(() => el.remove(), 3200);
  }

  function openDialog(title, html) {
    const d = $('#ox-dialog');
    if (!d) return;
    $('#ox-dialog-title').textContent = title;
    $('#ox-dialog-body').innerHTML = html;
    if (typeof d.showModal === 'function') d.showModal();
  }

  function detectOS() {
    const ua = navigator.userAgent || '';
    if (/android/i.test(ua)) return 'android';
    if (/windows/i.test(ua)) return 'windows';
    if (/linux/i.test(ua)) return 'linux';
    return 'windows';
  }

  function formatBytes(n) {
    if (!n || n <= 0) return '—';
    const units = ['B', 'KB', 'MB', 'GB'];
    let i = 0;
    let v = Number(n);
    while (v >= 1024 && i < units.length - 1) { v /= 1024; i++; }
    return `${v.toFixed(i >= 2 ? 1 : 0)} ${units[i]}`;
  }

  function pickPrimaryAsset(release) {
    const assets = (release && Array.isArray(release.assets)) ? release.assets : [];
    const os = detectOS();
    if (os === 'android') {
      return assets.find((a) => /universal.*\.apk$/i.test(a.name)) || assets.find((a) => /\.apk$/i.test(a.name)) || assets[0];
    }
    if (os === 'linux') {
      return assets.find((a) => /linux|appimage|deb|tar\.gz/i.test(a.name)) || assets[0];
    }
    return assets.find((a) => /setup.*\.exe$/i.test(a.name)) || assets.find((a) => /\.exe$/i.test(a.name)) || assets[0];
  }

  async function loadBoot(force = false) {
    if (!force && bootData) return bootData;
    if (!force) {
      try {
        const raw = sessionStorage.getItem(BOOT_CACHE_KEY);
        if (raw) {
          const parsed = JSON.parse(raw);
          if (parsed && parsed.ts && (Date.now() - parsed.ts) < BOOT_TTL_MS && parsed.data) {
            bootData = parsed.data;
            hydrateChrome(bootData);
            return bootData;
          }
        }
      } catch {}
    }
    try {
      const res = await fetch('/api/boot');
      if (!res.ok) throw new Error('boot failed');
      const data = await res.json();
      bootData = data;
      try {
        sessionStorage.setItem(BOOT_CACHE_KEY, JSON.stringify({ ts: Date.now(), data }));
      } catch {}
      hydrateChrome(data);
      return data;
    } catch {
      return bootData || { ok: false, settings: {}, faqs: [], notices: [], release: { tag: '', assets: [] }, changelogs: [], bypassServices: [] };
    }
  }

  function hydrateChrome(data) {
    const tag = data?.release?.tag || data?.release?.tag_name || '';
    const verPill = $('#ox-ver-pill');
    if (verPill && tag) verPill.textContent = tag.startsWith('v') ? tag : `v${tag}`;

    const maint = data?.maintenance;
    const maintBar = $('#ox-maint-bar');
    if (maintBar) {
      if (maint && maint.active) {
        maintBar.hidden = false;
        maintBar.innerHTML = `<strong>${esc(maint.title || 'Maintenance')}:</strong> ${esc(maint.message || '')}`;
      } else {
        maintBar.hidden = true;
      }
    }

    const notices = Array.isArray(data?.notices) ? data.notices : [];
    const noticeBar = $('#ox-notice-bar');
    if (noticeBar) {
      if (notices.length > 0) {
        const n = notices[0];
        noticeBar.hidden = false;
        noticeBar.innerHTML = `<strong>${esc(n.title)}</strong> — ${esc(n.body)}`;
      } else {
        noticeBar.hidden = true;
      }
    }
  }

  function renderHome(data) {
    const rel = data.release || {};
    const primary = pickPrimaryAsset(rel);
    const os = detectOS();
    const osLabel = os === 'android' ? 'Android' : (os === 'linux' ? 'Linux' : 'Windows');
    const dlHref = primary?.download_url || primary?.url || '/downloads';
    const tag = rel.tag || rel.tag_name || 'Latest';
    const faqs = Array.isArray(data.faqs) ? data.faqs : [];
    const activeProto = PROTOCOLS.find((p) => p.id === activeProtoId) || PROTOCOLS[0];

    return `
      <section class="container">
        <div class="hero-grid">
          <div class="hero-copy">
            <div>
              <div class="eyebrow">Architectural Privacy Engine · ${esc(tag)}</div>
              <h1>Nine protocols.<br/>Zero-hop speed.<br/>Built for strict networks.</h1>
              <p class="hero-lead">OryvexVPN unifies WireGuard, HTTP/3 MASQUE, MASQUE², Gool, Fox, Towix Core, Xray, and our C11 DPI Bypass v2 engine in one lightweight client—with zero accounts and zero telemetry.</p>
              <div class="hero-cta">
                <a class="btn btn-primary" href="${esc(dlHref)}" ${primary ? '' : 'data-nav="/downloads"'}>
                  Download for ${esc(osLabel)}
                </a>
                <a class="btn btn-outline" href="/downloads" data-nav="/downloads">All platforms</a>
                <a class="btn btn-outline" href="/protocols" data-nav="/protocols">Explore 9 engines</a>
              </div>
            </div>
            <div class="hero-meta">
              <span>NO ACCOUNTS</span>
              <span>ZERO LOGS</span>
              <span>WINDOWS + ANDROID</span>
              <span>RFC 7685 TLS PAD</span>
            </div>
          </div>

          <div class="engine-card">
            <div class="engine-top">
              <span class="pill pill-ok"><span class="status-dot"></span> Engine Preview</span>
              <span class="mono tiny muted">SELECT ROUTE</span>
            </div>
            <div class="proto-mini-grid" id="ox-hero-protos">
              ${PROTOCOLS.map((p) => `
                <button type="button" class="proto-chip ${p.id === activeProto.id ? 'active' : ''}" data-proto="${esc(p.id)}">
                  <img src="/assets/protocols/${esc(p.icon)}" alt="" />
                  <span>${esc(p.name)}</span>
                </button>
              `).join('')}
            </div>
            <div class="engine-readout" id="ox-proto-readout">
              <div class="kv"><span class="muted">ENGINE</span><strong>${esc(activeProto.name)}</strong></div>
              <div class="kv"><span class="muted">TOPOLOGY</span><span class="pill-blue" style="padding:1px 7px;border-radius:5px">${esc(activeProto.hop)}</span></div>
              <div class="kv"><span class="muted">SPEED / STEALTH</span><span>${activeProto.speed}% / ${activeProto.stealth}%</span></div>
              <p class="muted small" style="margin:6px 0 0;font-family:var(--font-sans)">${esc(activeProto.desc)}</p>
            </div>
          </div>
        </div>

        <div class="section">
          <div class="spec-strip">
            <div class="spec-cell"><div class="spec-val">9 Engines</div><div class="muted small">Auto, WG, MASQUE, Bypass, Towix, Xray &amp; more</div></div>
            <div class="spec-cell"><div class="spec-val">0 ms Hop</div><div class="muted small">Local C11 DPI Bypass v2 with per-network cache</div></div>
            <div class="spec-cell"><div class="spec-val">3× DoH Race</div><div class="muted small">Encrypted RFC 8484 DNS with anti-poisoning</div></div>
            <div class="spec-cell"><div class="spec-val">Zero Logs</div><div class="muted small">No signup, no analytics, no IP retention</div></div>
          </div>
        </div>

        <div class="section">
          <div class="section-head">
            <div>
              <div class="eyebrow">Core Architecture</div>
              <h2>Engineered for reliability under censorship</h2>
            </div>
          </div>
          <div class="bento">
            <div class="card bento-span-2">
              <div class="eyebrow">DPI Bypass v2 (C11)</div>
              <h3>Per-network learned strategy cache + RFC 7685 TLS Padding</h3>
              <p class="muted small">Remembers winning per-domain strategies per ISP fingerprint, adapts decoy packets with dynamic Auto-TTL, pads ClientHello past stateless DPI windows, and protects voice/gaming UDP flows with selectable QUIC Desync.</p>
            </div>
            <div class="card">
              <div class="eyebrow">Towix Core</div>
              <h3>Strict City Exit Routing</h3>
              <p class="muted small">Choose exact countries and cities backed by verified exit descriptors—never silently falling back to an unrelated city.</p>
            </div>
            <div class="card">
              <div class="eyebrow">HTTP/3 MASQUE &amp; MASQUE²</div>
              <h3>Standard TLS Footprint</h3>
              <p class="muted small">Carries UDP/TCP flows inside RFC 9298 HTTP/3 or HTTP/2 streams indistinguishable from regular encrypted web traffic.</p>
            </div>
            <div class="card bento-span-2">
              <div class="eyebrow">Anti-Poisoning Multi-DoH</div>
              <h3>Fastest-race encrypted DNS resolver</h3>
              <p class="muted small">Concurrently races multiple encrypted DoH upstreams, strips bogon and ISP sinkhole block-page IPs automatically, and caches verified answers in memory.</p>
            </div>
          </div>
        </div>

        ${faqs.length ? `
          <div class="section">
            <div class="section-head">
              <div>
                <div class="eyebrow">Questions</div>
                <h2>Frequently Asked</h2>
              </div>
            </div>
            <div class="faq-list">
              ${faqs.map((f) => `
                <details class="faq-item">
                  <summary><span>${esc(f.question)}</span><span class="mono muted">+</span></summary>
                  <div class="muted small">${esc(f.answer)}</div>
                </details>
              `).join('')}
            </div>
          </div>
        ` : ''}
      </section>
    `;
  }

  function renderDownloads(data) {
    const rel = data.release || {};
    const assets = Array.isArray(rel.assets) ? rel.assets : [];
    const older = Array.isArray(data.olderReleases) ? data.olderReleases : [];
    const tag = rel.tag || rel.tag_name || 'Latest';
    const pubDate = rel.published_at ? new Date(rel.published_at).toLocaleDateString() : '';

    const groups = [
      { title: 'Windows', items: assets.filter((a) => /\.exe$|\.msi$|windows|win/i.test(a.name)) },
      { title: 'Android', items: assets.filter((a) => /\.apk$|android/i.test(a.name)) },
      { title: 'Linux & Other', items: assets.filter((a) => !/\.exe$|\.msi$|windows|win|\.apk$|android/i.test(a.name)) },
    ].filter((g) => g.items.length > 0);

    return `
      <section class="container">
        <div class="eyebrow">Official Releases</div>
        <h1>Download OryvexVPN <span class="mono-pill" style="vertical-align:middle">${esc(tag)}</span></h1>
        <p class="hero-lead">Verified installers signed and streamed directly from our release pipeline${pubDate ? ` · Published ${esc(pubDate)}` : ''}.</p>

        ${groups.length ? groups.map((g) => `
          <div class="section" style="margin-top:32px">
            <h2>${esc(g.title)}</h2>
            <div class="bento bento-2" style="margin-top:14px">
              ${g.items.map((a) => `
                <div class="card" style="display:flex;flex-direction:column;justify-content:space-between;gap:14px">
                  <div>
                    <div style="display:flex;justify-content:space-between;gap:8px;align-items:center">
                      <strong class="mono small" style="word-break:break-all">${esc(a.name)}</strong>
                      <span class="mono-pill">${esc(formatBytes(a.size))}</span>
                    </div>
                    ${a.sha256 ? `<div class="muted mono tiny" style="margin-top:8px;word-break:break-all">SHA256: ${esc(a.sha256.slice(0, 24))}…</div>` : ''}
                  </div>
                  <div style="display:flex;gap:8px;flex-wrap:wrap">
                    <a class="btn btn-primary btn-sm" href="${esc(a.download_url || a.url || '#')}">Download</a>
                    ${a.sha256 ? `<button type="button" class="btn btn-outline btn-sm" data-copy="${esc(a.sha256)}">Copy SHA-256</button>` : ''}
                  </div>
                </div>
              `).join('')}
            </div>
          </div>
        `).join('') : `<div class="card"><p class="muted">Release assets are syncing. Please check back shortly.</p></div>`}

        ${older.length ? `
          <div class="section">
            <details class="faq-item">
              <summary><span>Previous Releases Archive (${older.length})</span><span class="mono muted">Expand</span></summary>
              <div class="timeline" style="margin-top:14px">
                ${older.map((r) => `
                  <div class="kv" style="padding:8px 0;border-bottom:1px solid var(--border)">
                    <strong class="mono">${esc(r.tag || r.tag_name)}</strong>
                    <span class="muted tiny">${r.published_at ? esc(new Date(r.published_at).toLocaleDateString()) : ''}</span>
                  </div>
                `).join('')}
              </div>
            </details>
          </div>
        ` : ''}
      </section>
    `;
  }

  function renderProtocols() {
    return `
      <section class="container">
        <div class="eyebrow">Connection Engines</div>
        <h1>9 Built-in Protocols</h1>
        <p class="hero-lead">Switch routes instantaneously without external plugins. Every engine runs locally inside OryvexCore.</p>
        <div class="bento">
          ${PROTOCOLS.map((p) => `
            <div class="card" style="display:flex;flex-direction:column;gap:12px">
              <div style="display:flex;align-items:center;justify-content:space-between;gap:10px">
                <div style="display:flex;align-items:center;gap:10px">
                  <img src="/assets/protocols/${esc(p.icon)}" alt="" width="24" height="24" />
                  <h3 style="margin:0">${esc(p.name)}</h3>
                </div>
                <span class="mono-pill">${esc(p.hop)}</span>
              </div>
              <p class="muted small" style="margin:0">${esc(p.desc)}</p>
              <div style="display:grid;gap:8px;margin-top:auto;padding-top:8px">
                <div>
                  <div class="kv tiny muted"><span>Speed</span><span class="mono">${p.speed}%</span></div>
                  <div class="bar-track"><div class="bar-fill" style="width:${p.speed}%"></div></div>
                </div>
                <div>
                  <div class="kv tiny muted"><span>DPI Stealth</span><span class="mono">${p.stealth}%</span></div>
                  <div class="bar-track"><div class="bar-fill" style="width:${p.stealth}%;background:var(--emerald)"></div></div>
                </div>
              </div>
            </div>
          `).join('')}
        </div>
      </section>
    `;
  }

  async function renderLocations() {
    if (!exitsData) {
      try {
        const cached = sessionStorage.getItem(EXITS_CACHE_KEY);
        if (cached) {
          const p = JSON.parse(cached);
          if (p && (Date.now() - p.ts) < BOOT_TTL_MS) exitsData = p.data;
        }
      } catch {}
    }
    if (!exitsData) {
      try {
        const res = await fetch('/api/towix/exits');
        if (res.ok) {
          exitsData = await res.json();
          try { sessionStorage.setItem(EXITS_CACHE_KEY, JSON.stringify({ ts: Date.now(), data: exitsData })); } catch {}
        }
      } catch {}
    }
    const countries = Array.isArray(exitsData?.countries) ? exitsData.countries : [];
    return `
      <section class="container">
        <div class="eyebrow">Towix Core Directory</div>
        <h1>Verified Exit Locations</h1>
        <p class="hero-lead">Strict city-level routing powered by verified exit node descriptors (${countries.length} countries indexed).</p>
        <div class="filter-bar">
          <input id="ox-loc-search" class="input" style="max-width:340px" type="search" placeholder="Search country or city (e.g. New York, Frankfurt)…" />
        </div>
        <div id="ox-loc-grid" class="loc-grid">
          ${countries.length ? countries.map((c) => {
            const cities = Array.isArray(c.cities) ? c.cities : [];
            const name = c.name || c.country || c.cc || 'Unknown';
            const cc = (c.cc || c.code || '').toUpperCase();
            return `
              <div class="card loc-card" data-search="${esc((name + ' ' + cc + ' ' + cities.map((x) => x.name || x.city || '').join(' ')).toLowerCase())}">
                <div style="display:flex;justify-content:space-between;align-items:center;gap:8px">
                  <strong>${esc(name)}</strong>
                  <span class="mono-pill">${esc(cc)} · ${c.nodes || cities.length}</span>
                </div>
                <div class="city-tags">
                  ${cities.slice(0, 8).map((ct) => `<span class="city-tag">${esc(ct.name || ct.city || ct)}</span>`).join('')}
                  ${cities.length > 8 ? `<span class="city-tag">+${cities.length - 8} more</span>` : ''}
                </div>
              </div>
            `;
          }).join('') : `<div class="card"><p class="muted">Exit directory is currently refreshing.</p></div>`}
        </div>
      </section>
    `;
  }

  async function renderBypass(data) {
    let services = bypassRouteCache[activeBypassRoute];
    if (!services && activeBypassRoute === 'Auto' && Array.isArray(data.bypassServices)) {
      services = data.bypassServices;
      bypassRouteCache['Auto'] = services;
    }
    if (!services) {
      try {
        const res = await fetch('/api/bypasslist?route=' + encodeURIComponent(activeBypassRoute));
        if (res.ok) {
          const j = await res.json();
          services = Array.isArray(j.services) ? j.services : [];
          bypassRouteCache[activeBypassRoute] = services;
        }
      } catch {}
    }
    services = services || [];
    return `
      <section class="container">
        <div class="eyebrow">Supported Services</div>
        <h1>Bypass Compatibility Matrix</h1>
        <p class="hero-lead">Inspect verified apps and platforms supported across each OryvexVPN connection engine.</p>
        <div class="filter-bar">
          ${BYPASS_ROUTES.map((r) => `
            <button type="button" class="tab-btn ${r === activeBypassRoute ? 'active' : ''}" data-broute="${esc(r)}">${esc(r)}</button>
          `).join('')}
        </div>
        <div class="filter-bar">
          <input id="ox-bypass-search" class="input" style="max-width:340px" type="search" placeholder="Filter services (e.g. YouTube, Discord, GitHub)…" />
        </div>
        <div id="ox-bypass-grid" class="service-grid">
          ${services.map((s) => {
            const iconFile = encodeURIComponent((s.name || '').replace(/\s+/g, '') + '.svg');
            return `
              <div class="service-card" data-search="${esc((s.name + ' ' + s.description).toLowerCase())}">
                <img src="/assets/services/${iconFile}" alt="" onerror="this.style.visibility='hidden'" />
                <div>
                  <strong style="font-size:14px">${esc(s.name)}</strong>
                  <div class="muted tiny" style="margin-top:2px">${esc(s.description)}</div>
                </div>
              </div>
            `;
          }).join('')}
        </div>
      </section>
    `;
  }

  function renderChangelog(data) {
    const entries = Array.isArray(data.changelogs) ? data.changelogs : [];
    return `
      <section class="container">
        <div class="eyebrow">Release History</div>
        <h1>Changelog</h1>
        <p class="hero-lead">Every engine upgrade, security hardening pass, and UI refinement shipped across OryvexVPN.</p>
        <div class="timeline">
          ${entries.length ? entries.map((e) => `
            <article class="card">
              <div style="display:flex;justify-content:space-between;align-items:center;gap:12px;flex-wrap:wrap">
                <h3 style="margin:0" class="mono">v${esc(e.version)}</h3>
                <span class="muted mono tiny">${esc(e.date || '')}</span>
              </div>
              <ul class="chg-list">
                ${(e.items || []).map((it) => {
                  const cls = it.prefix === '+' ? 'chg-add' : (it.prefix === '!' ? 'chg-fix' : 'chg-imp');
                  const lbl = it.prefix === '+' ? 'ADD' : (it.prefix === '!' ? 'FIX' : 'IMP');
                  return `<li><span class="chg-badge ${cls}">${lbl}</span><span>${esc(it.text)}</span></li>`;
                }).join('')}
              </ul>
            </article>
          `).join('') : `<div class="card"><p class="muted">No changelog entries published yet.</p></div>`}
        </div>
      </section>
    `;
  }

  async function renderStatus(force = false) {
    let health = null;
    try {
      const res = await fetch('/api/health', force ? { cache: 'reload' } : undefined);
      if (res.ok) health = await res.json();
    } catch {}
    const ok = Boolean(health && (health.ok || health.status === 'ok'));
    return `
      <section class="container">
        <div class="section-head">
          <div>
            <div class="eyebrow">Infrastructure Telemetry</div>
            <h1>Edge &amp; Mirror Status</h1>
          </div>
          <button type="button" id="ox-recheck-status" class="btn btn-outline btn-sm">Recheck</button>
        </div>
        <div class="bento bento-2">
          <div class="card">
            <div class="kv"><strong>Cloudflare Edge Worker</strong><span class="pill ${ok ? 'pill-ok' : 'pill-warn'}">${ok ? 'Operational' : 'Degraded'}</span></div>
            <p class="muted small" style="margin:10px 0 0">Edge-cached SPA &amp; unified /api/app-sync serving static assets with 0 Worker hits.</p>
          </div>
          <div class="card">
            <div class="kv"><strong>Release &amp; Mirror Pipeline</strong><span class="pill pill-ok">Operational</span></div>
            <p class="muted small" style="margin:10px 0 0">Signed downloads and public mirror fallback for Windows and Android builds.</p>
          </div>
          <div class="card">
            <div class="kv"><strong>Towix Exit Directory</strong><span class="pill pill-ok">Operational</span></div>
            <p class="muted small" style="margin:10px 0 0">Verified city-level exit descriptors refreshed automatically with Edge caching.</p>
          </div>
          <div class="card">
            <div class="kv"><strong>MyIP Diagnostic Endpoint</strong><span class="pill pill-ok">Operational</span></div>
            <p class="muted small" style="margin:10px 0 0"><a href="https://myip.oryvex.top" target="_blank" rel="noopener" style="color:var(--cobalt-hi)">myip.oryvex.top</a> — instant IP, ASN, and Geo lookup.</p>
          </div>
        </div>
      </section>
    `;
  }

  function renderPrivacy() {
    return `
      <section class="container">
        <div class="eyebrow">Security Architecture</div>
        <h1>Zero-Log Privacy Policy</h1>
        <p class="hero-lead">OryvexVPN is built so we never hold user accounts, browsing history, DNS queries, or session logs.</p>
        <div class="prose-layout">
          <aside class="toc">
            <strong class="mono tiny muted">SECTIONS</strong>
            <a href="#no-accounts">1. No Accounts</a>
            <a href="#no-logs">2. Zero Activity Logs</a>
            <a href="#local-bypass">3. Local-Only Bypass</a>
            <a href="#edge-cache">4. Edge Infrastructure</a>
          </aside>
          <div style="display:grid;gap:16px">
            <div class="card" id="no-accounts">
              <h3>1. No Accounts or Identifiers</h3>
              <p class="muted small">OryvexVPN does not ask for an email address, phone number, payment card, or device fingerprint. Every client starts anonymously.</p>
            </div>
            <div class="card" id="no-logs">
              <h3>2. Zero Browsing or DNS Logs</h3>
              <p class="muted small">Tunnel and bypass connections are processed locally on your device. DNS queries go over encrypted RFC 8484 DoH directly to your chosen resolvers.</p>
            </div>
            <div class="card" id="local-bypass">
              <h3>3. Local-Only DPI Bypass Cache</h3>
              <p class="muted small">Learned per-network bypass strategies are stored strictly on your own device and can be cleared in one click inside Settings.</p>
            </div>
            <div class="card" id="edge-cache">
              <h3>4. Minimal Edge Infrastructure</h3>
              <p class="muted small">Public website pages and update manifests are served from Cloudflare's Edge cache without third-party trackers, cookies, or ad scripts.</p>
            </div>
          </div>
        </div>
      </section>
    `;
  }

  function normalizePath(pathname) {
    const clean = (pathname || '/').replace(/\/+$/, '') || '/';
    const valid = ['/', '/downloads', '/protocols', '/locations', '/bypass', '/changelog', '/status', '/privacy'];
    return valid.includes(clean) ? clean : '/';
  }

  function updateActiveNav(route) {
    document.querySelectorAll('[data-nav]').forEach((a) => {
      a.classList.toggle('active', a.getAttribute('data-nav') === route);
    });
  }

  async function renderRoute(pathname, push = false) {
    const route = normalizePath(pathname);
    if (push && location.pathname !== route) {
      history.pushState({ route }, '', route);
    }
    updateActiveNav(route);
    const mobileNav = $('#ox-mobile-nav');
    if (mobileNav) mobileNav.hidden = true;

    const view = $('#ox-view');
    const data = await loadBoot(false);
    let html = '';
    if (route === '/') html = renderHome(data);
    else if (route === '/downloads') html = renderDownloads(data);
    else if (route === '/protocols') html = renderProtocols();
    else if (route === '/locations') html = await renderLocations();
    else if (route === '/bypass') html = await renderBypass(data);
    else if (route === '/changelog') html = renderChangelog(data);
    else if (route === '/status') html = await renderStatus(false);
    else if (route === '/privacy') html = renderPrivacy();

    view.innerHTML = html;
    bindViewEvents(route, data);
    window.scrollTo({ top: 0, behavior: 'instant' });
  }

  function bindViewEvents(route, data) {
    const view = $('#ox-view');
    if (route === '/') {
      const grid = $('#ox-hero-protos', view);
      if (grid) {
        grid.addEventListener('click', (e) => {
          const btn = e.target.closest('[data-proto]');
          if (!btn) return;
          activeProtoId = btn.getAttribute('data-proto');
          renderRoute('/', false);
        });
      }
    }
    if (route === '/downloads') {
      view.querySelectorAll('[data-copy]').forEach((btn) => {
        btn.addEventListener('click', () => {
          const val = btn.getAttribute('data-copy');
          if (navigator.clipboard && val) {
            navigator.clipboard.writeText(val).then(() => toast('SHA-256 copied to clipboard'));
          }
        });
      });
    }
    if (route === '/locations') {
      const input = $('#ox-loc-search', view);
      if (input) {
        input.addEventListener('input', () => {
          const q = input.value.trim().toLowerCase();
          view.querySelectorAll('.loc-card').forEach((card) => {
            const hay = card.getAttribute('data-search') || '';
            card.style.display = !q || hay.includes(q) ? '' : 'none';
          });
        });
      }
    }
    if (route === '/bypass') {
      view.querySelectorAll('[data-broute]').forEach((btn) => {
        btn.addEventListener('click', () => {
          activeBypassRoute = btn.getAttribute('data-broute');
          renderRoute('/bypass', false);
        });
      });
      const input = $('#ox-bypass-search', view);
      if (input) {
        input.addEventListener('input', () => {
          const q = input.value.trim().toLowerCase();
          view.querySelectorAll('.service-card').forEach((card) => {
            const hay = card.getAttribute('data-search') || '';
            card.style.display = !q || hay.includes(q) ? '' : 'none';
          });
        });
      }
    }
    if (route === '/status') {
      const btn = $('#ox-recheck-status', view);
      if (btn) {
        btn.addEventListener('click', async () => {
          btn.disabled = true;
          btn.textContent = 'Checking…';
          view.innerHTML = await renderStatus(true);
          bindViewEvents('/status', data);
          toast('Status refreshed');
        });
      }
    }
  }

  document.addEventListener('click', (e) => {
    const link = e.target.closest('a[data-nav]');
    if (!link) return;
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    e.preventDefault();
    renderRoute(link.getAttribute('data-nav'), true);
  });

  window.addEventListener('popstate', () => renderRoute(location.pathname, false));

  document.addEventListener('DOMContentLoaded', () => {
    const y = $('#ox-year');
    if (y) y.textContent = String(new Date().getFullYear());

    const menuBtn = $('#ox-menu-btn');
    const mobileNav = $('#ox-mobile-nav');
    if (menuBtn && mobileNav) {
      menuBtn.addEventListener('click', () => {
        const next = mobileNav.hidden;
        mobileNav.hidden = !next;
        menuBtn.setAttribute('aria-expanded', String(next));
      });
    }

    const dlgClose = $('#ox-dialog-close');
    const dlg = $('#ox-dialog');
    if (dlgClose && dlg) {
      dlgClose.addEventListener('click', () => dlg.close());
    }

    window.OxUI = { toast, openDialog };
    renderRoute(location.pathname, false);
  });
})();
