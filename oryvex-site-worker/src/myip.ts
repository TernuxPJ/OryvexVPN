// ============================================================================
// ORYVEX MYIP — Minimal IP, Country & City Edge Service (myip.oryvex.top)
// Resolves real country even on Tor/Towix exits (CF country=T1) — zero ISP clutter
// ============================================================================

import type { Env } from './types';

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, HEAD, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
  'Access-Control-Max-Age': '86400',
};

const TZ_TO_COUNTRY: Record<string, string> = {
  'America/New_York': 'US',
  'America/Chicago': 'US',
  'America/Denver': 'US',
  'America/Los_Angeles': 'US',
  'America/Phoenix': 'US',
  'America/Anchorage': 'US',
  'Pacific/Honolulu': 'US',
  'America/Detroit': 'US',
  'America/Indiana/Indianapolis': 'US',
  'America/Toronto': 'CA',
  'America/Vancouver': 'CA',
  'America/Montreal': 'CA',
  'America/Edmonton': 'CA',
  'America/Winnipeg': 'CA',
  'America/Halifax': 'CA',
  'America/Mexico_City': 'MX',
  'America/Sao_Paulo': 'BR',
  'America/Argentina/Buenos_Aires': 'AR',
  'America/Santiago': 'CL',
  'America/Bogota': 'CO',
  'America/Lima': 'PE',
  'Europe/London': 'GB',
  'Europe/Dublin': 'IE',
  'Europe/Berlin': 'DE',
  'Europe/Busingen': 'DE',
  'Europe/Amsterdam': 'NL',
  'Europe/Paris': 'FR',
  'Europe/Brussels': 'BE',
  'Europe/Luxembourg': 'LU',
  'Europe/Zurich': 'CH',
  'Europe/Vienna': 'AT',
  'Europe/Stockholm': 'SE',
  'Europe/Oslo': 'NO',
  'Europe/Copenhagen': 'DK',
  'Europe/Helsinki': 'FI',
  'Atlantic/Reykjavik': 'IS',
  'Europe/Warsaw': 'PL',
  'Europe/Prague': 'CZ',
  'Europe/Bratislava': 'SK',
  'Europe/Budapest': 'HU',
  'Europe/Bucharest': 'RO',
  'Europe/Sofia': 'BG',
  'Europe/Athens': 'GR',
  'Europe/Rome': 'IT',
  'Europe/Madrid': 'ES',
  'Europe/Lisbon': 'PT',
  'Europe/Tallinn': 'EE',
  'Europe/Riga': 'LV',
  'Europe/Vilnius': 'LT',
  'Europe/Kiev': 'UA',
  'Europe/Kyiv': 'UA',
  'Europe/Chisinau': 'MD',
  'Europe/Belgrade': 'RS',
  'Europe/Zagreb': 'HR',
  'Europe/Ljubljana': 'SI',
  'Europe/Istanbul': 'TR',
  'Europe/Moscow': 'RU',
  'Asia/Tehran': 'IR',
  'Asia/Dubai': 'AE',
  'Asia/Riyadh': 'SA',
  'Asia/Qatar': 'QA',
  'Asia/Jerusalem': 'IL',
  'Asia/Kolkata': 'IN',
  'Asia/Karachi': 'PK',
  'Asia/Singapore': 'SG',
  'Asia/Kuala_Lumpur': 'MY',
  'Asia/Bangkok': 'TH',
  'Asia/Ho_Chi_Minh': 'VN',
  'Asia/Jakarta': 'ID',
  'Asia/Manila': 'PH',
  'Asia/Hong_Kong': 'HK',
  'Asia/Taipei': 'TW',
  'Asia/Tokyo': 'JP',
  'Asia/Seoul': 'KR',
  'Asia/Shanghai': 'CN',
  'Asia/Almaty': 'KZ',
  'Australia/Sydney': 'AU',
  'Australia/Melbourne': 'AU',
  'Australia/Brisbane': 'AU',
  'Australia/Perth': 'AU',
  'Pacific/Auckland': 'NZ',
  'Africa/Johannesburg': 'ZA',
  'Africa/Cairo': 'EG',
  'Africa/Lagos': 'NG',
  'Africa/Nairobi': 'KE',
};

