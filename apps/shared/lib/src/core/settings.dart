import 'dart:convert';

import 'dns_engine.dart';
import 'persistent_db.dart';
import 'xray_engine.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// Every choice the GUI makes for the core. Each field maps onto CLI flags in `args.dart`.
class CoreSettings {
  CoreSettings();
  static bool _loadedFromDisk = false;

  /// auto | wg | masque | mim | gool | tor | bypass | fox.
  ///
  /// auto tries WireGuard, then MASQUE, then MASQUE², then Gool, and keeps the first one that
  /// connects. tor skips the tunnel: the proxy (and on Android the device VPN) is plain Tor.
  /// bypass skips it too: traffic leaves directly, with the first packets of each connection
  /// reshaped so a filter cannot read the site name (no change of exit address).
  String protocol = 'auto';

  /// Bypass: resolve names with the engine's own anti-poisoning resolver.
  bool bypassDoh = true;

  /// Bypass: drop QUIC so browsers fall back to TCP, which the techniques cover.
  bool bypassDropQuic = true;
  /// Bypass auto-probe profile: balanced | aggressive | gaming.
  String bypassProfile = 'balanced';
  /// Bypass QUIC handling: drop | desync | keep.
  String bypassQuicMode = 'drop';
  /// Optional comma-separated custom DoH upstream URLs for multi-DoH racing.
  String bypassDohUrls = '';
  /// Fixed DPI bypass strategy spec (empty = Auto ladder).
  String bypassStrategy = '';
  /// Strict encrypted DNS: only the DoH forwarder answers (no plaintext/system fallback).
  bool bypassDnsStrict = false;
  /// Comma-separated allowed decoy hostnames (up to 8, --decoy-name).
  String bypassDecoyNames = '';
  /// Comma-separated ISP block-page IPs to refuse (--block-ip).
  String bypassBlockIps = '';
  /// Comma-separated stand-in CIDRs to fail fast (--fake-net, e.g. 198.18.0.0/15).
  String bypassFakeNets = '';
  /// Comma-separated domains to watch for voice/call starts (--watch, e.g. discord.media).
  String bypassWatchDomains = '';
  /// Allow HTTP CONNECT and plain HTTP proxy on non-loopback binds (--http-open).
  bool bypassHttpOpen = false;
  /// Optional upstream socks5:// or http:// server for TCP+UDP chaining (--upstream-file).
  String bypassUpstreamProxy = '';
  /// Optional fallback socks5:// or http:// server when DPI bypass fails (--fallback-file).
  String bypassFallbackProxy = '';
  /// Comma-separated allowlist domains exempt from adblock (--allow).
  String bypassAllowDomains = '';
  /// Extra raw flags forwarded to oryvex-bypass (--bypass-args).
  String bypassExtraArgs = '';

  // --- Veylo (Serverless Local Shield: Per-App Firewall, Live Monitor, DNS, Blocklists) --------
  bool veyloFirewallEnabled = true;
  bool veyloBlockMetered = false;
  bool veyloBlockBackground = false;
  bool veyloBlockScreenOff = false;
  List<String> veyloBlockedApps = <String>[];
  List<String> veyloBypassApps = <String>[];
  bool veyloMonitorEnabled = true;
  /// Encrypted DNS protocol for Veylo: doh | dot | odoh | dnscrypt
  String veyloDnsProtocol = 'doh';
  String veyloDnsEndpoint = '';
  String veyloOdohRelay = '';
  List<String> veyloBlocklists = <String>['oisd_ads', 'hagezi_multi', 'malware_phishing'];
  String veyloCustomDenylist = '';
  String veyloCustomAllowlist = '';
  bool veyloDesyncEnabled = true;

  // --- Direct / DNS engine settings (ported from Blackdey GameDns + DirectEngine) -------------

  /// Primary IPv4 resolver for DNS mode (empty = auto-selected via live race).
  String dnsPrimary = '';

  /// Optional secondary fallback IPv4 resolver for DNS mode.
  String dnsSecondary = '';

  /// Automatically race enabled resolvers and pick the fastest on connect.
  bool dnsAutoSelect = true;

  /// Custom user resolvers ("1.2.3.4 Name" per line, up to 64 servers).
  String dnsUserList = '';

  /// Domains raced by the live UDP port-53 DNS benchmark (one per line).
  String dnsRaceDomains = DirectDnsEngine.defaultDomains.join('\n');

  /// Built-in default resolver IPs toggled off by the user.
  List<String> dnsDisabledDefaults = <String>[];

  /// Direct: unfiltered DoH/DNS endpoint for anti-poisoning lookups.
  String dnsUnfiltered = DirectDnsEngine.defaultUnfilteredDns;

  /// Direct: domestic DNS resolver for local/Iran domains.
  String dnsDomestic = DirectDnsEngine.defaultDomesticDns;

  /// Direct: keep domestic Iran traffic direct.
  bool dnsIranDirect = true;

  /// Direct: scan mode (turbo | balanced | thorough).
  String dnsScanMode = 'balanced';

  /// Direct: block QUIC/UDP 443 so browsers fall back to TCP.
  bool dnsBlockQuic = true;

  /// Direct: enable IPv6 DNS resolution.
  bool dnsIpv6 = false;

  /// Direct: add UDP noise padding.
  bool dnsUdpNoise = false;

  /// Direct: enable TLS ClientHello fragmentation.
  bool dnsFragmentEnabled = false;

  /// Direct: TLS ClientHello fragment preset variant (A = 6,98,1 | B = 1,103,1).
  String dnsFragmentVariant = DirectDnsEngine.variantA;

  /// Direct: TLS ClientHello split lengths.
  String dnsHelloLengths = DirectDnsEngine.helloLengthsA;

  /// Direct: TLS ClientHello split delays (ms).
  String dnsHelloDelays = '0';

  /// Direct: TLS ClientHello max split count (0–1000).
  int dnsHelloMaxSplit = 0;

  /// Direct: enable second-stage fragmentation.
  bool dnsSecondStageEnabled = true;

  /// Direct: second-stage split lengths.
  String dnsSecondLengths = '114,1';

  /// Direct: second-stage split delays (ms).
  String dnsSecondDelays = '1';

  /// Direct: second-stage max split count (0–1000).
  int dnsSecondMaxSplit = 11;

  /// Direct: enable TCP stream fragmentation.
  bool dnsTcpFragmentEnabled = false;

  /// Direct: TCP fragment lengths.
  String dnsTcpLengths = '1';

  /// Direct: TCP fragment delays (ms).
  String dnsTcpDelays = '1';

  /// Direct: TCP fragment max split count (0–1000).
  int dnsTcpMaxSplit = 201;

  // --- Xray engine, server library & subscription settings (ported from Blackdey) -------------

  /// Selected Xray profile ID (`xray:auto` = auto-pick fastest working server).
  String xraySelectedId = XrayEngine.autoProfileId;

  /// Saved user Xray profiles (VLESS, VMess, Trojan, Shadowsocks, SOCKS, HTTP, JSON).
  List<XrayProfile> xrayProfiles = <XrayProfile>[];

  /// Saved Xray subscription URLs.
  List<XraySubscription> xraySubscriptions = <XraySubscription>[];

  /// Epoch timestamp (ms) of the last user save so deletions never revert to older mirrors.
  int savedAtMs = 0;

  /// Global whitelist: keep domestic Iranian (.ir) and LAN traffic direct across ALL connections.
  bool routeIranDirect = true;

  /// Global whitelist: comma/newline-separated domains, suffixes, IPs, or CIDRs to route direct.
  String routeDirectList = '';

  /// Global blocklist: comma/newline-separated domains, IPs, or CIDRs to block across ALL connections.
  String routeBlockList = '';

  /// Xray: keep domestic Iranian (.ir) and LAN traffic direct.
  bool xrayIranDirect = true;

  /// Xray: block ads via geosite:category-ads-all.
  bool xrayBlockAds = false;

  /// Xray: block QUIC (UDP 443).
  bool xrayBlockQuic = false;

  /// Xray: enable inbound traffic sniffing (http, tls, quic).
  bool xraySniffing = true;

  /// Xray: DNS query & routing domain strategy (`UseIPv4` | `UseIP` | `AsIs`).
  String xrayDomainStrategy = 'UseIPv4';

  /// Xray: DoH resolver URL inside Xray config.
  String xrayDohUrl = 'https://cloudflare-dns.com/dns-query';

  /// Xray: TUN MTU (`1280` | `1350` | `1400` | `1500`).
  int xrayTunMtu = 1280;

  /// Xray: enable TCP Fast Open.
  bool xrayTcpFastOpen = false;

  /// Xray: enable large socket buffers.
  bool xrayBigBuffers = false;

  /// Xray: enable Mux multiplexing.
  bool xrayMuxEnabled = false;

  /// Xray: Mux concurrency (1–64).
  int xrayMuxConcurrency = 8;

  /// Xray: enable TLS ClientHello / packet fragmentation.
  bool xrayFragmentEnabled = false;

  /// Xray: fragment packets mode (`tlshello` | `1-3`).
  String xrayFragmentPackets = 'tlshello';

  /// Xray: fragment length range (e.g. `10-20` or `100-200`).
  String xrayFragmentLength = '10-20';

  /// Xray: fragment interval ms range (e.g. `10-20`).
  String xrayFragmentInterval = '10-20';

  /// Xray: global allowInsecure TLS override.
  bool xrayAllowInsecure = false;

  /// Xray: auto-update subscriptions on launch.
  bool xrayAutoUpdateSubs = false;
  /// Measure real end-to-end HTTP delay through Xray core (e.g. to google.com/generate_204).
  bool xrayRealPing = true;
  /// Target URL for Xray real delay testing.
  String xrayPingUrl = 'https://www.google.com/generate_204';
  /// Timeout per Xray real-ping test in milliseconds.
  int xrayPingTimeoutMs = 4500;
  /// Number of concurrent Xray real-ping workers.
  int xrayPingConcurrency = 4;
  String xraySpeedtestUrl = 'https://speed.cloudflare.com/__down?bytes=15000000';
  int xraySpeedtestTimeoutSecs = 10;
  int xrayMixedConcurrency = 4;
  int xraySpeedtestPageSize = 64;
  bool xrayPingSequential = true;

  /// Where Tor leaves from, for the Tor route and for "Tor via tunnel": auto (Tor picks by
  /// bandwidth), fastest (the core measures the best-served countries) or a lowercase country
  /// code such as de.
  String torExit = 'auto';
  /// Optional preferred city (e.g. 'Dallas', 'Frankfurt') inside the selected country.
  String torExitCity = '';
  /// Optional preferred exit node IP/nickname label for UI display.
  String torExitNode = '';

  /// Fail instead of leaving from another country when the chosen exit country does not answer.
  bool torExitStrict = false;

  /// With a country picked: measure several exit relays in that country and keep the quickest
  /// circuit, instead of the first one Tor builds there.
  bool torExitBest = true;
  String torExitIps = '';

  /// Optional Cloudflare Relay for Towix WebTunnel bridges (off by default).
  bool towixRelayEnabled = false;
  String towixRelayUrl = '';

  /// Optional Cloudflare Relay for Astral ECH DoH & signed server list sync (off by default).
  bool astralRelayEnabled = false;
  String astralRelayUrl = '';

  /// Optional global OryvexVPN Relay for heavily filtered networks (off by default).
  /// Acts as a unified fallback relay for Towix, Astral, Fox, and mirror/config requests.
  bool globalRelayEnabled = false;
  String globalRelayUrl = '';

  String get effectiveGlobalRelay =>
      globalRelayEnabled ? globalRelayUrl.trim() : '';

  String get effectiveTowixRelay =>
      (towixRelayEnabled && towixRelayUrl.trim().isNotEmpty)
          ? towixRelayUrl.trim()
          : effectiveGlobalRelay;

  String get effectiveAstralRelay =>
      (astralRelayEnabled && astralRelayUrl.trim().isNotEmpty)
          ? astralRelayUrl.trim()
          : effectiveGlobalRelay;

  /// h2 | h3. Only the MASQUE carriers (masque, gool, mim) read it. HTTP/2 is the default: it
  /// rides TCP and looks like ordinary HTTPS, so it gets through where QUIC/UDP is filtered.
  String transport = 'h2';

