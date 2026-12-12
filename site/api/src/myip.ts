// ============================================================================
// ORYVEX MYIP — Minimal IP, Country & City Edge Service (oryvex.top/myip)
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

const US_REGIONS = new Set([
  'Alabama','Alaska','Arizona','Arkansas','California','Colorado','Connecticut','Delaware',
  'Florida','Georgia','Hawaii','Idaho','Illinois','Indiana','Iowa','Kansas','Kentucky',
  'Louisiana','Maine','Maryland','Massachusetts','Michigan','Minnesota','Mississippi',
  'Missouri','Montana','Nebraska','Nevada','New Hampshire','New Jersey','New Mexico',
  'New York','North Carolina','North Dakota','Ohio','Oklahoma','Oregon','Pennsylvania',
  'Rhode Island','South Carolina','South Dakota','Tennessee','Texas','Utah','Vermont',
  'Virginia','Washington','West Virginia','Wisconsin','Wyoming','District of Columbia',
]);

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
  const rawCountry = String(cf.country || request.headers.get('CF-IPCountry') || '').trim().toUpperCase();
  let city = String(cf.city || '').trim();
  let region = String(cf.region || '').trim();
  let latitude = cf.latitude != null ? parseFloat(String(cf.latitude)) : null;
  let longitude = cf.longitude != null ? parseFloat(String(cf.longitude)) : null;
  let timezone = String(cf.timezone || '').trim();
  const colo = String(cf.colo || '').trim().toUpperCase();

  let countryCode = isRealIsoCountry(rawCountry) ? rawCountry : '';

  // When Cloudflare tags a Tor/Towix exit as T1 (or XX), resolve the real ISO country code
  // 100% locally from Cloudflare's own timezone, region, and edge colo (zero external APIs).
  if (!countryCode && timezone && TZ_TO_COUNTRY[timezone]) {
    countryCode = TZ_TO_COUNTRY[timezone];
  }
  if (!countryCode && region && US_REGIONS.has(region)) {
    countryCode = 'US';
  }
  if (!countryCode && colo && COLO_TO_COUNTRY[colo]) {
    countryCode = COLO_TO_COUNTRY[colo];
  }

  const countryName = getCountryName(countryCode);

  const isp = String(cf.asOrganization || '').trim();
  const asn = cf.asn ?? null;
  const httpProtocol = String(cf.httpProtocol || '').trim();
  const tlsVersion = String(cf.tlsVersion || '').trim();
  return myipJson({
    ok: true,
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
    isp,
    asOrganization: isp,
    asn,
    httpProtocol,
    tlsVersion,
    isTor: rawCountry === 'T1',
  });
}

export async function handleMyIpRequest(request: Request, env: Env): Promise<Response> {
  const url = new URL(request.url);
  const rawPath = url.pathname.replace(/\/+$/, '') || '/';
  const path =
    rawPath === '/myip'
      ? '/'
      : rawPath.startsWith('/myip/')
        ? rawPath.slice('/myip'.length)
        : rawPath;

  if (
    rawPath.startsWith('/assets/') ||
    rawPath === '/favicon.ico' ||
    rawPath === '/site.webmanifest' ||
    rawPath === '/theme-init.js' ||
    rawPath === '/style.css'
  ) {
    if (env.ASSETS) return env.ASSETS.fetch(request);
  }

  if (path === '/api' || path === '/api/ip' || path === '/api/geo' || path === '/json') {
    return handleSelfAPI(request);
  }

  if (path === '/' || path === '/dashboard') {
    if (env.ASSETS) {
      const tplUrl = new URL(request.url);
      tplUrl.pathname = '/myip/index.html';
      const tplRes = await env.ASSETS.fetch(new Request(tplUrl.toString(), { method: 'GET' }));
      if (tplRes.ok) {
        const h = new Headers(tplRes.headers);
        h.set('Content-Type', 'text/html; charset=utf-8');
        h.set('Cache-Control', 'no-store, no-cache, must-revalidate');
        h.set('Content-Security-Policy', "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; font-src 'self'; connect-src 'self' https://cdn.jsdelivr.net https://raw.githubusercontent.com https://api.github.com https://ipwho.is https://api.ipify.org; frame-ancestors 'none'; base-uri 'none'; form-action 'self'; object-src 'none'");
        h.set('Strict-Transport-Security', 'max-age=31536000; includeSubDomains');
        h.set('X-Content-Type-Options', 'nosniff');
        return new Response(tplRes.body, { status: 200, headers: h });
      }
    }
    return new Response('MyIP template unavailable', { status: 503, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
  }

  if (!path.startsWith('/api') && env.ASSETS) {
    const res404 = await env.ASSETS.fetch(new Request(new URL('/404.html', request.url)));
    if (res404.ok) {
      return new Response(res404.body, { status: 404, headers: { 'Content-Type': 'text/html; charset=UTF-8' } });
    }
  }
  return myipJson({ status: 'error', message: 'Endpoint not found' }, 404);
}
