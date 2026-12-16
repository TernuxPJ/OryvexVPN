import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

import 'repo_fetch.dart';

/// Tracks where the active [NetworkConfigSnapshot] came from so callers can
/// self-heal (e.g., retry fetching from mirror through the active VPN tunnel
/// when the mirror was blocked prior to connect).
enum NetworkConfigSource {
  mirror,
  cache,
  builtin,
}

/// A single DNS resolver preset loaded from mirror or built-in defaults.
class RemoteDnsPreset {
  const RemoteDnsPreset({
    required this.ip,
    required this.name,
    required this.category,
  });

  final String ip;
  final String name;
  final String category;
}

/// Remote-configurable endpoints, ports, routing priorities, DNS presets, and
/// connectivity test URLs fetched from `mirror/network-config.json` (primary
/// `oryvex.top` with automatic failover to `TernuxPJ/OryvexVirtualVP`).
///
/// Resolution order on every connect:
/// 1. **Mirror first** (bounded timeout so blocked networks never hang).
/// 2. **Last good disk cache** (if mirror is unreachable or timed out).
/// 3. **Compiled-in built-in defaults** (if neither mirror nor cache is available,
///    or per-field whenever an individual key is missing/invalid in mirror JSON).
class NetworkConfigSnapshot {
  const NetworkConfigSnapshot({
    required this.schemaVersion,
    required this.probeUrls,
    required this.tcpProbes,
    required this.tunnelProbes,
    required this.torTunnelProbes,
    required this.traceUrls,
    required this.ipLookupUrls,
    required this.ntpServers,
    required this.httpTimeSources,
    required this.dohServers,
    required this.odohTarget,
    required this.odohRelay,
    required this.antiSanctionDns,
    required this.veyloBlocklistUrls,
    required this.autoOrder,
    required this.astralCarrierOrder,
    required this.masqueDefaultSni,
    required this.masqueOpener,
    required this.masqueSniList,
    required this.sniSpoofDefaultFakeSni,
    required this.sniSpoofDefaultTarget,
    required this.sniSpoofDefaultListenPort,
    required this.sniSpoofDefaultBufferSize,
    required this.sniSpoofDefaultConnTimeoutSec,
    required this.sniSpoofDefaultHandshakeTimeoutSec,
    required this.sniSpoofDefaultKeepaliveTimeSec,
    required this.sniSpoofDefaultKeepaliveIntervalSec,
    required this.sniSpoofDefaultIdleTimeoutSec,
    required this.sniSpoofDefaultGracefulShutdownSec,
    required this.sniSpoofScanSnis,
    required this.astralDefaultCarrier,
    required this.astralDefaultTransport,
    required this.astralDefaultMasqueSni,
    required this.astralDefaultFragment,
    required this.astralDefaultIp,
    required this.astralDefaultScan,
    required this.coreFallbackEnabled,
    required this.coreFallbackProtocols,
    required this.coreFallbackTransport,
    required this.coreFallbackUdpOpener,
    required this.coreFallbackAutoTestSni,
    required this.coreFallbackSniCandidates,
    required this.realPingTestUrl,
    required this.realPingFallbackUrls,
    required this.realPingInterPassDelayMs,
    required this.realPingTimeoutMs,
    required this.astralForceTurboWhenBalanced,
    required this.astralReadyTimeoutSec,
    required this.astralNoiseLogFilters,
    required this.shardNodesPath,
    required this.shardPolicyPath,
    required this.shardRaceWidth,
    required this.shardMaxSlices,
    required this.shardProbeTimeoutMs,
    required this.shardRaceBudgetMs,
    required this.shardDefaultEdges,
    required this.ttlHours,
    this.cachedFilePath,
  });

  final int schemaVersion;
  final List<Uri> probeUrls;
  final List<(String, int)> tcpProbes;
  final List<(String, String)> tunnelProbes;
  final List<(String, String)> torTunnelProbes;
  final List<String> traceUrls;
  final List<String> ipLookupUrls;
  final List<String> ntpServers;
  final List<(String, Uri)> httpTimeSources;
  final List<String> dohServers;
  final String odohTarget;
  final String odohRelay;
  final List<RemoteDnsPreset> antiSanctionDns;
  final Map<String, String> veyloBlocklistUrls;
  final List<String> autoOrder;
  final List<String> astralCarrierOrder;
  final String masqueDefaultSni;
  final String masqueOpener;
  final List<String> masqueSniList;
  final String sniSpoofDefaultFakeSni;
  final String sniSpoofDefaultTarget;
  final int sniSpoofDefaultListenPort;
  final int sniSpoofDefaultBufferSize;
  final int sniSpoofDefaultConnTimeoutSec;
  final int sniSpoofDefaultHandshakeTimeoutSec;
  final int sniSpoofDefaultKeepaliveTimeSec;
  final int sniSpoofDefaultKeepaliveIntervalSec;
  final int sniSpoofDefaultIdleTimeoutSec;
  final int sniSpoofDefaultGracefulShutdownSec;
  final List<String> sniSpoofScanSnis;
  final String astralDefaultCarrier;
  final String astralDefaultTransport;
  final String astralDefaultMasqueSni;
  final bool astralDefaultFragment;
  final String astralDefaultIp;
  final String astralDefaultScan;
  final bool coreFallbackEnabled;
  final List<String> coreFallbackProtocols;
  final String coreFallbackTransport;
  final String coreFallbackUdpOpener;
  final bool coreFallbackAutoTestSni;
  final List<String> coreFallbackSniCandidates;
  final String realPingTestUrl;
  final List<String> realPingFallbackUrls;
  final int realPingInterPassDelayMs;
  final int realPingTimeoutMs;
  final bool astralForceTurboWhenBalanced;
  final int astralReadyTimeoutSec;
  final List<String> astralNoiseLogFilters;
  final String shardNodesPath;
  final String shardPolicyPath;
  final int shardRaceWidth;
  final int shardMaxSlices;
  final int shardProbeTimeoutMs;
  final int shardRaceBudgetMs;
  final List<String> shardDefaultEdges;
  final int ttlHours;
  final String? cachedFilePath;

  static const Set<String> _validAutoProtocols = <String>{'wg', 'masque', 'mim', 'gool'};
  static const Set<String> _validAstralCarriers = <String>{'masque', 'wg', 'gool', 'mim'};

