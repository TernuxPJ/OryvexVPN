import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'settings.dart';

typedef _IsUserAnAdminN = Int32 Function();
typedef _IsUserAnAdminD = int Function();

typedef _ShellExecuteWN = IntPtr Function(
  IntPtr hwnd,
  Pointer<Utf16> lpOperation,
  Pointer<Utf16> lpFile,
  Pointer<Utf16> lpParameters,
  Pointer<Utf16> lpDirectory,
  Int32 nShowCmd,
);
typedef _ShellExecuteWD = int Function(
  int hwnd,
  Pointer<Utf16> lpOperation,
  Pointer<Utf16> lpFile,
  Pointer<Utf16> lpParameters,
  Pointer<Utf16> lpDirectory,
  int nShowCmd,
);

/// Active physical Windows network interface and default IPv4 gateway detected
/// before `sing-box` installs Wintun default routes.
class WindowsPhysicalRoute {
  const WindowsPhysicalRoute({
    required this.interfaceName,
    required this.gatewayIp,
    this.interfaceIndex,
    this.localIp,
    this.metric,
  });

  final String interfaceName;
  final String gatewayIp;
  final int? interfaceIndex;
  final String? localIp;
  final int? metric;

  @override
  String toString() =>
      'WindowsPhysicalRoute(if=$interfaceName${interfaceIndex != null ? ' #$interfaceIndex' : ''}, gw=$gatewayIp)';
}

/// Windows Full-System TUN engine using sing-box + Wintun (v2rayN-grade TUN architecture).
///
/// Wraps ANY OryvexVPN local SOCKS5 port (`127.0.0.1:<socksPort>`) in a whole-system Wintun
/// adapter (`OryvexTUN`) with:
/// - Pre-flight physical NIC + gateway detection (`default_interface` + `direct.bind_interface`)
/// - Kernel-level `/32` bypass routes via the physical gateway for active VPN core remote IPs
///   (dynamically updated when gateways rotate, e.g. Fox or MASQUE/WireGuard, so already-open
///   UDP/QUIC/WireGuard sockets are never hijacked or re-NAT'd through `OryvexTUN`)
/// - `route_exclude_address` covering all private/local/multicast subnets + active bypass IPs
/// - `stack: mixed` (native kernel TCP + gVisor UDP, configurable to system/gvisor)
/// - `mtu: 1500` default (configurable to 1400 / 1500 / 9000) & `strict_route: false` default
/// - `process_name` bypass for every OryvexVPN core binary
/// - `hijack-dns` forwarding DNS over SOCKS5 TCP (`1.1.1.1:53`) so DNS works even on
///   TCP-only SOCKS5 backends without UDP ASSOCIATE.
class WinTun {
  static const String interfaceName = 'OryvexTUN';
  static const String tunIpv4Cidr = '172.19.0.1/30';
  static const String tunIpv6Cidr = 'fdfe:dcba:9876::1/126';

  static const List<String> defaultRouteExcludeAddresses = <String>[
    '127.0.0.0/8',
    '10.0.0.0/8',
    '172.16.0.0/12',
    '192.168.0.0/16',
    '169.254.0.0/16',
    '224.0.0.0/4',
    '255.255.255.255/32',
  ];

  static const List<String> defaultIpv6RouteExcludeAddresses = <String>[
    '::1/128',
    'fc00::/7',
    'fe80::/10',
    'ff00::/8',
  ];

  static const List<String> coreBypassProcesses = <String>[
    'OryvexVPN.exe',
    'oryvexvpn.exe',
    'oryvexcore.exe',
    'oryvex-core.exe',
    'xray.exe',
    'oryvex-bypass.exe',
    'oryvex-astral.exe',
    'oryvex-aether.exe',
    'oryvex-snispoof.exe',
    'astral_core.exe',
    'psiphon-tunnel-core.exe',
    'fox-core.exe',
    'tor.exe',
    'lyrebird.exe',
    'obfs4proxy.exe',
    'snowflake-client.exe',
    'webtunnel-client.exe',
    'sing-box.exe',
  ];

