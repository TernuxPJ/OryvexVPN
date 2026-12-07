# OryvexVPN Site Worker (Swiss-Obsidian Edge v2)

Ultra-fast, Edge-cached TypeScript Cloudflare Worker + D1 backend hosting:
- **`oryvex.top`**: Zero-dependency Swiss-Obsidian Single-Page App (`public/index.html`, `style.css`, `app.js` — ~28 KB total uncompressed).
- **`admin.oryvex.top`**: D1-backed Admin Console with manual Refresh and instant **Purge Edge Cache** (`POST /api/admin/cache/purge`).
- **`myip.oryvex.top`**: Instant IP / ASN / Geo diagnostic endpoint (HTML + `/api` JSON).
- **App Sync APIs**: `/api/app-sync`, `/api/boot`, `/api/release`, `/api/health`, `/api/geo`, `/api/towix/exits`, `/notice/*.txt`, `/maintenance/maintenance.txt`, `/changelogs/changelog.txt`, `/bypasslist/*/bypass.txt`, `/download/*`, `/fox-relay-worker.js`, `/towix-relay-worker.js`.

## Zero-Request Optimization Architecture
1. **Static Assets Served Before Worker (`wrangler.toml`)**:
   - `not_found_handling = "single-page-application"` serves `/downloads`, `/protocols`, `/locations`, `/bypass`, `/changelog`, `/privacy`, `/status`, CSS, JS, SVG icons, and `.woff2` fonts directly from Cloudflare Static Assets with **0 Worker invocations**.
2. **Cloudflare PoP Edge Cache (`src/cache.ts`)**:
   - All public `GET` endpoints use `caches.default` with `Cache-Control: public, max-age=300, s-maxage=600, stale-while-revalidate=3600` plus weak `ETag` / `304 Not Modified`.
   - Every Admin write mutation (`POST`/`PUT`/`DELETE` under `/api/admin/*`) automatically clears the in-isolate D1 cache and purges public PoP cache entries.
3. **Batched D1 Writes**:
   - Blocked IPs are cached in-isolate for 5 minutes; traffic counters are buffered in memory and flushed at most once every 60 seconds (or 50 unique IPs), excluding health/notice/maintenance sync paths.
4. **App Client Polling Hygiene (`apps/shared/lib/src/core/`)**:
   - Update checks run every **4 hours** (down from 30 seconds: 2,880 → 6 req/user/day).
   - Maintenance checks run every **30 minutes** with `If-None-Match` / `304` and zero `?cb=` cache-busters.
   - Notice fetches skip non-existent `.svg`/`.png` 404 probes.

## Recommended Cloudflare Dashboard Cache Rules (0 Worker Invocations on Cache Hit)
In **Cloudflare Dashboard → Caching → Cache Rules → Create Rule**, add one rule:
- **Rule name**: `Oryvex Public Edge Cache`
- **When incoming requests match**:
  - Hostname equals `oryvex.top`
  - AND URI Path starts with `/api/release` OR `/api/boot` OR `/api/app-sync` OR `/api/towix/exits` OR `/notice/` OR `/maintenance/` OR `/changelogs/` OR `/bypasslist/`
- **Then**:
  - **Cache eligibility**: Eligible for cache
  - **Edge TTL**: Override origin → `5 minutes` (300 seconds)
  - **Browser TTL**: Respect origin

When this Cache Rule is active, Cloudflare CDN serves cached responses **before** invoking the Worker, cutting Worker quota usage by **95–99%**.

## Commands
```bash
npm install
npm run typecheck
npm run deploy
```
