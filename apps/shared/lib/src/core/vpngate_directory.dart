import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

class VpnGateNode {
  const VpnGateNode({
    required this.hostname,
    required this.ip,
    required this.proto,
    required this.port,
    required this.ping,
    required this.speedMbps,
    required this.sessions,
    required this.score,
    this.city = '',
    this.region = '',
    this.isp = '',
    this.operatorName = '',
  });

  final String hostname;
  final String ip;
  final String proto;
  final int port;
  final int ping;
  final double speedMbps;
  final int sessions;
  final int score;
  final String city;
  final String region;
  final String isp;
  final String operatorName;

  String get locationLabel {
    if (city.isNotEmpty && region.isNotEmpty && city != region) return '$city, $region';
    if (city.isNotEmpty) return city;
    if (region.isNotEmpty) return region;
    return hostname;
  }

  static VpnGateNode? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final ip = (raw['ip'] as String?)?.trim() ?? '';
    if (ip.isEmpty) return null;
    return VpnGateNode(
      hostname: (raw['hostname'] as String?)?.trim() ?? ip,
      ip: ip,
      proto: (raw['proto'] as String?)?.trim().toLowerCase() ?? 'tcp',
      port: (raw['port'] is num) ? (raw['port'] as num).toInt() : 443,
      ping: (raw['ping'] is num) ? (raw['ping'] as num).toInt() : 999,
      speedMbps: (raw['speed_mbps'] is num) ? (raw['speed_mbps'] as num).toDouble() : 0.0,
      sessions: (raw['sessions'] is num) ? (raw['sessions'] as num).toInt() : 0,
      score: (raw['score'] is num) ? (raw['score'] as num).toInt() : 0,
      city: (raw['city'] as String?)?.trim() ?? '',
      region: (raw['region'] as String?)?.trim() ?? '',
      isp: (raw['isp'] as String?)?.trim() ?? '',
      operatorName: (raw['operator'] as String?)?.trim() ?? '',
    );
  }
}

class VpnGateCountry {
  const VpnGateCountry({
    required this.code,
    required this.name,
    required this.count,
    required this.bestPing,
    required this.maxMbps,
    required this.cities,
    required this.regions,
    required this.nodes,
  });

  final String code;
  final String name;
  final int count;
  final int bestPing;
  final double maxMbps;
  final List<String> cities;
  final List<String> regions;
  final List<VpnGateNode> nodes;

  static VpnGateCountry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final code = (raw['code'] as String?)?.trim().toLowerCase() ?? '';
    if (code.length != 2) return null;
    final nodesRaw = raw['nodes'] is List ? raw['nodes'] as List : const [];
    final nodes = nodesRaw.map(VpnGateNode.fromJson).whereType<VpnGateNode>().toList();
    return VpnGateCountry(
      code: code,
      name: (raw['name'] as String?)?.trim() ?? code.toUpperCase(),
      count: (raw['count'] is num) ? (raw['count'] as num).toInt() : nodes.length,
      bestPing: (raw['best_ping'] is num) ? (raw['best_ping'] as num).toInt() : 0,
      maxMbps: (raw['max_mbps'] is num) ? (raw['max_mbps'] as num).toDouble() : 0.0,
      cities: raw['cities'] is List ? (raw['cities'] as List).map((e) => e.toString()).toList() : const <String>[],
      regions: raw['regions'] is List ? (raw['regions'] as List).map((e) => e.toString()).toList() : const <String>[],
      nodes: nodes,
    );
  }
}

class VpnGateDirectory {
  static const _cacheKey = 'oryvexcore.vpngate.nodes.v1';

  static const _nodeUrls = <String>[
    'https://oryvex.top/api/vpngate/nodes',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVPN/main/mirror/vpngate-nodes.json',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-nodes.json',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-nodes.json',
  ];

  static Future<String?> _getUrl(String url, {Duration timeout = const Duration(seconds: 9)}) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final req = await client.getUrl(Uri.parse(url)).timeout(timeout);
      req.headers.set('User-Agent', 'OryvexVPN/2.0');
      req.headers.set('Accept', 'application/json, text/plain, */*');
      final res = await req.close().timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      return await res.transform(utf8.decoder).join().timeout(timeout);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static List<VpnGateCountry> parseCountries(String jsonText) {
    try {
      final decoded = jsonDecode(jsonText);
      if (decoded is! Map) return const <VpnGateCountry>[];
      final list = decoded['countries'] is List ? decoded['countries'] as List : const [];
      return list.map(VpnGateCountry.fromJson).whereType<VpnGateCountry>().toList();
    } catch (_) {
      return const <VpnGateCountry>[];
    }
  }

  static Future<List<VpnGateCountry>> loadCached() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.isNotEmpty) {
        return parseCountries(cached);
      }
    } catch (_) {}
    return const <VpnGateCountry>[];
  }

  static Future<List<VpnGateCountry>> refresh() async {
    for (final url in _nodeUrls) {
      final body = await _getUrl(url);
      if (body == null || body.isEmpty) continue;
      final countries = parseCountries(body);
      if (countries.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cacheKey, body);
        } catch (_) {}
        return countries;
      }
    }
    return loadCached();
  }

  static Future<String?> fetchOvpnConfig(String ip) async {
    final cleanIp = ip.trim();
    if (cleanIp.isEmpty) return null;
    final direct = await _getUrl('https://oryvex.top/api/vpngate/ovpn?ip=${Uri.encodeQueryComponent(cleanIp)}');
    if (direct != null && direct.contains('remote ')) return direct;

    for (final url in const <String>[
      'https://raw.githubusercontent.com/TernuxPJ/OryvexVPN/main/mirror/vpngate-ovpn.json',
      'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/vpngate-ovpn.json',
      'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/vpngate-ovpn.json',
    ]) {
      final body = await _getUrl(url, timeout: const Duration(seconds: 12));
      if (body == null || body.isEmpty) continue;
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map && decoded['nodes'] is Map) {
          final entry = (decoded['nodes'] as Map)[cleanIp];
          if (entry is Map && entry['ovpn_b64'] is String) {
            return utf8.decode(base64Decode(entry['ovpn_b64'] as String));
          }
        }
      } catch (_) {}
    }
    return null;
  }
}
