import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'https_client.dart';
import 'repo_fetch.dart';
import 'settings.dart';
import 'xray_engine.dart';

/// A DoH (DNS-over-HTTPS) server entry used by the MITM Domain Fronting engine.
class MitmDohServer {
  const MitmDohServer({
    required this.name,
    required this.ip,
    required this.url,
    required this.sni,
    required this.verifyPeers,
  });

  final String name;
  final String ip;
  final String url;
  final String sni;
  final List<String> verifyPeers;

  factory MitmDohServer.fromJson(Map<String, dynamic> j) => MitmDohServer(
        name: (j['name'] as String? ?? 'Cloudflare').trim(),
        ip: (j['ip'] as String? ?? '1.1.1.1').trim(),
        url: (j['url'] as String? ?? 'https://1.1.1.1/dns-query').trim(),
        sni: (j['sni'] as String? ?? 'www.microsoft.com').trim(),
        verifyPeers: ((j['verifyPeers'] as List?) ?? const <dynamic>[])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(),
      );
}

/// Snapshot of the synced MITM mirror / built-in configuration.
class MitmPoolInfo {
  const MitmPoolInfo({
    required this.googleIpCount,
    required this.dohCount,
    required this.sourceLabel,
    required this.updatedAt,
    required this.syncedFromMirror,
  });

  final int googleIpCount;
  final int dohCount;
  final String sourceLabel;
  final String updatedAt;
  final bool syncedFromMirror;
}

/// Current state of the local MITM Root CA certificate.
class MitmCertStatus {
  const MitmCertStatus({
    required this.certExists,
    required this.keyExists,
    required this.installedInWindowsRoot,
    required this.certPath,
    required this.summary,
  });

  final bool certExists;
  final bool keyExists;
  final bool installedInWindowsRoot;
  final String certPath;
  final String summary;

  bool get filesReady => certExists && keyExists;
  bool get readyForPlatform =>
      Platform.isWindows ? (filesReady && installedInWindowsRoot) : filesReady;
}

/// Latency probe result for a clean Google IP or DoH server.
class MitmIpProbeResult {
  const MitmIpProbeResult({
    required this.host,
    required this.ok,
    required this.rttMs,
  });

  final String host;
  final bool ok;
  final int rttMs;
}

/// MITM Domain Fronting engine powered by Xray-core v26.2.6+ (`fromMitM`,
/// `protocol: "tunnel"`, `usage: "issue"`).
///
/// Uses a 3-layer offline-first architecture:
/// 1. Atomic local disk cache (`$cacheDir/mitm/mitm-config.json`)
/// 2. Build-time bundled built-in snapshot (`assets/builtin/mitm-config.json`)
/// 3. Official OryvexVPN mirror (`oryvex.top` / `OryvexVirtualVP`) synced every 6h
class MitmEngine {
  MitmEngine._();

  static const String mirrorConfigPath = 'mirror/mitm-config.json';
  static const String caCommonName = 'OryvexVPN MITM CA';
  static const String caOrgName = 'OryvexVPN';
  static const String caExpiryHours = '87600h';

  static const List<String> defaultGoogleIps = <String>[
    '216.239.38.120',
    '142.250.180.14',
    '172.217.18.99',
    '172.217.16.142',
    '142.250.185.142',
    '216.58.212.142',
    '142.251.36.46',
    '142.250.186.46',
    '142.250.185.78',
    '142.250.184.142',
    '172.217.168.14',
    '216.58.215.110',
  ];

  static const List<MitmDohServer> defaultDohServers = <MitmDohServer>[
    MitmDohServer(
      name: 'Cloudflare',
      ip: '1.1.1.1',
      url: 'https://1.1.1.1/dns-query',
      sni: 'www.microsoft.com',
      verifyPeers: <String>['fromMitM', 'www.microsoft.com', 'cloudflare-dns.com', 'one.one.one.one'],
    ),
    MitmDohServer(
      name: 'Cloudflare Alt',
      ip: '1.0.0.1',
      url: 'https://1.0.0.1/dns-query',
      sni: 'www.microsoft.com',
      verifyPeers: <String>['fromMitM', 'www.microsoft.com', 'cloudflare-dns.com', 'one.one.one.one'],
    ),
    MitmDohServer(
      name: 'Cloudflare Family',
      ip: '1.1.1.3',
      url: 'https://1.1.1.3/dns-query',
      sni: 'www.microsoft.com',
      verifyPeers: <String>['fromMitM', 'www.microsoft.com', 'cloudflare-dns.com', 'one.one.one.one'],
    ),
    MitmDohServer(
      name: 'Google DNS',
      ip: '8.8.8.8',
      url: 'https://8.8.8.8/dns-query',
      sni: 'www.google.com',
      verifyPeers: <String>['fromMitM', 'www.google.com', 'dns.google'],
    ),
    MitmDohServer(
      name: 'Google DNS Alt',
      ip: '8.8.4.4',
      url: 'https://8.8.4.4/dns-query',
      sni: 'www.google.com',
      verifyPeers: <String>['fromMitM', 'www.google.com', 'dns.google'],
    ),
    MitmDohServer(
      name: 'Quad9',
      ip: '9.9.9.9',
      url: 'https://9.9.9.9/dns-query',
      sni: 'dns.quad9.net',
      verifyPeers: <String>['fromMitM', 'dns.quad9.net'],
    ),
    MitmDohServer(
      name: 'Quad9 Alt',
      ip: '149.112.112.112',
      url: 'https://149.112.112.112/dns-query',
      sni: 'dns.quad9.net',
      verifyPeers: <String>['fromMitM', 'dns.quad9.net'],
    ),
    MitmDohServer(
      name: 'OpenDNS',
      ip: '208.67.222.222',
      url: 'https://208.67.222.222/dns-query',
      sni: 'doh.opendns.com',
      verifyPeers: <String>['fromMitM', 'doh.opendns.com'],
    ),
    MitmDohServer(
      name: 'AdGuard DNS',
      ip: '94.140.14.140',
      url: 'https://94.140.14.140/dns-query',
      sni: 'dns.adguard-dns.com',
      verifyPeers: <String>['fromMitM', 'dns.adguard-dns.com'],
    ),
    MitmDohServer(
      name: 'DNS.SB',
      ip: '185.222.222.222',
      url: 'https://185.222.222.222/dns-query',
      sni: 'doh.dns.sb',
      verifyPeers: <String>['fromMitM', 'doh.dns.sb'],
    ),
    MitmDohServer(
      name: 'Mullvad DNS',
      ip: '194.242.2.2',
      url: 'https://194.242.2.2/dns-query',
      sni: 'dns.mullvad.net',
      verifyPeers: <String>['fromMitM', 'dns.mullvad.net'],
    ),
    MitmDohServer(
      name: 'CleanBrowsing',
      ip: '185.228.168.168',
      url: 'https://185.228.168.168/dns-query',
      sni: 'doh.cleanbrowsing.org',
      verifyPeers: <String>['fromMitM', 'doh.cleanbrowsing.org'],
    ),
  ];

