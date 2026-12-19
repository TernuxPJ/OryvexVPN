<div align="center">

<img src="branding/banner.png" alt="OryvexVPN Banner" width="100%" />

<br />

<img src="branding/oryvexcore-256.png" alt="OryvexVPN Icon" width="96" height="96" />

# OryvexVPN

**Private, adaptive multi-route VPN & DPI-bypass client for Windows 10/11 (x64) and Android 7.0+ (ARM64 / ARMv7 / Universal APK).**

[![Website](https://img.shields.io/badge/Website-oryvex.top-2563EB?style=for-the-badge&logo=googlechrome&logoColor=white)](https://oryvex.top)
[![Releases](https://img.shields.io/badge/Downloads-Latest%20Release-1D4ED8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/TernuxPJ/OryvexVirtualVP/releases)
[![Engines](https://img.shields.io/badge/Routing%20Engines-15%20Built--In-0F172A?style=for-the-badge&logo=cloudflare&logoColor=60A5FA)](https://oryvex.top/protocols/)
[![Platforms](https://img.shields.io/badge/Platforms-Windows%20%7C%20Android-0F172A?style=for-the-badge&logo=windows11&logoColor=60A5FA)](https://oryvex.top/downloads/)
[![Privacy](https://img.shields.io/badge/Telemetry-Zero%20Trackers-10B981?style=for-the-badge&logo=shield&logoColor=white)](https://oryvex.top/privacy/)

[Downloads](https://oryvex.top/downloads/) · [15 Engines](#-15-adaptive-routing-engines) · [SHARD Engine](#-shard-engine--5000-node-auto-pool) · [Astral Core](#-astral-core-engine) · [Wildcard Whitelist](#-global-wildcard-whitelist--direct-routing) · [Verify SHA-256](#-verify-your-download-sha-256)
- **Umbra**: Multi-hop shadow tunnel pairing your choice of outer carrier (`MASQUE`, `Gool`, `WireGuard`, or `MIM`) with an encrypted inner shadow relay, custom MASQUE SNI, TLS fragmentation, obfuscation, and 74+ exit countries.

</div>

---

## Overview

**OryvexVPN** is an offline-first, multi-protocol VPN client with **20 curated flat themes** engineered for hostile and heavily filtered networks. Instead of locking you into a single protocol that can be throttled or blocked, OryvexVPN bundles **14 adaptive routing engines** — including **SHARD** (mirror-synced VLESS/Trojan pool + 50 live Cloudflare edges + real-test failover), **Astral Core**, **Towix** (53+ exit countries), **MASQUE / MASQUE² (MIM)**, **WireGuard**, **Gool**, **C11 DPI Bypass v2**, **Veylo** local shield, **Fox**, **Xray**, **SNI Spoofing**, and **MITM Domain Fronting** — inside a unified native experience on Windows and Android.
- **Xray Real Ping, SpeedTest & MixedTest**: v2rayN-style multi-inbound (`mixed`) testing with ordered 1-by-1 or batched probing, automatic batch-halving fallback, streaming `MB/s` download SpeedTest, Clean Failed, and instant Stop cancellation.

- **Zero Trackers & 3-Layer Offline-First Assets:** No third-party analytics, no ad SDKs, bundled fonts, protocol icons, and built-in offline mirror snapshots (`apps/shared/assets/builtin/`) with atomic disk cache updates and signed SHA-256 checksums.
- **Clean Android Packaging:** Minimal permissions (`REQUEST_INSTALL_PACKAGES` removed, `android:allowBackup="false"`) for cleaner Play Protect verification and transparent device security.
- **Windows System Proxy & Android VpnService:** Local SOCKS5/HTTP system proxy on Windows and full-device Android `VpnService` with per-app split tunneling across all 15 engines.
- **Discord Rich Presence (Windows IPC + Optional Android Gateway):** Enabled by default on Windows via official local Discord IPC (no login required), showing live connection status (`Disconnected` / `Connected`), active engine & `(TUN)` badge, exit city/country, country flag, elapsed timer, and full privacy toggles under **Settings → System**.
- **Automated 6-Hour Mirror & Directory Sync:** A Cloudflare Cron Worker (`scheduler/worker.js`) dispatches all 6 refresh workflows every 6 hours across both `TernuxPJ/OryvexVPN` and `TernuxPJ/OryvexVirtualVP`.

---

## 15 Adaptive Routing Engines

| Icon | # | Engine | Transport / Architecture | Best For |
| :---: | :-: | :--- | :--- | :--- |
| <img src="apps/shared/assets/protocols/auto.svg" width="24" alt="Auto" /> | 1 | **Auto** | Smart adaptive failover across WireGuard, MASQUE, MASQUE², and Gool | One-click daily browsing when network conditions change |
| <img src="apps/shared/assets/protocols/wg.svg" width="24" alt="WireGuard" /> | 2 | **WireGuard** | High-speed modern UDP kernel/userspace tunnel | Lowest latency & maximum throughput on open UDP |
| <img src="apps/shared/assets/protocols/masque.svg" width="24" alt="MASQUE" /> | 3 | **MASQUE** | HTTP/3 (QUIC) & HTTP/2 HTTPS-camouflaged tunnel | Networks blocking UDP WireGuard while allowing HTTPS |
| <img src="apps/shared/assets/protocols/mim.svg" width="24" alt="MASQUE²" /> | 4 | **MASQUE² (MIM)** | Double-hop MASQUE-over-MASQUE routing | Extra hop isolation and resilient HTTPS tunneling |
| <img src="apps/shared/assets/protocols/gool.svg" width="24" alt="Gool" /> | 5 | **Gool** | WireGuard carried inside MASQUE encapsulation | Bypassing strict UDP/WireGuard DPI signatures |
| <img src="apps/shared/assets/protocols/bypass.svg" width="24" alt="Bypass" /> | 6 | **Bypass** | Zero-hop C11 DPI Bypass v2 with encrypted DoH | Direct-speed SNI/DPI unblocking without remote VPN hop |
| <img src="apps/shared/assets/protocols/veylo.svg" width="24" alt="Veylo" /> | 7 | **Veylo** | Serverless local shield (Per-App Firewall, DoH/DoT/ODoH/DNSCrypt, offline blocklists) | Local DNS encryption, ad/tracker blocking & app firewall |
| <img src="apps/shared/assets/protocols/fox.svg" width="24" alt="Fox" /> | 8 | **Fox** | Native Firefox Account VPN integration with personal relay support | Using existing Firefox VPN accounts inside OryvexVPN |
| <img src="apps/shared/assets/protocols/towix.svg" width="24" alt="Towix" /> | 9 | **Towix** | Full-auto obfuscated engine with warm-cache fast resume & **53+ exit countries** | Deep censorship evasion with instant country switching |
| <img src="apps/shared/assets/protocols/xray.svg" width="24" alt="Xray" /> | 10 | **Xray** | VLESS, VMess, Trojan, Shadowsocks, Reality & subscription importer | Importing personal or community Xray / Reality configs |
| <img src="apps/shared/assets/protocols/shard.svg" width="24" alt="SHARD" /> | 11 | **SHARD** | 22-source VLESS/Trojan pool (up to 5,000 nodes) × 50 live Cloudflare edges, 8-wave progressive failover & real-test verification | Zero-config high-resilience Xray access with automatic real-connection verification |
| <img src="apps/shared/assets/protocols/astral.svg" width="24" alt="Astral" /> | 12 | **Astral** | Multi-carrier (**MASQUE / WireGuard / Gool / MIM**) + **Astral Core** (**45+ exit countries**) | Maximum flexibility with carrier switching, TLS fragmentation & live country flags |
| <img src="apps/shared/assets/protocols/snispoof.svg" width="24" alt="SNI Spoofing" /> | 13 | **SNI Spoofing** | Packet-level fake TLS `ClientHello` SNI injection (**WinDivert / raw socket** + Xray chain) with 50 Mirror + Built-in clean SNIs | Bypassing SNI-based DPI firewalls or chaining VLESS/VMess/Trojan behind spoofed SNIs |
| <img src="apps/shared/assets/protocols/mitm.svg" width="24" alt="MITM" /> | 14 | **MITM** | Local **Xray v26** TLS-repack Domain Fronting with 10-year Windows & Android Root CA, 12 DoH servers & clean Google IP scanner | Direct ISP-speed YouTube, Google, Instagram, GitHub & Reddit without external VPN servers |
| <img src="apps/shared/assets/protocols/umbra.svg" width="24" alt="Umbra" /> | 15 | **Umbra** | Double-hop **Outer Carrier + Shadow Relay** chain (`MASQUE / WG / Gool / MIM` + 74+ exit countries) | Maximum censorship resistance & IP anonymity |

---

## SHARD Engine & 5000-Node Auto-Pool

- **22-Source Automated Pool (`update-shard-pool.yml`):** Fetches and deduplicates up to **5,000** healthy VLESS/Trojan nodes (CDN + Direct/Reality) with shrink-protection (`MIN_HEALTHY_NODES = 300`) and live TLS-443 probing across **50** multi-subnet Cloudflare edges every 6 hours.
- **Zero-Lag Real-Test Failover:** Bounded O(1) candidate queue (240 per round), 8-wave progressive racing (up to 384 candidates across 2 rounds), 15-minute failed-node cooldown, 12-node recent-winner instant reconnect, and strict real-connection verification (HTTP 204 through Xray on Desktop; real TLS handshake on Android) — never fakes a dead connection.
- **3-Layer Offline-First Sync:** Loads local atomic disk cache first, seeds from bundled `assets/builtin/` on fresh offline installs, and updates silently from `oryvex.top` → `OryvexVirtualVP`.

---

## MITM Domain Fronting Engine

- **Serverless Local TLS Repacking (`Xray v26.11.9`):** Intercepts HTTPS locally for Google, YouTube, Instagram, GitHub, Reddit, and Fastly and re-encrypts outbound with clean fronted SNIs, TLS fragmentation, and DoH (`h2c://`) — zero external VPN server bottlenecks.
- **Built-In Windows & Android Root CA Manager:** Generates a local 10-year `OryvexVPN MITM CA` certificate (`mycert.crt` / `mycert.key`) right on your device, with one-click Windows Trusted Root Store install/remove (`certutil`), native Android `KeyChain` installer, and `.crt` export.
- **6-Hour Mirror & Built-In Sync (`update-mitm-config.yml`):** Automatically probes clean Google IPs and DoH resolvers every 6 hours, syncing `mirror/mitm-config.json` and `apps/shared/assets/builtin/mitm-config.json` across both repositories.

---

## Astral Core Engine

**Astral** brings the full power of **OryvexPulse** directly into **OryvexVPN** as a first-class native routing engine:

- **4 Selectable Carriers Inside the Card:** Switch instantly between **MASQUE**, **WireGuard**, **Gool**, and **MIM** directly inside the Astral connection card.
- **45+ Exit Countries with Real Flags:** Searchable country picker synced automatically from `mirror/astral-countries.json` via `oryvex.top`, jsDelivr, and GitHub Raw fallbacks.
- **Pulse-Grade Tuning:** Configure **Astral Core Mode**, **MASQUE Transport (`H2` / `H3`)**, **TLS ClientHello Fragmentation**, **Custom SNI**, **IP Stack (`IPv4` / `IPv6` / `Dual`)**, and **Noize** options directly from **Settings → Astral**.

---

## Global Wildcard Whitelist & Direct Routing

Applied uniformly across **all 15 engines** (Rust `oryvexcore`, Xray, SHARD Full Tunnel & Smart Split, and Windows WinINet proxy overrides):

- **Subdomain Wildcards (`*.`):** `*.digikala.com`, `*.ir`, `*.shaparak.ir` match both the root domain and every subdomain (`a.digikala.com`, `x.y.digikala.com`).
- **Mid/Multi Wildcard Globs:** `*.google.*`, `api-*.bank.ir`, `*shaparak*` compile automatically to anchored case-insensitive regex rules in both Rust and Xray/SHARD.
- **URL Auto-Normalization & IP/CIDR:** Pasted links (`https://sub.snapp.ir/ride`), `full:exact.com`, `keyword:word`, `regexp:...`, and `192.168.0.0/16` work out of the box, with one-tap wildcard preset chips in **Settings → Whitelist**.

---

## Connection Reliability & System Integration

| Capability | Windows 10/11 (x64) | Android 7.0+ (APK) |
| :--- | :--- | :--- |
| **Tunnel Layer** | Local SOCKS5/HTTP system proxy (WinINet) | Full-device Android `VpnService` with per-app split tunneling |
| **Zero Port Conflicts** | Auto-kills stale core processes & dynamically picks OS free ports outside Hyper-V / WSL2 `excludedportrange` | Clean isolated local socket allocation per session |
| **Pre-Connect Verification** | **Test Real Connection: ON / OFF** pill toggle directly under the Connect button | **Test Real Connection: ON / OFF** pill toggle directly under the Connect button |
| **Wildcard Direct Routing** | Global `.ir`, LAN & custom `*.` wildcard whitelist across all 15 engines + WinINet overrides | Global `.ir`, LAN & custom `*.` wildcard whitelist + per-app include/exclude rules |
| **Auto-Update & Mirrors** | Signed installer + SHA-256 manifest verification | Mirror update checks without `REQUEST_INSTALL_PACKAGES` |

---

## Verify Your Download (SHA-256)

Every official release publishes a separate `.sha256` checksum manifest alongside the binaries on [oryvex.top/downloads](https://oryvex.top/downloads/) and [GitHub Releases](https://github.com/TernuxPJ/OryvexVirtualVP/releases).

**Windows (PowerShell):**
```powershell
Get-FileHash .\OryvexVPN-Setup-x64.exe -Algorithm SHA256
```

**Android / Termux / Linux:**
```bash
sha256sum OryvexVPN-arm64-v8a.apk
```

---

## Repository Layout

```text
OryvexVPN/
├── apps/
│   ├── shared/              # Flutter UI (20 themes), 15-engine controller, SHARD, Astral Core & offline builtin assets
│   ├── windows-src/         # Windows desktop runner, system proxy bridge
│   └── android-src/         # Android VpnService, per-app split tunnel & clean manifest
├── oryvexcore/              # Rust multi-protocol core with wildcard --route-direct / --route-block
├── snispoof/                # Rust packet-level TLS/SNI spoofing engine & SNI scanner
├── scheduler/               # 6-hour Cloudflare Cron Worker (oryvex-scheduler)
├── mirror/                  # Automated SHARD pool/policy, network-config, Astral Core & Towix directories
├── site/
│   ├── gh-pages-src/        # Static site generator for oryvex.top (15 engines + live releases)
│   └── api/                 # Cloudflare Worker + MyIP diagnostic backend
├── branding/                # Logos, icons & hero banners
└── .github/workflows/       # CI/CD, signed builds, site deploys & 6h SHARD/Astral/Towix/Config mirror sync
```

## Remote Share & Tools

- **Remote Share (Serverless AnyDesk-Style VPN Relay):** 100% protocol-agnostic VPN sharing over bundled `xray` (VLESS + WS) & `cloudflared` (TryCloudflare) with offline AES-256-GCM + Base58 invite codes (`RS-...`), real `CF-Connecting-IP` unique client counting, Max Users / Kick / Block controls, instant Kill Switch, and Smart Clean-IP Modal fallback.
- **Tools — Cloudflare IP Scanner:** Modular plugin-based `Tools` section featuring a concurrent TCP+TLS Handshake Cloudflare IPv4/IPv6 scanner with Jitter, Packet Loss, Download Speed Test, TXT/CSV/JSON export/import, live mirror sync (`mirror/cloudflare-ip-ranges.json`) + built-in offline fallback, and 1-click handoff to Remote Share.
