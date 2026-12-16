import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import 'country_names.dart';
import 'flag_codes.dart';
import 'repo_fetch.dart';

export 'flag_codes.dart';

/// Canonical city key so "New York", "New York City", and "NYC" match identically.
String canonCityKey(String raw) {
  final s = raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return '';
  const aliases = <String, String>{
    'new york city': 'new york',
    'nyc': 'new york',
    'manhattan': 'new york',
    'brooklyn': 'new york',
    'queens': 'new york',
    'secaucus': 'new york',
    'jersey city': 'new york',
    'newark': 'new york',
    'north bergen': 'new york',
    'frankfurt am main': 'frankfurt',
    'washington, d.c.': 'washington',
    'washington dc': 'washington',
  };
  return aliases[s] ?? s;
}

/// One exit relay in a country: the strongest few per country travel with the directory, so
/// the app can show what "best exit node" will choose between.
class TorExitRelay {
  const TorExitRelay({
    required this.nickname,
    this.fingerprint = '',
    this.bandwidth = 0,
    this.city = '',
    this.region = '',
    this.ip = '',
  });

  final String nickname;

  /// Upper-case hex, 40 characters, or "" when the directory did not carry it.
  final String fingerprint;

  /// Advertised bandwidth in bytes per second.
  final int bandwidth;

  /// City name (e.g. "Dallas", "Frankfurt"), or "" when unknown.
  final String city;

  /// Region / state name (e.g. "Texas", "Hesse"), or "" when unknown.
  final String region;

  /// Exit IP address (e.g. "185.220.101.4"), or "" when unknown.
  final String ip;

  /// Human-friendly location label: "Dallas, Texas" or "Frankfurt" or "".
  String get locationLabel {
    if (city.isNotEmpty && region.isNotEmpty && region.toLowerCase() != city.toLowerCase()) {
      return '$city, $region';
    }
    return city.isNotEmpty ? city : region;
  }

  /// "ABCD 1234 …" for display: the first eight hex digits in two groups.
  String get shortFingerprint {
    if (fingerprint.length < 8) return fingerprint;
    return '${fingerprint.substring(0, 4)} ${fingerprint.substring(4, 8)}';
  }

  static TorExitRelay? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final nick = raw['nick'] ?? raw['nickname'];
    if (nick is! String || nick.trim().isEmpty) return null;
    final fp = raw['fp'] ?? raw['fingerprint'];
    final bw = raw['bw'] ?? raw['bandwidth'];
    final city = raw['city'] ?? raw['city_name'];
    final region = raw['region'] ?? raw['region_name'];
    final ip = raw['ip'];
    return TorExitRelay(
      nickname: nick.trim(),
      fingerprint: fp is String ? fp.trim().toUpperCase() : '',
      bandwidth: bw is num ? bw.toInt() : 0,
      city: city is String ? city.trim() : '',
      region: region is String ? region.trim() : '',
      ip: ip is String ? ip.trim() : '',
    );
  }

  Map<String, dynamic> toJson() => {
        'nick': nickname,
        'fp': fingerprint,
        'bw': bandwidth,
        if (city.isNotEmpty) 'city': city,
        if (region.isNotEmpty) 'region': region,
        if (ip.isNotEmpty) 'ip': ip,
      };
}

/// One country Tor can leave from, as the core's exit directory lists it.
class TorExitCountry {
  const TorExitCountry({
    required this.code,
    required this.name,
    this.relays = 0,
    this.bandwidth = 0,
    this.probability = 0,
    this.top = const <TorExitRelay>[],
    this.directoryCities = const <String>[],
    this.directoryRegions = const <String>[],
  });

  /// Lowercase ISO 3166-1 alpha-2.
  final String code;
  final String name;

  /// Running exit relays there (0 when unknown, for the bundled list).
  final int relays;

  /// Their advertised bandwidth together, in bytes per second.
  final int bandwidth;

  /// The share of exit traffic Tor would send there by itself, 0..1.
  final double probability;

  /// Its strongest exit relays, best first (empty for the bundled list).
  final List<TorExitRelay> top;