  /// turbo | balanced | thorough | verified | ironclad
  String scan = 'balanced';

  /// auto (core default) | off | light | firewall | balanced | gfw | aggressive
  String noize = 'auto';

  /// v4 | v6 | both
  String ip = 'v4';

  int socksPort = 10808;
  bool shareLan = false;

  bool httpProxy = false;
  int httpPort = 10809;

  bool fragment = false;
  bool quickReconnect = true;
  /// When true, verifies real end-to-end internet traffic through the tunnel before marking Connected.
  bool verifyRealConnection = true;

  /// off | tor (Tor through the tunnel). Plain Tor is the `tor` protocol.
  String chain = 'off';

  /// Where the extra Tor proxy listens with chain == tor. Kept clear of the HTTP port.
  int torPort = 10810;

  // --- Astral (Gool / MIM / WireGuard / MASQUE + Astral Core country chainer) -----------------
  /// Outer carrier for Astral: auto | masque | wg | gool | mim
  String astralCarrier = 'gool';
  /// MASQUE transport for Astral: h2 | h3
  String astralTransport = 'h2';
  /// MASQUE SNI hostname for Astral
  String astralMasqueSni = 'chatgpt.com';
  /// TLS ClientHello fragmentation for Astral
  bool astralFragment = false;
  String astralFragmentSize = '10-30';
  String astralFragmentDelay = '10-20';
  /// Scan mode for Astral carrier: turbo | balanced | thorough | verified | ironclad
  String astralScan = 'turbo';
  /// Obfuscation profile for Astral carrier: auto | off | light | firewall | balanced | gfw | aggressive
  String astralNoize = 'auto';
  /// IP stack for Astral carrier: v4 | v6 | both
  String astralIp = 'both';
  /// Astral Core chaining mode: chain | reverse | only | off
  String astralCoreMode = 'chain';
  /// Astral Core exit region (empty = Auto, or 2-letter ISO code like DE, US, NL)
  String astralRegion = '';
  /// Astral Core transport: auto | cdn | direct
  String astralCoreTransport = 'auto';
  /// Selected CDN fronting sets for Astral Core
  List<String> astralCdnSets = <String>['cloudflare', 'fastly', 'cloudfront'];

  // --- Umbra (WARP MASQUE / WireGuard / Gool / MIM + embedded Tor onion exit) -----------------
  /// Outer carrier for Umbra: auto | masque | wg | gool | mim
  String umbraCarrier = 'auto';
  /// Umbra chaining mode: chain (WARP -> Tor) | reverse (Tor -> WARP) | only (Direct Tor)
  String umbraMode = 'chain';
  /// MASQUE transport for Umbra: h2 | h3
  String umbraTransport = 'h2';
  /// MASQUE SNI hostname for Umbra
  String umbraMasqueSni = 'chatgpt.com';
  /// TLS ClientHello fragmentation for Umbra
  bool umbraFragment = false;
  String umbraFragmentSize = '10-30';
  String umbraFragmentDelay = '10-20';
  /// Scan mode for Umbra carrier: turbo | balanced | thorough | verified | ironclad
  String umbraScan = 'turbo';
  /// Obfuscation profile for Umbra carrier: auto | off | light | firewall | balanced | gfw | aggressive
  String umbraNoize = 'auto';
  /// IP stack for Umbra carrier: v4 | v6 | both
  String umbraIp = 'both';
  /// Force Tor bridges inside Umbra (off by default in WARP -> Tor mode for speed)
  bool umbraUseBridges = false;

  // --- SNI Spoofing (packet-level fake TLS ClientHello injection & Xray chaining) ----------
  /// Operation mode: 'proxy' (SNI Spoof Proxy) | 'xray' (All-in-One SNI + Xray chaining).
  String sniSpoofMode = 'proxy';

  // --- SHARD (Mirror-synced VLESS/Trojan + Cloudflare Edge 24-way Race + Smart Split) --------
  bool shardSmartSplit = true;
  bool shardRotateIp = true;
  String shardCustomCfIp = '';

  // --- MITM Domain Fronting (Xray v26 local TLS repack) ---
  String mitmDohUrl = 'https://1.1.1.1/dns-query';
  String mitmGoogleIp = '';
  String mitmGoogleSni = 'www.google.com';
  String mitmFastlySni = 'github.githubassets.com';
  String mitmMetaSni = 'www.microsoft.com';
  String mitmDnsSni = 'www.microsoft.com';
  bool mitmAdBlock = false;
  bool mitmFragmentEnabled = true;
  String shardCustomSni = '';
  int shardRaceWidth = 24;
  bool shardMux = false;

  /// Spoofed TLS ClientHello SNI hostname (e.g. 'security.vercel.com').
  String sniSpoofFakeSni = 'security.vercel.com';

  /// Upstream target IP:port for the SNI Spoofing proxy listener.
  String sniSpoofTarget = '172.67.139.236:443';

  /// Local TCP listen port for the SNI Spoofing engine.
  int sniSpoofListenPort = 40443;

  /// Optional VLESS/VMess/Trojan URI chained through the local SNI Spoofing listener.
  String sniSpoofXrayUri = '';

  /// Auto-pick a clean fake SNI from Mirror / Built-in SNI pool on connect.
  bool sniSpoofAutoSelectSni = false;

  /// Upstream TCP connect timeout in seconds (default 5).
  int sniSpoofConnTimeoutSec = 5;

  /// Fake ClientHello ACK handshake timeout in seconds (default 2).
  int sniSpoofHandshakeTimeoutSec = 2;

  /// TCP keepalive idle time in seconds (default 11).
  int sniSpoofKeepaliveTimeSec = 11;

  /// TCP keepalive probe interval in seconds (default 2).
  int sniSpoofKeepaliveIntervalSec = 2;

  /// Relay buffer size in KB (default 8).
  int sniSpoofBufferSize = 8;

  /// Per-connection idle timeout in seconds (0 = disabled).
  int sniSpoofIdleTimeoutSec = 0;

  /// Graceful shutdown drain timeout in seconds (0 = immediate).
  int sniSpoofGracefulShutdownSec = 0;

  /// Optional custom newline-separated SNI scan candidates (empty = Mirror + Built-in pool).
  String sniSpoofCustomScanList = '';


  String dns = '';
  String peer = '';

  // --- Aether / OryvexCore full tuning (with smart defaults for filtered networks) ----------

  /// UDP opener ahead of HTTP/3 handshakes: auto (STUN + QUIC v2, default) | stun | quic-v2 | off.
  String masqueOpener = 'auto';

  /// MASQUE TLS ClientHello SNI: 'auto' uses the dynamic Mirror SNI pool with smart rotation,
  /// or specify a custom hostname / comma-separated list.
  String masqueSni = 'auto';

  /// TLS ClientHello fragment chunk size in bytes (default '8-16').
  String fragmentSize = '8-16';

  /// Delay between TLS ClientHello fragments in ms (default '2-10').
  String fragmentDelay = '2-10';

  /// Encrypted Client Hello mode: off (default) | auto | custom.
  String echMode = 'off';

  /// Base64 ECH config list when echMode == 'custom'.
  String echConfigBase64 = '';

  /// Domain whose ECH key `--ech auto` resolves (empty = cloudflare-ech.com).
  String echDomain = '';

  /// Resolver URL for `--ech auto` (empty = udp://1.1.1.1; supports https:// DoH + @address/@sni).
  String echDns = '';

  /// Send a GREASE ECH extension when no ECH key is offered (Chrome/Firefox behavior).
  bool echGrease = false;

  /// TLS certificate compression offered: '' (default) | brotli | zlib | zstd | brotli:zlib.
  String tlsCertCompression = '';

  /// Offer ALPS for h2/h3: '' (default) | new (Chrome current 0x44cd) | old (Chrome 120 0x4469).
  String tlsAlps = '';

  /// Include RFC 8701 GREASE values in TLS handshakes (default true, Chrome behavior).
  bool tlsGrease = true;

  /// Put a GREASE value first among signature algorithms (default false).
  bool tlsGreaseSigalgs = false;

  /// Permute TLS extensions on each handshake like Chrome (default true).
  bool tlsExtPermutation = true;

  /// Send status_request (OCSP stapling) extension like Chrome (default true).
  bool tlsOcspStapling = true;

  /// Send signed_certificate_timestamp (SCT) extension like Chrome (default true).
  bool tlsSct = true;

  /// Send session_ticket extension like Chrome (default true).
  bool tlsSessionTicket = true;

  /// Custom TLS groups in order (empty = core default P-256:X25519:P-384).
  String tlsGroups = '';

  /// Custom TLS 1.2 cipher suites separated by ':' (empty = Chrome default).
  String tlsCiphers = '';

  /// Custom TLS 1.3 cipher suites separated by ':' (empty = Chrome default).
  String tls13Ciphers = '';

  /// Bytes of server padding requested (0 = none; 1-65535, e.g. 6000 for Chrome).
  int tlsServerPadding = 0;

  /// WireGuard persistent keepalive interval in seconds (default 5).
  int wgKeepalive = 5;

  /// Retry other obfuscation profiles automatically during scan (default true).
  bool wgProfileRetry = true;

  /// End-to-end data-plane validation before declaring tunnel ready (default true).
  bool dataCheck = true;

  /// Seconds to wait for data-plane validation (default 10).
  int validateSecs = 10;

  /// Total MASQUE startup deadline in seconds (default 30).
  int startupSecs = 30;

  /// Delay before reconnecting after a tunnel drop in seconds (default 2).
  int reconnectSecs = 2;

  /// Optional upstream proxy URL (e.g. socks5://127.0.0.1:1080 or http://user:pass@host:8080).
  String upstreamProxy = '';

  /// Optional forced peer (ip:port) for HTTP/2 MASQUE transport.
  String h2Peer = '';

  /// Classic Gool mode: WireGuard-in-WireGuard instead of WireGuard-in-MASQUE (default false).
  bool goolClassic = false;

  /// Optional inner WireGuard endpoint (ip:port) for Gool.
  String goolPeer = '';

  /// Optional outer/inner hop overrides (ip:port) for classic WARP-in-WARP.
  String wiwOuter = '';
  String wiwInner = '';

  /// Optional outer/inner hop overrides (ip:port) for MASQUE-in-MASQUE.
  String mimOuter = '';
  String mimInner = '';

  /// Optional WARP API host, SNI, and connect address overrides.
  String apiHost = '';
  String apiSni = '';
  String apiAddress = '';

  /// Core resource profile: auto (default) | low | medium | high.
  String perfProfile = 'auto';

  /// Core log verbosity level: error | warn | info (default) | debug | trace.
  String logLevel = 'info';

  /// Resets all Aether / OryvexCore tunnel, MASQUE, TLS/ECH, Multi-Hop, API & performance
  /// settings back to their recommended defaults.
  void resetCoreTuningDefaults() {
    transport = 'h2';
    scan = 'balanced';
    noize = 'auto';
    ip = 'v4';
    fragment = false;
    quickReconnect = true;
    masqueOpener = 'auto';
    masqueSni = 'auto';
    fragmentSize = '8-16';
    fragmentDelay = '2-10';
    echMode = 'off';
    echConfigBase64 = '';
    echDomain = '';
    echDns = '';
    echGrease = false;
    tlsCertCompression = '';
    tlsAlps = '';
    tlsGrease = true;
    tlsGreaseSigalgs = false;
    tlsExtPermutation = true;
    tlsOcspStapling = true;
    tlsSct = true;
    tlsSessionTicket = true;
    tlsGroups = '';
    tlsCiphers = '';
    tls13Ciphers = '';
    tlsServerPadding = 0;
    wgKeepalive = 5;
    wgProfileRetry = true;
    dataCheck = true;
    validateSecs = 10;
    startupSecs = 30;
    reconnectSecs = 2;
    upstreamProxy = '';
    h2Peer = '';
    goolClassic = false;
    goolPeer = '';
    wiwOuter = '';
    wiwInner = '';
    mimOuter = '';
    mimInner = '';
    apiHost = '';
    apiSni = '';
    apiAddress = '';
    perfProfile = 'auto';
    logLevel = 'info';
    peer = '';
    dns = '';
    extraArgs = '';
  }

