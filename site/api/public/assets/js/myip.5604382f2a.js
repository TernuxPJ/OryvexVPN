/* === myip.oryvex.top Client Enhancement (4s AbortController timeout, zero hang, OxAlert 2) === */
(() => {
  'use strict';

  function initMyIp() {
    const ipEl = document.getElementById('myip-value');
    if (!ipEl) return;
    const statusPill = document.getElementById('myip-status');
    const locEl = document.getElementById('myip-loc');
    const netEl = document.getElementById('myip-net');
    const connEl = document.getElementById('myip-conn');
    const uaEl = document.getElementById('myip-browser');
    const copyBtn = document.getElementById('myip-copy');
    const retryBtn = document.getElementById('myip-retry');

    if (uaEl) {
      uaEl.textContent = `${navigator.language || 'en'} · ${(navigator.userAgent || '').slice(0, 72)}`;
    }

    const load = async () => {
      if (retryBtn) retryBtn.disabled = true;
      ipEl.textContent = 'Checking...';
      const ctrl = new AbortController();
      const timer = setTimeout(() => ctrl.abort(), 4000);
      try {
        const res = await fetch('/api', { cache: 'no-store', signal: ctrl.signal });
        clearTimeout(timer);
        if (!res.ok) throw Object.assign(new Error(`HTTP ${res.status}`), { status: res.status });
        const d = await res.json();
        const ip = String(d.ip || 'Unavailable');
        ipEl.textContent = ip;
        if (copyBtn) copyBtn.setAttribute('data-copy', ip);
        if (statusPill) {
          const isTor = d.country === 'T1' || Boolean(d.isTor);
          statusPill.className = isTor ? 'pill pill-ok' : 'pill pill-brand';
          statusPill.textContent = isTor ? 'Onion / Towix Exit Detected' : `Edge Seen · ${d.countryName || d.country || 'Unknown'}`;
        }
        if (locEl) {
          locEl.textContent = [d.city, d.region, d.countryName || d.country, d.timezone].filter(Boolean).join(' · ') || 'Unavailable';
        }
        if (netEl) {
          netEl.textContent = [d.asOrganization || d.isp, d.asn ? `AS${d.asn}` : '', d.colo ? `Edge ${d.colo}` : ''].filter(Boolean).join(' · ') || 'Unavailable';
        }
        if (connEl) {
          connEl.textContent = [d.httpProtocol, d.tlsVersion, ip.includes(':') ? 'IPv6' : 'IPv4'].filter(Boolean).join(' · ') || 'HTTPS';
        }
      } catch (err) {
        clearTimeout(timer);
        ipEl.textContent = 'Could not resolve IP';
        if (statusPill) {
          statusPill.className = 'pill pill-warn';
          statusPill.textContent = err?.name === 'AbortError' ? 'Request timed out (4s)' : 'Diagnostic unavailable';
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
