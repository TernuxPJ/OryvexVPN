import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'controller.dart';
import 'history.dart';
import 'network_config_service.dart';
import 'internet_check.dart';
import 'port_conflict.dart';
import 'ports.dart';
import 'win_dns_backup.dart';
import 'win_proxy.dart';

enum DoctorCheckStatus { ok, warn, error }

enum DoctorFixAction { none, fixPort, restoreProxy, restoreDns, syncClock, fixInternet }

class DoctorCheckItem {
  const DoctorCheckItem({
    required this.id,
    required this.title,
    required this.detail,
    required this.status,
    this.fixAction = DoctorFixAction.none,
    this.fixLabel,
    this.conflictPort,
  });

  final String id;
  final String title;
  final String detail;
  final DoctorCheckStatus status;
  final DoctorFixAction fixAction;
  final String? fixLabel;
  final int? conflictPort;
}

class DoctorAutoFixReport {
  const DoctorAutoFixReport({
    required this.attempted,
    required this.fixed,
    required this.summary,
  });

  final int attempted;
  final int fixed;
  final String summary;
}

class ProtocolStabilityStat {
  const ProtocolStabilityStat({
    required this.route,
    required this.sessions,
    required this.dropped,
    required this.totalSeconds,
    required this.totalBytes,
  });

  final String route;
  final int sessions;
  final int dropped;
  final int totalSeconds;
  final double totalBytes;

  int get stabilityPercent =>
      sessions == 0 ? 100 : (((sessions - dropped) * 100) / sessions).round().clamp(0, 100);
}

class _TimeSample {
  const _TimeSample(this.utcTime, this.source);
  final DateTime utcTime;
  final String source;
}

/// One-click system & network diagnostics with Iran-resilient multi-API
/// clock verification and automatic repair routines.
class NetworkDoctor {
  NetworkDoctor._();

  /// Domestic Iran + Global HTTP/HTTPS endpoints that return an authoritative
  /// RFC 7231 `Date` response header (checked concurrently in batches so
  /// filtered ISPs never block clock verification).
  static final List<(String, Uri)> _httpTimeSources = <(String, Uri)>[
    ('oryvex.top', Uri.https('oryvex.top', '/')),
    ('aparat.com (IR)', Uri.https('www.aparat.com', '/')),
    ('digikala.com (IR)', Uri.https('www.digikala.com', '/')),
    ('time.ir (IR)', Uri.https('www.time.ir', '/')),
    ('Cloudflare', Uri.https('cp.cloudflare.com', '/generate_204')),
    ('Google', Uri.https('connectivitycheck.gstatic.com', '/generate_204')),
    ('Microsoft', Uri.http('www.msftconnecttest.com', '/connecttest.txt')),
    ('Apple', Uri.http('captive.apple.com', '/hotspot-detect.html')),
  ];

  /// Raw UDP NTP servers (port 123, RFC 5905) — bypasses TLS/SNI filtering and
  /// still works even when the device clock is off by years.
  static const List<String> _ntpHosts = <String>[
    'ir.pool.ntp.org',
    'time.cloudflare.com',
    'time.windows.com',
    'pool.ntp.org',
  ];

  /// Runs all diagnostic checks for the current OryvexVPN environment.
  static Future<List<DoctorCheckItem>> runDiagnostics(CoreController controller) async {
    final results = await Future.wait<DoctorCheckItem>(<Future<DoctorCheckItem>>[
      _checkInternet(),
      _checkClockDrift(),
      _checkPorts(controller),
      _checkSystemProxy(controller),
      _checkDnsBackup(controller),
      _checkCoreBinaries(controller),
    ]);
    return results;
  }

