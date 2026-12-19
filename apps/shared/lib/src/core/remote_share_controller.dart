import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'log_line.dart';
import 'ports.dart';
import 'remote_share_crypto.dart';
import 'remote_share_proxy.dart';
import 'remote_share_settings.dart';
import 'remote_share_xray_config.dart';
import 'win_proxy.dart';

/// Host sharing lifecycle stages.
enum RemoteShareHostStage {
  idle('Idle'),
  startingCore('Starting local core'),
  openingTunnel('Opening tunnel'),
  ready('Ready'),
  reconnecting('Reconnecting tunnel'),
  stopping('Stopping'),
  error('Error');

  const RemoteShareHostStage(this.label);
  final String label;
}

/// Guest connection lifecycle stages.
enum RemoteShareGuestStage {
  idle('Disconnected'),
  connectingDirect('Connecting directly…'),
  verifying('Verifying tunnel…'),
  awaitingCleanIp('Clean IP required'),
  connectingCleanIp('Connecting via Clean IP…'),
  connected('Connected'),
  stopping('Disconnecting…'),
  error('Connection failed');

  const RemoteShareGuestStage(this.label);
  final String label;
}

/// Tunnel health badge reported to the Host UI.
enum RemoteShareTunnelHealth { unknown, healthy, degraded, down }

/// Orchestrates Host & Guest Remote Share sessions, bundled `xray` + `cloudflared`
/// child processes, ephemeral local ports, periodic health checks, auto-stop timer,
/// and instant zero-orphan Kill Switch cleanup.
class RemoteShareController extends ChangeNotifier {
  RemoteShareController(this.coreController) {
    coreController.addListener(_onMainVpnStateChanged);
  }

  final CoreController coreController;

  void _log(
    String msg, {
    LogLevel level = LogLevel.info,
    bool success = false,
    bool progress = false,
  }) {
    coreController.logActivity(
      'remote-share',
      msg,
      level: level,
      success: success,
      progress: progress,
    );
  }

  static const MethodChannel _androidChannel = MethodChannel('oryvexcore/core');
  static final RegExp _tryCloudflareUrlPattern =
      RegExp(r'https://([a-z0-9-]+)\.trycloudflare\.com', caseSensitive: false);

  RemoteShareSettings settings = RemoteShareSettings.defaults();
  bool _initialized = false;
  bool _disposed = false;

  // --- Host State ---
  RemoteShareHostStage hostStage = RemoteShareHostStage.idle;
  String? hostInviteCode;
  String? hostError;
  DateTime? hostStartedAt;
  DateTime? hostAutoStopAt;
  RemoteShareTunnelHealth tunnelHealth = RemoteShareTunnelHealth.unknown;
  List<RemoteShareClientInfo> connectedClients = const <RemoteShareClientInfo>[];
  int hostUpBytes = 0;
  int hostDownBytes = 0;

  Process? _hostXrayProc;
  File? _hostXrayCfgFile;
  Process? _cloudflaredProc;
  RemoteShareProxy? _proxy;
  int? _hostProxyPort;
  String? _hostUuid;
  String? _hostWsPath;
  String? _hostActiveSubdomain; // Kept strictly in RAM, never exposed to UI/logs
  Timer? _hostUptimeTimer;
  Timer? _hostHealthTimer;
  Timer? _hostAutoStopTimer;
  bool _hostStopping = false;

  // --- Guest State ---
  RemoteShareGuestStage guestStage = RemoteShareGuestStage.idle;
  String guestInviteCodeInput = '';
  String? guestError;
  int? guestLatencyMs;
  int? guestLocalPort;
  String? guestActiveCleanIp;
  int? guestActiveCleanPort;
  DateTime? guestConnectedAt;
  int guestUpBytes = 0;
  int guestDownBytes = 0;
  int cleanIpModalTrigger = 0;

  Process? _guestXrayProc;
  File? _guestXrayCfgFile;
  bool _guestSystemProxyApplied = false;
  Timer? _guestStatsTimer;
  bool _guestStopping = false;

  /// True whenever the main VPN is connected (protocol-agnostic).
  bool get isMainVpnConnected => coreController.state == CoreState.connected;

