<div align="center">
  <img src="branding/oryvexcore-256.png" width="104" height="104" alt="OryvexVPN Logo" />
  <h1>OryvexVPN</h1>
  <p><strong>Next-Generation Multi-Route Anti-Censorship VPN Client for Windows &amp; Android</strong><br/>
  Rust, Go &amp; C Native Core · Flutter Obsidian UI · Cloudflare Workers + D1 Edge Platform</p>

  <p>
    <a href="https://oryvex.top"><img src="https://img.shields.io/badge/Website-oryvex.top-2563EB?style=for-the-badge&labelColor=0A101D" alt="Website" /></a>
    <img src="https://img.shields.io/badge/Platforms-Windows%20%7C%20Android-1D4ED8?style=for-the-badge&labelColor=0A101D" alt="Platforms" />
    <img src="https://img.shields.io/badge/Core-Rust%20%C2%B7%20Go%20%C2%B7%20C%20%C2%B7%20Flutter-2563EB?style=for-the-badge&labelColor=0A101D" alt="Core Stack" />
    <img src="https://img.shields.io/badge/Release-v3.0.0-22C55E?style=for-the-badge&labelColor=0A101D" alt="v3.0.0" />
    <img src="https://img.shields.io/badge/Connections-13%20Engines-3B82F6?style=for-the-badge&labelColor=0A101D" alt="13 Connections" />
    <img src="https://img.shields.io/badge/Exits-52%20Countries%20%C2%B7%20200%2B%20Cities-22C55E?style=for-the-badge&labelColor=0A101D" alt="Exit Directory" />
    <img src="https://img.shields.io/badge/CI-8%20Automated%20Jobs-22C55E?style=for-the-badge&labelColor=0A101D" alt="CI Suite" />
  </p>

  <p>
    <a href="#connection-engines--protocols">Connections</a> &nbsp;&middot;&nbsp;
    <a href="#system-architecture">Architecture</a> &nbsp;&middot;&nbsp;
    <a href="#core-engineering-highlights">Engineering</a> &nbsp;&middot;&nbsp;
    <a href="#edge-platform--public-mirror">Edge &amp; Mirror</a> &nbsp;&middot;&nbsp;
    <a href="#repository-structure">Structure</a> &nbsp;&middot;&nbsp;
    <a href="#build--development">Build</a> &nbsp;&middot;&nbsp;
    <a href="#automated-ci--verification">CI/CD</a>
  </p>

  <br/>

  <p>
    <img src="apps/shared/assets/protocols/auto.svg" width="32" height="32" alt="Auto" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/wg.svg" width="32" height="32" alt="WireGuard" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/masque.svg" width="32" height="32" alt="MASQUE" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/mim.svg" width="32" height="32" alt="MASQUE²" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/gool.svg" width="32" height="32" alt="Gool" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/bypass.svg" width="32" height="32" alt="Bypass" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/cbypass.svg" width="32" height="32" alt="CBypass" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/dns.svg" width="32" height="32" alt="Direct DNS" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/fox.svg" width="32" height="32" alt="Fox" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/towix.svg" width="32" height="32" alt="Towix" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/astral.svg" width="32" height="32" alt="Astral" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/vpngate.svg" width="32" height="32" alt="VPNGate" />&nbsp;&nbsp;
    <img src="apps/shared/assets/protocols/xray.svg" width="32" height="32" alt="Xray" />
  </p>
</div>

---

## Overview

**OryvexVPN** is a full-stack, censorship-resistant VPN client engineered for restricted networks where standard single-protocol VPNs fail. Rather than relying on one transport, OryvexVPN combines **13 specialized connection engines**—spanning Rust WireGuard/MASQUE/Connect-IP, native C DPI packet reshaping (**Bypass**), userspace C DPI desync (**CBypass**), encrypted **Direct DNS**, Go parallel HTTP/2 relays (**Fox**), pluggable-transport stealth routing with real city/node IP matching (**Towix**), a strict 25-country stealth core (**Astral**), free volunteer OpenVPN relays with 6-hour edge syncing (**VPNGate**), and **Xray-core**—behind one unified Obsidian &amp; Electric Royal Blue Flutter interface for **Windows** and **Android**.

Everything from live V2rayN-grade 2-pass real-delay latency measurement and 8-source HTTPS GeoIP failover to 6-hour global exit-node &amp; VPNGate directory syncing is built to operate reliably even before a VPN tunnel is up.

---

