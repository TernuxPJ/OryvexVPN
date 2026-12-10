<div align="center">

<img src="branding/banner.svg" alt="OryvexVPN Banner" width="100%" />

<br />

<img src="branding/oryvexcore-256.png" alt="OryvexVPN Icon" width="96" height="96" />

# OryvexVPN

**Private, adaptive multi-route VPN & DPI-bypass client for Windows 10/11 (x64) and Android 7.0+ (ARM64 / ARMv7 / Universal APK).**

[![Website](https://img.shields.io/badge/Website-oryvex.top-2563EB?style=for-the-badge&logo=googlechrome&logoColor=white)](https://oryvex.top)
[![Releases](https://img.shields.io/badge/Downloads-Latest%20Release-1D4ED8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/TernuxPJ/OryvexVirtualVP/releases)
[![Engines](https://img.shields.io/badge/Routing%20Engines-11%20Built--In-0F172A?style=for-the-badge&logo=cloudflare&logoColor=60A5FA)](https://oryvex.top/protocols/)
[![Platforms](https://img.shields.io/badge/Platforms-Windows%20%7C%20Android-0F172A?style=for-the-badge&logo=windows11&logoColor=60A5FA)](https://oryvex.top/downloads/)
[![Privacy](https://img.shields.io/badge/Telemetry-Zero%20Trackers-10B981?style=for-the-badge&logo=shield&logoColor=white)](https://oryvex.top/privacy/)

[Downloads](https://oryvex.top/downloads/) · [11 Engines](#-11-adaptive-routing-engines) · [Astral Core](#-astral-core-engine) · [Reliability](#-connection-reliability--system-integration) · [Verify SHA-256](#-verify-your-download-sha-256) · [Oryvex Ecosystem](#-oryvex-ecosystem)

</div>

---

## Overview

**OryvexVPN** is an offline-first, Ink Obsidian & Royal Blue multi-protocol VPN client engineered for hostile and heavily filtered networks. Instead of locking you into a single protocol that can be throttled or blocked, OryvexVPN bundles **11 adaptive routing engines** — including the flagship **Astral Core** multi-carrier tunnel, **Towix** (53+ exit countries), **MASQUE / MASQUE² (MIM)**, **WireGuard**, **Gool**, **C11 DPI Bypass v2**, **Veylo** local shield, **Fox**, and **Xray** — inside a unified native experience on Windows and Android.

- **Zero Trackers & Offline-First Assets:** No third-party analytics, no ad SDKs, bundled typography and protocol icons, and signed SHA-256 checksums for every release binary.
- **Clean Android Packaging:** Minimal permissions (`REQUEST_INSTALL_PACKAGES` removed, `android:allowBackup="false"`) for cleaner Play Protect verification and transparent device security.
- **Automated Mirror & Directory Sync:** Scheduled GitHub Actions workflows continuously refresh Towix exits and **Astral Core** server directories across both the primary repository and the public mirror (`TernuxPJ/OryvexVirtualVP`).

---

## 11 Adaptive Routing Engines

| Icon | # | Engine | Transport / Architecture | Best For |
| :---: | :-: | :--- | :--- | :--- |
| <img src="apps/shared/assets/protocols/auto.svg" width="24" alt="Auto" /> | 1 | **Auto** | Smart adaptive failover across WireGuard, MASQUE, MASQUE², and Gool | One-click daily browsing when network conditions change |
| <img src="apps/shared/assets/protocols/wireguard.svg" width="24" alt="WireGuard" /> | 2 | **WireGuard** | High-speed modern UDP kernel/userspace tunnel | Lowest latency & maximum throughput on open UDP |
| <img src="apps/shared/assets/protocols/masque.svg" width="24" alt="MASQUE" /> | 3 | **MASQUE** | HTTP/3 (QUIC) & HTTP/2 HTTPS-camouflaged tunnel | Networks blocking UDP WireGuard while allowing HTTPS |
| <img src="apps/shared/assets/protocols/mim.svg" width="24" alt="MASQUE²" /> | 4 | **MASQUE² (MIM)** | Double-hop MASQUE-over-MASQUE routing | Extra hop isolation and resilient HTTPS tunneling |
| <img src="apps/shared/assets/protocols/gool.svg" width="24" alt="Gool" /> | 5 | **Gool** | WireGuard carried inside MASQUE encapsulation | Bypassing strict UDP/WireGuard DPI signatures |
| <img src="apps/shared/assets/protocols/bypass.svg" width="24" alt="Bypass" /> | 6 | **Bypass** | Zero-hop C11 DPI Bypass v2 with encrypted DoH | Direct-speed SNI/DPI unblocking without remote VPN hop |
| <img src="apps/shared/assets/protocols/veylo.svg" width="24" alt="Veylo" /> | 7 | **Veylo** | Serverless local shield (Per-App Firewall, DoH/DoT/ODoH/DNSCrypt, offline blocklists) | Local DNS encryption, ad/tracker blocking & app firewall |
| <img src="apps/shared/assets/protocols/fox.svg" width="24" alt="Fox" /> | 8 | **Fox** | Native Firefox Account VPN integration with personal relay support | Using existing Firefox VPN accounts inside OryvexVPN |
| <img src="apps/shared/assets/protocols/towix.svg" width="24" alt="Towix" /> | 9 | **Towix** | Full-auto obfuscated engine with warm-cache fast resume & **53+ exit countries** | Deep censorship evasion with instant country switching |
| <img src="apps/shared/assets/protocols/xray.svg" width="24" alt="Xray" /> | 10 | **Xray** | VLESS, VMess, Trojan, Shadowsocks, Reality & subscription importer | Importing personal or community Xray / Reality configs |
| <img src="apps/shared/assets/protocols/astral.svg" width="24" alt="Astral" /> | 11 | **Astral** | Multi-carrier (**MASQUE / WireGuard / Gool / MIM**) + **Astral Core** (**25+ exit countries**) | Maximum flexibility with carrier switching, TLS fragmentation & live country flags |

---

## Astral Core Engine

**Astral** brings the full power of **OryvexPulse** directly into **OryvexVPN** as a first-class native routing engine:

- **4 Selectable Carriers Inside the Card:** Switch instantly between **MASQUE**, **WireGuard**, **Gool**, and **MIM** directly inside the Astral connection card without leaving the Home screen.
- **25+ Exit Countries with Real Flags:** Searchable country picker displaying country flags and live node counts, synced automatically from `mirror/astral-countries.json` via jsDelivr, GitHub Raw, and `oryvex.top` fallbacks.
- **Pulse-Grade Tuning & Dedicated Settings Section:** Configure **Astral Core Mode**, **MASQUE Transport (`H2` / `H3`)**, **TLS ClientHello Fragmentation**, **Custom SNI**, **IP Stack (`IPv4` / `IPv6` / `Dual`)**, **Scan Profile**, and **Noize** options directly from the card or in **Settings → Astral**.
- **Automated 12-Hour Mirror Sync:** `.github/workflows/update-astral-servers.yml` refreshes `mirror/astral-servers.dat` and `mirror/astral-countries.json` every 12 hours and publishes them to both `TernuxPJ/OryvexVPN` and `TernuxPJ/OryvexVirtualVP`.

---

## Connection Reliability & System Integration

| Capability | Windows 10/11 (x64) | Android 7.0+ (APK) |
| :--- | :--- | :--- |
| **Tunnel Layer** | Native WinTUN interface + local SOCKS5/HTTP system proxy | Full-device Android `VpnService` with per-app split tunneling |
| **Zero Port Conflicts** | Auto-kills stale core processes & dynamically picks OS free ports outside Hyper-V / WSL2 `excludedportrange` | Clean isolated local socket allocation per session |
| **Pre-Connect Verification** | **Test Real Connection: ON / OFF** pill toggle directly under the Connect button | **Test Real Connection: ON / OFF** pill toggle directly under the Connect button |
| **Smart Direct Routing** | Built-in `.ir` & LAN bypass rules + per-engine compatibility list | Global `.ir` direct routing + per-app include/exclude rules |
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
│   ├── shared/              # Flutter UI, 11-engine controller, Astral Core & protocol assets
│   ├── windows-src/         # Windows desktop runner, WinTUN & system proxy bridge
│   └── android-src/         # Android VpnService, per-app split tunnel & clean manifest
├── mirror/                  # Automated Astral Core & Towix server/country directories
├── site/
│   ├── gh-pages-src/        # Static site generator for oryvex.top (11 engines + live releases)
│   └── api/                 # Cloudflare Worker + MyIP diagnostic backend
├── branding/                # Ink Obsidian & Royal Blue logos, icons & hero banners
└── .github/workflows/       # Automated builds, live site deploys & 12h Astral mirror sync
```

---

## Oryvex Ecosystem

| Project | Platform | Role | Links |
| :--- | :--- | :--- | :--- |
| **OryvexVPN** | Windows 10/11 & Android 7.0+ | Flagship multi-route VPN & DPI-bypass client with 11 built-in routing engines | [Website](https://oryvex.top) · [GitHub](https://github.com/TernuxPJ/OryvexVPN) · [Releases](https://github.com/TernuxPJ/OryvexVirtualVP/releases) |
| **OryvexPulse** | Windows · macOS · Linux | Native Rust desktop adaptive tunnel & **Astral Core** launcher with auto-port & system proxy | [GitHub](https://github.com/TernuxPJ/OryvexPulse) · [Releases](https://github.com/TernuxPJ/OryvexPulse/releases) |
| **OryvexSNI** | Windows · macOS · Linux (x64 / ARM64) | High-speed Rust TLS/SNI spoofing, clean-endpoint scanner & DPI bypass toolkit | [GitHub](https://github.com/TernuxPJ/OryvexSNI) · [Releases](https://github.com/TernuxPJ/OryvexSNI/releases) |
| **OryvexVirtualVP** | Public Mirror | Automated public mirror for release manifests, Towix exits & Astral Core directories | [GitHub](https://github.com/TernuxPJ/OryvexVirtualVP) · [Releases](https://github.com/TernuxPJ/OryvexVirtualVP/releases) |

---

<div align="center">

**© 2026 OryvexVPN** · *Ink Obsidian & Royal Blue · Zero Trackers*

</div>