  /// Complete compiled-in built-in configuration used when mirror & cache are
  /// unavailable, and as per-field fallback when mirror JSON omits a section.
  static final NetworkConfigSnapshot defaults = NetworkConfigSnapshot(
    schemaVersion: 4,
    probeUrls: <Uri>[
      Uri.https('cp.cloudflare.com', '/generate_204'),
      Uri.https('connectivitycheck.gstatic.com', '/generate_204'),
      Uri.https('www.google.com', '/generate_204'),
    ],
    tcpProbes: const <(String, int)>[
      ('1.1.1.1', 443),
      ('8.8.8.8', 443),
      ('9.9.9.9', 443),
    ],
    tunnelProbes: const <(String, String)>[
      ('connectivitycheck.gstatic.com', '/generate_204'),
      ('detectportal.firefox.com', '/canonical.html'),
      ('cp.cloudflare.com', '/generate_204'),
      ('www.gstatic.com', '/generate_204'),
      ('example.com', '/'),
      ('clients3.google.com', '/generate_204'),
    ],
    torTunnelProbes: const <(String, String)>[
      ('detectportal.firefox.com', '/canonical.html'),
      ('example.com', '/'),
      ('cp.cloudflare.com', '/generate_204'),
      ('connectivitycheck.gstatic.com', '/generate_204'),
      ('www.gstatic.com', '/generate_204'),
    ],
    traceUrls: const <String>[
      'https://www.cloudflare.com/cdn-cgi/trace',
    ],
    ipLookupUrls: const <String>[
      'https://ipwho.is/',
      'https://ipinfo.io/json',
      'https://api.ipquery.io/?format=json',
      'https://api.seeip.org/geoip',
      'https://freeipapi.com/api/json',
      'https://get.geojs.io/v1/ip/geo.json',
      'https://api.ip.sb/geoip',
      'http://ip-api.com/json/?fields=query,country,countryCode,city',
    ],
    ntpServers: const <String>[
      'ir.pool.ntp.org',
      'time.cloudflare.com',
      'time.windows.com',
      'pool.ntp.org',
    ],
    httpTimeSources: <(String, Uri)>[
      ('oryvex.top', Uri.https('oryvex.top', '/')),
      ('aparat.com (IR)', Uri.https('www.aparat.com', '/')),
      ('digikala.com (IR)', Uri.https('www.digikala.com', '/')),
      ('time.ir (IR)', Uri.https('www.time.ir', '/')),
      ('Cloudflare', Uri.https('cp.cloudflare.com', '/generate_204')),
      ('Google', Uri.https('connectivitycheck.gstatic.com', '/generate_204')),
      ('Microsoft', Uri.http('www.msftconnecttest.com', '/connecttest.txt')),
      ('Apple', Uri.http('captive.apple.com', '/hotspot-detect.html')),
    ],
    dohServers: const <String>[
      'https://cloudflare-dns.com/dns-query',
      'https://dns.google/dns-query',
      'https://dns.quad9.net/dns-query',
      'https://dns.adguard-dns.com/dns-query',
      'https://sky.rethinkdns.com/dns-query',
      'https://max.rethinkdns.com/dns-query',
    ],
    odohTarget: 'https://odoh.cloudflare-dns.com/dns-query',
    odohRelay: 'https://odoh1.surfdomeinen.nl/proxy',
    antiSanctionDns: const <RemoteDnsPreset>[
      RemoteDnsPreset(ip: '10.202.10.10', name: 'Radar Game', category: 'gamingIr'),
      RemoteDnsPreset(ip: '10.202.10.11', name: 'Radar Game 2', category: 'gamingIr'),
      RemoteDnsPreset(ip: '78.157.42.100', name: 'Electro', category: 'gamingIr'),
      RemoteDnsPreset(ip: '78.157.42.101', name: 'Electro 2', category: 'gamingIr'),
      RemoteDnsPreset(ip: '178.22.122.100', name: 'Shecan', category: 'bypassIr'),
      RemoteDnsPreset(ip: '185.51.200.2', name: 'Shecan 2', category: 'bypassIr'),
      RemoteDnsPreset(ip: '10.202.10.202', name: '403.online', category: 'bypassIr'),
      RemoteDnsPreset(ip: '10.202.10.102', name: '403.online 2', category: 'bypassIr'),
      RemoteDnsPreset(ip: '185.55.226.26', name: 'Begzar', category: 'bypassIr'),
      RemoteDnsPreset(ip: '185.55.225.25', name: 'Begzar 2', category: 'bypassIr'),
      RemoteDnsPreset(ip: '1.1.1.1', name: 'Cloudflare', category: 'publicGlobal'),
      RemoteDnsPreset(ip: '8.8.8.8', name: 'Google', category: 'publicGlobal'),
      RemoteDnsPreset(ip: '9.9.9.9', name: 'Quad9', category: 'publicGlobal'),
    ],
    veyloBlocklistUrls: const <String, String>{
      'oisd_ads': 'https://small.oisd.nl/domainswild2',
      'hagezi_multi': 'https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/domains/multi.txt',
      'malware_phishing': 'https://urlhaus.abuse.ch/downloads/hostfile/',
      'telemetry': 'https://v.firebog.net/hosts/Easyprivacy.txt',
    },
    autoOrder: const <String>['wg', 'masque', 'mim', 'gool'],
    astralCarrierOrder: const <String>['gool', 'masque', 'wg', 'mim'],
    masqueDefaultSni: 'www.cloudflare.com',
    masqueOpener: 'auto',
    masqueSniList: const <String>[
      'www.cloudflare.com',
      'cdnjs.cloudflare.com',
      'imagedelivery.net',
      'static.cloudflareinsights.com',
      'developers.cloudflare.com',
      'blog.cloudflare.com',
      'speed.cloudflare.com',
      'dash.cloudflare.com',
      'chatgpt.com',
      'one.one.one.one',
      'discord.com',
      'www.udemy.com',
      'www.canva.com',
      'www.shopify.com',
      'www.coursera.org',
      'www.npmjs.com',
      'www.gitlab.com',
    ],
    sniSpoofDefaultFakeSni: 'security.vercel.com',
    sniSpoofDefaultTarget: '172.67.139.236:443',
    sniSpoofDefaultListenPort: 40443,
    sniSpoofDefaultBufferSize: 8,
    sniSpoofDefaultConnTimeoutSec: 5,
    sniSpoofDefaultHandshakeTimeoutSec: 2,
    sniSpoofDefaultKeepaliveTimeSec: 11,
    sniSpoofDefaultKeepaliveIntervalSec: 2,
    sniSpoofDefaultIdleTimeoutSec: 0,
    sniSpoofDefaultGracefulShutdownSec: 0,
    sniSpoofScanSnis: const <String>[
      'security.vercel.com',
      'www.cloudflare.com',
      'cdnjs.cloudflare.com',
      'dash.cloudflare.com',
      'developers.cloudflare.com',
      'speed.cloudflare.com',
      'blog.cloudflare.com',
      'radar.cloudflare.com',
      'community.cloudflare.com',
      'support.cloudflare.com',
      'learn.cloudflare.com',
      'workers.cloudflare.com',
      'workers.dev',
      'pages.dev',
      'r2.cloudflarestorage.com',
      'imagedelivery.net',
      'static.cloudflareinsights.com',
      'cloudflareaccess.com',
      'cloudflare-dns.com',
      'one.one.one.one',
      'warp.cloudflare.com',
      'd1.cloudflare.com',
      'chatgpt.com',
      'discord.com',
      'vercel.com',
      'nextjs.org',
      'supabase.com',
      'linear.app',
      'notion.so',
      'www.canva.com',
      'www.shopify.com',
      'www.udemy.com',
      'www.coursera.org',
      'www.npmjs.com',
      'www.gitlab.com',
      'medium.com',
      'substack.com',
      'replit.com',
      'render.com',
      'railway.app',
      'fly.io',
      'netlify.com',
      'digitalocean.com',
      'hetzner.com',
      'linode.com',
      'vultr.com',
      'sentry.io',
      'datadoghq.com',
      'postman.com',
      'figma.com',
    ],
    astralDefaultCarrier: 'gool',
    astralDefaultTransport: 'h2',
    astralDefaultMasqueSni: 'chatgpt.com',
    astralDefaultFragment: false,
    astralDefaultIp: 'both',
    astralDefaultScan: 'turbo',
    coreFallbackEnabled: true,
    coreFallbackProtocols: const <String>['wg', 'gool', 'masque', 'mim'],
    coreFallbackTransport: 'h3',
    coreFallbackUdpOpener: 'stun',
    coreFallbackAutoTestSni: true,
    coreFallbackSniCandidates: const <String>[
      'chatgpt.com',
      'www.cloudflare.com',
      'cdnjs.cloudflare.com',
      'imagedelivery.net',
      'developers.cloudflare.com',
      'speed.cloudflare.com',
      'one.one.one.one',
      'discord.com',
    ],
    realPingTestUrl: 'https://www.gstatic.com/generate_204',
    realPingFallbackUrls: const <String>[
      'https://www.google.com/generate_204',
      'https://cp.cloudflare.com/generate_204',
      'https://connectivitycheck.gstatic.com/generate_204',
    ],
    realPingInterPassDelayMs: 100,
    realPingTimeoutMs: 12000,
    astralForceTurboWhenBalanced: true,
    astralReadyTimeoutSec: 120,
    astralNoiseLogFilters: const <String>[
      'old path does not exist',
      'sockspeekbyte() failed: eof',
      'ssh: rejected: administratively prohibited',
      'relayhttprequest#536: context canceled',
    ],
    shardNodesPath: 'mirror/shard-nodes.txt',
    shardPolicyPath: 'mirror/shard-policy.json',
    shardRaceWidth: 24,
    shardMaxSlices: 3,
    shardProbeTimeoutMs: 3000,
    shardRaceBudgetMs: 4500,
    shardDefaultEdges: const <String>[
      '104.16.132.229',
      '104.16.133.229',
      '104.16.51.111',
      '104.16.53.111',
      '104.17.147.22',
      '104.17.148.22',
      '104.17.24.14',
      '104.17.25.14',
      '104.18.2.161',
      '104.18.3.161',
      '104.18.32.7',
      '104.18.33.7',
      '104.19.192.29',
      '104.19.193.29',
      '104.20.16.1',
      '104.20.48.1',
      '104.21.70.21',
      '104.21.33.59',
      '104.21.16.1',
      '104.21.48.1',
      '104.22.10.1',
      '104.24.10.1',
      '104.25.10.1',
      '104.26.10.228',
      '104.26.11.228',
      '104.27.192.1',
      '172.64.155.209',
      '172.64.146.1',
      '172.64.150.1',
      '172.64.32.1',
      '172.65.32.1',
      '172.66.40.1',
      '172.67.141.182',
      '172.67.217.240',
      '172.67.160.1',
      '172.67.182.1',
      '172.67.200.1',
      '188.114.96.1',
      '188.114.96.3',
      '188.114.97.0',
      '188.114.97.6',
      '188.114.98.1',
      '188.114.98.7',
      '188.114.99.1',
      '188.114.99.7',
      '162.159.192.1',
      '162.159.195.1',
      '141.101.120.15',
      '198.41.192.7',
      '108.162.198.1',
    ],
    ttlHours: 6,
  );

