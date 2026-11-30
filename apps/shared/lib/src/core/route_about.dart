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
    summary: 'Full-auto Towix Core route that disguises traffic inside standard HTTPS streams, automatically probes and rotates live bridges, and lets you choose from 76+ exit countries.',
    how: [
      'Probes built-in and live Towix Core relays in parallel and ranks the fastest nodes first.',
      'Launches multi-hop Towix Core bridges over HTTPS (port 443) so DPI firewalls only see ordinary web traffic.',
      'Automatically rotates batches, falls back to obfs4/snowflake if needed, and retries until a working circuit locks in.',
      'Routes your exit through Auto, Fastest, or any of 76+ countries with optional parallel best-node selection.',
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
  'psynex': RouteAbout(
    title: 'Psynex Core',
    summary: 'High-speed multi-transport censorship bypass engine with 29+ selectable exit countries and zero account required.',
    how: [
      'Select Auto or pick any of 29+ exit countries directly from the Connect screen.',
      'Psynex Core negotiates an obfuscated multi-transport tunnel designed to bypass strict ISP filtering.',
      'If a transport is blocked or throttled, it automatically rotates to a working transport.',
    ],
    good: [
      '29+ selectable exit countries with fast reconnect',
      'Works on both Windows and Android with zero account',
      'Automatic protocol rotation on heavily filtered networks',
    ],
    limits: [
      'TCP-focused transport (not intended for low-latency UDP gaming)',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
  ),
  'astral': RouteAbout(
    title: 'Astral Core',
    summary: 'Obfuscated HTTP/2 multi-hop privacy engine that shields your traffic behind a double-layered tunnel with 29+ exit countries.',
    how: [
      'Select Auto or choose an exit country from the unified country picker.',
      'Astral Core wraps your traffic in double-layered HTTPS obfuscation over port 443.',
      'Traffic exits through the chosen region with automatic failover if a relay drops.',
    ],
    good: [
      'Double-layered obfuscation over standard HTTPS port 443',
      '29+ selectable exit countries with zero account required',
      'Seamless automatic failover on both Windows and Android',
    ],
    limits: [
      'Slightly higher handshake overhead due to multi-hop routing',
    ],
    platforms: 'Windows 10/11 (x64) and Android 7.0+ (ARM64 and ARMv7).',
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
};
