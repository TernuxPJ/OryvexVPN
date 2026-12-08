/* === myip.oryvex.top Edge Diagnostic Controller (Strict No-Cache, /api/geo) === */
(() => {
  'use strict';

  function initMyIp() {
    const ipEl = document.getElementById('myip-value');
    if (!ipEl) return;
    const statusPill = document.getElementById('myip-status');
    const locEl = document.getElementById('myip-loc');
    const tzEl = document.getElementById('myip-tz');
    const netEl = document.getElementById('myip-net');
    const coloEl = document.getElementById('myip-colo');
    const connEl = document.getElementById('myip-conn');
    const uaEl = document.getElementById('myip-browser');
    const copyBtn = document.getElementById('myip-copy');
    const retryBtn = document.getElementById('myip-retry');

    if (uaEl) {
      uaEl.textContent = `${navigator.language || 'en'} · ${(navigator.userAgent || '').slice(0, 84)}`;
    }

    const load = async () => {
      if (retryBtn) retryBtn.disabled = true;
      ipEl.textContent = 'Checking…';
      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), 5000);
      try {
        const res = await fetch(`/api/geo?_t=${Date.now()}`, {
          cache: 'no-store',
          headers: { Accept: 'application/json', 'Cache-Control': 'no-cache' },
          signal: ctrl.signal,
        });
        clearTimeout(timer);
        if (!res.ok) throw Object.assign(new Error(`HTTP ${res.status}`), { status: res.status });
        const d = await res.json();
        const ip = String(d.ip || 'Unavailable');
        const countryLabel = d.country_name || d.countryName || d.country_code || d.country || 'Unknown';
        ipEl.textContent = ip;
        if (copyBtn) copyBtn.setAttribute('data-copy', ip);
        if (statusPill) {
          const isTor = d.country === 'T1' || Boolean(d.isTor);
          statusPill.className = isTor ? 'pill pill-ok' : 'pill pill-brand';
          statusPill.textContent = isTor ? 'Onion / Towix Exit Detected' : `Edge Verified · ${countryLabel}`;
        }
        if (locEl) {
          locEl.textContent = [d.city, d.region, countryLabel].filter(Boolean).join(' · ') || 'Unavailable';
        }
        if (tzEl) {
          tzEl.textContent = `Timezone: ${d.timezone || 'Unavailable'}`;
        }
        if (netEl) {
          const org = d.isp || d.asOrganization || '';
          const asn = d.asn ? `AS${d.asn}` : '';
          netEl.textContent = [org, asn].filter(Boolean).join(' · ') || 'Unavailable';
        }
        if (coloEl) {
          coloEl.textContent = `Cloudflare Colo: ${d.colo || 'Unavailable'}`;
        }
        if (connEl) {
          const ver = d.version || (ip.includes(':') ? 'IPv6' : ip.includes('.') ? 'IPv4' : 'Unknown');
          connEl.textContent = [d.httpProtocol, d.tlsVersion, ver].filter(Boolean).join(' · ') || ver;
        }
      } catch (err) {
        clearTimeout(timer);
        ipEl.textContent = 'Could not resolve IP';
        if (statusPill) {
          statusPill.className = 'pill pill-warn';
          statusPill.textContent = err?.name === 'AbortError' ? 'Request timed out (5s)' : 'Diagnostic unavailable';
        }
        if (window.OxAlert) window.OxAlert.fromError(err, load);
      } finally {
        if (retryBtn) retryBtn.disabled = false;
      }
    };

    retryBtn?.addEventListener('click', load);
    load();
  }

  document.addEventListener('DOMContentLoaded', initMyIp);
})();