  /// Dark appearance is the first-launch default.
  bool darkTheme = true;
  String accentTheme = 'royal_blue';
  static const int kCurrentOnboardingVersion = 2;
  bool onboardingDone = false;
  int onboardingVersion = 0;

  /// Active smart connection profile selected in Onboarding or Settings:
  /// `smart_auto`, `astral_pro`, `shatel_fiber`, `mobile_h2`, `dpi_stealth`, `default_clean`.
  String connectionProfile = 'smart_auto';

  /// Applies one of the curated ISP/network presets to this settings object.
  void applyConnectionProfile(String profileId) {
    connectionProfile = profileId;
    switch (profileId) {
      case 'astral_pro':
        protocol = 'astral';
        astralCarrier = 'gool';
        astralTransport = 'h2';
        astralMasqueSni = 'chatgpt.com';
        astralFragment = false;
        astralIp = 'both';
        astralScan = 'turbo';
        break;
      case 'shatel_fiber':
        protocol = 'auto';
        transport = 'h3';
        masqueOpener = 'stun';
        masqueSni = 'auto';
        fragment = false;
        scan = 'balanced';
        break;
      case 'mobile_h2':
        protocol = 'auto';
        transport = 'h2';
        masqueOpener = 'auto';
        masqueSni = 'auto';
        fragment = false;
        scan = 'balanced';
        break;
      case 'dpi_stealth':
        protocol = 'auto';
        transport = 'h2';
        masqueOpener = 'stun';
        masqueSni = 'auto';
        fragment = true;
        noize = 'aggressive';
        scan = 'balanced';
        break;
      case 'shard_edge':
        protocol = 'shard';
        break;
      case 'mitm_front':
        protocol = 'mitm';
        break;
      case 'towix_auto':
        protocol = 'towix';
        break;
      case 'snispoof_clean':
        protocol = 'snispoof';
        break;
      case 'default_clean':
        protocol = 'auto';
        transport = 'h2';
        masqueOpener = 'auto';
        masqueSni = 'auto';
        fragment = false;
        noize = 'auto';
        scan = 'balanced';
        break;
      case 'smart_auto':
      default:
        connectionProfile = 'smart_auto';
        protocol = 'auto';
        transport = 'h2';
        masqueOpener = 'auto';
        masqueSni = 'auto';
        fragment = false;
        noize = 'auto';
        scan = 'balanced';
        astralCarrier = 'gool';
        astralTransport = 'h2';
        astralMasqueSni = 'chatgpt.com';
        astralFragment = false;
        astralIp = 'both';
        break;
    }
  }

  /// Android: route the whole phone through the core with a VpnService.
  bool vpnMode = true;

  /// Android: answer DNS inside the VPN with mapped addresses (no UDP needed for lookups).
  bool fakeDns = true;

  /// Android: also tunnel IPv6 in VPN mode.
  bool vpnIpv6 = true;

  /// Windows: point the system (WinINet) proxy at the core's HTTP proxy while connected.
  /// Bypass enables this automatically, even when this preference is off.
  bool systemProxy = false;


  /// Discord Rich Presence (Windows local IPC + optional Android Gateway).
  /// Reduces/disables UI transition animations for low-end CPUs and weak/integrated GPUs.
  bool reduceAnimations = false;

  bool discordRpcEnabled = true;
  bool discordRpcShowWhenDisconnected = true;
  bool discordRpcShowProtocol = true;
  bool discordRpcShowLocation = true;
  bool discordRpcShowElapsed = true;
  bool discordRpcShowButton = true;
  String discordAndroidToken = '';

  bool verbose = false;
  String extraArgs = '';

  // --- App behaviour --------------------------------------------------------------------------

  /// Connect as soon as the app opens.
  bool autoConnect = false;

  /// Bring the tunnel back by itself when it drops after it was connected.
  bool autoReconnect = true;

  /// Windows: start OryvexVPN when you sign in (HKCU Run, shared with the installer).
  bool launchAtStartup = false;

  /// Windows: when started at sign-in, stay in the tray instead of opening the window.
  bool startInTray = true;

  /// Windows: what the close button does: ask | tray | quit.
  String closeAction = 'ask';

  // --- Updates and history --------------------------------------------------------------------

  /// Look for a newer release on launch and every few hours after.
  bool checkUpdates = true;

  /// A release the user chose to skip: no badge or banner for it (Updates still lists it).
  String skippedVersion = '';

  /// Keep a short local list of past sessions (time, route, data). Never leaves the device.
  bool keepHistory = true;

  static const _key = 'oryvexcore.settings.v1';

  /// Bumped when the default protocol changed. Settings saved before 2 kept MASQUE only because
  /// it used to be the default, so they move to Auto once. 3 removed SSTP and made Tor a route.
  static const _protocolVersion = 3;

  /// Bumped when the default carrier changed. Settings saved before 1 kept HTTP/3 only because
  /// it used to be the default, so they move to HTTP/2 once.
  static const _carrierVersion = 1;

  /// No tunnel: the main proxy is plain Tor.
  bool get torOnly => protocol == 'tor';

  /// No tunnel: Towix Core full-auto obfuscated engine with 30 top exit countries.
  bool get towixOnly => protocol == 'towix';


  /// No tunnel: the main proxy is the Bypass engine, going out directly.
  bool get bypassOnly => protocol == 'bypass';

  /// No tunnel: Veylo serverless local shield (Per-App Firewall + Live Monitor + Encrypted DNS + Blocklists).
  bool get veyloOnly => protocol == 'veylo';

  /// The Fox account-based VPN connection.
  bool get foxOnly => protocol == 'fox';

  /// Direct / DNS-only mode: zero-latency resolver switching & live DNS racing.
  bool get dnsOnly => protocol == 'dns';

  /// Xray-core route (VLESS, VMess, Trojan, Shadowsocks, Subscriptions).

  bool get xrayOnly => protocol == 'xray';
  bool get shardOnly => protocol == 'shard';
  bool get mitmOnly => protocol == 'mitm';
  bool get astralOnly => protocol == 'astral';
  bool get umbraOnly => protocol == 'umbra';
  bool get sniSpoofOnly => protocol == 'snispoof';

  /// Goes out directly, with an engine of its own on the SOCKS5 port (Bypass / Veylo).
  bool get directOnly => bypassOnly || veyloOnly;

  /// Routes that manage their own dedicated engine rather than the standard direct edge tunnel.
  bool get noTunnel => torOnly || towixOnly || bypassOnly || veyloOnly || foxOnly || dnsOnly || xrayOnly || shardOnly || mitmOnly || sniSpoofOnly || umbraOnly;

  /// Tor's exit choice is in play for this configuration.
  bool get usesTorExit => torOnly || towixOnly || umbraOnly || chain == 'tor';

  /// Whether the core starts its HTTP listener for the selected platform.
  bool hasHttpProxyListener({required bool android}) =>
      !foxOnly && !dnsOnly && (httpProxy || (!android && (systemProxy || directOnly)));

  /// Resets all Umbra (WARP + Tor) settings to their clean defaults.
  void resetUmbraDefaults() {
    umbraCarrier = 'auto';
    umbraMode = 'chain';
    umbraTransport = 'h2';
    umbraMasqueSni = 'chatgpt.com';
    umbraFragment = false;
    umbraFragmentSize = '10-30';
    umbraFragmentDelay = '10-20';
    umbraScan = 'turbo';
    umbraNoize = 'auto';
    umbraIp = 'both';
    umbraUseBridges = false;
  }

  /// Resets all Direct / DNS settings to their clean defaults.
  void resetDirectDnsDefaults() {
    dnsPrimary = '';
    dnsSecondary = '';
    dnsAutoSelect = true;
    dnsUserList = '';
    dnsRaceDomains = DirectDnsEngine.defaultDomains.join('\n');
    dnsDisabledDefaults = <String>[];
    dnsUnfiltered = DirectDnsEngine.defaultUnfilteredDns;
    dnsDomestic = DirectDnsEngine.defaultDomesticDns;
    dnsIranDirect = true;
    dnsScanMode = 'balanced';
    dnsBlockQuic = true;
    dnsIpv6 = false;
    dnsUdpNoise = false;
    dnsFragmentEnabled = false;
    dnsFragmentVariant = DirectDnsEngine.variantA;
    dnsHelloLengths = DirectDnsEngine.helloLengthsA;
    dnsHelloDelays = '0';
    dnsHelloMaxSplit = 0;
    dnsSecondStageEnabled = true;
    dnsSecondLengths = '114,1';
    dnsSecondDelays = '1';
    dnsSecondMaxSplit = 11;
    dnsTcpFragmentEnabled = false;
    dnsTcpLengths = '1';
    dnsTcpDelays = '1';
    dnsTcpMaxSplit = 201;
  }

  /// Resets all Xray engine tuning knobs to defaults (keeps user servers & subscriptions).
  void resetXrayDefaults() {
    routeIranDirect = true;
    routeDirectList = '';
    routeBlockList = '';
    xrayIranDirect = true;
    xrayBlockAds = false;
    xrayBlockQuic = false;
    xraySniffing = true;
    xrayDomainStrategy = 'UseIPv4';
    xrayDohUrl = 'https://cloudflare-dns.com/dns-query';
    xrayTunMtu = 1280;
    xrayTcpFastOpen = false;
    xrayBigBuffers = false;
    xrayMuxEnabled = false;
    xrayMuxConcurrency = 8;
    xrayFragmentEnabled = false;
    xrayFragmentPackets = 'tlshello';
    xrayFragmentLength = '10-20';
    xrayFragmentInterval = '10-20';
    xrayAllowInsecure = false;
    xrayAutoUpdateSubs = false;
    xrayRealPing = true;
    xrayPingUrl = 'https://www.google.com/generate_204';
    xrayPingTimeoutMs = 4500;
    xrayPingConcurrency = 4;
  }

  static List<String> _splitRouteEntries(String raw) {
    final out = <String>[];
    for (final part in raw.split(RegExp(r'[,;\r\n]+'))) {
      var cleaned = part.trim();
      if (cleaned.isEmpty || cleaned.startsWith('#')) continue;
      // Strip pasted URL schemes/paths (e.g. https://sub.example.com/path -> sub.example.com)
      final lower = cleaned.toLowerCase();
      if (lower.startsWith('http://') || lower.startsWith('https://')) {
        final parsed = Uri.tryParse(cleaned);
        if (parsed != null && parsed.host.isNotEmpty) {
          cleaned = parsed.host.toLowerCase();
        }
      }
      if (cleaned.isNotEmpty && !out.contains(cleaned)) out.add(cleaned);
    }
    return out;
  }

  /// Parsed custom direct/whitelist entries for all connections.
  List<String> get parsedRouteDirectEntries => _splitRouteEntries(routeDirectList);

  /// Parsed custom blocklist entries for all connections.
  List<String> get parsedRouteBlockEntries => _splitRouteEntries(routeBlockList);

  /// Entries formatted for Windows WinINet `ProxyOverride` (in addition to loopback/LAN).
  List<String> get windowsProxyOverrides {
    final out = <String>[];
    if (routeIranDirect) out.add('*.ir');
    for (final entry in parsedRouteDirectEntries) {
      var e = entry.trim();
      var exactOnly = false;
      if (e.contains(':')) {
        final idx = e.indexOf(':');
        final prefix = e.substring(0, idx).toLowerCase();
        if (prefix == 'domain' || prefix == 'suffix') {
          e = e.substring(idx + 1).trim();
        } else if (prefix == 'full' || prefix == 'exact') {
          e = e.substring(idx + 1).trim();
          exactOnly = true;
        } else if (prefix == 'keyword') {
          final kw = e.substring(idx + 1).trim();
          if (kw.isNotEmpty && !out.contains('*$kw*')) out.add('*$kw*');
          continue;
        } else {
          continue;
        }
      }
      if (e.isEmpty || e.contains('/')) continue;
      if (exactOnly) {
        final bare = e.replaceFirst(RegExp(r'^\*?\.?'), '');
        if (bare.isNotEmpty && !out.contains(bare)) out.add(bare);
        continue;
      }
      // Mid/multi-wildcard globs like *.google.* or api-*.example.com are valid in WinINet directly
      final strippedLeading = e.replaceFirst(RegExp(r'^\*\.?'), '').replaceFirst(RegExp(r'^\.+'), '');
      if (strippedLeading.contains('*')) {
        final glob = e.startsWith('.') ? '*$e' : e;
        if (!out.contains(glob)) out.add(glob);
        continue;
      }
      if (strippedLeading.isEmpty) continue;
      final wildcard = '*.$strippedLeading';
      if (!out.contains(wildcard)) out.add(wildcard);
      if (!out.contains(strippedLeading)) out.add(strippedLeading);
    }
    return out;
  }

