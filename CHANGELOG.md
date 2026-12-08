## Site Worker Rebuild & 95%+ Request Quota Optimization

### App Polling Hygiene (`apps/shared/lib/src/core/`)
- Reduced `UpdateService` background poll interval from 30 seconds to 4 hours (2,880 → 6 req/user/day).
- Increased `MaintenanceController` poll interval from 10 to 30 minutes, added `If-None-Match` / `304 Not Modified` support in `RepoFetch`, and removed `?cb=` / `Cache-Control: no-store` cache-busters.
- Removed guaranteed-404 `.svg`/`.png` probes in `NoticeService` and `MaintenanceService`.

### Cloudflare Worker & Swiss-Obsidian SPA (`oryvex-site-worker/`)
- Rebuilt public website from scratch as a zero-dependency Swiss-Obsidian Architectural SPA (`public/index.html`, `public/style.css`, `public/app.js` — ~26 KB total uncompressed), removing 8 duplicated 38 KB HTML pages, 149 KB React alert bundle (`ox-alert-react.js`), Tailwind CSS, 544 KB planet PNGs, and ~2.8 MB duplicate `.ttf` fonts.
- Added `src/cache.ts` (`caches.default` Edge Cache + weak `ETag` + `304 Not Modified` + instant admin purge) and unified `GET /api/app-sync`.
- Removed public SPA routes from `wrangler.toml` `run_worker_first` with `not_found_handling = "single-page-application"`.
- Disabled automatic `setInterval` polling in `public/admin.js` and added manual **Purge Edge Cache** (`POST /api/admin/cache/purge`).

## Bypass Engine & UI Upgrade

### Bypass Core (`oryvex-bypass` C11 + `oryvexcore` Rust)
- Added persistent per-network learned strategy cache (`--strategy-cache <path>`) keyed by default gateway / interface fingerprint, with automatic invalidation after 2 consecutive failures and `CACHE-CLEAR` support.
- Added dynamic Auto-TTL (`fake(ttl=auto)` / `fake(ttl=auto-N)`) with peer hop estimation and safe `3 -> 5 -> 7` fallback ladder.
- Added RFC 7685 TLS ClientHello Padding (`OP_TLS_PAD`, extension `0x0015`) with exact TLS record/handshake/extensions framing updates and parenthesis-aware `strategy_parse()` comma splitting.
- Added selectable Bypass profiles (`--bypass-profile balanced|aggressive|gaming`).
- Added `--bypass-desync-quic` / `--desync-quic` (low-TTL UDP decoy on QUIC Initials with automatic fallback to Version Negotiation if 3 Initials stall), keeping non-QUIC UDP (STUN/WebRTC/Discord Voice/games) untouched.
- Upgraded Rust `DohForwarder` to race up to 3 DoH upstreams concurrently (`--bypass-doh-urls <csv>`) and emit `[=] bypass-stats {...}` anti-poisoning & cache telemetry.
- Added C unit tests (`test_cache.c`, plus auto-TTL, `OP_TLS_PAD`, profile, and QUIC decoy tests in `test_proto.c`, `test_desync.c`, `test_udpdpi.c`) and parameterized `TEST_DIR ?= /tmp` in `oryvexcore/bypass/Makefile`.

### Flutter App (`apps/shared/`)
- Added `BypassControls` on the Connect screen when Bypass is active: Bypass Profile selector (`Balanced`/`Aggressive`/`Gaming`), QUIC Mode selector (`Drop`/`Desync`/`Keep`), live telemetry strip (`Poisoned DNS blocked`, `Cached strategies`, `DoH race ms`), Reset Cache button, and **Quick Bypass Tester** (concurrently probes YouTube, Instagram, Discord, GitHub, and ChatGPT over local Bypass SOCKS5 with real TLS ClientHello handshakes).
- Added Bypass Profile, QUIC handling, and Reset learned strategy cache controls in Settings.

# Changelog

