const ALLOWED_HOSTS = [
  "mozilla.org",
  "mozilla.com",
  "firefox.com",
  "github.com",
  "githubusercontent.com",
  "jsdelivr.net",
  "torproject.org",
];

const DROP_HEADERS = new Set([
  "host", "connection", "content-length", "keep-alive", "proxy-authenticate",
  "proxy-authorization", "te", "trailer", "transfer-encoding", "upgrade",
  "forwarded", "x-forwarded-for", "x-forwarded-proto", "x-forwarded-host",
  "x-real-ip", "true-client-ip",
]);
const METHODS = new Set(["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE"]);
const MAX_REQUEST_BYTES = 1_048_576;
const MAX_RESPONSE_BYTES = 8_388_608;
const UPSTREAM_TIMEOUT_MS = 25_000;

const STATUS_PAGE = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="dark">
<title>OryvexVPN — Towix Relay</title>
<style>
:root{
  color-scheme:dark;
  --bg:#080b11;
  --surface:#0f141e;
  --surface2:#151c29;
  --line:#222b3d;
  --line-soft:#1a2232;
  --text:#f3f6fb;
  --muted:#8f9cb3;
  --blue:#2563eb;
  --blue-soft:#101d35;
  --blue-line:#224174;
  --blue-fg:#60a5fa;
  --green:#22c55e;
  --green-soft:#0e2118;
  --green-line:#1d4d35;
  --green-fg:#34d399;
}
*{box-sizing:border-box}
html,body{margin:0;padding:0;background:var(--bg);color:var(--text)}
body{
  min-height:100vh;
  display:flex;
  flex-direction:column;
  font:14.5px/1.6 "Geist","Inter",ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;
  -webkit-font-smoothing:antialiased;
}
a{color:inherit;text-decoration:none}
.nav{
  border-bottom:1px solid var(--line-soft);
  background:var(--bg);
}
.nav-inner{
  width:min(100%,880px);
  margin:0 auto;
  padding:14px 20px;
  display:flex;
  align-items:center;
  justify-content:space-between;
  gap:12px;
}
.brand{
  display:inline-flex;
  align-items:center;
  gap:10px;
  font-weight:700;
  font-size:15px;
  letter-spacing:-0.02em;
}
.brand-mark{
  width:32px;
  height:32px;
  border-radius:9px;
  display:grid;
  place-items:center;
  background:var(--blue-soft);
  border:1px solid var(--blue-line);
  color:var(--blue-fg);
}
.brand-sub{
  font-size:12px;
  font-weight:500;
  color:var(--muted);
  border:1px solid var(--line);
  background:var(--surface);
  padding:2px 8px;
  border-radius:999px;
}
.nav-link{
  font-size:13px;
  font-weight:600;
  color:var(--muted);
  padding:6px 12px;
  border-radius:8px;
  border:1px solid var(--line);
  background:var(--surface);
  transition:border-color 150ms ease,color 150ms ease,background-color 150ms ease;
}
.nav-link:hover{
  color:var(--text);
  border-color:#33415c;
  background:var(--surface2);
}
.wrap{
  flex:1;
  width:min(100%,880px);
  margin:0 auto;
  padding:36px 20px 44px;
  display:flex;
  align-items:center;
}
.card{
  width:100%;
  background:var(--surface);
  border:1px solid var(--line);
  border-radius:18px;
  overflow:hidden;
}
.top-bar{
  height:3px;
  background:var(--green);
}
.card-body{
  padding:28px 28px 24px;
}
.status-row{
  display:flex;
  align-items:center;
  justify-content:space-between;
  flex-wrap:wrap;
  gap:10px;
  margin-bottom:18px;
}
.badge{
  display:inline-flex;
  align-items:center;
  gap:7px;
  padding:5px 11px;
  border-radius:999px;
  font-size:12px;
  font-weight:600;
  letter-spacing:0.03em;
  text-transform:uppercase;
  background:var(--green-soft);
  border:1px solid var(--green-line);
  color:var(--green-fg);
}
.dot{
  width:7px;
  height:7px;
  border-radius:50%;
  background:var(--green);
}
.route-tag{
  font:500 12px/1.3 ui-monospace,SFMono-Regular,Menlo,monospace;
  color:var(--blue-fg);
  background:var(--blue-soft);
  border:1px solid var(--blue-line);
  padding:4px 10px;
  border-radius:8px;
}
h1{
  margin:0 0 8px;
  font-size:clamp(21px,4.5vw,27px);
  font-weight:700;
  line-height:1.25;
  letter-spacing:-0.025em;
}
.lead{
  margin:0 0 22px;
  color:var(--muted);
  font-size:14px;
  max-width:60ch;
}
.kpis{
  display:grid;
  grid-template-columns:repeat(3,minmax(0,1fr));
  gap:12px;
  margin-bottom:18px;
}
.kpi{
  background:var(--surface2);
  border:1px solid var(--line);
  border-radius:12px;
  padding:13px 15px;
}
.kpi-lbl{
  font-size:11.5px;
  color:var(--muted);
  margin-bottom:4px;
}
.kpi-val{
  font-size:14.5px;
  font-weight:700;
  letter-spacing:-0.01em;
}
.kpi-val.blue{color:var(--blue-fg)}
.kpi-val.green{color:var(--green-fg)}
.section-box{
  background:var(--surface2);
  border:1px solid var(--line);
  border-radius:12px;
  padding:15px 16px;
}
.section-title{
  font-size:11.5px;
  font-weight:700;
  color:var(--muted);
  text-transform:uppercase;
  letter-spacing:0.06em;
  margin:0 0 10px;
}
.hosts{
  display:flex;
  flex-wrap:wrap;
  gap:7px;
}
.host{
  font:500 12px/1.3 ui-monospace,SFMono-Regular,Menlo,monospace;
  color:var(--text);
  background:var(--surface);
  border:1px solid var(--line);
  padding:5px 10px;
  border-radius:8px;
}
.note{
  margin:16px 0 0;
  color:var(--muted);
  font-size:12.8px;
  line-height:1.55;
}
.card-foot{
  padding:14px 28px;
  background:#0b0f17;
  border-top:1px solid var(--line-soft);
  display:flex;
  align-items:center;
  justify-content:space-between;
  flex-wrap:wrap;
  gap:10px;
  font:500 12px/1.4 ui-monospace,SFMono-Regular,Menlo,monospace;
  color:var(--muted);
}
.card-foot strong{color:var(--text);font-weight:600}
@media(max-width:600px){
  .card-body{padding:20px}
  .card-foot{padding:14px 20px}
  .kpis{grid-template-columns:1fr}
}
</style>
</head>
<body>
<header class="nav">
  <div class="nav-inner">
    <div class="brand">
      <span class="brand-mark" aria-hidden="true">
        <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3.6 9h16.8M3.6 15h16.8M12 3a13.5 13.5 0 0 1 0 18M12 3a13.5 13.5 0 0 0 0 18"/></svg>
      </span>
      <span>OryvexVPN</span>
      <span class="brand-sub">Towix Relay</span>
    </div>
    <a class="nav-link" href="https://oryvex.top" rel="noopener noreferrer">oryvex.top</a>
  </div>