  Map<String, dynamic> toJson() => {
        'protocol': protocol,
        'protocolVersion': _protocolVersion,
        'bypassDoh': bypassDoh,
        'bypassDropQuic': bypassDropQuic,
        'bypassProfile': bypassProfile,
        'bypassQuicMode': bypassQuicMode == 'desync' ? 'desync' : (bypassDropQuic ? 'drop' : 'keep'),
        'bypassDohUrls': bypassDohUrls,
        'bypassStrategy': bypassStrategy,
        'bypassDnsStrict': bypassDnsStrict,
        'bypassDecoyNames': bypassDecoyNames,
        'bypassBlockIps': bypassBlockIps,
        'bypassFakeNets': bypassFakeNets,
        'bypassWatchDomains': bypassWatchDomains,
        'bypassHttpOpen': bypassHttpOpen,
        'bypassUpstreamProxy': bypassUpstreamProxy,
        'bypassFallbackProxy': bypassFallbackProxy,
        'bypassAllowDomains': bypassAllowDomains,
        'bypassExtraArgs': bypassExtraArgs,
        'veyloFirewallEnabled': veyloFirewallEnabled,
        'veyloBlockMetered': veyloBlockMetered,
        'veyloBlockBackground': veyloBlockBackground,
        'veyloBlockScreenOff': veyloBlockScreenOff,
        'veyloBlockedApps': veyloBlockedApps,
        'veyloBypassApps': veyloBypassApps,
        'veyloMonitorEnabled': veyloMonitorEnabled,
        'veyloDnsProtocol': veyloDnsProtocol,
        'veyloDnsEndpoint': veyloDnsEndpoint,
        'veyloOdohRelay': veyloOdohRelay,
        'veyloBlocklists': veyloBlocklists,
        'veyloCustomDenylist': veyloCustomDenylist,
        'veyloCustomAllowlist': veyloCustomAllowlist,
        'veyloDesyncEnabled': veyloDesyncEnabled,
        'torExitIps': torExitIps,
        'dnsPrimary': dnsPrimary,
        'dnsSecondary': dnsSecondary,
        'dnsAutoSelect': dnsAutoSelect,
        'dnsUserList': dnsUserList,
        'dnsRaceDomains': dnsRaceDomains,
        'dnsDisabledDefaults': dnsDisabledDefaults,
        'dnsUnfiltered': dnsUnfiltered,
        'dnsDomestic': dnsDomestic,
        'dnsIranDirect': dnsIranDirect,
        'dnsScanMode': dnsScanMode,
        'dnsBlockQuic': dnsBlockQuic,
        'dnsIpv6': dnsIpv6,
        'dnsUdpNoise': dnsUdpNoise,
        'dnsFragmentEnabled': dnsFragmentEnabled,
        'dnsFragmentVariant': dnsFragmentVariant,
        'dnsHelloLengths': dnsHelloLengths,
        'dnsHelloDelays': dnsHelloDelays,
        'dnsHelloMaxSplit': dnsHelloMaxSplit,
        'dnsSecondStageEnabled': dnsSecondStageEnabled,
        'dnsSecondLengths': dnsSecondLengths,
        'dnsSecondDelays': dnsSecondDelays,
        'dnsSecondMaxSplit': dnsSecondMaxSplit,
        'dnsTcpFragmentEnabled': dnsTcpFragmentEnabled,
        'dnsTcpLengths': dnsTcpLengths,
        'dnsTcpDelays': dnsTcpDelays,
        'dnsTcpMaxSplit': dnsTcpMaxSplit,
        'xraySelectedId': xraySelectedId,
        'xrayProfiles': xrayProfiles.map((e) => e.toJson()).toList(),
        'xraySubscriptions': xraySubscriptions.map((e) => e.toJson()).toList(),
        'savedAtMs': savedAtMs,
        'routeIranDirect': routeIranDirect,
        'routeDirectList': routeDirectList,
        'routeBlockList': routeBlockList,
        'xrayIranDirect': xrayIranDirect,
        'xrayBlockAds': xrayBlockAds,
        'xrayBlockQuic': xrayBlockQuic,
        'xraySniffing': xraySniffing,
        'xrayDomainStrategy': xrayDomainStrategy,
        'xrayDohUrl': xrayDohUrl,
        'xrayTunMtu': xrayTunMtu,
        'xrayTcpFastOpen': xrayTcpFastOpen,
        'xrayBigBuffers': xrayBigBuffers,
        'xrayMuxEnabled': xrayMuxEnabled,
        'xrayMuxConcurrency': xrayMuxConcurrency,
        'xrayFragmentEnabled': xrayFragmentEnabled,
        'xrayFragmentPackets': xrayFragmentPackets,
        'xrayFragmentLength': xrayFragmentLength,
        'xrayFragmentInterval': xrayFragmentInterval,
        'xrayAllowInsecure': xrayAllowInsecure,
        'xrayAutoUpdateSubs': xrayAutoUpdateSubs,
        'xrayRealPing': xrayRealPing,
        'xrayPingUrl': xrayPingUrl,
        'xrayPingTimeoutMs': xrayPingTimeoutMs,
        'xrayPingConcurrency': xrayPingConcurrency,
        'xraySpeedtestUrl': xraySpeedtestUrl,
        'xraySpeedtestTimeoutSecs': xraySpeedtestTimeoutSecs,
        'xrayMixedConcurrency': xrayMixedConcurrency,
        'xraySpeedtestPageSize': xraySpeedtestPageSize,
        'xrayPingSequential': xrayPingSequential,
        'torExit': torExit,
        'torExitCity': torExitCity,
        'torExitNode': torExitNode,
        'torExitStrict': torExitStrict,
        'torExitBest': torExitBest,
        'towixRelayEnabled': towixRelayEnabled,
        'towixRelayUrl': towixRelayUrl,
        'astralRelayEnabled': astralRelayEnabled,
        'astralRelayUrl': astralRelayUrl,
        'globalRelayEnabled': globalRelayEnabled,
        'globalRelayUrl': globalRelayUrl,
        'transport': transport,
        'carrierVersion': _carrierVersion,
        'scan': scan,
        'noize': noize,
        'ip': ip,
        'socksPort': socksPort,
        'shareLan': shareLan,
        'httpProxy': httpProxy,
        'httpPort': httpPort,
        'fragment': fragment,
        'quickReconnect': quickReconnect,
        'verifyRealConnection': verifyRealConnection,
        'chain': chain,
        'torPort': torPort,
        'astralCarrier': astralCarrier,
        'astralTransport': astralTransport,
        'astralMasqueSni': astralMasqueSni,
        'astralFragment': astralFragment,
        'astralFragmentSize': astralFragmentSize,
        'astralFragmentDelay': astralFragmentDelay,
        'astralScan': astralScan,
        'astralNoize': astralNoize,
        'astralIp': astralIp,
        'astralCoreMode': astralCoreMode,
        'sniSpoofMode': sniSpoofMode,
        'shardSmartSplit': shardSmartSplit,
        'shardRotateIp': shardRotateIp,
        'shardCustomCfIp': shardCustomCfIp,
        'mitmDohUrl': mitmDohUrl,
        'mitmGoogleIp': mitmGoogleIp,
        'mitmGoogleSni': mitmGoogleSni,
        'mitmFastlySni': mitmFastlySni,
        'mitmMetaSni': mitmMetaSni,
        'mitmDnsSni': mitmDnsSni,
        'mitmAdBlock': mitmAdBlock,
        'mitmFragmentEnabled': mitmFragmentEnabled,
        'shardCustomSni': shardCustomSni,
        'shardRaceWidth': shardRaceWidth,
        'shardMux': shardMux,
        'sniSpoofFakeSni': sniSpoofFakeSni,
        'sniSpoofTarget': sniSpoofTarget,
        'sniSpoofListenPort': sniSpoofListenPort,
        'sniSpoofXrayUri': sniSpoofXrayUri,
        'sniSpoofAutoSelectSni': sniSpoofAutoSelectSni,
        'sniSpoofConnTimeoutSec': sniSpoofConnTimeoutSec,
        'sniSpoofHandshakeTimeoutSec': sniSpoofHandshakeTimeoutSec,
        'sniSpoofKeepaliveTimeSec': sniSpoofKeepaliveTimeSec,
        'sniSpoofKeepaliveIntervalSec': sniSpoofKeepaliveIntervalSec,
        'sniSpoofBufferSize': sniSpoofBufferSize,
        'sniSpoofIdleTimeoutSec': sniSpoofIdleTimeoutSec,
        'sniSpoofGracefulShutdownSec': sniSpoofGracefulShutdownSec,
        'sniSpoofCustomScanList': sniSpoofCustomScanList,
        'astralRegion': astralRegion,
        'astralCoreTransport': astralCoreTransport,
        'astralCdnSets': astralCdnSets,
        'umbraCarrier': umbraCarrier,
        'umbraMode': umbraMode,
        'umbraTransport': umbraTransport,
        'umbraMasqueSni': umbraMasqueSni,
        'umbraFragment': umbraFragment,
        'umbraFragmentSize': umbraFragmentSize,
        'umbraFragmentDelay': umbraFragmentDelay,
        'umbraScan': umbraScan,
        'umbraNoize': umbraNoize,
        'umbraIp': umbraIp,
        'umbraUseBridges': umbraUseBridges,
        'dns': dns,
        'peer': peer,
        'masqueOpener': masqueOpener,
        'masqueSni': masqueSni,
        'fragmentSize': fragmentSize,
        'fragmentDelay': fragmentDelay,
        'echMode': echMode,
        'echConfigBase64': echConfigBase64,
        'echDomain': echDomain,
        'echDns': echDns,
        'echGrease': echGrease,
        'tlsCertCompression': tlsCertCompression,
        'tlsAlps': tlsAlps,
        'tlsGrease': tlsGrease,
        'tlsGreaseSigalgs': tlsGreaseSigalgs,
        'tlsExtPermutation': tlsExtPermutation,
        'tlsOcspStapling': tlsOcspStapling,
        'tlsSct': tlsSct,
        'tlsSessionTicket': tlsSessionTicket,
        'tlsGroups': tlsGroups,
        'tlsCiphers': tlsCiphers,
        'tls13Ciphers': tls13Ciphers,
        'tlsServerPadding': tlsServerPadding,
        'wgKeepalive': wgKeepalive,
        'wgProfileRetry': wgProfileRetry,
        'dataCheck': dataCheck,
        'validateSecs': validateSecs,
        'startupSecs': startupSecs,
        'reconnectSecs': reconnectSecs,
        'upstreamProxy': upstreamProxy,
        'h2Peer': h2Peer,
        'goolClassic': goolClassic,
        'goolPeer': goolPeer,
        'wiwOuter': wiwOuter,
        'wiwInner': wiwInner,
        'mimOuter': mimOuter,
        'mimInner': mimInner,
        'apiHost': apiHost,
        'apiSni': apiSni,
        'apiAddress': apiAddress,
        'perfProfile': perfProfile,
        'logLevel': logLevel,
        'darkTheme': darkTheme,
        'accentTheme': accentTheme,
        'onboardingDone': onboardingDone,
        'onboardingVersion': onboardingVersion,
        'connectionProfile': connectionProfile,
        'vpnMode': vpnMode,
        'fakeDns': fakeDns,
        'vpnIpv6': vpnIpv6,
        'systemProxy': systemProxy,
        'reduceAnimations': reduceAnimations,
        'discordRpcEnabled': discordRpcEnabled,
        'discordRpcShowWhenDisconnected': discordRpcShowWhenDisconnected,
        'discordRpcShowProtocol': discordRpcShowProtocol,
        'discordRpcShowLocation': discordRpcShowLocation,
        'discordRpcShowElapsed': discordRpcShowElapsed,
        'discordRpcShowButton': discordRpcShowButton,
        'discordAndroidToken': discordAndroidToken,
        'verbose': verbose,
        'extraArgs': extraArgs,
        'autoConnect': autoConnect,
        'autoReconnect': autoReconnect,
        'launchAtStartup': launchAtStartup,
        'startInTray': startInTray,
        'closeAction': closeAction,
        'checkUpdates': checkUpdates,
        'skippedVersion': skippedVersion,
        'keepHistory': keepHistory,
      };

