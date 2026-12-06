<p align="center">
  <img src="branding/oryvexcore-256.png" width="96" height="96" alt="OryvexVPN" />
</p>

# OryvexVPN

**Next-Generation Multi-Route Anti-Censorship VPN Client for Windows & Android**
Rust, Go & C Native Core · Flutter Obsidian UI · Cloudflare Workers + D1 Edge Platform

[Connections](#connection-engines--protocols) · [Engineering](#core-engineering-highlights) · [Edge & Mirror](#edge-platform--public-mirror) · [Structure](#repository-structure) · [Build](#build--development) · [CI/CD](#automated-ci--verification)

## Overview

OryvexVPN combines 9 independent native routing engines into a single fast, zero-bloat Windows and Android client with a unified Obsidian design system, 20 dark color themes, and edge-backed failover via `oryvex.top`.

## Connection Engines & Protocols

| Connection | Core Engine | Exit Routing | Technical Architecture & Best Use Case |
| --- | --- | --- | --- |
| **Auto** | `oryvexcore` (Rust) | Nearest Edge | Intelligent failover orchestrator that races WireGuard, MASQUE, MASQUE², and Gool in sequence, remembering verified working endpoints for instant warm reconnect. |
| **WireGuard** | `oryvexcore` (Rust) | Nearest Edge | High-throughput userspace UDP tunnel with live CIDR endpoint scanning, handshake noise obfuscation (`light` / `balanced` / `aggressive`), and IPv4/IPv6/Dual modes. |
| **MASQUE** | `oryvexcore` (Rust) | Nearest Edge | RFC 9484 Connect-IP tunnel over HTTP/2 (TCP) or HTTP/3 (QUIC) with TLS ClientHello fragmentation, engineered to bypass aggressive UDP throttling and SNI inspection. |
| **MASQUE²** | `oryvexcore` (Rust) | Double Hop | Chains two independent encrypted MASQUE relays end-to-end so neither the entry nor exit relay sees both your real IP and your destination traffic. |
| **Gool** | `oryvexcore` (Rust) | Cross-Region | Carries an inner WireGuard tunnel inside an outer MASQUE HTTP/2 or HTTP/3 carrier for strong cross-region egress resilience on censored ISPs. |
| **Bypass** | `oryvex-bypass` (C) | Direct (Local IP) | Zero-tunnel local DPI packet-reshaping engine paired with an encrypted RFC 8484 DoH forwarder and optional QUIC drop at full native ISP speed without changing IP. |
| **Fox** | `fox/core` (Go) | Country Selection | High-throughput HTTP/2 & HTTP/3 relay engine tuned with 4 parallel upstream connections, 4 MiB stream receive windows, and 256 KiB upload buffers. |
| **Towix** | `oryvexcore` + PT | 52 Countries · 200+ Cities | Full-auto obfuscated multi-transport stealth route with warm consensus fast-resume, 8.5s WebTunnel probe timeout, `--tor-exclude-ips`, exact exit IP & city /24 matching (`--tor-exit-ips`), and a 6-hour verified global directory (~2,847 live relays). |
| **Xray** | `Xray-core` (Go) | Custom Servers | Full VLESS, VMess, Trojan & Shadowsocks client with subscription import, Auto-Fastest server racing, DoH/Mux/Fragment tuning, and V2rayN-grade 2-pass Keep-Alive Real Delay ping. |

## Core Engineering Highlights

### V2rayN-Grade 2-Pass Real Delay Ping & 8-Source GeoIP
- **2-Pass Keep-Alive Measurement:** Warms the TLS socket on Pass 1 and measures pure 1-RTT `/generate_204` header latency on Pass 2 with a 2.2x median spike guard.
- **8-Source HTTPS GeoIP Failover:** `oryvex.top/api/geo` → `myip.oryvex.top/api` → 6 free HTTPS mirrors (`ipwho.is`, `freeipapi.com`, `get.geojs.io`, `ipapi.co`, `ipinfo.io`, `reallyfreegeoip.org`).
- **6-Hour Verified Towix Exit Sync:** Automated SHA-pinned workflow scans ~2,847 live relays across 52 countries, 155+ regions & 200+ cities into `mirror/tor-exits-cities.json`.

### Modern Inno Setup 6 Windows Installer & Auto-Updater
- **Inno Setup 6 Modern (`OryvexVPN.iss`):** High-DPI Windows 11 native setup with custom square/welcome Obsidian branding, `lzma2/max` solid compression, Administrator elevation (`PrivilegesRequired=admin` + `requireAdministrator` app manifest), and automatic Defender exclusion option.
- **Space-Safe Windows Auto-Updater:** Validates installer size (≥ 64 KB) and PE/MZ header, then launches via an independent `%TEMP%` helper with clean elevation.

### Obsidian Design System · 20 Dark Themes & Instant Setup Wizard
- Unified across Windows, Android, `oryvex.top`, and `admin.oryvex.top` with flat-matte zero-shadow discipline (`#08080A` obsidian canvas, 1px architectural borders, and 20 dynamic Dark + Accent themes).
- Instant-open Setup Wizard with smooth IN/OUT transitions across desktop and mobile.

### Fox 4x Parallel HTTP/2 Throughput Tuning
- `UpstreamConnections: 4`, `upstreamStreamWindow: 4 MiB`, and `defaultTunnelWriteBufSize: 256 KiB` eliminate single-TCP bottlenecks on high-latency networks.

### Zero-Invocation Edge Platform & Anti-Abuse Shield
- Static asset offloading on Cloudflare Workers for `/notice/*`, `/maintenance/*`, `/changelogs/*`, and `/api/release` with HMAC-SHA256 signed download tokens and bot/crawler blocking.

## Edge Platform & Public Mirror

| Endpoint / Source | URL | Role |
| --- | --- | --- |
| **Towix Exits API** | `https://oryvex.top/api/towix/exits` | Edge-cached (300s) verified Towix exit directory (`?cc=us` filter supported) |
| **Public Mirror (GitHub)** | `https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/tor-exits-cities.json` | Direct failover mirror synced every 6 hours |
| **Public Mirror (jsDelivr)** | `https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json` | Global CDN failover mirror |

## Repository Structure

```text
OryvexVPN/
├── oryvexcore/
│   ├── src/                      # Core engines, Arti Tor integration, endpoint scanner & CLI
│   └── bypass/                   # Native C DPI bypass engine (oryvex-bypass)
├── fox/
│   └── core/                     # Go 4x parallel HTTP/2 & HTTP/3 relay engine
├── apps/
│   ├── shared/                   # Shared Flutter UI, Obsidian theme, 2-pass real ping & rich updater
│   │   └── assets/protocols/     # 9 unified glossy 48x48 SVG protocol icons + flags + bundled offline fonts
│   ├── desktop-src/              # Windows desktop shell, tray integration & elevated manifest
│   └── android-src/              # Android VpnService, Kotlin native bridge & consistent keystore signing
├── installer/windows/            # Modern Inno Setup 6 installer (OryvexVPN.iss & build-installer.ps1)
├── oryvex-site-worker/           # Cloudflare Workers + D1 public site & unified Obsidian Admin Panel
├── fox-relay/                    # Personal Cloudflare Worker relay template for Fox
├── towix-relay/                  # Personal Cloudflare Worker relay template for Towix
├── mirror/                       # Verified 6-hour Towix exits directory (tor-exits-cities.json)
├── branding/                     # Official brand marks
└── tools/                        # sync_towix_exits.py & Python asset/route verification suite
```

## Build & Development

### Rust Core (`oryvexcore`)
```bash
cd oryvexcore
cargo test --lib --features tor,tor-exit-country
cargo build --release --features tor,tor-exit-country
```

### Go Fox Core (`fox/core`)
```bash
cd fox/core
go vet ./...
go test -race ./...
```

### Flutter Shared Package (`apps/shared`)
```bash
cd apps/shared
flutter pub get
flutter analyze --fatal-infos --fatal-warnings
flutter test
```

### Towix Exits Directory Sync
```bash
python3 tools/sync_towix_exits.py   --out mirror/tor-exits-cities.json   --existing mirror/tor-exits-cities.json   --verify
```

### Cloudflare Site Worker (`oryvex-site-worker`)
```bash
cd oryvex-site-worker
npm ci
npx wrangler@4 deploy
```

## Automated CI & Verification

Every push to `main` is validated across 9 parallel GitHub Actions jobs:

| # | Job | Coverage |
| --- | --- | --- |
| 1 | **Flutter Shared, Android & Desktop Analyze + Tests** | Strict 0 warnings / 0 infos analysis + full Dart unit test suite |
| 2 | **Go Fox Core** | `go vet` + race-detector test suite (`go test -race`) |
| 3 | **Rust Core & C Bypass (Linux)** | 470+ Rust unit tests + native C DPI bypass compilation |
| 4 | **Tor / Towix Core Live Test (Windows)** | Windows MSVC + BoringSSL build + live consensus pre-bootstrap check |
| 5 | **Tor / Towix Pre-Bootstrap & Android Verification** | Feature-flagged Rust core tests + Android consensus cache verification |
| 6 | **Windows PowerShell & Inno Setup 6 Live Compile Check** | PowerShell AST syntax validation + live `ISCC.exe` installer compile check |
| 7 | **Verify Windows & Android Xray-core Downloads** | Live verification of Xray-core v25.3.6 Windows x64 + Android arm64/armv7 bundles |
| 8 | **Verify All 9 Connections, Zero-Dallas Towix & Site Worker (E2E)** | 9 protocol icons parity, Zero-Dallas Towix mirror, Rust `--tor-exclude-ips`, JS syntax & TypeScript typecheck |
| 9 | **Repo, Icons, Flat-Matte UI, Worker & D1 Audit** | Repo hygiene, zero forbidden URLs in `apps/shared/lib/`, protocol icon parity, zero `BoxShadow(` audit, workflow SHA pins & 12 Python tests |

## License

AGPL-3.0 — see [LICENSE](LICENSE).