  static NetworkConfigSnapshot? tryParse(String raw, {String? cachedFilePath}) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final schemaRaw = decoded['schema'];
      final schemaVersion = schemaRaw is int && schemaRaw >= 1 ? schemaRaw : 1;
      final ttlRaw = decoded['ttl_hours'];
      final ttlHours = ttlRaw is int && ttlRaw >= 1 && ttlRaw <= 168 ? ttlRaw : 6;

      final masque = decoded['masque'];
      final tests = decoded['connectivity_tests'];
      final dns = decoded['dns'];
      final routing = decoded['routing'];
      final sniSpoof = decoded['sni_spoof'];

      List<Uri> probeUrls = defaults.probeUrls;
      List<(String, int)> tcpProbes = defaults.tcpProbes;
      List<(String, String)> tunnelProbes = defaults.tunnelProbes;
      List<(String, String)> torTunnelProbes = defaults.torTunnelProbes;
      List<String> ipLookupUrls = defaults.ipLookupUrls;
      List<String> ntpServers = defaults.ntpServers;
      List<(String, Uri)> httpTimeSources = defaults.httpTimeSources;
      List<String> dohServers = defaults.dohServers;
      String odohTarget = defaults.odohTarget;
      String odohRelay = defaults.odohRelay;
      List<RemoteDnsPreset> antiSanctionDns = defaults.antiSanctionDns;
      Map<String, String> veyloBlocklistUrls = defaults.veyloBlocklistUrls;
      List<String> autoOrder = defaults.autoOrder;
      List<String> astralCarrierOrder = defaults.astralCarrierOrder;
      String masqueDefaultSni = defaults.masqueDefaultSni;
      String masqueOpener = defaults.masqueOpener;
      List<String> masqueSniList = defaults.masqueSniList;
      String sniSpoofDefaultFakeSni = defaults.sniSpoofDefaultFakeSni;
      String sniSpoofDefaultTarget = defaults.sniSpoofDefaultTarget;
      int sniSpoofDefaultListenPort = defaults.sniSpoofDefaultListenPort;
      int sniSpoofDefaultBufferSize = defaults.sniSpoofDefaultBufferSize;
      int sniSpoofDefaultConnTimeoutSec = defaults.sniSpoofDefaultConnTimeoutSec;
      int sniSpoofDefaultHandshakeTimeoutSec = defaults.sniSpoofDefaultHandshakeTimeoutSec;
      int sniSpoofDefaultKeepaliveTimeSec = defaults.sniSpoofDefaultKeepaliveTimeSec;
      int sniSpoofDefaultKeepaliveIntervalSec = defaults.sniSpoofDefaultKeepaliveIntervalSec;
      int sniSpoofDefaultIdleTimeoutSec = defaults.sniSpoofDefaultIdleTimeoutSec;
      int sniSpoofDefaultGracefulShutdownSec = defaults.sniSpoofDefaultGracefulShutdownSec;
      List<String> sniSpoofScanSnis = defaults.sniSpoofScanSnis;
      String astralDefaultCarrier = defaults.astralDefaultCarrier;
      String astralDefaultTransport = defaults.astralDefaultTransport;
      String astralDefaultMasqueSni = defaults.astralDefaultMasqueSni;
      bool astralDefaultFragment = defaults.astralDefaultFragment;
      String astralDefaultIp = defaults.astralDefaultIp;
      String astralDefaultScan = defaults.astralDefaultScan;
      bool coreFallbackEnabled = defaults.coreFallbackEnabled;
      List<String> coreFallbackProtocols = defaults.coreFallbackProtocols;
      String coreFallbackTransport = defaults.coreFallbackTransport;
      String coreFallbackUdpOpener = defaults.coreFallbackUdpOpener;
      bool coreFallbackAutoTestSni = defaults.coreFallbackAutoTestSni;
      List<String> coreFallbackSniCandidates = defaults.coreFallbackSniCandidates;
      String realPingTestUrl = defaults.realPingTestUrl;
      List<String> realPingFallbackUrls = defaults.realPingFallbackUrls;
      int realPingInterPassDelayMs = defaults.realPingInterPassDelayMs;
      int realPingTimeoutMs = defaults.realPingTimeoutMs;
      bool astralForceTurboWhenBalanced = defaults.astralForceTurboWhenBalanced;
      int astralReadyTimeoutSec = defaults.astralReadyTimeoutSec;
      List<String> astralNoiseLogFilters = defaults.astralNoiseLogFilters;
      String shardNodesPath = defaults.shardNodesPath;
      String shardPolicyPath = defaults.shardPolicyPath;
      int shardRaceWidth = defaults.shardRaceWidth;
      int shardMaxSlices = defaults.shardMaxSlices;
      int shardProbeTimeoutMs = defaults.shardProbeTimeoutMs;
      int shardRaceBudgetMs = defaults.shardRaceBudgetMs;
      List<String> shardDefaultEdges = defaults.shardDefaultEdges;
      List<String> traceUrls = defaults.traceUrls;