  static const Set<String> _publicDnsIps = <String>{
    '1.1.1.1',
    '1.0.0.1',
    '8.8.8.8',
    '8.8.4.4',
    '9.9.9.9',
  };

  static final RegExp _virtualIfNameRe = RegExp(
    r'(oryvextun|wintun|sing-?box|wireguard|utun|tailscale|zerotier|openvpn|nordlynx|mullvad|cloudflarewarp|teredo|isatap|loopback|(^|[\s_\-\.])(tun|tap|wg)\d*($|[\s_\-\.]))',
    caseSensitive: false,
  );

  static final RegExp _ipPortRe = RegExp(r'\b(\d{1,3}(?:\.\d{1,3}){3}):(\d{1,5})\b');
  static final RegExp _keywordIpRe = RegExp(
    r'\b(?:gateway|endpoint|server|peer|host|target|upstream|google\s+ip|via)\s*(?:=|:)?\s*(\d{1,3}(?:\.\d{1,3}){3})\b',
    caseSensitive: false,
  );

  static DynamicLibrary? _shell32;
  static DynamicLibrary get _shell => _shell32 ??= DynamicLibrary.open('shell32.dll');

  Process? _proc;
  StreamSubscription<String>? _outSub;
  StreamSubscription<String>? _errSub;
  int _activeRun = 0;
  WindowsPhysicalRoute? _physicalRoute;
  final Set<String> _addedBypassHosts = <String>{};

  bool get isRunning => _proc != null;
  WindowsPhysicalRoute? get physicalRoute => _physicalRoute;
  Set<String> get activeBypassHosts => Set<String>.unmodifiable(_addedBypassHosts);

  /// Returns true when the current Windows process has Administrator privileges.
  static bool isAdmin() {
    if (!Platform.isWindows) return false;
    try {
      final fn = _shell.lookupFunction<_IsUserAnAdminN, _IsUserAnAdminD>('IsUserAnAdmin');
      return fn() != 0;
    } catch (_) {
      return false;
    }
  }

  /// Relaunches OryvexVPN with Windows UAC elevation (`runas`). Returns true if UAC was accepted.
  static bool relaunchAsAdmin({String arguments = '--relaunch-elevated'}) {
    if (!Platform.isWindows) return false;
    final op = 'runas'.toNativeUtf16();
    final exe = Platform.resolvedExecutable.toNativeUtf16();
    final params = arguments.toNativeUtf16();
    final dir = File(Platform.resolvedExecutable).parent.path.toNativeUtf16();
    try {
      final fn = _shell.lookupFunction<_ShellExecuteWN, _ShellExecuteWD>('ShellExecuteW');
      final rc = fn(0, op, exe, params, dir, 1 /* SW_SHOWNORMAL */);
      return rc > 32;
    } catch (_) {
      return false;
    } finally {
      calloc.free(op);
      calloc.free(exe);
      calloc.free(params);
      calloc.free(dir);
    }
  }

  static String singBoxPath(String coreDir) => '$coreDir\\sing-box.exe';
  static String wintunDllPath(String coreDir) => '$coreDir\\wintun.dll';

  static bool isEngineInstalled(String coreDir) {
    if (!Platform.isWindows) return false;
    return File(singBoxPath(coreDir)).existsSync() && File(wintunDllPath(coreDir)).existsSync();
  }

