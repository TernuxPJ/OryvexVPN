/// What each connection is and how it works, shown in the app for every route.
class RouteAbout {
  const RouteAbout({
    required this.title,
    required this.summary,
    required this.how,
    required this.good,
    required this.limits,
    required this.platforms,
  });

  final String title;
  final String summary;

  /// Numbered steps, in the order things happen.
  final List<String> how;
  final List<String> good;
  final List<String> limits;
  final String platforms;
}

const routeAbout = <String, RouteAbout>{
  'fox': RouteAbout(
    title: 'Fox',
    summary: 'An unofficial Firefox Account VPN client that connects through Mozilla’s VPN service. It is independent of Mozilla and is not endorsed by Mozilla.',
    how: [
      'Sign in with your Firefox Account in the Route card.',
      'Fox obtains a Mozilla VPN pass and opens an encrypted proxy connection.',
      'Choose an available country in the Route card.',
      'On Android, the app can route the whole device through its VPN service.',
    ],
    good: ['Uses your Firefox Account', 'Account and country controls in the app'],
    limits: [
      'Requires a Firefox Account with Mozilla VPN access and is subject to Mozilla’s service limits.',
      'This is an unofficial client, not a Mozilla product.',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'auto': RouteAbout(
    title: 'Auto',
    summary: 'Tries the tunnel routes one after another and keeps the first that connects.',
    how: [
      'WireGuard is tried first, then MASQUE, MASQUE², then Gool.',
      'Each gets a time limit; a route that does not come up in time is dropped.',
      'The first one that passes real traffic is kept, and the app shows which one it is.',
    ],
    good: ['No choices to make', 'Adapts when a network blocks one protocol'],
    limits: ['Connecting can take longer on a heavily filtered network'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'wg': RouteAbout(
    title: 'WireGuard',
    summary: 'A fast WireGuard tunnel to a Cloudflare WARP gateway.',
    how: [
      'The app scans for a WARP gateway that answers and checks its handshake.',
      'It builds the WireGuard tunnel over UDP and sends your traffic through it.',
      'Your address becomes a Cloudflare one.',
    ],
    good: ['Fastest tunnel', 'Low battery use'],
    limits: ['Needs UDP to reach the gateway; some networks block it'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'masque': RouteAbout(
    title: 'MASQUE',
    summary: 'A tunnel that looks like ordinary HTTPS (HTTP/2) or HTTP/3 traffic.',
    how: [
      'The app finds a gateway and opens a TLS connection to it.',
      'Your traffic is wrapped inside that connection (the MASQUE standard).',
      'To a filter it looks like a visit to a normal website.',
    ],
    good: ['Works where UDP or VPN protocols are blocked (HTTP/2)', 'Blends in'],
    limits: ['A little slower than WireGuard'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'mim': RouteAbout(
    title: 'MASQUE²',
    summary: 'MASQUE carried inside MASQUE, for a different exit address.',
    how: [
      'An outer MASQUE tunnel is opened to a gateway.',
      'A second MASQUE tunnel is opened through the first.',
      'Traffic leaves from the inner hop.',
    ],
    good: ['A second layer when a single tunnel is blocked'],
    limits: ['Slowest of the tunnels; two handshakes'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'gool': RouteAbout(
    title: 'Gool',
    summary: 'WireGuard carried inside MASQUE.',
    how: [
      'A MASQUE tunnel is opened first, which looks like HTTPS.',
      'WireGuard runs inside it, so UDP is never exposed to the network.',
      'Traffic leaves with a different exit address.',
    ],
    good: ['WireGuard speed with HTTPS disguise'],
    limits: ['Two layers, so a longer start'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'towix': RouteAbout(
    title: 'Towix',
    summary: 'Full-auto Towix Core route that disguises traffic inside standard HTTPS streams, automatically probes and rotates live bridges, and lets you choose from 30 top exit countries.',
    how: [
      'Probes built-in and live Towix Core relays in parallel and ranks the fastest nodes first.',
      'Launches multi-hop Towix Core bridges over HTTPS (port 443) so DPI firewalls only see ordinary web traffic.',
      'Automatically rotates batches, falls back to obfs4/snowflake if needed, and retries until a working circuit locks in.',
      'Routes your exit through Auto, Fastest, or any of 30 top countries with optional parallel best-node selection.',
    ],
    good: [
      'Zero account required & strong multi-hop privacy',
      'Full-auto bridge probing, batch rotation, and retry on strict censorship networks',
      'Built-in 76+ exit country selector with live relay directory',
    ],
    limits: [
      'Higher latency than WireGuard or MASQUE due to 3-hop Towix Core routing',
      'Some websites may show extra CAPTCHAs on shared exit IPs',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'tor': RouteAbout(
    title: 'Tor',
    summary: 'Sends your traffic through the Tor network, using bridges when Tor is blocked.',
    how: [
      'The app bootstraps Tor, with bridges if direct access fails.',
      'It builds a circuit of three relays.',
      'You can pick the exit country; traffic leaves from that exit.',
    ],
    good: ['Strong anonymity', 'Works with bridges where Tor is blocked'],
    limits: ['Slower than a VPN', 'Some sites block Tor exits'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'bypass': RouteAbout(
    title: 'Bypass',
    summary: 'Goes out directly and reshapes the first packets so a filter cannot read the site name.',
    how: [
      'Names are looked up through an encrypted DNS resolver, so poisoned answers cannot mislead you.',
      'The first bytes of each connection (TLS hello or HTTP request) are split, reordered or padded with decoys.',
      'A filter that matches the site name in those bytes no longer sees it; the real server still does.',
    ],
    good: ['No account, no server', 'Your speed and address stay the same'],
    limits: ['Does not beat filters that rebuild the whole stream or block by address'],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'cbypass': RouteAbout(
    title: 'CBypass',
    summary: 'Userspace C DPI desync SOCKS5 proxy that breaks SNI and TLS inspection locally with zero remote server.',
    how: [
      'Runs a lightweight local userspace SOCKS5 proxy (cbypass) with no kernel driver or admin privileges needed.',
      'Splits, disorders, and frames outgoing TLS ClientHello packets (or sends short-TTL fake packets) so ISP DPI cannot match blocked SNI.',
      'Supports Balanced, Aggressive, and Deep Fake presets right from the Connect screen.',
    ],
    good: [
      'Full native ISP speed with zero remote VPS or subscription required',
      'Works in userspace on both Windows and Android without installing WinDivert drivers',
      'Great for unblocking SNI-filtered websites and APIs instantly',
    ],
    limits: [
      'Keeps your native IP address; use Towix, Astral, or VPNGate when you need a foreign exit IP',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'vpngate': RouteAbout(
    title: 'VPNGate',
    summary: 'Free volunteer OpenVPN relay network synced every 6 hours with live countries, regions, cities, and Oryvex Worker relay.',
    how: [
      'Fetches the verified live VPNGate directory of countries, regions, cities, ping, and speed via oryvex.top/api/vpngate/nodes.',
      'Downloads the exact OpenVPN profile for your chosen city or node through oryvex.top/api/vpngate/ovpn.',
      'Connects directly to the volunteer OpenVPN relay with real international exit IPs.',
    ],
    good: [
      'Real country and city exit IPs (Japan, US, Korea, Europe, and more) with zero personal server needed',
      'Edge-cached Worker relay keeps directory and profile downloads working even when vpngate.net is blocked',
    ],
    limits: [
      'Speed and uptime depend on community volunteer hosts; switch nodes anytime from the live picker',
    ],
    platforms: 'Windows 10/11 (x64) with OpenVPN and Android.',
  ),
  'xray': RouteAbout(
    title: 'Xray',
    summary: 'Full Xray-core proxy client supporting VLESS (Reality/TLS/XHTTP/WS/gRPC), VMess, Trojan, Shadowsocks, raw JSON configs, and subscription links.',
    how: [
      'Import servers via Clipboard, QR Code, File, Subscription URL, or manual URI/JSON paste.',
      'Test latency across all imported servers with a single tap or let Auto pick the fastest live node.',
      'Generates a full Xray config with Iran Direct routing, DoH DNS, sniffing, optional TLS Fragment, and Mux.',
      'Routes through the local SOCKS5/HTTP proxy on Windows or whole-device VPN on Android.',
    ],
    good: [
      'Supports VLESS Reality, XHTTP, WebSocket, gRPC, VMess, Trojan, Shadowsocks, and custom JSON',
      'Subscription manager with traffic usage/expiry tracking and one-tap refresh',
      'Full routing, DoH, MTU, Mux, and TLS Fragment controls in Settings',
    ],
    limits: [
      'Requires your own server config or subscription link (no built-in paid servers)',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'astral': RouteAbout(
    title: 'Astral',
    summary: 'Adaptive multi-hop stealth core with automatic country routing, domain-fronted CDN fallback, and 25+ exit regions.',
    how: [
      'Starts an outer carrier (MASQUE HTTP/2, HTTP/3, or WireGuard) or runs directly depending on your selected routing mode.',
      'Adapts across domain-fronted CDN and direct TLS/SSH handshakes with configurable ClientHello fingerprinting and HTTP/2 fragmentation.',
      'Supports Automatic fastest-nearby region selection or pinning any of 25 bundled exit countries.',
      'Optional dual parallel tunnels and seamless ghost handover keep active connections resilient on filtered networks.',
    ],
    good: [
      'Automatic + 25 exit countries without manual server configs',
      'Full obfuscation, TLS ClientHello fingerprint, TUN MTU, and dual-tunnel tuning in Settings',
      'Seamless ghost handover for uninterrupted reconnects',
    ],
    limits: [
      'Chained mode adds one extra hop compared to direct WireGuard',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
};
