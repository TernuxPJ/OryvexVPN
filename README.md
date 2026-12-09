<p align="center">
  <img src="branding/oryvexcore-256.png" width="108" height="108" alt="OryvexVPN" />
</p>

<h1 align="center">OryvexVPN</h1>

<p align="center">
  <strong>Next-Generation Multi-Route Anti-Censorship VPN Client for Windows &amp; Android</strong><br/>
  Rust, Go &amp; C Native Core · Flutter Obsidian UI · Cloudflare Workers + D1 Edge Platform
</p>

<p align="center">
  <a href="https://oryvex.top"><img src="https://img.shields.io/badge/Website-oryvex.top-2F6BFF?style=for-the-badge" alt="Website" /></a>
  <a href="https://oryvex.top/downloads"><img src="https://img.shields.io/badge/Platforms-Windows%20x64%20%7C%20Android-0A101D?style=for-the-badge" alt="Platforms" /></a>
  <img src="https://img.shields.io/badge/Core%20Engines-9%20Native%20Routes-16A34A?style=for-the-badge" alt="9 Native Routes" />
  <img src="https://img.shields.io/badge/License-AGPL--3.0-1F2937?style=for-the-badge" alt="AGPL-3.0" />
</p>

<p align="center">
  <a href="#overview">Overview</a> ·
  <a href="#connection-engines--protocols">Connections</a> ·
  <a href="#system-architecture">Architecture</a> ·
  <a href="#core-engineering-highlights">Engineering</a> ·
  <a href="#edge-platform--public-mirror">Edge &amp; Mirror</a> ·
  <a href="#repository-structure">Structure</a> ·
  <a href="#build--development">Build</a> ·
  <a href="#automated-ci--verification">CI/CD</a>
</p>

---

## Veylo (Serverless Local Shield)

**Veylo** (`veylo`) is a standalone 100% serverless local connection in OryvexVPN (zero remote VPN server or VPS required) combining:
- **Per-App Firewall:** Android per-app Block/Bypass rules plus metered, background, and screen-off controls.
- **Live Network Monitor:** Real-time DNS & connection activity feed with 1-click domain blocking.
- **Encrypted DNS:** DoH (HTTPS), DoT (TLS), Oblivious DoH (ODoH) with custom relay support, and DNSCrypt.
- **Curated Offline Blocklists:** Toggleable Pi-hole style lists (OISD Ads & Trackers, HaGeZi Multi, Malware & Phishing, OS Telemetry, Social Focus) plus custom allow/deny lists.

## Overview

**OryvexVPN** is an open-source, multi-protocol anti-censorship VPN client built for restricted and heavily filtered networks on **Windows (x64)** and **Android (arm64-v8a & armeabi-v7a)**. Rather than relying on a single tunnel protocol that an ISP can fingerprint and throttle, OryvexVPN integrates **9 independent native routing engines** written in **Rust, Go, and C** behind a single unified Flutter **Obsidian Design System** with **20 dark color themes**, real-time latency telemetry, and zero-invocation Cloudflare Workers edge infrastructure.

### Key Capabilities at a Glance
- **9 Native Connection Engines:** Seamless switching across `Auto`, `WireGuard`, `MASQUE`, `MASQUE²`, `Gool`, `Bypass`, `Fox`, `Towix`, and `Xray` without external third-party runtimes.
- **Zero-Shadow Obsidian Interface:** Deep obsidian surfaces (`#08080A`), 1px architectural borders, 20 customizable dark accent palettes, and an instant-open animated First-Run Setup Wizard.
- **Real City & Country Exit Control:** Verified 6-hour Towix exit directory across 52 countries and 200+ cities with Rust-level `--tor-exit-ips` exact matching and `--tor-exclude-ips` filtering.
- **V2rayN-Grade Telemetry:** 2-pass Keep-Alive `/generate_204` real delay measurement with 8-source HTTPS GeoIP failover.
- **Modern Windows & Android Packaging:** High-DPI **Inno Setup 6 Modern** Windows installer with Administrator elevation, plus consistent V1/V2/V3 keystore-signed Android APKs for seamless in-place upgrades.

