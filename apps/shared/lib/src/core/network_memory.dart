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
  static const _failureCooldownMs = 30 * 60 * 1000; // 30 minutes

  static final RegExp _virtualInterfaceRe = RegExp(
    r'(oryvextun|wintun|sing-?box|wireguard|utun|tailscale|zerotier|openvpn|nordlynx|mullvad|cloudflarewarp|vethernet|hyper-v|vmware|virtualbox|vbox|docker|wsl|loopback|teredo|isatap|npcap|(^|[\s_\-\.])(tun|tap|wg)\d*($|[\s_\-\.]))',
    caseSensitive: false,
  );

  // In-memory per-network failure tracking: networkKey -> { protocol -> (count, lastFailMs) }
  static final Map<String, Map<String, ({int count, int lastMs})>> _recentFailures =
      <String, Map<String, ({int count, int lastMs})>>{};

  /// Returns true when [name] belongs to a virtual/TUN/VPN adapter that must be
  /// ignored when detecting LAN/network switches.
  static bool isVirtualInterfaceName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    return _virtualInterfaceRe.hasMatch(trimmed);
  }

  /// Returns true when [ip] belongs to a loopback, link-local, or virtual TUN subnet
  /// (such as OryvexTUN `172.19.0.*` or FakeDNS `198.18.*`/`198.19.*`).
  static bool isIgnoredNetworkIp(String ip) {
    final trimmed = ip.trim();
    if (trimmed.isEmpty) return true;
    return trimmed.startsWith('127.') ||
        trimmed.startsWith('169.254.') ||
        trimmed.startsWith('172.19.0.') ||
        trimmed.startsWith('198.18.') ||
        trimmed.startsWith('198.19.') ||
        trimmed.startsWith('0.');
  }

  static bool _isPrivateLanIpv4(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return false;
    final a = int.tryParse(parts[0]) ?? -1;
    final b = int.tryParse(parts[1]) ?? -1;
    if (a == 192 && b == 168) return true;
    if (a == 10) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    return false;
  }

  /// Selects a stable `lan:a.b.c` key from enumerated IPv4 interfaces, strictly
  /// excluding virtual/TUN adapters and virtual subnets so bringing up `OryvexTUN`
  /// never triggers a false network-change event.
  static String? selectLanKeyFromInterfaces(
    Iterable<({String name, List<String> ipv4s})> interfaces,
  ) {
    final lanCandidates = <String>[];
    final otherCandidates = <String>[];

    for (final iface in interfaces) {
      if (isVirtualInterfaceName(iface.name)) continue;
      for (final rawIp in iface.ipv4s) {
        final ip = rawIp.trim();
        if (isIgnoredNetworkIp(ip)) continue;
        final parts = ip.split('.');
        if (parts.length != 4) continue;
        final key = 'lan:${parts[0]}.${parts[1]}.${parts[2]}';
        if (_isPrivateLanIpv4(ip)) {
          if (!lanCandidates.contains(key)) lanCandidates.add(key);
        } else {
          if (!otherCandidates.contains(key)) otherCandidates.add(key);
        }
      }
    }

    if (lanCandidates.isNotEmpty) {
      lanCandidates.sort();
      return lanCandidates.first;
    }
    if (otherCandidates.isNotEmpty) {
      otherCandidates.sort();
      return otherCandidates.first;
    }
    return null;
  }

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

    // Fallback: use the physical local LAN /24 subnet (e.g., "lan:192.168.1"),
    // filtering out OryvexTUN and all other virtual/TUN interfaces.
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      return selectLanKeyFromInterfaces(
        ifaces.map(
          (iface) => (
            name: iface.name,
            ipv4s: iface.addresses.map((a) => a.address).toList(),
          ),
        ),
      );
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
      _recentFailures[key]?.remove(protocol);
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

  /// Records that [protocol] failed or stalled on the current network so Auto
  /// demotes it behind healthier routes for the next 30 minutes.
  static Future<void> recordFailure({required String protocol}) async {
    if (protocol.isEmpty || protocol == 'auto') return;
    final key = await detectCurrentNetworkKey();
    if (key == null || key.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final perNet = _recentFailures.putIfAbsent(
      key,
      () => <String, ({int count, int lastMs})>{},
    );
    final prev = perNet[protocol];
    final freshCount = (prev != null && (now - prev.lastMs) < _failureCooldownMs)
        ? prev.count + 1
        : 1;
    perNet[protocol] = (count: freshCount, lastMs: now);

    // If the remembered top route failed twice on this network, clear it so
    // Auto does not keep retrying a newly blocked route first.
    if (freshCount >= 2) {
      try {
        final map = await loadAll();
        if (map[key]?.protocol == protocol) {
          map.remove(key);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _prefsKey,
            jsonEncode(<String, dynamic>{for (final e in map.entries) e.key: e.value.toJson()}),
          );
        }
      } catch (_) {}
    }
  }

  /// Returns protocols that recently failed on the current network (within 30 min).
  static Future<Set<String>> demotedProtocolsForCurrentNetwork() async {
    final key = await detectCurrentNetworkKey();
    if (key == null) return const <String>{};
    final perNet = _recentFailures[key];
    if (perNet == null || perNet.isEmpty) return const <String>{};
    final now = DateTime.now().millisecondsSinceEpoch;
    perNet.removeWhere((_, v) => (now - v.lastMs) >= _failureCooldownMs);
    return Set<String>.of(perNet.keys);
  }

  /// Returns the remembered protocol hint for the current network, if any.
  static Future<NetworkRouteHint?> hintForCurrentNetwork() async {
    final key = await detectCurrentNetworkKey();
    if (key == null) return null;
    final map = await loadAll();
    final hint = map[key];
    if (hint == null) return null;
    final demoted = await demotedProtocolsForCurrentNetwork();
    if (demoted.contains(hint.protocol)) return null;
    return hint;
  }
}
