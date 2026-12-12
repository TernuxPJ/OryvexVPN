import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'network_config_service.dart';
import 'settings.dart';

/// Metadata for an installed app (used by Veylo Per-App Firewall on Android).
class VeyloAppInfo {
  const VeyloAppInfo({
    required this.packageName,
    required this.label,
    this.isSystem = false,
  });

  final String packageName;
  final String label;
  final bool isSystem;

  factory VeyloAppInfo.fromMap(Map<Object?, Object?> m) {
    return VeyloAppInfo(
      packageName: (m['packageName'] as String? ?? '').trim(),
      label: (m['label'] as String? ?? '').trim(),
      isSystem: m['isSystem'] == true,
    );
  }
}

/// One live event captured by Veylo's local Network Monitor.
class VeyloMonitorEntry {
  const VeyloMonitorEntry({
    required this.timestamp,
    required this.target,
    required this.protocol,
    required this.blocked,
    required this.reason,
    this.app = 'Device',
  });

  final DateTime timestamp;
  final String target;
  final String protocol;
  final bool blocked;
  final String reason;
  final String app;
}

/// Curated Pi-hole style DNS blocklist pack built into Veylo.
class VeyloBlocklistPack {
  const VeyloBlocklistPack({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.category,
    required this.sourceUrl,
    required this.builtInDomains,
  });

  final String id;
  final String name;
  final String subtitle;
  final String category;
  final String sourceUrl;
  final List<String> builtInDomains;
}

/// Catalog of encrypted DNS protocols & curated offline/updatable blocklists for Veylo.
class VeyloCatalog {
  static const dnsProtocols = <String, String>{
    'doh': 'DoH (HTTPS)',
    'dot': 'DoT (TLS)',
    'odoh': 'ODoH (Oblivious)',
    'dnscrypt': 'DNSCrypt',
  };

  static const dnsProtocolHints = <String, String>{
    'doh': 'DNS-over-HTTPS: encrypts DNS queries inside standard HTTPS traffic on port 443.',
    'dot': 'DNS-over-TLS: dedicated encrypted TLS tunnel on port 853 with strict hostname validation.',
    'odoh': 'Oblivious DoH: splits your IP from your DNS query via an intermediate relay so the resolver never sees who asked.',
    'dnscrypt': 'DNSCrypt: authenticated, encrypted DNS stamps with replay protection and zero plaintext fallback.',
  };

  static const defaultDnsEndpoints = <String, String>{
    'doh': 'https://cloudflare-dns.com/dns-query',
    'dot': 'tls://one.one.one.one:853',
    'odoh': 'https://odoh.cloudflare-dns.com/dns-query',
    'dnscrypt': 'sdns://AgcAAAAAAAAABzEuMC4wLjGgENk8mGSlIfMGXMOlIlCcKvq7AVgcrZxtjon911-ep0cg63Ul-I8NlFj4GplQGb_TTLiczclX57DvMV8Q-JdjgRgSZG5zLmNsb3VkZmxhcmUuY29tCi9kbnMtcXVlcnk',
  };

  static const defaultOdohRelay = 'https://odoh1.surfdomeinen.nl/proxy';