  static const List<String> _defaultGoogleDomains = <String>[
    'domain:google.com',
    'domain:googleapis.com',
    'domain:gstatic.com',
    'domain:googleusercontent.com',
    'domain:googlevideo.com',
    'domain:youtube.com',
    'domain:youtu.be',
    'domain:ytimg.com',
    'domain:ggpht.com',
    'domain:gvt1.com',
    'domain:gvt2.com',
    'domain:gvt3.com',
    'domain:android.com',
    'domain:chromium.org',
    'domain:firebaseio.com',
    'domain:play.google.com',
    'domain:gemini.google.com',
    'domain:aistudio.google.com',
    'domain:accounts.google.com',
    'domain:mail.google.com',
    'domain:drive.google.com',
    'domain:docs.google.com',
    'domain:translate.google.com',
  ];

  static const List<String> _defaultMetaDomains = <String>[
    'domain:instagram.com',
    'domain:cdninstagram.com',
    'domain:facebook.com',
    'domain:fbcdn.net',
    'domain:fbsbx.com',
    'domain:messenger.com',
    'domain:threads.net',
    'domain:whatsapp.com',
    'domain:whatsapp.net',
    'domain:meta.com',
  ];

  static const List<String> _defaultFastlyDomains = <String>[
    'domain:github.com',
    'domain:githubusercontent.com',
    'domain:githubassets.com',
    'domain:reddit.com',
    'domain:redd.it',
    'domain:redditmedia.com',
    'domain:redditstatic.com',
    'domain:cnn.com',
    'domain:buzzfeed.com',
    'domain:fastly.net',
    'domain:vimeo.com',
    'domain:vimeocdn.com',
    'domain:twitch.tv',
    'domain:ttvnw.net',
    'domain:pypi.org',
    'domain:pythonhosted.org',
    'domain:npmjs.org',
    'domain:stackoverflow.com',
  ];

  static const List<String> _defaultAdBlockDomains = <String>[
    'domain:doubleclick.net',
    'domain:googlesyndication.com',
    'domain:googleadservices.com',
    'domain:adservice.google.com',
    'domain:pagead2.googlesyndication.com',
    'domain:adnxs.com',
    'domain:adsrvr.org',
    'domain:taboola.com',
    'domain:outbrain.com',
    'domain:scorecardresearch.com',
    'domain:criteo.com',
    'domain:pubmatic.com',
    'domain:rubiconproject.com',
    'domain:amazon-adsystem.com',
  ];

  static List<String> _googleIps = List<String>.from(defaultGoogleIps);
  static List<MitmDohServer> _dohServers = List<MitmDohServer>.from(defaultDohServers);
  static List<String> _googleDomains = List<String>.from(_defaultGoogleDomains);
  static List<String> _metaDomains = List<String>.from(_defaultMetaDomains);
  static List<String> _fastlyDomains = List<String>.from(_defaultFastlyDomains);
  static List<String> _adBlockDomains = List<String>.from(_defaultAdBlockDomains);
  static String _defaultGoogleSni = 'www.google.com';
  static String _defaultFastlySni = 'github.githubassets.com';
  static String _defaultMetaSni = 'www.microsoft.com';
  static String _defaultDnsSni = 'www.microsoft.com';
  static String _updatedAt = '';
  static DateTime? _lastSyncUtc;
  static String _lastChosenIp = '';
  static String _lastLatencySummary = '';

  static List<String> get googleIps => List<String>.unmodifiable(_googleIps);
  static List<MitmDohServer> get dohServers => List<MitmDohServer>.unmodifiable(_dohServers);
  static String get lastChosenIp => _lastChosenIp;
  static String get lastLatencySummary => _lastLatencySummary;
  static String get updatedAt => _updatedAt;

