// ============================================================================
// ORYVEX MYIP — Minimal IP, Country & City Edge Service (myip.oryvex.top)
// Exact OryvexVPN Obsidian Design System · Real Local Flags & Icons
// ============================================================================

import type { Env } from './types';

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
  'Access-Control-Max-Age': '86400',
};

function myipJson(obj: unknown, status = 200): Response {
  return new Response(JSON.stringify(obj, null, 2), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=UTF-8',
      'Cache-Control': 'no-store, no-cache, must-revalidate',
      'X-Powered-By': 'oryvex-myip/2.0',
    },
  });
}

function getCountryName(code: string): string {
  if (!code || code === 'XX') return 'Unknown';
  if (code === 'T1') return 'Tor Network';
  try {
    return new Intl.DisplayNames(['en'], { type: 'region' }).of(code) || code;
  } catch {
    return code;
  }
}

function handleSelfAPI(request: Request): Response {
  const cf: Record<string, any> = (request as any).cf || {};
  const cfConnecting = request.headers.get('CF-Connecting-IP');
  const trueClient = request.headers.get('True-Client-IP');
  const realIp = request.headers.get('X-Real-IP');
  const forwardedFor = request.headers.get('X-Forwarded-For');

  const ip =
    cfConnecting ||
    trueClient ||
    realIp ||
    (forwardedFor ? forwardedFor.split(',')[0].trim() : '0.0.0.0');

  const version = ip.includes(':') ? 'IPv6' : ip.includes('.') ? 'IPv4' : 'Unknown';
  const countryCode = String(cf.country || request.headers.get('CF-IPCountry') || '').trim().toUpperCase();
  const countryName = getCountryName(countryCode);
  const city = String(cf.city || '').trim();
  const region = String(cf.region || '').trim();
  const latitude = cf.latitude != null ? parseFloat(String(cf.latitude)) : null;
  const longitude = cf.longitude != null ? parseFloat(String(cf.longitude)) : null;
  const timezone = String(cf.timezone || '').trim();
  const asnNum = cf.asn ? Number(cf.asn) : null;
  const asn = asnNum ? `AS${asnNum}` : '';
  const org = String(cf.asOrganization || '').trim();
  const colo = String(cf.colo || '').trim().toUpperCase();

  return myipJson({
    status: 'success',
    success: true,
    ip,
    version,
    country: countryCode,
    country_code: countryCode,
    country_name: countryName,
    city,
    region,
    latitude: Number.isFinite(latitude) ? latitude : null,
    longitude: Number.isFinite(longitude) ? longitude : null,
    timezone,
    isp: org,
    org,
    asn,
    colo,
  });
}

export async function handleMyIpRequest(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, '') || '/';

  // Serve shared Oryvex fonts, icons, flags, and CSS directly from ASSETS
  if (
    path.startsWith('/assets/') ||
    path === '/favicon.ico' ||
    path === '/site.webmanifest' ||
    path === '/style.css'
  ) {
    if (env.ASSETS) return env.ASSETS.fetch(request);
  }

  if (path === '/api' || path === '/api/ip' || path === '/json') {
    return handleSelfAPI(request);
  }

  if (path === '/' || path === '/dashboard') {
    return new Response(getOryvexMyIpHTML(), {
      headers: {
        'Content-Type': 'text/html; charset=UTF-8',
        'Cache-Control': 'public, max-age=300',
      },
    });
  }

  return myipJson({ status: 'error', message: 'Endpoint not found' }, 404);
}