## Connection Engines & Protocols

<table>
  <thead>
    <tr>
      <th align="center" width="56">Icon</th>
      <th align="left" width="120">Connection</th>
      <th align="left" width="150">Core Engine</th>
      <th align="left" width="155">Exit Routing</th>
      <th align="left">Technical Architecture &amp; Best Use Case</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/auto.svg" width="28" height="28" alt="Auto" /></td>
      <td><strong>Auto</strong></td>
      <td><code>oryvexcore</code> (Rust)</td>
      <td>Nearest Edge</td>
      <td>Intelligent failover orchestrator that races WireGuard, MASQUE, MASQUE², and Gool in sequence, remembering verified working endpoints for instant warm reconnect.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/wg.svg" width="28" height="28" alt="WireGuard" /></td>
      <td><strong>WireGuard</strong></td>
      <td><code>oryvexcore</code> (Rust)</td>
      <td>Nearest Edge</td>
      <td>High-throughput userspace UDP tunnel with live CIDR endpoint scanning, handshake noise obfuscation (<code>light</code> / <code>balanced</code> / <code>aggressive</code>), and IPv4/IPv6/Dual modes.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/masque.svg" width="28" height="28" alt="MASQUE" /></td>
      <td><strong>MASQUE</strong></td>
      <td><code>oryvexcore</code> (Rust)</td>
      <td>Nearest Edge</td>
      <td>RFC 9484 Connect-IP tunnel over HTTP/2 (TCP) or HTTP/3 (QUIC) with TLS ClientHello fragmentation—engineered to bypass aggressive UDP throttling and SNI inspection.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/mim.svg" width="28" height="28" alt="MASQUE²" /></td>
      <td><strong>MASQUE²</strong></td>
      <td><code>oryvexcore</code> (Rust)</td>
      <td>Double Hop</td>
      <td>Chains two independent encrypted MASQUE relays end-to-end so neither the entry nor exit relay sees both your real IP and your destination traffic.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/gool.svg" width="28" height="28" alt="Gool" /></td>
      <td><strong>Gool</strong></td>
      <td><code>oryvexcore</code> (Rust)</td>
      <td>Cross-Region</td>
      <td>Carries an inner WireGuard tunnel inside an outer MASQUE HTTP/2 or HTTP/3 carrier for strong cross-region egress resilience on censored ISPs.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/bypass.svg" width="28" height="28" alt="Bypass" /></td>
      <td><strong>Bypass</strong></td>
      <td><code>oryvex-bypass</code> (C)</td>
      <td>Direct (Local IP)</td>
      <td>Zero-tunnel local DPI packet-reshaping engine paired with an encrypted RFC 8484 DoH forwarder and optional QUIC drop—full native ISP speed without changing IP.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/cbypass.svg" width="28" height="28" alt="CBypass" /></td>
      <td><strong>CBypass</strong></td>
      <td><code>cbypass</code> (C Userspace)</td>
      <td>Direct (Local IP)</td>
      <td>Pure userspace SOCKS5 DPI desync proxy (split, disorder, TLS record framing &amp; short-TTL fake packets) with Balanced, Aggressive, and Deep Fake presets—zero VPS and no kernel driver needed.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/dns.svg" width="28" height="28" alt="Direct DNS" /></td>
      <td><strong>Direct DNS</strong></td>
      <td><code>DirectDnsEngine</code></td>
      <td>Direct (Local IP)</td>
      <td>Zero-overhead DNS changer and fastest-resolver benchmark across curated encrypted &amp; anti-sanction DNS servers for low-latency gaming and unblocking without tunneling traffic.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/fox.svg" width="28" height="28" alt="Fox" /></td>
      <td><strong>Fox</strong></td>
      <td><code>fox/core</code> (Go)</td>
      <td>Country Selection</td>
      <td>High-throughput HTTP/2 &amp; HTTP/3 relay engine tuned with <strong>4 parallel upstream connections</strong>, <strong>4 MiB stream receive windows</strong>, and <strong>256 KiB upload buffers</strong>.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/towix.svg" width="28" height="28" alt="Towix" /></td>
      <td><strong>Towix</strong></td>
      <td><code>oryvexcore</code> + PT</td>
      <td>52 Countries · 200+ Cities</td>
      <td>Full-auto obfuscated multi-transport stealth route with warm consensus fast-resume, 6&times;10 tiered real city &amp; exact exit node IP matching (<code>--tor-exit-ips</code>), and a 6-hour verified global directory (~2,847 live relays).</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/astral.svg" width="28" height="28" alt="Astral" /></td>
      <td><strong>Astral</strong></td>
      <td>Adaptive Stealth Core</td>
      <td>Auto + 25 Countries</td>
      <td>Multi-hop stealth routing featuring Automatic + 25 strict country exits (<code>--tor-exit-strict</code>, never leaking to a local PoP), Chained/Direct/Carrier modes, TLS ClientHello fingerprinting, TUN MTU control &amp; ghost handover.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/vpngate.svg" width="28" height="28" alt="VPNGate" /></td>
      <td><strong>VPNGate</strong></td>
      <td>Volunteer OpenVPN Relay</td>
      <td>Live Countries &amp; Cities</td>
      <td>Zero-VPS volunteer OpenVPN relay network synced every 6 hours with GeoIP-enriched countries, regions, cities, ping &amp; speed, delivered cleanly through the <code>oryvex.top/api/vpngate/*</code> Cloudflare Worker relay.</td>
    </tr>
    <tr>
      <td align="center"><img src="apps/shared/assets/protocols/xray.svg" width="28" height="28" alt="Xray" /></td>
      <td><strong>Xray</strong></td>
      <td><code>Xray-core</code> (Go)</td>
      <td>Custom Servers</td>
      <td>Full VLESS, VMess, Trojan &amp; Shadowsocks client with subscription import, Auto-Fastest server racing, DoH/Mux/Fragment tuning, and V2rayN-grade 2-pass Keep-Alive Real Delay ping.</td>
    </tr>
  </tbody>
</table>

---

## System Architecture

```mermaid
flowchart TB
    subgraph Client["OryvexVPN Client (Windows & Android · Flutter Obsidian UI)"]
        UI["Connect · Activity · Settings · Changelog (Rich Formatted Notes)"]
        CTRL["CoreController + 2-Pass Real Delay Ping + 8-Source GeoIP + Safe .bat Updater"]
    end

    subgraph Native["Native Tunnel & Proxy Engines (13 Connections)"]
        RUST["oryvexcore (Rust)\nWG · MASQUE · MASQUE² · Gool · Towix (6x10 City/IP) · Astral"]
        GOFOX["fox/core (Go)\n4x Parallel H2 Pool · 4 MiB Window · 256 KiB Upload"]
        CBYP["oryvex-bypass · cbypass · Direct DNS\nPacket Reshaping · Userspace DPI Desync · DNS Resolver"]
        OVPN["VPNGate + Xray-core\nVolunteer OpenVPN Relays · VLESS · VMess · Trojan · SS"]
    end

    subgraph Edge["Cloudflare Edge & Dual-Repo Mirror Infrastructure"]
        CF["oryvex.top (Cloudflare Worker + D1)\n6-Layer Shield · /api/towix/exits · /api/vpngate/* · /api/geo"]
        MIRROR["TernuxPJ/OryvexVirtualVP (Public Mirror)\nReleases · tor-exits-cities.json · vpngate-nodes.json · vpngate-ovpn.json"]
    end

    UI --> CTRL
    CTRL --> RUST
    CTRL --> GOFOX
    CTRL --> CBYP
    CTRL --> OVPN
    CTRL -. "Primary API (oryvex.top)" .-> CF
    CF -. "4-Layer Server-Side Failover" .-> MIRROR
```

---

## Core Engineering Highlights

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>V2rayN-Grade 2-Pass Real Delay Ping &amp; 8-Source GeoIP</h3>
      <p>Both live tunnel telemetry (<code>HttpsGet.measureRealPing</code>) and Xray batch probing (<code>XrayEngine._httpProxyDelayProbe</code>) use 2-pass Keep-Alive <code>/generate_204</code> measurement:</p>
      <ul>
        <li><strong>Pass 1 &amp; Pass 2:</strong> Warms the TLS socket on Pass 1, then measures pure 1-RTT header latency on Pass 2 with a 2.2x median spike guard.</li>
        <li><strong>8-Source HTTPS GeoIP Failover:</strong> <code>oryvex.top/api/geo</code> &rarr; <code>myip.oryvex.top/api</code> &rarr; 6 free HTTPS mirrors (<code>ipwho.is</code>, <code>freeipapi.com</code>, <code>get.geojs.io</code>, <code>ipapi.co</code>, <code>ipinfo.io</code>, <code>reallyfreegeoip.org</code>).</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>6-Hour Towix &amp; VPNGate Live Directory Sync</h3>
      <p>Two automated SHA-pinned workflows run every 6 hours (<code>0 */6 * * *</code>) with 4-attempt rebase/retry pushes:</p>
      <ul>
        <li><strong>Towix Exits:</strong> Scans ~2,847 live relays across 52 countries, 155+ regions &amp; 200+ cities into <code>mirror/tor-exits-cities.json</code>; Rust <code>tor.rs</code> matches exact node IPs &amp; city <code>/24</code>s across 6&times;10 isolated probes.</li>
        <li><strong>VPNGate Relays:</strong> Enriches live OpenVPN volunteer nodes with real city/region/ISP into <code>mirror/vpngate-nodes.json</code> &amp; <code>mirror/vpngate-ovpn.json</code>, served via <code>oryvex.top/api/vpngate/*</code>.</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Space-Safe Windows Auto-Updater &amp; Rich Notes</h3>
      <p><code>UpdateService.openDownloadedInstaller()</code> guarantees reliable in-app upgrades even on Windows usernames with spaces:</p>
      <ul>
        <li>Validates file size (&ge; 64 KB) and PE/MZ magic header before exiting.</li>
        <li>Spawns an independent, self-deleting <code>%TEMP%\oryvex_launch_update_&lt;ts&gt;.bat</code> helper that waits 2s, ensures <code>oryvexvpn.exe</code> exits, runs <code>Unblock-File</code>, and launches via native <code>start "" /D</code> + PowerShell <code>-Verb RunAs</code> fallback.</li>
        <li><strong>Rich Formatted Release Notes:</strong> Renders bold, monospace inline code, and links cleanly in Update &amp; Changelog modals.</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Obsidian Design System · 20 Dark Themes &amp; First-Run Setup</h3>
      <p>Unified across Windows, Android, and <code>oryvex.top</code> with strict flat-matte zero-shadow discipline:</p>
      <ul>
        <li><strong>Palette:</strong> Deep obsidian canvas (<code>#05070B</code>), lifted cards (<code>#0A101D</code>), 1px architectural borders (<code>#233454</code>), and electric royal blue accents (<code>#2563EB</code> / <code>#3B82F6</code>).</li>
        <li><strong>20 Dark Color Themes &amp; Setup Wizard:</strong> Animated <em>Hello &rarr; Welcome to OryvexVPN</em> first-run setup, 20 browser-style Dark + Accent themes (in Setup, Dashboard &amp; Settings), and dynamic v3.0 machined Connect switch.</li>
        <li><strong>Responsive Desktop &amp; Mobile Ergonomics:</strong> Mouse-wheel horizontal chip scrolling across Towix Regions &amp; Cities, Astral, and VPNGate pickers, tabular numerals on metrics, and 1380px balanced two-column layout.</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Fox 4x Parallel HTTP/2 Throughput Tuning</h3>
      <p>Eliminates single-TCP bottlenecks in <code>fox/core</code> for high-latency networks:</p>
      <ul>
        <li><code>UpstreamConnections: 4</code> — removes single-connection head-of-line blocking and stream-saturation queuing.</li>
        <li><code>upstreamStreamWindow: 4 MiB</code> — lifts the high-RTT single-stream BDP download ceiling 4x.</li>
        <li><code>defaultTunnelWriteBufSize: 256 KiB</code> — 4x upload headroom on high-RTT paths.</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>6-Layer Cloudflare Anti-Abuse Download Shield</h3>
      <p><code>oryvex-site-worker</code> protects releases, APIs, and bandwidth at the Cloudflare edge:</p>
      <ul>
        <li>Automated bot/crawler blocking + <code>Disallow: /download/</code> in <code>robots.txt</code>.</li>
        <li>HMAC-SHA256 signed <code>?dt=</code> download tokens + 50s signed URL cache (stops IDM/Range 16x amplification).</li>
        <li>Sliding-window per-IP rate limiting + dual-source <code>/api/towix/exits</code> &amp; <code>/api/vpngate/*</code> failover.</li>
      </ul>
    </td>
  </tr>
</table>

---

## Edge Platform & Public Mirror

OryvexVPN operates with a **server-side 4-layer failover architecture** on `oryvex.top` backed by `OryvexVirtualVP`:

| Endpoint / Source | URL | Role |
| :--- | :--- | :--- |
| **Primary Site & API** | `https://oryvex.top` | Cloudflare Worker + D1 site, Admin Console, `/api/geo`, `/api/towix/exits`, `/api/vpngate/*` |
| **Towix Exits API** | `https://oryvex.top/api/towix/exits` | Edge-cached (300s) verified Towix exit directory (`?cc=us` filter supported) |
| **VPNGate Nodes API** | `https://oryvex.top/api/vpngate/nodes` | Edge-cached (300s) live VPNGate countries/regions/cities (`?cc=jp` filter supported) |
| **VPNGate OVPN API** | `https://oryvex.top/api/vpngate/ovpn?ip=<ip>` | On-demand decoded `.ovpn` profile (or `?format=json`) + `/api/vpngate/live` proxy |
| **Public Mirror (GitHub)** | `https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/tor-exits-cities.json` | Direct failover mirror synced every 6 hours |
| **Public Mirror (jsDelivr)** | `https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json` | Global CDN failover mirror |

---

## Repository Structure

```text
OryvexVPN/
├── oryvexcore/                   # Rust native core (WG, MASQUE, MASQUE², Gool, Towix 6x10 city/IP, Astral)
│   ├── src/                      # Core engines, Arti Tor integration, endpoint scanner & CLI
│   └── bypass/                   # Native C DPI bypass engine (oryvex-bypass)
├── fox/
│   └── core/                     # Go 4x parallel HTTP/2 & HTTP/3 relay engine
├── apps/
│   ├── shared/                   # Shared Flutter UI, Obsidian theme, 2-pass real ping & rich updater
│   │   ├── assets/protocols/     # 13 unified glossy 48x48 SVG protocol icons + flags + bundled offline fonts
│   │   └── lib/src/              # Core controllers, Astral/Towix/CBypass/VPNGate/DNS/Fox/Xray widgets & pages
│   ├── desktop-src/              # Windows desktop shell, tray integration & NSIS installer scripts
│   └── android-src/              # Android VpnService, Kotlin native bridge & consistent keystore signing
├── oryvex-site-worker/           # Cloudflare Worker + D1 backend, Admin Console, VPNGate/Towix relays & Shield
├── mirror/                       # Live synced directories (tor-exits-cities.json, vpngate-nodes.json, vpngate-ovpn.json)
├── branding/                     # Official brand marks (oryvexcore-256.png)
├── tools/                        # sync_towix_exits.py, sync_vpngate_nodes.py & Python asset test suite
└── .github/workflows/            # 8-job CI/CD suite, release mirror sync & 6-hour Towix/VPNGate sync workflows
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

### Towix & VPNGate Directory Scanners
```bash
python3 tools/sync_towix_exits.py \
  --out mirror/tor-exits-cities.json \
  --existing mirror/tor-exits-cities.json \
  --verify

python3 tools/sync_vpngate_nodes.py \
  --out mirror/vpngate-nodes.json \
  --ovpn-out mirror/vpngate-ovpn.json \
  --existing mirror/vpngate-nodes.json
```

### Cloudflare Site Worker (`oryvex-site-worker`)
```bash
cd oryvex-site-worker
npm install
npx wrangler deploy
```

---

## Automated CI & Verification

Every push to `main` is validated across **8 parallel GitHub Actions jobs**:

| # | Job | Coverage |
| :-: | :--- | :--- |
| **1** | **Flutter Shared, Android & Desktop Analyze + Tests** | Strict `0` warnings / `0` infos analysis + full Dart unit test suite |
| **2** | **Go Fox Core** | `go vet` + race-detector test suite (`go test -race`) |
| **3** | **Rust Core & C Bypass (Linux)** | 470+ Rust unit tests + native C DPI bypass compilation |
| **4** | **Tor / Towix Core Live Test (Windows)** | Windows MSVC + BoringSSL build + live consensus pre-bootstrap check |
| **5** | **Tor / Towix Pre-Bootstrap & Android Verification** | Feature-flagged Rust core tests + Android consensus cache verification |
| **6** | **Windows PowerShell & NSIS Installer Check** | PowerShell AST syntax validation + live NSIS compile check |
| **7** | **Xray-core & CBypass Binary Verification** | SHA-256 & ELF/PE binary verification for Windows x64, Android arm64 & arm32 |
| **8** | **Repo, Icons, Flat-Matte UI, Worker & D1 Audit** | Private-repo hygiene, zero forbidden URLs in `apps/shared/lib/`, protocol icon parity, zero `BoxShadow(` audit, workflow SHA pins & 12 Python tests |