  static CoreSettings fromJson(Map<String, dynamic> j) {
    final s = CoreSettings();
    String str(String k, String d, [Map<String, String>? allowed]) {
      final v = j[k];
      if (v is! String) return d;
      if (allowed != null && !allowed.containsKey(v)) return d;
      return v;
    }

    bool flag(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    int port(String k, int d) {
      final v = j[k];
      return v is int && v > 0 && v < 65536 ? v : d;
    }

    // Unknown protocols (SSTP, removed in 3) fall back on Auto through the allowed list.
    s.protocol = str('protocol', s.protocol, Choices.protocols);
    if (s.protocol == 'dns') s.protocol = 'auto';
    final version = j['protocolVersion'];
    if ((version is! int || version < 2) && s.protocol == 'masque') s.protocol = 'auto';
    s.bypassDoh = flag('bypassDoh', s.bypassDoh);
    s.bypassDropQuic = flag('bypassDropQuic', s.bypassDropQuic);
    s.bypassProfile = str('bypassProfile', s.bypassProfile, Choices.bypassProfiles);
    final rawQuic = j['bypassQuicMode'];
    if (rawQuic is String && Choices.bypassQuicModes.containsKey(rawQuic)) {
      s.bypassQuicMode = rawQuic;
      s.bypassDropQuic = rawQuic == 'drop';
    } else {
      s.bypassQuicMode = s.bypassDropQuic ? 'drop' : 'keep';
    }
    final rawDohUrls = j['bypassDohUrls'];
    if (rawDohUrls is String) s.bypassDohUrls = rawDohUrls.trim();
    final rawBypassStrategy = j['bypassStrategy'];
    if (rawBypassStrategy is String) s.bypassStrategy = rawBypassStrategy.trim();
    s.bypassDnsStrict = flag('bypassDnsStrict', s.bypassDnsStrict);
    final rawDecoys = j['bypassDecoyNames'];
    if (rawDecoys is String) s.bypassDecoyNames = rawDecoys.trim();
    final rawBlockIps = j['bypassBlockIps'];
    if (rawBlockIps is String) s.bypassBlockIps = rawBlockIps.trim();
    final rawFakeNets = j['bypassFakeNets'];
    if (rawFakeNets is String) s.bypassFakeNets = rawFakeNets.trim();
    final rawWatch = j['bypassWatchDomains'];
    if (rawWatch is String) s.bypassWatchDomains = rawWatch.trim();
    s.bypassHttpOpen = flag('bypassHttpOpen', s.bypassHttpOpen);
    final rawUpstream = j['bypassUpstreamProxy'];
    if (rawUpstream is String) s.bypassUpstreamProxy = rawUpstream.trim();
    final rawFallback = j['bypassFallbackProxy'];
    if (rawFallback is String) s.bypassFallbackProxy = rawFallback.trim();
    final rawAllow = j['bypassAllowDomains'];
    if (rawAllow is String) s.bypassAllowDomains = rawAllow.trim();
    final rawExtra = j['bypassExtraArgs'];
    if (rawExtra is String) s.bypassExtraArgs = rawExtra.trim();
    s.veyloFirewallEnabled = flag('veyloFirewallEnabled', s.veyloFirewallEnabled);
    s.veyloBlockMetered = flag('veyloBlockMetered', s.veyloBlockMetered);
    s.veyloBlockBackground = flag('veyloBlockBackground', s.veyloBlockBackground);
    s.veyloBlockScreenOff = flag('veyloBlockScreenOff', s.veyloBlockScreenOff);
    final rawVeyloBlocked = j['veyloBlockedApps'];
    if (rawVeyloBlocked is List) {
      s.veyloBlockedApps = rawVeyloBlocked.whereType<String>().toList();
    }
    final rawVeyloBypass = j['veyloBypassApps'];
    if (rawVeyloBypass is List) {
      s.veyloBypassApps = rawVeyloBypass.whereType<String>().toList();
    }
    s.veyloMonitorEnabled = flag('veyloMonitorEnabled', s.veyloMonitorEnabled);
    s.veyloDnsProtocol = str('veyloDnsProtocol', s.veyloDnsProtocol, const <String, String>{'doh': '', 'dot': '', 'odoh': '', 'dnscrypt': ''});
    s.veyloDnsEndpoint = str('veyloDnsEndpoint', s.veyloDnsEndpoint);
    s.veyloOdohRelay = str('veyloOdohRelay', s.veyloOdohRelay);
    final rawVeyloLists = j['veyloBlocklists'];
    if (rawVeyloLists is List) {
      s.veyloBlocklists = rawVeyloLists.whereType<String>().toList();
    }
    s.veyloCustomDenylist = str('veyloCustomDenylist', s.veyloCustomDenylist);
    s.veyloCustomAllowlist = str('veyloCustomAllowlist', s.veyloCustomAllowlist);
    s.veyloDesyncEnabled = flag('veyloDesyncEnabled', s.veyloDesyncEnabled);
    int boundedInt(String k, int d, int minV, int maxV) {
      final v = j[k];
      return v is int ? v.clamp(minV, maxV) : d;
    }

    s.torExitIps = str('torExitIps', s.torExitIps);
    s.dnsPrimary = str('dnsPrimary', s.dnsPrimary);
    s.dnsSecondary = str('dnsSecondary', s.dnsSecondary);
    s.dnsAutoSelect = flag('dnsAutoSelect', s.dnsAutoSelect);
    s.dnsUserList = str('dnsUserList', s.dnsUserList);
    s.dnsRaceDomains = str('dnsRaceDomains', s.dnsRaceDomains);
    final disabledRaw = j['dnsDisabledDefaults'];
    if (disabledRaw is List) {
      s.dnsDisabledDefaults = disabledRaw.whereType<String>().toList();
    }
    s.dnsUnfiltered = str('dnsUnfiltered', s.dnsUnfiltered);
    s.dnsDomestic = str('dnsDomestic', s.dnsDomestic);
    s.dnsIranDirect = flag('dnsIranDirect', s.dnsIranDirect);
    s.dnsScanMode = str('dnsScanMode', s.dnsScanMode, DirectDnsEngine.scanModes);
    s.dnsBlockQuic = flag('dnsBlockQuic', s.dnsBlockQuic);
    s.dnsIpv6 = flag('dnsIpv6', s.dnsIpv6);
    s.dnsUdpNoise = flag('dnsUdpNoise', s.dnsUdpNoise);
    s.dnsFragmentEnabled = flag('dnsFragmentEnabled', s.dnsFragmentEnabled);
    s.dnsFragmentVariant = str('dnsFragmentVariant', s.dnsFragmentVariant) == DirectDnsEngine.variantB
        ? DirectDnsEngine.variantB
        : DirectDnsEngine.variantA;
    s.dnsHelloLengths = DirectDnsEngine.cleanRangeList(
      str('dnsHelloLengths', s.dnsHelloLengths),
      s.dnsFragmentVariant == DirectDnsEngine.variantB
          ? DirectDnsEngine.helloLengthsB
          : DirectDnsEngine.helloLengthsA,
    );
    s.dnsHelloDelays = DirectDnsEngine.cleanRangeList(str('dnsHelloDelays', s.dnsHelloDelays), '0');
    s.dnsHelloMaxSplit = boundedInt('dnsHelloMaxSplit', s.dnsHelloMaxSplit, 0, 1000);
    s.dnsSecondStageEnabled = flag('dnsSecondStageEnabled', s.dnsSecondStageEnabled);
    s.dnsSecondLengths = DirectDnsEngine.cleanRangeList(str('dnsSecondLengths', s.dnsSecondLengths), '114,1');
    s.dnsSecondDelays = DirectDnsEngine.cleanRangeList(str('dnsSecondDelays', s.dnsSecondDelays), '1');
    s.dnsSecondMaxSplit = boundedInt('dnsSecondMaxSplit', s.dnsSecondMaxSplit, 0, 1000);
    s.dnsTcpFragmentEnabled = flag('dnsTcpFragmentEnabled', s.dnsTcpFragmentEnabled);
    s.dnsTcpLengths = DirectDnsEngine.cleanRangeList(str('dnsTcpLengths', s.dnsTcpLengths), '1');
    s.dnsTcpDelays = DirectDnsEngine.cleanRangeList(str('dnsTcpDelays', s.dnsTcpDelays), '1');
    s.dnsTcpMaxSplit = boundedInt('dnsTcpMaxSplit', s.dnsTcpMaxSplit, 0, 1000);
    s.xraySelectedId = str('xraySelectedId', s.xraySelectedId);
    final rawProfiles = j['xrayProfiles'];
    if (rawProfiles is List) {
      s.xrayProfiles = rawProfiles
          .whereType<Map<String, dynamic>>()
          .map(XrayProfile.fromJson)
          .whereType<XrayProfile>()
          .toList();
    }
    final rawSubs = j['xraySubscriptions'];
    if (rawSubs is List) {
      s.xraySubscriptions = rawSubs
          .whereType<Map<String, dynamic>>()
          .map(XraySubscription.fromJson)
          .whereType<XraySubscription>()
          .toList();
    }
    s.routeIranDirect = flag('routeIranDirect', s.routeIranDirect);
    s.routeDirectList = str('routeDirectList', s.routeDirectList);
    s.routeBlockList = str('routeBlockList', s.routeBlockList);
    s.xrayIranDirect = flag('xrayIranDirect', s.xrayIranDirect);
    s.xrayBlockAds = flag('xrayBlockAds', s.xrayBlockAds);
    s.xrayBlockQuic = flag('xrayBlockQuic', s.xrayBlockQuic);
    s.xraySniffing = flag('xraySniffing', s.xraySniffing);
    s.xrayDomainStrategy = str('xrayDomainStrategy', s.xrayDomainStrategy, XrayEngine.domainStrategies);
    s.xrayDohUrl = str('xrayDohUrl', s.xrayDohUrl);
    s.xrayTunMtu = boundedInt('xrayTunMtu', s.xrayTunMtu, 1280, 1500);
    s.xrayTcpFastOpen = flag('xrayTcpFastOpen', s.xrayTcpFastOpen);
    s.xrayBigBuffers = flag('xrayBigBuffers', s.xrayBigBuffers);
    s.xrayMuxEnabled = flag('xrayMuxEnabled', s.xrayMuxEnabled);
    s.xrayMuxConcurrency = boundedInt('xrayMuxConcurrency', s.xrayMuxConcurrency, 1, 64);
    s.xrayFragmentEnabled = flag('xrayFragmentEnabled', s.xrayFragmentEnabled);
    s.xrayFragmentPackets = str('xrayFragmentPackets', s.xrayFragmentPackets, XrayEngine.fragmentPacketModes);
    s.xrayFragmentLength = str('xrayFragmentLength', s.xrayFragmentLength);
    s.xrayFragmentInterval = str('xrayFragmentInterval', s.xrayFragmentInterval);
    s.xrayAllowInsecure = flag('xrayAllowInsecure', s.xrayAllowInsecure);
    s.xrayAutoUpdateSubs = flag('xrayAutoUpdateSubs', s.xrayAutoUpdateSubs);
    s.xrayRealPing = flag('xrayRealPing', s.xrayRealPing);
    s.xrayPingUrl = str('xrayPingUrl', s.xrayPingUrl);
    s.xrayPingTimeoutMs = boundedInt('xrayPingTimeoutMs', s.xrayPingTimeoutMs, 1500, 15000);
    s.xrayPingConcurrency = boundedInt('xrayPingConcurrency', s.xrayPingConcurrency, 1, 10);
    final exit = j['torExit'];
    if (exit is String && Choices.isTorExit(exit)) s.torExit = exit;
    s.torExitCity = str('torExitCity', s.torExitCity);
    s.torExitNode = str('torExitNode', s.torExitNode);
    s.torExitStrict = flag('torExitStrict', s.torExitStrict);
    s.torExitBest = flag('torExitBest', s.torExitBest);
    s.towixRelayEnabled = flag('towixRelayEnabled', s.towixRelayEnabled);
    s.towixRelayUrl = str('towixRelayUrl', s.towixRelayUrl);
    s.astralRelayEnabled = flag('astralRelayEnabled', s.astralRelayEnabled);
    s.astralRelayUrl = str('astralRelayUrl', s.astralRelayUrl);
    s.globalRelayEnabled = flag('globalRelayEnabled', s.globalRelayEnabled);
    s.globalRelayUrl = str('globalRelayUrl', s.globalRelayUrl);
    s.transport = str('transport', s.transport, Choices.transports);
    final carrier = j['carrierVersion'];
    if (carrier is! int || carrier < 1) s.transport = 'h2';
    s.scan = str('scan', s.scan, Choices.scans);
    s.noize = str('noize', s.noize, Choices.noizes);
    s.ip = str('ip', s.ip, Choices.ips);
    s.socksPort = port('socksPort', s.socksPort);
    s.shareLan = flag('shareLan', s.shareLan);
    s.httpProxy = flag('httpProxy', s.httpProxy);
    s.httpPort = port('httpPort', s.httpPort);
    s.fragment = flag('fragment', s.fragment);
    s.quickReconnect = flag('quickReconnect', s.quickReconnect);
    s.verifyRealConnection = flag('verifyRealConnection', s.verifyRealConnection);
    s.torPort = port('torPort', s.torPort);
    s.astralCarrier = str('astralCarrier', s.astralCarrier);
    if (!const <String>{'auto', 'masque', 'wg', 'gool', 'mim'}.contains(s.astralCarrier)) s.astralCarrier = 'auto';
    s.astralTransport = str('astralTransport', s.astralTransport, Choices.transports);
    s.astralMasqueSni = str('astralMasqueSni', s.astralMasqueSni);
    if (s.astralMasqueSni.trim().isEmpty) s.astralMasqueSni = 'chatgpt.com';
    s.astralFragment = flag('astralFragment', s.astralFragment);
    s.astralFragmentSize = str('astralFragmentSize', s.astralFragmentSize);
    s.astralFragmentDelay = str('astralFragmentDelay', s.astralFragmentDelay);
    s.astralScan = str('astralScan', s.astralScan, Choices.scans);
    s.astralNoize = str('astralNoize', s.astralNoize, Choices.noizes);
    s.astralIp = str('astralIp', s.astralIp, Choices.ips);
    s.umbraCarrier = str('umbraCarrier', s.umbraCarrier);
    if (!const <String>{'auto', 'masque', 'wg', 'gool', 'mim'}.contains(s.umbraCarrier)) s.umbraCarrier = 'auto';
    s.umbraMode = str('umbraMode', s.umbraMode);
    if (!const <String>{'chain', 'reverse', 'only'}.contains(s.umbraMode)) s.umbraMode = 'chain';
    s.umbraTransport = str('umbraTransport', s.umbraTransport, Choices.transports);
    s.umbraMasqueSni = str('umbraMasqueSni', s.umbraMasqueSni);
    if (s.umbraMasqueSni.trim().isEmpty) s.umbraMasqueSni = 'chatgpt.com';
    s.umbraFragment = flag('umbraFragment', s.umbraFragment);
    s.umbraFragmentSize = str('umbraFragmentSize', s.umbraFragmentSize);
    s.umbraFragmentDelay = str('umbraFragmentDelay', s.umbraFragmentDelay);
    s.umbraScan = str('umbraScan', s.umbraScan, Choices.scans);
    s.umbraNoize = str('umbraNoize', s.umbraNoize, Choices.noizes);
    s.umbraIp = str('umbraIp', s.umbraIp, Choices.ips);
    s.umbraUseBridges = flag('umbraUseBridges', s.umbraUseBridges);
    s.sniSpoofMode = str('sniSpoofMode', s.sniSpoofMode, Choices.sniSpoofModes);
    s.shardSmartSplit = j['shardSmartSplit'] is bool ? j['shardSmartSplit'] as bool : s.shardSmartSplit;
    s.shardRotateIp = j['shardRotateIp'] is bool ? j['shardRotateIp'] as bool : s.shardRotateIp;
    s.shardCustomCfIp = j['shardCustomCfIp'] is String ? (j['shardCustomCfIp'] as String).trim() : s.shardCustomCfIp;
    s.mitmDohUrl = j['mitmDohUrl'] is String && (j['mitmDohUrl'] as String).trim().isNotEmpty ? (j['mitmDohUrl'] as String).trim() : s.mitmDohUrl;
    s.mitmGoogleIp = j['mitmGoogleIp'] is String ? (j['mitmGoogleIp'] as String).trim() : s.mitmGoogleIp;
    s.mitmGoogleSni = j['mitmGoogleSni'] is String && (j['mitmGoogleSni'] as String).trim().isNotEmpty ? (j['mitmGoogleSni'] as String).trim() : s.mitmGoogleSni;
    s.mitmFastlySni = j['mitmFastlySni'] is String && (j['mitmFastlySni'] as String).trim().isNotEmpty ? (j['mitmFastlySni'] as String).trim() : s.mitmFastlySni;
    s.mitmMetaSni = j['mitmMetaSni'] is String && (j['mitmMetaSni'] as String).trim().isNotEmpty ? (j['mitmMetaSni'] as String).trim() : s.mitmMetaSni;
    s.mitmDnsSni = j['mitmDnsSni'] is String && (j['mitmDnsSni'] as String).trim().isNotEmpty ? (j['mitmDnsSni'] as String).trim() : s.mitmDnsSni;
    if (j['mitmAdBlock'] is bool) s.mitmAdBlock = j['mitmAdBlock'] as bool;
    if (j['mitmFragmentEnabled'] is bool) s.mitmFragmentEnabled = j['mitmFragmentEnabled'] as bool;
    s.shardCustomSni = j['shardCustomSni'] is String ? (j['shardCustomSni'] as String).trim() : s.shardCustomSni;
    final rw = j['shardRaceWidth'];
    if (rw is int && rw >= 8 && rw <= 48) s.shardRaceWidth = rw;
    s.shardMux = j['shardMux'] is bool ? j['shardMux'] as bool : s.shardMux;
    final rawSpoofSni = j['sniSpoofFakeSni'];
    if (rawSpoofSni is String && rawSpoofSni.trim().isNotEmpty) {
      s.sniSpoofFakeSni = rawSpoofSni.trim();
    }
    final rawSpoofTarget = j['sniSpoofTarget'];
    if (rawSpoofTarget is String && rawSpoofTarget.trim().isNotEmpty) {
      s.sniSpoofTarget = rawSpoofTarget.trim();
    }
    s.sniSpoofListenPort = port('sniSpoofListenPort', s.sniSpoofListenPort);
    final rawSpoofXray = j['sniSpoofXrayUri'];
    if (rawSpoofXray is String) s.sniSpoofXrayUri = rawSpoofXray.trim();
    s.sniSpoofAutoSelectSni = flag('sniSpoofAutoSelectSni', s.sniSpoofAutoSelectSni);
    s.sniSpoofConnTimeoutSec = boundedInt('sniSpoofConnTimeoutSec', s.sniSpoofConnTimeoutSec, 1, 60);
    s.sniSpoofHandshakeTimeoutSec = boundedInt('sniSpoofHandshakeTimeoutSec', s.sniSpoofHandshakeTimeoutSec, 1, 30);
    s.sniSpoofKeepaliveTimeSec = boundedInt('sniSpoofKeepaliveTimeSec', s.sniSpoofKeepaliveTimeSec, 1, 120);
    s.sniSpoofKeepaliveIntervalSec = boundedInt('sniSpoofKeepaliveIntervalSec', s.sniSpoofKeepaliveIntervalSec, 1, 60);
    s.sniSpoofBufferSize = boundedInt('sniSpoofBufferSize', s.sniSpoofBufferSize, 1, 256);
    s.sniSpoofIdleTimeoutSec = boundedInt('sniSpoofIdleTimeoutSec', s.sniSpoofIdleTimeoutSec, 0, 3600);
    s.sniSpoofGracefulShutdownSec = boundedInt('sniSpoofGracefulShutdownSec', s.sniSpoofGracefulShutdownSec, 0, 60);
    final rawSpoofScan = j['sniSpoofCustomScanList'];
    if (rawSpoofScan is String) s.sniSpoofCustomScanList = rawSpoofScan;
    s.astralCoreMode = str('astralCoreMode', s.astralCoreMode);
    if (s.astralCoreMode.isEmpty) s.astralCoreMode = 'chain';
    if (!const <String>{'chain', 'reverse', 'only', 'off'}.contains(s.astralCoreMode)) s.astralCoreMode = 'chain';
    s.astralRegion = str('astralRegion', s.astralRegion).trim().toUpperCase();
    s.astralCoreTransport = str('astralCoreTransport', s.astralCoreTransport);
    final rawAstralCdns = j['astralCdnSets'];
    if (rawAstralCdns is List) {
      final parsedCdns = rawAstralCdns.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      if (parsedCdns.isNotEmpty) s.astralCdnSets = parsedCdns;
    }

    final chain = j['chain'];
    if (chain == 'tor-only') {
      // Before 3, plain Tor was an "extra exit"; it is a route of its own now.
      s.protocol = 'auto';
    } else if (chain is String && Choices.chains.containsKey(chain)) {
      s.chain = chain;
    } else {
      final tor = j['tor'];
      if (tor == 'only') {
        s.protocol = 'auto';
      } else if (tor == 'chain') {
        s.chain = 'off';
      }
    }

    s.dns = str('dns', s.dns);
    // 'exitLoc' (the exit-country check) is gone with the IP / country lookup: ignored if saved.
    s.peer = str('peer', s.peer);
    s.masqueOpener = str('masqueOpener', s.masqueOpener, Choices.openers);
    s.masqueSni = str('masqueSni', s.masqueSni).trim();
    if (s.masqueSni.isEmpty) s.masqueSni = 'auto';
    s.fragmentSize = str('fragmentSize', s.fragmentSize).trim();
    if (s.fragmentSize.isEmpty) s.fragmentSize = '8-16';
    s.fragmentDelay = str('fragmentDelay', s.fragmentDelay).trim();
    if (s.fragmentDelay.isEmpty) s.fragmentDelay = '2-10';
    s.echMode = str('echMode', s.echMode, Choices.echModes);
    s.echConfigBase64 = str('echConfigBase64', s.echConfigBase64).trim();
    s.echDomain = str('echDomain', s.echDomain).trim();
    s.echDns = str('echDns', s.echDns).trim();
    s.echGrease = flag('echGrease', s.echGrease);
    s.tlsCertCompression = str('tlsCertCompression', s.tlsCertCompression, Choices.tlsCertCompressions);
    s.tlsAlps = str('tlsAlps', s.tlsAlps, Choices.tlsAlpsModes);
    s.tlsGrease = flag('tlsGrease', s.tlsGrease);
    s.tlsGreaseSigalgs = flag('tlsGreaseSigalgs', s.tlsGreaseSigalgs);
    s.tlsExtPermutation = flag('tlsExtPermutation', s.tlsExtPermutation);
    s.tlsOcspStapling = flag('tlsOcspStapling', s.tlsOcspStapling);
    s.tlsSct = flag('tlsSct', s.tlsSct);
    s.tlsSessionTicket = flag('tlsSessionTicket', s.tlsSessionTicket);
    s.tlsGroups = str('tlsGroups', s.tlsGroups).trim();
    s.tlsCiphers = str('tlsCiphers', s.tlsCiphers).trim();
    s.tls13Ciphers = str('tls13Ciphers', s.tls13Ciphers).trim();
    s.tlsServerPadding = boundedInt('tlsServerPadding', s.tlsServerPadding, 0, 65535);
    s.wgKeepalive = boundedInt('wgKeepalive', s.wgKeepalive, 1, 120);
    s.wgProfileRetry = flag('wgProfileRetry', s.wgProfileRetry);
    s.dataCheck = flag('dataCheck', s.dataCheck);
    s.validateSecs = boundedInt('validateSecs', s.validateSecs, 3, 60);
    s.startupSecs = boundedInt('startupSecs', s.startupSecs, 10, 180);
    s.reconnectSecs = boundedInt('reconnectSecs', s.reconnectSecs, 1, 30);
    s.upstreamProxy = str('upstreamProxy', s.upstreamProxy).trim();
    s.h2Peer = str('h2Peer', s.h2Peer).trim();
    s.goolClassic = flag('goolClassic', s.goolClassic);
    s.goolPeer = str('goolPeer', s.goolPeer).trim();
    s.wiwOuter = str('wiwOuter', s.wiwOuter).trim();
    s.wiwInner = str('wiwInner', s.wiwInner).trim();
    s.mimOuter = str('mimOuter', s.mimOuter).trim();
    s.mimInner = str('mimInner', s.mimInner).trim();
    s.apiHost = str('apiHost', s.apiHost).trim();
    s.apiSni = str('apiSni', s.apiSni).trim();
    s.apiAddress = str('apiAddress', s.apiAddress).trim();
    s.perfProfile = str('perfProfile', s.perfProfile, Choices.perfProfiles);
    s.logLevel = str('logLevel', s.logLevel, Choices.logLevels);
    s.darkTheme = flag('darkTheme', s.darkTheme);
    s.accentTheme = str('accentTheme', s.accentTheme);
    s.onboardingDone = flag('onboardingDone', s.onboardingDone);
    s.onboardingVersion = boundedInt('onboardingVersion', s.onboardingVersion, 0, 999);
    s.connectionProfile = str('connectionProfile', s.connectionProfile);
    s.vpnMode = flag('vpnMode', s.vpnMode);
    s.fakeDns = flag('fakeDns', s.fakeDns);
    s.vpnIpv6 = flag('vpnIpv6', s.vpnIpv6);
    s.systemProxy = flag('systemProxy', s.systemProxy);
    s.reduceAnimations = flag('reduceAnimations', s.reduceAnimations);
    s.discordRpcEnabled = flag('discordRpcEnabled', s.discordRpcEnabled);
    s.discordRpcShowWhenDisconnected = flag('discordRpcShowWhenDisconnected', s.discordRpcShowWhenDisconnected);
    s.discordRpcShowProtocol = flag('discordRpcShowProtocol', s.discordRpcShowProtocol);
    s.discordRpcShowLocation = flag('discordRpcShowLocation', s.discordRpcShowLocation);
    s.discordRpcShowElapsed = flag('discordRpcShowElapsed', s.discordRpcShowElapsed);
    s.discordRpcShowButton = flag('discordRpcShowButton', s.discordRpcShowButton);
    s.discordAndroidToken = str('discordAndroidToken', s.discordAndroidToken);
    s.verbose = flag('verbose', s.verbose);
    s.extraArgs = str('extraArgs', s.extraArgs);
    s.autoConnect = flag('autoConnect', s.autoConnect);
    s.autoReconnect = flag('autoReconnect', s.autoReconnect);
    s.launchAtStartup = flag('launchAtStartup', s.launchAtStartup);
    s.startInTray = flag('startInTray', s.startInTray);
    s.closeAction = str('closeAction', s.closeAction, Choices.closeActions);
    s.checkUpdates = flag('checkUpdates', s.checkUpdates);
    s.skippedVersion = str('skippedVersion', s.skippedVersion);
    s.keepHistory = flag('keepHistory', s.keepHistory);
    final saved = j['savedAtMs'];
    if (saved is int && saved > 0) s.savedAtMs = saved;
    return s;
  }

  CoreSettings copy() => fromJson(toJson());

  /// Every local port this configuration will bind, with what it is for.
  Map<String, int> portsInUse({required bool android}) {
    if (dnsOnly) return const <String, int>{};
    final ports = <String, int>{'SOCKS5': socksPort};
    if (hasHttpProxyListener(android: android)) ports['HTTP'] = httpPort;
    if (!noTunnel && chain == 'tor') ports['Tor'] = torPort;
    if (sniSpoofOnly) ports['SNI Spoof'] = sniSpoofListenPort;
    return ports;
  }

  /// Resolves the Xray profile to chain behind SNI Spoofing in `SNI + Xray` mode.
  /// Prefers the active Xray server selected in the Xray config card, then the optional
  /// Settings override URI (`sniSpoofXrayUri`), then the first saved Xray server (Auto).
  XrayProfile? resolveSniSpoofXrayProfile() {
    if (xraySelectedId != XrayEngine.autoProfileId && xraySelectedId.isNotEmpty) {
      for (final p in xrayProfiles) {
        if (p.id == xraySelectedId && p.host.trim().isNotEmpty && p.port > 0) {
          return p;
        }
      }
    }
    if (sniSpoofXrayUri.trim().isNotEmpty) {
      final parsed = XrayEngine.parseUri(sniSpoofXrayUri.trim());
      if (parsed != null && parsed.host.trim().isNotEmpty && parsed.port > 0) {
        return parsed;
      }
    }
    for (final p in xrayProfiles) {
      if (p.host.trim().isNotEmpty && p.port > 0) return p;
    }
    return null;
  }

  /// A human-readable reason this configuration cannot start, or null when it can.
  String? problem({required bool android}) {
    final seen = <int, String>{};
    for (final e in portsInUse(android: android).entries) {
      final other = seen[e.value];
      if (other != null) {
        return 'The $other and ${e.key} proxies both want port ${e.value}. Give each its own port in Settings.';
      }
      seen[e.value] = e.key;
    }
    final p = peer.trim();
    if (!foxOnly && !dnsOnly && p.isNotEmpty && !RegExp(r'^(\[[0-9a-fA-F:.]+\]|[0-9a-zA-Z.\-:]+):\d{1,5}$').hasMatch(p)) {
      return 'The forced peer must look like ip:port, for example 162.159.198.1:443.';
    }
    if (sniSpoofOnly) {
      if (sniSpoofMode == 'xray') {
        if (resolveSniSpoofXrayProfile() == null) {
          return 'Import or select an Xray server config (VLESS, VMess, Trojan, or SS) for SNI + Xray mode.';
        }
      } else {
        final tgt = sniSpoofTarget.trim();
        if (tgt.isNotEmpty && !RegExp(r'^(\[[0-9a-fA-F:.]+\]|[0-9a-zA-Z.\-]+):\d{1,5}$').hasMatch(tgt)) {
          return 'SNI Spoofing target must look like ip:port or host:port, for example 172.67.139.236:443.';
        }
      }
    }
    return null;
  }

  static int _richnessScore(CoreSettings s) {
    var score = 0;
    score += s.xrayProfiles.length * 100;
    score += s.xraySubscriptions.length * 120;
    if (s.dnsUserList.trim().isNotEmpty) score += 40;
    if (s.dnsPrimary.trim().isNotEmpty) score += 20;
    if (s.dnsSecondary.trim().isNotEmpty) score += 10;
    if (s.torExit.trim().isNotEmpty) score += 10;
    if (s.protocol != 'auto') score += 5;
    return score;
  }

  static Future<CoreSettings> load() async {
    final candidates = <CoreSettings>[];
    String? prefsRaw;
    try {
      final prefs = await SharedPreferences.getInstance();
      prefsRaw = prefs.getString(_key);
      if (prefsRaw != null && prefsRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(prefsRaw);
        if (decoded is Map<String, dynamic>) {
          candidates.add(fromJson(decoded));
        }
      }
    } catch (_) {}

    final diskRaws = await OryvexDb.readAllCandidates('settings');
    for (final raw in diskRaws) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          candidates.add(fromJson(decoded));
        }
      } catch (_) {}
    }

    CoreSettings chosen;
    if (candidates.isEmpty) {
      chosen = CoreSettings();
    } else {
      // Prefer the newest timestamped save so user deletions & edits always persist.
      // Fall back to richness score only when migrating legacy files with savedAtMs == 0.
      chosen = candidates.first;
      for (var i = 1; i < candidates.length; i++) {
        final cand = candidates[i];
        if (cand.savedAtMs != chosen.savedAtMs) {
          if (cand.savedAtMs > chosen.savedAtMs) chosen = cand;
        } else if (_richnessScore(cand) > _richnessScore(chosen)) {
          chosen = cand;
        }
      }
    }

    // Secondary safeguard: only recover Xray profiles/subscriptions from xray_configs.json
    // when settings had no timestamp yet (fresh/legacy migration) OR xray_configs is strictly newer.
    if (chosen.xrayProfiles.isEmpty && chosen.xraySubscriptions.isEmpty) {
      final xrayRaws = await OryvexDb.readAllCandidates('xray_configs');
      for (final raw in xrayRaws) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final xraySavedAt = decoded['savedAtMs'] is int ? decoded['savedAtMs'] as int : 0;
            if (chosen.savedAtMs > 0 && xraySavedAt <= chosen.savedAtMs) continue;
            final profs = decoded['xrayProfiles'];
            final subs = decoded['xraySubscriptions'];
            final parsedProfs = profs is List
                ? profs.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).map(XrayProfile.fromJson).whereType<XrayProfile>().where((p) => p.id.isNotEmpty).toList()
                : <XrayProfile>[];
            final parsedSubs = subs is List
                ? subs.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).map(XraySubscription.fromJson).whereType<XraySubscription>().where((sub) => sub.url.isNotEmpty).toList()
                : <XraySubscription>[];
            if (parsedProfs.isNotEmpty || parsedSubs.isNotEmpty) {
              chosen.xrayProfiles = parsedProfs;
              chosen.xraySubscriptions = parsedSubs;
              final sel = decoded['xraySelectedId'];
              if (sel is String && sel.isNotEmpty) chosen.xraySelectedId = sel;
              break;
            }
          }
        } catch (_) {}
      }
    }

    // Re-sync recovered DB back to SharedPreferences & disk if either was missing/stale.
    if ((prefsRaw == null || prefsRaw.trim().isEmpty) && candidates.isNotEmpty) {
      await chosen.save();
    } else if (diskRaws.isEmpty && candidates.isNotEmpty) {
      await chosen.save();
    }
    _loadedFromDisk = true;
    return chosen;
  }

  Future<void> save() async {
    if (!_loadedFromDisk && xrayProfiles.isEmpty && xraySubscriptions.isEmpty) {
      final existingDisk = await OryvexDb.readAllCandidates('settings');
      if (existingDisk.isNotEmpty) return;
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    savedAtMs = nowMs > savedAtMs ? nowMs : savedAtMs + 1;
    final fullPayload = jsonEncode(toJson());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, fullPayload);
    } catch (_) {}
    await OryvexDb.writeRaw('settings', fullPayload);
    final xrayPayload = jsonEncode(<String, dynamic>{
      'savedAtMs': savedAtMs,
      'xraySelectedId': xraySelectedId,
      'xrayProfiles': xrayProfiles.map((e) => e.toJson()).toList(),
      'xraySubscriptions': xraySubscriptions.map((e) => e.toJson()).toList(),
    });
    await OryvexDb.writeRaw('xray_configs', xrayPayload);
  }
}

