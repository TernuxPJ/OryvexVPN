import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'network_config_service.dart';

/// Category of a Direct/DNS resolver (ported from Blackdey GameDns).
enum DnsCategory {
  gamingIr('Gaming (IR)'),
  bypassIr('Anti-Sanction (IR)'),
  publicGlobal('Public'),
  user('Custom');

  const DnsCategory(this.label);
  final String label;
}

/// A single DNS resolver entry.
class DnsServerEntry {
  const DnsServerEntry({
    required this.ip,
    required this.name,
    required this.category,
  });

  final String ip;
  final String name;
  final DnsCategory category;
}

/// Result of racing one resolver across the configured test domains.
class DnsRaceResult {
  const DnsRaceResult({
    required this.server,
    required this.samplesMs,
  });

  final DnsServerEntry server;
  final List<int?> samplesMs;

  List<int> get ok => samplesMs.whereType<int>().toList(growable: false);

  double get successRate => samplesMs.isEmpty ? 0.0 : ok.length / samplesMs.length;

  int? get medianMs {
    final sorted = ok..sort();
    if (sorted.isEmpty) return null;
    return sorted[(sorted.length - 1) ~/ 2];
  }

  /// Lower is better; dropped answers incur a heavy penalty.
  double get cost {
    final med = medianMs;
    if (med == null) return double.infinity;
    return med + (1.0 - successRate) * 1000.0;
  }
}

/// Built-in public Direct/DNS resolvers, wire-format DNS A-record builder/validator,
/// and live UDP port-53 race engine (ported from Blackdey GameDns & DirectDnsSelector).
class DirectDnsEngine {
  DirectDnsEngine._();

  static const String defaultUnfilteredDns = 'https://1.1.1.1/dns-query';
  static const String defaultDomesticDns = 'localhost';
  static const String variantA = 'A';
  static const String variantB = 'B';
  static const String helloLengthsA = '6,98,1';
  static const String helloLengthsB = '1,103,1';

  static const List<DnsServerEntry> defaults = <DnsServerEntry>[
    DnsServerEntry(ip: '10.202.10.10', name: 'Radar Game', category: DnsCategory.gamingIr),
    DnsServerEntry(ip: '10.202.10.11', name: 'Radar Game 2', category: DnsCategory.gamingIr),
    DnsServerEntry(ip: '78.157.42.100', name: 'Electro', category: DnsCategory.gamingIr),
    DnsServerEntry(ip: '78.157.42.101', name: 'Electro 2', category: DnsCategory.gamingIr),
    DnsServerEntry(ip: '178.22.122.100', name: 'Shecan', category: DnsCategory.bypassIr),
    DnsServerEntry(ip: '185.51.200.2', name: 'Shecan 2', category: DnsCategory.bypassIr),
    DnsServerEntry(ip: '10.202.10.202', name: '403.online', category: DnsCategory.bypassIr),
    DnsServerEntry(ip: '10.202.10.102', name: '403.online 2', category: DnsCategory.bypassIr),
    DnsServerEntry(ip: '185.55.226.26', name: 'Begzar', category: DnsCategory.bypassIr),
    DnsServerEntry(ip: '185.55.225.25', name: 'Begzar 2', category: DnsCategory.bypassIr),
    DnsServerEntry(ip: '1.1.1.1', name: 'Cloudflare', category: DnsCategory.publicGlobal),
    DnsServerEntry(ip: '8.8.8.8', name: 'Google', category: DnsCategory.publicGlobal),
    DnsServerEntry(ip: '9.9.9.9', name: 'Quad9', category: DnsCategory.publicGlobal),
  ];

  /// Returns DNS presets from mirror when available, falling back to built-in [defaults].
  static List<DnsServerEntry> effectiveDefaults() {
    final remote = NetworkConfigService.current.antiSanctionDns;
    if (remote.isEmpty) return defaults;
    return remote.map((r) {
      final cat = switch (r.category) {
        'gamingIr' => DnsCategory.gamingIr,
        'bypassIr' => DnsCategory.bypassIr,
        _ => DnsCategory.publicGlobal,
      };
      return DnsServerEntry(ip: r.ip, name: r.name, category: cat);
    }).toList(growable: false);
  }

