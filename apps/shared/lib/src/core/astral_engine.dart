import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'country_names.dart';
import 'https_client.dart';

/// One selectable exit country in the Astral Core directory.
class AstralCountry {
  const AstralCountry({
    required this.code,
    required this.name,
    this.servers = 0,
  });

  final String code;
  final String name;
  final int servers;

  factory AstralCountry.fromJson(Map<String, dynamic> j) {
    final code = (j['code']?.toString() ?? '').trim().toUpperCase();
    final rawName = (j['name']?.toString() ?? '').trim();
    final name = rawName.isNotEmpty ? rawName : countryName(code.toLowerCase());
    final servers = j['servers'] is int ? j['servers'] as int : int.tryParse('${j['servers'] ?? 0}') ?? 0;
    return AstralCountry(code: code, name: name, servers: servers);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'code': code,
        'name': name,
        'servers': servers,
      };
}

/// Catalog, options, and live mirror loader for the Astral Core connection engine.
class AstralCatalog {
  AstralCatalog._();

  static const String _cacheKey = 'oryvex.astral.countries.v1';

  /// Selectable outer carrier protocols inside the Astral connection card.
  static const Map<String, String> carriers = <String, String>{
    'auto': 'Auto',
    'masque': 'MASQUE',
    'wg': 'WireGuard',
    'gool': 'Gool',
    'mim': 'MIM (MASQUE²)',
  };

  /// Carrier rotation order when Astral Carrier Protocol is set to `auto`.
  static const List<String> autoCarrierOrder = <String>[
    'masque',
    'wg',
    'gool',
    'mim',
  ];

  static String carrierLabel(String key) => carriers[key] ?? 'MASQUE';

  /// Astral Core chaining mode.
  static const Map<String, String> coreModes = <String, String>{
    'chain': 'Chain (Carrier → Astral)',
    'reverse': 'Reverse (Astral → Carrier)',
    'only': 'Astral Core Only',
    'off': 'Carrier Only',
  };

  /// Astral Core transport strategy.
  static const Map<String, String> coreTransports = <String, String>{
    'auto': 'Auto',
    'cdn': 'CDN Fronting',
    'direct': 'Direct',
  };

  /// Built-in CDN sets for Astral Core fronting.
  static const Map<String, String> cdnSets = <String, String>{
    'cloudflare': 'Cloudflare',
    'fastly': 'Fastly',
    'cloudfront': 'CloudFront',
    'akamai': 'Akamai',
    'bunny': 'Bunny',
    'vercel': 'Vercel',
    'github': 'GitHub',
  };