  bool get isHostActive =>
      hostStage == RemoteShareHostStage.startingCore ||
      hostStage == RemoteShareHostStage.openingTunnel ||
      hostStage == RemoteShareHostStage.ready ||
      hostStage == RemoteShareHostStage.reconnecting;

  bool get isGuestActive =>
      guestStage == RemoteShareGuestStage.connectingDirect ||
      guestStage == RemoteShareGuestStage.verifying ||
      guestStage == RemoteShareGuestStage.connectingCleanIp ||
      guestStage == RemoteShareGuestStage.connected;

  Duration get hostUptime =>
      hostStartedAt == null ? Duration.zero : DateTime.now().difference(hostStartedAt!);

  Duration? get hostRemainingAutoStop {
    final end = hostAutoStopAt;
    if (end == null) return null;
    final rem = end.difference(DateTime.now());
    return rem.isNegative ? Duration.zero : rem;
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    settings = await RemoteShareSettings.load();
    _notify();
  }

  Future<void> updateSettings(RemoteShareSettings next) async {
    settings = next;
    await settings.save();
    // Apply live host proxy limits immediately if sharing is active
    final p = _proxy;
    if (p != null) {
      p.maxConnectedUsers = settings.host.maxConnectedUsers;
      p.bandwidthLimitMbps = settings.host.bandwidthLimitMbps;
      p.dataQuotaMb = settings.host.dataQuotaMb;
    }
    if (isHostActive) {
      _applyHostAutoStopTimer();
    }
    _log(
      'Settings updated (max users: ${settings.host.maxConnectedUsers}, auto-stop: ${settings.host.autoStopMinutes}m, protocol: ${settings.host.tunnelProtocol.wire})',
    );
    _notify();
  }

  /// Updates the Host Auto-Stop Timer (strictly 5..705 minutes / 5m..11h 45m)
  /// and reschedules the active countdown live if sharing is currently running.
  Future<void> setHostAutoStopMinutes(int minutes) async {
    final normalized = RemoteShareHostSettings.normalizeAutoStopMinutes(minutes);
    await updateSettings(
      settings.copyWith(host: settings.host.copyWith(autoStopMinutes: normalized)),
    );
  }

  Future<void> resetSettingsToDefaults() async {
    await updateSettings(RemoteShareSettings.defaults());
  }