---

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
| **Towix** | `oryvexcore` + PT | 52 Countries · 200+ Cities | Full-auto obfuscated multi-transport stealth route (WebTunnel + Lyrebird PT) with warm consensus fast-resume, 8.5s WebTunnel probe timeout, `--tor-exclude-ips`, exact exit IP & city /24 matching (`--tor-exit-ips`), and a 6-hour verified global directory (~2,847 live relays). |
| **Xray** | `Xray-core` (Go) | Custom Servers | Full VLESS, VMess, Trojan & Shadowsocks client with subscription import, QR/clipboard/URL parsing, Auto-Fastest server racing, DoH/Mux/Fragment tuning, and V2rayN-grade 2-pass Keep-Alive Real Delay ping. |

---

## System Architecture

```mermaid
flowchart LR
    UI["Flutter Obsidian UI
(Windows x64 · Android)"]
    CTRL["CoreController & Engine Bridge
(Desktop Process / Android VpnService)"]
    RUST["oryvexcore (Rust)
Auto · WireGuard · MASQUE · MASQUE² · Gool · Towix"]
    CBYP["oryvex-bypass (C)
Local DPI Desync + DoH"]
    FOX["fox/core (Go)
4x Parallel H2/H3 Relay"]
    XRAY["Xray-core (Go)
VLESS · VMess · Trojan · SS"]
    EDGE["oryvex.top Edge Platform
Cloudflare Workers + D1 + Static Assets"]
    MIRROR["OryvexVirtualVP Mirror
GitHub Raw + jsDelivr Failover"]

    UI --> CTRL
    CTRL --> RUST
    CTRL --> CBYP
    CTRL --> FOX
    CTRL --> XRAY
    UI <--> EDGE
    EDGE <--> MIRROR
```

---

## Core Engineering Highlights

### 1. V2rayN-Grade 2-Pass Real Delay Ping & 8-Source GeoIP
- **2-Pass Keep-Alive Measurement:** Both live tunnel telemetry (`HttpsGet.measureRealPing`) and Xray batch probing (`XrayEngine._httpProxyDelayProbe`) warm the TLS socket on Pass 1, then measure pure 1-RTT `/generate_204` header latency on Pass 2 with a 2.2x median spike guard.
- **8-Source HTTPS GeoIP Failover:** Resolves exit IP, city, and country across `oryvex.top/api/geo` → `myip.oryvex.top/api` → 6 independent HTTPS mirrors (`ipwho.is`, `freeipapi.com`, `get.geojs.io`, `ipapi.co`, `ipinfo.io`, `reallyfreegeoip.org`).

### 2. Towix Multi-Transport Stealth & Zero-Leak City Matching
- **6-Hour Verified Exit Directory:** An automated SHA-pinned GitHub Actions workflow scans ~2,847 live relays across 52 countries, 155+ regions, and 200+ cities into `mirror/tor-exits-cities.json`.
- **Rust-Core Precision Routing:** Uses `8500ms` WebTunnel probe timeouts, `--tor-exit-ips` exact relay & `/24` subnet matching, and `--tor-exclude-ips` hard-blocking to prevent unwanted exit fallbacks.

### 3. Modern Inno Setup 6 Windows Installer & Space-Safe Auto-Updater
- **Inno Setup 6 Modern (`OryvexVPN.iss`):** High-DPI Windows 11 native setup wizard with crisp square header & obsidian welcome artwork, `lzma2/max` solid compression, Administrator elevation (`PrivilegesRequired=admin` + `requireAdministrator` app manifest), automatic running-process shutdown, and optional Windows Defender exclusions.
- **Space-Safe Windows Auto-Updater:** Validates downloaded installers (`>= 64 KB` + PE/MZ header), spawns an independent `%TEMP%` helper that handles usernames with spaces, unblocks the binary, and launches cleanly.