      if (masque is Map<String, dynamic>) {
        final rawDefSni = masque['default_sni'];
        if (rawDefSni is String && _hostnameRe.hasMatch(rawDefSni.trim().toLowerCase())) {
          masqueDefaultSni = rawDefSni.trim().toLowerCase();
        }
        final rawOpener = masque['opener'];
        if (rawOpener is String && const <String>{'auto', 'stun', 'quic-v2', 'off'}.contains(rawOpener.trim().toLowerCase())) {
          masqueOpener = rawOpener.trim().toLowerCase();
        }
        final parsedSnis = _parseHostnames(masque['sni_list']);
        if (parsedSnis.isNotEmpty) masqueSniList = parsedSnis;
      }

      if (sniSpoof is Map<String, dynamic>) {
        final rawFake = sniSpoof['default_fake_sni'];
        if (rawFake is String && _hostnameRe.hasMatch(rawFake.trim().toLowerCase())) {
          sniSpoofDefaultFakeSni = rawFake.trim().toLowerCase();
        }
        final rawTarget = sniSpoof['default_target'];
        if (rawTarget is String && rawTarget.trim().contains(':')) {
          sniSpoofDefaultTarget = rawTarget.trim();
        }
        final rawPort = sniSpoof['default_listen_port'];
        if (rawPort is int && rawPort >= 1024 && rawPort <= 65535) {
          sniSpoofDefaultListenPort = rawPort;
        }
        final rawBuf = sniSpoof['default_buffer_size'];
        if (rawBuf is int && rawBuf >= 1 && rawBuf <= 256) {
          sniSpoofDefaultBufferSize = rawBuf;
        }
        final rawConnT = sniSpoof['default_conn_timeout_sec'];
        if (rawConnT is int && rawConnT >= 1 && rawConnT <= 60) {
          sniSpoofDefaultConnTimeoutSec = rawConnT;
        }
        final rawHsT = sniSpoof['default_handshake_timeout_sec'];
        if (rawHsT is int && rawHsT >= 1 && rawHsT <= 30) {
          sniSpoofDefaultHandshakeTimeoutSec = rawHsT;
        }
        final rawKaT = sniSpoof['default_keepalive_time_sec'];
        if (rawKaT is int && rawKaT >= 1 && rawKaT <= 120) {
          sniSpoofDefaultKeepaliveTimeSec = rawKaT;
        }
        final rawKaI = sniSpoof['default_keepalive_interval_sec'];
        if (rawKaI is int && rawKaI >= 1 && rawKaI <= 60) {
          sniSpoofDefaultKeepaliveIntervalSec = rawKaI;
        }
        final rawIdle = sniSpoof['default_idle_timeout_sec'];
        if (rawIdle is int && rawIdle >= 0 && rawIdle <= 3600) {
          sniSpoofDefaultIdleTimeoutSec = rawIdle;
        }
        final rawGrace = sniSpoof['default_graceful_shutdown_sec'];
        if (rawGrace is int && rawGrace >= 0 && rawGrace <= 60) {
          sniSpoofDefaultGracefulShutdownSec = rawGrace;
        }
        final parsedSpoofSnis = _parseHostnames(sniSpoof['scan_snis']);
        if (parsedSpoofSnis.isNotEmpty) sniSpoofScanSnis = parsedSpoofSnis;
      }