/// Labels for the choices, kept beside the values so the UI and the CLI never drift apart.
class Choices {
  Choices._();

  static const bypassStrategyPresets = <String, String>{
    '': 'Auto (adaptive per-site ladder)',
    'tlsrec(sni_mid)': 'TLS record split (SNI mid)',
    'tlsrec(midsld)': 'TLS record split (SLD mid)',
    'tlsrec(sni_end-1)': 'TLS record split (SNI end-1 · Iran YT)',
    'oob(1),tlsrec(sni_end-5)': 'OOB + TLS record (ByeByeDPI default)',
    'split(1),split(sld),split(endsld)': 'Multi-split (Türk Telekom / Turkcell)',
    'tlspad(256),tlsrec(midsld),split(midsld)': 'TLS Pad 256 + Record + Split',
    'chop(16-48:1-4)': 'Random micro-chop (16–48 B)',
    'http(hostcase+domcase+nospace),split(sni_mid)': 'Plain HTTP tricks + split',
  };

  static const bypassProfiles = <String, String>{
    'balanced': 'Balanced',
    'aggressive': 'Aggressive',
    'gaming': 'Gaming',
  };

  static const bypassProfileHints = <String, String>{
    'balanced': 'Universal auto-probe order with low overhead and cached per-network winners.',
    'aggressive': 'Prioritizes RFC 7685 TLS padding, midsld record splits, micro-chop, and disorder for strict DPI.',
    'gaming': 'Zero-wait TCP midsld splits while preserving non-QUIC UDP flows for voice and games.',
  };