const COLO_TO_COUNTRY: Record<string, string> = {
  DFW: 'US', LAX: 'US', SJC: 'US', SEA: 'US', IAD: 'US', EWR: 'US', JFK: 'US',
  ORD: 'US', ATL: 'US', MIA: 'US', DEN: 'US', PHX: 'US', BOS: 'US', IAH: 'US',
  MCI: 'US', MSP: 'US', SLC: 'US', PDX: 'US', LAS: 'US', SAN: 'US', TPA: 'US',
  CLT: 'US', PHL: 'US', DTW: 'US', HNL: 'US',
  YYZ: 'CA', YVR: 'CA', YUL: 'CA', YYC: 'CA',
  FRA: 'DE', MUC: 'DE', HAM: 'DE', DUS: 'DE', TXL: 'DE', STR: 'DE',
  AMS: 'NL', LHR: 'GB', MAN: 'GB', EDI: 'GB', DUB: 'IE',
  CDG: 'FR', MRS: 'FR', LYS: 'FR', BRU: 'BE', LUX: 'LU',
  ZRH: 'CH', GVA: 'CH', VIE: 'AT', ARN: 'SE', GOT: 'SE', OSL: 'NO',
  CPH: 'DK', HEL: 'FI', KEF: 'IS', WAW: 'PL', PRG: 'CZ', BUD: 'HU',
  OTP: 'RO', SOF: 'BG', ATH: 'GR', MXP: 'IT', FCO: 'IT', MAD: 'ES',
  BCN: 'ES', LIS: 'PT', TLL: 'EE', RIX: 'LV', VNO: 'LT', IST: 'TR',
  SIN: 'SG', NRT: 'JP', KIX: 'JP', ICN: 'KR', HKG: 'HK', TPE: 'TW',
  SYD: 'AU', MEL: 'AU', BNE: 'AU', PER: 'AU', AKL: 'NZ',
  DXB: 'AE', BOM: 'IN', DEL: 'IN', MAA: 'IN', GRU: 'BR', GIG: 'BR',
  EZE: 'AR', SCL: 'CL', BOG: 'CO', MEX: 'MX', JNB: 'ZA', CPT: 'ZA',
};

function myipJson(obj: unknown, status = 200): Response {
  return new Response(JSON.stringify(obj, null, 2), {
    status,
    headers: {
      ...CORS_HEADERS,
      'Content-Type': 'application/json; charset=UTF-8',
      'Cache-Control': 'no-store, no-cache, must-revalidate',
      'X-Powered-By': 'oryvex-myip/2.2',
    },
  });
}

function isRealIsoCountry(code: string): boolean {
  return /^[A-Z]{2}$/.test(code) && code !== 'XX' && code !== 'T1';
}

function getCountryName(code: string): string {
  if (!isRealIsoCountry(code)) return 'Unknown';
  try {
    return new Intl.DisplayNames(['en'], { type: 'region' }).of(code) || code;
  } catch {
    return code;
  }
}

interface GeoFallback {
  country_code?: string;
  city?: string;
  region?: string;
  latitude?: number;
  longitude?: number;
  timezone?: string;
}

async function lookupRealGeo(ip: string): Promise<GeoFallback | null> {
  if (!ip || ip === '0.0.0.0' || ip === '127.0.0.1' || ip === '::1') return null;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 1500);
  try {
    const res = await fetch(
      `https://ipwho.is/${encodeURIComponent(ip)}?fields=success,country_code,city,region,latitude,longitude,timezone`,
      {
        signal: ctrl.signal,
        headers: { Accept: 'application/json', 'User-Agent': 'OryvexMyIP/2.2' },
      },
    );
    if (!res.ok) return null;
    const data = (await res.json()) as Record<string, any>;
    if (!data || data.success === false) return null;
    const cc = String(data.country_code || '').trim().toUpperCase();
    return {
      country_code: isRealIsoCountry(cc) ? cc : undefined,
      city: typeof data.city === 'string' ? data.city.trim() : undefined,
      region: typeof data.region === 'string' ? data.region.trim() : undefined,
      latitude: typeof data.latitude === 'number' && Number.isFinite(data.latitude) ? data.latitude : undefined,
      longitude: typeof data.longitude === 'number' && Number.isFinite(data.longitude) ? data.longitude : undefined,
      timezone: typeof data.timezone?.id === 'string'
        ? data.timezone.id.trim()
        : (typeof data.timezone === 'string' ? data.timezone.trim() : undefined),
    };
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

async function handleSelfAPI(request: Request): Promise<Response> {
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
  const rawCountry = String(cf.country || request.headers.get('CF-IPCountry') || '').trim().toUpperCase();
  let city = String(cf.city || '').trim();
  let region = String(cf.region || '').trim();
  let latitude = cf.latitude != null ? parseFloat(String(cf.latitude)) : null;
  let longitude = cf.longitude != null ? parseFloat(String(cf.longitude)) : null;
  let timezone = String(cf.timezone || '').trim();
  const colo = String(cf.colo || '').trim().toUpperCase();

  let countryCode = isRealIsoCountry(rawCountry) ? rawCountry : '';

  // When Cloudflare tags a Tor/Towix exit as T1 (or XX), resolve the real ISO country code
  if (!countryCode) {
    const geo = await lookupRealGeo(ip);
    if (geo?.country_code) countryCode = geo.country_code;
    if (!city && geo?.city) city = geo.city;
    if (!region && geo?.region) region = geo.region;
    if ((latitude == null || !Number.isFinite(latitude)) && geo?.latitude != null) latitude = geo.latitude;
    if ((longitude == null || !Number.isFinite(longitude)) && geo?.longitude != null) longitude = geo.longitude;
    if (!timezone && geo?.timezone) timezone = geo.timezone;
  }
  if (!countryCode && timezone && TZ_TO_COUNTRY[timezone]) {
    countryCode = TZ_TO_COUNTRY[timezone];
  }
  if (!countryCode && colo && COLO_TO_COUNTRY[colo]) {
    countryCode = COLO_TO_COUNTRY[colo];
  }

  const countryName = getCountryName(countryCode);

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
    latitude: latitude != null && Number.isFinite(latitude) ? latitude : null,
    longitude: longitude != null && Number.isFinite(longitude) ? longitude : null,
    timezone,
    colo,
  });
}