      if (tests is Map<String, dynamic>) {
        final parsedProbes = _parseUris(tests['probe_urls']);
        if (parsedProbes.isNotEmpty) probeUrls = parsedProbes;

        final parsedTcp = _parseTcpProbes(tests['tcp_probes']);
        if (parsedTcp.isNotEmpty) tcpProbes = parsedTcp;

        final parsedTunnel = _parseHostPaths(tests['tunnel_probes']);
        if (parsedTunnel.isNotEmpty) tunnelProbes = parsedTunnel;

        final parsedTor = _parseHostPaths(tests['tor_tunnel_probes']);
        if (parsedTor.isNotEmpty) torTunnelProbes = parsedTor;

        final parsedTrace = _parseHttpStrings(tests['trace_urls']);
        if (parsedTrace.isNotEmpty) traceUrls = parsedTrace;

        final parsedIp = _parseHttpStrings(tests['ip_lookup_urls']);
        if (parsedIp.isNotEmpty) ipLookupUrls = parsedIp;

        final parsedNtp = _parseStrings(tests['ntp_servers']);
        if (parsedNtp.isNotEmpty) ntpServers = parsedNtp;

        final parsedTime = _parseTimeSources(tests['http_time_sources']);
        if (parsedTime.isNotEmpty) httpTimeSources = parsedTime;
      }

      if (dns is Map<String, dynamic>) {
        final parsedDoh = _parseHttpsStrings(dns['doh_servers']);
        if (parsedDoh.isNotEmpty) dohServers = parsedDoh;

        final rawOdohTarget = dns['odoh_target'];
        if (rawOdohTarget is String && rawOdohTarget.trim().startsWith('https://')) {
          odohTarget = rawOdohTarget.trim();
        }
        final rawOdohRelay = dns['odoh_relay'];
        if (rawOdohRelay is String && rawOdohRelay.trim().startsWith('https://')) {
          odohRelay = rawOdohRelay.trim();
        }

        final parsedDnsPresets = _parseDnsPresets(dns['anti_sanction_dns']);
        if (parsedDnsPresets.isNotEmpty) antiSanctionDns = parsedDnsPresets;

        final parsedVeylo = _parseStringMap(dns['veylo_blocklist_urls']);
        if (parsedVeylo.isNotEmpty) {
          veyloBlocklistUrls = <String, String>{
            ...defaults.veyloBlocklistUrls,
            ...parsedVeylo,
          };
        }
      }

      final astralCfg = decoded['astral'];
      if (astralCfg is Map<String, dynamic>) {
        final rawACarrier = astralCfg['default_carrier'];
        if (rawACarrier is String && const <String>{'auto', 'gool', 'masque', 'wg', 'mim'}.contains(rawACarrier.trim())) {
          astralDefaultCarrier = rawACarrier.trim();
        }
        final rawATransport = astralCfg['default_transport'];
        if (rawATransport is String && const <String>{'h2', 'h3'}.contains(rawATransport.trim())) {
          astralDefaultTransport = rawATransport.trim();
        }
        final rawASni = astralCfg['default_masque_sni'];
        if (rawASni is String && rawASni.trim().isNotEmpty) {
          astralDefaultMasqueSni = rawASni.trim();
        }
        final rawAFrag = astralCfg['default_fragment'];
        if (rawAFrag is bool) {
          astralDefaultFragment = rawAFrag;
        }
        final rawAIp = astralCfg['default_ip'];
        if (rawAIp is String && const <String>{'v4', 'v6', 'both'}.contains(rawAIp.trim())) {
          astralDefaultIp = rawAIp.trim();
        }
        final rawAScan = astralCfg['default_scan'];
        if (rawAScan is String && const <String>{'turbo', 'balanced', 'thorough', 'verified', 'ironclad'}.contains(rawAScan.trim())) {
          astralDefaultScan = rawAScan.trim();
        }
        final rawForceTurbo = astralCfg['force_turbo_when_balanced'];
        if (rawForceTurbo is bool) {
          astralForceTurboWhenBalanced = rawForceTurbo;
        }
        final rawReadySec = astralCfg['ready_timeout_secs'];
        if (rawReadySec is int && rawReadySec >= 30 && rawReadySec <= 300) {
          astralReadyTimeoutSec = rawReadySec;
        }
        final parsedNoise = _parseStrings(astralCfg['noise_log_filters']).map((e) => e.toLowerCase()).toList();
        if (parsedNoise.isNotEmpty) astralNoiseLogFilters = parsedNoise;
      }