  static const List<AstralCountry> fallbackCountries = <AstralCountry>[
    AstralCountry(code: 'US', name: 'United States', servers: 84),
    AstralCountry(code: 'DE', name: 'Germany', servers: 56),
    AstralCountry(code: 'NL', name: 'Netherlands', servers: 48),
    AstralCountry(code: 'GB', name: 'United Kingdom', servers: 42),
    AstralCountry(code: 'CA', name: 'Canada', servers: 36),
    AstralCountry(code: 'FR', name: 'France', servers: 32),
    AstralCountry(code: 'SG', name: 'Singapore', servers: 28),
    AstralCountry(code: 'JP', name: 'Japan', servers: 26),
    AstralCountry(code: 'CH', name: 'Switzerland', servers: 22),
    AstralCountry(code: 'SE', name: 'Sweden', servers: 20),
    AstralCountry(code: 'PL', name: 'Poland', servers: 18),
    AstralCountry(code: 'AT', name: 'Austria', servers: 16),
    AstralCountry(code: 'BE', name: 'Belgium', servers: 15),
    AstralCountry(code: 'ES', name: 'Spain', servers: 15),
    AstralCountry(code: 'IT', name: 'Italy', servers: 14),
    AstralCountry(code: 'NO', name: 'Norway', servers: 13),
    AstralCountry(code: 'DK', name: 'Denmark', servers: 12),
    AstralCountry(code: 'FI', name: 'Finland', servers: 12),
    AstralCountry(code: 'CZ', name: 'Czechia', servers: 11),
    AstralCountry(code: 'RO', name: 'Romania', servers: 11),
    AstralCountry(code: 'IE', name: 'Ireland', servers: 10),
    AstralCountry(code: 'HU', name: 'Hungary', servers: 9),
    AstralCountry(code: 'BG', name: 'Bulgaria', servers: 8),
    AstralCountry(code: 'AU', name: 'Australia', servers: 12),
    AstralCountry(code: 'IN', name: 'India', servers: 11),
    AstralCountry(code: 'BR', name: 'Brazil', servers: 10),
    AstralCountry(code: 'PT', name: 'Portugal', servers: 9),
    AstralCountry(code: 'EE', name: 'Estonia', servers: 8),
    AstralCountry(code: 'LV', name: 'Latvia', servers: 7),
    AstralCountry(code: 'LT', name: 'Lithuania', servers: 7),
    AstralCountry(code: 'SK', name: 'Slovakia', servers: 7),
    AstralCountry(code: 'RS', name: 'Serbia', servers: 6),
    AstralCountry(code: 'UA', name: 'Ukraine', servers: 8),
    AstralCountry(code: 'TR', name: 'Turkey', servers: 10),
    AstralCountry(code: 'KR', name: 'South Korea', servers: 10),
    AstralCountry(code: 'HK', name: 'Hong Kong', servers: 9),
    AstralCountry(code: 'TW', name: 'Taiwan', servers: 8),
    AstralCountry(code: 'MX', name: 'Mexico', servers: 7),
    AstralCountry(code: 'ZA', name: 'South Africa', servers: 6),
    AstralCountry(code: 'AE', name: 'United Arab Emirates', servers: 8),
    AstralCountry(code: 'NZ', name: 'New Zealand', servers: 5),
    AstralCountry(code: 'GR', name: 'Greece', servers: 6),
    AstralCountry(code: 'HR', name: 'Croatia', servers: 5),
    AstralCountry(code: 'IL', name: 'Israel', servers: 6),
    AstralCountry(code: 'CL', name: 'Chile', servers: 5),
  ];

  static String regionLabel(String code, List<AstralCountry> list) {
    final cc = code.trim().toUpperCase();
    if (cc.isEmpty) return 'Auto (Best Country)';
    for (final c in list) {
      if (c.code == cc) return '${c.name} (${c.code})';
    }
    return '${countryName(cc.toLowerCase())} ($cc)';
  }

  /// Loads cached Astral Core countries immediately, falling back to [fallbackCountries].
  static Future<List<AstralCountry>> loadCachedCountries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map>()
              .map((m) => AstralCountry.fromJson(Map<String, dynamic>.from(m)))
              .where((c) => c.code.length == 2)
              .toList();
          if (parsed.isNotEmpty) return parsed;
        }
      }
    } catch (_) {}
    return fallbackCountries;
  }

  /// Fetches the live Astral Core country directory from the OryvexVPN mirror (GitHub + jsDelivr).
  static Future<List<AstralCountry>> fetchLiveCountries({int? socksPort}) async {
    const urls = <(String, String)>[
      ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/astral-countries.json'),
      ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/mirror/astral-countries.json'),
      ('oryvex.top', '/mirror/astral-countries.json'),
    ];
    for (final target in urls) {
      try {
        final reply = await HttpsGet.fetch(
          target.$1,
          target.$2,
          socksPort: socksPort,
          timeout: const Duration(seconds: 8),
        );
        if (reply.statusCode >= 200 && reply.statusCode < 300) {
          final decoded = jsonDecode(reply.body);
          final list = decoded is Map ? decoded['countries'] : decoded;
          if (list is List) {
            final parsed = list
                .whereType<Map>()
                .map((m) => AstralCountry.fromJson(Map<String, dynamic>.from(m)))
                .where((c) => c.code.length == 2)
                .toList();
            if (parsed.isNotEmpty) {
              try {
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString(_cacheKey, jsonEncode(parsed.map((e) => e.toJson()).toList()));
              } catch (_) {}
              return parsed;
            }
          }
        }
      } catch (_) {}
    }
    return loadCachedCountries();
  }
}