  static const bypassQuicModes = <String, String>{
    'drop': 'Drop (TCP)',
    'desync': 'Desync',
    'keep': 'Keep',
  };

  static const bypassQuicModeHints = <String, String>{
    'drop': 'Fast Version Negotiation tells browsers to switch to TCP immediately. Non-QUIC UDP stays untouched.',
    'desync': 'Sends a low-TTL decoy ahead of QUIC Initials, falling back to TCP if the handshake stalls.',
    'keep': 'Lets QUIC datagrams pass directly without interference.',
  };

  /// What the window's close button does (Windows).
  static const closeActions = <String, String>{'ask': 'Ask', 'tray': 'Tray', 'quit': 'Quit'};

  static const closeActionHints = <String, String>{
    'ask': 'Choose an action each time you close the window.',
    'tray': 'Hide the window and keep OryvexVPN running in the system tray.',
    'quit': 'Disconnect your VPN and exit OryvexVPN.',
  };

  static const protocols = <String, String>{
    'auto': 'Auto',
    'wg': 'WireGuard',
    'masque': 'MASQUE',
    'mim': 'MASQUE²',
    'gool': 'Gool',
    'bypass': 'Bypass',
    'veylo': 'Veylo',
    'fox': 'Fox',
    'towix': 'Towix',
    'xray': 'Xray',
    'shard': 'Shard',
    'mitm': 'MITM',
    'astral': 'Astral',
    'umbra': 'Umbra',
    'snispoof': 'SNI Spoofing',
  };

