/* === OryvexVPN WhatIsMyIPAddress — 100% Static GitHub Pages Diagnostic Suite (Zero Worker, Zero Keys) === */
(function () {
  'use strict';

  const ORIGIN = window.location.origin;
  const IS_STANDALONE = window.location.hostname.startsWith('myip.');
  const BASE_PATH = IS_STANDALONE ? '' : '/myip';
  const API_PATH = BASE_PATH + '/api';
  const PROVIDERS_URL = API_PATH + '/providers.json';

  const PROVIDERS = [
    { id: 'seeip', name: 'SeeIP GeoIP', url: 'https://api.seeip.org/geoip', kind: 'geoip' },
    { id: 'ipquery', name: 'IPQuery (Geo & Risk)', url: 'https://api.ipquery.io/?format=json', kind: 'geoip+risk' },
    { id: 'ipwho', name: 'ipwho.is', url: 'https://ipwho.is/', kind: 'geoip' },
    { id: 'freeipapi', name: 'FreeIPAPI', url: 'https://freeipapi.com/api/json', kind: 'geoip' },
    { id: 'geojs', name: 'GeoJS', url: 'https://get.geojs.io/v1/ip/geo.json', kind: 'geoip' },
    { id: 'ipsb', name: 'IP.SB', url: 'https://api.ip.sb/geoip', kind: 'geoip' },
    { id: 'countryis', name: 'Country.is', url: 'https://api.country.is/', kind: 'country' },
    { id: 'ipify', name: 'ipify IPv4', url: 'https://api4.ipify.org?format=json', kind: 'ip' },
    { id: 'doh', name: 'Cloudflare DoH', url: 'https://cloudflare-dns.com/dns-query?name=oryvex.top&type=A', kind: 'doh' }
  ];

  const COUNTRY_META = {
    US: { continent: 'NA', currency: 'US Dollar (USD)', calling: '+1' },
    GB: { continent: 'EU', currency: 'British Pound (GBP)', calling: '+44' },
    DE: { continent: 'EU', currency: 'Euro (EUR)', calling: '+49' },
    NL: { continent: 'EU', currency: 'Euro (EUR)', calling: '+31' },
    FR: { continent: 'EU', currency: 'Euro (EUR)', calling: '+33' },
    IR: { continent: 'AS', currency: 'Iranian Rial (IRR)', calling: '+98' },
    TR: { continent: 'AS', currency: 'Turkish Lira (TRY)', calling: '+90' },
    AE: { continent: 'AS', currency: 'UAE Dirham (AED)', calling: '+971' },
    CA: { continent: 'NA', currency: 'Canadian Dollar (CAD)', calling: '+1' },
    SG: { continent: 'AS', currency: 'Singapore Dollar (SGD)', calling: '+65' },
    JP: { continent: 'AS', currency: 'Japanese Yen (JPY)', calling: '+81' },
    SE: { continent: 'EU', currency: 'Swedish Krona (SEK)', calling: '+46' },
    CH: { continent: 'EU', currency: 'Swiss Franc (CHF)', calling: '+41' },
    FI: { continent: 'EU', currency: 'Euro (EUR)', calling: '+358' }
  };

  function $(id) {
    return document.getElementById(id);
  }

  async function fetchJson(url, timeoutMs, headers) {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), timeoutMs || 5500);
    try {
      const res = await fetch(url, {
        cache: 'no-store',
        signal: ctrl.signal,
        headers: headers || { Accept: 'application/json' }
      });
      if (!res.ok) throw new Error('HTTP ' + res.status);
      return await res.json();
    } finally {
      clearTimeout(t);
    }
  }

  function isIPv6(ip) {
    return typeof ip === 'string' && ip.includes(':');
  }

  function isValidIp(str) {
    if (!str || typeof str !== 'string') return false;
    const s = str.trim();
    if (/^(?:\d{1,3}\.){3}\d{1,3}$/.test(s)) {
      return s.split('.').every((n) => Number(n) >= 0 && Number(n) <= 255);
    }
    return /^[0-9a-fA-F:]{2,45}$/.test(s) && s.includes(':');
  }

  function normalizeAsn(raw) {
    if (raw == null || raw === '') return null;
    const s = String(raw).trim();
    if (/^AS\d+/i.test(s)) return s.toUpperCase();
    if (/^\d+$/.test(s)) return 'AS' + s;
    return s;
  }

  function buildFlagUrl(cc) {
    if (!cc || cc.length !== 2) return null;
    return ORIGIN + '/assets/flags/' + cc.toLowerCase() + '.png';
  }

  async function detectDualStack() {
    const out = { ipv4: null, ipv6: null };
    await Promise.allSettled([
      fetchJson('https://api4.ipify.org?format=json', 3500).then((d) => {
        if (d && d.ip) out.ipv4 = d.ip;
      }),
      fetchJson('https://api6.ipify.org?format=json', 3500).then((d) => {
        if (d && d.ip && isIPv6(d.ip)) out.ipv6 = d.ip;
      })
    ]);
    return out;
  }

  async function lookupReversePtr(ip) {
    if (!ip || isIPv6(ip)) return null;
    try {
      const rev = ip.split('.').reverse().join('.') + '.in-addr.arpa';
      const d = await fetchJson(
        'https://cloudflare-dns.com/dns-query?name=' + encodeURIComponent(rev) + '&type=PTR',
        3500,
        { Accept: 'application/dns-json' }
      );
      if (d && Array.isArray(d.Answer) && d.Answer.length > 0) {
        return String(d.Answer[0].data || '').replace(/\.$/, '') || null;
      }
    } catch (_) {}
    return null;
  }

  async function lookupRdap(ip) {
    if (!ip) return null;
    try {
      const d = await fetchJson('https://rdap.org/ip/' + encodeURIComponent(ip), 5000);
      if (!d) return null;
      return {
        handle: d.handle || null,
        name: d.name || null,
        country: d.country || null,
        start_address: d.startAddress || null,
        end_address: d.endAddress || null,
        cidr: Array.isArray(d.cidr0_cidrs) && d.cidr0_cidrs[0]
          ? (d.cidr0_cidrs[0].v4prefix || d.cidr0_cidrs[0].v6prefix) + '/' + d.cidr0_cidrs[0].length
          : null,
        type: d.type || null
      };
    } catch (_) {
      return null;
    }
  }

  async function fetchNormalizedPayload(targetIp, includeExtras) {
    const queryIp = targetIp && isValidIp(targetIp) ? targetIp.trim() : '';
    const dualPromise = queryIp ? Promise.resolve({ ipv4: isIPv6(queryIp) ? null : queryIp, ipv6: isIPv6(queryIp) ? queryIp : null }) : detectDualStack();

    const strategies = [
      {
        name: 'SeeIP GeoIP',
        run: async () => {
          const url = queryIp ? 'https://api.seeip.org/geoip/' + encodeURIComponent(queryIp) : 'https://api.seeip.org/geoip';
          const d = await fetchJson(url, 4500);
          if (!d || !d.ip) throw new Error('empty');
          return {
            ip: d.ip,
            country: d.country || null,
            country_code: (d.country_code || '').toUpperCase() || null,
            continent: d.continent_code || null,
            region: d.region || null,
            city: d.city || null,
            postal: d.postal_code || null,
            latitude: typeof d.latitude === 'number' ? d.latitude : null,
            longitude: typeof d.longitude === 'number' ? d.longitude : null,
            timezone: d.timezone || null,
            isp: d.organization || null,
            organization: d.organization || null,
            asn: normalizeAsn(d.asn),
            security: null
          };
        }
      },
      {
        name: 'IPQuery (Geo & Risk)',
        run: async () => {
          const url = queryIp ? 'https://api.ipquery.io/' + encodeURIComponent(queryIp) + '?format=json' : 'https://api.ipquery.io/?format=json';
          const d = await fetchJson(url, 4500);
          if (!d || !d.ip) throw new Error('empty');
          const loc = d.location || {};
          const isp = d.isp || {};
          const risk = d.risk || null;
          return {
            ip: d.ip,
            country: loc.country || null,
            country_code: (loc.country_code || '').toUpperCase() || null,
            continent: null,
            region: loc.state || null,
            city: loc.city || null,
            postal: loc.zipcode || null,
            latitude: typeof loc.latitude === 'number' ? loc.latitude : null,
            longitude: typeof loc.longitude === 'number' ? loc.longitude : null,
            timezone: loc.timezone || null,
            isp: isp.isp || isp.org || null,
            organization: isp.org || isp.isp || null,
            asn: normalizeAsn(isp.asn),
            security: risk ? {
              is_vpn: Boolean(risk.is_vpn),
              is_proxy: Boolean(risk.is_proxy),
              is_tor: Boolean(risk.is_tor),
              is_datacenter: Boolean(risk.is_datacenter),
              is_mobile: Boolean(risk.is_mobile),
              risk_score: typeof risk.risk_score === 'number' ? risk.risk_score : null
            } : null
          };
        }
      },
      {
        name: 'ipwho.is',
        run: async () => {
          const url = queryIp ? 'https://ipwho.is/' + encodeURIComponent(queryIp) : 'https://ipwho.is/';
          const d = await fetchJson(url, 4500);
          if (!d || !d.ip || d.success === false) throw new Error('empty');
          const conn = d.connection || {};
          const tz = d.timezone || {};
          return {
            ip: d.ip,
            country: d.country || null,
            country_code: (d.country_code || '').toUpperCase() || null,
            continent: d.continent_code || null,
            region: d.region || null,
            city: d.city || null,
            postal: d.postal || null,
            latitude: typeof d.latitude === 'number' ? d.latitude : null,
            longitude: typeof d.longitude === 'number' ? d.longitude : null,
            timezone: tz.id || null,
            isp: conn.isp || conn.org || null,
            organization: conn.org || conn.isp || null,
            asn: normalizeAsn(conn.asn),
            security: null
          };
        }
      },
      {
        name: 'FreeIPAPI',
        run: async () => {
          const url = queryIp ? 'https://freeipapi.com/api/json/' + encodeURIComponent(queryIp) : 'https://freeipapi.com/api/json';
          const d = await fetchJson(url, 4500);
          if (!d || !d.ipAddress) throw new Error('empty');
          return {
            ip: d.ipAddress,
            country: d.countryName || null,
            country_code: (d.countryCode || '').toUpperCase() || null,
            continent: d.continentCode || null,
            region: d.regionName || null,
            city: d.cityName || null,
            postal: d.zipCode || null,
            latitude: typeof d.latitude === 'number' ? d.latitude : null,
            longitude: typeof d.longitude === 'number' ? d.longitude : null,
            timezone: Array.isArray(d.timeZones) && d.timeZones[0] ? d.timeZones[0] : null,
            isp: null,
            organization: null,
            asn: null,
            security: typeof d.isProxy === 'boolean' ? { is_proxy: d.isProxy } : null
          };
        }
      },
      {
        name: 'GeoJS',
        run: async () => {
          const url = queryIp ? 'https://get.geojs.io/v1/ip/geo/' + encodeURIComponent(queryIp) + '.json' : 'https://get.geojs.io/v1/ip/geo.json';
          const d = await fetchJson(url, 4500);
          if (!d || !d.ip) throw new Error('empty');
          return {
            ip: d.ip,
            country: d.country || null,
            country_code: (d.country_code || '').toUpperCase() || null,
            continent: d.continent_code || null,
            region: d.region || null,
            city: d.city || null,
            postal: null,
            latitude: d.latitude ? Number(d.latitude) : null,
            longitude: d.longitude ? Number(d.longitude) : null,
            timezone: d.timezone || null,
            isp: d.organization_name || null,
            organization: d.organization_name || null,
            asn: normalizeAsn(d.asn),
            security: null
          };
        }
      }
    ];

    let core = null;
    let sourceName = 'Unknown';
    for (const s of strategies) {
      try {
        core = await s.run();
        sourceName = s.name;
        break;
      } catch (_) {}
    }
    if (!core) {
      throw new Error('All zero-key HTTPS CORS IP providers timed out. Check your connection or retry.');
    }

    const dual = await dualPromise;
    if (!queryIp) {
      if (!dual.ipv4 && !isIPv6(core.ip)) dual.ipv4 = core.ip;
      if (!dual.ipv6 && isIPv6(core.ip)) dual.ipv6 = core.ip;
    }

    let ptr = null;
    let rdap = null;
    if (includeExtras) {
      const [ptrRes, rdapRes] = await Promise.allSettled([
        lookupReversePtr(core.ip),
        lookupRdap(core.ip)
      ]);
      if (ptrRes.status === 'fulfilled') ptr = ptrRes.value;
      if (rdapRes.status === 'fulfilled') rdap = rdapRes.value;
    }

    const cc = core.country_code;
    const meta = (cc && COUNTRY_META[cc]) || {};
    return {
      ok: true,
      service: 'WhatIsMyIPAddress',
      domain: ORIGIN,
      timestamp: new Date().toISOString(),
      source: sourceName,
      ip: core.ip,
      version: isIPv6(core.ip) ? 'IPv6' : 'IPv4',
      dual_stack: dual,
      location: {
        country: core.country,
        country_code: cc,
        flag_url: buildFlagUrl(cc),
        continent: core.continent || meta.continent || null,
        region: core.region,
        city: core.city,
        postal: core.postal,
        latitude: core.latitude,
        longitude: core.longitude,
        timezone: core.timezone,
        currency: meta.currency || null,
        calling_code: meta.calling || null
      },
      network: {
        isp: core.isp,
        organization: core.organization,
        asn: core.asn,
        ptr: ptr,
        rdap: rdap
      },
      security: core.security
    };
  }

  async function runWebRtcLeakTest() {
    const out = $('myip-webrtc');
    if (!out) return;
    if (typeof RTCPeerConnection === 'undefined') {
      out.textContent = 'WebRTC disabled in this browser';
      return;
    }
    out.textContent = 'Probing ICE candidates…';
    const found = new Set();
    try {
      const pc = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
      pc.createDataChannel('ox-probe');
      pc.onicecandidate = (e) => {
        if (!e || !e.candidate || !e.candidate.candidate) return;
        const m = e.candidate.candidate.match(/(?:\d{1,3}\.){3}\d{1,3}|[0-9a-fA-F:]{6,39}/g);
        if (m) m.forEach((ip) => { if (isValidIp(ip)) found.add(ip); });
      };
      const offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      await new Promise((r) => setTimeout(r, 1800));
      pc.close();
      out.textContent = found.size ? Array.from(found).join(' · ') : 'Protected (no local or leaked ICE IPs exposed)';
    } catch (_) {
      out.textContent = 'Protected (WebRTC blocked by browser)';
    }
  }

  function setStatus(el, text, ok) {
    if (!el) return;
    el.className = 'pill ' + (ok ? 'pill-ok' : 'pill-brand');
    el.textContent = text;
  }

  function copyText(text, btn, doneLabel) {
    if (!text) return;
    navigator.clipboard.writeText(text).then(() => {
      if (!btn) return;
      const prev = btn.textContent;
      btn.textContent = doneLabel || 'Copied!';
      setTimeout(() => { btn.textContent = prev; }, 1600);
    }).catch(() => {});
  }

  function downloadJson(payload, filename) {
    const blob = new Blob([JSON.stringify(payload, null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = filename || 'myip.json';
    document.body.appendChild(a);
    a.click();
    setTimeout(() => {
      URL.revokeObjectURL(a.href);
      a.remove();
    }, 100);
  }

  let latestPayload = null;

  function renderDashboard(p) {
    latestPayload = p;
    if ($('myip-value')) $('myip-value').textContent = p.ip;
    if ($('myip-copy')) $('myip-copy').dataset.copy = p.ip;
    setStatus($('myip-status'), '200 OK · Resolved via ' + p.source, true);

    const locParts = [p.location.city, p.location.region, p.location.country].filter(Boolean);
    if ($('myip-loc')) $('myip-loc').textContent = locParts.length ? locParts.join(', ') : (p.location.country_code || 'Unknown');
    if ($('myip-tz')) {
      const coords = (p.location.latitude != null && p.location.longitude != null)
        ? ' · ' + p.location.latitude.toFixed(3) + ', ' + p.location.longitude.toFixed(3)
        : '';
      $('myip-tz').textContent = 'Timezone: ' + (p.location.timezone || '—') + coords;
    }
    const netParts = [p.network.isp || p.network.organization, p.network.asn].filter(Boolean);
    if ($('myip-net')) $('myip-net').textContent = netParts.length ? netParts.join(' · ') : 'Unavailable';
    if ($('myip-colo')) $('myip-colo').textContent = 'PTR: ' + (p.network.ptr || '—') + ' · Source: ' + p.source;

    if ($('myip-conn')) {
      const v4 = p.dual_stack.ipv4 || '—';
      const v6 = p.dual_stack.ipv6 || 'Not detected';
      $('myip-conn').textContent = p.version + ' · v4: ' + v4 + ' · v6: ' + v6;
    }
    if ($('myip-browser')) {
      $('myip-browser').textContent = navigator.userAgent;
    }
    if ($('myip-json-status')) {
      $('myip-json-status').textContent = '200 OK · Resolved ' + p.ip + ' via ' + p.source;
    }
    if ($('myip-json-out')) {
      $('myip-json-out').textContent = JSON.stringify(p, null, 2);
    }
  }

  async function loadMyIp(targetIp) {
    setStatus($('myip-status'), 'Checking connection…', false);
    if ($('myip-json-status')) $('myip-json-status').textContent = 'Querying live HTTPS CORS providers…';
    try {
      const payload = await fetchNormalizedPayload(targetIp || '', true);
      renderDashboard(payload);
    } catch (err) {
      setStatus($('myip-status'), 'Lookup failed', false);
      if ($('myip-value')) $('myip-value').textContent = 'Unavailable';
      if ($('myip-json-status')) $('myip-json-status').textContent = 'Error: ' + (err && err.message ? err.message : 'Failed');
    }
  }

  async function runRdapLookup() {
    const input = $('rdap-ip-input');
    const out = $('rdap-out');
    const status = $('rdap-status');
    if (!input || !out) return;
    const ip = input.value.trim();
    if (!isValidIp(ip)) {
      if (status) status.textContent = 'Enter a valid IPv4 or IPv6 address (e.g. 1.1.1.1).';
      return;
    }
    if (status) status.textContent = 'Querying GeoIP + RDAP for ' + ip + '…';
    out.textContent = 'Loading…';
    try {
      const payload = await fetchNormalizedPayload(ip, true);
      if (status) status.textContent = '200 OK · ' + payload.ip + ' via ' + payload.source + (payload.network.rdap ? ' + RDAP' : '');
      out.textContent = JSON.stringify(payload, null, 2);
    } catch (err) {
      if (status) status.textContent = 'Lookup failed: ' + (err && err.message ? err.message : 'Error');
      out.textContent = '';
    }
  }

  async function runDohLookup() {
    const hostEl = $('doh-host-input');
    const typeEl = $('doh-type-select');
    const out = $('doh-out');
    const status = $('doh-status');
    if (!hostEl || !typeEl || !out) return;
    const host = hostEl.value.trim().replace(/^https?:\/\//i, '').split('/')[0];
    const rtype = typeEl.value || 'A';
    if (!host) return;
    if (status) status.textContent = 'Resolving ' + host + ' (' + rtype + ') via DoH…';
    out.textContent = 'Loading…';
    const urls = [
      { name: 'Cloudflare DoH', url: 'https://cloudflare-dns.com/dns-query?name=' + encodeURIComponent(host) + '&type=' + encodeURIComponent(rtype) },
      { name: 'Google DoH', url: 'https://dns.google/resolve?name=' + encodeURIComponent(host) + '&type=' + encodeURIComponent(rtype) }
    ];
    for (const u of urls) {
      try {
        const d = await fetchJson(u.url, 4500, { Accept: 'application/dns-json' });
        if (status) status.textContent = '200 OK · ' + (Array.isArray(d.Answer) ? d.Answer.length : 0) + ' answer(s) via ' + u.name;
        out.textContent = JSON.stringify(d, null, 2);
        return;
      } catch (_) {}
    }
    if (status) status.textContent = 'DoH query failed across Cloudflare and Google resolvers.';
    out.textContent = '';
  }

  async function runLatencySuite() {
    const list = $('latency-list');
    const btn = $('latency-run-btn');
    if (!list) return;
    if (btn) btn.disabled = true;
    list.textContent = '';
    const rows = PROVIDERS.map((p) => {
      const row = document.createElement('div');
      row.className = 'flex items-center justify-between gap-3 rounded-ctrl border border-line bg-surface-2 px-4 py-3 text-sm';
      const left = document.createElement('div');
      left.className = 'flex flex-col';
      const title = document.createElement('strong');
      title.className = 'text-ink';
      title.textContent = p.name;
      const sub = document.createElement('small');
      sub.className = 'font-mono text-xs text-muted';
      sub.textContent = p.kind;
      left.append(title, sub);
      const badge = document.createElement('span');
      badge.className = 'font-mono text-xs font-semibold text-muted';
      badge.textContent = 'Testing…';
      row.append(left, badge);
      list.appendChild(row);
      return { p, badge };
    });

    await Promise.allSettled(rows.map(async ({ p, badge }) => {
      const t0 = performance.now();
      try {
        await fetchJson(p.url, 4500, p.kind === 'doh' ? { Accept: 'application/dns-json' } : { Accept: 'application/json' });
        const ms = Math.round(performance.now() - t0);
        badge.textContent = ms + ' ms';
        badge.className = 'font-mono text-xs font-semibold ' + (ms < 450 ? 'text-brand-ink' : 'text-ink-2');
      } catch (_) {
        badge.textContent = 'Blocked / Timeout';
        badge.className = 'font-mono text-xs font-semibold text-muted';
      }
    }));
    if (btn) btn.disabled = false;
  }

  function initTabs(defaultTab) {
    const btns = Array.from(document.querySelectorAll('[data-myip-tab]'));
    const panels = Array.from(document.querySelectorAll('[data-myip-panel]'));
    if (!btns.length) return;
    function activate(name) {
      btns.forEach((b) => {
        const active = b.getAttribute('data-myip-tab') === name;
        b.setAttribute('aria-selected', active ? 'true' : 'false');
        b.className = active
          ? 'btn btn-primary text-xs sm:text-sm'
          : 'btn btn-secondary text-xs sm:text-sm';
      });
      panels.forEach((p) => {
        const match = p.getAttribute('data-myip-panel') === name;
        p.hidden = !match;
      });
      if (name === 'latency' && $('latency-list') && !$('latency-list').children.length) {
        runLatencySuite();
      }
    }
    btns.forEach((b) => b.addEventListener('click', () => activate(b.getAttribute('data-myip-tab'))));
    activate(defaultTab || 'myip');
  }

  async function boot() {
    const params = new URLSearchParams(window.location.search);
    const format = (params.get('format') || '').toLowerCase();
    const queryIp = (params.get('ip') || '').trim();

    // Pure ?format=raw browser JSON view (zero UI chrome)
    if (format === 'raw') {
      document.title = 'WhatIsMyIPAddress — Raw JSON';
      document.body.className = 'bg-surface-0 text-ink p-4 font-mono text-xs';
      const pre = document.createElement('pre');
      pre.className = 'whitespace-pre-wrap break-all';
      pre.textContent = '{"loading": true}';
      document.body.textContent = '';
      document.body.appendChild(pre);
      try {
        const payload = await fetchNormalizedPayload(queryIp, true);
        pre.textContent = JSON.stringify(payload, null, 2);
      } catch (err) {
        pre.textContent = JSON.stringify({ ok: false, error: err && err.message ? err.message : 'Lookup failed' }, null, 2);
      }
      return;
    }

    // Dynamic curl & links for current domain (oryvex.top or myip.oryvex.top)
    if ($('curl-providers-cmd')) {
      $('curl-providers-cmd').textContent = 'curl.exe -s "' + ORIGIN + PROVIDERS_URL + '"';
    }
    if ($('api-providers-link')) {
      $('api-providers-link').setAttribute('href', PROVIDERS_URL);
    }
    if ($('api-raw-link')) {
      $('api-raw-link').setAttribute('href', API_PATH + '/?format=raw');
    }

    const isApiPage = window.location.pathname.includes('/api');
    initTabs(isApiPage ? 'api' : (queryIp ? 'rdap' : 'myip'));

    if ($('myip-copy')) {
      $('myip-copy').addEventListener('click', () => copyText($('myip-copy').dataset.copy, $('myip-copy'), 'Copied IP'));
    }
    if ($('myip-retry')) {
      $('myip-retry').addEventListener('click', () => {
        loadMyIp(queryIp);
        runWebRtcLeakTest();
      });
    }
    if ($('api-fetch-btn')) {
      $('api-fetch-btn').addEventListener('click', () => {
        const customIp = $('api-ip-input') ? $('api-ip-input').value.trim() : '';
        loadMyIp(customIp);
      });
    }
    if ($('api-myip-btn')) {
      $('api-myip-btn').addEventListener('click', () => {
        if ($('api-ip-input')) $('api-ip-input').value = '';
        loadMyIp('');
      });
    }
    if ($('api-copy-btn')) {
      $('api-copy-btn').addEventListener('click', () => {
        if (latestPayload) copyText(JSON.stringify(latestPayload, null, 2), $('api-copy-btn'), 'Copied JSON');
      });
    }
    if ($('api-download-btn')) {
      $('api-download-btn').addEventListener('click', () => {
        if (latestPayload) downloadJson(latestPayload, 'whatismyip-' + (latestPayload.ip || 'report') + '.json');
      });
    }
    if ($('rdap-run-btn')) $('rdap-run-btn').addEventListener('click', runRdapLookup);
    if ($('doh-run-btn')) $('doh-run-btn').addEventListener('click', runDohLookup);
    if ($('latency-run-btn')) $('latency-run-btn').addEventListener('click', runLatencySuite);

    document.querySelectorAll('[data-copy-target]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const target = $(btn.getAttribute('data-copy-target'));
        if (target) copyText(target.textContent.trim(), btn, 'Copied');
      });
    });

    if (queryIp && $('rdap-ip-input')) {
      $('rdap-ip-input').value = queryIp;
      runRdapLookup();
    }

    await loadMyIp(queryIp);
    runWebRtcLeakTest();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot);
  } else {
    boot();
  }
})();
