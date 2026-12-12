// Auto-generated from oryvex-relay/worker.js — OryvexVPN Relay (Unified Cloudflare Worker).
// Completely independent from Fox Relay.
const String kOryvexRelayWorkerSource = r'''
// ============================================================================
// OryvexVPN Relay — Unified Personal Cloudflare Worker (v2.0)
// Created by Muvixo · Single optional relay for ALL OryvexVPN routes:
//   - Fox control-plane relay (Mozilla/Firefox account & VPN APIs)
//   - Towix (Tor) bridge / Snowflake / moat relay
//   - Astral (Aether + Psiphon) ECH DoH (/dns-query) & server-list relay
//   - OryvexVPN Mirror & Network Config fallback relay
// Zero logging, zero external fonts/assets, secret-protected.
// ============================================================================

const ALLOWED_HOST_SUFFIXES = [
  // Fox / Mozilla control-plane
  'firefox.com',
  'mozilla.org',
  'mozilla.net',
  'mozilla.com',
  // Towix / Tor / Snowflake
  'torproject.org',
  'bamsoftware.com',
  // Astral / Psiphon / DoH
  'psiphon3.com',
  'psiphon.ca',
  'cloudflare-dns.com',
  'dns.google',
  // OryvexVPN primary & public mirror
  'oryvex.top',
  ['raw', 'githubusercontent', 'com'].join('.'),
  ['cdn', 'jsdelivr', 'net'].join('.'),
  ['api', 'github', 'com'].join('.'),
  'github.com',
];

const HOP_BY_HOP_HEADERS = new Set([
  'connection',
  'keep-alive',
  'proxy-authenticate',
  'proxy-authorization',
  'te',
  'trailers',
  'transfer-encoding',
  'upgrade',
  'host',
  'cf-connecting-ip',
  'cf-ipcountry',
  'cf-ray',
  'cf-visitor',
  'x-forwarded-for',
  'x-forwarded-proto',
  'x-real-ip',
]);

function isAllowedHost(hostname) {
  const h = String(hostname || '').toLowerCase().trim();
  if (!h || h === 'localhost' || /^(\d{1,3}\.){3}\d{1,3}$/.test(h) || h.includes(':')) {
    return false;
  }
  return ALLOWED_HOST_SUFFIXES.some((s) => h === s || h.endsWith('.' + s));
}

function timingSafeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length || a.length === 0) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function statusPageHtml(configured) {
  const badge = configured
    ? '<span class="badge ok">Active · Ready</span>'
    : '<span class="badge warn">Missing SECRET env var</span>';
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>OryvexVPN Relay</title>
<style>
  :root { color-scheme: dark; }
  body {
    margin: 0; min-height: 100vh; display: grid; place-items: center;
    background: #06080C; color: #F0F4F8;
    font-family: ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
  }
  .card {
    width: min(460px, 90vw); padding: 28px; border-radius: 18px;
    background: #0F131A; border: 1px solid #1E293B;
  }
  h1 { margin: 0 0 8px; font-size: 20px; font-weight: 700; letter-spacing: -0.02em; }
  p { margin: 0 0 16px; font-size: 13.5px; line-height: 1.55; color: #94A3B8; }
  .badge {
    display: inline-block; padding: 5px 11px; border-radius: 999px;
    font-size: 12px; font-weight: 600; margin-bottom: 16px;
  }
  .ok { background: rgba(16,185,129,0.14); color: #34D399; border: 1px solid rgba(16,185,129,0.3); }
  .warn { background: rgba(245,158,11,0.14); color: #FBBF24; border: 1px solid rgba(245,158,11,0.3); }
  .routes { display: flex; flex-wrap: wrap; gap: 6px; margin-bottom: 18px; }
  .chip {
    font-size: 11.5px; padding: 4px 10px; border-radius: 8px;
    background: #141A24; border: 1px solid #243044; color: #CBD5E1;
  }
  .foot { font-size: 12px; color: #64748B; border-top: 1px solid #1E293B; padding-top: 12px; }
</style>
</head>
<body>
  <div class="card">
    ${badge}
    <h1>OryvexVPN Relay is Active</h1>
    <p>Unified personal Cloudflare Worker relay for OryvexVPN. Handles encrypted DoH (/dns-query), Astral, Towix, Fox, and Mirror fallback requests.</p>
    <div class="routes">
      <span class="chip">Astral ECH / DoH</span>
      <span class="chip">Towix Bridges</span>
      <span class="chip">Fox Control</span>
      <span class="chip">Mirror Sync</span>
    </div>
    <div class="foot">OryvexVPN Relay v2.0 · Created by Muvixo · Zero logs</div>
  </div>
</body>
</html>`;
}

async function handleDoh(request, url) {
  const upstream = new URL('https://cloudflare-dns.com/dns-query');
  if (url.search) upstream.search = url.search;
  const headers = new Headers();
  const accept = request.headers.get('accept') || 'application/dns-message';
  headers.set('accept', accept);
  const ct = request.headers.get('content-type');
  if (ct) headers.set('content-type', ct);

  const init = {
    method: request.method === 'POST' ? 'POST' : 'GET',
    headers,
    body: request.method === 'POST' ? await request.arrayBuffer() : undefined,
  };
  let res = await fetch(upstream.toString(), init);
  if (!res.ok) {
    const fallback = new URL('https://dns.google/dns-query');
    if (url.search) fallback.search = url.search;
    res = await fetch(fallback.toString(), init);
  }
  const outHeaders = new Headers(res.headers);
  outHeaders.set('x-oryvex-relay', '1');
  outHeaders.set('access-control-allow-origin', '*');
  return new Response(res.body, { status: res.status, headers: outHeaders });
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const configuredSecret = (env && typeof env.SECRET === 'string') ? env.SECRET.trim() : '';

    if (request.method === 'OPTIONS') {
      return new Response(null, {
        status: 204,
        headers: {
          'access-control-allow-origin': '*',
          'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS',
          'access-control-allow-headers': '*',
          'access-control-max-age': '86400',
        },
      });
    }

    // Encrypted DoH endpoint for Astral ECH & DNS lookups (no secret needed for standard RFC 8484 DoH)
    if (url.pathname === '/dns-query' || url.pathname === '/doh') {
      return handleDoh(request, url);
    }

    const reqSecret = (url.searchParams.get('secret') || request.headers.get('x-oryvex-secret') || '').trim();
    const targetParam = (url.searchParams.get('url') || '').trim();
    const isHealth = url.searchParams.get('health') === '1' || url.pathname === '/health';

    // Public status page on root
    if (!isHealth && !targetParam && (url.pathname === '/' || url.pathname === '')) {
      return new Response(statusPageHtml(configuredSecret.length >= 12), {
        status: 200,
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'cache-control': 'no-store',
          'x-oryvex-relay': '1',
        },
      });
    }

    if (configuredSecret.length < 12) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Relay SECRET is not configured on this Worker.' }),
        { status: 503, headers: { 'content-type': 'application/json; charset=utf-8' } },
      );
    }

    if (!timingSafeEqual(reqSecret, configuredSecret)) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Unauthorized' }),
        { status: 403, headers: { 'content-type': 'application/json; charset=utf-8' } },
      );
    }

    if (isHealth) {
      return new Response(
        JSON.stringify({
          relay: 'oryvexvpn-relay',
          version: 2,
          ready: true,
          routes: ['astral', 'towix', 'fox', 'mirror', 'doh'],
        }),
        {
          status: 200,
          headers: {
            'content-type': 'application/json; charset=utf-8',
            'cache-control': 'no-store',
            'x-oryvex-relay': '1',
          },
        },
      );
    }

    if (!targetParam) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Missing ?url= parameter' }),
        { status: 400, headers: { 'content-type': 'application/json; charset=utf-8' } },
      );
    }

    let targetUrl;
    try {
      targetUrl = new URL(targetParam);
    } catch {
      return new Response(
        JSON.stringify({ ok: false, error: 'Invalid target URL' }),
        { status: 400, headers: { 'content-type': 'application/json; charset=utf-8' } },
      );
    }

    if (targetUrl.protocol !== 'https:' || !isAllowedHost(targetUrl.hostname)) {
      return new Response(
        JSON.stringify({ ok: false, error: 'Target host not allowed by OryvexVPN Relay policy' }),
        { status: 403, headers: { 'content-type': 'application/json; charset=utf-8' } },
      );
    }

    const fwdHeaders = new Headers();
    for (const [k, v] of request.headers.entries()) {
      const lk = k.toLowerCase();
      if (HOP_BY_HOP_HEADERS.has(lk) || lk === 'x-oryvex-secret') continue;
      fwdHeaders.set(k, v);
    }

    const hasBody = request.method !== 'GET' && request.method !== 'HEAD';
    const upstreamRes = await fetch(targetUrl.toString(), {
      method: request.method,
      headers: fwdHeaders,
      body: hasBody ? request.body : undefined,
      redirect: 'follow',
    });

    const resHeaders = new Headers(upstreamRes.headers);
    resHeaders.set('x-oryvex-relay', '1');
    resHeaders.set('access-control-allow-origin', '*');
    return new Response(upstreamRes.body, {
      status: upstreamRes.status,
      statusText: upstreamRes.statusText,
      headers: resHeaders,
    });
  },
};
''';