  /// Summarizes protocol stability and data totals from local [SessionHistory].
  static List<ProtocolStabilityStat> summarizeProtocolStats(SessionHistory history) {
    final grouped = <String, List<SessionRecord>>{};
    for (final r in history.records) {
      final key = r.route.split('·').first.trim();
      final label = key.isEmpty ? r.route : key;
      grouped.putIfAbsent(label, () => <SessionRecord>[]).add(r);
    }
    final stats = <ProtocolStabilityStat>[];
    for (final entry in grouped.entries) {
      final list = entry.value;
      var dropped = 0;
      var seconds = 0;
      var bytes = 0.0;
      for (final r in list) {
        if (r.ended == SessionEnd.dropped) dropped++;
        seconds += r.duration.inSeconds;
        bytes += r.upBytes + r.downBytes;
      }
      stats.add(ProtocolStabilityStat(
        route: entry.key,
        sessions: list.length,
        dropped: dropped,
        totalSeconds: seconds,
        totalBytes: bytes,
      ));
    }
    stats.sort((a, b) {
      final cmp = b.sessions.compareTo(a.sessions);
      return cmp != 0 ? cmp : b.stabilityPercent.compareTo(a.stabilityPercent);
    });
    return stats;
  }

  static Future<DoctorCheckItem> _checkInternet() async {
    final online = await hasInternetAccess();
    if (online) {
      return const DoctorCheckItem(
        id: 'internet',
        title: 'Direct Internet Access',
        detail: 'Base internet connectivity is reachable.',
        status: DoctorCheckStatus.ok,
      );
    }
    // Check if domestic/Iran intranet is reachable while global internet is filtered.
    final sample = await _fetchHttpDate('aparat.com (IR)', Uri.https('www.aparat.com', '/')) ??
        await _fetchHttpDate('digikala.com (IR)', Uri.https('www.digikala.com', '/'));
    if (sample != null) {
      return const DoctorCheckItem(
        id: 'internet',
        title: 'Direct Internet Access',
        detail: 'Domestic network is reachable, but global probes failed (ISP filtering or stale DNS/proxy).',
        status: DoctorCheckStatus.warn,
        fixAction: DoctorFixAction.fixInternet,
        fixLabel: 'Repair Network',
      );
    }
    return const DoctorCheckItem(
      id: 'internet',
      title: 'Direct Internet Access',
      detail: 'No base internet connectivity detected. Check Wi-Fi/Ethernet or clear stuck proxy/DNS.',
      status: DoctorCheckStatus.error,
      fixAction: DoctorFixAction.fixInternet,
      fixLabel: 'Repair Network',
    );
  }

  static Future<_TimeSample?> _fetchHttpDate(String label, Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    client.findProxy = (_) => 'DIRECT';
    // Allow reading the Date header even if a severely skewed device clock causes
    // a certificate validity-window error.
    client.badCertificateCallback = (_, __, ___) => true;
    try {
      final req = await client.headUrl(uri).timeout(const Duration(seconds: 3));
      req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN-Doctor/1.0');
      final resp = await req.close().timeout(const Duration(seconds: 3));
      await resp.drain<void>().timeout(const Duration(seconds: 1));
      final dateHeader = resp.headers.value(HttpHeaders.dateHeader);
      if (dateHeader != null && dateHeader.isNotEmpty) {
        final serverTime = HttpDate.parse(dateHeader).toUtc();
        if (serverTime.year >= 2024 && serverTime.year <= 2100) {
          return _TimeSample(serverTime, label);
        }
      }
    } catch (_) {
    } finally {
      client.close(force: true);
    }
    return null;
  }

