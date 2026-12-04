# OryvexVPN Personal Cloudflare Relay (Fox & Optional Towix)

OryvexVPN includes a unified, secret-authenticated Cloudflare Worker script (`fox-relay/worker.js`, also published at `https://oryvex.top/fox-relay-worker.js`) that you deploy to **your own Cloudflare account** in one click from the app.

## What It Supports
1. **Fox Relay:** Forwards authenticated control-plane & release requests (`mozilla.org`, `mozilla.com`, `firefox.com`, `github.com`, `githubusercontent.com`, `jsdelivr.net`) when direct access is restricted.
2. **Optional Towix WebTunnel Relay (`/wt/<secret>/<bridge-host>/<bridge-path>`):** Forwards authenticated WebTunnel HTTP/WebSocket upgrade streams to public Tor WebTunnel bridges over Cloudflare Edge (HTTPS port 443), blocking raw/private IPs to prevent SSRF.
3. **Health Check:** `GET /?secret=<SECRET>&health=1` returns `{"relay":"oryvex-vpn","version":2,"ready":true}` (also accepts `?key=<SECRET>`).

## Security
- Your Cloudflare API token is used strictly in memory during one-click setup and is **never saved to disk**.
- Every relay request requires a 32-byte constant-time verified `SECRET` stored as an encrypted Cloudflare Worker secret.