## Unreleased (Fix-Everything Audit Pass)
- **Desktop Window Controls & Close Modal Latency (`app.dart`, `orb.dart`, `cosmic_backdrop.dart`)**:
  - Isolated `_WindowControls` and `_NavTabs` outside `DragToMoveArea` to eliminate the ~300ms GestureArena double-tap delay on caption clicks.
  - Wired Close (`×`) directly to `_askCloseChoice()` in Dart (zero Win32 round-trip), reduced modal transition to 100ms (`Duration.zero` when `reduceMotion`), and hid the window immediately in `_quitFromTray()` before background shutdown.
  - Implemented optimistic `_toggleMaximize()`, wrapped `_TitleBar` and `ConnectOrb` in `RepaintBoundary`, implemented real `_VpnPillSwitchPainter.shouldRepaint`, paused `CosmicUniverseBackground` on minimize, removed dead `_lastDark`/`_rebuildAll` code, and added 32px Windows caption height + keyboard focus rings.
- **App UI/UX & Responsiveness (`app.dart`, `home_page.dart`, `tor_exit_picker.dart`)**:
  - Replaced hardcoded blue colors in `_SideNav`/`_SideNavItem`/`_SideStatus` with dynamic `Ox.blue`/`Ox.blueCta`/`Ox.onAccent` so sidebar matches the active accent theme and preserves contrast.
  - Removed duplicate version label from sidebar footer, fixed `ThemeMode.dark`, made `_CloseChoiceDialog` responsive (`maxWidth: 390`), added `_DashboardRightExtras` on mobile/narrow viewports, prevented hero subtitle clipping, and made the All-Relays modal responsive below 460px.
- **Towix City Routing (`oryvexcore/src/tor.rs`, `tor_exit_picker.dart`, `tor_exits.dart`, `args.dart`, `tools/sync_towix_exits.py`, `mirror/tor-exits-cities.json`)**:
  - Removed the 42-entry cap in `buildTorExitIpsTarget`, unified `canonCityKey()` normalization, prioritized `/24` subnet prefixes, and removed dead `isExcludedTowixCity` and hardcoded Dallas CIDRs from `args.dart`.
  - Switched `best_in_country()` to `FuturesUnordered` (early return on match, 6×12 probe budget) and enforced strict city selection so strict mode fails cleanly instead of silently falling back to Dallas.
  - Fixed `tools/sync_towix_exits.py` (`cc` key, `EXCLUDED_CITIES`, GeoIP country-code validation) and sanitized `mirror/tor-exits-cities.json` (Zero-Dallas verified).
- **Oryvex Site Worker (`oryvex-site-worker/`)**:
  - Removed duplicate static admin header/footer across all 10 `public/admin/*.html` pages and extracted 10× duplicated inline CSS into one shared `public/admin.css`.
  - Hardened auth & security: `__Host-` `Secure` session cookie with `iat` + D1 `session_epoch` logout revocation, dedicated `SESSION_SECRET` & `DOWNLOAD_SIGNING_SECRET` (no hardcoded fallback), SHA-256 constant-time secret comparison, constant-time `verifyDownloadToken`, 400 on malformed login JSON, and restricted `OPTIONS` CORS to public GET endpoints.
  - Updated `wrangler.toml` `run_worker_first` to route all `/api/*`, `/notice/*`, `/changelogs/*`, `/maintenance/*`, and public pages through the Worker, fixed `/download/<id>/<name>`, honored `env.GITHUB_REPO`, added `xray` to `ROUTE_MAP`, removed dead `public/modal.js`, `src/client/*`, `public/api/release`, and `tools/build-site.py`, and moved `react`/`react-dom` to `devDependencies`.
- **CI/CD & Docs (`.github/workflows/`, `installer/windows/`, `docs/`)**:
  - Gated `release.yml` on green `ci.yml` (`workflow_call`), added `deploy-site.yml` and `.github/dependabot.yml`, added `timeout-minutes` to all jobs and `concurrency` to `apps.yml`, fixed `sync-towix-exits.yml` rebase (`-X theirs`) + `[skip release]` + >30% relay-drop guard, fixed `release.yml` mirror token check, removed unused `choco install nsis` and redundant `xray_download.yml`/`bug-scan.yml`, cleaned up legacy NSIS files, removed obsolete `REVIEW.md`/`PROJECT_AUDIT.md`, and updated `installer/windows/README.md` and `docs/TOR.md`.

