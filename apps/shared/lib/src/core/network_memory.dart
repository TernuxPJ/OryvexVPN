import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which OryvexVPN protocol worked best on each Wi-Fi / network,
/// so Auto mode can try the proven-working route first on familiar networks.
class NetworkRouteHint {
  const NetworkRouteHint({
    required this.networkKey,
    required this.protocol,
    required this.lastPingMs,
    required this.updatedAtMs,
  });

  final String networkKey;
  final String protocol;
  final int? lastPingMs;
  final int updatedAtMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'networkKey': networkKey,
        'protocol': protocol,
        'lastPingMs': lastPingMs,
        'updatedAtMs': updatedAtMs,
      };

  static NetworkRouteHint? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['networkKey'];
    final proto = raw['protocol'];
    final updated = raw['updatedAtMs'];
    if (key is! String || key.isEmpty || proto is! String || proto.isEmpty) return null;
    final ping = raw['lastPingMs'];
    return NetworkRouteHint(
      networkKey: key,
      protocol: proto,
      lastPingMs: ping is int ? ping : null,
      updatedAtMs: updated is int ? updated : 0,
    );
  }
}

class NetworkMemory {
  NetworkMemory._();

  static const _prefsKey = 'oryvexcore.network_memory.v1';
  static const _maxEntries = 32;

  /// Detects a stable identifier for the current local network (Wi-Fi SSID on Windows,
  /// or local subnet fallback) without sending any external requests.
  static Future<String?> detectCurrentNetworkKey() async {
    if (Platform.isWindows) {
      try {
        final res = await Process.run(
          'netsh',
          const <String>['wlan', 'show', 'interfaces'],
          runInShell: false,
        ).timeout(const Duration(seconds: 3));
        if (res.exitCode == 0) {
          final out = res.stdout?.toString() ?? '';
          final ssidMatch = RegExp(r'^\s*SSID\s*:\s*(.+)$', multiLine: true).firstMatch(out);
          final ssid = ssidMatch?.group(1)?.trim() ?? '';
          if (ssid.isNotEmpty) {
            return 'wifi:$ssid';
          }
        }
      } catch (_) {}
    }

    // Fallback: use the local LAN /24 subnet (e.g., "lan:192.168.1")
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('169.254.') || ip.startsWith('127.')) continue;
          final parts = ip.split('.');
          if (parts.length == 4) {
            return 'lan:${parts[0]}.${parts[1]}.${parts[2]}';
          }
        }
      }
    } catch (_) {}

    return null;
  }

  /// Loads all saved network hints from SharedPreferences.
  static Future<Map<String, NetworkRouteHint>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return <String, NetworkRouteHint>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, NetworkRouteHint>{};
      final out = <String, NetworkRouteHint>{};
      for (final e in decoded.entries) {
        final hint = NetworkRouteHint.fromJson(e.value);
        if (hint != null) out[hint.networkKey] = hint;
      }
      return out;
    } catch (_) {
      return <String, NetworkRouteHint>{};
    }
  }

  /// Records that [protocol] connected cleanly on the current network.
  static Future<void> recordSuccess({
    required String protocol,
    int? pingMs,
  }) async {
    final key = await detectCurrentNetworkKey();
    if (key == null || key.isEmpty) return;
    try {
      final map = await loadAll();
      map[key] = NetworkRouteHint(
        networkKey: key,
        protocol: protocol,
        lastPingMs: pingMs,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      // Cap total stored networks by keeping the most recently used entries.
      if (map.length > _maxEntries) {
        final sorted = map.values.toList()
          ..sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
        map
          ..clear()
          ..addEntries(sorted.take(_maxEntries).map((h) => MapEntry(h.networkKey, h)));
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode(<String, dynamic>{for (final e in map.entries) e.key: e.value.toJson()}),
      );
    } catch (_) {}
  }

  /// Returns the remembered protocol hint for the current network, if any.
  static Future<NetworkRouteHint?> hintForCurrentNetwork() async {
    final key = await detectCurrentNetworkKey();
    if (key == null) return null;
    final map = await loadAll();
    return map[key];
  }
}