  static MitmPoolInfo currentInfo({bool synced = false}) => MitmPoolInfo(
        googleIpCount: _googleIps.length,
        dohCount: _dohServers.length,
        sourceLabel: _updatedAt.isNotEmpty ? 'Mirror · $_updatedAt' : 'Built-in snapshot',
        updatedAt: _updatedAt,
        syncedFromMirror: synced,
      );

  static MitmDohServer resolveDohServer(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isNotEmpty) {
      for (final s in _dohServers) {
        if (s.url.toLowerCase() == trimmed.toLowerCase() || s.ip == trimmed) {
          return s;
        }
      }
      final uri = Uri.tryParse(trimmed.startsWith('http') ? trimmed : 'https://$trimmed/dns-query');
      final host = (uri?.host ?? '').trim();
      if (host.isNotEmpty) {
        return MitmDohServer(
          name: 'Custom ($host)',
          ip: host,
          url: trimmed.startsWith('http') ? trimmed : 'https://$host/dns-query',
          sni: _defaultDnsSni,
          verifyPeers: <String>['fromMitM', host, _defaultDnsSni],
        );
      }
    }
    return _dohServers.isNotEmpty ? _dohServers.first : defaultDohServers.first;
  }

  static Future<String?> _loadBuiltinAsset(String filename) async {
    for (final path in <String>[
      'packages/oryvex_shared/assets/builtin/$filename',
      'assets/builtin/$filename',
    ]) {
      try {
        final content = await rootBundle.loadString(path);
        if (content.trim().isNotEmpty) return content;
      } catch (_) {}
    }
    return null;
  }

  static Future<void> _writeFileAtomic(File target, String content) async {
    final tmp = File('${target.path}.tmp');
    try {
      await tmp.writeAsString(content, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
    } catch (_) {
      try {
        await target.writeAsString(content, flush: true);
      } catch (_) {}
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  static bool _applyConfigJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;

      final ips = ((decoded['googleIps'] as List?) ?? const <dynamic>[])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (ips.isNotEmpty) _googleIps = ips;

      final dohs = ((decoded['dohServers'] as List?) ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(MitmDohServer.fromJson)
          .where((d) => d.ip.isNotEmpty && d.url.isNotEmpty)
          .toList();
      if (dohs.isNotEmpty) _dohServers = dohs;

      final snis = decoded['frontingSnis'];
      if (snis is Map<String, dynamic>) {
        final g = (snis['google'] as String? ?? '').trim();
        final f = (snis['fastly'] as String? ?? '').trim();
        final m = (snis['meta'] as String? ?? '').trim();
        final d = (snis['dns'] as String? ?? '').trim();
        if (g.isNotEmpty) _defaultGoogleSni = g;
        if (f.isNotEmpty) _defaultFastlySni = f;
        if (m.isNotEmpty) _defaultMetaSni = m;
        if (d.isNotEmpty) _defaultDnsSni = d;
      }

      List<String> cleanDomainList(dynamic v, List<String> fallback) {
        if (v is! List) return fallback;
        final out = v
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty && !e.startsWith('geosite:') && !e.startsWith('geoip:'))
            .toList();
        return out.isNotEmpty ? out : fallback;
      }

      _googleDomains = cleanDomainList(decoded['googleDomains'], _defaultGoogleDomains);
      _metaDomains = cleanDomainList(decoded['metaDomains'], _defaultMetaDomains);
      _fastlyDomains = cleanDomainList(decoded['fastlyDomains'], _defaultFastlyDomains);
      _adBlockDomains = cleanDomainList(decoded['adBlockDomains'], _defaultAdBlockDomains);

      final ts = (decoded['updatedAt'] as String? ?? '').trim();
      if (ts.isNotEmpty) _updatedAt = ts;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Syncs `mirror/mitm-config.json` across the 3-layer offline-first stack.
  static Future<MitmPoolInfo> syncMirrorConfig({
    required String cacheDir,
    int? socksPort,
    bool force = false,
  }) async {
    final sep = Platform.pathSeparator;
    final mitmDir = Directory('$cacheDir${sep}mitm');
    if (!await mitmDir.exists()) {
      await mitmDir.create(recursive: true);
    }
    final cacheFile = File('${mitmDir.path}${sep}mitm-config.json');

    // Layer 1: Local disk cache
    if (cacheFile.existsSync()) {
      try {
        _applyConfigJson(cacheFile.readAsStringSync());
      } catch (_) {}
    }

    // Layer 2: Bundled built-in asset
    if (!cacheFile.existsSync() || _updatedAt.isEmpty) {
      final builtin = await _loadBuiltinAsset('mitm-config.json');
      if (builtin != null && _applyConfigJson(builtin)) {
        await _writeFileAtomic(cacheFile, builtin);
      }
    }

    final now = DateTime.now().toUtc();
    final stale = force || _lastSyncUtc == null || now.difference(_lastSyncUtc!).inHours >= 6;
    var synced = false;
    if (stale) {
      final bust = force ? now.millisecondsSinceEpoch : 0;
      final reply = await RepoFetch.fetchFile(
        mirrorConfigPath,
        ref: 'live',
        bust: bust,
        socksPort: socksPort,
      ).then<HttpsBytesReply?>((r) => r).catchError((_) => null);
      if (reply != null && reply.ok && reply.bodyBytes.isNotEmpty) {
        final raw = utf8.decode(reply.bodyBytes, allowMalformed: true);
        if (_applyConfigJson(raw)) {
          await _writeFileAtomic(cacheFile, raw);
          _lastSyncUtc = now;
          synced = true;
        }
      }
    }
    return currentInfo(synced: synced);
  }

  /// Probes TLS-443 reachability and latency to a Google clean IP.
  static Future<MitmIpProbeResult> probeTlsHost(
    String host, {
    int timeoutMs = 2500,
  }) async {
    final clean = host.trim();
    if (clean.isEmpty) {
      return const MitmIpProbeResult(host: '', ok: false, rttMs: 9999);
    }
    final sw = Stopwatch()..start();
    Socket? rawSock;
    SecureSocket? tlsSock;
    try {
      rawSock = await Socket.connect(
        clean,
        443,
        timeout: Duration(milliseconds: timeoutMs),
      );
      tlsSock = await SecureSocket.secure(
        rawSock,
        host: 'www.google.com',
        onBadCertificate: (_) => true,
      ).timeout(Duration(milliseconds: timeoutMs));
      sw.stop();
      return MitmIpProbeResult(host: clean, ok: true, rttMs: sw.elapsedMilliseconds);
    } catch (_) {
      sw.stop();
      return MitmIpProbeResult(host: clean, ok: false, rttMs: 9999);
    } finally {
      try {
        tlsSock?.destroy();
      } catch (_) {}
      try {
        rawSock?.destroy();
      } catch (_) {}
    }
  }

  /// Races the Google clean IP pool in parallel and returns all results sorted by RTT.
  static Future<List<MitmIpProbeResult>> scanGoogleIpPool({
    List<String>? ips,
    int timeoutMs = 2500,
  }) async {
    final pool = (ips == null || ips.isEmpty) ? _googleIps : ips;
    final results = await Future.wait<MitmIpProbeResult>(
      pool.map((ip) => probeTlsHost(ip, timeoutMs: timeoutMs)),
    );
    results.sort((a, b) {
      if (a.ok != b.ok) return a.ok ? -1 : 1;
      return a.rttMs.compareTo(b.rttMs);
    });
    final best = results.where((r) => r.ok).firstOrNull;
    if (best != null) {
      _lastChosenIp = best.host;
      _lastLatencySummary = '${best.host} · ${best.rttMs} ms';
    }
    return results;
  }

  /// Picks the effective Google clean IP for live config generation.
  static Future<String> resolveActiveGoogleIp(CoreSettings settings) async {
    final custom = settings.mitmGoogleIp.trim();
    if (custom.isNotEmpty && custom.toLowerCase() != 'auto') {
      _lastChosenIp = custom;
      return custom;
    }
    if (_lastChosenIp.isNotEmpty) return _lastChosenIp;
    final results = await scanGoogleIpPool(timeoutMs: 2200);
    final best = results.where((r) => r.ok).firstOrNull;
    if (best != null) {
      _lastChosenIp = best.host;
      _lastLatencySummary = '${best.host} · ${best.rttMs} ms';
      return best.host;
    }
    final fallback = _googleIps.isNotEmpty ? _googleIps.first : defaultGoogleIps.first;
    _lastChosenIp = fallback;
    return fallback;
  }

  /// Builds the full Xray-core v26.2.6+ MITM Domain Fronting JSON configuration.
  ///
  /// Uses zero `geosite:` / `geoip:` tags so it never crashes on Android or Windows
  /// even when `.dat` files are absent, and integrates OryvexVPN's Global `*.`
  /// Wildcard Whitelist & Blocklist (`XrayEngine.buildCustomXrayRules`).
  static String buildLiveConfig(
    CoreSettings settings, {
    required String certPath,
    required String keyPath,
    required bool android,
    String? activeGoogleIp,
    int? apiPort,
  }) {
    final doh = resolveDohServer(settings.mitmDohUrl);
    final googleIp = (activeGoogleIp != null && activeGoogleIp.trim().isNotEmpty)
        ? activeGoogleIp.trim()
        : (settings.mitmGoogleIp.trim().isNotEmpty && settings.mitmGoogleIp.trim().toLowerCase() != 'auto'
            ? settings.mitmGoogleIp.trim()
            : (_googleIps.isNotEmpty ? _googleIps.first : defaultGoogleIps.first));

    final googleSni = settings.mitmGoogleSni.trim().isNotEmpty
        ? settings.mitmGoogleSni.trim()
        : _defaultGoogleSni;
    final fastlySni = settings.mitmFastlySni.trim().isNotEmpty
        ? settings.mitmFastlySni.trim()
        : _defaultFastlySni;
    final metaSni = settings.mitmMetaSni.trim().isNotEmpty
        ? settings.mitmMetaSni.trim()
        : _defaultMetaSni;
    final dnsSni = settings.mitmDnsSni.trim().isNotEmpty
        ? settings.mitmDnsSni.trim()
        : (doh.sni.isNotEmpty ? doh.sni : _defaultDnsSni);

    final h2cUrl = doh.url.replaceFirst(RegExp(r'^https://', caseSensitive: false), 'h2c://');

    final inbounds = <Map<String, dynamic>>[
      <String, dynamic>{
        'tag': 'socks-in',
        'listen': settings.shareLan ? '0.0.0.0' : '127.0.0.1',
        'port': settings.socksPort,
        'protocol': 'socks',
        'settings': <String, dynamic>{'auth': 'noauth', 'udp': true},
        'sniffing': <String, dynamic>{
          'enabled': true,
          'destOverride': <String>['http', 'tls', 'quic'],
          'routeOnly': true,
        },
      },
      if (settings.hasHttpProxyListener(android: android))
        <String, dynamic>{
          'tag': 'http-in',
          'listen': settings.shareLan ? '0.0.0.0' : '127.0.0.1',
          'port': settings.httpPort,
          'protocol': 'http',
          'settings': <String, dynamic>{'allowTransparent': false},
          'sniffing': <String, dynamic>{
            'enabled': true,
            'destOverride': <String>['http', 'tls', 'quic'],
            'routeOnly': true,
          },
        },
      if (apiPort != null)
        <String, dynamic>{
          'tag': 'api',
          'listen': '127.0.0.1',
          'port': apiPort,
          'protocol': 'dokodemo-door',
          'settings': <String, dynamic>{'address': '127.0.0.1'},
        },
      <String, dynamic>{
        'tag': 'tls-decrypt-h11',
        'listen': '127.0.0.1',
        'port': 11666,
        'protocol': 'http',
        'settings': <String, dynamic>{'allowTransparent': true},
        'streamSettings': <String, dynamic>{
          'network': 'raw',
          'security': 'tls',
          'tlsSettings': <String, dynamic>{
            'alpn': <String>['http/1.1'],
            'certificates': <Map<String, dynamic>>[
              <String, dynamic>{
                'usage': 'issue',
                'certificateFile': certPath,
                'keyFile': keyPath,
              },
            ],
          },
        },
        'sniffing': <String, dynamic>{
          'enabled': true,
          'destOverride': <String>['http', 'tls'],
        },
      },
      <String, dynamic>{
        'tag': 'tls-decrypt-h211',
        'listen': '127.0.0.1',
        'port': 11777,
        'protocol': 'http',
        'settings': <String, dynamic>{'allowTransparent': true},
        'streamSettings': <String, dynamic>{
          'network': 'raw',
          'security': 'tls',
          'tlsSettings': <String, dynamic>{
            'alpn': <String>['h2', 'http/1.1'],
            'certificates': <Map<String, dynamic>>[
              <String, dynamic>{
                'usage': 'issue',
                'certificateFile': certPath,
                'keyFile': keyPath,
              },
            ],
          },
        },
        'sniffing': <String, dynamic>{
          'enabled': true,
          'destOverride': <String>['http', 'tls'],
        },
      },
    ];

    final dnsServers = <dynamic>[
      <String, dynamic>{
        'address': h2cUrl,
        'tag': 'dns-doh',
      },
      if (settings.routeIranDirect)
        <String, dynamic>{
          'address': '185.51.200.2',
          'port': 53,
          'domains': <String>['regexp:\\.ir\$', 'domain:shaparak.ir', 'domain:digikala.com', 'domain:snapp.ir'],
          'skipFallback': true,
        },
    ];

    final hosts = <String, dynamic>{
      'dns.redirect': doh.ip,
      'domain:google.com': googleIp,
      'domain:googleapis.com': googleIp,
      'domain:gstatic.com': googleIp,
      'domain:youtube.com': googleIp,
      'domain:youtu.be': googleIp,
      'domain:ytimg.com': googleIp,
      'domain:ggpht.com': googleIp,
      'domain:googlevideo.com': googleIp,
      'domain:gemini.google.com': googleIp,
    };

    final outbounds = <Map<String, dynamic>>[
      <String, dynamic>{
        'tag': 'direct',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          if (settings.mitmFragmentEnabled)
            'fragment': <String, dynamic>{
              'packets': 'tlshello',
              'length': '10-20',
              'interval': '10-20',
            },
        },
        'streamSettings': <String, dynamic>{
          'sockopt': <String, dynamic>{'domainStrategy': 'UseIPv4'},
        },
      },
      <String, dynamic>{
        'tag': 'mitm-h11',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          'redirect': '127.0.0.1:11666',
        },
      },
      <String, dynamic>{
        'tag': 'mitm-h211',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          'redirect': '127.0.0.1:11777',
        },
      },
      <String, dynamic>{
        'tag': 'tls-repack-google',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          if (settings.mitmFragmentEnabled)
            'fragment': <String, dynamic>{
              'packets': 'tlshello',
              'length': '10-20',
              'interval': '10-20',
            },
        },
        'streamSettings': <String, dynamic>{
          'network': 'raw',
          'security': 'tls',
          'sockopt': <String, dynamic>{'domainStrategy': 'UseIPv4'},
          'tlsSettings': <String, dynamic>{
            'serverName': googleSni,
            'alpn': <String>['h2', 'http/1.1'],
            'fingerprint': 'chrome',
            'verifyPeerCertByName': <String>['fromMitM', googleSni, '*.google.com', '*.googlevideo.com'].join(','),
          },
        },
      },
      <String, dynamic>{
        'tag': 'tls-repack-fastly',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          'redirect': '$fastlySni:443',
        },
        'streamSettings': <String, dynamic>{
          'network': 'raw',
          'security': 'tls',
          'sockopt': <String, dynamic>{'domainStrategy': 'UseIPv4'},
          'tlsSettings': <String, dynamic>{
            'serverName': fastlySni,
            'alpn': <String>['h2', 'http/1.1'],
            'fingerprint': 'chrome',
            'verifyPeerCertByName': <String>['fromMitM', fastlySni].join(','),
          },
        },
      },
      <String, dynamic>{
        'tag': 'tls-repack-meta',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          if (settings.mitmFragmentEnabled)
            'fragment': <String, dynamic>{
              'packets': 'tlshello',
              'length': '10-20',
              'interval': '10-20',
            },
        },
        'streamSettings': <String, dynamic>{
          'network': 'raw',
          'security': 'tls',
          'sockopt': <String, dynamic>{'domainStrategy': 'UseIPv4'},
          'tlsSettings': <String, dynamic>{
            'serverName': metaSni,
            'alpn': <String>['h2', 'http/1.1'],
            'fingerprint': 'chrome',
            'verifyPeerCertByName': <String>['fromMitM', metaSni].join(','),
          },
        },
      },
      <String, dynamic>{
        'tag': 'tls-repack-dns',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          'redirect': '${doh.ip}:443',
        },
        'streamSettings': <String, dynamic>{
          'network': 'raw',
          'security': 'tls',
          'sockopt': <String, dynamic>{'domainStrategy': 'UseIPv4'},
          'tlsSettings': <String, dynamic>{
            'serverName': dnsSni,
            'alpn': <String>['h2', 'http/1.1'],
            'fingerprint': 'chrome',
            'verifyPeerCertByName': (doh.verifyPeers.isNotEmpty
                    ? doh.verifyPeers
                    : <String>['fromMitM', dnsSni])
                .join(','),
          },
        },
      },
      <String, dynamic>{
        'tag': 'block',
        'protocol': 'blackhole',
        'settings': <String, dynamic>{
          'response': <String, dynamic>{'type': 'http'},
        },
      },
      <String, dynamic>{
        'tag': 'dns-out',
        'protocol': 'dns',
      },
    ];

    final customRules = <Map<String, dynamic>>[
      ...XrayEngine.buildCustomXrayRules(settings.parsedRouteBlockEntries, 'block', android: android),
      ...XrayEngine.buildCustomXrayRules(settings.parsedRouteDirectEntries, 'direct', android: android),
    ];

    final routingRules = <Map<String, dynamic>>[
      if (apiPort != null)
        <String, dynamic>{
          'type': 'field',
          'inboundTag': <String>['api'],
          'outboundTag': 'api',
        },
      // Route Xray's own DoH traffic through the TLS-repacked DNS outbound
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['dns-doh'],
        'outboundTag': 'tls-repack-dns',
      },
      // Global Wildcard Whitelist & Blocklist
      ...customRules,
      // Optional Ad & Tracker Blocker
      if (settings.mitmAdBlock)
        <String, dynamic>{
          'type': 'field',
          'domain': _adBlockDomains,
          'outboundTag': 'block',
        },
      // Block QUIC/UDP 443 on fronted domains so browsers fall back to TCP TLS
      <String, dynamic>{
        'type': 'field',
        'network': 'udp',
        'port': '443',
        'outboundTag': 'block',
      },
      // Iran Direct bypass
      if (settings.routeIranDirect)
        <String, dynamic>{
          'type': 'field',
          'domain': <String>['regexp:\\.ir\$', 'domain:digikala.com', 'domain:snapp.ir', 'domain:aparat.com', 'domain:divar.ir'],
          'outboundTag': 'direct',
        },
      // Private LAN CIDR direct
      <String, dynamic>{
        'type': 'field',
        'ip': <String>[
          '127.0.0.0/8',
          '10.0.0.0/8',
          '172.16.0.0/12',
          '192.168.0.0/16',
          '::1/128',
          'fc00::/7',
        ],
        'outboundTag': 'direct',
      },
      // Stage 2: Re-encrypt decrypted MITM streams with fronted SNI
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['tls-decrypt-h11', 'tls-decrypt-h211'],
        'domain': _googleDomains,
        'outboundTag': 'tls-repack-google',
      },
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['tls-decrypt-h11', 'tls-decrypt-h211'],
        'domain': _metaDomains,
        'outboundTag': 'tls-repack-meta',
      },
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['tls-decrypt-h11', 'tls-decrypt-h211'],
        'domain': _fastlyDomains,
        'outboundTag': 'tls-repack-fastly',
      },
      // Stage 1: Intercept target HTTPS connections into local MITM decryptor
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['socks-in', 'http-in'],
        'port': '443',
        'domain': <String>['domain:googlevideo.com'],
        'outboundTag': 'mitm-h11',
      },
      <String, dynamic>{
        'type': 'field',
        'inboundTag': <String>['socks-in', 'http-in'],
        'port': '443',
        'domain': <String>[..._googleDomains, ..._metaDomains, ..._fastlyDomains],
        'outboundTag': 'mitm-h211',
      },
    ];

    final cfg = <String, dynamic>{
      'log': <String, dynamic>{'loglevel': 'warning'},
      if (apiPort != null) 'stats': <String, dynamic>{},
      if (apiPort != null)
        'api': <String, dynamic>{
          'tag': 'api',
          'services': <String>['StatsService'],
        },
      if (apiPort != null)
        'policy': <String, dynamic>{
          'system': <String, dynamic>{
            'statsOutboundUplink': true,
            'statsOutboundDownlink': true,
          },
        },
      'dns': <String, dynamic>{
        'hosts': hosts,
        'servers': dnsServers,
        'queryStrategy': 'UseIPv4',
      },
      'inbounds': inbounds,
      'outbounds': outbounds,
      'routing': <String, dynamic>{
        'domainStrategy': 'IPIfNonMatch',
        'rules': routingRules,
      },
    };

    return const JsonEncoder.withIndent('  ').convert(cfg);
  }
}

