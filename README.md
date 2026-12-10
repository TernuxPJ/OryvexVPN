# OryvexVPN

Private, adaptive multi-route VPN & DPI-bypass client for **Windows 10/11 (x64)** and **Android 7.0+ (ARM64 / ARMv7 / Universal APK)**.

## 11 Built-In Connection Engines

| # | Engine | Description |
|---|---|---|
| 1 | **Auto** | Smart adaptive failover across WireGuard, MASQUE, MASQUE², and Gool |
| 2 | **WireGuard** | High-speed UDP kernel/userspace tunnel |
| 3 | **MASQUE** | HTTP/3 & HTTP/2 HTTPS-camouflaged tunnel |
| 4 | **MASQUE² (MIM)** | Double-hop MASQUE-over-MASQUE routing |
| 5 | **Gool** | WireGuard carried inside MASQUE |
| 6 | **Bypass** | Zero-hop C11 DPI Bypass v2 with encrypted DoH |
| 7 | **Veylo** | Serverless local shield (Per-App Firewall, DoH/DoT/ODoH/DNSCrypt, offline blocklists) |
| 8 | **Fox** | Firefox Account VPN integration with personal relay support |
| 9 | **Towix** | Full-auto obfuscated engine with warm-cache fast resume & 53+ exit countries |
| 10 | **Xray** | VLESS, VMess, Trojan, Shadowsocks, Reality & subscription importer |
| 11 | **Astral** | Multi-carrier (**MASQUE / WireGuard / Gool / MIM**) + **Astral Core** 25+ exit countries with flags, TLS fragmentation, custom SNI, and live mirror server sync |

## Key Highlights
- **Zero Port Conflicts on Windows:** Auto-kills stale cores and automatically switches Hyper-V / WSL2 `excludedportrange` or busy ports to guaranteed-free OS random ports.
- **Before Connect: Test Real Connection (ON / OFF):** Toggle real end-to-end tunnel verification directly from the Home screen.
- **Clean Android Packaging:** Zero unnecessary install permissions (`REQUEST_INSTALL_PACKAGES` removed) for cleaner Play Protect verification.
- **Automated Mirror Sync:** Scheduled workflows keep Towix exits and **Astral Core** server directories (`mirror/astral-countries.json` & `mirror/astral-servers.dat`) synced to both the main repo and public mirror.

## Oryvex Ecosystem
- **OryvexVPN** — Flagship Windows & Android multi-route VPN client ([Website](https://oryvex.top) · [Releases](https://github.com/TernuxPJ/OryvexVirtualVP/releases))
- **OryvexPulse** — Lightweight Rust desktop MASQUE + Astral Core client ([GitHub](https://github.com/TernuxPJ/OryvexPulse) · [Releases](https://github.com/TernuxPJ/OryvexPulse/releases))
- **OryvexSNI** — Cross-platform Rust SNI spoofing & DPI bypass toolkit for x64 & ARM64 ([GitHub](https://github.com/TernuxPJ/OryvexSNI) · [Releases](https://github.com/TernuxPJ/OryvexSNI/releases))