  static const sniSpoofModes = <String, String>{
    'proxy': 'SNI Proxy',
    'xray': 'SNI + Xray',
  };

  /// `auto`, `fastest` or a lowercase two-letter country code.
  static bool isTorExit(String v) => v == 'auto' || v == 'fastest' || RegExp(r'^[a-z]{2}$').hasMatch(v);

  /// The three ways to pick a Tor exit, for the segmented control.
  static const torExitModes = <String, String>{'auto': 'Auto', 'fastest': 'Fastest', 'country': 'Location'};

  static const torExitHints = <String, String>{
    'auto': 'Let Towix Core choose the highest-bandwidth exit automatically.',
    'fastest': 'Measure exits in the best-served countries each time you connect, then use the quickest.',
    'country': 'Choose your exit country. Towix Core measures exit nodes and picks the fastest one.',
  };

  /// How many exit relays "Best exit node" measures in the chosen country (the core's own
  /// number, kept here for the label).
  static const torExitBestProbes = 4;

  /// Which segment [torExit] belongs to.
  static String torExitMode(String torExit) =>
      torExit == 'auto' || torExit == 'fastest' ? torExit : 'country';

  /// What Auto tries, in order. The first one that connects wins.
  static const autoOrder = <String>['wg', 'masque', 'mim', 'gool'];

  /// How long Auto gives [protocol] to come up before it moves on, in seconds. The deep scans
  /// sweep whole ranges, so they get twice as long.
  static int autoTimeout(String protocol, String scan) {
    final base = switch (protocol) {
      'wg' => 55,
      'masque' => 65,
      'mim' => 75,
      _ => 75,
    };
    final deep = scan == 'thorough' || scan == 'ironclad';
    return deep ? base * 2 : base;
  }

  static const protocolHints = <String, String>{
    'auto': 'Try WireGuard, MASQUE, MASQUE², and Gool in order. Keep the first route that connects.',
    'masque': 'Use an HTTP/3 or HTTP/2 tunnel that blends in with regular HTTPS traffic.',
    'wg': 'Use WireGuard for speed when UDP traffic is allowed.',
    'gool': 'Carry WireGuard inside MASQUE to use a different exit address.',
    'mim': 'Carry MASQUE inside MASQUE to use a different exit address.',
    'bypass': 'Go out directly and reshape the first packets of each connection so filters cannot read the site name. Your address does not change. Beats packet-by-packet filters and DNS blocking, not filters that block by address.',
    'veylo': 'Serverless local shield with Per-App Firewall, Live Network Monitor, Encrypted DNS (DoH · DoT · ODoH · DNSCrypt), and curated Pi-hole style offline blocklists. Zero remote VPN server required.',
    'fox': 'Connect through Mozilla’s unofficial Firefox VPN service with a Firefox Account. Manage sign-in and locations in the Route card.',
    'towix': 'Towix Core full-auto route: disguises traffic as standard HTTPS with warm-cache fast resume, TLS-verified nodes, and 30 top exit countries with exit-node ping testing.',
    'xray': 'Connect with VLESS, VMess, Trojan, Shadowsocks, custom JSON, or subscription links imported via Clipboard, QR Code, File, or URL.',
    'shard': 'Mirror-synced VLESS/Trojan pool expanded across clean Cloudflare edges with 24-way parallel Xray speed racing and Smart Split TLS fragmentation.',
    'mitm': 'Serverless local MITM Domain Fronting powered by Xray v26: repacks Google, YouTube, Meta, and Fastly HTTPS traffic with clean SNI & DoH without external VPN servers.',
    'astral': 'Astral Core multi-carrier engine: pair Gool, MIM, WireGuard, or MASQUE with 25+ Astral Core exit countries, TLS fragmentation, and CDN fronting.',
    'umbra': 'Multi-hop shadow tunnel: encapsulate an encrypted relay inside MASQUE, Gool, WireGuard, or MIM with custom SNI, TLS fragmentation, and 74+ exit countries.',
    'snispoof': 'Packet-level TLS ClientHello SNI spoofing engine with Mirror/Built-in clean SNI pool and optional Xray (VLESS/VMess/Trojan) chaining.',
  };

  /// One-line taglines for the route cards on the Connect page.
  static const protocolTaglines = <String, String>{
    'auto': 'Try each route and keep the first that connects',
    'wg': 'Fast when UDP traffic is allowed',
    'masque': 'Blends in with regular HTTPS traffic',
    'mim': 'MASQUE carried inside MASQUE',
    'gool': 'WireGuard carried inside MASQUE',
    'bypass': 'Direct route that slips past site-name filters',
    'veylo': 'Serverless shield · Firewall, Live Monitor, DoH/DoT/ODoH/DNSCrypt & Blocklists',
    'fox': 'Mozilla Firefox Account connection',
    'towix': 'Towix Core · warm-cache fast resume + 30 top countries',
    'xray': 'VLESS / VMess / Trojan / SS · Clipboard, QR & Subscriptions',
    'shard': 'Auto Xray + Cloudflare Edge 24-way race · Smart Split & TLS Fragment',
    'mitm': 'Serverless TLS-Repack Domain Fronting · Clean Google IPs & DoH · Local CA',
    'astral': 'Gool · MIM · WireGuard · MASQUE + Astral Core 25+ countries',
    'umbra': 'MASQUE · Gool · WireGuard · MIM + multi-hop shadow exit',
    'snispoof': 'Fake TLS ClientHello SNI injection · Mirror/Built-in SNI pool + Xray chain',
  };

  /// HTTP/2 first: it is the default carrier.
  static const transports = <String, String>{'h2': 'HTTP/2', 'h3': 'HTTP/3'};

  static const transportHints = <String, String>{
    'h2': 'Uses TCP and resembles regular HTTPS. A good choice when QUIC is blocked.',
    'h3': 'Uses QUIC over UDP for a quick handshake when UDP traffic is available.',
  };

  static const scans = <String, String>{
    'turbo': 'Turbo',
    'balanced': 'Balanced',
    'thorough': 'Thorough',
    'verified': 'Verified',
    'ironclad': 'Ironclad',
  };

  static const scanHints = <String, String>{
    'turbo': 'Use the first gateway that responds.',
    'balanced': 'Compare several gateways and use the fastest one.',
    'thorough': 'Search wider address ranges when common routes are blocked.',
    'verified': 'Try only gateways that have already passed a connectivity check.',
    'ironclad': 'Verify each gateway with a real request before using it.',
  };

  static const noizes = <String, String>{
    'auto': 'Auto',
    'off': 'Off',
    'light': 'Light',
    'firewall': 'Firewall',
    'balanced': 'Balanced',
    'gfw': 'GFW',
    'aggressive': 'Aggressive',
  };

  static const ips = <String, String>{'v4': 'IPv4', 'v6': 'IPv6', 'both': 'Both'};

  static const openers = <String, String>{
    'auto': 'Auto',
    'stun': 'STUN',
    'quic-v2': 'QUIC v2',
    'off': 'Off',
  };

  static const openerHints = <String, String>{
    'auto': 'Recommended: sends STUN + QUIC v2 version-negotiation probes to punch through UDP/QUIC filters.',
    'stun': 'Uses a classic STUN Binding connectivity check before HTTP/3 handshakes.',
    'quic-v2': 'Sends a QUIC v2 version-negotiation opener only (bypasses QUIC v1-only blocks).',
    'off': 'Disables UDP openers and dials HTTP/3 directly.',
  };

  static const echModes = <String, String>{
    'off': 'Off',
    'auto': 'Auto',
    'custom': 'Custom',
  };

  static const echModeHints = <String, String>{
    'off': 'Recommended default: uses Chrome TLS fingerprint + SNI rotation without external ECH DNS lookup.',
    'auto': 'Encrypts the ClientHello SNI by looking up the ECH key automatically via DNS/DoH.',
    'custom': 'Uses a manually supplied Base64 ECHConfigList.',
  };

  static const tlsCertCompressions = <String, String>{
    '': 'None',
    'brotli': 'Brotli (Chrome)',
    'zlib': 'Zlib',
    'zstd': 'Zstd',
    'brotli:zlib': 'Brotli + Zlib',
  };

  static const tlsAlpsModes = <String, String>{
    '': 'Off',
    'new': 'New (Chrome)',
    'old': 'Old (Chrome 120)',
  };

  static const perfProfiles = <String, String>{
    'auto': 'Auto',
    'low': 'Low',
    'medium': 'Medium',
    'high': 'High',
  };

  static const perfProfileHints = <String, String>{
    'auto': 'Recommended: automatically tunes worker pools and buffers from your device CPU and RAM.',
    'low': 'Minimal memory footprint for low-RAM devices or background battery savings.',
    'medium': 'Balanced concurrency and buffers for everyday desktop and mobile use.',
    'high': 'Maximum throughput and parallel scan concurrency for fast connections.',
  };

  static const logLevels = <String, String>{
    'error': 'Error',
    'warn': 'Warn',
    'info': 'Info',
    'debug': 'Debug',
    'trace': 'Trace',
  };

  static const chains = <String, String>{
    'off': 'Off',
  };


  static const chainHints = <String, String>{
    'off': 'Send traffic directly through the selected tunnel.',
  };

  static String protocolLong(String p) => switch (p) {
        'auto' => 'Auto',
        'masque' => 'MASQUE',
        'wg' => 'WireGuard',
        'gool' => 'WireGuard in MASQUE',
        'mim' => 'MASQUE in MASQUE',
        'bypass' => 'Bypass',
        'fox' => 'Fox (Firefox Account)',
        'towix' => 'Towix Core',
        'xray' => 'Xray',
        'shard' => 'SHARD (Auto Xray + CF)',
        'astral' => 'Astral Core',
    'umbra' => 'Umbra',
        'veylo' => 'Veylo',
        'snispoof' => 'SNI Spoofing',
        _ => p,
      };
}