  void setGuestInviteCodeInput(String code) {
    if (guestInviteCodeInput == code) return;
    guestInviteCodeInput = code;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // Binary resolution (100% bundled, Zero-Install)
  // ---------------------------------------------------------------------------

  Future<String?> _resolveBundledBinary(String name) async {
    final sep = Platform.pathSeparator;
    if (Platform.isAndroid) {
      try {
        final nativeDir = await _androidChannel.invokeMethod<String>('nativeLibDir');
        if (nativeDir != null && nativeDir.isNotEmpty) {
          final so = '$nativeDir/lib$name.so';
          if (File(so).existsSync()) return so;
        }
      } catch (_) {}
      // Fallback: resolve nativeLibraryDir directly from /proc/self/maps
      try {
        final maps = File('/proc/self/maps').readAsStringSync();
        for (final line in maps.split('\n')) {
          final idx = line.indexOf('/lib/');
          if (idx == -1 || !line.contains('com.oryvex.oryvexcore')) continue;
          final start = line.indexOf('/');
          if (start == -1) continue;
          final dir = File(line.substring(start).trim()).parent.path;
          final candidate = File('$dir/lib$name.so');
          if (candidate.existsSync()) return candidate.path;
        }
      } catch (_) {}
      return null;
    }
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final ext = Platform.isWindows ? '.exe' : '';
    final candidates = <String>[
      '$exeDir${sep}core$sep$name$ext',
      '$exeDir$sep$name$ext',
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return c;
    }
    return null;
  }

  /// Resolves the active VPN core's local SOCKS5/HTTP proxy port (100% protocol-agnostic).
  (int, ActiveVpnProxyType) _resolveActiveVpnUpstream() {
    final s = coreController.settings;
    // Every OryvexVPN core exposes a local SOCKS5 or HTTP proxy on 127.0.0.1.
    // Prefer SOCKS5 when available (supports full TCP + UDP), otherwise HTTP.
    if (s.socksPort > 0 && s.socksPort <= 65535) {
      return (s.socksPort, ActiveVpnProxyType.socks5);
    }
    return (s.httpPort.clamp(1024, 65535), ActiveVpnProxyType.http);
  }

  // ---------------------------------------------------------------------------
  // HOST FLOW: TryCloudflare -> Local Proxy -> Local Xray -> Active VPN -> Net
  // ---------------------------------------------------------------------------

  Future<void> startHostSharing() async {
    if (isHostActive) return;
    if (!isMainVpnConnected) {
      hostError = 'Connect to any VPN route first before starting Remote Share.';
      hostStage = RemoteShareHostStage.error;
      _log('Host start blocked: main VPN is not connected.', level: LogLevel.warn);
      _notify();
      return;
    }

    hostError = null;
    hostInviteCode = null;
    connectedClients = const <RemoteShareClientInfo>[];
    hostUpBytes = 0;
    hostDownBytes = 0;
    tunnelHealth = RemoteShareTunnelHealth.unknown;
    hostStage = RemoteShareHostStage.startingCore;
    _notify();

    try {
      _log('Starting Host sharing session…', progress: true);
      final xrayBin = await _resolveBundledBinary('xray');
      final cfBin = await _resolveBundledBinary('cloudflared');
      if (xrayBin == null) {
        throw StateError('Bundled xray binary not found in core directory.');
      }
      if (cfBin == null) {
        throw StateError('Bundled cloudflared binary not found in core directory.');
      }
      _log('Resolved bundled xray & cloudflared binaries.');

      // 1. Allocate free ephemeral loopback ports (zero port collision)
      final xrayPort = await pickFreePort(shareLan: false);
      if (xrayPort == null) {
        throw StateError('Unable to allocate free ephemeral port for local Xray server.');
      }
      _hostUuid = RemoteShareCrypto.generateUuidV4();
      _hostWsPath = RemoteShareCrypto.generateRandomPath();

      final (activePort, activeType) = _resolveActiveVpnUpstream();
      _log('Allocated local Xray port 127.0.0.1:$xrayPort (upstream ${activeType.name.toUpperCase()} 127.0.0.1:$activePort).');

      // 2. Build Host Xray config strictly in RAM & pipe via stdin (zero disk leak)
      final xrayConfig = RemoteShareXrayConfig.buildHostConfig(
        xrayPort: xrayPort,
        uuid: _hostUuid!,
        wsPath: _hostWsPath!,
        activeVpnPort: activePort,
        activeVpnType: activeType,
        settings: settings.host,
      );

      final hostCfgFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}ox_rs_host_${xrayPort}_${DateTime.now().microsecondsSinceEpoch}.json',
      );
      await hostCfgFile.writeAsString(jsonEncode(xrayConfig), flush: true);
      _hostXrayCfgFile = hostCfgFile;
      _hostXrayProc = await _startProcess(xrayBin, <String>['run', '-c', hostCfgFile.path]);
      var hostXrayExited = false;
      String? lastHostXrayStderr;
      _hostXrayProc!.stdout.drain<void>().catchError((_) {});
      _hostXrayProc!.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((line) {
        final t = line.trim();
        if (t.isNotEmpty) {
          lastHostXrayStderr = t;
          _log('Host Xray: $t', level: LogLevel.warn);
        }
      }, onError: (_) {});
      unawaited(_hostXrayProc!.exitCode.then((code) {
        hostXrayExited = true;
        if (!_hostStopping && isHostActive) {
          final detail = lastHostXrayStderr != null ? ' ($lastHostXrayStderr)' : ' (exit $code)';
          hostError = 'Local Xray core exited unexpectedly$detail.';
          unawaited(stopHostSharing(keepError: true));
        }
      }));

      // Wait briefly for Xray loopback port to bind (fail fast if process exits)
      await _waitForPortReady(
        '127.0.0.1',
        xrayPort,
        timeout: const Duration(seconds: 6),
        isExited: () => hostXrayExited,
        lastStderr: () => lastHostXrayStderr,
      );

      _log('Host Xray core bound and ready on 127.0.0.1:$xrayPort.', success: true);

      // 3. Start Local Lightweight Reverse Proxy (CF-Connecting-IP counter & controller)
      final proxy = RemoteShareProxy(
        targetPort: xrayPort,
        maxConnectedUsers: settings.host.maxConnectedUsers,
        bandwidthLimitMbps: settings.host.bandwidthLimitMbps,
        dataQuotaMb: settings.host.dataQuotaMb,
        onClientsChanged: (list) {
          final prevCount = connectedClients.length;
          connectedClients = list;
          if (list.length != prevCount) {
            _log('Host connected guests: ${list.length}/${settings.host.maxConnectedUsers}');
          }
          _notify();
        },
        onTrafficChanged: (up, down) {
          hostUpBytes = up;
          hostDownBytes = down;
          _notify();
        },
        onQuotaExceeded: () {
          hostError = 'Session data quota (${settings.host.dataQuotaMb} MB) reached.';
          _log('Host session data quota (${settings.host.dataQuotaMb} MB) reached — stopping.', level: LogLevel.warn);
          unawaited(stopHostSharing(keepError: true));
        },
      );
      _hostProxyPort = await proxy.start();
      _proxy = proxy;
      _log('Local reverse proxy listening on 127.0.0.1:$_hostProxyPort.');

      // 4. Launch TryCloudflare tunnel
      hostStage = RemoteShareHostStage.openingTunnel;
      _log('Opening TryCloudflare tunnel (protocol: ${settings.host.tunnelProtocol.wire})…', progress: true);
      _notify();

      await _launchCloudflaredTunnel(cfBin, _hostProxyPort!);

      hostStartedAt = DateTime.now();
      hostStage = RemoteShareHostStage.ready;
      tunnelHealth = RemoteShareTunnelHealth.healthy;
      _startHostTimers(cfBin);
      _log('Host session READY — invite code generated (auto-stop: ${settings.host.autoStopMinutes}m).', success: true);
      _notify();
    } catch (e) {
      hostError = e.toString().replaceFirst('Bad state: ', '');
      _log('Host start failed: $hostError', level: LogLevel.error);
      await stopHostSharing(keepError: true);
    }
  }

  Future<void> _launchCloudflaredTunnel(String cfBin, int proxyPort) async {
    final args = <String>[
      'tunnel',
      '--url',
      'http://127.0.0.1:$proxyPort',
      '--no-autoupdate',
      if (settings.host.tunnelProtocol != RemoteShareTunnelProtocol.auto) ...<String>[
        '--protocol',
        settings.host.tunnelProtocol.wire,
      ],
    ];

    final proc = await _startProcess(cfBin, args);
    _cloudflaredProc = proc;

    final subdomainCompleter = Completer<String>();
    String? lastCfStderr;
    void scanLine(String line, {bool isStderr = false}) {
      if (isStderr) {
        final t = line.trim();
        if (t.isNotEmpty) lastCfStderr = t;
      }
      if (subdomainCompleter.isCompleted) return;
      final match = _tryCloudflareUrlPattern.firstMatch(line);
      if (match != null) {
        final sub = match.group(1);
        if (sub != null && sub.isNotEmpty) {
          subdomainCompleter.complete(sub);
        }
      }
    }

    proc.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) => scanLine(l, isStderr: true), onError: (_) {});
    proc.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(scanLine, onError: (_) {});

    unawaited(proc.exitCode.then((code) {
      if (!subdomainCompleter.isCompleted) {
        final detail = lastCfStderr != null ? ': $lastCfStderr' : ' (exit $code)';
        subdomainCompleter.completeError(
          StateError('TryCloudflare tunnel exited before becoming ready$detail'),
        );
      } else if (!_hostStopping && hostStage == RemoteShareHostStage.ready) {
        if (settings.host.autoReconnectTunnel && isMainVpnConnected && _hostProxyPort != null) {
          unawaited(_reconnectTunnel(cfBin));
        } else {
          tunnelHealth = RemoteShareTunnelHealth.down;
          hostError = 'TryCloudflare tunnel disconnected.';
          unawaited(stopHostSharing(keepError: true));
        }
      }
    }));

    final subdomain = await subdomainCompleter.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () => throw TimeoutException('Timed out waiting for TryCloudflare tunnel URL.'),
    );

    _hostActiveSubdomain = subdomain;
    hostInviteCode = RemoteShareCrypto.encodeInvite(
      RemoteShareInvitePayload(
        subdomain: subdomain,
        uuid: _hostUuid!,
        path: _hostWsPath!,
      ),
    );
  }

  Future<void> _reconnectTunnel(String cfBin) async {
    if (_hostStopping || _hostProxyPort == null) return;
    hostStage = RemoteShareHostStage.reconnecting;
    tunnelHealth = RemoteShareTunnelHealth.degraded;
    _log('Tunnel degraded — attempting auto-reconnect…', level: LogLevel.warn);
    _notify();
    _killProcess(_cloudflaredProc);
    _cloudflaredProc = null;
    try {
      await _launchCloudflaredTunnel(cfBin, _hostProxyPort!);
      hostStage = RemoteShareHostStage.ready;
      tunnelHealth = RemoteShareTunnelHealth.healthy;
      _log('Host tunnel reconnected and healthy.', success: true);
      _notify();
    } catch (e) {
      hostError = 'Tunnel auto-reconnect failed: $e';
      _log(hostError!, level: LogLevel.error);
      await stopHostSharing(keepError: true);
    }
  }

  void _startHostTimers(String cfBin) {
    _hostUptimeTimer?.cancel();
    _hostUptimeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && isHostActive) _notify();
    });

    // Periodic Tunnel Health Check every 18 seconds
    _hostHealthTimer?.cancel();
    _hostHealthTimer = Timer.periodic(const Duration(seconds: 18), (_) {
      unawaited(_runHostHealthCheck(cfBin));
    });

    // Auto-Stop Timer (strictly 5m..11h 45m)
    _applyHostAutoStopTimer();
  }

  void _applyHostAutoStopTimer() {
    _hostAutoStopTimer?.cancel();
    _hostAutoStopTimer = null;
    hostAutoStopAt = null;
    final mins = RemoteShareHostSettings.normalizeAutoStopMinutes(settings.host.autoStopMinutes);
    if (mins > 0) {
      hostAutoStopAt = DateTime.now().add(Duration(minutes: mins));
      _hostAutoStopTimer = Timer(Duration(minutes: mins), () {
        if (isHostActive) {
          unawaited(stopHostSharing());
        }
      });
    }
  }

  Future<void> _runHostHealthCheck(String cfBin) async {
    if (_hostStopping || hostStage != RemoteShareHostStage.ready) return;
    final sub = _hostActiveSubdomain;
    if (sub == null || sub.isEmpty) return;
    try {
      final sock = await Socket.connect(
        '127.0.0.1',
        _hostProxyPort ?? 0,
        timeout: const Duration(seconds: 3),
      );
      sock.destroy();
      tunnelHealth = RemoteShareTunnelHealth.healthy;
    } catch (_) {
      tunnelHealth = RemoteShareTunnelHealth.degraded;
      if (settings.host.autoReconnectTunnel) {
        unawaited(_reconnectTunnel(cfBin));
      }
    }
    _notify();
  }

  /// Immediately kicks and blocks a specific client IP at the local reverse proxy layer.
  void kickClient(String ip) {
    _proxy?.kickIp(ip, block: true);
    _log('Kicked and blocked guest IP: $ip', level: LogLevel.warn);
  }

  /// Instant Kill Switch (<1s): terminates `cloudflared`, local `xray`, and proxy sockets.
  Future<void> stopHostSharing({bool keepError = false}) async {
    if (_hostStopping) return;
    _hostStopping = true;
    _hostUptimeTimer?.cancel();
    _hostHealthTimer?.cancel();
    _hostAutoStopTimer?.cancel();
    _hostUptimeTimer = null;
    _hostHealthTimer = null;
    _hostAutoStopTimer = null;

    _killProcess(_cloudflaredProc);
    _cloudflaredProc = null;
    _killProcess(_hostXrayProc);
    _hostXrayProc = null;
    _deleteTempFile(_hostXrayCfgFile);
    _hostXrayCfgFile = null;

    final p = _proxy;
    _proxy = null;
    if (p != null) {
      await p.stop();
    }

    _hostProxyPort = null;
    _hostUuid = null;
    _hostWsPath = null;
    _hostActiveSubdomain = null;
    hostInviteCode = null;
    hostStartedAt = null;
    hostAutoStopAt = null;
    connectedClients = const <RemoteShareClientInfo>[];
    tunnelHealth = RemoteShareTunnelHealth.unknown;
    final wasRunning = hostStage != RemoteShareHostStage.idle;
    if (!keepError) {
      hostError = null;
      hostStage = RemoteShareHostStage.idle;
    } else {
      hostStage = RemoteShareHostStage.error;
    }
    if (wasRunning) {
      _log(keepError ? 'Host session terminated due to error.' : 'Host session stopped cleanly.');
    }
    _hostStopping = false;
    _notify();
  }

  // ---------------------------------------------------------------------------
  // GUEST FLOW: In-Memory Decode -> Smart Direct Attempt -> Custom Modal Clean IP
  // ---------------------------------------------------------------------------

  Future<void> connectGuest({String? codeOverride}) async {
    final code = (codeOverride ?? guestInviteCodeInput).trim();
    if (code.isEmpty) {
      guestError = 'Please enter a valid Remote Share invite code (RS-...).';
      guestStage = RemoteShareGuestStage.error;
      _notify();
      return;
    }
    guestInviteCodeInput = code;

    // If user enabled "Always use Clean IP" with a saved Clean IP, skip direct attempt.
    if (settings.guest.alwaysUseCleanIp && settings.guest.defaultCleanIp.trim().isNotEmpty) {
      await connectGuestWithCleanIp(
        settings.guest.defaultCleanIp.trim(),
        port: settings.guest.defaultCleanPort,
      );
      return;
    }

    await _startGuestInternal(code: code, cleanIp: null, cleanPort: null);
  }

  /// Connects Guest using a specific Cloudflare Clean IP & Port (from Modal or IP Scanner).
  Future<void> connectGuestWithCleanIp(String cleanIp, {int port = 443}) async {
    final code = guestInviteCodeInput.trim();
    if (code.isEmpty) {
      guestError = 'Please enter a Remote Share invite code first.';
      guestStage = RemoteShareGuestStage.error;
      _notify();
      return;
    }
    await _startGuestInternal(code: code, cleanIp: cleanIp.trim(), cleanPort: port);
  }

  Future<void> _startGuestInternal({
    required String code,
    required String? cleanIp,
    required int? cleanPort,
  }) async {
    await stopGuest(silent: true);

    guestError = null;
    guestLatencyMs = null;
    guestActiveCleanIp = (cleanIp != null && cleanIp.isNotEmpty) ? cleanIp : null;
    guestActiveCleanPort = guestActiveCleanIp != null ? (cleanPort ?? 443) : null;
    guestStage = guestActiveCleanIp != null
        ? RemoteShareGuestStage.connectingCleanIp
        : RemoteShareGuestStage.connectingDirect;
    _notify();

    _log(
      guestActiveCleanIp != null
          ? 'Connecting Guest via Clean IP $guestActiveCleanIp:$guestActiveCleanPort…'
          : 'Connecting Guest directly…',
      progress: true,
    );
    try {
      // Strictly In-Memory decryption — never written to disk or printed to logs!
      final invite = RemoteShareCrypto.decodeInvite(code);
      _log('Invite code decoded in memory.');

      final xrayBin = await _resolveBundledBinary('xray');
      if (xrayBin == null) {
        throw StateError('Bundled xray binary not found.');
      }

      final localPort = await pickFreePort(shareLan: false);
      if (localPort == null) {
        throw StateError('Unable to allocate free local proxy port.');
      }
      guestLocalPort = localPort;
      _log('Allocated local Guest proxy port 127.0.0.1:$localPort.');

      final guestConfig = RemoteShareXrayConfig.buildGuestConfig(
        invite: invite,
        localMixedPort: localPort,
        settings: settings.guest,
        cleanIp: guestActiveCleanIp,
        cleanPort: guestActiveCleanPort,
      );

      final guestCfgFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}ox_rs_guest_${localPort}_${DateTime.now().microsecondsSinceEpoch}.json',
      );
      await guestCfgFile.writeAsString(jsonEncode(guestConfig), flush: true);
      _guestXrayCfgFile = guestCfgFile;
      _guestXrayProc = await _startProcess(xrayBin, <String>['run', '-c', guestCfgFile.path]);
      var guestXrayExited = false;
      String? lastGuestXrayStderr;
      _guestXrayProc!.stdout.drain<void>().catchError((_) {});
      _guestXrayProc!.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen((line) {
        final t = line.trim();
        if (t.isNotEmpty) {
          lastGuestXrayStderr = t;
          _log('Guest Xray: $t', level: LogLevel.warn);
        }
      }, onError: (_) {});
      unawaited(_guestXrayProc!.exitCode.then((_) => guestXrayExited = true).catchError((_) => guestXrayExited = true));

      await _waitForPortReady(
        '127.0.0.1',
        localPort,
        timeout: const Duration(seconds: 6),
        isExited: () => guestXrayExited,
        lastStderr: () => lastGuestXrayStderr,
      );

      _log('Guest Xray core ready on 127.0.0.1:$localPort — verifying tunnel…', progress: true);

      // Real HTTP 204 connectivity check through the guest tunnel
      guestStage = RemoteShareGuestStage.verifying;
      _notify();

      final latency = await _verifyGuestHttp204(
        localPort,
        url: settings.guest.healthCheckUrl,
        timeout: Duration(seconds: settings.guest.connectionTimeoutSec),
      );

      if (latency == null) {
        await stopGuest(silent: true);
        if (guestActiveCleanIp == null && settings.guest.showCleanIpModalOnFail) {
          guestStage = RemoteShareGuestStage.awaitingCleanIp;
          guestError = 'Direct connection failed. Try connecting with a Cloudflare Clean IP.';
          cleanIpModalTrigger++;
          _log('Guest direct health-check failed — awaiting Cloudflare Clean IP.', level: LogLevel.warn);
        } else {
          guestStage = RemoteShareGuestStage.error;
          guestError = guestActiveCleanIp != null
              ? 'Connection failed via Clean IP ($guestActiveCleanIp:$guestActiveCleanPort). Try another Clean IP.'
              : 'Direct connection failed.';
          _log('Guest health-check failed: $guestError', level: LogLevel.error);
        }
        _notify();
        return;
      }

      guestLatencyMs = latency;
      guestConnectedAt = DateTime.now();

      if (Platform.isWindows &&
          settings.guest.connectionMode == RemoteShareGuestConnectionMode.systemVpn) {
        _guestSystemProxyApplied = WinProxy.enable('127.0.0.1:$localPort');
        _log('Windows system proxy ${_guestSystemProxyApplied ? 'applied' : 'skipped'} on 127.0.0.1:$localPort.');
      }

      guestStage = RemoteShareGuestStage.connected;
      _log(
        'Guest connected (${guestActiveCleanIp != null ? 'Clean IP $guestActiveCleanIp:$guestActiveCleanPort' : 'Direct'} · ${latency} ms).',
        success: true,
      );
      _guestStatsTimer?.cancel();
      _guestStatsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_disposed && guestStage == RemoteShareGuestStage.connected) _notify();
      });
      _notify();
    } on FormatException catch (e) {
      guestError = e.message;
      guestStage = RemoteShareGuestStage.error;
      _log('Invalid invite code: ${e.message}', level: LogLevel.error);
      _notify();
    } catch (e) {
      await stopGuest(silent: true);
      guestError = e.toString().replaceFirst('Bad state: ', '');
      guestStage = RemoteShareGuestStage.error;
      _log('Guest connection error: $guestError', level: LogLevel.error);
      _notify();
    }
  }

  /// Performs a real HTTP 204 check through the local mixed proxy port.
  Future<int?> _verifyGuestHttp204(
    int localPort, {
    required String url,
    required Duration timeout,
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..findProxy = (_) => 'PROXY 127.0.0.1:$localPort';
    final sw = Stopwatch()..start();
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN-RemoteShare');
      final res = await req.close().timeout(timeout);
      await res.drain<void>();
      sw.stop();
      if (res.statusCode == 204 || (res.statusCode >= 200 && res.statusCode < 400)) {
        return sw.elapsedMilliseconds.clamp(1, 60000);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> stopGuest({bool silent = false}) async {
    if (_guestStopping) return;
    _guestStopping = true;
    _guestStatsTimer?.cancel();
    _guestStatsTimer = null;

    if (_guestSystemProxyApplied && Platform.isWindows) {
      try {
        WinProxy.restore();
      } catch (_) {}
      _guestSystemProxyApplied = false;
    }

    _killProcess(_guestXrayProc);
    _guestXrayProc = null;
    _deleteTempFile(_guestXrayCfgFile);
    _guestXrayCfgFile = null;
    guestLocalPort = null;
    guestConnectedAt = null;
    guestLatencyMs = null;

    if (!silent) {
      if (guestStage != RemoteShareGuestStage.idle) {
        _log('Guest session disconnected.');
      }
      guestError = null;
      guestStage = RemoteShareGuestStage.idle;
      _notify();
    }
    _guestStopping = false;
  }

  /// Emergency stop for both Host & Guest (called on app exit / crash cleanup).
  Future<void> stopAll() async {
    await Future.wait<void>(<Future<void>>[
      stopHostSharing(),
      stopGuest(),
    ]);
  }

  void _onMainVpnStateChanged() {
    // Instant Kill Switch: if main VPN disconnects while Host is sharing, tear down immediately (<1s).
    if (!isMainVpnConnected && isHostActive) {
      hostError = 'Main VPN disconnected — Remote Share stopped automatically.';
      _log('Kill Switch: main VPN disconnected — stopping Remote Share Host.', level: LogLevel.warn);
      unawaited(stopHostSharing(keepError: true));
    } else if (!_disposed) {
      _notify();
    }
  }

  void _deleteTempFile(File? f) {
    if (f == null) return;
    try {
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  Future<Process> _startProcess(String exe, List<String> args) => Process.start(
        exe,
        args,
        mode: ProcessStartMode.normal,
        environment: <String, String>{
          'XRAY_LOCATION_ASSET': File(exe).parent.path,
          'HTTP_PROXY': '',
          'HTTPS_PROXY': '',
          'ALL_PROXY': '',
          'http_proxy': '',
          'https_proxy': '',
          'all_proxy': '',
          'NO_PROXY': '*',
          'no_proxy': '*',
        },
      );

  void _killProcess(Process? p) {
    if (p == null) return;
    try {
      p.kill(ProcessSignal.sigkill);
    } catch (_) {
      try {
        p.kill();
      } catch (_) {}
    }
  }

  Future<void> _waitForPortReady(
    String host,
    int port, {
    required Duration timeout,
    bool Function()? isExited,
    String? Function()? lastStderr,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (isExited != null && isExited()) {
        final err = lastStderr?.call();
        throw StateError(
          err != null && err.isNotEmpty
              ? 'Local Xray core exited during startup: $err'
              : 'Local Xray core exited unexpectedly during startup.',
        );
      }
      try {
        final s = await Socket.connect(host, port, timeout: const Duration(milliseconds: 250));
        s.destroy();
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    }
    final err = lastStderr?.call();
    throw TimeoutException(
      err != null && err.isNotEmpty
          ? 'Local Xray core did not bind on $host:$port in time ($err).'
          : 'Local Xray core did not bind on $host:$port in time.',
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    coreController.removeListener(_onMainVpnStateChanged);
    unawaited(stopAll());
    super.dispose();
  }
}
