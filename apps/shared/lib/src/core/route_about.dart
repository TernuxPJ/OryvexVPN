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
  'veylo': RouteAbout(
    title: 'Veylo',
    summary: 'Serverless local privacy & anti-censorship shield combining a Per-App Firewall, Live Network Monitor, Encrypted DNS (DoH, DoT, ODoH, DNSCrypt), and curated Pi-hole style offline blocklists.',
    how: [
      'Starts an entirely local shield on your device with zero remote VPN server or account.',
      'Encrypts DNS queries using DoH, DoT, Oblivious DoH (ODoH), or DNSCrypt to prevent ISP DNS hijacking.',
      'Filters ads, trackers, malware, and telemetry locally via curated offline & updatable blocklists plus custom allow/deny rules.',
      'Monitors live connections in real time with 1-click domain blocking and enforces Android Per-App Firewall rules.',
    ],
    good: [
      '100% serverless — no VPS, no account, and full local speed',
      'Per-App Firewall, Live Network Monitor, DoH/DoT/ODoH/DNSCrypt & Pi-hole style blocklists in one route',
      'Built-in DPI packet desync to slip past SNI filters',
    ],
    limits: [
      'Does not mask your IP address (use WireGuard, MASQUE, Gool, Towix, or Xray when you need a remote exit IP)',
      'Per-App Firewall app picker is available on Android; Desktop enforces global domain/IP rules and live monitoring',
    ],
    platforms: 'Android 7.0+ (ARM64 and ARMv7) and Windows 10/11 (x64).',
  ),
  'mitm': RouteAbout(
    title: 'MITM',
    summary: 'Serverless local MITM Domain Fronting engine powered by Xray-core v26 (based on @patterniha MITM-DomainFronting): repacks HTTPS traffic to YouTube, Google, Instagram, GitHub, Reddit, and Fastly using clean SNI, DoH, and curated Google IPs with zero external VPN servers.',
    how: <String>[
      'Generates a local 10-year OryvexVPN MITM Root CA certificate on your device (never leaves your device).',
      'Intercepts HTTPS requests for supported fronted domains locally, then re-encrypts them outbound with clean fronted SNIs and TLS fragmentation.',
      'Syncs curated Google clean IPs and 12 DoH resolvers every 6 hours from the OryvexVPN mirror with full offline built-in fallback.',
    ],
    good: <String>[
      'Zero external proxy servers or bandwidth bottlenecks — direct ISP speed to YouTube, Google, Instagram, GitHub, and Reddit',
      'Built-in Windows Trusted Root CA installer and Android CA KeyChain installer/exporter',
      'One-tap Google Clean IP latency scanner, 12 DoH servers, Ad-Block toggle, and Global *. Wildcard Whitelist',
    ],
    limits: <String>[
      'Requires trusting the locally generated OryvexVPN MITM Root CA certificate on Windows or Android for HTTPS inspection',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'shard': RouteAbout(
    title: 'SHARD',
    summary: 'Auto-updating VLESS/Trojan pool synced every 6 hours from the OryvexVPN mirror, expanded across clean Cloudflare edges with 24-way parallel Xray speed racing and Smart Split TLS fragmentation.',
    how: <String>[
      'Syncs validated VLESS and Trojan nodes plus clean Cloudflare edge IPs from the OryvexVPN mirror.',
      'Races 24 edge routes simultaneously through a local Xray probe and selects the lowest-latency live path.',
      'Smart Split routes Iranian domains/IPs directly, sends blocked sites through the proxy, and applies TLS ClientHello fragmentation to remaining HTTPS traffic.',
    ],
    good: <String>[
      'Zero manual config hunting — pool refreshes automatically every 6 hours via mirror',
      'Sub-4-second 24-way parallel route verification picks the fastest working edge',
      'Built-in Smart Split + TLS Fragmentation and one-tap Edge IP Rotation',
    ],
    limits: <String>[
      'Relies on mirrored community nodes; tap Rotate if a selected edge slows down',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'umbra': RouteAbout(
    title: 'Umbra',
    summary: 'Hides an encrypted multi-hop shadow circuit inside your choice of MASQUE, Gool, WireGuard, or MIM carrier — combining resilient censorship bypass with deep multi-layer privacy and 74+ exit countries.',
    how: <String>[
      'Your chosen outer carrier (MASQUE, Gool, WireGuard, or MIM) establishes an encrypted tunnel first so network filters only see standard outer transport traffic.',
      'The inner Umbra shadow relay boots rapidly from the bundled warm directory cache directly inside the outer tunnel.',
      'Traffic exits from your chosen country (Auto, Fastest, or any of 74+ countries with flags).',
    ],
    good: <String>[
      'True multi-layer privacy (Outer Carrier + Shadow Relay) without exposing inner relay handshakes.',
      'Full carrier customization: MASQUE H2/H3, custom SNI, TLS fragmentation, obfuscation, and scan tuning.',
    ],
    limits: <String>[
      'Extra shadow hops add latency compared to direct WireGuard or MASQUE.',
    ],
    platforms: 'Windows and Android',
  ),
  'astral': RouteAbout(
    title: 'Astral Core',
    summary: 'Pairs your choice of Gool, MIM, WireGuard, or MASQUE carrier with Astral Core 25+ country exits, TLS ClientHello fragmentation, and CDN fronting.',
    how: <String>[
      'Select your outer carrier (MASQUE, WireGuard, Gool, or MIM) directly inside the Astral card.',
      'Choose Auto or any exit country synced live from the OryvexVPN Astral mirror directory.',
      'Traffic is shaped with optional MASQUE SNI, TLS fragmentation, and obfuscation before exiting.',
    ],
    good: <String>[
      'Switch between 4 proven carriers without leaving the Astral connection.',
      '25+ exit countries with live mirror sync and country flags.',
      'Full OryvexPulse-grade transport, SNI, fragment, scan, and CDN controls.',
    ],
    limits: <String>[
      'Extra chaining hop adds slight latency compared to direct WireGuard.',
    ],
    platforms: 'Windows and Android',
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
  'snispoof': RouteAbout(
    title: 'SNI Spoofing',
    summary: 'Native Rust SNI Spoofing engine bundled on both Windows (WinDivert) and Android (liboryvex_snispoof.so + MASQUE fragmented SNI TUN), injecting a decoy TLS ClientHello with a clean whitelisted hostname.',
    how: [
      'Selects a clean decoy SNI from your custom list, the live Mirror pool, or the 50-host Built-in offline fallback.',
      'On Windows, the native Rust SNI Spoofing engine injects a fake TLS ClientHello before forwarding the real encrypted stream (optionally chained with Xray).',
      'On Android, the native Rust liboryvex_snispoof.so engine runs alongside the whole-device MASQUE + fragmented spoofed SNI TUN (AF_PACKET when rooted, automatic userspace fallback on non-root devices).',
    ],
    good: [
      'Works with smart defaults out of the box — zero manual setup needed',
      'Mirror-synced 50-host clean SNI pool with full offline Built-in fallback',
      'Optional Xray (VLESS/VMess/Trojan) chaining and full timeout/keepalive/buffer tuning in Settings',
    ],
    limits: [
      'Raw WinDivert packet injection requires Administrator privileges on Windows; Android uses non-root MASQUE + TLS fragmentation',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
};
