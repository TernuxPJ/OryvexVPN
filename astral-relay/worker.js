// OryvexVPN — Optional Astral Cloudflare Relay Worker
// Provides:
//   - GET  /?health=1          -> health check JSON ({"ready":true, ...})
//   - GET/POST /dns-query      -> DNS-over-HTTPS proxy (for --ech-dns when UDP/53 is blocked)
//   - GET  /ech-key            -> live cloudflare-ech.com HTTPS/SVCB ECH key lookup
//   - GET  /psiphon-servers    -> signed Astral/Psiphon server_list_compressed mirror
//   - ALL  /v0a*               -> Cloudflare WARP / MASQUE registration API relay

const ALLOWED_HOSTS = [
  "cloudflare-dns.com",
  "api.cloudflareclient.com",
  "s3.amazonaws.com",
  "github.com",
  "githubusercontent.com",
  "jsdelivr.net",
];

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Accept, Authorization",
};

const PSIPHON_LIST_URL =
  "https://s3.amazonaws.com/psiphon/web/mjr4-p23r-puwl/server_list_compressed";

function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let m = 0;
  for (let i = 0; i < b.length; i++) m |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return m === 0;
}

function checkSecret(url, env) {
  const secret = env && typeof env.SECRET === "string" ? env.SECRET : "";
  if (secret.length < 16) return true; // open mode when no SECRET binding is configured
  const supplied = url.searchParams.get("secret") || url.searchParams.get("key") || "";
  return safeEqual(supplied, secret);
}

const STATUS_HTML = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>OryvexVPN — Astral Relay</title>
<style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#080b11;color:#f3f6fb;font:15px/1.6 system-ui,-apple-system,Segoe UI,sans-serif}
.card{max-width:460px;padding:28px;border-radius:16px;background:#0f141e;border:1px solid #222b3d}
.badge{display:inline-block;padding:3px 10px;border-radius:999px;background:#0e2118;border:1px solid #1d4d35;color:#34d399;font-size:12px;font-weight:700}
h1{margin:12px 0 8px;font-size:20px}p{margin:0;color:#8f9cb3;font-size:14px}
</style>
</head>
<body><div class="card"><span class="badge">ACTIVE</span><h1>OryvexVPN Astral Relay</h1><p>Optional personal Cloudflare Worker relay for Astral ECH DoH, signed server list sync, and MASQUE edge bootstrap.</p></div></body>
</html>`;

export default {
  async fetch(request, env = {}) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    // Health check (?health=1 or /health)
    if (url.searchParams.get("health") === "1" || url.pathname === "/health") {
      if (!checkSecret(url, env)) {
        return new Response(JSON.stringify({ ready: false, error: "unauthorized" }), {
          status: 403,
          headers: { "Content-Type": "application/json; charset=utf-8", ...CORS_HEADERS },
        });
      }
      return new Response(
        JSON.stringify({
          ready: true,
          ok: true,
          service: "oryvex-astral-relay",
          version: "1.0.0",
          endpoints: ["/dns-query", "/ech-key", "/psiphon-servers"],
        }),
        {
          status: 200,
          headers: {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": "no-store",
            ...CORS_HEADERS,
          },
        }
      );
    }

    // Status page on bare GET /
    if (url.pathname === "/" && !url.searchParams.has("url") && request.method === "GET") {
      return new Response(STATUS_HTML, {
        status: 200,
        headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" },
      });
    }

    // DNS-over-HTTPS proxy (/dns-query) for Aether --ech-dns
    if (url.pathname === "/dns-query") {
      const upstream = new URL("https://cloudflare-dns.com/dns-query");
      upstream.search = url.search;
      upstream.searchParams.delete("secret");
      upstream.searchParams.delete("key");
      const fwdHeaders = new Headers();
      fwdHeaders.set("Accept", request.headers.get("Accept") || "application/dns-message");
      const ct = request.headers.get("Content-Type");
      if (ct) fwdHeaders.set("Content-Type", ct);
      const resp = await fetch(upstream.toString(), {
        method: request.method,
        headers: fwdHeaders,
        body: request.method === "POST" ? await request.arrayBuffer() : undefined,
      });
      const outHeaders = new Headers(resp.headers);
      for (const [k, v] of Object.entries(CORS_HEADERS)) outHeaders.set(k, v);
      return new Response(resp.body, { status: resp.status, headers: outHeaders });
    }

    // Live ECH key lookup (/ech-key)
    if (url.pathname === "/ech-key") {
      const domain = url.searchParams.get("domain") || "cloudflare-ech.com";
      const dohResp = await fetch(
        `https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(domain)}&type=HTTPS`,
        { headers: { Accept: "application/dns-json" } }
      );
      const data = await dohResp.json();
      const answers = Array.isArray(data.Answer) ? data.Answer : [];
      let ech = null;
      for (const ans of answers) {
        const m = String(ans.data || "").match(/ech=([A-Za-z0-9+/=]+)/);
        if (m) {
          ech = m[1];
          break;
        }
      }
      return new Response(JSON.stringify({ ok: Boolean(ech), domain, ech }), {
        status: ech ? 200 : 404,
        headers: { "Content-Type": "application/json; charset=utf-8", ...CORS_HEADERS },
      });
    }

    // Signed server list mirror (/psiphon-servers)
    if (url.pathname === "/psiphon-servers") {
      const resp = await fetch(PSIPHON_LIST_URL, {
        headers: { "User-Agent": "OryvexVPN-AstralRelay/1.0" },
      });
      return new Response(resp.body, {
        status: resp.status,
        headers: {
          "Content-Type": "application/octet-stream",
          "Cache-Control": "public, max-age=1800",
          ...CORS_HEADERS,
        },
      });
    }

    // WARP / MASQUE registration API relay (/v0a*)
    if (url.pathname.startsWith("/v0a")) {
      const target = new URL(`https://api.cloudflareclient.com${url.pathname}${url.search}`);
      const fwdHeaders = new Headers();
      for (const key of ["content-type", "authorization", "cf-client-version", "user-agent"]) {
        const val = request.headers.get(key);
        if (val) fwdHeaders.set(key, val);
      }
      const resp = await fetch(target.toString(), {
        method: request.method,
        headers: fwdHeaders,
        body: ["GET", "HEAD"].includes(request.method) ? undefined : await request.arrayBuffer(),
      });
      const outHeaders = new Headers(resp.headers);
      for (const [k, v] of Object.entries(CORS_HEADERS)) outHeaders.set(k, v);
      return new Response(resp.body, { status: resp.status, headers: outHeaders });
    }

    return new Response(
      JSON.stringify({ ready: true, service: "oryvex-astral-relay", allowed: ALLOWED_HOSTS.length }),
      { status: 200, headers: { "Content-Type": "application/json; charset=utf-8", ...CORS_HEADERS } }
    );
  },
};