/// Manages generation, verification, installation, removal, and export of the
/// local MITM Root CA certificate on both Windows and Android.
class MitmCertService {
  MitmCertService._();

  static const MethodChannel _androidChannel = MethodChannel('oryvexcore/core');

  /// Resolves the persistent data directory matching DesktopBackend / AndroidBackend.
  static Future<String> resolveDefaultDataDir() async {
    final sep = Platform.pathSeparator;
    if (Platform.isAndroid) {
      try {
        final d = await _androidChannel.invokeMethod<String>('configDir');
        if (d != null && d.trim().isNotEmpty) return d.trim();
      } catch (_) {}
      return Directory.systemTemp.path;
    }
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return '$appData${sep}OryvexCore';
      }
    }
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return '$home$sep.local${sep}share${sep}oryvexcore';
    }
    return Directory.systemTemp.path;
  }

  static Directory mitmDir(String dataDir) {
    final sep = Platform.pathSeparator;
    return Directory('$dataDir${sep}mitm');
  }

  static File certFile(String dataDir) {
    final sep = Platform.pathSeparator;
    return File('${mitmDir(dataDir).path}${sep}mycert.crt');
  }

  static File keyFile(String dataDir) {
    final sep = Platform.pathSeparator;
    return File('${mitmDir(dataDir).path}${sep}mycert.key');
  }

  static const MethodChannel _androidCoreChannel = MethodChannel('com.oryvex.oryvexcore/core');

  /// Async resolver that queries Android's `nativeLibDir` first before falling back to `/proc/self/maps`.
  static Future<String?> resolveXrayBinaryAsync({String? coreDir}) async {
    if (Platform.isAndroid) {
      try {
        final nativeDir = await _androidCoreChannel.invokeMethod<String>('nativeLibDir');
        if (nativeDir != null && nativeDir.isNotEmpty) {
          final so = '$nativeDir/libxray.so';
          if (File(so).existsSync()) return so;
        }
      } catch (_) {}
    }
    return resolveXrayBinary(coreDir: coreDir);
  }

  /// Resolves the bundled Xray executable on Windows, Linux, or Android.
  static String? resolveXrayBinary({String? coreDir}) {
    final sep = Platform.pathSeparator;
    if (Platform.isAndroid) {
      try {
        final maps = File('/proc/self/maps').readAsStringSync();
        for (final line in const LineSplitter().convert(maps)) {
          final idx = line.indexOf('/');
          if (idx < 0) continue;
          final path = line.substring(idx).trim();
          if (path.contains('/lib/arm') && path.endsWith('.so')) {
            final dir = File(path).parent.path;
            final candidate = '$dir/libxray.so';
            if (File(candidate).existsSync()) return candidate;
          }
        }
      } catch (_) {}
      return null;
    }

    final exeName = Platform.isWindows ? 'xray.exe' : 'xray';
    final candidates = <String>[
      if (coreDir != null && coreDir.isNotEmpty) '$coreDir$sep$exeName',
      '${File(Platform.resolvedExecutable).parent.path}${sep}core$sep$exeName',
      '${File(Platform.resolvedExecutable).parent.path}$sep$exeName',
      exeName,
    ];
    for (final c in candidates) {
      if (c == exeName || File(c).existsSync()) return c;
    }
    return exeName;
  }

  /// Inspects certificate file existence and Windows Trusted Root Store status.
  static Future<MitmCertStatus> inspect({required String dataDir}) async {
    final cert = certFile(dataDir);
    final key = keyFile(dataDir);
    final certExists = cert.existsSync() && cert.lengthSync() > 100;
    final keyExists = key.existsSync() && key.lengthSync() > 100;

    var installed = false;
    if (Platform.isWindows && certExists) {
      try {
        final res = await Process.run(
          'certutil',
          <String>['-user', '-verifystore', 'Root', MitmEngine.caCommonName],
          runInShell: false,
        ).timeout(const Duration(seconds: 6));
        final out = '${res.stdout ?? ''}${res.stderr ?? ''}'.toLowerCase();
        installed = res.exitCode == 0 && out.contains(MitmEngine.caCommonName.toLowerCase());
      } catch (_) {
        installed = false;
      }
    }

    final String summary;
    if (!certExists || !keyExists) {
      summary = 'Not generated yet';
    } else if (Platform.isWindows) {
      summary = installed ? 'Trusted in Windows Root Store' : 'Generated · Not installed in Windows Root Store';
    } else if (Platform.isAndroid) {
      summary = 'Generated · Install CA in Android Security Settings for HTTPS';
    } else {
      summary = 'Generated (${cert.path})';
    }

    return MitmCertStatus(
      certExists: certExists,
      keyExists: keyExists,
      installedInWindowsRoot: installed,
      certPath: cert.path,
      summary: summary,
    );
  }

  /// Ensures the local MITM Root CA keypair exists without overwriting an existing one.
  static Future<String?> ensureCaReady({
    required String dataDir,
    String? xrayBin,
  }) =>
      generateCa(dataDir: dataDir, xrayBin: xrayBin, forceRegenerate: false);

  /// Generates a 10-year Root CA (`mycert.crt` + `mycert.key`) using Xray's built-in `tls cert -ca`.
  static Future<String?> generateCa({
    required String dataDir,
    String? xrayBin,
    bool forceRegenerate = false,
  }) async {
    final dir = mitmDir(dataDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final cert = certFile(dataDir);
    final key = keyFile(dataDir);
    if (!forceRegenerate && cert.existsSync() && key.existsSync()) {
      return null;
    }
    if (forceRegenerate) {
      try {
        if (cert.existsSync()) cert.deleteSync();
      } catch (_) {}
      try {
        if (key.existsSync()) key.deleteSync();
      } catch (_) {}
    }

    final bin = (xrayBin != null && xrayBin.trim().isNotEmpty)
        ? xrayBin.trim()
        : await resolveXrayBinaryAsync();
    if (bin == null || bin.isEmpty) {
      return 'Xray binary not found to generate MITM Root CA.';
    }

    try {
      final res = await Process.run(
        bin,
        <String>[
          'tls',
          'cert',
          '-ca',
          '-expire=${MitmEngine.caExpiryHours}',
          '-name=${MitmEngine.caCommonName}',
          '-org=${MitmEngine.caOrgName}',
          '-file=mycert',
        ],
        workingDirectory: dir.path,
        environment: <String, String>{
          'XRAY_LOCATION_ASSET': File(bin).parent.path,
          'HTTP_PROXY': '',
          'HTTPS_PROXY': '',
          'ALL_PROXY': '',
          'http_proxy': '',
          'https_proxy': '',
          'all_proxy': '',
          'NO_PROXY': '*',
          'no_proxy': '*',
        },
        runInShell: false,
      ).timeout(const Duration(seconds: 15));

      if (res.exitCode != 0) {
        return 'Xray CA generation failed (exit ${res.exitCode}): ${(res.stderr ?? res.stdout ?? '').toString().trim()}';
      }
      if (!cert.existsSync() || !key.existsSync()) {
        return 'CA files (mycert.crt / mycert.key) were not created.';
      }
      return null;
    } catch (e) {
      return 'Failed to generate CA: $e';
    }
  }

  /// Generates (if needed) and installs the Root CA into Windows CurrentUser Trusted Root Store.
  static Future<String?> installWindowsCa({
    required String dataDir,
    String? xrayBin,
  }) async {
    if (!Platform.isWindows) return 'Windows trust store is only available on Windows.';
    final genErr = await generateCa(dataDir: dataDir, xrayBin: xrayBin);
    if (genErr != null) return genErr;

    final cert = certFile(dataDir);
    try {
      final res = await Process.run(
        'certutil',
        <String>['-user', '-addstore', 'Root', cert.path],
        runInShell: false,
      ).timeout(const Duration(seconds: 20));
      if (res.exitCode != 0) {
        return 'Windows certificate install failed: ${(res.stderr ?? res.stdout ?? '').toString().trim()}';
      }
      return null;
    } catch (e) {
      return 'Failed to run certutil: $e';
    }
  }

  /// Removes the OryvexVPN MITM CA from Windows Trusted Root Store and deletes local cert/key.
  static Future<String?> uninstallWindowsCa({required String dataDir}) async {
    if (Platform.isWindows) {
      try {
        await Process.run(
          'certutil',
          <String>['-user', '-delstore', 'Root', MitmEngine.caCommonName],
          runInShell: false,
        ).timeout(const Duration(seconds: 15));
      } catch (_) {}
    }
    try {
      final c = certFile(dataDir);
      if (c.existsSync()) c.deleteSync();
    } catch (_) {}
    try {
      final k = keyFile(dataDir);
      if (k.existsSync()) k.deleteSync();
    } catch (_) {}
    return null;
  }

  /// Exports `mycert.crt` to a user-accessible folder (`Downloads` or `Desktop`) for manual/browser import.
  static Future<String?> exportCertificate({
    required String dataDir,
    String? xrayBin,
  }) async {
    final genErr = await generateCa(dataDir: dataDir, xrayBin: xrayBin);
    if (genErr != null) return null;

    final src = certFile(dataDir);
    if (!src.existsSync()) return null;

    final sep = Platform.pathSeparator;
    final candidates = <String>[
      if (Platform.isAndroid) '/storage/emulated/0/Download',
      if (Platform.isWindows && Platform.environment['USERPROFILE'] != null)
        '${Platform.environment['USERPROFILE']}${sep}Downloads',
      if (Platform.isWindows && Platform.environment['USERPROFILE'] != null)
        '${Platform.environment['USERPROFILE']}${sep}Desktop',
      if (!Platform.isWindows && !Platform.isAndroid && Platform.environment['HOME'] != null)
        '${Platform.environment['HOME']}${sep}Downloads',
      mitmDir(dataDir).path,
    ];

    for (final dirPath in candidates) {
      try {
        final d = Directory(dirPath);
        if (!d.existsSync()) continue;
        final dst = File('$dirPath${sep}OryvexVPN-MITM-CA.crt');
        await src.copy(dst.path);
        return dst.path;
      } catch (_) {}
    }
    return src.path;
  }

  /// Triggers Android's native `KeyChain.createInstallIntent()` dialog for the generated MITM CA.
  static Future<String?> installAndroidCa({required String dataDir}) async {
    if (!Platform.isAndroid) return 'Android CA installer is only available on Android.';
    final genErr = await generateCa(dataDir: dataDir);
    if (genErr != null) return genErr;

    final cert = certFile(dataDir);
    try {
      final reply = await _androidChannel.invokeMethod<dynamic>(
        'installCaCertificate',
        <String, dynamic>{
          'path': cert.path,
          'name': MitmEngine.caCommonName,
        },
      );
      if (reply is Map && reply['ok'] == true) {
        return null;
      }
      return (reply is Map ? reply['message']?.toString() : null) ??
          'Unable to open Android CA installer.';
    } catch (e) {
      return 'Android CA installer error: $e';
    }
  }
}
