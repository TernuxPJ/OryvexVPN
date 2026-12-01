<div align="center">

<img src="branding/oryvexcore-256.png" alt="OryvexVPN logo" width="128" height="128" />

# OryvexVPN

**Fast, censorship-resistant multi-route VPN for Windows & Android**

[![Website](https://img.shields.io/badge/Website-oryvex.top-2563eb?style=for-the-badge)](https://oryvex.top)
[![Platforms](https://img.shields.io/badge/Platforms-Windows%2010%2F11%20%C2%B7%20Android%207%2B-51c672?style=for-the-badge)](https://oryvex.top/downloads)
[![Protocols](https://img.shields.io/badge/Protocols-10%20Built--In-3b82f6?style=for-the-badge)](https://oryvex.top/protocols)
[![License](https://img.shields.io/badge/License-AGPL--3.0-20232a?style=for-the-badge)](LICENSE)

</div>

**OryvexVPN** is a native, zero-log multi-route VPN client for **Windows 10/11 (x64)** and **Android 7.0+ (ARM64 & ARMv7)**. Built around a Rust networking core (`oryvexcore`), a C DPI-bypass engine, a Go Fox core, and a shared Flutter interface with a Solar System UI, it adapts automatically to ISP throttling, UDP blocks, and deep packet inspection.

---

## Built-In Connection Routes (10 Protocols)

| Route | Transport / Engine | Best For | Exit Location | Account Required |
| :--- | :--- | :--- | :--- | :---: |
| **Auto** | WireGuard → MASQUE → MASQUE² → Gool | Everyday use — probes routes and locks onto the first working tunnel | Nearest / Select Country | No |
| **WireGuard** | Kernel-grade UDP tunnel | Lowest latency and highest speed on open networks | Nearest / Select Country | No |
| **MASQUE** | HTTP/2 (TCP) or HTTP/3 (QUIC) over TLS | Networks that throttle UDP or block standard VPN handshakes | Nearest / Select Country | No |
| **MASQUE²** | Double-hop MASQUE-in-MASQUE | Strict filtering and a separate exit address | Nearest / Select Country | No |
| **Gool** | WireGuard carried inside MASQUE | WireGuard speed disguised inside standard HTTPS | Nearest / Select Country | No |
| **Towix** | **Towix Core** (full-auto multi-hop HTTPS bridges) | Heavy censorship, maximum anonymity, and **76+ exit countries** | Auto / Fastest / 76+ Countries | No |
| **Psynex** | **Psynex Core** (obfuscated multi-transport tunnel) | Restrictive ISPs, fast failover, and multi-region routing | Auto / Select Country | No |
| **Astral** | **Astral Core** (stealth adaptive relay tunnel) | Deep-packet inspection and strict firewall evasion | Auto / Select Country | No |
| **Bypass** | Zero-hop local DPI ClientHello reshaping | Direct speed past SNI / DNS filters without changing IP | Direct (No IP Change) | No |
| **Fox** | Unofficial Mozilla VPN client + optional Cloudflare relay | Existing Firefox Account VPN users with country selection | Select Country | Firefox Account |

> Fox is an unofficial Firefox Account VPN client. It is independent of Mozilla and is not endorsed or supported by Mozilla.

---

## Core Highlights

- **Towix Core Fast-Resume & Exit Ping:** Encapsulates encrypted multi-hop traffic inside standard HTTPS streams on port 443 via bundled Towix transport binaries on both Windows and Android. Probes bridges in parallel, caches working bridges for fast reconnects, rotates automatically on stalls, and supports **Auto**, **Fastest**, or any of **76+ exit countries** with parallel exit-node ping testing.
- **2-Mode Exit Selection & Unified Country Modal:** Switch between **Nearest (Direct)** for maximum speed or **Select Country** on Auto, WireGuard, MASQUE, MASQUE², and Gool, using the same unified searchable country picker across every route (including Fox, Towix, Psynex, and Astral).
- **Android Whole-Device VPN, Quick Settings Tile & Native Notifications:** Routes every app through `hev-socks5-tunnel` with real-time bidirectional sync between the Quick Settings tile and app UI, plus native Android push notifications whenever a new app update or live portal notice arrives.
- **Windows Native Desktop & System Tray:** Runs completely silently in the background (zero console/CMD windows), providing SOCKS5 (`127.0.0.1:1819`), optional HTTP CONNECT proxy, automatic system proxy toggle, and minimize-to-tray support.
- **Fox Personal Cloudflare Relay:** Deploy a personal Cloudflare Worker directly from **Connect → Fox** or **Settings → Fox connection** so sign-in stays reachable on restricted networks. Your API token stays strictly in memory and is never written to disk.
- **Live Edge Portal (`oryvex.top`):** Powered by Cloudflare Workers + D1 (`oryvex-site-worker/`) with a flat Solar System UI for direct downloads, live notices, changelogs, status, and per-route Bypass Lists.

---

## Downloads & Releases

Official releases are published at **[https://oryvex.top/downloads](https://oryvex.top/downloads)** and via GitHub Actions:

- **Windows 10 / 11 (x64):** `OryvexVPN-Setup-<version>-x64.exe`
- **Android 7.0+ Universal APK (ARM64 + ARMv7):** `OryvexVPN-android-universal.apk`
- **Android Per-ABI APKs:** `OryvexVPN-android-arm64-v8a.apk` and `OryvexVPN-android-armeabi-v7a.apk`

---

## Interactive Preview & Website Assets

- The static site assets live in `site/` (with an interactive browser simulation at `site/preview/index.html`) and share the exact same bundled fonts, flags, and protocol icons as the native apps.
- The production edge portal and admin console live in `oryvex-site-worker/` and deploy to **[https://oryvex.top](https://oryvex.top)**.

---

## Release Signing & CI

- **Automatic Builds:** Pushing to `main` runs Rust Core, C Bypass, Go Fox Core, Towix & Psynex transport builds, Flutter tests, Windows x64 installer builds, and Android APK builds (skip tagging with `[skip release]`).
- **Android Signing:** Configure `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD` as repository secrets for production releases.
- **Windows Signing:** Configure `WINDOWS_PFX_BASE64` and `WINDOWS_PFX_PASSWORD` as repository secrets for Authenticode signing.

---

## License

OryvexVPN is licensed under **AGPL-3.0**. The bundled Fox core retains its upstream **GPL-3.0** license and notices in `fox/core`. Third-party font and flag attributions are included in `site/assets/fonts/OFL.txt` and `site/assets/flags/ATTRIBUTION.md`.

<div align="center">

Made by **Muvixo** · [oryvex.top](https://oryvex.top)

</div>