function getOryvexMyIpHTML(): string {
  return `<!DOCTYPE html>
<html lang="en" dir="ltr">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">
<title>MyIP — OryvexVPN</title>
<meta name="description" content="Check your live public IP address, country, and city via OryvexVPN Edge.">
<meta name="theme-color" content="#020408">
<link rel="icon" type="image/png" sizes="192x192" href="/assets/icons/icon-192.png">
<link rel="apple-touch-icon" sizes="180x180" href="/assets/icons/icon-180.png">
<script>
(function(){
  try {
    var t = localStorage.getItem('oryvex-site-theme') || 'dark';
    if (t === 'light') document.documentElement.setAttribute('data-theme', 'light');
    var l = localStorage.getItem('oryvex-myip-lang') || 'en';
    document.documentElement.lang = l;
    document.documentElement.dir = l === 'fa' ? 'rtl' : 'ltr';
  } catch (e) {}
})();
</script>
<style>
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-Regular.ttf") format("truetype");font-weight:400;font-display:swap;}
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-Medium.ttf") format("truetype");font-weight:500;font-display:swap;}
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-SemiBold.ttf") format("truetype");font-weight:600;font-display:swap;}
@font-face{font-family:"Geist";src:url("/assets/fonts/Geist-Bold.ttf") format("truetype");font-weight:700;font-display:swap;}
@font-face{font-family:"Geist Mono";src:url("/assets/fonts/GeistMono-Regular.ttf") format("truetype");font-weight:400;font-display:swap;}
@font-face{font-family:"Geist Mono";src:url("/assets/fonts/GeistMono-SemiBold.ttf") format("truetype");font-weight:600;font-display:swap;}
@font-face{font-family:"Vazirmatn";src:url("/assets/fonts/Vazirmatn-Regular.ttf") format("truetype");font-weight:400;font-display:swap;}
@font-face{font-family:"Vazirmatn";src:url("/assets/fonts/Vazirmatn-SemiBold.ttf") format("truetype");font-weight:600;font-display:swap;}
@font-face{font-family:"Vazirmatn";src:url("/assets/fonts/Vazirmatn-Bold.ttf") format("truetype");font-weight:700;font-display:swap;}

:root{
  color-scheme:dark;
  --bg:#020408; --surface:#070a10; --surface-2:#0d121c; --line:#192233; --line-hi:rgba(255,255,255,0.14);
  --nav-bg:rgba(4,6,10,0.86); --text:#f4f5f8; --muted:#abaeb6; --soft:#777a83;
  --accent:#2563eb; --accent-hover:#3b82f6; --accent-wash:rgba(55,142,255,0.16); --accent-line:rgba(55,142,255,0.45);
  --green:#51c672; --green-wash:rgba(81,198,114,0.14); --red:#f85452;
  --radius:20px;
}
[data-theme="light"]{
  color-scheme:light;
  --bg:#f6f8fc; --surface:#ffffff; --surface-2:#eef2f9; --line:#d9e2f0; --line-hi:rgba(10,18,36,0.12);
  --nav-bg:rgba(246,248,252,0.88); --text:#070b14; --muted:#525b70; --soft:#7a8499;
  --accent:#2563eb; --accent-hover:#1d4ed8; --accent-wash:rgba(37,99,235,0.10); --accent-line:rgba(37,99,235,0.35);
  --green:#16a34a; --green-wash:rgba(22,163,74,0.12); --red:#dc2626;
}
*{box-sizing:border-box;margin:0;padding:0;}
body{
  font-family:"Geist","Vazirmatn",ui-sans-serif,system-ui,sans-serif;
  background:var(--bg);color:var(--text);line-height:1.55;font-size:14px;
  min-height:100vh;display:flex;flex-direction:column;-webkit-font-smoothing:antialiased;
}
.mono{font-family:"Geist Mono","Vazirmatn",ui-monospace,monospace;}
a{color:inherit;text-decoration:none;}

/* Exact Oryvex Header */
header{
  position:sticky;top:0;z-index:50;background:var(--nav-bg);backdrop-filter:blur(16px);
  border-bottom:1px solid var(--line);
}
.nav-inner{
  max-width:1160px;margin:0 auto;padding:0.75rem 1.25rem;
  display:flex;align-items:center;justify-content:space-between;gap:1rem;flex-wrap:wrap;
}
.brand{display:inline-flex;align-items:center;gap:0.65rem;font-weight:700;font-size:15.5px;letter-spacing:-0.02em;}
.brand img{width:28px;height:28px;border-radius:8px;display:block;}
.nav-pills{
  display:flex;align-items:center;gap:4px;padding:4px;border-radius:999px;
  background:var(--surface);border:1px solid var(--line);flex-wrap:wrap;
}
.nav-link{
  padding:6px 13px;border-radius:999px;font-size:13px;font-weight:500;color:var(--muted);
  transition:background .15s,color .15s;
}
.nav-link:hover{color:var(--text);background:var(--surface-2);}
.nav-link.active{background:var(--accent-wash);color:var(--accent-hover);font-weight:600;}
.nav-actions{display:flex;align-items:center;gap:8px;}
.pill-btn{
  height:36px;padding:0 14px;border-radius:999px;border:1px solid var(--line);
  background:var(--surface);color:var(--text);font-size:12.5px;font-weight:600;font-family:inherit;
  cursor:pointer;display:inline-flex;align-items:center;gap:7px;transition:border-color .15s,background .15s,color .15s;
}
.pill-btn:hover{border-color:var(--accent-line);color:var(--accent-hover);}
.pill-btn.primary{background:var(--accent);border-color:var(--accent);color:#fff;}
.pill-btn.primary:hover{background:var(--accent-hover);border-color:var(--accent-hover);color:#fff;}

/* Main Content */
main{flex:1;width:100%;max-width:860px;margin:0 auto;padding:3rem 1.25rem 4rem;}
.eyebrow{
  display:inline-flex;align-items:center;gap:8px;padding:5px 12px;border-radius:999px;
  background:var(--surface);border:1px solid var(--line);font-size:12px;font-weight:600;color:var(--muted);
  margin-bottom:1.1rem;
}
.dot-live{width:8px;height:8px;border-radius:50%;background:var(--green);display:inline-block;}
.hero-card{
  background:var(--surface);border:1px solid var(--line);border-radius:var(--radius);
  padding:2rem;position:relative;overflow:hidden;
}
.hero-card::before{
  content:"";position:absolute;top:0;left:0;right:0;height:2px;
  background:linear-gradient(90deg,transparent,var(--accent-hover),transparent);
}
.ip-row{display:flex;align-items:center;justify-content:space-between;gap:1rem;flex-wrap:wrap;}
.ip-label{font-size:12px;font-weight:600;text-transform:uppercase;letter-spacing:0.1em;color:var(--muted);}
.ver-badge{
  padding:3px 10px;border-radius:999px;font-size:11.5px;font-weight:700;
  background:var(--accent-wash);border:1px solid var(--accent-line);color:var(--accent-hover);
}
.ip-value{
  margin:0.85rem 0 1.4rem;font-size:clamp(1.9rem,4.6vw,3rem);font-weight:700;
  letter-spacing:-0.03em;line-height:1.1;word-break:break-all;
}
.actions-row{display:flex;align-items:center;gap:10px;flex-wrap:wrap;}

/* 2-Column Country & City Cards */
.loc-grid{
  display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:1rem;margin-top:1.15rem;
}
@media (max-width:640px){.loc-grid{grid-template-columns:1fr;}.nav-pills{display:none;}}
.info-card{
  background:var(--surface);border:1px solid var(--line);border-radius:18px;
  padding:1.35rem 1.5rem;display:flex;align-items:center;gap:1rem;
}
.flag-box{
  width:52px;height:38px;border-radius:8px;overflow:hidden;border:1px solid var(--line);
  background:var(--surface-2);display:flex;align-items:center;justify-content:center;flex-shrink:0;
}
.flag-box img{width:100%;height:100%;object-fit:cover;display:block;}
.icon-box{
  width:46px;height:46px;border-radius:12px;background:var(--accent-wash);
  border:1px solid var(--accent-line);color:var(--accent-hover);
  display:flex;align-items:center;justify-content:center;flex-shrink:0;
}
.card-k{font-size:12px;font-weight:600;text-transform:uppercase;letter-spacing:0.08em;color:var(--muted);}
.card-v{font-size:1.3rem;font-weight:700;letter-spacing:-0.015em;margin-top:2px;color:var(--text);}
.card-sub{font-size:12.5px;color:var(--muted);margin-top:2px;}

/* Meta Strip */
.meta-strip{
  margin-top:1.15rem;background:var(--surface);border:1px solid var(--line);border-radius:16px;
  padding:1rem 1.35rem;display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:1rem;
}
.meta-item .mk{font-size:11.5px;color:var(--muted);font-weight:500;}
.meta-item .mv{font-size:13.5px;font-weight:600;margin-top:2px;word-break:break-word;}

/* Exact Oryvex Footer */
footer{border-top:1px solid var(--line);background:var(--surface);}
.foot-inner{
  max-width:1160px;margin:0 auto;padding:1.5rem 1.25rem;
  display:flex;align-items:center;justify-content:space-between;gap:1rem;flex-wrap:wrap;
}
.foot-left{display:flex;align-items:center;gap:0.75rem;font-size:13px;color:var(--muted);}
.foot-left img{width:22px;height:22px;border-radius:6px;}
.foot-links{display:flex;align-items:center;gap:1rem;flex-wrap:wrap;font-size:13px;color:var(--muted);}
.foot-links a:hover{color:var(--text);}

.skeleton{opacity:0.45;}
</style>
</head>
<body>
<header>
  <div class="nav-inner">
    <a class="brand" href="https://oryvex.top/">
      <img src="/assets/icons/icon-192.png" alt="OryvexVPN">
      <span>OryvexVPN</span>
    </a>
    <nav class="nav-pills" aria-label="Primary">
      <a class="nav-link" href="https://oryvex.top/">Home</a>
      <a class="nav-link" href="https://oryvex.top/downloads">Downloads</a>
      <a class="nav-link" href="https://oryvex.top/protocols">Protocols</a>
      <a class="nav-link" href="https://oryvex.top/locations">Locations</a>
      <a class="nav-link" href="https://oryvex.top/bypass">Bypass List</a>
      <a class="nav-link" href="https://oryvex.top/changelog">Changelog</a>
      <a class="nav-link active" href="https://myip.oryvex.top" aria-current="page">MyIP</a>
    </nav>
    <div class="nav-actions">
      <button class="pill-btn mono" id="langBtn" type="button">FA / EN</button>
      <button class="pill-btn" id="themeBtn" type="button" aria-label="Toggle theme">
        <svg id="themeIcon" width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>
      </button>
    </div>
  </div>
</header>

<main>
  <div class="eyebrow">
    <span class="dot-live"></span>
    <span data-i18n="eyebrow">OryvexVPN Live IP &amp; Location</span>
  </div>

  <section class="hero-card">
    <div class="ip-row">
      <span class="ip-label" data-i18n="ip_label">Your Public IP Address</span>
      <span class="ver-badge mono" id="ip-ver">IPv4</span>
    </div>
    <div class="ip-value mono skeleton" id="ip-val">Loading...</div>
    <div class="actions-row">
      <button class="pill-btn primary" id="copyBtn" type="button">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>
        <span data-i18n="copy">Copy IP</span>
      </button>
      <button class="pill-btn" id="refreshBtn" type="button">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>
        <span data-i18n="refresh">Refresh</span>
      </button>
      <a class="pill-btn mono" href="/api" target="_blank" rel="noopener">JSON API</a>
    </div>
  </section>

  <section class="loc-grid">
    <div class="info-card">
      <div class="flag-box" id="flag-box">
        <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" style="color:var(--muted)"><circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/></svg>
      </div>
      <div>
        <div class="card-k" data-i18n="country">Country</div>
        <div class="card-v" id="country-val">—</div>
        <div class="card-sub mono" id="country-code">—</div>
      </div>
    </div>

    <div class="info-card">
      <div class="icon-box">
        <svg width="21" height="21" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/></svg>
      </div>
      <div>
        <div class="card-k" data-i18n="city">City</div>
        <div class="card-v" id="city-val">—</div>
        <div class="card-sub" id="region-val">—</div>
      </div>
    </div>
  </section>

  <section class="meta-strip">
    <div class="meta-item">
      <div class="mk" data-i18n="isp">ISP / Network</div>
      <div class="mv" id="isp-val">—</div>
    </div>
    <div class="meta-item">
      <div class="mk" data-i18n="asn">ASN</div>
      <div class="mv mono" id="asn-val">—</div>
    </div>
    <div class="meta-item">
      <div class="mk" data-i18n="coords">Coordinates</div>
      <div class="mv mono" id="coords-val">—</div>
    </div>
    <div class="meta-item">
      <div class="mk" data-i18n="edge">Edge Node</div>
      <div class="mv mono" id="colo-val">—</div>
    </div>
  </section>
</main>

<footer>
  <div class="foot-inner">
    <div class="foot-left">
      <img src="/assets/icons/icon-192.png" alt="OryvexVPN">
      <span>OryvexVPN · Created by <strong style="color:var(--text)">Muvixo</strong></span>
    </div>
    <div class="foot-links">
      <a href="https://oryvex.top/">Home</a>
      <a href="https://oryvex.top/downloads">Downloads</a>
      <a href="https://oryvex.top/locations">Locations</a>
      <a href="https://myip.oryvex.top" style="color:var(--accent-hover);font-weight:600;">MyIP</a>
      <a href="https://oryvex.top/status">Status</a>
      <a href="https://oryvex.top/privacy">Privacy</a>
    </div>
  </div>
</footer>

<script>
var DICT = {
  en: {
    eyebrow: 'OryvexVPN Live IP & Location',
    ip_label: 'Your Public IP Address',
    copy: 'Copy IP',
    copied: 'Copied!',
    refresh: 'Refresh',
    country: 'Country',
    city: 'City',
    isp: 'ISP / Network',
    asn: 'ASN',
    coords: 'Coordinates',
    edge: 'Edge Node'
  },
  fa: {
    eyebrow: 'آی‌پی و موقعیت زنده OryvexVPN',
    ip_label: 'آدرس آی‌پی عمومی شما',
    copy: 'کپی آی‌پی',
    copied: 'کپی شد!',
    refresh: 'بروزرسانی',
    country: 'کشور',
    city: 'شهر',
    isp: 'ارائه‌دهنده شبکه',
    asn: 'شماره ASN',
    coords: 'مختصات',
    edge: 'نود لبه'
  }
};

var currentLang = document.documentElement.lang || 'en';
var currentIP = '';

function applyTranslations() {
  var t = DICT[currentLang] || DICT.en;
  document.querySelectorAll('[data-i18n]').forEach(function(el) {
    var k = el.getAttribute('data-i18n');
    if (t[k]) el.textContent = t[k];
  });
}

document.getElementById('langBtn').addEventListener('click', function() {
  currentLang = currentLang === 'en' ? 'fa' : 'en';
  document.documentElement.lang = currentLang;
  document.documentElement.dir = currentLang === 'fa' ? 'rtl' : 'ltr';
  try { localStorage.setItem('oryvex-myip-lang', currentLang); } catch (e) {}
  applyTranslations();
});

document.getElementById('themeBtn').addEventListener('click', function() {
  var isLight = document.documentElement.getAttribute('data-theme') === 'light';
  var next = isLight ? 'dark' : 'light';
  if (next === 'light') document.documentElement.setAttribute('data-theme', 'light');
  else document.documentElement.removeAttribute('data-theme');
  try { localStorage.setItem('oryvex-site-theme', next); } catch (e) {}
});

function loadIP() {
  var ipEl = document.getElementById('ip-val');
  ipEl.classList.add('skeleton');
  return fetch('/api?t=' + Date.now(), { cache: 'no-store' })
    .then(function(r) { return r.json(); })
    .then(function(d) {
      ipEl.classList.remove('skeleton');
      currentIP = d.ip || 'Unknown';
      ipEl.textContent = currentIP;
      document.getElementById('ip-ver').textContent = d.version || 'IPv4';

      var cc = (d.country_code || d.country || '').toLowerCase();
      document.getElementById('country-val').textContent = d.country_name || d.country_code || 'Unknown';
      document.getElementById('country-code').textContent = cc ? cc.toUpperCase() : '—';

      var flagBox = document.getElementById('flag-box');
      if (cc && /^[a-z]{2}$/.test(cc)) {
        var img = new Image();
        img.src = '/assets/flags/' + cc + '.png';
        img.alt = (d.country_name || cc.toUpperCase()) + ' flag';
        img.onload = function() { flagBox.innerHTML = ''; flagBox.appendChild(img); };
      }

      document.getElementById('city-val').textContent = d.city || 'Unknown';
      document.getElementById('region-val').textContent = d.region || (d.timezone || '—');
      document.getElementById('isp-val').textContent = d.isp || d.org || '—';
      document.getElementById('asn-val').textContent = d.asn || '—';
      document.getElementById('coords-val').textContent =
        (d.latitude != null && d.longitude != null) ? (d.latitude + ', ' + d.longitude) : '—';
      document.getElementById('colo-val').textContent = d.colo || '—';
    })
    .catch(function() {
      ipEl.classList.remove('skeleton');
      ipEl.textContent = 'Unavailable';
    });
}

document.getElementById('copyBtn').addEventListener('click', function() {
  if (!currentIP || currentIP === 'Unavailable') return;
  navigator.clipboard.writeText(currentIP).then(function() {
    var span = document.querySelector('#copyBtn span');
    var t = DICT[currentLang] || DICT.en;
    if (span) {
      span.textContent = t.copied;
      setTimeout(function() { span.textContent = t.copy; }, 1600);
    }
  });
});

document.getElementById('refreshBtn').addEventListener('click', function() {
  loadIP();
});

applyTranslations();
loadIP();
</script>
</body>
</html>`;
}
