/* === myip.oryvex.top Edge Diagnostic Controller (Primary /api/geo -> Mirror Fallback) === */
(() => {
  'use strict';

  async function readJsonStrict(res) {
    if (!res || !res.ok) throw new Error(`HTTP ${res ? res.status : 0}`);
    const txt = (await res.text()).trim();
    if (!txt || txt.startsWith('<')) throw new Error('Non-JSON response');
    return JSON.parse(txt);
  }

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

    const render = (d, sourceLabel) => {
      const ip = String(d.ip || 'Unavailable');
      const countryLabel = d.country_name || d.countryName || d.country_code || d.country || 'Unknown';
      ipEl.textContent = ip;
      if (copyBtn) copyBtn.setAttribute('data-copy', ip);
      if (statusPill) {
        const isTor = d.country === 'T1' || Boolean(d.isTor);
        statusPill.className = isTor ? 'pill pill-ok' : 'pill pill-brand';
        statusPill.textContent = isTor ? 'Onion / Towix Exit Detected' : `${sourceLabel} · ${countryLabel}`;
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
        coloEl.textContent = d.colo ? `Cloudflare Colo: ${d.colo}` : 'Source: Mirror Geo Fallback';
      }
      if (connEl) {
        const ver = d.version || (ip.includes(':') ? 'IPv6' : ip.includes('.') ? 'IPv4' : 'Unknown');
        connEl.textContent = [d.httpProtocol, d.tlsVersion, ver].filter(Boolean).join(' · ') || ver;
      }
    };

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
        const d = await readJsonStrict(res);
        render(d, 'Edge Verified');
        return;
      } catch (primaryErr) {
        clearTimeout(timer);
        console.debug('[myip:primary]', primaryErr);
      }

      try {
        const res = await fetch('https://ipwho.is/', { headers: { Accept: 'application/json' } });
        const raw = await readJsonStrict(res);
        if (raw && raw.ip) {
          render({
            ip: raw.ip,
            city: raw.city,
            region: raw.region,
            country_name: raw.country,
            country_code: raw.country_code,
            timezone: raw.timezone?.id || '',
            isp: raw.connection?.isp || raw.connection?.org || '',
            asn: raw.connection?.asn || '',
            version: raw.type || '',
          }, 'Mirror Verified');
          return;
        }
      } catch (m1Err) {
        console.debug('[myip:ipwho]', m1Err);
      }

      try {
        const res = await fetch('https://api.ipify.org?format=json', { headers: { Accept: 'application/json' } });
        const raw = await readJsonStrict(res);
        if (raw && raw.ip) {
          render({ ip: raw.ip, country_name: 'Public IP' }, 'Mirror Verified');
          return;
        }
      } catch (m2Err) {
        console.debug('[myip:ipify]', m2Err);
      }

      ipEl.textContent = 'Could not resolve IP';
      if (statusPill) {
        statusPill.className = 'pill pill-warn';
        statusPill.textContent = 'Diagnostic unavailable';
      }
      if (retryBtn) retryBtn.disabled = false;
    };

    const run = () => load().finally(() => { if (retryBtn) retryBtn.disabled = false; });
    retryBtn?.addEventListener('click', run);
    run();
  }

  document.addEventListener('DOMContentLoaded', initMyIp);
})();
