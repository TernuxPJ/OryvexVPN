import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloudflare_ip_ranges.dart';
import 'log_line.dart';
import 'persistent_db.dart';

enum ScannerIpVersion { ipv4, ipv6, both }

enum ScannerStopMode { targetGoodCount, fixedScanCount }

enum ScannerSortColumn { latency, downloadMbps, jitter, packetLoss }

/// Full Pro customization settings for the Cloudflare IP Scanner.
class CloudflareScannerSettings {
  const CloudflareScannerSettings({
    this.ipVersion = ScannerIpVersion.ipv4,
    this.selectedIpv4Cidrs = const <String>[],
    this.selectedIpv6Cidrs = const <String>[],
    this.customCidrs = const <String>[],
    this.customIps = const <String>[],
    this.selectedPorts = const <int>[443],
    this.customPorts = const <int>[],
    this.stopMode = ScannerStopMode.targetGoodCount,
    this.targetGoodCount = 20,
    this.fixedScanCount = 200,
    this.concurrency = 60,
    this.maxLatencyMs = 800,
    this.timeoutMs = 2000,
    this.testCount = 3,
    this.maxPacketLossPct = 25,
    this.customSni = 'speed.cloudflare.com',
    this.speedTestEnabled = false,
    this.minDownloadMbps = 1.0,
    this.speedTestUrl = 'https://speed.cloudflare.com/__down?bytes=2000000',
  });

  final ScannerIpVersion ipVersion;
  final List<String> selectedIpv4Cidrs;
  final List<String> selectedIpv6Cidrs;
  final List<String> customCidrs;
  final List<String> customIps;
  final List<int> selectedPorts;
  final List<int> customPorts;
  final ScannerStopMode stopMode;
  final int targetGoodCount;
  final int fixedScanCount;
  final int concurrency;
  final int maxLatencyMs;
  final int timeoutMs;
  final int testCount;
  final int maxPacketLossPct;
  final String customSni;
  final bool speedTestEnabled;
  final double minDownloadMbps;
  final String speedTestUrl;

  CloudflareScannerSettings copyWith({
    ScannerIpVersion? ipVersion,
    List<String>? selectedIpv4Cidrs,
    List<String>? selectedIpv6Cidrs,
    List<String>? customCidrs,
    List<String>? customIps,
    List<int>? selectedPorts,
    List<int>? customPorts,
    ScannerStopMode? stopMode,
    int? targetGoodCount,
    int? fixedScanCount,
    int? concurrency,
    int? maxLatencyMs,
    int? timeoutMs,
    int? testCount,
    int? maxPacketLossPct,
    String? customSni,
    bool? speedTestEnabled,
    double? minDownloadMbps,
    String? speedTestUrl,
  }) =>
      CloudflareScannerSettings(
        ipVersion: ipVersion ?? this.ipVersion,
        selectedIpv4Cidrs: selectedIpv4Cidrs ?? this.selectedIpv4Cidrs,
        selectedIpv6Cidrs: selectedIpv6Cidrs ?? this.selectedIpv6Cidrs,
        customCidrs: customCidrs ?? this.customCidrs,
        customIps: customIps ?? this.customIps,
        selectedPorts: selectedPorts ?? this.selectedPorts,
        customPorts: customPorts ?? this.customPorts,
        stopMode: stopMode ?? this.stopMode,
        targetGoodCount: (targetGoodCount ?? this.targetGoodCount).clamp(1, 500),
        fixedScanCount: (fixedScanCount ?? this.fixedScanCount).clamp(1, 10000),
        concurrency: (concurrency ?? this.concurrency).clamp(1, 500),
        maxLatencyMs: (maxLatencyMs ?? this.maxLatencyMs).clamp(50, 10000),
        timeoutMs: (timeoutMs ?? this.timeoutMs).clamp(300, 15000),
        testCount: (testCount ?? this.testCount).clamp(1, 10),
        maxPacketLossPct: (maxPacketLossPct ?? this.maxPacketLossPct).clamp(0, 100),
        customSni: customSni ?? this.customSni,
        speedTestEnabled: speedTestEnabled ?? this.speedTestEnabled,
        minDownloadMbps: (minDownloadMbps ?? this.minDownloadMbps).clamp(0.1, 1000.0),
        speedTestUrl: speedTestUrl ?? this.speedTestUrl,
      );
}