</header>
<main class="wrap">
  <section class="card">
    <div class="top-bar"></div>
    <div class="card-body">
      <div class="status-row">
        <span class="badge"><i class="dot" aria-hidden="true"></i> Relay Operational</span>
        <span class="route-tag">Cloudflare Edge · Scoped API</span>
      </div>
      <h1>OryvexVPN Towix Relay is Active</h1>
      <p class="lead">Your private Cloudflare Worker relay is deployed and ready to forward authenticated Towix WebTunnel bridges and Tor directory requests over Cloudflare Edge.</p>
      <div class="kpis">
        <div class="kpi"><div class="kpi-lbl">Route</div><div class="kpi-val blue">Towix Relay</div></div>
        <div class="kpi"><div class="kpi-lbl">Authentication</div><div class="kpi-val">Secret Key</div></div>
        <div class="kpi"><div class="kpi-lbl">Status</div><div class="kpi-val green">Ready</div></div>
      </div>
      <div class="section-box">
        <div class="section-title">Allowed Upstream Hosts</div>
        <div class="hosts">
          <span class="host">mozilla.org</span>
          <span class="host">mozilla.com</span>
          <span class="host">firefox.com</span>
          <span class="host">github.com</span>
          <span class="host">githubusercontent.com</span>
          <span class="host">jsdelivr.net</span>
          <span class="host">torproject.org</span>
          <span class="host">WebTunnel (/wt)</span>
        </div>
      </div>
      <p class="note">This endpoint only forwards secret-authenticated Towix WebTunnel streams (/wt) and scoped Tor directory requests and cannot be used as an open proxy.</p>
    </div>
    <footer class="card-foot">
      <span><strong>OryvexVPN</strong> Towix Relay</span>
      <span><strong>Created by Muvixo</strong> · oryvex.top</span>
    </footer>
  </section>