  /// Returns true when [name] looks like a virtual/TUN/VPN adapter rather than a physical NIC.
  static bool isVirtualInterfaceName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    return _virtualIfNameRe.hasMatch(trimmed);
  }

  /// Returns true when [rawIp] is a valid routable public IPv4 address suitable for a `/32`
  /// kernel bypass route (excludes loopback, RFC1918 private, link-local, benchmarking/TUN,
  /// multicast, unspecified, broadcast, and well-known public DNS resolvers).
  static bool isBypassablePublicIpv4(String rawIp) {
    final ip = rawIp.trim();
    final parts = ip.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final p in parts) {
      final v = int.tryParse(p);
      if (v == null || v < 0 || v > 255) return false;
      octets.add(v);
    }
    final a = octets[0];
    final b = octets[1];
    if (a == 0 || a == 10 || a == 127 || a >= 224) return false;
    if (a == 100 && b >= 64 && b <= 127) return false; // CGNAT / Tailscale
    if (a == 169 && b == 254) return false; // APIPA link-local
    if (a == 172 && b >= 16 && b <= 31) return false; // RFC1918 + OryvexTUN 172.19.0.0/30
    if (a == 192 && b == 168) return false; // RFC1918
    if (a == 198 && (b == 18 || b == 19)) return false; // FakeDNS / benchmark
    if (_publicDnsIps.contains(ip)) return false;
    return true;
  }

  /// Extracts routable public IPv4 upstream gateway/endpoint addresses mentioned in a log line.
  static List<String> extractRemoteIpv4sFromLine(String line) {
    if (line.isEmpty) return const <String>[];
    final found = <String>{};
    for (final m in _ipPortRe.allMatches(line)) {
      final ip = m.group(1) ?? '';
      final port = int.tryParse(m.group(2) ?? '') ?? 0;
      if (port > 0 && port <= 65535 && isBypassablePublicIpv4(ip)) {
        found.add(ip);
      }
    }
    for (final m in _keywordIpRe.allMatches(line)) {
      final ip = m.group(1) ?? '';
      if (isBypassablePublicIpv4(ip)) {
        found.add(ip);
      }
    }
    return found.toList();
  }

  /// Parses JSON output from PowerShell's `Get-NetRoute` + `Get-NetIPInterface` query.
  static WindowsPhysicalRoute? parsePhysicalRouteJson(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      final items = decoded is List ? decoded : <dynamic>[decoded];
      WindowsPhysicalRoute? best;
      var bestScore = 1 << 30;
      for (final item in items) {
        if (item is! Map) continue;
        final alias = (item['InterfaceAlias']?.toString() ?? '').trim();
        final nextHop = (item['NextHop']?.toString() ?? '').trim();
        if (alias.isEmpty || isVirtualInterfaceName(alias)) continue;
        if (nextHop.isEmpty || nextHop == '0.0.0.0' || nextHop.startsWith('172.19.0.') || nextHop.startsWith('169.254.')) {
          continue;
        }
        if (InternetAddress.tryParse(nextHop)?.type != InternetAddressType.IPv4) continue;
        final ifIndex = item['InterfaceIndex'] is int
            ? item['InterfaceIndex'] as int
            : int.tryParse('${item['InterfaceIndex'] ?? ''}');
        final routeMetric = item['RouteMetric'] is int
            ? item['RouteMetric'] as int
            : int.tryParse('${item['RouteMetric'] ?? ''}') ?? 100;
        final ifMetric = item['InterfaceMetric'] is int
            ? item['InterfaceMetric'] as int
            : int.tryParse('${item['InterfaceMetric'] ?? ''}') ?? 0;
        final score = routeMetric + ifMetric;
        if (score < bestScore) {
          bestScore = score;
          best = WindowsPhysicalRoute(
            interfaceName: alias,
            gatewayIp: nextHop,
            interfaceIndex: ifIndex,
            localIp: (item['LocalIp']?.toString() ?? '').trim().isEmpty
                ? null
                : item['LocalIp'].toString().trim(),
            metric: score,
          );
        }
      }
      return best;
    } catch (_) {
      return null;
    }
  }

  /// Parses `route print -4` output to extract the best non-virtual default IPv4 gateway.
  static WindowsPhysicalRoute? parseRoutePrintOutput(
    String raw, {
    Map<String, ({int index, String name})> ipToInterface = const <String, ({int index, String name})>{},
  }) {
    if (raw.isEmpty) return null;
    final rowRe = RegExp(
      r'^\s*0\.0\.0\.0\s+0\.0\.0\.0\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d{1,3}(?:\.\d{1,3}){3})\s+(\d+)\s*$',
    );
    WindowsPhysicalRoute? best;
    var bestMetric = 1 << 30;
    for (final line in const LineSplitter().convert(raw)) {
      final m = rowRe.firstMatch(line);
      if (m == null) continue;
      final gw = m.group(1)!;
      final localIp = m.group(2)!;
      final metric = int.tryParse(m.group(3)!) ?? 9999;
      if (gw == '0.0.0.0' || gw.startsWith('172.19.0.') || gw.startsWith('169.254.')) continue;
      if (localIp.startsWith('172.19.0.') || localIp.startsWith('198.18.') || localIp.startsWith('169.254.')) {
        continue;
      }
      final mapped = ipToInterface[localIp];
      if (mapped != null && isVirtualInterfaceName(mapped.name)) continue;
      if (metric < bestMetric) {
        bestMetric = metric;
        best = WindowsPhysicalRoute(
          interfaceName: mapped?.name ?? '',
          gatewayIp: gw,
          interfaceIndex: mapped?.index,
          localIp: localIp,
          metric: metric,
        );
      }
    }
    return best;
  }

  /// Parses `netstat -ano` output and returns all routable public IPv4 remote endpoints
  /// currently used by any process in [targetPids].
  static List<String> parseNetstatRemoteIpv4s(String raw, Set<int> targetPids) {
    if (raw.isEmpty || targetPids.isEmpty) return const <String>[];
    final found = <String>{};
    for (final line in const LineSplitter().convert(raw)) {
      final cols = line.trim().split(RegExp(r'\s+'));
      if (cols.length < 4) continue;
      final proto = cols[0].toUpperCase();
      if (proto != 'TCP' && proto != 'UDP') continue;
      final pid = int.tryParse(cols.last);
      if (pid == null || !targetPids.contains(pid)) continue;
      final foreign = cols[2];
      final colon = foreign.lastIndexOf(':');
      if (colon <= 0) continue;
      final ip = foreign.substring(0, colon);
      if (isBypassablePublicIpv4(ip)) {
        found.add(ip);
      }
    }
    return found.toList();
  }

  /// Detects the active physical Windows network interface & default gateway BEFORE
  /// launching `sing-box` so `default_interface` and `/32` bypass routes are pinned cleanly.
  static Future<WindowsPhysicalRoute?> detectPhysicalRoute() async {
    if (!Platform.isWindows) return null;
    try {
      const psScript = r'''
$routes = Get-NetRoute -AddressFamily IPv4 -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
  Where-Object { $_.NextHop -and $_.NextHop -ne '0.0.0.0' } |
  ForEach-Object {
    $iface = Get-NetIPInterface -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
    $ip = Get-NetIPAddress -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
    [PSCustomObject]@{
      InterfaceAlias = $_.InterfaceAlias
      InterfaceIndex = [int]$_.InterfaceIndex
      NextHop = $_.NextHop
      RouteMetric = [int]$_.RouteMetric
      InterfaceMetric = if ($iface) { [int]$iface.InterfaceMetric } else { 0 }
      LocalIp = if ($ip) { $ip.IPAddress } else { '' }
    }
  }
if ($routes) { $routes | ConvertTo-Json -Compress }
''';
      final res = await Process.run(
        'powershell',
        <String>['-NoProfile', '-NonInteractive', '-Command', psScript],
        runInShell: false,
      ).timeout(const Duration(seconds: 4));
      if (res.exitCode == 0) {
        final parsed = parsePhysicalRouteJson(res.stdout?.toString() ?? '');
        if (parsed != null) return parsed;
      }
    } catch (_) {}

    // Fallback: route print -4
    try {
      final res = await Process.run(
        'route',
        const <String>['print', '-4'],
        runInShell: false,
      ).timeout(const Duration(seconds: 3));
      if (res.exitCode == 0) {
        return parseRoutePrintOutput(res.stdout?.toString() ?? '');
      }
    } catch (_) {}

    return null;
  }

  /// Discovers currently active public IPv4 remote endpoints owned by [pids] and/or
  /// running OryvexVPN core binaries on Windows via `tasklist` + `netstat -ano`.
  static Future<List<String>> discoverProcessRemoteIpv4s({
    List<int> pids = const <int>[],
    bool includeCoreProcesses = true,
  }) async {
    if (!Platform.isWindows) return const <String>[];
    final targetPids = <int>{...pids.where((p) => p > 0)};

    if (includeCoreProcesses) {
      try {
        final tl = await Process.run(
          'tasklist',
          const <String>['/FO', 'CSV', '/NH'],
          runInShell: false,
        ).timeout(const Duration(seconds: 3));
        if (tl.exitCode == 0) {
          final allowedNames = coreBypassProcesses
              .map((n) => n.toLowerCase())
              .where((n) => n != 'sing-box.exe' && n != 'oryvexvpn.exe')
              .toSet();
          for (final line in const LineSplitter().convert(tl.stdout?.toString() ?? '')) {
            final trimmed = line.trim();
            if (!trimmed.startsWith('"')) continue;
            final cols = trimmed.split('","');
            if (cols.length < 2) continue;
            final img = cols[0].replaceAll('"', '').trim().toLowerCase();
            final pid = int.tryParse(cols[1].replaceAll('"', '').trim());
            if (pid != null && allowedNames.contains(img)) {
              targetPids.add(pid);
            }
          }
        }
      } catch (_) {}
    }

    if (targetPids.isEmpty) return const <String>[];
    try {
      final ns = await Process.run(
        'netstat',
        const <String>['-ano'],
        runInShell: false,
      ).timeout(const Duration(seconds: 3));
      if (ns.exitCode == 0) {
        return parseNetstatRemoteIpv4s(ns.stdout?.toString() ?? '', targetPids);
      }
    } catch (_) {}
    return const <String>[];
  }

  /// Installs a kernel-level `/32` bypass route via the detected physical Windows gateway
  /// for [rawIp] so already-open UDP/QUIC/WireGuard sockets never enter `OryvexTUN`.
  Future<bool> addBypassHost(
    String rawIp, {
    void Function(String line)? log,
  }) async {
    if (!Platform.isWindows) return false;
    final ip = rawIp.trim();
    if (!isBypassablePublicIpv4(ip)) return false;
    if (_addedBypassHosts.contains(ip)) return true;

    final route = _physicalRoute;
    if (route == null || route.gatewayIp.isEmpty) return false;

    final baseArgs = <String>[
      ip,
      'mask',
      '255.255.255.255',
      route.gatewayIp,
      'metric',
      '5',
      if (route.interfaceIndex != null) ...<String>['if', '${route.interfaceIndex}'],
    ];

    try {
      var res = await Process.run(
        'route',
        <String>['add', ...baseArgs],
        runInShell: false,
      ).timeout(const Duration(seconds: 3));
      if (res.exitCode != 0) {
        res = await Process.run(
          'route',
          <String>['change', ...baseArgs],
          runInShell: false,
        ).timeout(const Duration(seconds: 3));
      }
      if (res.exitCode == 0) {
        _addedBypassHosts.add(ip);
        log?.call('[tun] pinned bypass route $ip/32 via ${route.gatewayIp}${route.interfaceName.isNotEmpty ? ' (${route.interfaceName})' : ''}');
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> _removeAllBypassRoutes() async {
    if (!Platform.isWindows || _addedBypassHosts.isEmpty) {
      _addedBypassHosts.clear();
      return;
    }
    final hosts = List<String>.of(_addedBypassHosts);
    final gw = _physicalRoute?.gatewayIp;
    _addedBypassHosts.clear();
    for (final ip in hosts) {
      try {
        final args = <String>[
          'delete',
          ip,
          'mask',
          '255.255.255.255',
          if (gw != null && gw.isNotEmpty) gw,
        ];
        final res = await Process.run('route', args, runInShell: false)
            .timeout(const Duration(seconds: 2));
        if (res.exitCode != 0 && gw != null && gw.isNotEmpty) {
          await Process.run('route', <String>['delete', ip], runInShell: false)
              .timeout(const Duration(seconds: 2));
        }
      } catch (_) {}
    }
  }

  /// Builds a sing-box v1.14+ TUN configuration matching v2rayN's TUN architecture,
  /// with `route_exclude_address`, physical `default_interface` pinning, and `/32` bypass rules.
  static Map<String, dynamic> buildSingBoxConfig({
    required int socksPort,
    required CoreSettings settings,
    List<String> bypassIpv4s = const <String>[],
    String? defaultInterface,
  }) {
    final stack = const <String>{'mixed', 'system', 'gvisor'}.contains(settings.winTunStack)
        ? settings.winTunStack
        : 'mixed';
    final mtu = settings.winTunMtu.clamp(1280, 65535);
    final addresses = <String>[
      tunIpv4Cidr,
      if (settings.winTunIpv6) tunIpv6Cidr,
    ];

    final exeName = Platform.resolvedExecutable.split(RegExp(r'[\\/]')).last.trim();
    final bypassProcs = <String>{
      ...coreBypassProcesses,
      if (exeName.isNotEmpty) exeName,
      if (exeName.isNotEmpty) exeName.toLowerCase(),
    }.toList();

    final bypassHostCidrs = <String>{
      for (final raw in bypassIpv4s)
        if (isBypassablePublicIpv4(raw)) '${raw.trim()}/32',
    }.toList();

    final routeExcludeAddresses = <String>[
      ...defaultRouteExcludeAddresses,
      if (settings.winTunIpv6) ...defaultIpv6RouteExcludeAddresses,
      ...bypassHostCidrs,
    ];

    final directDomains = <String>[];
    final directSuffixes = <String>[
      if (settings.routeIranDirect) '.ir',
    ];
    final directCidrs = <String>[];
    _parseRuleEntries(settings.routeDirectList, directDomains, directSuffixes, directCidrs);

    final blockDomains = <String>[];
    final blockSuffixes = <String>[];
    final blockCidrs = <String>[];
    _parseRuleEntries(settings.routeBlockList, blockDomains, blockSuffixes, blockCidrs);

    final dnsRules = <Map<String, dynamic>>[];
    if (directDomains.isNotEmpty || directSuffixes.isNotEmpty) {
      dnsRules.add(<String, dynamic>{
        if (directDomains.isNotEmpty) 'domain': directDomains,
        if (directSuffixes.isNotEmpty) 'domain_suffix': directSuffixes,
        'server': 'dns-direct',
      });
    }

    final routeRules = <Map<String, dynamic>>[
      <String, dynamic>{'action': 'sniff'},
      <String, dynamic>{'protocol': 'dns', 'action': 'hijack-dns'},
      <String, dynamic>{'ip_is_private': true, 'action': 'route', 'outbound': 'direct'},
      <String, dynamic>{
        'process_name': bypassProcs,
        'action': 'route',
        'outbound': 'direct',
      },
      if (bypassHostCidrs.isNotEmpty)
        <String, dynamic>{
          'ip_cidr': bypassHostCidrs,
          'action': 'route',
          'outbound': 'direct',
        },
    ];

    if (blockDomains.isNotEmpty || blockSuffixes.isNotEmpty || blockCidrs.isNotEmpty) {
      routeRules.add(<String, dynamic>{
        if (blockDomains.isNotEmpty) 'domain': blockDomains,
        if (blockSuffixes.isNotEmpty) 'domain_suffix': blockSuffixes,
        if (blockCidrs.isNotEmpty) 'ip_cidr': blockCidrs,
        'action': 'reject',
      });
    }

    if (directDomains.isNotEmpty || directSuffixes.isNotEmpty || directCidrs.isNotEmpty) {
      routeRules.add(<String, dynamic>{
        if (directDomains.isNotEmpty) 'domain': directDomains,
        if (directSuffixes.isNotEmpty) 'domain_suffix': directSuffixes,
        if (directCidrs.isNotEmpty) 'ip_cidr': directCidrs,
        'action': 'route',
        'outbound': 'direct',
      });
    }

    final pinnedIf = (defaultInterface ?? '').trim();
    final hasPinnedIf = pinnedIf.isNotEmpty && !isVirtualInterfaceName(pinnedIf);

    return <String, dynamic>{
      'log': <String, dynamic>{
        'level': settings.verbose ? 'info' : 'warn',
        'timestamp': true,
      },
      'dns': <String, dynamic>{
        'servers': <Map<String, dynamic>>[
          <String, dynamic>{
            'tag': 'dns-proxy',
            'type': 'tcp',
            'server': '1.1.1.1',
            'detour': 'proxy',
          },
          <String, dynamic>{
            'tag': 'dns-direct',
            'type': 'local',
          },
        ],
        if (dnsRules.isNotEmpty) 'rules': dnsRules,
        'final': 'dns-proxy',
        'strategy': settings.winTunIpv6 ? 'prefer_ipv4' : 'ipv4_only',
      },
      'inbounds': <Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'tun',
          'tag': 'tun-in',
          'interface_name': interfaceName,
          'address': addresses,
          'mtu': mtu,
          'auto_route': true,
          'strict_route': settings.winTunStrictRoute,
          'route_exclude_address': routeExcludeAddresses,
          'stack': stack,
        },
      ],
      'outbounds': <Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'socks',
          'tag': 'proxy',
          'server': '127.0.0.1',
          'server_port': socksPort,
          'version': '5',
          'udp_over_tcp': false,
        },
        <String, dynamic>{
          'type': 'direct',
          'tag': 'direct',
          if (hasPinnedIf) 'bind_interface': pinnedIf,
        },
      ],
      'route': <String, dynamic>{
        'auto_detect_interface': true,
        if (hasPinnedIf) 'default_interface': pinnedIf,
        'default_domain_resolver': 'dns-direct',
        'final': 'proxy',
        'rules': routeRules,
      },
    };
  }

  static void _parseRuleEntries(
    String raw,
    List<String> domains,
    List<String> suffixes,
    List<String> cidrs,
  ) {
    for (final part in raw.split(RegExp(r'[\r\n,;]+'))) {
      final token = part.trim().toLowerCase();
      if (token.isEmpty || token.startsWith('#')) continue;
      if (token.contains('/') || InternetAddress.tryParse(token) != null) {
        cidrs.add(token.contains('/') ? token : (token.contains(':') ? '$token/128' : '$token/32'));
      } else if (token.startsWith('*.')) {
        final s = token.substring(1); // '.example.com'
        if (s.length > 1 && !suffixes.contains(s)) suffixes.add(s);
      } else if (token.startsWith('.')) {
        if (token.length > 1 && !suffixes.contains(token)) suffixes.add(token);
      } else {
        if (!domains.contains(token)) domains.add(token);
        final dot = '.$token';
        if (!suffixes.contains(dot)) suffixes.add(dot);
      }
    }
  }

  /// Starts the sing-box TUN sidecar forwarding all Windows traffic to `127.0.0.1:<socksPort>`.
  Future<bool> start({
    required int run,
    required String coreDir,
    required String dataDir,
    required int socksPort,
    required CoreSettings settings,
    required void Function(String line) log,
    List<int> corePids = const <int>[],
    List<String> initialBypassIps = const <String>[],
  }) async {
    if (!Platform.isWindows) return false;
    await stop();
    _activeRun = run;

    if (!isAdmin()) {
      log('[tun] Administrator privileges are required for Full Tunnel (TUN). Restart OryvexVPN as Administrator.');
      return false;
    }

    final exe = File(singBoxPath(coreDir));
    final dll = File(wintunDllPath(coreDir));
    if (!exe.existsSync() || !dll.existsSync()) {
      log('[tun] Full Tunnel engine missing (${exe.existsSync() ? "wintun.dll" : "sing-box.exe"} not found in core/).');
      return false;
    }

    // 1. Detect active physical Windows interface & gateway BEFORE sing-box modifies routes.
    _physicalRoute = await detectPhysicalRoute();
    if (_activeRun != run) return false;
    if (_physicalRoute != null) {
      final r = _physicalRoute!;
      log('[tun] physical uplink detected: ${r.interfaceName.isNotEmpty ? r.interfaceName : 'default'} via ${r.gatewayIp}');
    }

    // 2. Discover already-open remote IPv4 endpoints from active VPN core processes + known seeds
    //    and install kernel /32 bypass routes BEFORE sing-box creates OryvexTUN.
    final socketIps = await discoverProcessRemoteIpv4s(pids: corePids);
    if (_activeRun != run) return false;
    final bypassIps = <String>{
      for (final ip in initialBypassIps)
        if (isBypassablePublicIpv4(ip)) ip.trim(),
      for (final ip in socketIps)
        if (isBypassablePublicIpv4(ip)) ip.trim(),
    }.toList();

    for (final ip in bypassIps) {
      await addBypassHost(ip, log: log);
    }

    final cfgFile = File('$dataDir\\singbox-tun.json');
    try {
      cfgFile.parent.createSync(recursive: true);
      final cfg = buildSingBoxConfig(
        socksPort: socksPort,
        settings: settings,
        bypassIpv4s: bypassIps,
        defaultInterface: _physicalRoute?.interfaceName,
      );
      cfgFile.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(cfg));
    } catch (e) {
      await _removeAllBypassRoutes();
      _physicalRoute = null;
      log('[tun] failed to write sing-box TUN config: $e');
      return false;
    }

    final effectiveMtu = settings.winTunMtu.clamp(1280, 65535);
    log('[tun] starting Full Tunnel (sing-box Wintun · stack=${settings.winTunStack} · mtu=$effectiveMtu · strict=${settings.winTunStrictRoute}) -> socks5://127.0.0.1:$socksPort');

    final Process proc;
    try {
      proc = await Process.start(
        exe.path,
        <String>['run', '-c', cfgFile.path],
        workingDirectory: coreDir,
        mode: ProcessStartMode.detachedWithStdio,
      );
    } catch (e) {
      await _removeAllBypassRoutes();
      _physicalRoute = null;
      log('[tun] could not launch sing-box.exe: $e');
      return false;
    }

    _proc = proc;
    final earlyExit = Completer<int>();
    unawaited(proc.exitCode.then((code) {
      if (!earlyExit.isCompleted) earlyExit.complete(code);
      if (identical(_proc, proc)) {
        _proc = null;
        if (_activeRun == run) {
          log('[tun] sing-box TUN stopped (exit $code)');
        }
      }
    }));

    void onLine(String raw) {
      final t = raw.trim();
      if (t.isEmpty || _activeRun != run) return;
      log('[tun] $t');
    }

    _outSub = proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(onLine, onError: (_) {});
    _errSub = proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(onLine, onError: (_) {});

    // Verify sing-box stays alive past initial Wintun adapter creation.
    final exitCode = await earlyExit.future.timeout(
      const Duration(milliseconds: 1400),
      onTimeout: () => -999999,
    );
    if (exitCode != -999999) {
      await stop();
      log('[tun] Full Tunnel failed to start (sing-box exited with code $exitCode).');
      return false;
    }

    log('[gui] Full Tunnel (TUN) active: all Windows traffic is routed through $interfaceName');
    return true;
  }

  /// Stops sing-box cleanly so Wintun removes OryvexTUN and restores all Windows routes.
  Future<void> stop() async {
    _activeRun = 0;
    final proc = _proc;
    _proc = null;
    final outSub = _outSub;
    final errSub = _errSub;
    _outSub = null;
    _errSub = null;
    if (outSub != null) unawaited(outSub.cancel());
    if (errSub != null) unawaited(errSub.cancel());

    if (proc != null) {
      try {
        if (Platform.isWindows) {
          final killer = await Process.start(
            'taskkill',
            <String>['/PID', '${proc.pid}', '/T', '/F'],
            mode: ProcessStartMode.detachedWithStdio,
          );
          await killer.stdout.drain<void>().timeout(const Duration(seconds: 3), onTimeout: () {});
        } else {
          proc.kill(ProcessSignal.sigterm);
        }
      } catch (_) {
        try {
          Process.killPid(proc.pid);
        } catch (_) {}
      }
    }

    await _removeAllBypassRoutes();
    _physicalRoute = null;
  }
}