  /// Optional pre-aggregated city names from the remote directory JSON.
  final List<String> directoryCities;

  /// Optional pre-aggregated region/state names from the remote directory JSON.
  final List<String> directoryRegions;

  String get flag => flagOf(code);

  /// The flag picture inside the package, or null when none ships for this code.
  String? get flagImage => hasFlagAsset(code) ? flagAsset(code) : null;

  /// "412 exits · 18.4 Gbit/s", or "" when the bundled list has no numbers.
  String get detail {
    if (relays <= 0) return '';
    final rate = bandwidth > 0 ? ' · ${formatBandwidth(bandwidth)}' : '';
    return '$relays exit${relays == 1 ? '' : 's'}$rate';
  }

  /// Unique city names present among [top] exit relays, ordered by total bandwidth.
  List<String> get cities {
    final bwByCity = <String, int>{};
    for (final r in top) {
      final c = r.city.isNotEmpty ? r.city : r.region;
      if (c.isEmpty) continue;
      bwByCity[c] = (bwByCity[c] ?? 0) + r.bandwidth;
    }
    final list = bwByCity.keys.toList()
      ..sort((a, b) => (bwByCity[b] ?? 0).compareTo(bwByCity[a] ?? 0));
    return list;
  }

  static TorExitCountry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final cc = raw['cc'];
    if (cc is! String || !isCountryCode(cc.toLowerCase())) return null;
    final code = cc.toLowerCase();
    final name = raw['name'];
    int number(Object? v) => v is num ? v.toInt() : 0;
    final p = raw['probability'];
    final rawTop = raw['top'];
    final top = <TorExitRelay>[];
    if (rawTop is List) {
      for (final r in rawTop) {
        final relay = TorExitRelay.fromJson(r);
        if (relay != null) top.add(relay);
      }
    }
    List<String> strList(Object? v) {
      if (v is! List) return const <String>[];
      return [
        for (final item in v)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
    }
    return TorExitCountry(
      code: code,
      name: name is String && name.trim().isNotEmpty ? name.trim() : countryName(code),
      relays: number(raw['relays']),
      bandwidth: number(raw['bandwidth']),
      probability: p is num ? p.toDouble() : 0,
      top: top,
      directoryCities: strList(raw['cities']),
      directoryRegions: strList(raw['regions']),
    );
  }

  Map<String, dynamic> toJson() => {
        'cc': code,
        'name': name,
        'relays': relays,
        'bandwidth': bandwidth,
        'probability': probability,
        if (directoryCities.isNotEmpty) 'cities': directoryCities,
        if (directoryRegions.isNotEmpty) 'regions': directoryRegions,
        'top': [for (final r in top) r.toJson()],
      };
}

bool isCountryCode(String s) => RegExp(r'^[a-z]{2}$').hasMatch(s);

/// The regional-indicator flag for a two-letter code, or "" when it is not one.
String flagOf(String code) {
  final cc = code.toUpperCase();
  if (cc.length != 2) return '';
  final a = cc.codeUnitAt(0), b = cc.codeUnitAt(1);
  if (a < 65 || a > 90 || b < 65 || b > 90) return '';
  return String.fromCharCodes([0x1F1E6 + a - 65, 0x1F1E6 + b - 65]);
}

/// Bytes per second, as people read link speeds: "940 Mbit/s", "18.4 Gbit/s".
String formatBandwidth(int bytesPerSecond) {
  final bits = bytesPerSecond * 8.0;
  if (bits >= 1e9) return '${(bits / 1e9).toStringAsFixed(1)} Gbit/s';
  if (bits >= 1e6) return '${(bits / 1e6).toStringAsFixed(0)} Mbit/s';
  return '${(bits / 1e3).toStringAsFixed(0)} kbit/s';
}

/// Every country Tor can leave from, best served first.
///
/// The core fetches it from Onionoo *through Tor* (torproject.org is filtered on many networks,
/// so it is never asked over the plain connection), prints it as one `[=] tor-exits {...}` line,
/// and the app keeps the last one it saw. Before that, a bundled list of long-standing exit
/// countries stands in.
class TorExitDirectory {
  static List<String> excludedIps = <String>[];
  const TorExitDirectory({required this.updated, required this.source, required this.countries});