export async function handleMyIpRequest(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, '') || '/';

  if (
    path.startsWith('/assets/') ||
    path === '/favicon.ico' ||
    path === '/site.webmanifest' ||
    path === '/style.css'
  ) {
    if (env.ASSETS) return env.ASSETS.fetch(request);
  }

  if (path === '/api' || path === '/api/ip' || path === '/json') {
    return await handleSelfAPI(request);
  }

  if (path === '/' || path === '/dashboard') {
    return new Response(getOryvexMyIpHTML(), {
      headers: {
        'Content-Type': 'text/html; charset=UTF-8',
        'Cache-Control': 'public, max-age=300',
      },
    });
  }

  if (!path.startsWith('/api') && env.ASSETS) {
    const res404 = await env.ASSETS.fetch(new Request(new URL('/404.html', request.url)));
    if (res404.ok) {
      return new Response(res404.body, { status: 404, headers: { 'Content-Type': 'text/html; charset=UTF-8' } });
    }
  }
  return myipJson({ status: 'error', message: 'Endpoint not found' }, 404);
}

function getOryvexMyIpHTML(): string {
  return `<!DOCTYPE html>
<html lang="en" dir="ltr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>MyIP — OryvexVPN</title>
<meta name="description" content="Check your live public IP address, country, and city via OryvexVPN Edge.">
<meta name="theme-color" content="#04070F">
<link rel="icon" type="image/png" sizes="192x192" href="/assets/icons/icon-192.png">
<link rel="apple-touch-icon" sizes="180x180" href="/assets/icons/icon-180.png">
<link rel="preload" as="font" type="font/woff2" href="/assets/fonts/Inter-Regular.woff2" crossorigin>
<link rel="preload" as="font" type="font/woff2" href="/assets/fonts/Inter-SemiBold.woff2" crossorigin>
<link rel="preload" as="font" type="font/woff2" href="/assets/fonts/JetBrainsMono-Regular.woff2" crossorigin>
<link rel="stylesheet" href="/style.css?v=20261204v150">
<link rel="stylesheet" href="/assets/css/tailwind.css?v=20261204v150">
<script>
(function(){
  try {
    var t = localStorage.getItem('oryvex-site-theme') || 'dark';
    if (t === 'light') document.documentElement.setAttribute('data-theme', 'light');
  } catch (e) {}
})();
</script>
<style>
  .myip-main { max-width: 960px; margin: 0 auto; padding: 7.5rem 1.25rem 5rem; width: 100%; }
  .myip-hero {
    background: var(--surface);
    border: 1px solid var(--line);
    border-radius: 22px;
    padding: 2rem;
    position: relative;
    overflow: hidden;
  }
  .myip-hero::before {
    content: "";
    position: absolute;
    top: 0; left: 0; right: 0;
    height: 2px;
    background: linear-gradient(90deg, transparent, var(--accent-hover), transparent);
  }
  .myip-ip {
    font-family: var(--font-mono);
    font-size: clamp(1.9rem, 4.6vw, 3.1rem);
    font-weight: 700;
    letter-spacing: -0.03em;
    line-height: 1.1;
    word-break: break-all;
    color: var(--text);
  }
  .myip-flag-box {
    width: 56px; height: 40px;
    border-radius: 10px;
    overflow: hidden;
    border: 1px solid var(--line);
    background: var(--surface-2);
    display: flex; align-items: center; justify-content: center;
    flex-shrink: 0;
  }
  .myip-flag-box img { width: 100%; height: 100%; object-fit: cover; display: block; }
  .myip-meta-card {
    background: var(--surface);
    border: 1px solid var(--line);
    border-radius: 18px;
    padding: 1.15rem 1.25rem;
    display: flex;
    flex-direction: column;
    justify-content: center;
    min-width: 0;
  }
  .myip-drawer {
    position: fixed; inset: 0; z-index: 80;
    background: rgba(4, 7, 15, 0.72);
    backdrop-filter: blur(8px);
    display: none; align-items: flex-start; justify-content: flex-end;
    padding: 1rem;
  }
  .myip-drawer.open { display: flex; }
  .myip-drawer-panel {
    width: min(300px, 100%);
    background: var(--surface);
    border: 1px solid var(--line);
    border-radius: 20px;
    padding: 1.15rem;
  }
  .myip-map-card {
    margin-top: 1.15rem;
    background: var(--surface);
    border: 1px solid var(--line);
    border-radius: 20px;
    overflow: hidden;
  }
  .myip-map-wrap {
    position: relative;
    width: 100%;
    height: 310px;
    background: #060a12;
    overflow: hidden;
  }
  .myip-map-canvas {
    width: 100%;
    height: 100%;
    display: block;
  }
  .myip-map-controls {
    position: absolute;
    top: 12px;
    right: 12px;
    display: flex;
    flex-direction: column;
    gap: 6px;
    z-index: 4;
  }
  .myip-map-btn {
    width: 32px;
    height: 32px;
    border-radius: 10px;
    border: 1px solid var(--line);
    background: rgba(11, 15, 23, 0.88);
    color: var(--text);
    font-size: 15px;
    font-weight: 700;
    cursor: pointer;
    display: flex;
    align-items: center;
    justify-content: center;
    backdrop-filter: blur(8px);
    transition: border-color .15s, color .15s;
  }
  .myip-map-btn:hover { border-color: var(--accent-hover); color: var(--accent-hover); }
  .myip-map-badge {
    position: absolute;
    left: 12px;
    bottom: 12px;
    z-index: 4;
    display: inline-flex;
    align-items: center;
    gap: 8px;
    padding: 6px 12px;
    border-radius: 999px;
    border: 1px solid var(--line);
    background: rgba(11, 15, 23, 0.90);
    backdrop-filter: blur(10px);
    font-size: 12px;
    font-weight: 600;
    color: var(--text);
  }
  .myip-map-badge img {
    width: 18px;
    height: 13px;
    border-radius: 3px;
    object-fit: cover;
    display: block;
  }
  .skeleton { opacity: 0.45; }
</style>
</head>
<body class="bg-bg text-main min-h-screen flex flex-col">

<!-- Exact Main-Page Floating Header -->
<header class="ox-floating-nav">
  <div class="w-full flex items-center justify-between gap-3">
    <div class="flex items-center gap-2.5 min-w-0">
      <a href="https://oryvex.top/" class="whitespace-nowrap shrink-0 inline-flex items-center gap-2.5 font-extrabold text-base tracking-tight text-main">
        <img width="30" height="30" class="rounded-xl shrink-0" src="/assets/icons/icon-256.png" alt="OryvexVPN">
        <span>OryvexVPN</span>
      </a>
    </div>

    <nav aria-label="Primary Navigation" class="ox-nav-pills">
      <a href="https://oryvex.top/" class="ox-nav-link">Home</a>
      <a href="https://oryvex.top/downloads" class="ox-nav-link">Downloads</a>
      <a href="https://oryvex.top/protocols" class="ox-nav-link">Protocols</a>
      <a href="https://oryvex.top/locations" class="ox-nav-link">Locations</a>
      <a href="https://oryvex.top/bypass" class="ox-nav-link">Bypass List</a>
      <a href="https://oryvex.top/changelog" class="ox-nav-link">Changelog</a>
      <a href="https://myip.oryvex.top" aria-current="page" class="ox-nav-link is-active">MyIP</a>
    </nav>

    <div class="flex items-center gap-2 shrink-0">
      <a href="https://oryvex.top/status" id="header-status-pill" aria-label="System Status" class="whitespace-nowrap shrink-0 inline-flex items-center gap-2 h-9 px-3 rounded-full border border-line bg-surface hover:border-accent text-xs font-semibold text-main transition">
        <span data-sdot class="ox-dot-live"></span>
        <span data-stxt class="hidden sm:inline">Operational</span>
      </a>
      <a href="https://oryvex.top/downloads" class="whitespace-nowrap shrink-0 hidden sm:inline-flex items-center justify-center gap-1.5 h-9 px-4 rounded-full bg-accent hover:bg-accent-hover text-white text-xs font-semibold transition">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>
        <span>Download</span>
      </a>
      <button type="button" id="menu-btn" aria-label="Open navigation menu" aria-expanded="false" class="lg:hidden inline-flex items-center justify-center w-9 h-9 rounded-full border border-line bg-surface text-main">
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><line x1="4" y1="7" x2="20" y2="7"/><line x1="4" y1="12" x2="20" y2="12"/><line x1="4" y1="17" x2="20" y2="17"/></svg>
      </button>
    </div>
  </div>
</header>

<!-- Mobile Drawer -->
<div id="mobile-drawer" class="myip-drawer" aria-hidden="true">
  <div class="myip-drawer-panel">
    <div class="flex items-center justify-between mb-3">
      <span class="font-bold text-sm text-main">Navigation</span>
      <button type="button" id="drawer-close" class="w-8 h-8 rounded-full border border-line bg-surface-2 text-main inline-flex items-center justify-center">✕</button>
    </div>
    <nav class="flex flex-col gap-1">
      <a href="https://oryvex.top/" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Home</a>
      <a href="https://oryvex.top/downloads" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Downloads</a>
      <a href="https://oryvex.top/protocols" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Protocols</a>
      <a href="https://oryvex.top/locations" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Locations</a>
      <a href="https://oryvex.top/bypass" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Bypass List</a>
      <a href="https://oryvex.top/changelog" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Changelog</a>
      <a href="https://myip.oryvex.top" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold bg-accent-wash text-accent border border-accent">MyIP</a>
      <a href="https://oryvex.top/status" class="flex items-center h-10 px-4 rounded-full text-sm font-semibold text-main hover:bg-surface-2">Status</a>
    </nav>
  </div>
</div>

<!-- Main MyIP Content -->
<main class="myip-main flex-1">
  <div class="inline-flex items-center gap-2 px-3.5 py-1.5 rounded-full border border-line bg-surface text-xs font-semibold text-muted mb-5">
    <span class="ox-dot-live"></span>
    <span>OryvexVPN Live IP &amp; Location</span>
  </div>

  <section class="myip-hero">
    <div class="flex items-center justify-between gap-3 flex-wrap">
      <span class="text-xs font-bold uppercase tracking-wider text-muted">Your Public IP Address</span>
      <span id="ip-ver" class="px-3 py-1 rounded-full border border-accent bg-accent-wash font-mono text-xs font-semibold text-accent">IPv4</span>
    </div>

    <div id="ip-val" class="myip-ip skeleton mt-3 mb-6">Loading...</div>

    <div class="flex flex-wrap items-center gap-2.5">
      <button id="copyBtn" type="button" class="inline-flex items-center justify-center gap-2 h-10 px-5 rounded-full bg-accent hover:bg-accent-hover text-white text-xs font-semibold transition cursor-pointer">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>
        <span>Copy IP</span>
      </button>
      <button id="refreshBtn" type="button" class="inline-flex items-center justify-center gap-2 h-10 px-4 rounded-full border border-line bg-surface-2 hover:border-accent text-main text-xs font-semibold transition cursor-pointer">
        <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>
        <span>Refresh</span>
      </button>
      <a href="/api" target="_blank" rel="noopener" class="inline-flex items-center justify-center h-10 px-4 rounded-full border border-line bg-surface-2 hover:border-accent text-muted hover:text-main font-mono text-xs font-semibold transition">JSON API</a>
    </div>
  </section>

  <!-- Country & City Cards -->
  <section class="grid grid-cols-1 sm:grid-cols-2 gap-4 mt-5">
    <div class="ox-bento-card flex items-center gap-4 p-5 rounded-2xl border border-line bg-surface">
      <div id="flag-box" class="myip-flag-box">
        <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" class="text-muted"><circle cx="12" cy="12" r="10"/><path d="M2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"/></svg>
      </div>
      <div class="min-w-0">
        <div class="text-xs font-bold uppercase tracking-wider text-muted">Country</div>
        <div id="country-val" class="text-xl font-bold text-main truncate mt-0.5">—</div>
        <div id="country-code" class="font-mono text-xs text-muted mt-0.5">—</div>
      </div>
    </div>

    <div class="ox-bento-card flex items-center gap-4 p-5 rounded-2xl border border-line bg-surface">
      <div class="w-12 h-12 rounded-xl border border-accent bg-accent-wash text-accent flex items-center justify-center shrink-0">
        <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/></svg>
      </div>
      <div class="min-w-0">
        <div class="text-xs font-bold uppercase tracking-wider text-muted">City</div>
        <div id="city-val" class="text-xl font-bold text-main truncate mt-0.5">—</div>
        <div id="region-val" class="text-xs text-muted truncate mt-0.5">—</div>
      </div>
    </div>
  </section>

  <!-- Clean Location Details Cards (Timezone, Coordinates, Edge Node — No ISP) -->
  <section class="grid grid-cols-1 sm:grid-cols-3 gap-4 mt-4">
    <div class="myip-meta-card">
      <div class="text-xs font-bold uppercase tracking-wider text-muted">Timezone</div>
      <div id="tz-val" class="font-mono text-sm font-semibold text-main mt-1.5 truncate">—</div>
    </div>
    <div class="myip-meta-card">
      <div class="text-xs font-bold uppercase tracking-wider text-muted">Coordinates</div>
      <div id="coords-val" class="font-mono text-sm font-semibold text-main mt-1.5 truncate">—</div>
    </div>
    <div class="myip-meta-card">
      <div class="text-xs font-bold uppercase tracking-wider text-muted">Edge Node</div>
      <div id="colo-val" class="font-mono text-sm font-semibold text-main mt-1.5 truncate">—</div>
    </div>
  </section>

  <!-- Live Dark Map -->
  <section class="myip-map-card">
    <div class="flex items-center justify-between px-5 py-3.5 border-b border-line bg-surface-2">
      <div class="flex items-center gap-2 text-xs font-bold uppercase tracking-wider text-muted">
        <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" class="text-accent"><polygon points="3 6 9 3 15 6 21 3 21 18 15 21 9 18 3 21"/><line x1="9" y1="3" x2="9" y2="18"/><line x1="15" y1="6" x2="15" y2="21"/></svg>
        <span>Live Location Map</span>
      </div>
      <span id="map-zoom-lbl" class="font-mono text-xs text-muted">Zoom 9</span>
    </div>
    <div class="myip-map-wrap">
      <canvas id="myip-map-canvas" class="myip-map-canvas"></canvas>
      <div class="myip-map-controls">
        <button type="button" id="map-zoom-in" class="myip-map-btn" aria-label="Zoom in">+</button>
        <button type="button" id="map-zoom-out" class="myip-map-btn" aria-label="Zoom out">−</button>
      </div>
      <div id="map-badge" class="myip-map-badge">
        <span class="ox-dot-live"></span>
        <span>Locating on map…</span>
      </div>
    </div>
  </section>
</main>

<!-- Exact Main-Page Footer -->
<footer class="border-t border-line bg-surface mt-auto">
  <div class="max-w-6xl mx-auto px-4 sm:px-6 py-14">
    <div class="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-4 gap-8 pb-10 border-b border-line">
      <div>
        <a href="https://oryvex.top/" class="inline-flex items-center gap-2.5 font-extrabold text-base text-main">
          <img width="28" height="28" class="rounded-xl" src="/assets/icons/icon-256.png" alt="OryvexVPN">
          <span>OryvexVPN</span>
        </a>
        <p class="text-xs text-muted mt-3 leading-relaxed">Private multi-route VPN for Windows 10/11 and Android 7.0+.</p>
        <div class="flex flex-wrap gap-1.5 mt-4">
          <span class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted">Windows x64</span>
          <span class="px-2.5 py-1 rounded-full border border-line bg-surface-2 font-mono text-xs text-muted">Android 7.0+</span>
        </div>
      </div>
      <div>
        <div class="text-xs font-bold uppercase tracking-wider text-soft mb-3">Platform</div>
        <ul class="space-y-2 text-sm text-muted">
          <li><a href="https://oryvex.top/" class="hover:text-main transition">Home</a></li>
          <li><a href="https://oryvex.top/downloads" class="hover:text-main transition">Downloads</a></li>
          <li><a href="https://oryvex.top/protocols" class="hover:text-main transition">Protocols</a></li>
          <li><a href="https://oryvex.top/locations" class="hover:text-main transition">Locations</a></li>
        </ul>
      </div>
      <div>
        <div class="text-xs font-bold uppercase tracking-wider text-soft mb-3">Resources</div>
        <ul class="space-y-2 text-sm text-muted">
          <li><a href="https://oryvex.top/bypass" class="hover:text-main transition">Bypass List</a></li>
          <li><a href="https://oryvex.top/changelog" class="hover:text-main transition">Changelog</a></li>
          <li><a href="https://myip.oryvex.top" class="text-accent font-semibold transition">MyIP</a></li>
          <li><a href="https://oryvex.top/status" class="hover:text-main transition">Status</a></li>
          <li><a href="https://oryvex.top/privacy" class="hover:text-main transition">Privacy Policy</a></li>
        </ul>
      </div>
      <div>
        <div class="text-xs font-bold uppercase tracking-wider text-soft mb-3">Direct Builds</div>
        <ul class="space-y-2 text-sm text-muted">
          <li><a href="https://oryvex.top/download/latest/windows-installer" class="hover:text-main transition">Windows Installer (.exe)</a></li>
          <li><a href="https://oryvex.top/download/latest/windows-portable" class="hover:text-main transition">Windows Portable (.zip)</a></li>
          <li><a href="https://oryvex.top/download/latest/android-arm64" class="hover:text-main transition">Android ARM64 (.apk)</a></li>
          <li><a href="https://oryvex.top/download/latest/android-universal" class="hover:text-main transition">Android Universal (.apk)</a></li>
        </ul>
      </div>
    </div>
    <div class="pt-6 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
      <span class="font-mono text-xs text-muted">OryvexVPN · Created by <strong class="text-main">Muvixo</strong></span>
      <div class="flex flex-wrap items-center gap-3">
        <a href="https://myip.oryvex.top" class="inline-flex items-center gap-2 h-9 px-3.5 rounded-full border border-accent bg-accent-wash text-xs font-semibold text-accent transition">MyIP</a>
        <a href="https://oryvex.top/status" id="footer-status-pill" class="inline-flex items-center gap-2 h-9 px-3.5 rounded-full border border-line bg-surface-2 text-xs font-semibold text-main hover:border-accent transition">
          <span data-sdot class="ox-dot-live"></span>
          <span data-stxt>All systems operational</span>
        </a>
        <a href="https://oryvex.top/downloads" class="inline-flex items-center justify-center gap-2 h-9 px-4 rounded-full bg-accent hover:bg-accent-hover text-white text-xs font-semibold transition">
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg>
          <span>Get OryvexVPN</span>
        </a>
      </div>
    </div>
  </div>
</footer>

<script>
var currentIP = '';

var menuBtn = document.getElementById('menu-btn');
var drawer = document.getElementById('mobile-drawer');
var drawerClose = document.getElementById('drawer-close');
if (menuBtn && drawer) {
  menuBtn.addEventListener('click', function() { drawer.classList.add('open'); });
}
if (drawerClose && drawer) {
  drawerClose.addEventListener('click', function() { drawer.classList.remove('open'); });
}
if (drawer) {
  drawer.addEventListener('click', function(e) { if (e.target === drawer) drawer.classList.remove('open'); });
}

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
      document.getElementById('country-val').textContent = d.country_name || (cc ? cc.toUpperCase() : 'Unknown');
      document.getElementById('country-code').textContent = cc ? cc.toUpperCase() : '—';

      var flagBox = document.getElementById('flag-box');
      if (cc && /^[a-z]{2}$/.test(cc) && cc !== 't1' && cc !== 'xx') {
        var img = new Image();
        img.src = '/assets/flags/' + cc + '.png';
        img.alt = (d.country_name || cc.toUpperCase()) + ' flag';
        img.onload = function() { flagBox.innerHTML = ''; flagBox.appendChild(img); };
      }

      document.getElementById('city-val').textContent = d.city || 'Unknown';
      document.getElementById('region-val').textContent = d.region || (d.timezone || '—');
      document.getElementById('tz-val').textContent = d.timezone || '—';
      document.getElementById('coords-val').textContent =
        (d.latitude != null && d.longitude != null) ? (d.latitude + ', ' + d.longitude) : '—';
      document.getElementById('colo-val').textContent = d.colo || '—';
      try { updateMapLocation(d.latitude, d.longitude, d.city, d.country_name || d.country_code, cc); } catch (e) {}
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
    if (span) {
      span.textContent = 'Copied!';
      setTimeout(function() { span.textContent = 'Copy IP'; }, 1600);
    }
  });
});

document.getElementById('refreshBtn').addEventListener('click', function() { loadIP(); });

var mapState = { lat: null, lon: null, zoom: 9, city: '', country: '', cc: '' };
var tileCache = {};

function lon2tile(lon, z) { return ((lon + 180) / 360) * Math.pow(2, z); }
function lat2tile(lat, z) {
  var rad = (lat * Math.PI) / 180;
  return ((1 - Math.log(Math.tan(rad) + 1 / Math.cos(rad)) / Math.PI) / 2) * Math.pow(2, z);
}

function drawMap() {
  var canvas = document.getElementById('myip-map-canvas');
  if (!canvas || mapState.lat == null || mapState.lon == null) return;
  var rect = canvas.getBoundingClientRect();
  var dpr = Math.min(window.devicePixelRatio || 1, 2);
  var w = Math.max(300, Math.round(rect.width));
  var h = Math.max(220, Math.round(rect.height));
  if (canvas.width !== w * dpr || canvas.height !== h * dpr) {
    canvas.width = w * dpr;
    canvas.height = h * dpr;
  }
  var ctx = canvas.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);

  ctx.fillStyle = '#060a12';
  ctx.fillRect(0, 0, w, h);
  ctx.strokeStyle = 'rgba(37, 99, 235, 0.08)';
  ctx.lineWidth = 1;
  for (var gx = 0; gx < w; gx += 36) { ctx.beginPath(); ctx.moveTo(gx, 0); ctx.lineTo(gx, h); ctx.stroke(); }
  for (var gy = 0; gy < h; gy += 36) { ctx.beginPath(); ctx.moveTo(0, gy); ctx.lineTo(w, gy); ctx.stroke(); }

  var z = mapState.zoom;
  var n = Math.pow(2, z);
  var cx = lon2tile(mapState.lon, z);
  var cy = lat2tile(mapState.lat, z);
  var tileSize = 256;
  var tilesX = Math.ceil(w / tileSize / 2) + 1;
  var tilesY = Math.ceil(h / tileSize / 2) + 1;

  for (var dx = -tilesX; dx <= tilesX; dx++) {
    for (var dy = -tilesY; dy <= tilesY; dy++) {
      var tx = Math.floor(cx) + dx;
      var ty = Math.floor(cy) + dy;
      if (ty < 0 || ty >= n) continue;
      var wrappedX = ((tx % n) + n) % n;
      var drawX = Math.round(w / 2 + (tx - cx) * tileSize);
      var drawY = Math.round(h / 2 + (ty - cy) * tileSize);
      var key = z + '/' + wrappedX + '/' + ty;
      var img = tileCache[key];
      if (!img) {
        img = new Image();
        var sub = Math.abs(wrappedX + ty) % 4;
        var osmUrl = 'https://tile.openstreetmap.org/' + z + '/' + wrappedX + '/' + ty + '.png';
        img.onerror = function() {
          if (!this._fallback) {
            this._fallback = true;
            this.src = osmUrl;
          }
        };
        img.onload = function() { drawMap(); };
        img.src = 'https://mt' + sub + '.google.com/vt/lyrs=m&x=' + wrappedX + '&y=' + ty + '&z=' + z + '&hl=en';
        tileCache[key] = img;
      }
      if (img.complete && img.naturalWidth > 0) {
        ctx.save();
        ctx.filter = 'invert(94%) hue-rotate(185deg) brightness(84%) contrast(108%) saturate(85%)';
        ctx.drawImage(img, drawX, drawY, tileSize, tileSize);
        ctx.restore();
      }
    }
  }

  var px = w / 2;
  var py = h / 2;
  var glow = ctx.createRadialGradient(px, py, 2, px, py, 34);
  glow.addColorStop(0, 'rgba(59, 130, 246, 0.45)');
  glow.addColorStop(1, 'rgba(59, 130, 246, 0)');
  ctx.fillStyle = glow;
  ctx.beginPath();
  ctx.arc(px, py, 34, 0, Math.PI * 2);
  ctx.fill();

  ctx.beginPath();
  ctx.arc(px, py, 10, 0, Math.PI * 2);
  ctx.fillStyle = 'rgba(37, 99, 235, 0.28)';
  ctx.fill();
  ctx.lineWidth = 2;
  ctx.strokeStyle = '#60a5fa';
  ctx.stroke();

  ctx.beginPath();
  ctx.arc(px, py, 5, 0, Math.PI * 2);
  ctx.fillStyle = '#3b82f6';
  ctx.fill();
  ctx.lineWidth = 1.5;
  ctx.strokeStyle = '#ffffff';
  ctx.stroke();
}

function updateMapLocation(lat, lon, city, country, cc) {
  if (lat == null || lon == null || isNaN(lat) || isNaN(lon)) return;
  mapState.lat = Number(lat);
  mapState.lon = Number(lon);
  mapState.city = city || '';
  mapState.country = country || '';
  mapState.cc = cc || '';

  var lbl = [mapState.city, mapState.country].filter(Boolean).join(', ') || 'Location';
  var badge = document.getElementById('map-badge');
  if (badge) {
    var flagHtml = (cc && /^[a-z]{2}$/.test(cc) && cc !== 't1' && cc !== 'xx') ? '<img src="/assets/flags/' + cc + '.png" alt="">' : '<span class="ox-dot-live"></span>';
    badge.innerHTML = flagHtml + '<span>' + lbl + '</span><span class="font-mono text-muted">(' + mapState.lat.toFixed(2) + ', ' + mapState.lon.toFixed(2) + ')</span>';
  }
  var zl = document.getElementById('map-zoom-lbl');
  if (zl) zl.textContent = 'Zoom ' + mapState.zoom;
  drawMap();
}

var zin = document.getElementById('map-zoom-in');
var zout = document.getElementById('map-zoom-out');
if (zin) zin.addEventListener('click', function() {
  mapState.zoom = Math.min(13, mapState.zoom + 1);
  var zl = document.getElementById('map-zoom-lbl');
  if (zl) zl.textContent = 'Zoom ' + mapState.zoom;
  drawMap();
});
if (zout) zout.addEventListener('click', function() {
  mapState.zoom = Math.max(3, mapState.zoom - 1);
  var zl = document.getElementById('map-zoom-lbl');
  if (zl) zl.textContent = 'Zoom ' + mapState.zoom;
  drawMap();
});
window.addEventListener('resize', drawMap);

loadIP();
</script>
</body>
</html>`;
}