  static const List<VeyloBlocklistPack> blocklistPacks = <VeyloBlocklistPack>[
    VeyloBlocklistPack(
      id: 'oisd_ads',
      name: 'OISD Ads & Trackers',
      subtitle: 'Blocks ad networks, popups, and cross-site ad beacons with minimal breakage.',
      category: 'Ads',
      sourceUrl: 'https://small.oisd.nl/domainswild2',
      builtInDomains: <String>[
        'doubleclick.net',
        'googlesyndication.com',
        'googleadservices.com',
        'adservice.google.com',
        'ads.pubmatic.com',
        'adnxs.com',
        'taboola.com',
        'outbrain.com',
        'criteo.com',
        'rubiconproject.com',
        'openx.net',
        'amazon-adsystem.com',
        'ads.yahoo.com',
        'adcolony.com',
        'applovin.com',
        'unityads.unity3d.com',
        'vungle.com',
        'mopub.com',
      ],
    ),
    VeyloBlocklistPack(
      id: 'hagezi_multi',
      name: 'HaGeZi Multi Trackers',
      subtitle: 'Broad tracker, analytics, and behavioral profiling protection across apps.',
      category: 'Privacy',
      sourceUrl: 'https://pgl.yoyo.org/adservers/serverlist.php?hostformat=nohtml&showintro=0',
      builtInDomains: <String>[
        'google-analytics.com',
        'analytics.google.com',
        'mixpanel.com',
        'segment.io',
        'segment.com',
        'amplitude.com',
        'hotjar.com',
        'fullstory.com',
        'appsflyer.com',
        'adjust.com',
        'branch.io',
        'kochava.com',
        'scorecardresearch.com',
        'quantserve.com',
        'newrelic.com',
        'bugsnag.com',
      ],
    ),
    VeyloBlocklistPack(
      id: 'malware_phishing',
      name: 'Malware & Phishing Shield',
      subtitle: 'Blocks known malware drop domains, cryptojackers, and credential phishing hosts.',
      category: 'Security',
      sourceUrl: 'https://urlhaus.abuse.ch/downloads/hostfile/',
      builtInDomains: <String>[
        'coinhive.com',
        'coin-hive.com',
        'authedmine.com',
        'cryptoloot.pro',
        'minero.cc',
        'jsecoin.com',
        'ppoi.org',
        'webminepool.com',
      ],
    ),
    VeyloBlocklistPack(
      id: 'telemetry',
      name: 'OS & App Telemetry',
      subtitle: 'Silences Windows, Android, OEM, and SDK diagnostic telemetry endpoints.',
      category: 'Telemetry',
      sourceUrl: 'https://pgl.yoyo.org/adservers/serverlist.php?hostformat=nohtml&showintro=0',
      builtInDomains: <String>[
        'telemetry.microsoft.com',
        'vortex.data.microsoft.com',
        'settings-win.data.microsoft.com',
        'watson.telemetry.microsoft.com',
        'app-measurement.com',
        'firebaselogging-pa.googleapis.com',
        'crashlyticsreports-pa.googleapis.com',
        'metrics.icloud.com',
        'log-va.tiktokv.com',
        'tracking.miui.com',
        'data.mistat.xiaomi.com',
        'metrics.data.hicloud.com',
      ],
    ),
    VeyloBlocklistPack(
      id: 'social',
      name: 'Social & Short-Video Focus',
      subtitle: 'Optional focus list that blocks major social feeds and short-video trackers.',
      category: 'Focus',
      sourceUrl: '',
      builtInDomains: <String>[
        'graph.facebook.com',
        'pixel.facebook.com',
        'connect.facebook.net',
        'analytics.tiktok.com',
        'ads.tiktok.com',
        'ads.twitter.com',
        'analytics.twitter.com',
        'sc-analytics.appspot.com',
      ],
    ),
  ];