/// Result row for a single scanned Cloudflare IP:Port endpoint.
class CloudflareScanResult {
  const CloudflareScanResult({
    required this.ip,
    required this.port,
    required this.latencyMs,
    required this.jitterMs,
    required this.packetLossPct,
    this.downloadMbps,
    required this.testedAt,
  });

  final String ip;
  final int port;
  final int latencyMs;
  final double jitterMs;
  final double packetLossPct;
  final double? downloadMbps;
  final DateTime testedAt;

  String get endpoint => ip.contains(':') ? '[$ip]:$port' : '$ip:$port';

  Map<String, dynamic> toJson() => <String, dynamic>{
        'ip': ip,
        'port': port,
        'latencyMs': latencyMs,
        'jitterMs': double.parse(jitterMs.toStringAsFixed(1)),
        'packetLossPct': double.parse(packetLossPct.toStringAsFixed(1)),
        if (downloadMbps != null) 'downloadMbps': double.parse(downloadMbps!.toStringAsFixed(2)),
        'testedAt': testedAt.toUtc().toIso8601String(),
      };

  static CloudflareScanResult? fromJson(Map<String, dynamic> j) {
    final ip = j['ip'];
    final port = j['port'];
    if (ip is! String || port is! int) return null;
    return CloudflareScanResult(
      ip: ip,
      port: port,
      latencyMs: (j['latencyMs'] is num) ? (j['latencyMs'] as num).toInt() : 0,
      jitterMs: (j['jitterMs'] is num) ? (j['jitterMs'] as num).toDouble() : 0.0,
      packetLossPct: (j['packetLossPct'] is num) ? (j['packetLossPct'] as num).toDouble() : 0.0,
      downloadMbps: (j['downloadMbps'] is num) ? (j['downloadMbps'] as num).toDouble() : null,
      testedAt: DateTime.tryParse(j['testedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

/// Cooperative cancellation + pause token for the concurrent scanner worker pool.
class ScannerRunToken {
  bool _cancelled = false;
  bool _paused = false;
  Completer<void>? _resumeCompleter;
  final Set<Socket> _sockets = <Socket>{};

  bool get isCancelled => _cancelled;
  bool get isPaused => _paused;

  void attach(Socket s) {
    if (_cancelled) {
      try {
        s.destroy();
      } catch (_) {}
      return;
    }
    _sockets.add(s);
  }

  void detach(Socket s) => _sockets.remove(s);

  void pause() {
    if (_paused || _cancelled) return;
    _paused = true;
    _resumeCompleter = Completer<void>();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    final c = _resumeCompleter;
    _resumeCompleter = null;
    if (c != null && !c.isCompleted) c.complete();
  }

  Future<void> waitIfPaused() async {
    while (_paused && !_cancelled) {
      final c = _resumeCompleter;
      if (c != null) {
        await c.future;
      } else {
        break;
      }
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    resume();
    for (final s in _sockets.toList()) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _sockets.clear();
  }
}

/// Pure-Dart CIDR parser, IP sampler, TLS handshake prober, and export/import engine.
class CloudflareScannerEngine {
  CloudflareScannerEngine._();

  static final math.Random _rng = math.Random.secure();

  /// Parses an IPv4 CIDR (e.g. `104.16.0.0/13`) and returns `(networkInt, maskBits)`.
  static (int, int)? parseIpv4Cidr(String raw) {
    final trimmed = raw.trim();
    final parts = trimmed.split('/');
    final ipStr = parts[0].trim();
    final prefix = parts.length == 2 ? int.tryParse(parts[1].trim()) : 32;
    if (prefix == null || prefix < 0 || prefix > 32) return null;
    final octets = ipStr.split('.');
    if (octets.length != 4) return null;
    var val = 0;
    for (final o in octets) {
      final n = int.tryParse(o);
      if (n == null || n < 0 || n > 255) return null;
      val = (val << 8) | n;
    }
    final hostBits = 32 - prefix;
    final mask = hostBits == 32 ? 0 : ((0xffffffff << hostBits) & 0xffffffff);
    return (val & mask, prefix);
  }

  /// Formats a 32-bit unsigned IPv4 integer as `a.b.c.d`.
  static String formatIpv4(int ip) =>
      '${(ip >>> 24) & 0xff}.${(ip >>> 16) & 0xff}.${(ip >>> 8) & 0xff}.${ip & 0xff}';

  /// Generates [count] random IPv4 addresses inside [cidr].
  static List<String> sampleIpv4FromCidr(String cidr, int count, {math.Random? rng}) {
    final parsed = parseIpv4Cidr(cidr);
    if (parsed == null || count <= 0) return const <String>[];
    final (network, prefix) = parsed;
    final hostBits = 32 - prefix;
    final totalHosts = hostBits >= 31 ? 0x7fffffff : (1 << hostBits);
    final r = rng ?? _rng;
    final out = <String>[];
    final seen = <int>{};
    final limit = math.min(count, math.max(1, totalHosts));
    var guard = 0;
    while (out.length < limit && guard < limit * 6) {
      guard++;
      final offset = totalHosts <= 2 ? r.nextInt(totalHosts) : 1 + r.nextInt(totalHosts - 2);
      final ip = (network | offset) & 0xffffffff;
      if (seen.add(ip)) {
        out.add(formatIpv4(ip));
      }
    }
    return out;
  }

  /// Generates [count] random IPv6 addresses inside an IPv6 CIDR (e.g. `2606:4700::/32`).
  static List<String> sampleIpv6FromCidr(String cidr, int count, {math.Random? rng}) {
    final parts = cidr.trim().split('/');
    if (parts.isEmpty || count <= 0) return const <String>[];
    final addr = InternetAddress.tryParse(parts[0].trim());
    if (addr == null || addr.type != InternetAddressType.IPv6) return const <String>[];
    final prefix = parts.length == 2 ? (int.tryParse(parts[1].trim()) ?? 64) : 128;
    if (prefix < 0 || prefix > 128) return const <String>[];
    final base = addr.rawAddress;
    final r = rng ?? _rng;
    final out = <String>[];
    for (var n = 0; n < count; n++) {
      final bytes = Uint8List.fromList(base);
      for (var bit = prefix; bit < 128; bit++) {
        final byteIdx = bit >> 3;
        final bitMask = 1 << (7 - (bit & 7));
        if (r.nextBool()) {
          bytes[byteIdx] |= bitMask;
        } else {
          bytes[byteIdx] &= ~bitMask;
        }
      }
      out.add(InternetAddress.fromRawAddress(bytes, type: InternetAddressType.IPv6).address);
    }
    return out;
  }

  /// Builds the deduplicated list of `(ip, port)` scan targets based on [settings].
  static List<(String, int)> buildTargets(
    CloudflareScannerSettings settings,
    CloudflareIpRangesSnapshot ranges, {
    math.Random? rng,
  }) {
    final ports = <int>{
      ...settings.selectedPorts,
      ...settings.customPorts,
    }.where((p) => p >= 1 && p <= 65535).toList(growable: false);
    final effectivePorts = ports.isEmpty ? const <int>[443] : ports;

    final ips = <String>[];
    final seenIps = <String>{};

    // 1. Explicit custom IPs first
    for (final raw in settings.customIps) {
      final ip = raw.trim();
      if (InternetAddress.tryParse(ip) != null && seenIps.add(ip)) {
        ips.add(ip);
      }
    }

    // 2. Gather active CIDRs
    final v4Cidrs = <String>[
      if (settings.ipVersion == ScannerIpVersion.ipv4 || settings.ipVersion == ScannerIpVersion.both)
        ...(settings.selectedIpv4Cidrs.isEmpty ? ranges.ipv4Cidrs : settings.selectedIpv4Cidrs),
    ];
    final v6Cidrs = <String>[
      if (settings.ipVersion == ScannerIpVersion.ipv6 || settings.ipVersion == ScannerIpVersion.both)
        ...(settings.selectedIpv6Cidrs.isEmpty ? ranges.ipv6Cidrs : settings.selectedIpv6Cidrs),
    ];
    for (final c in settings.customCidrs) {
      final t = c.trim();
      if (t.isEmpty) continue;
      if (t.contains(':')) {
        v6Cidrs.add(t);
      } else {
        v4Cidrs.add(t);
      }
    }

    final totalCidrs = v4Cidrs.length + v6Cidrs.length;
    final desiredIpCount = settings.stopMode == ScannerStopMode.fixedScanCount
        ? math.max(1, (settings.fixedScanCount / effectivePorts.length).ceil())
        : math.max(settings.targetGoodCount * 15, 250);

    if (totalCidrs > 0) {
      final perCidr = math.max(2, (desiredIpCount / totalCidrs).ceil());
      for (final c in v4Cidrs) {
        for (final ip in sampleIpv4FromCidr(c, perCidr, rng: rng)) {
          if (seenIps.add(ip)) ips.add(ip);
        }
      }
      for (final c in v6Cidrs) {
        for (final ip in sampleIpv6FromCidr(c, perCidr, rng: rng)) {
          if (seenIps.add(ip)) ips.add(ip);
        }
      }
    }

    ips.shuffle(rng ?? _rng);

    final targets = <(String, int)>[];
    for (final ip in ips) {
      for (final port in effectivePorts) {
        targets.add((ip, port));
      }
    }
    return targets;
  }

  /// Performs real TCP + TLS Handshake testing [testCount] times against `ip:port`
  /// with `customSni`, computing Avg Latency, Jitter (MAD), Packet Loss %, and
  /// optional real Download Speed (Mbps).
  static Future<CloudflareScanResult?> probeEndpoint({
    required String ip,
    required int port,
    required CloudflareScannerSettings settings,
    required ScannerRunToken token,
    bool? isTlsPortOverride,
  }) async {
    final isTls = isTlsPortOverride ??
        CloudflareIpRangesSnapshot.builtinDefaults.tlsPorts.contains(port) ||
        port == 443;
    final timeout = Duration(milliseconds: settings.timeoutMs);
    final latencies = <int>[];
    var fails = 0;

    for (var round = 0; round < settings.testCount; round++) {
      if (token.isCancelled) return null;
      await token.waitIfPaused();
      if (token.isCancelled) return null;

      final sw = Stopwatch()..start();
      Socket? rawSock;
      try {
        rawSock = await Socket.connect(ip, port, timeout: timeout);
        token.attach(rawSock);
        if (isTls) {
          final secure = await SecureSocket.secure(
            rawSock,
            host: settings.customSni.trim().isEmpty ? 'speed.cloudflare.com' : settings.customSni.trim(),
            onBadCertificate: (_) => true,
          ).timeout(timeout);
          sw.stop();
          token.detach(rawSock);
          secure.destroy();
        } else {
          sw.stop();
          token.detach(rawSock);
          rawSock.destroy();
        }
        latencies.add(math.max(1, sw.elapsedMilliseconds));
      } catch (_) {
        fails++;
        if (rawSock != null) {
          token.detach(rawSock);
          try {
            rawSock.destroy();
          } catch (_) {}
        }
      }
    }

    if (latencies.isEmpty) return null;

    final lossPct = (fails / settings.testCount) * 100.0;
    if (lossPct > settings.maxPacketLossPct) return null;

    final avg = (latencies.reduce((a, b) => a + b) / latencies.length).round();
    if (avg > settings.maxLatencyMs) return null;

    final jitter = computeJitter(latencies);

    double? speedMbps;
    if (settings.speedTestEnabled && !token.isCancelled) {
      speedMbps = await measureDownloadMbps(
        ip: ip,
        port: port,
        sni: settings.customSni,
        speedTestUrl: settings.speedTestUrl,
        timeout: Duration(milliseconds: math.max(settings.timeoutMs * 2, 4000)),
        token: token,
      );
      if (speedMbps == null || speedMbps < settings.minDownloadMbps) {
        return null;
      }
    }

    return CloudflareScanResult(
      ip: ip,
      port: port,
      latencyMs: avg,
      jitterMs: jitter,
      packetLossPct: lossPct,
      downloadMbps: speedMbps,
      testedAt: DateTime.now(),
    );
  }

  /// Computes mean absolute deviation (Jitter in ms) across latency samples.
  static double computeJitter(List<int> samples) {
    if (samples.length <= 1) return 0.0;
    final mean = samples.reduce((a, b) => a + b) / samples.length;
    final sumDiff = samples.fold<double>(0.0, (acc, v) => acc + (v - mean).abs());
    return sumDiff / samples.length;
  }

  /// Measures real HTTPS download speed (Mbps) directly over `ip:port` using SNI/Host spoofing.
  static Future<double?> measureDownloadMbps({
    required String ip,
    required int port,
    required String sni,
    required String speedTestUrl,
    required Duration timeout,
    required ScannerRunToken token,
  }) async {
    final uri = Uri.tryParse(speedTestUrl.trim());
    if (uri == null) return null;
    final hostHeader = sni.trim().isNotEmpty ? sni.trim() : uri.host;
    final path = uri.hasQuery ? '${uri.path}?${uri.query}' : (uri.path.isEmpty ? '/' : uri.path);
    Socket? rawSock;
    SecureSocket? secure;
    try {
      rawSock = await Socket.connect(ip, port, timeout: timeout);
      token.attach(rawSock);
      secure = await SecureSocket.secure(
        rawSock,
        host: hostHeader,
        onBadCertificate: (_) => true,
      ).timeout(timeout);
      secure.write(
        'GET $path HTTP/1.1\r\n'
        'Host: $hostHeader\r\n'
        'User-Agent: OryvexVPN-Scanner\r\n'
        'Connection: close\r\n\r\n',
      );
      await secure.flush();
      final sw = Stopwatch()..start();
      var totalBytes = 0;
      await for (final chunk in secure.timeout(timeout)) {
        if (token.isCancelled) break;
        totalBytes += chunk.length;
        if (sw.elapsedMilliseconds >= 3500 || totalBytes >= 2 * 1024 * 1024) break;
      }
      sw.stop();
      if (totalBytes < 4096 || sw.elapsedMilliseconds <= 0) return null;
      final seconds = sw.elapsedMilliseconds / 1000.0;
      return (totalBytes * 8.0) / (seconds * 1000000.0);
    } catch (_) {
      return null;
    } finally {
      if (rawSock != null) token.detach(rawSock);
      try {
        secure?.destroy();
      } catch (_) {}
      try {
        rawSock?.destroy();
      } catch (_) {}
    }
  }

  /// Parses imported TXT or CSV content into `(cidrs, ips)`.
  static (List<String>, List<String>) parseImportedText(String content) {
    final cidrs = <String>[];
    final ips = <String>[];
    for (final line in content.split(RegExp(r'[\r\n]+'))) {
      final clean = line.trim();
      if (clean.isEmpty || clean.startsWith('#')) continue;
      final firstCell = clean.split(',').first.trim().replaceAll('"', '');
      if (firstCell.toLowerCase() == 'ip' || firstCell.toLowerCase() == 'cidr') continue;
      if (firstCell.contains('/')) {
        if (parseIpv4Cidr(firstCell) != null || firstCell.contains(':')) {
          cidrs.add(firstCell);
        }
      } else if (InternetAddress.tryParse(firstCell) != null) {
        ips.add(firstCell);
      }
    }
    return (cidrs, ips);
  }

  static String exportTxt(List<CloudflareScanResult> results) =>
      results.map((r) => '${r.ip}:${r.port}').join('\n');

  static String exportCsv(List<CloudflareScanResult> results) {
    final buf = StringBuffer('ip,port,latency_ms,jitter_ms,packet_loss_pct,download_mbps\n');
    for (final r in results) {
      buf.writeln(
        '${r.ip},${r.port},${r.latencyMs},${r.jitterMs.toStringAsFixed(1)},'
        '${r.packetLossPct.toStringAsFixed(1)},${r.downloadMbps?.toStringAsFixed(2) ?? ''}',
      );
    }
    return buf.toString();
  }

  static String exportJson(List<CloudflareScanResult> results) =>
      const JsonEncoder.withIndent('  ').convert(results.map((r) => r.toJson()).toList());
}

/// Stateful ChangeNotifier controller driving the Cloudflare IP Scanner UI.
class CloudflareIpScannerController extends ChangeNotifier {
  CloudflareIpScannerController({this.onLog});

  final void Function(
    String message, {
    LogLevel level,
    bool success,
    bool progress,
  })? onLog;

  void _log(
    String message, {
    LogLevel level = LogLevel.info,
    bool success = false,
    bool progress = false,
  }) {
    onLog?.call(message, level: level, success: success, progress: progress);
  }

  CloudflareScannerSettings settings = const CloudflareScannerSettings();
  final List<CloudflareScanResult> results = <CloudflareScanResult>[];
  final List<CloudflareScanResult> savedFavorites = <CloudflareScanResult>[];

  ScannerSortColumn sortColumn = ScannerSortColumn.latency;
  bool sortAscending = true;

  bool isRunning = false;
  bool isPaused = false;
  int scannedCount = 0;
  int totalPlanned = 0;
  DateTime? startedAt;
  ScannerRunToken? _token;
  Timer? _tickTimer;
  bool _disposed = false;

  static const String _favPrefKey = 'oryvex_saved_clean_ips_v1';
  static const String _favDbName = 'saved_clean_ips';

  double get ipsPerSecond {
    final start = startedAt;
    if (start == null || scannedCount == 0) return 0;
    final secs = DateTime.now().difference(start).inMilliseconds / 1000.0;
    return secs <= 0 ? 0 : scannedCount / secs;
  }

  Duration get elapsed => startedAt == null ? Duration.zero : DateTime.now().difference(startedAt!);

  Future<void> init({int? socksPort}) async {
    await CloudflareIpRangesService.loadBuiltinAsset();
    unawaited(CloudflareIpRangesService.refreshInBackground(socksPort: socksPort));
    await _loadFavorites();
    _notify();
  }

  void updateSettings(CloudflareScannerSettings next) {
    settings = next;
    _notify();
  }

  void setSort(ScannerSortColumn col) {
    if (sortColumn == col) {
      sortAscending = !sortAscending;
    } else {
      sortColumn = col;
      sortAscending = col != ScannerSortColumn.downloadMbps;
    }
    _sortResults();
    _notify();
  }

  Future<void> toggleFavorite(CloudflareScanResult item) async {
    final idx = savedFavorites.indexWhere((e) => e.ip == item.ip && e.port == item.port);
    if (idx >= 0) {
      savedFavorites.removeAt(idx);
      _log('Removed ${item.endpoint} from favorite Clean IPs.');
    } else {
      savedFavorites.insert(0, item);
      _log('Saved ${item.endpoint} (${item.latencyMs} ms) to favorite Clean IPs.', success: true);
    }
    await _saveFavorites();
    _notify();
  }

  bool isFavorite(CloudflareScanResult item) =>
      savedFavorites.any((e) => e.ip == item.ip && e.port == item.port);

  Future<void> startScan() async {
    if (isRunning) return;
    results.clear();
    scannedCount = 0;
    isRunning = true;
    isPaused = false;
    startedAt = DateTime.now();

    final token = ScannerRunToken();
    _token = token;

    final targets = CloudflareScannerEngine.buildTargets(
      settings,
      CloudflareIpRangesService.current,
    );
    totalPlanned = settings.stopMode == ScannerStopMode.fixedScanCount
        ? math.min(settings.fixedScanCount, targets.length)
        : targets.length;
    _notify();

    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!_disposed && isRunning) _notify();
    });

    var nextIdx = 0;
    final workerCount = math.min(settings.concurrency, math.max(1, targets.length));
    _log(
      'Starting Cloudflare IP scan: $totalPlanned target(s), $workerCount worker(s), SNI=${settings.customSni}, maxPing=${settings.maxLatencyMs} ms.',
      progress: true,
    );

    Future<void> worker() async {
      while (!token.isCancelled) {
        await token.waitIfPaused();
        if (token.isCancelled) break;
        if (settings.stopMode == ScannerStopMode.targetGoodCount &&
            results.length >= settings.targetGoodCount) {
          token.cancel();
          break;
        }
        if (settings.stopMode == ScannerStopMode.fixedScanCount &&
            scannedCount >= settings.fixedScanCount) {
          token.cancel();
          break;
        }
        if (nextIdx >= targets.length) break;
        final (ip, port) = targets[nextIdx++];
        final res = await CloudflareScannerEngine.probeEndpoint(
          ip: ip,
          port: port,
          settings: settings,
          token: token,
        );
        if (token.isCancelled) break;
        scannedCount++;
        if (res != null) {
          results.add(res);
          _sortResults();
          final spd = res.downloadMbps != null ? ' · ${res.downloadMbps!.toStringAsFixed(1)} Mbps' : '';
          _log(
            'Clean IP #${results.length}: ${res.endpoint} (${res.latencyMs} ms · jitter ${res.jitterMs.toStringAsFixed(1)} ms · loss ${res.packetLossPct.toStringAsFixed(0)}%$spd)',
            success: true,
          );
          if (settings.stopMode == ScannerStopMode.targetGoodCount &&
              results.length >= settings.targetGoodCount) {
            token.cancel();
          }
        } else if (scannedCount % 25 == 0) {
          _log(
            'Progress: $scannedCount/$totalPlanned scanned · ${results.length} clean found (${ipsPerSecond.toStringAsFixed(1)} IP/s)',
            progress: true,
          );
        }
      }
    }

    await Future.wait<void>(List<Future<void>>.generate(workerCount, (_) => worker()));

    _tickTimer?.cancel();
    _tickTimer = null;
    isRunning = false;
    isPaused = false;
    _token = null;
    final best = results.isNotEmpty ? ' · best: ${results.first.endpoint} (${results.first.latencyMs} ms)' : '';
    _log(
      'Scan finished in ${elapsed.inSeconds}s: ${results.length} clean IP(s) found out of $scannedCount scanned$best.',
      success: results.isNotEmpty,
      level: results.isNotEmpty ? LogLevel.info : LogLevel.warn,
    );
    _notify();
  }

  void togglePause() {
    final t = _token;
    if (!isRunning || t == null) return;
    if (t.isPaused) {
      t.resume();
      isPaused = false;
      _log('IP scan resumed.', progress: true);
    } else {
      t.pause();
      isPaused = true;
      _log('IP scan paused ($scannedCount scanned, ${results.length} clean).', level: LogLevel.warn);
    }
    _notify();
  }

  void stopScan() {
    if (isRunning) {
      _log('IP scan stopped by user ($scannedCount scanned, ${results.length} clean).', level: LogLevel.warn);
    }
    _token?.cancel();
    isRunning = false;
    isPaused = false;
    _tickTimer?.cancel();
    _tickTimer = null;
    _notify();
  }

  void _sortResults() {
    results.sort((a, b) {
      final int cmp = switch (sortColumn) {
        ScannerSortColumn.latency => a.latencyMs.compareTo(b.latencyMs),
        ScannerSortColumn.jitter => a.jitterMs.compareTo(b.jitterMs),
        ScannerSortColumn.packetLoss => a.packetLossPct.compareTo(b.packetLossPct),
        ScannerSortColumn.downloadMbps =>
          (a.downloadMbps ?? -1).compareTo(b.downloadMbps ?? -1),
      };
      return sortAscending ? cmp : -cmp;
    });
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_favPrefKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is List) {
        savedFavorites
          ..clear()
          ..addAll(list
              .whereType<Map<String, dynamic>>()
              .map(CloudflareScanResult.fromJson)
              .whereType<CloudflareScanResult>());
      }
    } catch (_) {}
  }

  Future<void> _saveFavorites() async {
    final raw = jsonEncode(savedFavorites.map((e) => e.toJson()).toList());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_favPrefKey, raw);
    } catch (_) {}
    try {
      await OryvexDb.writeRaw(_favDbName, raw);
    } catch (_) {}
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopScan();
    super.dispose();
  }
}
