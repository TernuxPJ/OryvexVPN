<div align="center">
  <img src="branding/oryvexcore-256.png" width="96" height="96" alt="OryvexVPN Logo" />
</div>

# OryvexVPN

Multi-route, anti-censorship VPN client for **Windows** and **Android**, backed by a Rust/Go/C native core and a Cloudflare Workers + D1 edge platform (`oryvex.top`).

## Core Routes & Protocols

| Route | Engine | Highlights |
| :--- | :--- | :--- |
| **Auto** | Adaptive Failover | Automatically races WireGuard, MASQUE, MASQUE², and Gool to pick the fastest live route |
| **WireGuard** | Rust (`oryvexcore`) | Endpoint scanner, handshake obfuscation profiles, IPv4/IPv6/Dual |
| **MASQUE** | Rust (`oryvexcore`) | RFC 9484 Connect-IP over HTTP/2 or HTTP/3 with TLS ClientHello fragmentation |
| **MASQUE²** | Rust (`oryvexcore`) | Double-hop encrypted MASQUE relays for strict DPI networks |
| **Gool** | Rust (`oryvexcore`) | WireGuard tunnelled inside MASQUE for cross-region exit routing |
| **Bypass** | Native C (`oryvex-bypass`) | Local DPI packet-reshaping + RFC 8484 DoH with zero remote tunnel overhead |
| **Fox** | Go (`fox/core`) | Parallel 4x HTTP/2 upstream pool, 4 MiB stream window, 256 KiB upload buffer, native country routing |
| **Towix** | Rust + Pluggable Transports | Full-auto stealth routing with 52 exit countries, 155+ regions, 200+ cities & 6-hour verified directory sync |
| **Astral** | Adaptive Stealth Core | Multi-hop stealth routing with Automatic + 25 exit countries, domain-fronted CDN ladder, dual parallel tunnels & ghost handover |
| **Xray** | Xray-core | VLESS, VMess, Trojan & Shadowsocks with exact 2-pass Keep-Alive Real Delay testing |

## Key Capabilities

- **V2rayN-Grade 2-Pass Real Delay Ping:** Both active tunnel latency and Xray server batch pings use persistent Keep-Alive `/generate_204` 2-pass measurement (warm-up + true 1-RTT headers) with outlier spike protection.
- **6-Hour Automated Exit Directory:** `.github/workflows/sync-towix-exits.yml` scans all live exit nodes every 6 hours, resolves real regions and cities, and publishes `mirror/tor-exits-cities.json` to both the primary repo and the public mirror (`TernuxPJ/OryvexVirtualVP`).
- **4-Mode Windows Auto-Updater:** Validates PE/MZ integrity before shutdown and launches installers via detached PowerShell (`Unblock-File` + UAC fallback), `cmd.exe`, direct spawn, or Explorer highlight fallback.
- **Obsidian & Electric Royal Blue UI:** Unified flat-matte dark theme across Windows, Android, and `oryvex.top` with desktop mouse-wheel & arrow-button horizontal navigation.

## Repository Structure

- `oryvexcore/` — Rust multi-route core (WireGuard, MASQUE, Towix, Astral carrier, C DPI bypass)
- `fox/core/` — Go parallel HTTP/2 & HTTP/3 relay engine
- `apps/shared/` — Shared Flutter UI, controllers, V2rayN real-delay ping, updater & protocol widgets
- `apps/desktop-src/` & `apps/android-src/` — Platform shells, Windows NSIS installer & Android VpnService
- `oryvex-site-worker/` — Cloudflare Worker + D1 site, Admin Console, Anti-Abuse download shield & `/api/towix/exits`
- `tools/sync_towix_exits.py` — Automated unlimited exit scanner & verifier