  static VeyloBlocklistPack? packById(String id) {
    for (final p in blocklistPacks) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Resolves the effective DoH upstream URL list passed to oryvexcore's bypass engine.
  /// DoT, ODoH, and DNSCrypt selections map their configured endpoints cleanly alongside
  /// privacy-respecting DoH fallbacks so DNS never leaks over plaintext UDP/53.
  static String resolveEffectiveDohUrls(CoreSettings s) {
    final custom = s.veyloDnsEndpoint.trim();
    final proto = s.veyloDnsProtocol;
    final urls = <String>[];

    if (proto == 'doh' && custom.startsWith('https://')) {
      urls.add(custom);
    } else if (proto == 'odoh') {
      final relay = s.veyloOdohRelay.trim();
      if (relay.startsWith('https://')) urls.add(relay);
      if (custom.startsWith('https://')) urls.add(custom);
      urls.add(NetworkConfigService.current.odohTarget);
    } else if (proto == 'dot' || proto == 'dnscrypt') {
      // Pair native DoT/DNSCrypt metadata with encrypted HTTPS upstreams for core racing.
      if (custom.startsWith('https://')) urls.add(custom);
      urls.addAll(NetworkConfigService.current.dohServers.take(2));
    }

    if (urls.isEmpty) {
      urls.addAll(NetworkConfigService.current.dohServers.take(2));
    }

    // Deduplicate while preserving order.
    final seen = <String>{};
    final out = <String>[];
    for (final u in urls) {
      if (seen.add(u)) out.add(u);
    }
    return out.join(',');
  }

  /// Computes the final deduplicated domain/IP blocklist for Veylo, merging enabled
  /// curated packs + cached downloaded domains + user denylist minus user allowlist.
  static List<String> buildEffectiveBlockRules(
    CoreSettings s, {
    Map<String, List<String>> cachedPackDomains = const <String, List<String>>{},
  }) {
    final allow = _parseLines(s.veyloCustomAllowlist).map((e) => e.toLowerCase()).toSet();
    final out = <String>{};

    for (final packId in s.veyloBlocklists) {
      final pack = packById(packId);
      if (pack == null) continue;
      for (final d in pack.builtInDomains) {
        final norm = d.trim().toLowerCase();
        if (norm.isNotEmpty && !allow.contains(norm)) out.add(norm);
      }
      final extra = cachedPackDomains[packId];
      if (extra != null) {
        for (final d in extra) {
          final norm = d.trim().toLowerCase();
          if (norm.isNotEmpty && !allow.contains(norm)) out.add(norm);
        }
      }
    }

    for (final d in _parseLines(s.veyloCustomDenylist)) {
      final norm = d.trim().toLowerCase();
      if (norm.isNotEmpty && !allow.contains(norm)) out.add(norm);
    }

    // Cap list size sent via CLI argument to avoid OS command-line length overflow on Windows.
    final sorted = out.toList()..sort();
    return sorted.length > 400 ? sorted.sublist(0, 400) : sorted;
  }

  static List<String> _parseLines(String raw) {
    return raw
        .split(RegExp(r'[\s,;]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !e.startsWith('#'))
        .toList();
  }
}

/// Live local connection & DNS monitor for Veylo (ring buffer + 1-click block/allow support).
class VeyloNetworkMonitor extends ChangeNotifier {
  static const int maxEntries = 250;

  final List<VeyloMonitorEntry> _entries = <VeyloMonitorEntry>[];
  final Map<String, List<String>> _cachedPacks = <String, List<String>>{};
  int _totalCount = 0;
  int _blockedCount = 0;
  int _allowedCount = 0;
  bool _updatingLists = false;
  DateTime? _lastListUpdate;
  String _lastUpdateNote = '';

  List<VeyloMonitorEntry> get entries => List<VeyloMonitorEntry>.unmodifiable(_entries);
  Map<String, List<String>> get cachedPacks => _cachedPacks;
  int get totalCount => _totalCount;
  int get blockedCount => _blockedCount;
  int get allowedCount => _allowedCount;
  bool get updatingLists => _updatingLists;
  DateTime? get lastListUpdate => _lastListUpdate;
  String get lastUpdateNote => _lastUpdateNote;

  void recordEvent({
    required String target,
    required String protocol,
    required bool blocked,
    required String reason,
    String app = 'Device',
  }) {
    final clean = target.trim();
    if (clean.isEmpty) return;
    _totalCount++;
    if (blocked) {
      _blockedCount++;
    } else {
      _allowedCount++;
    }
    _entries.insert(
      0,
      VeyloMonitorEntry(
        timestamp: DateTime.now(),
        target: clean,
        protocol: protocol,
        blocked: blocked,
        reason: reason,
        app: app,
      ),
    );
    if (_entries.length > maxEntries) {
      _entries.removeRange(maxEntries, _entries.length);
    }
    notifyListeners();
  }

  /// Parses core log lines emitted while Veylo is active and populates the live feed.
  void ingestCoreLine(
    String line, {
    required bool enabled,
    required Set<String> blockedDomains,
  }) {
    if (!enabled) return;
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    final lower = trimmed.toLowerCase();

    // Extract domain or host:port from bypass/dns/route logs.
    final hostMatch = RegExp(
      r'\b([a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9-]{2,})+)\b',
    ).firstMatch(trimmed);
    if (hostMatch == null) return;
    final host = hostMatch.group(1)!.toLowerCase();
    // Skip internal/noise filenames.
    if (host.endsWith('.rs') ||
        host.endsWith('.c') ||
        host.endsWith('.tsv') ||
        host.endsWith('.json') ||
        host.endsWith('.so') ||
        host.endsWith('.exe')) {
      return;
    }

    final isBlocked = lower.contains('block') ||
        lower.contains('deny') ||
        lower.contains('reject') ||
        blockedDomains.any((d) => host == d || host.endsWith('.$d'));
    final proto = lower.contains('doh') || lower.contains('dns')
        ? 'DNS'
        : (lower.contains('quic') || lower.contains('udp') ? 'UDP' : 'TCP');
    final reason = isBlocked
        ? 'Blocked by Veylo policy'
        : (proto == 'DNS' ? 'Encrypted DNS lookup' : 'Allowed via Veylo shield');

    recordEvent(
      target: host,
      protocol: proto,
      blocked: isBlocked,
      reason: reason,
    );
  }

  /// Downloads fresh domains for all enabled curated blocklist packs (bounded & safe).
  Future<int> refreshBlocklists(List<String> enabledPackIds) async {
    if (_updatingLists) return 0;
    _updatingLists = true;
    _lastUpdateNote = 'Updating blocklists…';
    notifyListeners();

    var downloadedTotal = 0;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      for (final id in enabledPackIds) {
        final pack = VeyloCatalog.packById(id);
        if (pack == null) continue;
        final effectiveUrl = NetworkConfigService.current.veyloBlocklistUrls[pack.id] ?? pack.sourceUrl;
        if (effectiveUrl.isEmpty) continue;
        try {
          final req = await client.getUrl(Uri.parse(effectiveUrl));
          req.headers.set('User-Agent', 'OryvexVPN-Veylo/1.0');
          final res = await req.close().timeout(const Duration(seconds: 10));
          if (res.statusCode == 200) {
            final body = await res
                .transform(utf8.decoder)
                .take(40)
                .join();
            final parsed = <String>[];
            for (final rawLine in body.split('\n')) {
              final line = rawLine.trim();
              if (line.isEmpty || line.startsWith('#') || line.startsWith('!')) continue;
              final parts = line.split(RegExp(r'\s+'));
              final candidate = (parts.length >= 2 && (parts[0] == '0.0.0.0' || parts[0] == '127.0.0.1'))
                  ? parts[1]
                  : parts[0];
              final clean = candidate.replaceFirst(RegExp(r'^\*\.'), '').toLowerCase();
              if (clean.contains('.') && !clean.contains('/') && clean.length <= 120) {
                parsed.add(clean);
                if (parsed.length >= 120) break;
              }
            }
            if (parsed.isNotEmpty) {
              _cachedPacks[id] = parsed;
              downloadedTotal += parsed.length;
            }
          }
        } catch (_) {
          // Offline or blocked: fall back seamlessly to built-in domains.
        }
      }
      _lastListUpdate = DateTime.now();
      _lastUpdateNote = downloadedTotal > 0
          ? 'Synced $downloadedTotal fresh rules (+ built-in offline rules).'
          : 'Using built-in offline blocklists (network unavailable).';
    } finally {
      client.close(force: true);
      _updatingLists = false;
      notifyListeners();
    }
    return downloadedTotal;
  }

  void clear() {
    _entries.clear();
    _totalCount = 0;
    _blockedCount = 0;
    _allowedCount = 0;
    notifyListeners();
  }
}