</main>
</body>
</html>`;

function fail(status, reason) {
  return new Response(reason, {
    status,
    headers: {
      "X-Relay-Error": reason,
      "Content-Type": "text/plain; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      "Referrer-Policy": "no-referrer",
    },
  });
}

function safeEqual(left, right) {
  if (typeof left !== "string" || left.length !== right.length) return false;
  let mismatch = 0;
  for (let i = 0; i < right.length; i++) mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return mismatch === 0;
}

function allowedHost(host) {
  return ALLOWED_HOSTS.some((domain) => host === domain || host.endsWith(`.${domain}`));
}

function cleanHeaders(input) {
  const output = new Headers();
  for (const [name, value] of input) {
    const lower = name.toLowerCase();
    if (DROP_HEADERS.has(lower) || lower.startsWith("cf-")) continue;
    output.set(name, value);
  }
  return output;
}

async function readBodyLimited(request) {
  if (!request.body) return undefined;
  const length = Number(request.headers.get("content-length"));
  if (Number.isFinite(length) && length > MAX_REQUEST_BYTES) throw new Error("request body too large");
  const reader = request.body.getReader();
  const chunks = [];
  let size = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > MAX_REQUEST_BYTES) {
        await reader.cancel();
        throw new Error("request body too large");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const body = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    body.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return body;
}

function limitResponse(stream, controller, timer, onFinish) {
  if (!stream) {
    clearTimeout(timer);
    return null;
  }
  const reader = stream.getReader();
  let size = 0;
  return new ReadableStream({
    async pull(out) {
      try {
        const { done, value } = await reader.read();
        if (done) {
          clearTimeout(timer);
          onFinish();
          out.close();
          return;
        }
        size += value.byteLength;
        if (size > MAX_RESPONSE_BYTES) {
          await reader.cancel();
          clearTimeout(timer);
          onFinish();
          out.error(new Error("upstream response too large"));
          return;
        }
        out.enqueue(value);
      } catch (error) {
        clearTimeout(timer);
        onFinish();
        out.error(error);
      }
    },
    async cancel(reason) {
      clearTimeout(timer);
      controller.abort(reason);
      onFinish();
      await reader.cancel(reason);
    },
  });
}

function isSafePublicHost(hostname) {
  const h = (hostname || "").toLowerCase().trim();
  if (!h || h.length > 253 || !h.includes(".")) return false;
  if (h === "localhost" || h.endsWith(".local") || h.endsWith(".internal")) return false;
  // Reject raw IPv4 or IPv6 literals to prevent SSRF to internal networks.
  if (/^[0-9.]+$/.test(h) || h.includes(":")) return false;
  return /^[a-z0-9.-]+$/.test(h);
}

export default {
  async fetch(request, env = {}) {
    const here = new URL(request.url);

    // Authenticated WebTunnel HTTP/WebSocket relay: /wt/<secret>/<bridge-host>/<bridge-path>
    if (here.pathname.startsWith("/wt/")) {
      const secret = env.SECRET;
      if (typeof secret !== "string" || secret.length < 32) {
        return fail(503, "no secret is set in the relay");
      }
      const rest = here.pathname.slice(4);
      const firstSlash = rest.indexOf("/");
      if (firstSlash <= 0) return fail(400, "invalid webtunnel path");
      const providedSecret = rest.slice(0, firstSlash);
      if (!safeEqual(providedSecret, secret)) return fail(403, "wrong secret");
      const targetPart = rest.slice(firstSlash + 1);
      const hostSlash = targetPart.indexOf("/");
      const rawHost = hostSlash === -1 ? targetPart : targetPart.slice(0, hostSlash);
      const rawPath = hostSlash === -1 ? "/" : targetPart.slice(hostSlash);
      const hostOnly = rawHost.split(":")[0].toLowerCase();
      if (!isSafePublicHost(hostOnly)) return fail(403, "invalid bridge host");
      const targetUrl = `https://${rawHost}${rawPath}`;
      const fwdHeaders = new Headers();
      for (const [k, v] of request.headers) {
        const lk = k.toLowerCase();
        if (lk === "host" || lk.startsWith("cf-") || lk === "x-forwarded-for" || lk === "x-real-ip" || lk === "true-client-ip") {
          continue;
        }
        fwdHeaders.set(k, v);
      }
      fwdHeaders.set("Host", rawHost);
      try {
        return await fetch(targetUrl, {
          method: request.method,
          headers: fwdHeaders,
          body: request.method === "GET" || request.method === "HEAD" ? undefined : request.body,
          redirect: "manual",
        });
      } catch (_) {
        return fail(502, "webtunnel upstream failed");
      }
    }

    const probe = here.searchParams.get("health") === "1";
    const geoProbe = here.searchParams.get("geo") === "1" || here.pathname === "/geo";
    const hasTarget = here.searchParams.has("url");

    if (!hasTarget && !probe && !geoProbe && request.method === "GET") {
      return new Response(STATUS_PAGE, {
        status: 200,
        headers: {
          "Content-Type": "text/html; charset=utf-8",
          "Cache-Control": "no-store",
          "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
          "X-Content-Type-Options": "nosniff",
          "X-Frame-Options": "DENY",
          "Referrer-Policy": "no-referrer",
        },
      });
    }

    const secret = env.SECRET;
    if (typeof secret !== "string" || secret.length < 32) return fail(503, "no secret is set in the relay");
    const suppliedSecret = here.searchParams.get("secret") || here.searchParams.get("key") || "";
    if (!safeEqual(suppliedSecret, secret)) return fail(403, "wrong secret");

    if (probe) {
      if (request.method !== "GET") return fail(405, "health requires GET");
      return new Response(JSON.stringify({ relay: "oryvex-towix", version: 2, ready: true, geo: true }), {
        status: 200,
        headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
      });
    }

    if (geoProbe) {
      if (request.method !== "GET") return fail(405, "geo requires GET");
      const cf = request.cf || {};
      const ip = request.headers.get("cf-connecting-ip") || "";
      return new Response(JSON.stringify({
        ip,
        country_code: cf.country || "",
        country: cf.country || "",
        city: cf.city || "",
        region: cf.region || "",
        asn: cf.asn || 0,
        asOrganization: cf.asOrganization || "",
        colo: cf.colo || "",
      }), {
        status: 200,
        headers: { "Content-Type": "application/json", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
      });
    }

    if (!METHODS.has(request.method)) return fail(405, "method not allowed");

    let target;
    try {
      target = new URL(here.searchParams.get("url") || "");
    } catch (_) {
      return fail(400, "url must be an https URL");
    }
    if (target.protocol !== "https:") return fail(400, "url must be an https URL");
    if (target.username || target.password || target.hash || (target.port && target.port !== "443")) {
      return fail(400, "target must not contain credentials, a fragment or a non-HTTPS port");
    }

    const host = target.hostname.toLowerCase();
    if (!allowedHost(host)) return fail(403, `host not allowed: ${host}`);

    let body;
    try {
      if (request.method !== "GET" && request.method !== "HEAD") body = await readBodyLimited(request);
    } catch (_) {
      return fail(413, "request body too large");
    }

    const aborter = new AbortController();
    const timer = setTimeout(() => aborter.abort("upstream timeout"), UPSTREAM_TIMEOUT_MS);
    let finished = false;
    const onFinish = () => { finished = true; };
    try {
      const upstream = await fetch(target, {
        method: request.method,
        headers: cleanHeaders(request.headers),
        body,
        redirect: "manual",
        signal: aborter.signal,
      });
      const advertised = Number(upstream.headers.get("content-length"));
      if (Number.isFinite(advertised) && advertised > MAX_RESPONSE_BYTES) {
        clearTimeout(timer);
        await upstream.body?.cancel();
        return fail(502, "upstream response too large");
      }
      const responseHeaders = cleanHeaders(upstream.headers);
      responseHeaders.set("X-Oryvex-Relay", "1");
      responseHeaders.set("Cache-Control", "no-store");
      responseHeaders.set("X-Content-Type-Options", "nosniff");
      const responseBody = limitResponse(upstream.body, aborter, timer, onFinish);
      if (!responseBody) clearTimeout(timer);
      return new Response(responseBody, {
        status: upstream.status,
        statusText: upstream.statusText,
        headers: responseHeaders,
      });
    } catch (_) {
      clearTimeout(timer);
      if (!finished) aborter.abort();
      return fail(502, "upstream request failed");
    }
  },
};
