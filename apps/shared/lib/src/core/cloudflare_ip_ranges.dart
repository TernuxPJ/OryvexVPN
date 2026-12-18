import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'repo_fetch.dart';

enum CloudflareRangesSource { mirror, cache, builtin }

/// Immutable snapshot of official Cloudflare IPv4/IPv6 CIDR ranges & ports.
class CloudflareIpRangesSnapshot {
  const CloudflareIpRangesSnapshot({
    required this.schema,
    required this.version,
    required this.ipv4Cidrs,
    required this.ipv6Cidrs,
    required this.tlsPorts,
    required this.httpPorts,
    required this.defaultSni,
    required this.defaultSpeedTestUrl,
    required this.defaultHealthCheckUrl,
  });

  final int schema;
  final int version;
  final List<String> ipv4Cidrs;
  final List<String> ipv6Cidrs;
  final List<int> tlsPorts;
  final List<int> httpPorts;
  final String defaultSni;
  final String defaultSpeedTestUrl;
  final String defaultHealthCheckUrl;

  /// Complete compiled-in official Cloudflare IPv4/IPv6 ranges & ports (works 100% offline).
  static const CloudflareIpRangesSnapshot builtinDefaults = CloudflareIpRangesSnapshot(
    schema: 1,
    version: 1,
    ipv4Cidrs: <String>[
      '173.245.48.0/20',
      '103.21.244.0/22',
      '103.22.200.0/22',
      '103.31.4.0/22',
      '141.101.64.0/18',
      '108.162.192.0/18',
      '190.93.240.0/20',
      '188.114.96.0/20',
      '197.234.240.0/22',
      '198.41.128.0/17',
      '162.158.0.0/15',
      '104.16.0.0/13',
      '104.24.0.0/14',
      '172.64.0.0/13',
      '131.0.72.0/22',
      '162.159.192.0/24',
      '162.159.193.0/24',
      '162.159.195.0/24',
    ],
    ipv6Cidrs: <String>[
      '2400:cb00::/32',
      '2606:4700::/32',
      '2803:f800::/32',
      '2405:b500::/32',
      '2405:8100::/32',
      '2a06:98c0::/29',
      '2c0f:f248::/32',
    ],
    tlsPorts: <int>[443, 2053, 2083, 2087, 2096, 8443],
    httpPorts: <int>[80, 8080, 8880, 2052, 2082, 2086, 2095],
    defaultSni: 'speed.cloudflare.com',
    defaultSpeedTestUrl: 'https://speed.cloudflare.com/__down?bytes=10000000',
    defaultHealthCheckUrl: 'https://www.gstatic.com/generate_204',
  );

  static CloudflareIpRangesSnapshot? tryParseJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      List<String> strList(String k, List<String> fallback) {
        final v = decoded[k];
        if (v is! List) return fallback;
        final out = v.whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty).toList(growable: false);
        return out.isEmpty ? fallback : out;
      }

      List<int> intList(String k, List<int> fallback) {
        final v = decoded[k];
        if (v is! List) return fallback;
        final out = v.whereType<int>().where((p) => p >= 1 && p <= 65535).toList(growable: false);
        return out.isEmpty ? fallback : out;
      }

      String strVal(String k, String fallback) {
        final v = decoded[k];
        return (v is String && v.trim().isNotEmpty) ? v.trim() : fallback;
      }

      return CloudflareIpRangesSnapshot(
        schema: decoded['schema'] is int ? decoded['schema'] as int : 1,
        version: decoded['version'] is int ? decoded['version'] as int : 1,
        ipv4Cidrs: strList('ipv4_cidrs', builtinDefaults.ipv4Cidrs),
        ipv6Cidrs: strList('ipv6_cidrs', builtinDefaults.ipv6Cidrs),
        tlsPorts: intList('tls_ports', builtinDefaults.tlsPorts),
        httpPorts: intList('http_ports', builtinDefaults.httpPorts),
        defaultSni: strVal('default_sni', builtinDefaults.defaultSni),
        defaultSpeedTestUrl: strVal('default_speed_test_url', builtinDefaults.defaultSpeedTestUrl),
        defaultHealthCheckUrl: strVal('default_health_check_url', builtinDefaults.defaultHealthCheckUrl),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Mirror-first Cloudflare IP ranges loader with automatic disk cache & built-in fallback.
class CloudflareIpRangesService {
  CloudflareIpRangesService._();

  static const String mirrorPath = 'mirror/cloudflare-ip-ranges.json';
  static const String builtinAssetPath = 'packages/oryvex_shared/assets/builtin/cloudflare-ip-ranges.json';

  static CloudflareIpRangesSnapshot current = CloudflareIpRangesSnapshot.builtinDefaults;
  static CloudflareRangesSource source = CloudflareRangesSource.builtin;

  /// Loads built-in Flutter asset snapshot (if available) and optionally refreshes from mirror.
  static Future<CloudflareIpRangesSnapshot> loadBuiltinAsset() async {
    try {
      final raw = await rootBundle.loadString(builtinAssetPath);
      final parsed = CloudflareIpRangesSnapshot.tryParseJson(raw);
      if (parsed != null) {
        current = parsed;
        source = CloudflareRangesSource.builtin;
        return parsed;
      }
    } catch (_) {}
    current = CloudflareIpRangesSnapshot.builtinDefaults;
    source = CloudflareRangesSource.builtin;
    return current;
  }

  /// Attempts to fetch the latest `mirror/cloudflare-ip-ranges.json` from the live mirror.
  /// If unreachable, seamlessly retains disk cache or built-in defaults without throwing.
  static Future<bool> refreshInBackground({
    int? socksPort,
    String? cachePath,
    bool force = false,
  }) async {
    try {
      final reply = await RepoFetch.fetchFile(
        mirrorPath,
        ref: 'live',
        bust: force ? DateTime.now().millisecondsSinceEpoch : 0,
        socksPort: socksPort,
      ).timeout(const Duration(seconds: 8), onTimeout: () => null);
      if (reply != null && reply.ok && reply.bodyBytes.isNotEmpty) {
        final raw = utf8.decode(reply.bodyBytes, allowMalformed: true);
        final parsed = CloudflareIpRangesSnapshot.tryParseJson(raw);
        if (parsed != null) {
          current = parsed;
          source = CloudflareRangesSource.mirror;
          if (cachePath != null && cachePath.isNotEmpty) {
            try {
              await File(cachePath).writeAsString(raw, flush: true);
            } catch (_) {}
          }
          return true;
        }
      }
    } catch (_) {}

    // Fallback to disk cache if available
    if (cachePath != null && cachePath.isNotEmpty) {
      try {
        final f = File(cachePath);
        if (await f.exists()) {
          final parsed = CloudflareIpRangesSnapshot.tryParseJson(await f.readAsString());
          if (parsed != null) {
            current = parsed;
            source = CloudflareRangesSource.cache;
            return false;
          }
        }
      } catch (_) {}
    }

    // Final built-in guarantee
    if (source != CloudflareRangesSource.mirror) {
      await loadBuiltinAsset();
    }
    return false;
  }

  /// Resets static state (for unit tests).
  static void resetForTest() {
    current = CloudflareIpRangesSnapshot.builtinDefaults;
    source = CloudflareRangesSource.builtin;
  }
}
