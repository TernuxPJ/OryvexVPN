/**
 * OryvexVPN Personal VPNGate Relay Worker (v3.0.0)
 * ================================================
 * Deploy to Cloudflare Workers for a private, censorship-resistant VPNGate directory
 * & OpenVPN profile relay. Paste your *.workers.dev URL into OryvexVPN -> VPNGate -> Relay.
 *
 * Endpoints:
 *   GET /api/vpngate/nodes (?cc=jp)
 *   GET /api/vpngate/ovpn?ip=<ip> (&format=json)
 *   GET /api/vpngate/live
 */

const NODES_SOURCES = [
  'https://oryvex.top/api/vpngate/nodes',
  'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-nodes.json',
  'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-nodes.json',
];

const OVPN_SOURCES = [
  'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-ovpn.json',
  'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-ovpn.json',
];

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Accept',
};

async function fetchFirstJson(urls) {
  for (const u of urls) {
    try {
      const res = await fetch(u, {
        headers: { 'User-Agent': 'OryvexVPN-PersonalRelay/3.0', Accept: 'application/json' },
        cf: { cacheTtl: 300, cacheEverything: true },
      });
      if (res.ok) {
        const txt = await res.text();
        if (txt.trim().startsWith('{')) return txt;
      }
    } catch (_) {}
  }
  return null;
}

export default {
  async fetch(request) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS });
    }
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, '') || '/';

    if (path === '/' || path === '/health') {
      return new Response(
        JSON.stringify({ ok: true, service: 'oryvex-vpngate-relay', version: '3.0.0' }),
        { headers: { 'Content-Type': 'application/json', ...CORS } },
      );
    }

    if (path === '/api/vpngate/nodes' || path === '/nodes') {
      const raw = await fetchFirstJson(NODES_SOURCES);
      if (!raw) {
        return new Response(JSON.stringify({ error: 'vpngate_nodes_unavailable' }), {
          status: 502,
          headers: { 'Content-Type': 'application/json', ...CORS },
        });
      }
      const cc = (url.searchParams.get('cc') || '').trim().toLowerCase();
      if (cc.length === 2) {
        try {
          const parsed = JSON.parse(raw);
          const filtered = (parsed.countries || []).filter((c) => (c.code || '').toLowerCase() === cc);
          return new Response(JSON.stringify({ ...parsed, countries: filtered }), {
            headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'public, max-age=300', ...CORS },
          });
        } catch (_) {}
      }
      return new Response(raw, {
        headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'public, max-age=300', ...CORS },
      });
    }

    if (path === '/api/vpngate/ovpn' || path === '/ovpn') {
      const ip = (url.searchParams.get('ip') || '').trim();
      if (!ip) {
        return new Response(JSON.stringify({ error: 'missing_ip' }), {
          status: 400,
          headers: { 'Content-Type': 'application/json', ...CORS },
        });
      }
      // Try oryvex.top direct first
      try {
        const direct = await fetch(`https://oryvex.top/api/vpngate/ovpn?ip=${encodeURIComponent(ip)}`, {
          headers: { 'User-Agent': 'OryvexVPN-PersonalRelay/3.0' },
          cf: { cacheTtl: 300, cacheEverything: true },
        });
        if (direct.ok) {
          const body = await direct.text();
          if (body.includes('remote ')) {
            return new Response(body, {
              headers: { 'Content-Type': 'application/x-openvpn-profile; charset=utf-8', ...CORS },
            });
          }
        }
      } catch (_) {}

      const raw = await fetchFirstJson(OVPN_SOURCES);
      if (!raw) {
        return new Response(JSON.stringify({ error: 'vpngate_ovpn_unavailable' }), {
          status: 502,
          headers: { 'Content-Type': 'application/json', ...CORS },
        });
      }
      try {
        const parsed = JSON.parse(raw);
        const entry = parsed.nodes && parsed.nodes[ip];
        if (!entry || !entry.ovpn_b64) {
          return new Response(JSON.stringify({ error: 'node_not_found', ip }), {
            status: 404,
            headers: { 'Content-Type': 'application/json', ...CORS },
          });
        }
        const decoded = atob(entry.ovpn_b64);
        if (url.searchParams.get('format') === 'json') {
          return new Response(JSON.stringify({ ip, ...entry, ovpn: decoded }), {
            headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS },
          });
        }
        return new Response(decoded, {
          headers: { 'Content-Type': 'application/x-openvpn-profile; charset=utf-8', ...CORS },
        });
      } catch (_) {
        return new Response(JSON.stringify({ error: 'decode_failed' }), {
          status: 500,
          headers: { 'Content-Type': 'application/json', ...CORS },
        });
      }
    }

    if (path === '/api/vpngate/live' || path === '/live') {
      try {
        const res = await fetch('https://www.vpngate.net/api/iphone/', {
          headers: { 'User-Agent': 'OryvexVPN-PersonalRelay/3.0' },
          cf: { cacheTtl: 300, cacheEverything: true },
        });
        return new Response(await res.text(), {
          status: res.status,
          headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'public, max-age=300', ...CORS },
        });
      } catch (_) {
        return new Response('vpngate_live_unavailable', { status: 502, headers: CORS });
      }
    }

    return new Response(JSON.stringify({ error: 'not_found' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json', ...CORS },
    });
  },
};