  /// Queries an NTP server over raw UDP port 123 (no HTTP, no TLS, no SNI).
  static Future<_TimeSample?> _fetchNtpTime(String host) async {
    RawDatagramSocket? socket;
    try {
      final addrs = await InternetAddress.lookup(host).timeout(const Duration(seconds: 2));
      final v4 = addrs.where((a) => a.type == InternetAddressType.IPv4).toList();
      if (v4.isEmpty) return null;
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      final req = Uint8List(48);
      req[0] = 0x1B; // LI=0, VN=3, Mode=3 (client)
      socket.send(req, v4.first, 123);

      final completer = Completer<_TimeSample?>();
      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read || completer.isCompleted) return;
        final dg = socket?.receive();
        if (dg == null || dg.data.length < 48) return;
        final bd = ByteData.sublistView(dg.data);
        final secsSince1900 = bd.getUint32(40, Endian.big);
        const ntpEpochOffset = 2208988800; // Seconds between 1900-01-01 and 1970-01-01
        if (secsSince1900 > ntpEpochOffset) {
          final unixSecs = secsSince1900 - ntpEpochOffset;
          final utc = DateTime.fromMillisecondsSinceEpoch(unixSecs * 1000, isUtc: true);
          if (utc.year >= 2024 && utc.year <= 2100) {
            completer.complete(_TimeSample(utc, 'NTP ($host)'));
          }
        }
      });
      final res = await completer.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
      await sub.cancel();
      return res;
    } catch (_) {
      return null;
    } finally {
      socket?.close();
    }
  }

  /// Races multiple time probes and resolves immediately on the first valid sample.
  static Future<_TimeSample?> _fetchAuthoritativeUtcTime() async {
    final completer = Completer<_TimeSample?>();
    final tasks = <Future<_TimeSample?>>[
      for (final src in NetworkConfigService.current.httpTimeSources) _fetchHttpDate(src.$1, src.$2),
      for (final host in NetworkConfigService.current.ntpServers) _fetchNtpTime(host),
    ];
    var remaining = tasks.length;
    for (final t in tasks) {
      unawaited(t.then((sample) {
        if (sample != null && !completer.isCompleted) {
          completer.complete(sample);
          return;
        }
        remaining--;
        if (remaining <= 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      }).catchError((_) {
        remaining--;
        if (remaining <= 0 && !completer.isCompleted) {
          completer.complete(null);
        }
      }));
    }
    return completer.future.timeout(const Duration(seconds: 5), onTimeout: () => null);
  }

  static Future<DoctorCheckItem> _checkClockDrift() async {
    final sample = await _fetchAuthoritativeUtcTime();
    if (sample != null) {
      final skew = DateTime.now().toUtc().difference(sample.utcTime).inSeconds.abs();
      if (skew > 60) {
        return DoctorCheckItem(
          id: 'clock',
          title: 'System Clock Sync',
          detail:
              'System clock is off by ${skew}s (via ${sample.source}). TLS, Xray/VLESS, and WireGuard may fail until synced.',
          status: DoctorCheckStatus.error,
          fixAction: DoctorFixAction.syncClock,
          fixLabel: 'Sync Clock',
        );
      }
      return DoctorCheckItem(
        id: 'clock',
        title: 'System Clock Sync',
        detail: 'Clock is synchronized (drift ${skew}s · via ${sample.source}).',
        status: DoctorCheckStatus.ok,
      );
    }
    return const DoctorCheckItem(
      id: 'clock',
      title: 'System Clock Sync',
      detail: 'Could not reach HTTP or NTP time servers right now (ISP filtering or offline).',
      status: DoctorCheckStatus.warn,
      fixAction: DoctorFixAction.syncClock,
      fixLabel: 'Sync Clock',
    );
  }

  static Future<DoctorCheckItem> _checkPorts(CoreController controller) async {
    final ports = controller.settings.portsInUse(android: controller.backend.isAndroid);
    if (ports.isEmpty) {
      return const DoctorCheckItem(
        id: 'ports',
        title: 'Local Proxy Ports',
        detail: 'Current mode (Direct DNS) does not require local proxy ports.',
        status: DoctorCheckStatus.ok,
      );
    }
    if (controller.isActive) {
      final summary = ports.entries.map((e) => '${e.key} ${e.value}').join(' · ');
      return DoctorCheckItem(
        id: 'ports',
        title: 'Local Proxy Ports',
        detail: 'Active session is using $summary.',
        status: DoctorCheckStatus.ok,
      );
    }
    final busy = await busyPorts(ports, shareLan: controller.settings.shareLan);
    if (busy.isEmpty) {
      final summary = ports.entries.map((e) => '${e.key} ${e.value}').join(' · ');
      return DoctorCheckItem(
        id: 'ports',
        title: 'Local Proxy Ports',
        detail: 'All configured ports are free ($summary).',
        status: DoctorCheckStatus.ok,
      );
    }
    final firstBusyPort = PortConflictInspector.extractBusyPort(
          busy.first,
          fallbackPort: controller.settings.socksPort,
        ) ??
        controller.settings.socksPort;
    return DoctorCheckItem(
      id: 'ports',
      title: 'Local Proxy Ports',
      detail: 'Port conflict detected: ${busy.join(', ')}.',
      status: DoctorCheckStatus.error,
      fixAction: DoctorFixAction.fixPort,
      fixLabel: 'Fix Port',
      conflictPort: firstBusyPort,
    );
  }

  static Future<DoctorCheckItem> _checkSystemProxy(CoreController controller) async {
    if (!Platform.isWindows) {
      return const DoctorCheckItem(
        id: 'proxy',
        title: 'System Proxy State',
        detail: 'Managed natively by this platform.',
        status: DoctorCheckStatus.ok,
      );
    }
    if (!controller.isActive && WinProxy.hasBackup) {
      return const DoctorCheckItem(
        id: 'proxy',
        title: 'System Proxy State',
        detail: 'A leftover Windows proxy backup was found while disconnected.',
        status: DoctorCheckStatus.warn,
        fixAction: DoctorFixAction.restoreProxy,
        fixLabel: 'Restore Proxy',
      );
    }
    return DoctorCheckItem(
      id: 'proxy',
      title: 'System Proxy State',
      detail: controller.isActive && controller.settings.systemProxy
          ? 'System proxy is active for the current session.'
          : 'Clean (no stuck Windows proxy entries).',
      status: DoctorCheckStatus.ok,
    );
  }

  static Future<DoctorCheckItem> _checkDnsBackup(CoreController controller) async {
    if (!Platform.isWindows) {
      return const DoctorCheckItem(
        id: 'dns',
        title: 'Adapter DNS State',
        detail: 'Managed natively by this platform.',
        status: DoctorCheckStatus.ok,
      );
    }
    if (!controller.isActive && WinDnsBackup.hasBackup) {
      return const DoctorCheckItem(
        id: 'dns',
        title: 'Adapter DNS State',
        detail: 'A leftover Windows DNS backup was found from an earlier session.',
        status: DoctorCheckStatus.warn,
        fixAction: DoctorFixAction.restoreDns,
        fixLabel: 'Restore DNS',
      );
    }
    return const DoctorCheckItem(
      id: 'dns',
      title: 'Adapter DNS State',
      detail: 'Clean (no pending DNS recovery backup).',
      status: DoctorCheckStatus.ok,
    );
  }

  static Future<DoctorCheckItem> _checkCoreBinaries(CoreController controller) async {
    if (controller.backend.isAndroid) {
      return const DoctorCheckItem(
        id: 'binaries',
        title: 'Core Engine Files',
        detail: 'Bundled Android native libraries ready.',
        status: DoctorCheckStatus.ok,
      );
    }
    final sep = Platform.pathSeparator;
    final coreDir = '${File(Platform.resolvedExecutable).parent.path}${sep}core';
    final ext = Platform.isWindows ? '.exe' : '';
    final coreOk = File('$coreDir${sep}oryvexcore$ext').existsSync();
    final xrayOk = File('$coreDir${sep}xray$ext').existsSync();
    final foxOk = File('$coreDir${sep}fox-core$ext').existsSync();
    final missing = <String>[
      if (!coreOk) 'oryvexcore$ext',
      if (!xrayOk) 'xray$ext',
      if (!foxOk) 'fox-core$ext',
    ];
    if (missing.isEmpty) {
      return const DoctorCheckItem(
        id: 'binaries',
        title: 'Core Engine Files',
        detail: 'All engine binaries (oryvexcore, xray, fox-core) are present.',
        status: DoctorCheckStatus.ok,
      );
    }
    return DoctorCheckItem(
      id: 'binaries',
      title: 'Core Engine Files',
      detail: 'Missing in core folder: ${missing.join(', ')}.',
      status: !coreOk ? DoctorCheckStatus.error : DoctorCheckStatus.warn,
    );
  }

  /// Syncs Windows system clock using Iran + Global NTP peers via `w32tm`,
  /// falling back to direct HTTPS/Iran-CDN `Date` header sync if UDP:123 is blocked.
  static Future<bool> syncSystemClock() async {
    if (!Platform.isWindows) {
      final sample = await _fetchAuthoritativeUtcTime();
      if (sample == null) return false;
      return DateTime.now().toUtc().difference(sample.utcTime).inSeconds.abs() <= 60;
    }

    // 1. Try Windows Time Service (w32tm) with Iran + Cloudflare + Windows NTP pools.
    try {
      await Process.run('sc', const <String>['config', 'w32time', 'start=', 'auto'])
          .timeout(const Duration(seconds: 3));
      await Process.run('net', const <String>['start', 'w32time'])
          .timeout(const Duration(seconds: 4));
      await Process.run('w32tm', const <String>[
        '/config',
        '/manualpeerlist:ir.pool.ntp.org,0x8 time.cloudflare.com,0x8 time.windows.com,0x8 pool.ntp.org,0x8',
        '/syncfromflags:manual',
        '/update',
      ]).timeout(const Duration(seconds: 5));
      final resync = await Process.run('w32tm', const <String>['/resync', '/force'])
          .timeout(const Duration(seconds: 6));
      if (resync.exitCode == 0) {
        final check = await _fetchAuthoritativeUtcTime();
        if (check == null || DateTime.now().toUtc().difference(check.utcTime).inSeconds.abs() <= 60) {
          return true;
        }
      }
    } catch (_) {}

    // 2. Fallback: ISP blocked UDP:123 — set Windows clock directly from verified HTTPS/Iran-CDN time.
    final sample = await _fetchAuthoritativeUtcTime();
    if (sample == null) return false;
    final skew = DateTime.now().toUtc().difference(sample.utcTime).inSeconds.abs();
    if (skew <= 60) return true;
    try {
      final localTime = sample.utcTime.toLocal();
      final iso = localTime.toIso8601String();
      final ps = await Process.run(
        'powershell.exe',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          'Set-Date -Date ([DateTime]::Parse("$iso"))',
        ],
      ).timeout(const Duration(seconds: 6));
      return ps.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Repairs base network connectivity on Windows: clears stuck local proxy,
  /// restores leftover DNS backups, and flushes Windows DNS resolver cache.
  static Future<bool> repairDirectNetwork() async {
    var didAny = false;
    if (Platform.isWindows) {
      if (WinProxy.hasBackup) {
        if (WinProxy.restore()) didAny = true;
      }
      if (WinDnsBackup.hasBackup) {
        if (await WinDnsBackup.restore()) didAny = true;
      }
      try {
        final flush = await Process.run('ipconfig', const <String>['/flushdns'])
            .timeout(const Duration(seconds: 4));
        if (flush.exitCode == 0) didAny = true;
      } catch (_) {}
    }
    final online = await hasInternetAccess();
    return online || didAny;
  }

  /// Automatically reassigns any busy local proxy ports to verified free ports.
  static Future<bool> autoFixBusyPorts(CoreController controller) async {
    if (controller.isActive) return true;
    final s = controller.settings;
    final ports = s.portsInUse(android: controller.backend.isAndroid);
    if (ports.isEmpty) return true;
    final busy = await busyPorts(ports, shareLan: s.shareLan);
    if (busy.isEmpty) return true;

    Future<int?> pickFree(int preferred, Set<int> avoid) async {
      for (var p = preferred + 1; p < preferred + 40 && p < 65000; p++) {
        if (avoid.contains(p)) continue;
        try {
          final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, p);
          await srv.close();
          return p;
        } catch (_) {}
      }
      try {
        final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final freePort = srv.port;
        await srv.close();
        return freePort;
      } catch (_) {
        return null;
      }
    }

    final avoid = <int>{s.socksPort, s.httpPort, s.torPort};
    int? newSocks;
    int? newHttp;
    int? newTor;
    for (final msg in busy) {
      final p = PortConflictInspector.extractBusyPort(msg);
      if (p == s.socksPort) {
        newSocks = await pickFree(s.socksPort, avoid);
        if (newSocks != null) avoid.add(newSocks);
      } else if (p == s.httpPort) {
        newHttp = await pickFree(s.httpPort, avoid);
        if (newHttp != null) avoid.add(newHttp);
      } else if (p == s.torPort) {
        newTor = await pickFree(s.torPort, avoid);
        if (newTor != null) avoid.add(newTor);
      }
    }
    if (newSocks == null && newHttp == null && newTor == null) return false;
    await controller.updateSettings((x) {
      if (newSocks != null) x.socksPort = newSocks;
      if (newHttp != null) x.httpPort = newHttp;
      if (newTor != null) x.torPort = newTor;
    });
    return true;
  }

  /// Automatically repairs every warning/error card in one pass.
  static Future<DoctorAutoFixReport> autoFixAll(
    CoreController controller,
    List<DoctorCheckItem> currentChecks,
  ) async {
    final issues = currentChecks
        .where((c) => c.status != DoctorCheckStatus.ok)
        .toList(growable: false);
    if (issues.isEmpty) {
      return const DoctorAutoFixReport(
        attempted: 0,
        fixed: 0,
        summary: 'All checks are already healthy.',
      );
    }

    var attempted = 0;
    var fixed = 0;
    final notes = <String>[];

    // 1. Proxy & DNS cleanup first so subsequent network/clock checks succeed!
    for (final item in issues) {
      if (item.fixAction == DoctorFixAction.restoreProxy) {
        attempted++;
        if (WinProxy.restore()) {
          fixed++;
          notes.add('System proxy restored');
        }
      } else if (item.fixAction == DoctorFixAction.restoreDns) {
        attempted++;
        if (await WinDnsBackup.restore()) {
          fixed++;
          notes.add('Adapter DNS restored');
        }
      }
    }

    // 2. Network, Clock, and Port repairs
    for (final item in issues) {
      switch (item.fixAction) {
        case DoctorFixAction.fixInternet:
          attempted++;
          if (await repairDirectNetwork()) {
            fixed++;
            notes.add('Network & DNS cache refreshed');
          }
        case DoctorFixAction.syncClock:
          attempted++;
          if (await syncSystemClock()) {
            fixed++;
            notes.add('System clock synced');
          }
        case DoctorFixAction.fixPort:
          attempted++;
          if (await autoFixBusyPorts(controller)) {
            fixed++;
            notes.add('Proxy ports reassigned');
          }
        case DoctorFixAction.none:
        case DoctorFixAction.restoreProxy:
        case DoctorFixAction.restoreDns:
          break;
      }
    }

    if (attempted == 0) {
      return const DoctorAutoFixReport(
        attempted: 0,
        fixed: 0,
        summary: 'Remaining warnings require manual action (e.g. reinstall missing core files).',
      );
    }
    final summary = fixed > 0
        ? 'Auto-fix completed ($fixed/$attempted): ${notes.join(' · ')}.'
        : 'Attempted $attempted fix(es); check your internet or run as Administrator.';
    return DoctorAutoFixReport(attempted: attempted, fixed: fixed, summary: summary);
  }
}