### 4. Fox 4x Parallel HTTP/2 Throughput Tuning
- Eliminates single-TCP bottlenecks in `fox/core` on high-RTT connections via `UpstreamConnections: 4`, `upstreamStreamWindow: 4 MiB`, and `defaultTunnelWriteBufSize: 256 KiB` (race-detector verified with `go test -race ./...`).

### 5. Obsidian Design System · 20 Dark Themes & Unified Admin Console
- **App UI:** Strict flat-matte zero-shadow design (`#08080A` obsidian canvas, 1px borders, 20 dynamic Dark + Accent palettes, and instant-open Setup Wizard with smooth IN/OUT transitions).
- **Web & Admin Platform:** `oryvex.top` and `admin.oryvex.top` share the same sticky Obsidian header, footer, D1-backed management console, Live Request IP Monitor, and zero-invocation Cloudflare Workers static asset offloading for `/notice/*`, `/maintenance/*`, `/changelogs/*`, and `/api/release`.

---

## Edge Platform & Public Mirror

| Endpoint / Source | URL | Role |
| --- | --- | --- |
| **Public Website & Downloads** | `https://oryvex.top/downloads` | Automatic OS/arch detection, signed download links & release verification |
| **Release Metadata API** | `https://oryvex.top/api/release` | Zero-invocation static JSON snapshot for instant in-app update checks |
| **Towix Exits API** | `https://oryvex.top/api/towix/exits` | Edge-cached (300s) verified Towix exit directory (`?cc=us` filter supported) |
| **Public Mirror (GitHub Raw)** | `https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/tor-exits-cities.json` | Direct failover mirror synced every 6 hours |
| **Public Mirror (jsDelivr CDN)** | `https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json` | Global CDN failover mirror |

---

## Repository Structure

```text
OryvexVPN/
├── oryvexcore/
│   ├── src/                      # Rust core engines, Arti Tor integration, endpoint scanner & CLI
│   └── bypass/                   # Native C DPI bypass engine (oryvex-bypass)
├── fox/
│   └── core/                     # Go 4x parallel HTTP/2 & HTTP/3 relay engine
├── apps/
│   ├── shared/                   # Shared Flutter UI, Obsidian 20-theme system, 2-pass ping & updater
│   │   └── assets/protocols/     # 9 unified glossy 48x48 SVG protocol icons + flags + offline fonts
│   ├── desktop-src/              # Windows desktop shell, tray integration & requireAdministrator manifest
│   └── android-src/              # Android VpnService, Kotlin native bridge & consistent keystore signing
├── installer/windows/            # Modern Inno Setup 6 installer (OryvexVPN.iss & build-installer.ps1)
├── oryvex-site-worker/           # Cloudflare Workers + D1 public site & unified Obsidian Admin Panel
├── fox-relay/                    # Personal Cloudflare Worker relay template for Fox
├── towix-relay/                  # Personal Cloudflare Worker relay template for Towix
├── mirror/                       # Verified 6-hour Towix exits directory (tor-exits-cities.json)
├── branding/                     # Official brand marks (oryvexcore-256.png)
└── tools/                        # sync_towix_exits.py & Python asset/route verification suite
```

---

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

### Modern Windows Installer (Inno Setup 6)
```powershell
powershell -ExecutionPolicy Bypass -File installer/windows/build-installer.ps1
```

### Towix Exits Directory Sync
```bash
python3 tools/sync_towix_exits.py   --out mirror/tor-exits-cities.json   --existing mirror/tor-exits-cities.json   --verify
```

### Cloudflare Site Worker (`oryvex-site-worker`)
```bash
cd oryvex-site-worker
npm ci
npm run typecheck
npx wrangler@4 deploy
```

---

## Automated CI & Verification

Every push to `main` is validated across **9 parallel GitHub Actions jobs**:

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

---

## License

Licensed under the **GNU Affero General Public License v3.0 (AGPL-3.0)** — see [LICENSE](LICENSE) for full terms.