      final shard = decoded['shard'];
      if (shard is Map<String, dynamic>) {
        final np = shard['nodes_path'];
        if (np is String && np.trim().isNotEmpty) shardNodesPath = np.trim();
        final pp = shard['policy_path'];
        if (pp is String && pp.trim().isNotEmpty) shardPolicyPath = pp.trim();
        final rw = shard['race_width'];
        if (rw is int && rw >= 4 && rw <= 48) shardRaceWidth = rw;
        final ms = shard['max_slices'];
        if (ms is int && ms >= 1 && ms <= 6) shardMaxSlices = ms;
        final pt = shard['probe_timeout_ms'];
        if (pt is int && pt >= 1000 && pt <= 10000) shardProbeTimeoutMs = pt;
        final rb = shard['race_budget_ms'];
        if (rb is int && rb >= 1500 && rb <= 15000) shardRaceBudgetMs = rb;
        final edgesRaw = shard['default_edges'];
        if (edgesRaw is List) {
          final parsedEdges = edgesRaw
              .whereType<String>()
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty && InternetAddress.tryParse(e) != null)
              .toList();
          if (parsedEdges.isNotEmpty) shardDefaultEdges = parsedEdges;
        }
      }

      final coreFallbackCfg = decoded['core_fallback'];
      if (coreFallbackCfg is Map<String, dynamic>) {
        final rawEnabled = coreFallbackCfg['enabled'];
        if (rawEnabled is bool) coreFallbackEnabled = rawEnabled;
        final parsedFbProtos = _parseFilteredStrings(coreFallbackCfg['protocols'], _validAutoProtocols);
        if (parsedFbProtos.isNotEmpty) coreFallbackProtocols = parsedFbProtos;
        final rawFbTr = coreFallbackCfg['carrier_transport'];
        if (rawFbTr is String && const <String>{'h2', 'h3'}.contains(rawFbTr.trim())) {
          coreFallbackTransport = rawFbTr.trim();
        }
        final rawFbOpener = coreFallbackCfg['udp_opener'];
        if (rawFbOpener is String && const <String>{'auto', 'stun', 'quic-v2', 'off'}.contains(rawFbOpener.trim())) {
          coreFallbackUdpOpener = rawFbOpener.trim();
        }
        final rawFbAutoSni = coreFallbackCfg['auto_test_sni'];
        if (rawFbAutoSni is bool) coreFallbackAutoTestSni = rawFbAutoSni;
        final parsedFbSnis = _parseStrings(coreFallbackCfg['sni_candidates']);
        if (parsedFbSnis.isNotEmpty) coreFallbackSniCandidates = parsedFbSnis;
      }

      final realPingCfg = decoded['real_ping'];
      if (realPingCfg is Map<String, dynamic>) {
        final rawRpUrl = realPingCfg['test_url'];
        if (rawRpUrl is String && rawRpUrl.trim().startsWith('https://')) {
          realPingTestUrl = rawRpUrl.trim();
        }
        final parsedRpFallbacks = _parseStrings(realPingCfg['fallback_urls'])
            .where((u) => u.startsWith('https://'))
            .toList();
        if (parsedRpFallbacks.isNotEmpty) realPingFallbackUrls = parsedRpFallbacks;
        final rawRpDelay = realPingCfg['inter_pass_delay_ms'];
        if (rawRpDelay is int && rawRpDelay >= 0 && rawRpDelay <= 1000) {
          realPingInterPassDelayMs = rawRpDelay;
        }
        final rawRpTimeout = realPingCfg['timeout_ms'];
        if (rawRpTimeout is int && rawRpTimeout >= 3000 && rawRpTimeout <= 25000) {
          realPingTimeoutMs = rawRpTimeout;
        }
      }

      if (routing is Map<String, dynamic>) {
        final parsedAuto = _parseFilteredStrings(routing['auto_order'], _validAutoProtocols);
        if (parsedAuto.isNotEmpty) autoOrder = parsedAuto;

        final parsedAstral = _parseFilteredStrings(routing['astral_carrier_order'], _validAstralCarriers);
        if (parsedAstral.isNotEmpty) astralCarrierOrder = parsedAstral;
      }

      return NetworkConfigSnapshot(
        schemaVersion: schemaVersion,
        probeUrls: probeUrls,
        tcpProbes: tcpProbes,
        tunnelProbes: tunnelProbes,
        torTunnelProbes: torTunnelProbes,
        traceUrls: traceUrls,
        ipLookupUrls: ipLookupUrls,
        ntpServers: ntpServers,
        httpTimeSources: httpTimeSources,
        dohServers: dohServers,
        odohTarget: odohTarget,
        odohRelay: odohRelay,
        antiSanctionDns: antiSanctionDns,
        veyloBlocklistUrls: veyloBlocklistUrls,
        autoOrder: autoOrder,
        astralCarrierOrder: astralCarrierOrder,
        masqueDefaultSni: masqueDefaultSni,
        masqueOpener: masqueOpener,
        masqueSniList: masqueSniList,
        sniSpoofDefaultFakeSni: sniSpoofDefaultFakeSni,
        sniSpoofDefaultTarget: sniSpoofDefaultTarget,
        sniSpoofDefaultListenPort: sniSpoofDefaultListenPort,
        sniSpoofDefaultBufferSize: sniSpoofDefaultBufferSize,
        sniSpoofDefaultConnTimeoutSec: sniSpoofDefaultConnTimeoutSec,
        sniSpoofDefaultHandshakeTimeoutSec: sniSpoofDefaultHandshakeTimeoutSec,
        sniSpoofDefaultKeepaliveTimeSec: sniSpoofDefaultKeepaliveTimeSec,
        sniSpoofDefaultKeepaliveIntervalSec: sniSpoofDefaultKeepaliveIntervalSec,
        sniSpoofDefaultIdleTimeoutSec: sniSpoofDefaultIdleTimeoutSec,
        sniSpoofDefaultGracefulShutdownSec: sniSpoofDefaultGracefulShutdownSec,
        sniSpoofScanSnis: sniSpoofScanSnis,
        astralDefaultCarrier: astralDefaultCarrier,
        astralDefaultTransport: astralDefaultTransport,
        astralDefaultMasqueSni: astralDefaultMasqueSni,
        astralDefaultFragment: astralDefaultFragment,
        astralDefaultIp: astralDefaultIp,
        astralDefaultScan: astralDefaultScan,
        coreFallbackEnabled: coreFallbackEnabled,
        coreFallbackProtocols: coreFallbackProtocols,
        coreFallbackTransport: coreFallbackTransport,
        coreFallbackUdpOpener: coreFallbackUdpOpener,
        coreFallbackAutoTestSni: coreFallbackAutoTestSni,
        coreFallbackSniCandidates: coreFallbackSniCandidates,
        realPingTestUrl: realPingTestUrl,
        realPingFallbackUrls: realPingFallbackUrls,
        realPingInterPassDelayMs: realPingInterPassDelayMs,
        realPingTimeoutMs: realPingTimeoutMs,
        astralForceTurboWhenBalanced: astralForceTurboWhenBalanced,
        astralReadyTimeoutSec: astralReadyTimeoutSec,
        astralNoiseLogFilters: astralNoiseLogFilters,
        shardNodesPath: shardNodesPath,
        shardPolicyPath: shardPolicyPath,
        shardRaceWidth: shardRaceWidth,
        shardMaxSlices: shardMaxSlices,
        shardProbeTimeoutMs: shardProbeTimeoutMs,
        shardRaceBudgetMs: shardRaceBudgetMs,
        shardDefaultEdges: shardDefaultEdges,
        ttlHours: ttlHours,
        cachedFilePath: cachedFilePath,
      );
    } on Object {
      return null;
    }
  }

  static List<String> _parseStrings(Object? raw) {
    if (raw is! List) return const <String>[];
    final out = <String>[];
    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        out.add(item.trim());
      }
    }
    return out;
  }

  static final RegExp _hostnameRe = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$');

  static List<String> _parseHostnames(Object? raw) {
    final out = <String>[];
    final seen = <String>{};
    for (final s in _parseStrings(raw)) {
      final host = s.toLowerCase();
      if (_hostnameRe.hasMatch(host) && seen.add(host)) {
        out.add(host);
      }
    }
    return out;
  }

  static List<String> _parseFilteredStrings(Object? raw, Set<String> allowed) {
    final out = <String>[];
    final seen = <String>{};
    for (final s in _parseStrings(raw)) {
      final key = s.toLowerCase();
      if (allowed.contains(key) && seen.add(key)) {
        out.add(key);
      }
    }
    return out;
  }

  static List<String> _parseHttpStrings(Object? raw) {
    final out = <String>[];
    for (final s in _parseStrings(raw)) {
      final uri = Uri.tryParse(s);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty) {
        out.add(s);
      }
    }
    return out;
  }

  static List<String> _parseHttpsStrings(Object? raw) {
    final out = <String>[];
    for (final s in _parseStrings(raw)) {
      final uri = Uri.tryParse(s);
      if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
        out.add(s);
      }
    }
    return out;
  }

  static List<Uri> _parseUris(Object? raw) {
    final out = <Uri>[];
    for (final s in _parseStrings(raw)) {
      final uri = Uri.tryParse(s);
      if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty) {
        out.add(uri);
      }
    }
    return out;
  }

  static List<(String, int)> _parseTcpProbes(Object? raw) {
    final out = <(String, int)>[];
    for (final s in _parseStrings(raw)) {
      final idx = s.lastIndexOf(':');
      if (idx <= 0 || idx >= s.length - 1) continue;
      final host = s.substring(0, idx).trim();
      final port = int.tryParse(s.substring(idx + 1).trim());
      if (host.isNotEmpty && port != null && port > 0 && port <= 65535) {
        out.add((host, port));
      }
    }
    return out;
  }

  static List<(String, String)> _parseHostPaths(Object? raw) {
    final out = <(String, String)>[];
    for (final uri in _parseUris(raw)) {
      final path = uri.path.isEmpty ? '/' : (uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path);
      out.add((uri.host, path));
    }
    return out;
  }

  static List<(String, Uri)> _parseTimeSources(Object? raw) {
    if (raw is! List) return const <(String, Uri)>[];
    final out = <(String, Uri)>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final label = item['label'];
      final url = item['url'];
      if (label is! String || url is! String) continue;
      final uri = Uri.tryParse(url.trim());
      if (label.trim().isNotEmpty &&
          uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty) {
        out.add((label.trim(), uri));
      }
    }
    return out;
  }

  static List<RemoteDnsPreset> _parseDnsPresets(Object? raw) {
    if (raw is! List) return const <RemoteDnsPreset>[];
    final out = <RemoteDnsPreset>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final ip = item['ip'];
      final name = item['name'];
      final category = item['category'];
      if (ip is! String || name is! String || category is! String) continue;
      final trimmedIp = ip.trim();
      final trimmedName = name.trim();
      final trimmedCat = category.trim();
      if (trimmedIp.isNotEmpty && trimmedName.isNotEmpty && trimmedCat.isNotEmpty) {
        out.add(RemoteDnsPreset(ip: trimmedIp, name: trimmedName, category: trimmedCat));
      }
    }
    return out;
  }

  static Map<String, String> _parseStringMap(Object? raw) {
    if (raw is! Map) return const <String, String>{};
    final out = <String, String>{};
    raw.forEach((k, v) {
      if (k is String && v is String) {
        final key = k.trim();
        final val = v.trim();
        final uri = Uri.tryParse(val);
        if (key.isNotEmpty &&
            uri != null &&
            (uri.scheme == 'https' || uri.scheme == 'http') &&
            uri.host.isNotEmpty) {
          out[key] = val;
        }
      }
    });
    return out;
  }
}