  static const List<String> defaultDomains = <String>[
    'api.steampowered.com',
    'epicgames.com',
    'pubgmobile.com',
    'callofduty.com',
    'ea.com',
  ];

  static const Map<String, String> unfilteredDohPresets = <String, String>{
    'https://1.1.1.1/dns-query': 'Cloudflare (1.1.1.1)',
    'https://8.8.8.8/dns-query': 'Google (8.8.8.8)',
    'https://9.9.9.9/dns-query': 'Quad9 (9.9.9.9)',
    'https://sky.rethinkdns.com/dns-query': 'ReThinkDNS Sky',
    'https://max.rethinkdns.com/dns-query': 'ReThinkDNS Max',
  };

  static const Map<String, String> scanModes = <String, String>{
    'turbo': 'Turbo',
    'balanced': 'Balanced',
    'thorough': 'Deep',
  };

  static const Map<String, String> fragmentVariants = <String, String>{
    'A': 'Variant A (6,98,1)',
    'B': 'Variant B (1,103,1)',
  };

  static bool isIpv4(String value) {
    final parts = value.trim().split('.');
    if (parts.length != 4) return false;
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null || n < 0 || n > 255) return false;
    }
    return true;
  }

  /// Parses user-entered lines of "1.2.3.4 Name" or "1.2.3.4" (up to 64 unique IPs).
  static List<DnsServerEntry> parseUserList(String text) {
    final out = <DnsServerEntry>[];
    final seen = <String>{};
    for (final rawLine in text.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final parts = trimmed.split(RegExp(r'\s+'));
      final ip = parts.first;
      if (!isIpv4(ip) || !seen.add(ip)) continue;
      final name = parts.length > 1 ? parts.sublist(1).join(' ').trim() : ip;
      out.add(DnsServerEntry(
        ip: ip,
        name: name.isEmpty ? ip : (name.length > 40 ? name.substring(0, 40) : name),
        category: DnsCategory.user,
      ));
      if (out.length >= 64) break;
    }
    return out;
  }

  static List<DnsServerEntry> activeServers({
    required String userList,
    required List<String> disabledDefaults,
  }) {
    final disabled = disabledDefaults.toSet();
    final seen = <String>{};
    final out = <DnsServerEntry>[];
    for (final s in defaults) {
      if (!disabled.contains(s.ip) && seen.add(s.ip)) out.add(s);
    }
    for (final s in parseUserList(userList)) {
      if (seen.add(s.ip)) out.add(s);
    }
    return out;
  }

  static List<String> parseDomains(String raw) {
    final seen = <String>{};
    final out = <String>[];
    final valid = RegExp(r'^[a-z0-9.-]+$');
    for (final line in raw.split(RegExp(r'[\r\n,]+'))) {
      final d = line.trim().toLowerCase();
      if (d.contains('.') && valid.hasMatch(d) && seen.add(d)) {
        out.add(d);
        if (out.length >= 6) break;
      }
    }
    return out.isEmpty ? List<String>.of(defaultDomains) : out;
  }

  static String cleanRangeList(String raw, String fallback) {
    final parts = raw
        .split(RegExp(r'[,;\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final re = RegExp(r'^\d{1,5}(-\d{1,5})?$');
    if (parts.isEmpty || !parts.every(re.hasMatch)) return fallback;
    return parts.join(',');
  }

  static String nameForIp(String ip, {String userList = ''}) {
    for (final s in defaults) {
      if (s.ip == ip) return s.name;
    }
    for (final s in parseUserList(userList)) {
      if (s.ip == ip) return s.name;
    }
    return ip;
  }

  /// Builds a standard RFC 1035 DNS A-record query wire packet.
  static Uint8List buildQuery(int id, String domain) {
    final labels = domain
        .trim()
        .replaceAll(RegExp(r'^\.+|\.+$'), '')
        .split('.')
        .where((l) => l.isNotEmpty)
        .toList();
    final size = 12 + labels.fold<int>(0, (sum, l) => sum + l.length + 1) + 1 + 4;
    final buf = ByteData(size);
    buf.setUint16(0, id & 0xFFFF);
    buf.setUint16(2, 0x0100); // RD=1
    buf.setUint16(4, 1); // QDCOUNT=1
    var offset = 12;
    final bytes = buf.buffer.asUint8List();
    for (final label in labels) {
      bytes[offset++] = label.length;
      for (final code in label.codeUnits) {
        bytes[offset++] = code & 0x7F;
      }
    }
    bytes[offset++] = 0;
    buf.setUint16(offset, 1); // QTYPE=A
    buf.setUint16(offset + 2, 1); // QCLASS=IN
    return bytes;
  }

  /// Checks whether [bytes] is a valid DNS response for [id] with RCODE=0 and >=1 answer.
  static bool isValidAnswer(Uint8List bytes, int id) {
    if (bytes.length < 12) return false;
    final rid = (bytes[0] << 8) | bytes[1];
    final qr = (bytes[2] & 0x80) != 0;
    final rcode = bytes[3] & 0x0F;
    final ancount = (bytes[6] << 8) | bytes[7];
    return rid == (id & 0xFFFF) && qr && rcode == 0 && ancount > 0;
  }

  static final math.Random _rng = math.Random();

  /// Sends one UDP port-53 DNS A-query directly to [ip] and returns RTT in ms, or null.
  static Future<int?> probeOnce(
    String ip,
    String domain, {
    Duration timeout = const Duration(milliseconds: 1500),
  }) async {
    RawDatagramSocket? socket;
    try {
      final target = InternetAddress(ip);
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final id = 1 + _rng.nextInt(0xFFFE);
      final packet = buildQuery(id, domain);
      final completer = Completer<int?>();
      final sw = Stopwatch()..start();

      final sub = socket.listen(
        (event) {
          if (event == RawSocketEvent.read && !completer.isCompleted) {
            final dg = socket?.receive();
            if (dg != null && isValidAnswer(dg.data, id)) {
              completer.complete(math.max(1, sw.elapsedMilliseconds));
            }
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(null);
        },
      );

      socket.send(packet, target, 53);
      final res = await completer.future.timeout(timeout, onTimeout: () => null);
      await sub.cancel();
      return res;
    } catch (_) {
      return null;
    } finally {
      socket?.close();
    }
  }

  /// Races all [servers] against [domains] concurrently (up to 6 at a time) and returns ranked results.
  static Future<List<DnsRaceResult>> race({
    required List<DnsServerEntry> servers,
    required List<String> domains,
    Duration timeout = const Duration(milliseconds: 1500),
    void Function(DnsRaceResult result)? onEach,
  }) async {
    final testDomains = domains.take(5).toList(growable: false);
    final results = <DnsRaceResult>[];
    const batchSize = 6;
    for (var i = 0; i < servers.length; i += batchSize) {
      final chunk = servers.sublist(i, math.min(i + batchSize, servers.length));
      final batchResults = await Future.wait(chunk.map((server) async {
        final samples = <int?>[];
        for (final domain in testDomains) {
          samples.add(await probeOnce(server.ip, domain, timeout: timeout));
        }
        final r = DnsRaceResult(server: server, samplesMs: samples);
        onEach?.call(r);
        return r;
      }));
      results.addAll(batchResults);
    }
    results.sort((a, b) => a.cost.compareTo(b.cost));
    return results;
  }

  /// Returns only resolvers that answered at least once, sorted fastest first.
  static List<DnsRaceResult> rank(List<DnsRaceResult> results) =>
      results.where((r) => r.ok.isNotEmpty).toList()..sort((a, b) => a.cost.compareTo(b.cost));
}
