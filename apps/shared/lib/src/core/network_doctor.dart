import 'dart:async';
import 'dart:io';

import 'controller.dart';
import 'history.dart';
import 'https_client.dart';
import 'internet_check.dart';
import 'port_conflict.dart';
import 'ports.dart';
import 'win_dns_backup.dart';
import 'win_proxy.dart';

enum DoctorCheckStatus { ok, warn, error }

enum DoctorFixAction { none, fixPort, restoreProxy, restoreDns }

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

class ServiceProbeResult {
  const ServiceProbeResult({
    required this.name,
    required this.host,
    required this.reachable,
    this.latencyMs,
    this.statusCode,
  });

  final String name;
  final String host;
  final bool reachable;
  final int? latencyMs;
  final int? statusCode;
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

/// One-click system & network diagnostics plus live tunnel service reachability testing.
class NetworkDoctor {
  NetworkDoctor._();

  static const List<(String, String, String)> _serviceTargets = <(String, String, String)>[
    ('Google', 'www.google.com', '/generate_204'),
    ('YouTube', 'www.youtube.com', '/generate_204'),
    ('Telegram', 'api.telegram.org', '/'),
    ('Discord', 'discord.com', '/api/v10/gateway'),
    ('GitHub', 'api.github.com', '/'),
    ('Cloudflare', 'cp.cloudflare.com', '/generate_204'),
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

  /// Tests real reachability & latency of popular services through the active tunnel (or direct).
  static Future<List<ServiceProbeResult>> probeServices(CoreController controller) async {
    final connected = controller.state == CoreState.connected;
    final useProxy = connected && !controller.settings.dnsOnly && !controller.backend.isAndroid;
    final socksPort = useProxy ? controller.settings.socksPort : null;

    return Future.wait<ServiceProbeResult>(
      _serviceTargets.map((target) async {
        final sw = Stopwatch()..start();
        try {
          final reply = await HttpsGet.fetch(
            target.$2,
            target.$3,
            socksPort: socksPort,
            timeout: const Duration(seconds: 6),
          );
          sw.stop();
          final ok = reply.statusCode >= 200 && reply.statusCode < 500;
          return ServiceProbeResult(
            name: target.$1,
            host: target.$2,
            reachable: ok,
            latencyMs: ok ? sw.elapsedMilliseconds.clamp(1, 9999) : null,
            statusCode: reply.statusCode,
          );
        } catch (_) {
          sw.stop();
          return ServiceProbeResult(
            name: target.$1,
            host: target.$2,
            reachable: false,
          );
        }
      }),
    );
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
    return DoctorCheckItem(
      id: 'internet',
      title: 'Direct Internet Access',
      detail: online
          ? 'Base internet connectivity is reachable.'
          : 'No base internet connectivity detected. Check your Wi-Fi, Ethernet, or router.',
      status: online ? DoctorCheckStatus.ok : DoctorCheckStatus.error,
    );
  }

  static Future<DoctorCheckItem> _checkClockDrift() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4)
      ..findProxy = (_) => 'DIRECT';
    try {
      final req = await client
          .headUrl(Uri.https('cp.cloudflare.com', '/generate_204'))
          .timeout(const Duration(seconds: 4));
      final resp = await req.close().timeout(const Duration(seconds: 4));
      await resp.drain<void>().timeout(const Duration(seconds: 2));
      final dateHeader = resp.headers.value(HttpHeaders.dateHeader);
      if (dateHeader != null && dateHeader.isNotEmpty) {
        final serverTime = HttpDate.parse(dateHeader).toUtc();
        final skew = DateTime.now().toUtc().difference(serverTime).inSeconds.abs();
        if (skew > 60) {
          return DoctorCheckItem(
            id: 'clock',
            title: 'System Clock Sync',
            detail: 'System clock is off by $skew seconds. TLS, Xray/VLESS, and WireGuard may fail until Windows time is synced.',
            status: DoctorCheckStatus.error,
          );
        }
        return DoctorCheckItem(
          id: 'clock',
          title: 'System Clock Sync',
          detail: 'Clock is synchronized (drift ${skew}s).',
          status: DoctorCheckStatus.ok,
        );
      }
    } catch (_) {
    } finally {
      client.close(force: true);
    }
    return const DoctorCheckItem(
      id: 'clock',
      title: 'System Clock Sync',
      detail: 'Could not verify server time right now.',
      status: DoctorCheckStatus.warn,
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
      fixLabel: 'Inspect & Fix',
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
}
