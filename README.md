<div align="center">

<img src="branding/oryvexcore-256.png" alt="OryvexVPN logo" width="128" height="128" />

# OryvexVPN

**Fast, censorship-resistant multi-route VPN for Windows & Android**

[![Website](https://img.shields.io/badge/Website-oryvex.top-2563eb?style=for-the-badge)](https://oryvex.top)
[![Platforms](https://img.shields.io/badge/Platforms-Windows%2010%2F11%20%C2%B7%20Android%207%2B-51c672?style=for-the-badge)](https://oryvex.top/downloads)
[![Protocols](https://img.shields.io/badge/Protocols-9%20Built--In-3b82f6?style=for-the-badge)](https://oryvex.top/protocols)
[![License](https://img.shields.io/badge/License-AGPL--3.0-20232a?style=for-the-badge)](LICENSE)

</div>

**OryvexVPN** is a native, zero-log multi-route VPN client for **Windows 10/11 (x64)** and **Android 7.0+ (ARM64 & ARMv7)**. Built around a Rust networking core (`oryvexcore`), a C DPI-bypass engine, a Go Fox core, a full Xray/V2Ray client suite, and a shared Flutter interface, it adapts automatically to ISP throttling, UDP blocks, and deep packet inspection.

---

## Built-In Connections (9 Routes)

| Route | Transport / Engine | Best For | Exit Location | Account Required |
| :--- | :--- | :--- | :--- | :---: |
| **Auto** | WireGuard → MASQUE → MASQUE² → Gool | Everyday use — probes routes and locks onto the first working tunnel | Nearest Edge | No |
| **WireGuard** | Kernel-grade UDP tunnel | Lowest latency and highest speed on open networks | Nearest Edge | No |
| **MASQUE** | HTTP/2 (TCP) or HTTP/3 (QUIC) over TLS | Networks that throttle UDP or block standard VPN handshakes | Nearest Edge | No |
| **MASQUE²** | Double-hop MASQUE-in-MASQUE | Strict filtering and a separate exit address | Nearest Edge | No |
| **Gool** | WireGuard carried inside MASQUE | WireGuard speed disguised inside standard HTTPS | Nearest Edge | No |
| **Towix** | **Towix Core** (Arti Tor + WebTunnel HTTPS bridges + **optional Cloudflare Relay**) | Heavy censorship, warm-cache fast resume, and **30 top exit countries** | Auto / Fastest / Top 30 Countries | No |
| **Bypass** | Zero-hop local DPI ClientHello reshaping | Direct speed past SNI / DNS filters without changing IP | Direct (No IP Change) | No |
| **Fox** | Unofficial Mozilla VPN client + personal Cloudflare Relay | Existing Firefox Account VPN users with country selection | Select Country | Firefox Account |
| **Xray** | **Xray / V2Ray** (VLESS, VMess, Trojan, Shadowsocks, WireGuard, SOCKS, HTTP, JSON & Subscriptions) | Custom configs imported via Clipboard, QR Code, File, or Subscription URL with real ping test, Fragment, Mux & Iran Direct | Your Server | Your Config |

> Fox is an unofficial Firefox Account VPN client. It is independent of Mozilla and is not endorsed or supported by Mozilla.

---

## Core Highlights

- **Towix Core Fast-Resume, Windows 100 ns FILETIME Fix & Optional Cloudflare Relay:** Encapsulates encrypted multi-hop traffic inside standard HTTPS streams on port 443 via bundled `lyrebird` binaries on both Windows and Android. Includes a patched vendored `saturating-time 0.4.0` (`oryvexcore/vendor/saturating-time`) fixing the upstream Windows `FILETIME` 100 ns infinite loop during consensus parsing, strict TLS verification, warm-cache fast resume, and an **optional personal Cloudflare Worker Relay** (`/wt/<secret>/<host>/<path>`) deployable in one click directly from the Towix card.
- **Scalloped Electric Connect Button & Sidebar Latency Telemetry:** Smooth rotating Material-3-Expressive scalloped orb with live Electric border animation, Emerald Green **Connected** state, dedicated **My Location** map card, and a persistent **Latency / Ping** widget in the desktop sidebar (and on mobile Connect).
- **In-App Update Downloader (Pause/Resume + File Location):** Downloads platform updates directly inside OryvexVPN with smooth animated state transitions (**Downloading** → **Paused** → **Downloaded**), HTTP `Range` pause/resume, saved file path with copy & **Open Folder**, and clean UAC-safe Windows installer handoff / Android `FileProvider` APK install.
- **Offline Typography & Persian RTL/LTR Support:** Bundles `InterDisplay`, `Inter`, `JetBrainsMono`, and `Vazirmatn` locally in both the Flutter apps and `oryvex.top` with automatic RTL/LTR direction detection for Persian notices and subscription names while keeping the UI in English.
- **Full Xray & V2Ray Suite (`Xray`):** Supports VLESS (TLS, Reality, XTLS-Vision, ECH), VMess, Trojan, Shadowsocks, WireGuard, SOCKS, HTTP, raw JSON, and scrollable horizontal Subscription tabs with mouse-wheel/drag/arrow navigation, live HTTP delay testing, and Iran Direct / DoH / MTU / Mux / Fragment controls.
- **Fox Personal Cloudflare Relay:** One-click scoped Cloudflare Worker deployment (`fox-relay/worker.js` / `oryvex.top/fox-relay-worker.js`) with embedded fallback template, `?secret=` / `?key=` compatibility, and live health checks.
- **Live Edge Portal (`oryvex.top` & `myip.oryvex.top`):** Powered by Cloudflare Workers + D1 (`oryvex-site-worker/`) for direct downloads, live notices, changelogs, status, 257-country locations, and zero-API-key dark maps.

---

## Downloads & Releases

Official releases are published at **[https://oryvex.top/downloads](https://oryvex.top/downloads)** and via GitHub Actions:

- **Windows 10 / 11 (x64):** `OryvexVPN-Setup-<version>-x64.exe`
- **Android 7.0+ Universal APK (ARM64 + ARMv7):** `OryvexVPN-android-universal.apk`
- **Android Per-ABI APKs:** `OryvexVPN-android-arm64-v8a.apk` and `OryvexVPN-android-armeabi-v7a.apk`

---

## Unified CI/CD & Release Signing

- **Single-File CI (`.github/workflows/ci.yml`):** Verifies Go Fox Core, Rust Core & C Bypass, Windows PowerShell & NSIS installer compilation, Flutter Shared/Android/Desktop (`--fatal-infos --fatal-warnings`), Worker & D1 audit, Windows/Android Xray-core download checks, and live Tor/Towix pre-bootstrap tests on both Ubuntu and Windows (`x86_64-pc-windows-msvc` with NASM).
- **Android Signing:** Configure `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASSWORD` as repository secrets.
- **Windows Signing:** Configure `WINDOWS_PFX_BASE64` and `WINDOWS_PFX_PASSWORD` as repository secrets for Authenticode signing.

---

## License

OryvexVPN is licensed under **AGPL-3.0**. The bundled Fox core retains its upstream **GPL-3.0** license and notices in `fox/core`. Third-party font and flag attributions are included in `site/assets/fonts/OFL.txt` and `site/assets/flags/ATTRIBUTION.md`.

<div align="center">

Made by **Muvixo** · [oryvex.top](https://oryvex.top)

</div>
