const ALLOWED_HOSTS = [
  "mozilla.org",
  "mozilla.com",
  "firefox.com",
  "github.com",
  "githubusercontent.com",
  "jsdelivr.net",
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
<title>OryvexVPN Fox Relay</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=JetBrains+Mono:wght@500;600&display=swap" rel="stylesheet">
<style>
:root{color-scheme:dark;--bg:#06080C;--surface:#0D1117;--surface2:#131922;--line:#1E2633;--text:#F4F6FA;--muted:#8B949E;--blue:#0A6CFF;--green:#34C759;--green-wash:rgba(52,199,89,.10);--green-line:rgba(52,199,89,.35);--blue-wash:rgba(10,108,255,.12);--blue-line:rgba(10,108,255,.35)}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px;background:var(--bg);font:15px/1.6 "Inter",ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--text);-webkit-font-smoothing:antialiased}
main{width:min(100%,580px);padding:32px;border:1px solid var(--line);border-radius:20px;background:var(--surface);text-align:center}
.top{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:24px;padding-bottom:18px;border-bottom:1px solid var(--line)}
.brand{display:inline-flex;align-items:center;gap:10px;font-weight:800;font-size:15px;letter-spacing:-.02em}
.mark{width:34px;height:34px;border-radius:10px;display:grid;place-items:center;background:var(--blue-wash);border:1px solid var(--blue-line);color:var(--blue)}
.pill{display:inline-flex;align-items:center;gap:7px;border:1px solid var(--green-line);background:var(--green-wash);color:var(--green);padding:5px 11px;border-radius:999px;font-size:12px;font-weight:700;letter-spacing:.04em;text-transform:uppercase}
.dot{width:7px;height:7px;border-radius:50%;background:currentColor}
h1{margin:0 0 10px;font-size:clamp(22px,5.5vw,28px);font-weight:800;line-height:1.2;letter-spacing:-.03em}
.lead{margin:0 auto 22px;color:var(--muted);max-width:46ch;font-size:14.2px}
.kpis{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px;margin-bottom:20px;text-align:left}
.kpi{background:var(--surface2);border:1px solid var(--line);border-radius:12px;padding:12px 14px}
.kpi-lbl{font-size:11.5px;color:var(--muted);margin-bottom:4px}
.kpi-val{font-size:15px;font-weight:700;letter-spacing:-.01em}
.kpi-val.blue{color:var(--blue)}
.kpi-val.green{color:var(--green)}
.hosts-box{background:var(--surface2);border:1px solid var(--line);border-radius:12px;padding:14px 16px;text-align:left}
.hosts-title{font-size:11.5px;font-weight:700;color:var(--muted);text-transform:uppercase;letter-spacing:.06em;margin:0 0 10px}
.hosts{display:flex;flex-wrap:wrap;gap:6px}
.host{font:500 12px/1.3 "JetBrains Mono",ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--text);background:var(--surface);border:1px solid var(--line);padding:4px 9px;border-radius:8px}
.note{margin:18px 0 0;color:var(--muted);font-size:12.8px;line-height:1.55}
.credit{margin-top:20px;padding-top:16px;border-top:1px solid var(--line);display:flex;align-items:center;justify-content:space-between;gap:10px;font:500 12px/1.4 "JetBrains Mono",ui-monospace,monospace;color:var(--muted)}
.credit b{color:var(--text)}
@media(max-width:520px){main{padding:22px}.kpis{grid-template-columns:1fr}.credit{flex-direction:column}}
</style>
</head>
<body>
<main>
  <div class="top">
    <div class="brand">
      <span class="mark" aria-hidden="true">
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3.6 9h16.8M3.6 15h16.8M12 3a13.5 13.5 0 0 1 0 18M12 3a13.5 13.5 0 0 0 0 18"/></svg>
      </span>
      <span>OryvexVPN</span>
    </div>
    <span class="pill"><i class="dot" aria-hidden="true"></i> Relay Ready</span>
  </div>
  <h1>OryvexVPN Relay for Fox connection was created</h1>
  <p class="lead">Your private Cloudflare Worker relay is active and ready to forward authenticated Fox control-plane requests.</p>
  <div class="kpis">
    <div class="kpi"><div class="kpi-lbl">Route</div><div class="kpi-val blue">Fox Relay</div></div>
    <div class="kpi"><div class="kpi-lbl">Security</div><div class="kpi-val">Secret Auth</div></div>
    <div class="kpi"><div class="kpi-lbl">Status</div><div class="kpi-val green">Operational</div></div>
  </div>
  <div class="hosts-box">
    <div class="hosts-title">Allowed Upstream Hosts</div>
    <div class="hosts">
      <span class="host">mozilla.org</span>
      <span class="host">mozilla.com</span>
      <span class="host">firefox.com</span>
      <span class="host">github.com</span>
      <span class="host">githubusercontent.com</span>
      <span class="host">jsdelivr.net</span>
    </div>
  </div>
  <p class="note">This relay only forwards scoped Fox account and release metadata requests and is not an open proxy.</p>
  <div class="credit">
    <span>OryvexVPN Fox Relay</span>
    <span>Created by Muvixo</span>
  </div>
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

export default {
  async fetch(request, env = {}) {
    const here = new URL(request.url);
    const probe = here.searchParams.get("health") === "1";
    const hasTarget = here.searchParams.has("url");

    // A public status page is safe: it reveals no secret and helps identify the deployment.
    if (!hasTarget && !probe && request.method === "GET") {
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
    if (!safeEqual(here.searchParams.get("secret"), secret)) return fail(403, "wrong secret");

    if (probe) {
      if (request.method !== "GET") return fail(405, "health requires GET");
      return new Response(JSON.stringify({ relay: "oryvex-vpn", version: 1, ready: true }), {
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
      // Return redirects to the client without following them here. Each later
      // request through the relay is independently checked against the allowlist.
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