class NetworkConfigService {
  NetworkConfigService._();

  static NetworkConfigSnapshot _current = NetworkConfigSnapshot.defaults;
  static NetworkConfigSource _source = NetworkConfigSource.builtin;
  static String? _cachePath;
  static DateTime? _lastFetchedAt;
  static Future<bool>? _inFlight;

  static NetworkConfigSnapshot get current => _current;
  static NetworkConfigSource get source => _source;
  static String? get cachePath => _cachePath;

  /// **Mirror-first** loader called before starting a VPN session:
  /// 1. If already synced from mirror within [ttlHours] (and not [force]),
  ///    returns immediately with zero network delay.
  /// 2. Otherwise actively awaits fetching `mirror/network-config.json` from
  ///    mirror (primary `oryvex.top` -> `OryvexVirtualVP`) bounded by [timeout].
  ///    If it succeeds, saves atomically to [cachePath] and continues with it.
  /// 3. If mirror is unreachable or times out, falls back to the last valid
  ///    cached `network-config.json` on disk (if present).
  /// 4. If neither mirror nor cache is available, falls back cleanly to the
  ///    complete compiled-in built-in defaults (`NetworkConfigSnapshot.defaults`).
  static Future<NetworkConfigSource> syncMirrorFirst({
    required String cachePath,
    int? socksPort,
    Duration timeout = const Duration(seconds: 4),
    bool force = false,
    void Function(String line)? log,
  }) async {
    _cachePath = cachePath;

    // Fast path: already synced live from mirror within TTL.
    if (!force &&
        _source == NetworkConfigSource.mirror &&
        _lastFetchedAt != null &&
        DateTime.now().difference(_lastFetchedAt!) < Duration(hours: _current.ttlHours)) {
      return _source;
    }

    // 1. Try mirror first (bounded timeout so censored/offline networks never hang).
    bool fetchedFromMirror = false;
    try {
      fetchedFromMirror = await refreshInBackground(
        cachePath: cachePath,
        socksPort: socksPort,
        force: force,
      ).timeout(timeout, onTimeout: () => false);
    } on Object {
      fetchedFromMirror = false;
    }

    if (fetchedFromMirror && _source == NetworkConfigSource.mirror) {
      log?.call('[gui] network config loaded from mirror (v${_current.schemaVersion})');
      return _source;
    }

    // 2. Fallback to last good disk cache if available.
    final loadedCache = await _tryLoadDiskCache(cachePath);
    if (loadedCache) {
      log?.call('[gui] mirror unreachable — using cached network config (v${_current.schemaVersion})');
      return _source;
    }

    // 3. Fallback to build-time bundled assets/builtin/network-config.json.
    final loadedBuiltin = await _tryLoadBuiltinAsset(cachePath);
    if (loadedBuiltin) {
      log?.call('[gui] mirror unreachable — using bundled built-in network config (v${_current.schemaVersion})');
      return _source;
    }

    // 4. Final fallback: compiled-in built-in defaults.
    _current = NetworkConfigSnapshot.defaults;
    _source = NetworkConfigSource.builtin;
    log?.call('[gui] mirror unreachable — using built-in network config');
    return _source;
  }

  /// Non-blocking startup loader: loads valid disk cache immediately and kicks
  /// off a background mirror refresh when missing or stale.
  static Future<void> ensureLoaded({required String cachePath, int? socksPort}) async {
    _cachePath = cachePath;
    final loadedCache = await _tryLoadDiskCache(cachePath);
    if (!loadedCache) {
      await _tryLoadBuiltinAsset(cachePath);
    }
    if (loadedCache && _lastFetchedAt != null) {
      final age = DateTime.now().difference(_lastFetchedAt!);
      if (age < Duration(hours: _current.ttlHours)) {
        return;
      }
    }
    unawaited(refreshInBackground(cachePath: cachePath, socksPort: socksPort));
  }