OryvexVPN Changelog (Created by Muvixo)

## Unreleased: UI Performance Overhaul, Fox Account Modal, Live Telemetry & Country Flags

- **Removed screen-recording preview video**: Removed `site/video/`, `site/video-player.js`, and all `<video>` embeds from the website and `README.md`, replacing them with a redesigned dark-first website and upgraded interactive browser preview (`site/preview/`).
- **Fox "Account Required" Custom Modal**: Clicking Connect when the **Fox** route is selected and no Firefox Account is configured now opens a custom Oryvex modal (`Account Required for Fox`) with direct actions to **Create / Sign in with Mozilla** or sign in with Email & Password.
- **Fixed phone lag & frame drops**:
  - Scoped `OryvexApp` and `Shell` listeners so `MaterialApp` only rebuilds on theme changes and offstage tabs (`Settings`, `Activity`) do not rebuild on every 2-second stats tick.
  - Removed expensive per-frame `ImageFilter.blur` in `BlurSwitcher`, `BackdropFilter` on the mobile navigation bar, `MaskFilter.blur` in `_OrbPainter`, and continuous 60fps idle breathing repaints after connecting.
  - Filtered `[=] up ... down ...` stats lines out of the user activity log buffer and cached `LogsPage` visible entries by `logRevision`.
  - Optimized Android `CoreBus.since()` to short-circuit in $O(1)$, cached Fox dashboard port configuration in `FoxBridge.kt`, and replaced per-request thread spawning in `MainActivity.kt` with a bounded daemon executor.
- **Fixed Download, Upload, Session, and Gateway connection cards**:
  - Added live 2-second Fox telemetry emission (`[+] using fox gateway`, `[+] connected country`, and `[=] up ... down ... rate ...`) on both Android (`OryvexVpnService.kt`) and Windows (`desktop_backend.dart`).
  - Added initial byte accounting in `oryvexcore/src/socks.rs` and immediate baseline reporting in `oryvexcore/src/stats.rs`.
  - Ensured all four metric cards (`Download`, `Upload`, `Session`, `Gateway`) are always visible and populated across every route.
- **Connected Country & Flag Display**:
  - Added connected country detection across Fox, Tor, WireGuard, MASQUE, MASQUE², and Gool (via Fox status, Tor exit logs, and SOCKS5 `/cdn-cgi/trace` probing).
  - Displayed the connected country name and bundled flag (`CountryFlag`) under the Connect headline and inside the **Gateway** card.
- **Fox Go Core Cleanup**: Renamed `cmd/fox-core` and `cmd/fox-tun`, updated the Go module path to `github.com/oryvexofficial/OryvexVPN/fox/core`, and cleaned up legacy upstream naming across code and documentation.

## Unreleased: Android tunnel and updater fixes

- Android Fox VPN now loads and probes the native tunnel before starting it, fixing the missing JNI implementation error.
- Update buttons now use GitHub's direct release-download URL instead of the asset metadata API endpoint, and discard stale cached API URLs.

## Unreleased: Fox system proxy

- Fox's Connect controls now include an optional **Set system proxy** switch on supported desktops. It keeps manual SOCKS5 setup available and restores the previous system proxy setting when Fox is turned off.

## Unreleased: MITM route and About texts

- New **MITM** connection (`oryvexcore --mitm`, `--protocol mitm`): domain fronting for Google/YouTube, Meta (Instagram, WhatsApp, Facebook) and Fastly sites (Reddit, CNN, BuzzFeed...), built into the core.
- The core makes a certificate authority per device (`oryvexcore-mitm/`); the app installs it (Windows: current-user trusted roots; Android: saves to Downloads and opens Settings).
- Every connection has **About this connection** in the app (Connect page and Settings): what it is, how it works, what it is good at, its limits and where it runs.
