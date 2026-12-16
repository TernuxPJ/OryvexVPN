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

/// Windows Full-System TUN engine using sing-box + Wintun (exact v2rayN TUN architecture).
///
/// Wraps ANY OryvexVPN local SOCKS5 port (`127.0.0.1:<socksPort>`) in a whole-system Wintun
/// adapter (`OryvexTUN`) with:
/// - `auto_route: true` + `strict_route: true` (prevents Windows multihomed DNS leaks)
/// - `stack: mixed` (native kernel TCP + gVisor UDP, configurable to system/gvisor)
/// - `auto_detect_interface: true` + `process_name` bypass for every OryvexVPN core binary
///   (zero routing loops across MASQUE, MIM, GOOL, WireGuard, Tor, Bypass, Veylo, Astral,
///   Xray, SHARD, MITM, and Fox — both TCP and UDP!)
/// - `hijack-dns` forwarding DNS over SOCKS5 TCP (`1.1.1.1:53`) so DNS works even on
///   TCP-only SOCKS5 backends without UDP ASSOCIATE.
class WinTun {
  static const String interfaceName = 'OryvexTUN';
  static const String tunIpv4Cidr = '172.19.0.1/30';
  static const String tunIpv6Cidr = 'fdfe:dcba:9876::1/126';

  static const List<String> coreBypassProcesses = <String>[
    'OryvexVPN.exe',
    'oryvexvpn.exe',
    'oryvexcore.exe',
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

  static DynamicLibrary? _shell32;
  static DynamicLibrary get _shell => _shell32 ??= DynamicLibrary.open('shell32.dll');

  Process? _proc;
  StreamSubscription<String>? _outSub;
  StreamSubscription<String>? _errSub;
  int _activeRun = 0;

  bool get isRunning => _proc != null;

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

  /// Builds a sing-box v1.14+ TUN configuration matching v2rayN's exact TUN architecture.
  static Map<String, dynamic> buildSingBoxConfig({
    required int socksPort,
    required CoreSettings settings,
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
    }.toList();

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
        },
      ],
      'route': <String, dynamic>{
        'auto_detect_interface': true,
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

    final cfgFile = File('$dataDir\\singbox-tun.json');
    try {
      cfgFile.parent.createSync(recursive: true);
      final cfg = buildSingBoxConfig(socksPort: socksPort, settings: settings);
      cfgFile.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(cfg));
    } catch (e) {
      log('[tun] failed to write sing-box TUN config: $e');
      return false;
    }

    log('[tun] starting Full Tunnel (sing-box Wintun · stack=${settings.winTunStack} · mtu=${settings.winTunMtu}) -> socks5://127.0.0.1:$socksPort');

    final Process proc;
    try {
      proc = await Process.start(
        exe.path,
        <String>['run', '-c', cfgFile.path],
        workingDirectory: coreDir,
        mode: ProcessStartMode.detachedWithStdio,
      );
    } catch (e) {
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

  /// Stops sing-box cleanly so Wintun removes OryvexTUN and restores Windows routes.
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
  }
}