  static Future<bool> _tryLoadBuiltinAsset(String? cachePath) async {
    for (final assetPath in const <String>[
      'packages/oryvex_shared/assets/builtin/network-config.json',
      'assets/builtin/network-config.json',
    ]) {
      try {
        final raw = await rootBundle.loadString(assetPath);
        final parsed = NetworkConfigSnapshot.tryParse(raw, cachedFilePath: cachePath);
        if (parsed == null) continue;
        _current = parsed;
        _source = NetworkConfigSource.builtin;
        if (cachePath != null && cachePath.isNotEmpty) {
          final f = File(cachePath);
          if (!await f.exists()) {
            try {
              await f.parent.create(recursive: true);
              await f.writeAsString(raw, flush: true);
            } catch (_) {}
          }
        }
        return true;
      } on Object {
        // Asset unavailable in headless unit test harness; try next path.
      }
    }
    return false;
  }

  static Map<String, dynamic> _deepMergeJson(
    Map<String, dynamic> base,
    Map<String, dynamic> overlay,
  ) {
    final merged = Map<String, dynamic>.from(base);
    overlay.forEach((key, value) {
      final existing = merged[key];
      if (existing is Map<String, dynamic> && value is Map<String, dynamic>) {
        merged[key] = _deepMergeJson(existing, value);
      } else {
        merged[key] = value;
      }
    });
    return merged;
  }

  static Future<String?> _readBundledBuiltinRaw() async {
    for (final assetPath in const <String>[
      'packages/oryvex_shared/assets/builtin/network-config.json',
      'assets/builtin/network-config.json',
    ]) {
      try {
        final raw = await rootBundle.loadString(assetPath);
        if (raw.trim().isNotEmpty) return raw;
      } on Object {
        // Asset unavailable in headless unit tests; try next path.
      }
    }
    return null;
  }

  static Future<bool> _tryLoadDiskCache(String cachePath) async {
    try {
      final f = File(cachePath);
      if (!await f.exists()) return false;
      var raw = await f.readAsString();

      // Auto-merge with the app's bundled built-in network-config.json so upgrading
      // from an older install never leaves stale scan_tuning or missing sections on disk.
      final builtinRaw = await _readBundledBuiltinRaw();
      if (builtinRaw != null) {
        try {
          final diskDec = jsonDecode(raw);
          final builtinDec = jsonDecode(builtinRaw);
          if (diskDec is Map<String, dynamic> && builtinDec is Map<String, dynamic>) {
            final diskTs = DateTime.tryParse('${diskDec['updated_at'] ?? ''}');
            final builtinTs = DateTime.tryParse('${builtinDec['updated_at'] ?? ''}');
            final diskSchema = diskDec['schema'] is num ? (diskDec['schema'] as num).toInt() : 0;
            final builtinSchema = builtinDec['schema'] is num ? (builtinDec['schema'] as num).toInt() : 0;
            final builtinIsNewer = builtinSchema > diskSchema ||
                (builtinTs != null && (diskTs == null || builtinTs.isAfter(diskTs)));
            final missingTopKeys = builtinDec.keys.any((k) => !diskDec.containsKey(k));
            if (builtinIsNewer || missingTopKeys) {
              // If bundled builtin is newer (app upgrade), overlay builtin onto disk;
              // otherwise keep newer mirror values on disk and backfill missing keys from builtin.
              final mergedMap = builtinIsNewer
                  ? _deepMergeJson(diskDec, builtinDec)
                  : _deepMergeJson(builtinDec, diskDec);
              final mergedRaw = const JsonEncoder.withIndent('  ').convert(mergedMap);
              raw = mergedRaw;
              try {
                await f.writeAsString(mergedRaw, flush: true);
              } catch (_) {}
            }
          }
        } catch (_) {}
      }

      final parsed = NetworkConfigSnapshot.tryParse(raw, cachedFilePath: cachePath);
      if (parsed == null) return false;
      _current = parsed;
      if (_source != NetworkConfigSource.mirror) {
        _source = NetworkConfigSource.cache;
      }
      final stat = await f.stat();
      _lastFetchedAt ??= stat.modified;
      return true;
    } on Object {
      return false;
    }
  }

  /// Fetches `mirror/network-config.json` from `oryvex.top` / mirror and writes
  /// it atomically to disk so both Flutter and `oryvexcore` pick up updates.
  /// Returns `true` if a valid config was fetched from the mirror.
  static Future<bool> refreshInBackground({
    String? cachePath,
    int? socksPort,
    bool force = false,
  }) async {
    final targetPath = cachePath ?? _cachePath;
    if (targetPath != null) _cachePath = targetPath;

    if (!force &&
        _source == NetworkConfigSource.mirror &&
        _lastFetchedAt != null &&
        DateTime.now().difference(_lastFetchedAt!) < Duration(hours: _current.ttlHours)) {
      return true;
    }

    if (_inFlight != null) return _inFlight!;

    final task = _doRefresh(targetPath: targetPath, socksPort: socksPort);
    _inFlight = task;
    try {
      return await task;
    } finally {
      if (identical(_inFlight, task)) _inFlight = null;
    }
  }

  static Future<bool> _doRefresh({String? targetPath, int? socksPort}) async {
    try {
      final reply = await RepoFetch.fetchFile(
        'mirror/network-config.json',
        ref: 'live',
        bust: 0,
        socksPort: socksPort,
      );
      if (reply == null || reply.statusCode != 200 || reply.bodyBytes.isEmpty) {
        return false;
      }
      final raw = utf8.decode(reply.bodyBytes, allowMalformed: true);
      final parsed = NetworkConfigSnapshot.tryParse(raw, cachedFilePath: targetPath);
      if (parsed == null) return false;

      _current = parsed;
      _source = NetworkConfigSource.mirror;
      _lastFetchedAt = DateTime.now();

      if (targetPath != null && targetPath.isNotEmpty) {
        final f = File(targetPath);
        await f.parent.create(recursive: true);
        final tmp = File('$targetPath.tmp');
        await tmp.writeAsString(raw, flush: true);
        await tmp.rename(targetPath);
      }
      return true;
    } on Object {
      // Silent fallback — cached or compiled built-in defaults remain active.
      return false;
    }
  }
}