  /// When the core fetched it; null for the bundled list.
  final DateTime? updated;

  /// `onionoo` or `bundled`.
  final String source;
  final List<TorExitCountry> countries;

  static const _cacheKey = 'oryvexcore.tor.exits.v2';
  static const _marker = '[=] tor-exits ';

  bool get isBundled => source == 'bundled';

  int get totalRelays => countries.fold(0, (sum, c) => sum + c.relays);

  TorExitCountry? find(String code) {
    for (final c in countries) {
      if (c.code == code) return c;
    }
    return null;
  }

  String nameOf(String code) => find(code)?.name ?? countryName(code);

  factory TorExitDirectory.bundled() => TorExitDirectory(
        updated: null,
        source: 'bundled',
        countries: [
          for (final cc in bundledTorExitCodes) TorExitCountry(code: cc, name: countryName(cc)),
        ],
      );

  static TorExitDirectory? decode(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return null;
      final list = j['countries'];
      if (list is! List) return null;
      final countries = <TorExitCountry>[];
      final seen = <String>{};
      final sourceStr = j['source'];
      final isBundledSrc = sourceStr == 'bundled';
      for (final e in list) {
        final c = TorExitCountry.fromJson(e);
        if (c == null) continue;
        // For live directory entries, only show countries with more than 1 exit node (relays > 1).
        if (!isBundledSrc && c.relays <= 1) continue;
        if (seen.add(c.code)) {
          countries.add(c);
        }
      }
      if (countries.isEmpty) return null;
      final at = j['updated'];
      final source = j['source'];
      return TorExitDirectory(
        updated: at is num && at > 0 ? DateTime.fromMillisecondsSinceEpoch(at.toInt() * 1000) : null,
        source: source is String && source.isNotEmpty ? source : 'onionoo',
        countries: countries,
      );
    } catch (_) {
      return null;
    }
  }

  String encode() => jsonEncode({
        'updated': updated == null ? 0 : updated!.millisecondsSinceEpoch ~/ 1000,
        'source': source,
        'countries': [for (final c in countries) c.toJson()],
      });

  /// The directory a core log message carries, or null when it carries none.
  static TorExitDirectory? fromLogLine(String message) {
    final at = message.indexOf(_marker);
    if (at < 0) return null;
    return decode(message.substring(at + _marker.length).trim());
  }

  static final _using = RegExp(r'tor exit: using (auto|[a-z]{2})\b(?:.*?(\d+) ms)?', caseSensitive: false);

  /// The exit the core settled on, from its "tor exit: using de (Germany), ... 842 ms" line:
  /// the code ('auto' or lowercase ISO) and the milliseconds it took, when measured.
  static (String, int?)? exitInUse(String message) {
    final m = _using.firstMatch(message);
    if (m == null) return null;
    return (m.group(1)!.toLowerCase(), int.tryParse(m.group(2) ?? ''));
  }


  /// Whether this directory already includes resolved city/region names.
  bool get hasCities => countries.any((c) => c.top.any((r) => r.city.isNotEmpty || r.region.isNotEmpty));

  /// Primary (non-mirror Worker API) + Public Mirror fallbacks.
  // OryvexVirtualVP public mirror
  // Served directly from free jsDelivr CDN / GitHub Raw (zero Cloudflare Worker requests).
  static const List<String> _remoteEndpoints = <String>[
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json',
    'https://fastly.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/tor-exits-cities.json',
    'https://oryvex.top/mirror/tor-exits-cities.json',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/tor-exits-cities.json',
  ];

  /// Fetches the pre-verified multi-city exit directory from primary Worker API
  /// with automatic fallback to public mirror endpoints.
  static Future<TorExitDirectory?> fetchRemote({Duration timeout = const Duration(seconds: 12)}) async {
    for (final endpoint in _remoteEndpoints) {
      final isPrimary = endpoint.startsWith('https://oryvex.top/');
      if (isPrimary && PrimarySiteHealth.isDegraded) continue;
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = timeout;
        final req = await client.getUrl(Uri.parse(endpoint)).timeout(timeout);
        req.headers.set(HttpHeaders.acceptHeader, 'application/json');
        req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN/2.0');
        final res = await req.close().timeout(timeout);
        if (res.statusCode != 200) continue;
        final body = await res.transform(utf8.decoder).join().timeout(timeout);
        final parsed = decode(body);
        if (parsed != null && parsed.countries.isNotEmpty) {
          return parsed;
        }
      } catch (_) {
        continue;
      } finally {
        client?.close(force: true);
      }
    }
    return loadBuiltin();
  }

  /// Loads the build-time bundled `assets/builtin/tor-exits-cities.json` offline snapshot.
  static Future<TorExitDirectory?> loadBuiltin() async {
    for (final path in const <String>[
      'packages/oryvex_shared/assets/builtin/tor-exits-cities.json',
      'assets/builtin/tor-exits-cities.json',
    ]) {
      try {
        final raw = await rootBundle.loadString(path);
        if (raw.trim().isEmpty) continue;
        final parsed = decode(raw);
        if (parsed != null && parsed.countries.isNotEmpty) {
          return parsed;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Merges a core-emitted Onionoo update without losing resolved city/region data.
  TorExitDirectory mergeCoreUpdate(TorExitDirectory incoming) {
    if (incoming.hasCities || !hasCities) return incoming;
    final existingByCode = <String, TorExitCountry>{for (final c in countries) c.code: c};
    final merged = <TorExitCountry>[];
    for (final c in incoming.countries) {
      final prev = existingByCode[c.code];
      if (prev != null && prev.top.any((r) => r.city.isNotEmpty || r.region.isNotEmpty)) {
        merged.add(TorExitCountry(
          code: c.code,
          name: c.name,
          relays: c.relays > 0 ? c.relays : prev.relays,
          bandwidth: c.bandwidth > 0 ? c.bandwidth : prev.bandwidth,
          probability: c.probability > 0 ? c.probability : prev.probability,
          top: prev.top,
          directoryCities: prev.directoryCities,
          directoryRegions: prev.directoryRegions,
        ));
      } else {
        merged.add(c);
      }
    }
    return TorExitDirectory(
      updated: updated ?? incoming.updated,
      source: source,
      countries: merged.isNotEmpty ? merged : countries,
    );
  }

  static Future<TorExitDirectory> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        final d = decode(raw);
        if (d != null) return d;
      }
    } catch (_) {
      // A broken store falls back on the bundled list.
    }
    return TorExitDirectory.bundled();
  }

  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, encode());
    } catch (_) {}
  }
}

/// Every country that has hosted Tor exit relays in recent years, best served first, so the
/// picker is complete before the live directory arrives. Same order as the core's bundled list
/// (oryvexcore/src/tor_exits.rs). The live list replaces it after the first Tor connect.
/// All exit countries for Towix Core (live directory shows every country with > 1 exit node).
const bundledTorExitCodes = <String>[
  'de', 'nl', 'us', 'fr', 'se', 'ch', 'fi', 'ro', 'at', 'lu',
  'no', 'gb', 'ca', 'pl', 'cz', 'is', 'md', 'bg', 'dk', 'es',
  'it', 'lt', 'lv', 'ee', 'ua', 'hu', 'sg', 'jp', 'hk', 'au',
  'br', 'in', 'za', 'tr', 'rs', 'tw', 'vn', 'pe', 'az', 'be',
  'ie', 'pt', 'gr', 'sk', 'si', 'hr', 'il', 'kr', 'nz', 'ar',
  'cl', 'mx', 'cr', 'pa', 'ru', 'kz', 'th', 'my', 'id', 'ph',
  'ae', 'cy', 'mt', 'li', 'sc', 'bz', 'gi', 'ge', 'am', 'al',
  'mk', 'ba', 'ec', 'co', 'uy', 'by',
];
