import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'args.dart';
import 'backend.dart';
import 'network_config_service.dart';
import 'controller.dart';
import 'dns_engine.dart';
import 'mitm_engine.dart';
import 'shard_engine.dart';
import 'xray_engine.dart';
import 'settings.dart';
import 'tor_exits.dart';
import 'win_dns_backup.dart';
import 'win_proxy.dart';
import 'win_tun.dart';

@visibleForTesting
typedef FoxProcessStarterForTesting = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  required ProcessStartMode mode,
});

/// One run of the core process. Everything a run owns lives here, so a late callback from an
/// old run can never touch the state of the next one (the bug behind "connect, disconnect,
/// connect again fails until the app is restarted").
class _Session {
  _Session(
    this.run,
    this.proc, {
    this.companionProc,
    this.systemProxyHostPort,
    this.proxyOverrides = const <String>[],
    this.tunSocksPort,
    this.tunSettings,
    this.initialBypassIps = const <String>[],
  });

  final int run;
  final Process proc;
  final Process? companionProc;
  final String? systemProxyHostPort;
  final List<String> proxyOverrides;
  final int? tunSocksPort;
  final CoreSettings? tunSettings;
  final List<String> initialBypassIps;
  final Set<String> discoveredRemoteIps = <String>{};
  final exited = Completer<int?>();
  final subs = <StreamSubscription<String>>[];
  int openStreams = 2;
  bool proxyApplied = false;
  bool tunApplied = false;
  bool stopRequested = false;
  bool restoreWarningEmitted = false;
  Timer? pipeHangGuard;

  bool get alive => !exited.isCompleted;
}

/// Runs the bundled core as a child process: `<app dir>/core/oryvexcore(.exe)`.
///
/// On Windows the child is started detached-with-stdio: DETACHED_PROCESS keeps a console window
/// from popping up for a console program started by a GUI one, while its output still comes back
/// over pipes. The runner (windows/runner/main.cpp) puts the app in a kill-on-close job object, so
/// the core can never outlive the window, even after a crash.
class DesktopBackend implements CoreBackend {
  @override
  Future<List<Map<Object?, Object?>>> listInstalledApps() async => const <Map<Object?, Object?>>[];

  @override
  Future<void> showNotification({required int id, required String title, required String body, String? url}) async {
    // In-app banners display update & notice alerts directly without spawning hidden
    // hidden shell helper processes, preventing antivirus false positives.
  }

  /// Cleans up legacy VBS/PS1 background watcher files from older versions without creating
  /// Scheduled Tasks or WScript/PowerShell persistence (which trigger antivirus heuristics).
  static Future<void> ensureBackgroundUpdateTask(String currentVersion) async {
    if (!Platform.isWindows) return;
    try {
      final appData = Platform.environment['APPDATA'];
      if (appData == null || appData.isEmpty) return;
      final dir = Directory('$appData\\OryvexCore');
      if (!await dir.exists()) return;
      for (final name in const ['update_watcher.ps1', 'update_watcher.vbs']) {
        final f = File('${dir.path}\\$name');
        if (await f.exists()) {
          await f.delete();
        }
      }
    } catch (_) {}
  }

  DesktopBackend()
      : _foxExecutableForTesting = null,
        _foxDataDirectoryForTesting = null,
        _foxProcessStarterForTesting = null,
        _foxStartupAttempts = 60,
        _foxStartupDelay = const Duration(milliseconds: 250),
        _foxDetachedProcessForTesting = null;

  @visibleForTesting
  DesktopBackend.forTesting({
    String? foxExecutableForTesting,
    String? foxDataDirectoryForTesting,
    FoxProcessStarterForTesting? foxProcessStarterForTesting,
    int foxStartupAttemptsForTesting = 60,
    Duration foxStartupDelayForTesting = const Duration(milliseconds: 250),
    bool? foxDetachedProcessForTesting,
  })  : _foxExecutableForTesting = foxExecutableForTesting,
        _foxDataDirectoryForTesting = foxDataDirectoryForTesting,
        _foxProcessStarterForTesting = foxProcessStarterForTesting,
        _foxStartupAttempts = foxStartupAttemptsForTesting,
        _foxStartupDelay = foxStartupDelayForTesting,
        _foxDetachedProcessForTesting = foxDetachedProcessForTesting {
    if (foxStartupAttemptsForTesting < 1) {
      throw ArgumentError.value(foxStartupAttemptsForTesting, 'foxStartupAttemptsForTesting');
    }
  }

  final _events = StreamController<BackendEvent>.broadcast();
  final WinTun _winTun = WinTun();
  final _recent = <String>[];
  _Session? _current;
  int _dnsRun = 0;
  final _dnsRecent = <String>[];
  final _dnsSavedAdapters = <String, List<String>>{};
  final String? _foxExecutableForTesting;
  final String? _foxDataDirectoryForTesting;
  final FoxProcessStarterForTesting? _foxProcessStarterForTesting;
  final int _foxStartupAttempts;
  final Duration _foxStartupDelay;
  final bool? _foxDetachedProcessForTesting;
  Process? _foxProcess;
  Completer<int?>? _foxProcessExited;
  int _foxOpenStreams = 0;
  String? _foxDataPath;
  String? _foxToken;
  int _foxDashboardPort = 10820;
  int _foxRun = 0;
  bool _foxReadySent = false;
  bool _foxProxyApplied = false;
  bool _foxPolling = false;
  DateTime? _foxStartedAt;
  String? _foxLastGateway;
  String? _foxLastCountry;
  Timer? _foxPoll;
  Future<void>? _foxStarting;
  final _foxRecent = <String>[];

  bool get _foxUsesDetachedProcess =>
      _foxDetachedProcessForTesting ?? Platform.isWindows;

  @override
  Stream<BackendEvent> get events => _events.stream;

  @override
  bool get isAndroid => false;

  @override
  bool get supportsVpn => false;

  @override
  bool get supportsSystemProxy => Platform.isWindows;

  @override
  bool get supportsWinTun => Platform.isWindows;

  @override
  String get platformLabel => switch (Platform.operatingSystem) {
        'windows' => 'Windows',
        'linux' => 'Linux',
        final other => other,
      };

  String get _sep => Platform.pathSeparator;

  String get coreDir => '${File(Platform.resolvedExecutable).parent.path}${_sep}core';

  String get coreExe => '$coreDir$_sep${Platform.isWindows ? 'oryvexcore.exe' : 'oryvexcore'}';

  String get dataDir {
    final env = Platform.environment;
    if (Platform.isWindows) {
      final base = env['APPDATA'] ?? env['USERPROFILE'] ?? coreDir;
      return '$base${_sep}OryvexCore';
    }
    final home = env['HOME'] ?? coreDir;
    return '$home$_sep.config${_sep}oryvexcore';
  }


  @override
  Future<BackendStatus> status() async {
    if (_dnsRun != 0) {
      return BackendStatus(running: true, run: _dnsRun, lines: List.of(_dnsRecent));
    }
    if (_foxRun != 0 && _foxProcess != null) {
      return BackendStatus(running: true, run: _foxRun, lines: List.of(_foxRecent));
    }
    final s = _current;
    return BackendStatus(
      running: s != null && s.alive,
      run: s?.run ?? 0,
      lines: List.of(_recent),
    );
  }

  void _emit(_Session s, String line) {
    if (!identical(_current, s)) return; // A line from a run that was already replaced.
    _recent.add(line);
    if (_recent.length > 600) _recent.removeRange(0, _recent.length - 600);
    _events.add(LineEvent(s.run, line));

    // Track upstream remote server IPv4s seen in backend logs so Windows Full Tunnel
    // can pin kernel /32 bypass routes before startup and whenever gateways rotate.
    final useWinTun = Platform.isWindows && (s.tunSettings?.winTunMode ?? false) && s.tunSocksPort != null;
    if (useWinTun && !s.stopRequested) {
      for (final ip in WinTun.extractRemoteIpv4sFromLine(line)) {
        if (s.discoveredRemoteIps.add(ip) && (s.tunApplied || _winTun.isRunning)) {
          unawaited(_winTun.addBypassHost(ip, log: (m) => _emit(s, m)));
        }
      }
    }

    // Wait until the listener is actually bound before starting TUN or pointing Windows at it.
    if (useWinTun &&
        !s.tunApplied &&
        !s.stopRequested &&
        (line.contains('socks5 server listening on 127.0.0.1:${s.tunSocksPort}') ||
            line.contains('socks5 server listening on 0.0.0.0:${s.tunSocksPort}'))) {
      s.tunApplied = true;
      unawaited(_startWindowsTunForSession(s));
    }

    final hostPort = s.systemProxyHostPort;
    if (hostPort != null &&
        !useWinTun &&
        !s.proxyApplied &&
        !s.stopRequested &&
        line.contains('http proxy listening on $hostPort')) {
      s.proxyApplied = WinProxy.enable(hostPort, extraOverrides: s.proxyOverrides);
      final proxyLine = s.proxyApplied
          ? '[gui] system proxy set to $hostPort'
          : '[gui] could not set the system proxy';
      _recent.add(proxyLine);
      if (_recent.length > 600) _recent.removeRange(0, _recent.length - 600);
      _events.add(LineEvent(s.run, proxyLine));
    }
  }

  @override
  Future<void> start(CoreSettings settings, int run) {
    final targetRun = ++_latestRun;
    return _serial(() async {
      if (targetRun != _latestRun) return;
      await _startSerialized(settings, run, targetRun);
    });
  }

  Future<void> _startSerialized(CoreSettings settings, int run, int targetRun) async {
    if (Platform.isWindows && _current == null) await _reclaimStaleOryvexProcesses();
    if (targetRun != _latestRun) return;
    try {
      await NetworkConfigService.syncMirrorFirst(
        cachePath: '$dataDir${_sep}network-config.json',
        timeout: const Duration(seconds: 4),
        log: (m) => _events.add(LineEvent(run, m)),
      );
    } catch (_) {}
    if (targetRun != _latestRun) return;
    if (settings.xrayOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      if (targetRun != _latestRun) return;
      await _startXraySession(settings, run, targetRun);
      return;
    }
    if (settings.mitmOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      if (targetRun != _latestRun) return;
      await _startMitmSession(settings, run, targetRun);
      return;
    }
    if (settings.shardOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      if (targetRun != _latestRun) return;
      await _startShardSession(settings, run, targetRun);
      return;
    }
    if (settings.sniSpoofOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      if (targetRun != _latestRun) return;
      await _startSniSpoofSession(settings, run, targetRun);
      return;
    }
    if (settings.astralOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      if (targetRun != _latestRun) return;
      await _startAstralSession(settings, run, targetRun);
      return;
    }
    if (settings.dnsOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      if (targetRun != _latestRun) return;
      await _startDnsSession(settings, run);
      return;
    }
    if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
    if (settings.foxOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (targetRun != _latestRun) return;
      await _startFox(settings, run);
      return;
    }
    if (_foxProcess != null) await _stopFoxDaemon();
    final old = _current;
    if (old != null && old.alive) await _stopSession(old);
    if (targetRun != _latestRun) return;

    if (!File(coreExe).existsSync()) {
      throw BackendException(
          'The core is missing ($coreExe). Reinstall OryvexVPN, keeping the core folder beside the app.');
    }
    final dir = Directory(dataDir);
    try {
      if (!await dir.exists()) await dir.create(recursive: true);
    } on FileSystemException catch (e) {
      throw BackendException('Cannot create the settings folder ${dir.path}: ${e.message}');
    }

    final args = buildCoreArgs(
      settings,
      configPath: '${dir.path}${_sep}oryvexcore.toml',
      android: false,
    );

    final netCfgPath = '${dir.path}${_sep}network-config.json';
    final Process proc;
    try {
      proc = await Process.start(
        coreExe,
        args,
        workingDirectory: dir.path,
        environment: <String, String>{
          'RUST_LOG_STYLE': 'never',
          'NO_COLOR': '1',
          if (File(netCfgPath).existsSync())
            'ORYVEX_NETWORK_CONFIG': netCfgPath,
          if (Directory('${File(coreExe).parent.path}${_sep}towix-cache').existsSync())
            'ORYVEX_TOWIX_SEED_CACHE': '${File(coreExe).parent.path}${_sep}towix-cache',
        },
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      throw BackendException('Could not start the core: ${e.message}');
    }

    final proxyHostPort = Platform.isWindows && (settings.systemProxy || settings.directOnly)
        ? '127.0.0.1:${settings.httpPort}'
        : null;
    final s = _Session(run, proc, systemProxyHostPort: proxyHostPort, proxyOverrides: settings.windowsProxyOverrides, tunSocksPort: settings.socksPort, tunSettings: settings);
    _current = s;
    _recent.clear();
    // Nothing is ever typed into the core: a closed stdin keeps it from waiting on a question.
    unawaited(proc.stdin.close().catchError((_) {}));
    _emit(s, '[gui] started core (pid ${proc.pid}): oryvexcore ${args.join(' ')}');

    for (final stream in [proc.stdout, proc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) => _emit(s, line),
            onDone: () => _streamDone(s),
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(proc.exitCode.then((code) => _finish(s, code), onError: (_) => _finish(s, null)));
    }
  }

  void _streamDone(_Session s) {
    s.openStreams--;
    if (!Platform.isWindows) return;
    if (s.openStreams <= 0) {
      // A detached process has no exit code to wait on; both pipes closing means it is gone.
      _finish(s, null);
    } else if (s.openStreams == 1 && s.alive) {
      // If a grandchild (e.g. oryvex-bypass.exe) inherited one pipe handle after the parent exited,
      // verify parent PID liveness shortly so the UI never hangs in connecting/stopping.
      s.pipeHangGuard?.cancel();
      s.pipeHangGuard = Timer(const Duration(milliseconds: 1500), () {
        unawaited(_verifyDetachedAlive(s));
      });
    }
  }

  Future<void> _verifyDetachedAlive(_Session s) async {
    if (!Platform.isWindows || !s.alive) return;
    try {
      final res = await Process.run(
        'tasklist',
        <String>['/FI', 'PID eq ${s.proc.pid}', '/FO', 'CSV', '/NH'],
        runInShell: false,
      ).timeout(const Duration(seconds: 3));
      final out = (res.stdout?.toString() ?? '').trim();
      final stillRunning = out.startsWith('"') && out.contains('"${s.proc.pid}"');
      if (!stillRunning && s.alive) {
        try {
          await Process.run(
            'taskkill',
            <String>['/PID', '${s.proc.pid}', '/T', '/F'],
            runInShell: false,
          ).timeout(const Duration(seconds: 2));
        } catch (_) {}
        for (final sub in s.subs) {
          unawaited(sub.cancel());
        }
        _finish(s, null);
      }
    } catch (_) {}
  }

  Future<void> _startWindowsTunForSession(_Session s) async {
    final settings = s.tunSettings;
    final port = s.tunSocksPort;
    if (settings == null || port == null || s.stopRequested || !identical(_current, s)) return;
    final corePids = <int>[
      s.proc.pid,
      if (s.companionProc != null) s.companionProc!.pid,
    ];
    final bypassIps = <String>{
      ...s.initialBypassIps,
      ...s.discoveredRemoteIps,
    }.toList();
    final ok = await _winTun.start(
      run: s.run,
      coreDir: coreDir,
      dataDir: dataDir,
      socksPort: port,
      settings: settings,
      log: (line) => _emit(s, line),
      corePids: corePids,
      initialBypassIps: bypassIps,
    );
    if (!identical(_current, s) || s.stopRequested) {
      await _winTun.stop();
      return;
    }
    _events.add(VpnEvent(s.run, ok, ok ? null : 'Full Tunnel (TUN) could not start. Check logs or Administrator permission.'));
  }

  Future<void> _startWindowsTunForFox(
    int run,
    CoreSettings settings, {
    List<String> initialBypassIps = const <String>[],
  }) async {
    if (_foxRun != run) return;
    final foxPid = _foxProcess?.pid;
    final ok = await _winTun.start(
      run: run,
      coreDir: coreDir,
      dataDir: dataDir,
      socksPort: settings.socksPort,
      settings: settings,
      log: (line) => _emitFox(run, line),
      corePids: foxPid != null ? <int>[foxPid] : const <int>[],
      initialBypassIps: initialBypassIps,
    );
    if (_foxRun != run) {
      await _winTun.stop();
      return;
    }
    _events.add(VpnEvent(run, ok, ok ? null : 'Full Tunnel (TUN) could not start. Check logs or Administrator permission.'));
  }

  void _finish(_Session s, int? code) {
    if (!s.alive) return;
    s.pipeHangGuard?.cancel();
    s.pipeHangGuard = null;
    if (s.tunApplied) {
      s.tunApplied = false;
      unawaited(_winTun.stop());
      _events.add(VpnEvent(s.run, false));
    }
    _restoreProxy(s);
    s.exited.complete(code);
    _events.add(ExitEvent(s.run, code));
  }

  void _restoreProxy(_Session s) {
    if (!Platform.isWindows) return;
    final wasApplied = s.proxyApplied;
    final restored = WinProxy.restore();
    if (restored) {
      s.proxyApplied = false;
      if (wasApplied) _emit(s, '[gui] restored the previous Windows system proxy');
    } else if (!s.restoreWarningEmitted) {
      s.restoreWarningEmitted = true;
      _emit(s, '[gui] could not restore the Windows system proxy; recovery settings were kept for retry');
    }
  }

  Future<void> _stopSession(_Session s) async {
    if (!s.alive) return;
    s.stopRequested = true;
    if (s.tunApplied || _winTun.isRunning) {
      s.tunApplied = false;
      await _winTun.stop();
      _events.add(VpnEvent(s.run, false));
    }
    _restoreProxy(s);
    final comp = s.companionProc;
    if (comp != null) {
      try {
        if (Platform.isWindows) {
          unawaited(Process.run('taskkill', ['/PID', '${comp.pid}', '/T', '/F']).catchError((_) => ProcessResult(0, 0, '', '')));
        } else {
          comp.kill(ProcessSignal.sigterm);
        }
      } catch (_) {}
    }
    final pid = s.proc.pid;
    if (Platform.isWindows) {
      // /T takes Tor's transports down with the core. Wait for taskkill itself to
      // finish (its pipe closes when it exits) instead of guessing with a fixed delay.
      try {
        final killer = await Process.start('taskkill', ['/PID', '$pid', '/T', '/F'],
            mode: ProcessStartMode.detachedWithStdio);
        await killer.stdout.drain<void>().timeout(const Duration(seconds: 4), onTimeout: () {});
        for (final img in const <String>['astral_core.exe', 'psiphon-tunnel-core.exe']) {
          unawaited(Process.run('taskkill', ['/IM', img, '/F', '/T'], runInShell: false)
              .timeout(const Duration(seconds: 2))
              .catchError((_) => ProcessResult(0, 0, '', '')));
        }
      } catch (_) {}
    } else {
      s.proc.kill(ProcessSignal.sigterm);
    }

    await s.exited.future.timeout(const Duration(seconds: 3), onTimeout: () {
      if (Platform.isWindows) {
        Process.killPid(pid);
      } else {
        s.proc.kill(ProcessSignal.sigkill);
      }
      return null;
    });

    if (s.alive) {
      await s.exited.future.timeout(const Duration(seconds: 2), onTimeout: () => null);
    }
    if (s.alive) {
      // Its pipes are held open by something else: stop listening and call it gone.
      for (final sub in s.subs) {
        unawaited(sub.cancel());
      }
      _finish(s, null);
    }
  }

  @override
  Future<void> stop() async {
    // Invalidate any queued _startSerialized waiting behind an earlier stop/reclaim.
    _latestRun++;
    try {
      if (_dnsRun != 0) {
        await _stopDnsSession(emitExit: true);
        return;
      }
      if (_foxRun != 0) {
        await _stopFoxConnection();
        return;
      }
      final s = _current;
      if (s != null) {
        await _stopSession(s);
      }
    } finally {
      if (Platform.isWindows) {
        await _winTun.stop();
        WinProxy.restore();
      }
    }
  }

  @override
  Future<int> resetWarpIdentity() async {
    var removed = 0;
    final candidates = <String>[
      '$dataDir${_sep}oryvexcore.toml',
      '$dataDir${_sep}aether.toml',
      '$dataDir${_sep}aether-masque.toml',
      '$dataDir${_sep}aether-masque-gool.toml',
      '$dataDir${_sep}astral${_sep}aether.toml',
      '$dataDir${_sep}astral${_sep}aether-masque.toml',
      '$dataDir${_sep}astral${_sep}aether-masque-gool.toml',
    ];
    for (final p in candidates) {
      try {
        final f = File(p);
        if (await f.exists()) {
          await f.delete();
          removed++;
        }
      } catch (_) {}
    }
    return removed;
  }

  @override
  Future<AppPermissionsStatus> checkPermissions() async {
    var elevated = false;
    if (Platform.isWindows) {
      try {
        final r = await Process.run('net', const <String>['session']);
        elevated = r.exitCode == 0;
      } catch (_) {
        elevated = false;
      }
    } else {
      try {
        final r = await Process.run('id', const <String>['-u']);
        elevated = r.stdout.toString().trim() == '0';
      } catch (_) {
        elevated = false;
      }
    }
    final exeName = Platform.isWindows ? 'oryvex-snispoof.exe' : 'oryvex-snispoof';
    final sniReady = File('$coreDir$_sep$exeName').existsSync();
    return AppPermissionsStatus(
      platform: Platform.isWindows ? 'windows' : 'desktop',
      vpnGranted: true,
      notificationsGranted: true,
      batteryUnrestricted: true,
      elevatedOrRoot: elevated,
      sniSpoofNativeReady: sniReady,
      detail: elevated
          ? 'Administrator active — WinDivert SNI Spoofing ready'
          : 'Standard user — click Restart as Administrator for WinDivert SNI Spoofing',
    );
  }

  @override
  Future<bool> requestVpnPermission() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> openBatteryOptimizationSettings() async => false;

  @override
  Future<bool> requestElevatedOrRoot() async {
    if (!Platform.isWindows) return false;
    if (WinTun.isAdmin()) return true;
    final launched = WinTun.relaunchAsAdmin();
    if (launched) {
      unawaited(shutdown().timeout(const Duration(seconds: 2), onTimeout: () {}).whenComplete(() => exit(0)));
    }
    return launched;
  }

  @override
  Future<void> shutdown() async {
    await stop();
    await _stopFoxDaemon();
    if (Platform.isWindows) {
      await _winTun.stop();
      if (WinProxy.hasBackup) WinProxy.restore();
      if (WinDnsBackup.hasBackup) await WinDnsBackup.restore();
    }
  }

  void _emitDns(int run, String line) {
    if (_dnsRun != run) return;
    _dnsRecent.add(line);
    if (_dnsRecent.length > 400) _dnsRecent.removeRange(0, _dnsRecent.length - 400);
    _events.add(LineEvent(run, line));
  }



  Future<void> _lifecycle = Future<void>.value();
  int _latestRun = 0;
  Future<T> _serial<T>(Future<T> Function() fn) {
    final next = _lifecycle.then((_) => fn());
    _lifecycle = next.then((_) {}, onError: (_, __) {});
    return next;
  }


  Future<void> _reclaimStaleOryvexProcesses() async {
    if (!Platform.isWindows) return;
    const staleImages = <String>[
      'oryvexcore.exe',
      'oryvex-bypass.exe',
      'fox-core.exe',
      'oryvex-astral.exe',
      'oryvex-aether.exe',
      'oryvex-snispoof.exe',
      'astral_core.exe',
      'psiphon-tunnel-core.exe',
      'xray.exe',
      'tor.exe',
      'obfs4proxy.exe',
      'snowflake-client.exe',
      'webtunnel-client.exe',
      'sing-box.exe',
      'lyrebird.exe',
    ];
    for (final img in staleImages) {
      try {
        await Process.run('taskkill', ['/IM', img, '/F', '/T'], runInShell: false)
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  /// Returns true when a TOML identity file is empty, contains NUL bytes, is invalid UTF-8,
  /// or has malformed top-level syntax. Properly skips multiline `"""` / `'''` strings
  /// (used for `cert_pem` and `key_pem` in `aether-masque.toml`) so valid enrolled MASQUE
  /// identities are never falsely deleted.
  @visibleForTesting
  static bool isDamagedTomlBytes(List<int> bytes) {
    if (bytes.isEmpty || bytes.contains(0)) return true;
    final String text;
    try {
      text = const Utf8Decoder(allowMalformed: false).convert(bytes);
    } catch (_) {
      return true;
    }
    String? multilineDelim;
    var hasKeyValue = false;
    for (final rawLine in const LineSplitter().convert(text)) {
      final trimmed = rawLine.trim();
      if (multilineDelim != null) {
        if (trimmed.contains(multilineDelim)) {
          multilineDelim = null;
        }
        continue;
      }
      if (trimmed.isEmpty || trimmed.startsWith('#') || trimmed.startsWith('[')) {
        continue;
      }
      final eq = trimmed.indexOf('=');
      if (eq <= 0) return true;
      hasKeyValue = true;
      final rhs = trimmed.substring(eq + 1).trim();
      for (final delim in const <String>['"""', "'''"]) {
        if (rhs.startsWith(delim)) {
          final rest = rhs.substring(delim.length);
          if (!rest.contains(delim)) {
            multilineDelim = delim;
          }
          break;
        }
      }
    }
    return !hasKeyValue || multilineDelim != null;
  }

  void _syncAetherCache(Directory fromDir, Directory toDir) {
    try {
      if (!fromDir.existsSync()) return;
      if (fromDir.path == toDir.path) return;
      if (!toDir.existsSync()) toDir.createSync(recursive: true);
      for (final ent in fromDir.listSync()) {
        if (ent is! File) continue;
        final name = ent.path.split(_sep).last;
        if (name == 'aether.toml' ||
            (name.startsWith('aether-') && name.endsWith('.toml')) ||
            name.startsWith('gateway-cache') ||
            name.contains('lastconn')) {
          try {
            ent.copySync('${toDir.path}$_sep$name');
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  String? _prepareAstralEntries(String cDir, String astralDirPath) {
    final outFile = File('$astralDirPath${_sep}psiphon_entries.txt');
    if (outFile.existsSync() && outFile.lengthSync() > 1000) return outFile.path;
    final datCandidates = <String>[
      '$cDir${_sep}psiphon_servers.dat',
      '$astralDirPath${_sep}psiphon_servers.dat',
    ];
    for (final p in datCandidates) {
      final f = File(p);
      if (!f.existsSync()) continue;
      try {
        final raw = f.readAsBytesSync();
        final decoded = utf8.decode(ZLibCodec().decode(raw), allowMalformed: true);
        final obj = jsonDecode(decoded);
        if (obj is Map && obj['data'] is String) {
          final lines = (obj['data'] as String)
              .split('\n')
              .map((l) => l.trim())
              .where((l) => l.isNotEmpty)
              .toList();
          if (lines.length >= 20) {
            outFile.writeAsStringSync(lines.join('\n'), flush: true);
            return outFile.path;
          }
        }
      } catch (_) {}
    }
    return null;
  }

  Future<void> _startAstralPulseSession(
    CoreSettings settings,
    int run,
    int targetRun,
    String aetherBin,
    String psiphonBin,
    Directory astralDir,
    String cDir,
  ) async {
    final mode = settings.astralCoreMode.trim().toLowerCase();
    final host = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    final wantHttp = settings.hasHttpProxyListener(android: false);
    final region = settings.astralRegion.trim().toUpperCase();
    final rawCarrier = const <String>{'masque', 'wg', 'gool', 'mim'}.contains(settings.astralCarrier)
        ? settings.astralCarrier
        : 'masque';
    // Psiphon carries TCP only; Reverse mode refuses UDP-only WireGuard, so auto-upgrade to MASQUE H2.
    final carrier = (mode == 'reverse' && rawCarrier == 'wg') ? 'masque' : rawCarrier;
    try {
      for (final ent in astralDir.listSync()) {
        if (ent is Directory && ent.path.split(_sep).last.startsWith('store-run-')) {
          try { ent.deleteSync(recursive: true); } catch (_) {}
        }
      }
    } catch (_) {}
    final storeDir = Directory('${astralDir.path}${_sep}store-run-$run');
    if (!await storeDir.exists()) await storeDir.create(recursive: true);
    _syncAetherCache(astralDir, storeDir);

    final innerBindPort = (mode == 'chain')
        ? (await _pickRandomFreePort(avoid: <int>{settings.socksPort, settings.httpPort, settings.torPort}) ?? 18725)
        : settings.socksPort;
    if (targetRun != _latestRun) return;

    final entriesPath = _prepareAstralEntries(cDir, astralDir.path);
    final args = <String>['--bind', '$host:$innerBindPort'];
    if (mode != 'only') {
      final netSnap = NetworkConfigService.current;
      final effectiveAstralScan = (settings.astralScan == 'balanced' && netSnap.astralForceTurboWhenBalanced)
          ? netSnap.astralDefaultScan
          : settings.astralScan;
      args.addAll(['--protocol', carrier, '--scan', effectiveAstralScan, '--ip', settings.astralIp]);
      final masqueOverH2 = settings.astralTransport == 'h2' || mode == 'reverse' || settings.astralFragment;
      final aNoize = settings.astralNoize.trim().isEmpty ? 'auto' : settings.astralNoize.trim();
      final fragSize = settings.astralFragmentSize.trim().isEmpty ? '8-16' : settings.astralFragmentSize.trim();
      final fragDelay = settings.astralFragmentDelay.trim().isEmpty ? '2-10' : settings.astralFragmentDelay.trim();
      if (usesMasqueCarrier(carrier)) {
        final sni = settings.astralMasqueSni.trim().isEmpty ? 'chatgpt.com' : settings.astralMasqueSni.trim();
        args.addAll(['--masque-sni', sni]);
        if (masqueOverH2) {
          args.add('--h2');
        }
        if (settings.astralFragment) {
          args.addAll(['--fragment', '--fragment-size', fragSize, '--fragment-delay', fragDelay]);
        }
        if (!masqueOverH2 && aNoize != 'auto') {
          args.addAll(['--noize', aNoize]);
        }
      } else if (aNoize != 'auto') {
        args.addAll(['--noize', aNoize]);
      }
      args.add('--quick-reconnect');
    }
    if (mode == 'only') {
      args.add('--psiphon-only');
      if (wantHttp) args.addAll(['--psiphon-http', '$host:${settings.httpPort}']);
    } else if (mode == 'reverse') {
      args.addAll(['--psiphon-reverse', '--psiphon-bind', '127.0.0.1:0']);
      if (wantHttp) args.addAll(['--http-proxy', '$host:${settings.httpPort}']);
    } else {
      args.addAll(['--psiphon', '--psiphon-bind', '$host:${settings.socksPort}']);
      if (wantHttp) args.addAll(['--psiphon-http', '$host:${settings.httpPort}']);
    }
    final aCoreTransport = settings.astralCoreTransport.trim().isEmpty ? 'auto' : settings.astralCoreTransport.trim();
    final aCdnSets = settings.astralCdnSets.join(',');
    args.addAll(['--psiphon-mode', aCoreTransport]);
    if (aCoreTransport != 'direct' && aCdnSets.isNotEmpty) {
      args.addAll(['--psiphon-cdn-sets', aCdnSets]);
    }
    if (region.length == 2) {
      args.addAll(['--psiphon-region', region]);
    }
    if (entriesPath != null) {
      args.addAll(['--psiphon-server-entries', entriesPath]);
    }
    args.addAll(['--stats', '--stats-secs', '2', '--log-level', 'info']);

    // Keep Psiphon's datastore isolated per run in `storeDir`, while storing Astral/Aether
    // MASQUE identity files (`aether.toml`, `aether-masque.toml`, `aether-masque-gool.toml`)
    // directly in persistent `astralDir` (%APPDATA%\OryvexCore\astral) so the enrolled
    // MASQUE account is reused across restarts instead of re-provisioning every time.
    final env = <String, String>{
      'AETHER_PSIPHON_BIN': psiphonBin,
      'AETHER_PSIPHON_DIR': storeDir.path,
      'HOME': astralDir.path,
      'XDG_DATA_HOME': astralDir.path,
      if (Platform.isWindows) 'APPDATA': astralDir.path,
      if (Platform.isWindows) 'LOCALAPPDATA': astralDir.path,
      'ORYVEXCORE_WG_CONFIG': '${astralDir.path}${_sep}aether.toml',
      'ORYVEXCORE_MASQUE_CONFIG': '${astralDir.path}${_sep}aether-masque.toml',
      'NO_COLOR': '1',
      'RUST_LOG_STYLE': 'never',
      if (File('$dataDir${_sep}network-config.json').existsSync())
        'ORYVEX_NETWORK_CONFIG': '$dataDir${_sep}network-config.json',
    };

    // Pre-flight guard: remove only genuinely corrupted/NUL-padded TOML files before
    // spawning Astral Engine (multiline PEM strings in aether-masque.toml are preserved).
    for (final base in <String>{astralDir.path, storeDir.path, dataDir}) {
      for (final name in const <String>[
        'aether.toml',
        'aether-masque.toml',
        'aether-masque-gool.toml',
      ]) {
        final cfg = File('$base$_sep$name');
        if (!cfg.existsSync()) continue;
        try {
          if (isDamagedTomlBytes(cfg.readAsBytesSync())) {
            cfg.deleteSync();
          }
        } catch (_) {
          try {
            cfg.deleteSync();
          } catch (_) {}
        }
      }
    }

    final Process proc;
    try {
      proc = await Process.start(
        aetherBin,
        args,
        workingDirectory: astralDir.path,
        environment: env,
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      throw BackendException('Could not start Astral Engine: ${e.message}');
    }

    final proxyHostPort = Platform.isWindows && settings.systemProxy ? '127.0.0.1:${settings.httpPort}' : null;
    final s = _Session(
      run,
      proc,
      systemProxyHostPort: proxyHostPort,
      proxyOverrides: settings.windowsProxyOverrides,
      tunSocksPort: settings.socksPort,
      tunSettings: settings,
    );
    _current = s;
    _recent.clear();
    unawaited(proc.stdin.close().catchError((_) {}));
    _emit(s, '[*] astral: starting Astral Engine (${mode == 'only' ? 'Direct' : carrier.toUpperCase()} · ${region.isEmpty ? 'Auto' : region})');
    if (settings.effectiveAstralRelay.isNotEmpty) {
      _emit(s, '[*] astral: optional Cloudflare Relay active');
    }

    final readyCompleter = Completer<bool>();
    var exitedEarly = false;
    for (final stream in [proc.stdout, proc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) {
              final low = line.toLowerCase();
              final noiseFilters = NetworkConfigService.current.astralNoiseLogFilters;
              final isBenignAstralNoise = noiseFilters.any((f) => low.contains(f)) ||
                  (low.contains('relayhttprequest') && low.contains('context canceled'));
              if (!isBenignAstralNoise) {
                final clean = line
                    .replaceAll('Aether v', 'Astral Engine v')
                    .replaceAll('aether::', 'astral::')
                    .replaceAll(' aether]', ' astral]')
                    .replaceAll('Psiphon', 'Astral')
                    .replaceAll('psiphon', 'astral');
                _emit(s, clean);
              }
              final socksPortTag = ':${settings.socksPort}';
              final isAstralReady = low.contains('psiphon is ready') ||
                  low.contains('astral is ready') ||
                  low.contains('psiphon http proxy on') ||
                  low.contains('astral http proxy on') ||
                  low.contains('through the tunnel exit:') ||
                  ((low.contains('psiphon') || low.contains('astral')) &&
                      low.contains('listening on') &&
                      low.contains(socksPortTag)) ||
                  (low.contains('socks5 server listening') && low.contains(socksPortTag));
              if (!readyCompleter.isCompleted && isAstralReady) {
                _syncAetherCache(storeDir, astralDir);
                readyCompleter.complete(true);
              }
            },
            onDone: () {
              if (!readyCompleter.isCompleted) {
                exitedEarly = true;
                readyCompleter.complete(false);
              }
              _syncAetherCache(storeDir, astralDir);
              _streamDone(s);
            },
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(proc.exitCode.then((code) {
        _syncAetherCache(storeDir, astralDir);
        if (!readyCompleter.isCompleted) {
          exitedEarly = true;
          readyCompleter.complete(false);
        }
        _finish(s, code);
      }, onError: (_) {
        if (!readyCompleter.isCompleted) {
          exitedEarly = true;
          readyCompleter.complete(false);
        }
        _finish(s, null);
      }));
    }

    // Wait strictly for Astral Engine's explicit readiness log lines above;
    // blind TCP probing at 10s can fire before MASQUE/GOOL finishes scanning.

    var timedOut = false;
    final tunnelReady = await readyCompleter.future.timeout(
      Duration(seconds: NetworkConfigService.current.astralReadyTimeoutSec),
      onTimeout: () {
        timedOut = true;
        return false;
      },
    );
    if (identical(_current, s) && s.alive) {
      if (!tunnelReady) {
        await _stopSession(s);
        throw BackendException(
          exitedEarly && !timedOut
              ? 'Astral Engine stopped before establishing a tunnel. Check logs or try Auto region / another carrier.'
              : 'Astral Engine did not establish a tunnel within 120s. Try Auto region or another carrier.',
        );
      }
      if (wantHttp) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
    }
  }

  Future<void> _startSniSpoofSession(CoreSettings settings, int run, int targetRun) async {
    final cDir = coreDir;
    final exeName = Platform.isWindows ? 'oryvex-snispoof.exe' : 'oryvex-snispoof';
    final binPath = '$cDir$_sep$exeName';
    if (!File(binPath).existsSync()) {
      throw BackendException('SNI Spoofing engine ($exeName) is missing from $cDir. Reinstall or update OryvexVPN.');
    }

    final dir = Directory(dataDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    final spoofDir = Directory('${dir.path}${_sep}snispoof');
    if (!await spoofDir.exists()) await spoofDir.create(recursive: true);

    final snap = NetworkConfigService.current;
    final pool = <String>[
      ...settings.sniSpoofCustomScanList
          .split(RegExp(r'[\r\n,]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e.contains('.')),
      ...snap.sniSpoofScanSnis,
    ];
    final fakeSni = (settings.sniSpoofAutoSelectSni || settings.sniSpoofFakeSni.trim().isEmpty)
        ? (pool.isNotEmpty ? pool.first : snap.sniSpoofDefaultFakeSni)
        : settings.sniSpoofFakeSni.trim();
    final listenPort = settings.sniSpoofListenPort >= 1024 && settings.sniSpoofListenPort <= 65535
        ? settings.sniSpoofListenPort
        : snap.sniSpoofDefaultListenPort;

    final bool chainXray = settings.sniSpoofMode == 'xray';
    final XrayProfile? xrayProfile = chainXray ? settings.resolveSniSpoofXrayProfile() : null;
    String target;
    if (chainXray) {
      if (xrayProfile == null) {
        throw BackendException(
          'No valid Xray server config selected for SNI + Xray mode. Import or select a VLESS, VMess, Trojan, or SS config.',
        );
      }
      var resolvedHost = xrayProfile.host;
      if (InternetAddress.tryParse(resolvedHost) == null) {
        try {
          final addrs = await InternetAddress.lookup(resolvedHost).timeout(const Duration(seconds: 5));
          final v4 = addrs.where((a) => a.type == InternetAddressType.IPv4).toList();
          resolvedHost = (v4.isNotEmpty ? v4.first : addrs.first).address;
        } catch (_) {}
      }
      final formattedHost = resolvedHost.contains(':') ? '[$resolvedHost]' : resolvedHost;
      target = '$formattedHost:${xrayProfile.port}';
    } else {
      target = settings.sniSpoofTarget.trim().contains(':')
          ? settings.sniSpoofTarget.trim()
          : snap.sniSpoofDefaultTarget;
    }

    final cfgMap = <String, dynamic>{
      if (settings.sniSpoofIdleTimeoutSec > 0) 'idle_timeout': settings.sniSpoofIdleTimeoutSec,
      'buffer_size': settings.sniSpoofBufferSize,
      'graceful_shutdown_sec': settings.sniSpoofGracefulShutdownSec,
      'listeners': <Map<String, dynamic>>[
        <String, dynamic>{
          'listen': '127.0.0.1:$listenPort',
          'connect': target,
          'fake_sni': fakeSni,
          'conn_timeout_sec': settings.sniSpoofConnTimeoutSec,
          'handshake_timeout_sec': settings.sniSpoofHandshakeTimeoutSec,
          'keepalive_time_sec': settings.sniSpoofKeepaliveTimeSec,
          'keepalive_interval_sec': settings.sniSpoofKeepaliveIntervalSec,
        },
      ],
    };
    final cfgFile = File('${spoofDir.path}${_sep}config.json');
    await cfgFile.writeAsString(const JsonEncoder.withIndent('  ').convert(cfgMap));

    final Process spoofProc;
    try {
      spoofProc = await Process.start(
        binPath,
        <String>[cfgFile.path],
        workingDirectory: cDir,
        environment: <String, String>{'RUST_LOG': 'info', 'NO_COLOR': '1'},
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      throw BackendException('Could not start SNI Spoofing engine: ${e.message}');
    }

    if (chainXray && xrayProfile != null) {
      unawaited(spoofProc.stdin.close().catchError((_) {}));
      final spoofDeadline = DateTime.now().add(const Duration(seconds: 12));
      var spoofReady = false;
      while (targetRun == _latestRun && DateTime.now().isBefore(spoofDeadline)) {
        try {
          final sock = await Socket.connect('127.0.0.1', listenPort, timeout: const Duration(milliseconds: 500));
          sock.destroy();
          spoofReady = true;
          break;
        } catch (_) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
      }
      if (!spoofReady) {
        try {
          spoofProc.kill();
        } catch (_) {}
        throw BackendException(
          'SNI Spoofing listener did not open on 127.0.0.1:$listenPort. On Windows/Linux, run as Administrator/root for packet-level SNI injection.',
        );
      }

      final chainedJson = Map<String, dynamic>.from(xrayProfile.toJson());
      if ((chainedJson['sni'] as String? ?? '').isEmpty) {
        chainedJson['sni'] = xrayProfile.host;
      }
      chainedJson['host'] = '127.0.0.1';
      chainedJson['port'] = listenPort;
      final chainedProfile = XrayProfile.fromJson(chainedJson) ?? xrayProfile;

      final xrayCfgFile = File('${spoofDir.path}${_sep}xray_snispoof_config.json');
      xrayCfgFile.writeAsStringSync(
        XrayEngine.buildXrayConfig(chainedProfile, settings, android: false),
      );
      final xrayExe = Platform.isWindows ? 'xray.exe' : 'xray';
      final xrayCandidates = <String>['$cDir$_sep$xrayExe', '${dir.path}$_sep$xrayExe', xrayExe];
      var xrayBin = xrayExe;
      for (final c in xrayCandidates) {
        if (c == xrayExe || File(c).existsSync()) {
          xrayBin = c;
          break;
        }
      }
      final Process xrayProc;
      try {
        xrayProc = await Process.start(
          xrayBin,
          ['run', '-c', xrayCfgFile.path],
          workingDirectory: dir.path,
          environment: <String, String>{'XRAY_LOCATION_ASSET': cDir},
          mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
        );
      } on ProcessException catch (e) {
        try {
          spoofProc.kill();
        } catch (_) {}
        throw BackendException('Could not start chained Xray binary ($xrayExe): ${e.message}');
      }

      final proxyHostPort = Platform.isWindows && settings.systemProxy
          ? '127.0.0.1:${settings.httpPort}'
          : null;
      final s = _Session(
        run,
        xrayProc,
        companionProc: spoofProc,
        systemProxyHostPort: proxyHostPort,
        proxyOverrides: settings.windowsProxyOverrides,
        tunSocksPort: settings.socksPort,
        tunSettings: settings,
        initialBypassIps: <String>[
          if (WinTun.isBypassablePublicIpv4(xrayProfile.host)) xrayProfile.host,
        ],
      );
      _current = s;
      _recent.clear();
      unawaited(xrayProc.stdin.close().catchError((_) {}));
      _emit(s, '[*] snispoof+xray: $fakeSni -> 127.0.0.1:$listenPort -> $target (${xrayProfile.name})');

      for (final stream in [spoofProc.stdout, spoofProc.stderr]) {
        s.subs.add(stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen(
              (line) => _emit(s, '[snispoof] $line'),
              onError: (_) {},
              cancelOnError: false,
            ));
      }
      for (final stream in [xrayProc.stdout, xrayProc.stderr]) {
        s.subs.add(stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen(
              (line) => _emit(s, line),
              onDone: () => _streamDone(s),
              onError: (_) {},
              cancelOnError: false,
            ));
      }
      if (!Platform.isWindows) {
        unawaited(xrayProc.exitCode.then((code) => _finish(s, code), onError: (_) => _finish(s, null)));
      }

      final wantHttp = settings.hasHttpProxyListener(android: false);
      final socksReady = await _waitForLocalTcpReady(s, settings.socksPort, timeout: const Duration(seconds: 12));
      final httpReady = !wantHttp ||
          (socksReady && await _waitForLocalTcpReady(s, settings.httpPort, timeout: const Duration(seconds: 6)));
      if (!identical(_current, s) || !s.alive) return;
      if (!socksReady || !httpReady) {
        await _stopSession(s);
        throw BackendException('Chained Xray proxy did not open on 127.0.0.1:${settings.socksPort}.');
      }
      if (wantHttp) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
      _emit(s, '[+] snispoof+xray ready · $fakeSni -> $target');
      return;
    }

    final s = _Session(run, spoofProc);
    _current = s;
    _recent.clear();
    unawaited(spoofProc.stdin.close().catchError((_) {}));
    _emit(s, '[*] snispoof: starting raw TCP/TLS forwarder ($fakeSni -> $target on 127.0.0.1:$listenPort)');

    for (final stream in [spoofProc.stdout, spoofProc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) => _emit(s, '[snispoof] $line'),
            onDone: () => _streamDone(s),
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(spoofProc.exitCode.then((code) => _finish(s, code), onError: (_) => _finish(s, null)));
    }

    final deadline = DateTime.now().add(const Duration(seconds: 12));
    var ready = false;
    while (identical(_current, s) && s.alive && DateTime.now().isBefore(deadline)) {
      try {
        final sock = await Socket.connect('127.0.0.1', listenPort, timeout: const Duration(milliseconds: 500));
        sock.destroy();
        ready = true;
        break;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }
    if (!identical(_current, s) || !s.alive) return;
    if (!ready) {
      await _stopSession(s);
      throw BackendException(
        'SNI Spoofing listener did not open on 127.0.0.1:$listenPort. On Windows/Linux, run as Administrator/root for packet-level SNI injection.',
      );
    }
    _emit(s, '[+] snispoof TCP forwarder listening on 127.0.0.1:$listenPort -> $target (fake SNI: $fakeSni)');
  }

  Future<void> _startAstralSession(CoreSettings settings, int run, int targetRun) async {
    final dir = Directory(dataDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    final astralDir = Directory('${dir.path}${_sep}astral');
    if (!await astralDir.exists()) await astralDir.create(recursive: true);

    final cDir = File(coreExe).parent.path;
    final aetherName = Platform.isWindows ? 'oryvex-aether.exe' : 'oryvex-aether';
    final aetherBin = '$cDir$_sep$aetherName';
    final preferredCore = Platform.isWindows ? 'astral_core.exe' : 'astral_core';
    final legacyCore = Platform.isWindows ? 'psiphon-tunnel-core.exe' : 'psiphon-tunnel-core';
    final psiphonBin = File('$cDir$_sep$preferredCore').existsSync()
        ? '$cDir$_sep$preferredCore'
        : '$cDir$_sep$legacyCore';
    if (File(aetherBin).existsSync() && File(psiphonBin).existsSync()) {
      await _startAstralPulseSession(settings, run, targetRun, aetherBin, psiphonBin, astralDir, cDir);
      return;
    }
    final exeName = Platform.isWindows ? 'oryvex-astral.exe' : 'oryvex-astral';
    final astralBin = '$cDir$_sep$exeName';
    if (!File(astralBin).existsSync()) {
      throw BackendException(
        'Astral Core binary ($exeName) is missing from $cDir. Reinstall OryvexVPN to restore it.',
      );
    }

    final mode = settings.astralCoreMode.trim().toLowerCase();
    final host = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    final wantHttp = settings.hasHttpProxyListener(android: false);
    final region = settings.astralRegion.trim().toUpperCase();

    Process? carrierProc;
    int? carrierPort;

    if (mode != 'only') {
      if (!File(coreExe).existsSync()) {
        throw BackendException('The core is missing ($coreExe). Reinstall OryvexVPN.');
      }
      final pickedPort = await _pickRandomFreePort(
        avoid: <int>{settings.socksPort, settings.httpPort, settings.torPort},
      );
      if (pickedPort == null) {
        throw BackendException('Could not allocate a free local port for Astral carrier.');
      }
      carrierPort = pickedPort;
      if (targetRun != _latestRun) return;

      final carrierSettings = CoreSettings.fromJson(settings.toJson())
        ..socksPort = pickedPort
        ..httpProxy = false
        ..systemProxy = false
        ..shareLan = false;
      final carrierArgs = buildCoreArgs(
        carrierSettings,
        configPath: '${dir.path}${_sep}oryvexcore.toml',
        android: false,
      );
      try {
        carrierProc = await Process.start(
          coreExe,
          carrierArgs,
          workingDirectory: dir.path,
          environment: <String, String>{
            'RUST_LOG_STYLE': 'never',
            'NO_COLOR': '1',
            if (File('${dir.path}${_sep}network-config.json').existsSync())
              'ORYVEX_NETWORK_CONFIG': '${dir.path}${_sep}network-config.json',
          },
          mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
        );
      } on ProcessException catch (e) {
        throw BackendException('Could not start Astral carrier (${settings.astralCarrier}): ${e.message}');
      }
      unawaited(carrierProc.stdin.close().catchError((_) {}));
      var carrierSignaled = false;
      var carrierStreamsDone = 0;
      for (final st in [carrierProc.stdout, carrierProc.stderr]) {
        unawaited(
          st.transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())
              .listen(
            (line) {
              if (line.contains('listening on 127.0.0.1:$pickedPort')) {
                carrierSignaled = true;
              }
              if (targetRun == _latestRun) {
                final out = line.trimLeft().startsWith('[=] up ') ? line.trimLeft() : '[carrier] $line';
                _events.add(LineEvent(run, out));
              }
            },
            onDone: () {
              carrierStreamsDone++;
            },
          ).asFuture<void>().catchError((_) {
            carrierStreamsDone++;
          }),
        );
      }

      // Wait up to 90s for the outer carrier to finish provisioning/connecting and open SOCKS5.
      final deadline = DateTime.now().add(const Duration(seconds: 90));
      var carrierUp = false;
      while (DateTime.now().isBefore(deadline) && targetRun == _latestRun && carrierStreamsDone < 2) {
        if (carrierSignaled) {
          try {
            final sock = await Socket.connect(
              InternetAddress.loopbackIPv4,
              pickedPort,
              timeout: const Duration(milliseconds: 450),
            );
            sock.destroy();
            carrierUp = true;
            break;
          } catch (_) {}
        }
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
      if (!carrierUp || targetRun != _latestRun) {
        try {
          if (Platform.isWindows) {
            await Process.run('taskkill', ['/PID', '${carrierProc.pid}', '/T', '/F']);
          } else {
            carrierProc.kill(ProcessSignal.sigterm);
          }
        } catch (_) {}
        if (targetRun != _latestRun) return;
        throw BackendException(
          'Astral carrier (${settings.astralCarrier.toUpperCase()}) did not become ready on 127.0.0.1:$carrierPort. Try switching carrier or scan mode.',
        );
      }
    }

    try {
      for (final ent in astralDir.listSync()) {
        if (ent is Directory && ent.path.split(_sep).last.startsWith('store-run-')) {
          try { ent.deleteSync(recursive: true); } catch (_) {}
        }
      }
    } catch (_) {}
    final astralRunDir = Directory('${astralDir.path}${_sep}store-run-$run');
    if (!await astralRunDir.exists()) await astralRunDir.create(recursive: true);
    final entriesPath = _prepareAstralEntries(cDir, astralDir.path);
    final aCoreTransport = settings.astralCoreTransport.trim().isEmpty ? 'auto' : settings.astralCoreTransport.trim();
    final aCdnSets = settings.astralCdnSets.join(',');
    final astralArgs = <String>[
      '--listen', '$host:${settings.socksPort}',
      if (wantHttp) ...['--http-listen', '$host:${settings.httpPort}'],
      if (File(psiphonBin).existsSync()) ...['--psiphon-bin', psiphonBin],
      if (entriesPath != null) ...['--server-entries', entriesPath],
      '--mode', aCoreTransport,
      if (aCoreTransport != 'direct' && aCdnSets.isNotEmpty) ...['--cdn-sets', aCdnSets],
      if (carrierPort != null) ...['--upstream', '127.0.0.1:$carrierPort'],
      if (region.isNotEmpty) ...['--country', region],
      '--data-dir', astralRunDir.path,
    ];

    final Process proc;
    try {
      proc = await Process.start(
        astralBin,
        astralArgs,
        workingDirectory: astralDir.path,
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      if (carrierProc != null) {
        try {
          if (Platform.isWindows) {
            await Process.run('taskkill', ['/PID', '${carrierProc.pid}', '/T', '/F']);
          } else {
            carrierProc.kill(ProcessSignal.sigterm);
          }
        } catch (_) {}
      }
      throw BackendException('Could not start Astral Core ($exeName): ${e.message}');
    }

    final proxyHostPort = Platform.isWindows && settings.systemProxy
        ? '127.0.0.1:${settings.httpPort}'
        : null;
    final s = _Session(
      run,
      proc,
      companionProc: carrierProc,
      systemProxyHostPort: proxyHostPort,
      proxyOverrides: settings.windowsProxyOverrides,
      tunSocksPort: settings.socksPort,
      tunSettings: settings,
    );
    _current = s;
    _recent.clear();
    unawaited(proc.stdin.close().catchError((_) {}));
    _emit(s, '[*] astral: starting Astral Core (${mode == 'only' ? 'Direct' : settings.astralCarrier.toUpperCase()} · ${region.isEmpty ? 'Auto' : region})');

    final readyCompleter = Completer<bool>();
    var exitedEarly = false;
    for (final stream in [proc.stdout, proc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (line.trimLeft().startsWith('{"data":') && line.contains('"noticeType":')) return;
              _emit(s, line);
              if (line.contains('astral core tunnel ready') && !readyCompleter.isCompleted) {
                readyCompleter.complete(true);
              }
            },
            onDone: () {
              if (!readyCompleter.isCompleted) {
                exitedEarly = true;
                readyCompleter.complete(false);
              }
              _streamDone(s);
            },
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(proc.exitCode.then((code) {
        if (!readyCompleter.isCompleted) {
          exitedEarly = true;
          readyCompleter.complete(false);
        }
        _finish(s, code);
      }, onError: (_) {
        if (!readyCompleter.isCompleted) {
          exitedEarly = true;
          readyCompleter.complete(false);
        }
        _finish(s, null);
      }));
    }

    var timedOut = false;
    final tunnelReady = await readyCompleter.future.timeout(
      const Duration(seconds: 120),
      onTimeout: () {
        timedOut = true;
        return false;
      },
    );
    if (identical(_current, s) && s.alive) {
      if (!tunnelReady) {
        await _stopSession(s);
        throw BackendException(
          exitedEarly && !timedOut
              ? 'Astral Core stopped before establishing a tunnel. Check logs or try Auto region / another carrier.'
              : 'Astral Core did not establish a tunnel within 120s. Try Auto region or another carrier.',
        );
      }
      if (wantHttp) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
    }
  }

  Future<void> _startMitmSession(CoreSettings settings, int run, int targetRun) async {
    final dir = Directory(dataDir);
    if (!await dir.exists()) await dir.create(recursive: true);

    final cDir = File(coreExe).parent.path;
    final exeName = Platform.isWindows ? 'xray.exe' : 'xray';
    final xrayBin = MitmCertService.resolveXrayBinary(coreDir: cDir) ?? exeName;

    _events.add(LineEvent(run, '[*] mitm: checking local Root CA certificate...'));
    final genErr = await MitmCertService.generateCa(dataDir: dir.path, xrayBin: xrayBin);
    if (genErr != null) {
      throw BackendException(genErr);
    }
    if (targetRun != _latestRun) return;

    final certStatus = await MitmCertService.inspect(dataDir: dir.path);
    if (Platform.isWindows && !certStatus.installedInWindowsRoot) {
      _events.add(LineEvent(run, '[!] mitm: Root CA is not yet trusted in Windows Root Store — tap Install Windows CA in the MITM card for HTTPS'));
    } else {
      _events.add(LineEvent(run, '[+] mitm: ca ready (${certStatus.summary})'));
    }

    _events.add(LineEvent(run, '[*] mitm: syncing Google clean IPs & DoH mirror...'));
    await MitmEngine.syncMirrorConfig(cacheDir: dir.path, force: false);
    if (targetRun != _latestRun) return;

    final activeIp = await MitmEngine.resolveActiveGoogleIp(settings);
    if (targetRun != _latestRun) return;
    _events.add(LineEvent(run, '[+] mitm: selected google ip $activeIp'));

    final apiPort = await _pickRandomFreePort(
      avoid: <int>{settings.socksPort, settings.httpPort, settings.torPort, 11666, 11777},
    );
    final configFile = File('${dir.path}${_sep}mitm_config.json');
    configFile.writeAsStringSync(
      MitmEngine.buildLiveConfig(
        settings,
        certPath: MitmCertService.certFile(dir.path).path,
        keyPath: MitmCertService.keyFile(dir.path).path,
        android: false,
        activeGoogleIp: activeIp,
        apiPort: apiPort,
      ),
    );

    final Process proc;
    try {
      proc = await Process.start(
        xrayBin,
        <String>['run', '-c', configFile.path],
        workingDirectory: MitmCertService.mitmDir(dir.path).path,
        environment: <String, String>{'XRAY_LOCATION_ASSET': cDir},
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      throw BackendException('Xray binary ($exeName) not found in $cDir or PATH (${e.message}).');
    }

    final proxyHostPort = Platform.isWindows && settings.systemProxy
        ? '127.0.0.1:${settings.httpPort}'
        : null;
    final s = _Session(
      run,
      proc,
      systemProxyHostPort: proxyHostPort,
      proxyOverrides: settings.windowsProxyOverrides,
      tunSocksPort: settings.socksPort,
      tunSettings: settings,
      initialBypassIps: <String>[
        if (WinTun.isBypassablePublicIpv4(activeIp)) activeIp,
      ],
    );
    _current = s;
    _recent.clear();
    unawaited(proc.stdin.close().catchError((_) {}));
    _emit(s, '[*] mitm: starting Xray v26 Domain Fronting (Google IP $activeIp)');

    for (final stream in [proc.stdout, proc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) => _emit(s, line),
            onDone: () => _streamDone(s),
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(proc.exitCode.then((code) => _finish(s, code), onError: (_) => _finish(s, null)));
    }

    final wantHttp = settings.hasHttpProxyListener(android: false);
    final socksReady = await _waitForLocalTcpReady(s, settings.socksPort, timeout: const Duration(seconds: 12));
    final httpReady = !wantHttp ||
        (socksReady && await _waitForLocalTcpReady(s, settings.httpPort, timeout: const Duration(seconds: 6)));
    if (identical(_current, s) && s.alive) {
      if (!socksReady || !httpReady) {
        final failedPort = !socksReady ? settings.socksPort : settings.httpPort;
        await _stopSession(s);
        throw BackendException(
          'MITM started but port 127.0.0.1:$failedPort did not become ready. Ensure Xray v26.2.6+ is installed.',
        );
      }
      if (wantHttp) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
      _emit(s, '[+] mitm is ready · Google IP $activeIp');
      if (apiPort != null) {
        _startXrayStatsPoller(s, xrayBin, cDir, apiPort);
      }
    }
  }

  Future<void> _startShardSession(CoreSettings settings, int run, int targetRun) async {
    final dir = Directory(dataDir);
    if (!await dir.exists()) await dir.create(recursive: true);

    final coreDir = File(coreExe).parent.path;
    final exeName = Platform.isWindows ? 'xray.exe' : 'xray';
    final binCandidates = <String>[
      '$coreDir$_sep$exeName',
      '${dir.path}$_sep$exeName',
      exeName,
    ];
    String? xrayBin;
    for (final c in binCandidates) {
      if (c == exeName || File(c).existsSync()) {
        xrayBin = c;
        break;
      }
    }

    _events.add(LineEvent(run, '[*] shard: syncing mirrored SHARD node pool & Cloudflare edges...'));
    final info = await ShardEngine.syncMirrorPool(
      cacheDir: dir.path,
      customCfIp: settings.shardCustomCfIp,
      force: false,
    );
    if (targetRun != _latestRun) return;

    var candidates = ShardEngine.buildCandidateQueue(settings: settings);
    if (candidates.isEmpty) {
      await ShardEngine.syncMirrorPool(
        cacheDir: dir.path,
        customCfIp: settings.shardCustomCfIp,
        force: true,
      );
      if (targetRun != _latestRun) return;
      candidates = ShardEngine.buildCandidateQueue(settings: settings);
    }
    if (candidates.isEmpty) {
      throw BackendException(
        'SHARD mirror pool is empty right now. Check your connection or tap Sync Pool and try again.',
      );
    }

    _events.add(LineEvent(
      run,
      '[*] shard: loaded ${info.nodeCount} nodes (${candidates.length} routes); racing fastest edge...',
    ));

    var winnerRace = await ShardEngine.raceCandidatesDesktop(
      candidates: candidates,
      xrayBin: xrayBin ?? exeName,
      workDir: dir.path,
      assetDir: coreDir,
      onLog: (line) => _events.add(LineEvent(run, line)),
      isCancelled: () => targetRun != _latestRun,
      customRaceWidth: settings.shardRaceWidth,
      customSni: settings.shardCustomSni,
    );
    if (targetRun != _latestRun) return;

    if (winnerRace == null) {
      _events.add(LineEvent(
        run,
        '[*] shard: first batch had no live HTTP 204 route; rotating to fresh candidates...',
      ));
      ShardEngine.advanceRotation(4);
      final freshCandidates = ShardEngine.buildCandidateQueue(settings: settings);
      if (freshCandidates.isNotEmpty) {
        winnerRace = await ShardEngine.raceCandidatesDesktop(
          candidates: freshCandidates,
          xrayBin: xrayBin ?? exeName,
          workDir: dir.path,
          assetDir: coreDir,
          onLog: (line) => _events.add(LineEvent(run, line)),
          isCancelled: () => targetRun != _latestRun,
          customRaceWidth: settings.shardRaceWidth,
          customSni: settings.shardCustomSni,
        );
      }
      if (targetRun != _latestRun) return;
    }

    if (winnerRace == null) {
      throw BackendException(
        'No live SHARD route passed the real HTTP 204 connection test. Try another Cloudflare IP, Custom SNI, or tap Connect again.',
      );
    }

    final chosen = winnerRace.node;
    ShardEngine.markConnectedIp(
      chosen.address,
      summary: '${chosen.address}:${chosen.port} · ${winnerRace.rttMs}ms',
    );
    _events.add(LineEvent(
      run,
      '[+] shard: verified real HTTP 204 on ${chosen.address}:${chosen.port} (${chosen.protocol.toUpperCase()}) in ${winnerRace.rttMs}ms',
    ));

    final apiPort = await _pickRandomFreePort(
      avoid: <int>{settings.socksPort, settings.httpPort, settings.torPort},
    );
    final configFile = File('${dir.path}${_sep}shard_config.json');
    configFile.writeAsStringSync(
      ShardEngine.buildLiveConfig(chosen, settings, android: false, apiPort: apiPort),
    );

    final Process proc;
    try {
      proc = await Process.start(
        xrayBin ?? exeName,
        ['run', '-c', configFile.path],
        workingDirectory: dir.path,
        environment: <String, String>{'XRAY_LOCATION_ASSET': coreDir},
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      throw BackendException(
        'Xray binary ($exeName) not found in $coreDir or PATH (${e.message}).',
      );
    }

    final proxyHostPort = Platform.isWindows && settings.systemProxy
        ? '127.0.0.1:${settings.httpPort}'
        : null;
    final s = _Session(
      run,
      proc,
      systemProxyHostPort: proxyHostPort,
      proxyOverrides: settings.windowsProxyOverrides,
      tunSocksPort: settings.socksPort,
      tunSettings: settings,
      initialBypassIps: <String>[
        if (WinTun.isBypassablePublicIpv4(chosen.address)) chosen.address,
      ],
    );
    _current = s;
    _recent.clear();
    unawaited(proc.stdin.close().catchError((_) {}));
    _emit(s, '[*] shard: starting live tunnel ${chosen.address}:${chosen.port} (${chosen.protocol.toUpperCase()})');

    for (final stream in [proc.stdout, proc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) => _emit(s, line),
            onDone: () => _streamDone(s),
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(proc.exitCode.then((code) => _finish(s, code), onError: (_) => _finish(s, null)));
    }

    final wantHttp = settings.hasHttpProxyListener(android: false);
    final socksReady = await _waitForLocalTcpReady(s, settings.socksPort, timeout: const Duration(seconds: 12));
    final httpReady = !wantHttp ||
        (socksReady && await _waitForLocalTcpReady(s, settings.httpPort, timeout: const Duration(seconds: 6)));
    if (identical(_current, s) && s.alive) {
      if (!socksReady || !httpReady) {
        final failedPort = !socksReady ? settings.socksPort : settings.httpPort;
        await _stopSession(s);
        ShardEngine.advanceRotation(ShardEngine.raceWidth);
        throw BackendException(
          'SHARD started but port 127.0.0.1:$failedPort did not become ready. Tap Rotate or try again.',
        );
      }
      if (wantHttp) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
      _emit(s, '[+] shard is ready · ${chosen.address}:${chosen.port}');
      if (apiPort != null) {
        _startXrayStatsPoller(s, xrayBin ?? exeName, coreDir, apiPort);
      }
    }
  }

  Future<void> _startXraySession(CoreSettings settings, int run, int targetRun) async {
    if (settings.xrayProfiles.isEmpty) {
      throw BackendException('No Xray servers added yet. Import a VLESS, VMess, Trojan, SS, or subscription link first.');
    }
    final dir = Directory(dataDir);
    if (!await dir.exists()) await dir.create(recursive: true);

    XrayProfile? chosen;
    if (settings.xraySelectedId != XrayEngine.autoProfileId) {
      for (final p in settings.xrayProfiles) {
        if (p.id == settings.xraySelectedId) {
          chosen = p;
          break;
        }
      }
    }
    if (chosen == null) {
      // Auto mode: probe up to first 12 profiles in parallel (capped at ~2s even on poor internet)
      final candidates = settings.xrayProfiles.take(12).toList();
      final results = await Future.wait<int?>(
        candidates.map(
          (p) => XrayEngine.pingProfile(p, timeout: const Duration(milliseconds: 1800))
              .catchError((_) => null),
        ),
      );
      XrayProfile? fastest;
      var bestMs = 1 << 30;
      for (var i = 0; i < candidates.length; i++) {
        final ms = results[i];
        if (ms != null && ms < bestMs) {
          bestMs = ms;
          fastest = candidates[i];
        }
      }
      chosen = fastest ?? settings.xrayProfiles.first;
    }

    if (targetRun != _latestRun) return;
    final apiPort = await _pickRandomFreePort(
      avoid: <int>{settings.socksPort, settings.httpPort, settings.torPort},
    );

    final configFile = File('${dir.path}${_sep}xray_config.json');
    configFile.writeAsStringSync(
      XrayEngine.buildXrayConfig(chosen, settings, android: false, apiPort: apiPort),
    );

    final coreDir = File(coreExe).parent.path;
    final exeName = Platform.isWindows ? 'xray.exe' : 'xray';
    final candidates = <String>[
      '$coreDir$_sep$exeName',
      '${dir.path}$_sep$exeName',
      exeName,
    ];
    String? xrayBin;
    for (final c in candidates) {
      if (c == exeName || File(c).existsSync()) {
        xrayBin = c;
        break;
      }
    }

    final Process proc;
    try {
      proc = await Process.start(
        xrayBin ?? exeName,
        ['run', '-c', configFile.path],
        workingDirectory: dir.path,
        environment: <String, String>{'XRAY_LOCATION_ASSET': coreDir},
        mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
      );
    } on ProcessException catch (e) {
      throw BackendException(
        'Xray binary ($exeName) not found in $coreDir or PATH (${e.message}). Place $exeName in the core folder to run Xray configs.',
      );
    }

    final proxyHostPort = Platform.isWindows && settings.systemProxy
        ? '127.0.0.1:${settings.httpPort}'
        : null;
    final s = _Session(
      run,
      proc,
      systemProxyHostPort: proxyHostPort,
      proxyOverrides: settings.windowsProxyOverrides,
      tunSocksPort: settings.socksPort,
      tunSettings: settings,
      initialBypassIps: <String>[
        if (WinTun.isBypassablePublicIpv4(chosen.host)) chosen.host,
      ],
    );
    _current = s;
    _recent.clear();
    unawaited(proc.stdin.close().catchError((_) {}));
    _emit(s, '[*] xray: starting ${chosen.name} (${chosen.protocol.badge} · ${chosen.host}:${chosen.port})');

    for (final stream in [proc.stdout, proc.stderr]) {
      s.subs.add(stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(
            (line) => _emit(s, line),
            onDone: () => _streamDone(s),
            onError: (_) {},
            cancelOnError: false,
          ));
    }

    if (!Platform.isWindows) {
      unawaited(proc.exitCode.then((code) => _finish(s, code), onError: (_) => _finish(s, null)));
    }

    // Wait until Xray actually accepts TCP connections on its configured ports instead of a blind sleep.
    final wantHttp = settings.hasHttpProxyListener(android: false);
    final socksReady = await _waitForLocalTcpReady(s, settings.socksPort, timeout: const Duration(seconds: 12));
    final httpReady = !wantHttp ||
        (socksReady && await _waitForLocalTcpReady(s, settings.httpPort, timeout: const Duration(seconds: 6)));
    if (identical(_current, s) && s.alive) {
      if (!socksReady || !httpReady) {
        final failedPort = !socksReady ? settings.socksPort : settings.httpPort;
        await _stopSession(s);
        throw BackendException(
          'Xray started but port 127.0.0.1:$failedPort did not become ready. Check Activity logs or port availability.',
        );
      }
      if (wantHttp) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
      _emit(s, '[+] xray is ready · ${chosen.name}');
      if (apiPort != null) {
        _startXrayStatsPoller(s, xrayBin ?? exeName, coreDir, apiPort);
      }
    }
  }

  Future<bool> _waitForLocalTcpReady(
    _Session s,
    int port, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (!identical(_current, s) || !s.alive || s.stopRequested) return false;
      try {
        final sock = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 350),
        );
        sock.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }
    }
    return false;
  }

  Future<int?> _pickRandomFreePort({Set<int> avoid = const <int>{}}) async {
    final rng = math.Random();
    for (var i = 0; i < 24; i++) {
      final candidate = 24000 + rng.nextInt(24000);
      if (avoid.contains(candidate)) continue;
      try {
        final sock = await ServerSocket.bind(InternetAddress.loopbackIPv4, candidate);
        await sock.close();
        return candidate;
      } catch (_) {}
    }
    try {
      final probeSock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final p = probeSock.port;
      await probeSock.close();
      return avoid.contains(p) ? null : p;
    } catch (_) {
      return null;
    }
  }

  void _startXrayStatsPoller(_Session s, String xrayBin, String assetDir, int apiPort) {
    final startedAt = DateTime.now();
    var lastUp = 0;
    var lastDown = 0;
    var lastTick = startedAt;
    var busy = false;
    Timer? timer;
    timer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (!identical(_current, s) || !s.alive) {
        timer?.cancel();
        return;
      }
      if (busy) return;
      busy = true;
      try {
        final res = await Process.run(
          xrayBin,
          <String>['api', 'statsquery', '-s', '127.0.0.1:$apiPort'],
          environment: <String, String>{'XRAY_LOCATION_ASSET': assetDir},
        ).timeout(const Duration(seconds: 3));
        if (res.exitCode != 0 || !identical(_current, s) || !s.alive) return;
        final out = (res.stdout is String ? res.stdout as String : '').trim();
        if (out.isEmpty) return;
        final decoded = jsonDecode(out);
        if (decoded is! Map) return;
        final statList = decoded['stat'];
        if (statList is! List) return;
        var upBytes = 0;
        var downBytes = 0;
        for (final item in statList) {
          if (item is! Map) continue;
          final name = (item['name'] ?? '').toString();
          if (!name.startsWith('outbound>>>')) continue;
          final rawVal = item['value'];
          final val = rawVal is int ? rawVal : int.tryParse(rawVal?.toString() ?? '') ?? 0;
          if (name.endsWith('>>>uplink')) upBytes += val;
          if (name.endsWith('>>>downlink')) downBytes += val;
        }
        final now = DateTime.now();
        final dtMs = now.difference(lastTick).inMilliseconds;
        final upRate = (dtMs > 200 && upBytes >= lastUp) ? ((upBytes - lastUp) * 1000 ~/ dtMs) : 0;
        final downRate = (dtMs > 200 && downBytes >= lastDown) ? ((downBytes - lastDown) * 1000 ~/ dtMs) : 0;
        lastUp = upBytes;
        lastDown = downBytes;
        lastTick = now;
        final elapsed = now.difference(startedAt);
        final h = elapsed.inHours.toString().padLeft(2, '0');
        final m = (elapsed.inMinutes % 60).toString().padLeft(2, '0');
        final sec = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
        _emit(
          s,
          '[=] up ${CoreController.formatBytes(upBytes)} down ${CoreController.formatBytes(downBytes)} uptime $h:$m:$sec bytes $upBytes $downBytes rate $upRate $downRate',
        );
      } catch (_) {
      } finally {
        busy = false;
      }
    });
  }

  Future<void> _startDnsSession(CoreSettings settings, int run) async {
    _dnsRun = run;
    _dnsRecent.clear();
    _dnsSavedAdapters.clear();

    var primary = settings.dnsPrimary.trim();
    var secondary = settings.dnsSecondary.trim();
    if (!DirectDnsEngine.isIpv4(primary)) primary = '';
    if (!DirectDnsEngine.isIpv4(secondary)) secondary = '';

    final servers = DirectDnsEngine.activeServers(
      userList: settings.dnsUserList,
      disabledDefaults: settings.dnsDisabledDefaults,
    );
    final domains = DirectDnsEngine.parseDomains(settings.dnsRaceDomains);

    if (settings.dnsAutoSelect || primary.isEmpty) {
      _emitDns(run, '[*] dns: racing ${servers.length} resolver(s) across ${domains.length} domain(s)…');
      final results = await DirectDnsEngine.race(servers: servers, domains: domains);
      if (_dnsRun != run) return;
      final ranked = DirectDnsEngine.rank(results);
      if (ranked.isNotEmpty) {
        primary = ranked.first.server.ip;
        if (ranked.length > 1) secondary = ranked[1].server.ip;
        for (final r in ranked.take(4)) {
          final pct = (r.successRate * 100).round();
          _emitDns(run, '[+] dns race: ${r.server.name} (${r.server.ip}) · ${r.medianMs} ms ($pct%)');
        }
      } else if (primary.isEmpty) {
        final dnsList = DirectDnsEngine.effectiveDefaults();
        primary = dnsList.first.ip;
        secondary = dnsList.length > 1 ? dnsList[1].ip : dnsList.first.ip;
        _emitDns(run, '[-] dns race: no resolver answered; falling back to $primary / $secondary');
      }
    } else {
      final name = DirectDnsEngine.nameForIp(primary, userList: settings.dnsUserList);
      _emitDns(run, '[*] dns: using configured resolver $name ($primary)');
    }

    if (_dnsRun != run) return;
    final pairLabel = secondary.isNotEmpty ? '$primary, $secondary' : primary;
    _emitDns(run, '[*] dns: applying $pairLabel');

    if (Platform.isWindows) {
      try {
        final listRes = await Process.run(
          'powershell',
          const [
            '-NoProfile',
            '-NonInteractive',
            '-WindowStyle',
            'Hidden',
            '-Command',
            r"Get-NetAdapter | Where-Object { $_.Status -eq 'Up' -and $_.HardwareInterface -eq $true } | ForEach-Object { $n=$_.Name; $cur=(Get-DnsClientServerAddress -InterfaceAlias $n -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses -join ','; Write-Output ($n + '|' + $cur) }",
          ],
        ).timeout(const Duration(seconds: 6));
        final lines = (listRes.stdout?.toString() ?? '').split(RegExp(r'\r?\n'));
        final dnsArg = secondary.isNotEmpty ? "'$primary','$secondary'" : "'$primary'";
        for (final raw in lines) {
          final idx = raw.indexOf('|');
          if (idx <= 0) continue;
          final alias = raw.substring(0, idx).trim();
          final prev = raw.substring(idx + 1).trim();
          if (alias.isEmpty) continue;
          final prevList = prev.isEmpty
              ? <String>[]
              : prev.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          _dnsSavedAdapters[alias] = prevList;
          await WinDnsBackup.save(_dnsSavedAdapters);
          final escaped = alias.replaceAll("'", "''");
          final applyRes = await Process.run(
            'powershell',
            [
              '-NoProfile',
              '-NonInteractive',
              '-WindowStyle',
              'Hidden',
              '-Command',
              "Set-DnsClientServerAddress -InterfaceAlias '$escaped' -ServerAddresses @($dnsArg)",
            ],
          ).timeout(const Duration(seconds: 6));
          if (applyRes.exitCode == 0) {
            _emitDns(run, '[+] dns: applied to adapter $alias');
          } else {
            _emitDns(run, '[-] dns: adapter $alias requires administrator privileges to change system DNS');
          }
        }
      } catch (e) {
        _emitDns(run, '[-] dns: Windows adapter update skipped ($e)');
      }
    }

    if (_dnsRun != run) return;
    final activeName = DirectDnsEngine.nameForIp(primary, userList: settings.dnsUserList);
    _emitDns(run, '[+] dns is ready · $activeName ($pairLabel)');
  }

  Future<void> _stopDnsSession({required bool emitExit}) async {
    final run = _dnsRun;
    if (run == 0) return;
    _dnsRun = 0;
    if (Platform.isWindows && (_dnsSavedAdapters.isNotEmpty || WinDnsBackup.hasBackup)) {
      final snapshot = Map<String, List<String>>.from(_dnsSavedAdapters);
      await WinDnsBackup.restore(adapters: snapshot.isNotEmpty ? snapshot : null);
      _dnsSavedAdapters.clear();
    }
    if (emitExit) {
      _events.add(LineEvent(run, '[gui] DNS stopped and previous adapter DNS restored'));
      _events.add(ExitEvent(run, 0, userStopped: true));
    }
  }

  @override
  Future<Map<String, dynamic>> foxRequest(String method, String path, [Map<String, dynamic>? body]) async {
    await _ensureFoxDaemon();
    return _foxApi(method, path, body);
  }

  String get _foxExecutable =>
      _foxExecutableForTesting ??
      '$coreDir$_sep${Platform.isWindows ? 'fox-core.exe' : 'fox-core'}';

  String get _foxDataDir {
    if (_foxDataPath != null) return _foxDataPath!;
    if (_foxDataDirectoryForTesting != null) {
      _foxDataPath = _foxDataDirectoryForTesting;
      return _foxDataPath!;
    }
    final base = Platform.isWindows
        ? (Platform.environment['APPDATA'] ?? Platform.environment['USERPROFILE'] ?? coreDir)
        : (Platform.environment['HOME'] ?? coreDir);
    _foxDataPath = Platform.isWindows
        ? '$base${_sep}OryvexVPN${_sep}Fox'
        : '$base$_sep.config${_sep}OryvexVPN${_sep}Fox';
    return _foxDataPath!;
  }

  Future<int> _availableDashboardPort({Set<int> avoid = const <int>{}}) async {
    final rng = math.Random();
    final baseOffset = rng.nextInt(512);
    final candidates = <int>[
      if (!avoid.contains(10820)) 10820,
      for (var i = 0; i < 64; i++) 18220 + ((baseOffset + i) % 1000),
    ];
    for (final port in candidates) {
      if (avoid.contains(port)) continue;
      try {
        final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
        await socket.close();
        return port;
      } on SocketException {
        // Try the next private loopback port.
      }
    }
    throw BackendException('No free local port is available for the Fox service.');
  }

  Future<void> _writeFoxConfig(CoreSettings? settings) async {
    final dir = Directory(_foxDataDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('${dir.path}${_sep}config.json');
    Map<String, dynamic> root = <String, dynamic>{};
    if (await file.exists()) {
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) root = decoded;
      } catch (_) {
        throw BackendException('Fox settings are not valid JSON. Back up and repair ${file.path}.');
      }
    }
    final proxy = root['proxy'] is Map
        ? Map<String, dynamic>.from(root['proxy'] as Map)
        : <String, dynamic>{};
    if (settings != null) {
      final host = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
      proxy['listen'] = '$host:${settings.socksPort}';
    } else {
      proxy.putIfAbsent('listen', () => '127.0.0.1:1819');
    }
    // Irancell / restricted-ISP Desktop resilience:
    // Avoid Windows IPv6 blackholing and split TLS ClientHello across SNI by default.
    final curIpVer = (proxy['ip_version'] as String?)?.trim() ?? '';
    if (curIpVer.isEmpty || curIpVer == 'auto') {
      proxy['ip_version'] = 'ipv4';
    }
    proxy.putIfAbsent('transport', () => 'h2');
    if ((proxy['upstream_connections'] is! num) || (proxy['upstream_connections'] as num) < 2) {
      proxy['upstream_connections'] = 4;
    }
    root['proxy'] = proxy;
    final network = root['network'] is Map
        ? Map<String, dynamic>.from(root['network'] as Map)
        : <String, dynamic>{};
    final curSplit = (network['hello_split'] as String?)?.trim() ?? '';
    if (curSplit.isEmpty || curSplit == 'off') {
      network['hello_split'] = 'sni';
    }
    network.putIfAbsent('api_relay_enabled', () => true);
    network.putIfAbsent('shared_relay_enabled', () => true);
    root['network'] = network;
    final dashboard = root['dashboard'] is Map
        ? Map<String, dynamic>.from(root['dashboard'] as Map)
        : <String, dynamic>{};
    var port = 0;
    final listen = dashboard['listen'];
    if (listen is String) port = int.tryParse(listen.split(':').last) ?? 0;
    final avoidPorts = settings == null
        ? const <int>{}
        : <int>{settings.socksPort, settings.httpPort, settings.torPort};
    if (port < 1 || port > 65535 || avoidPorts.contains(port) || !await _foxPortIsFree(port)) {
      port = await _availableDashboardPort(avoid: avoidPorts);
    }
    dashboard['enabled'] = true;
    dashboard['listen'] = '127.0.0.1:$port';
    root['dashboard'] = dashboard;
    _foxDashboardPort = port;
    await file.writeAsString('${const JsonEncoder.withIndent('  ').convert(root)}\n', flush: true);
  }

  Future<void> _ensureFoxDaemon({CoreSettings? settings}) async {
    while (true) {
      final pending = _foxStarting;
      if (pending == null) break;
      await pending;
    }
    final running = _foxProcess;
    if (running != null) {
      final token = _foxToken;
      if (token == null || token.isEmpty) {
        await _stopFoxDaemon();
        if (_foxProcess != null) return _ensureFoxDaemon(settings: settings);
      } else {
        if (settings != null) {
          final response = await _foxApi('GET', '/api/settings');
          final currentConfig = response['config'];
          final proxy = currentConfig is Map ? currentConfig['proxy'] : null;
          if (currentConfig is Map && proxy is Map) {
            final wanted = '${settings.shareLan ? '0.0.0.0' : '127.0.0.1'}:${settings.socksPort}';
            if (proxy['listen'] != wanted) {
              final nextConfig = Map<String, dynamic>.from(currentConfig);
              nextConfig['proxy'] = Map<String, dynamic>.from(proxy)..['listen'] = wanted;
              await _foxApi('PUT', '/api/settings', <String, Object?>{'config': nextConfig});
            }
          }
        }
        return;
      }
    }
    final completer = Completer<void>();
    _foxStarting = completer.future;
    unawaited(completer.future.catchError((Object _) {}));
    Process? started;
    try {
      final exe = File(_foxExecutable);
      if (!await exe.exists()) {
        throw BackendException('Fox core is missing (${exe.path}). Reinstall the Windows setup package.');
      }
      await _writeFoxConfig(settings);
      final args = ['-app', '-data-dir', _foxDataDir];
      final workingDirectory = _foxDataDir;
      final mode = _foxUsesDetachedProcess
          ? ProcessStartMode.detachedWithStdio
          : ProcessStartMode.normal;
      final proc = await (_foxProcessStarterForTesting?.call(
            exe.path,
            args,
            workingDirectory: workingDirectory,
            mode: mode,
          ) ??
          Process.start(
            exe.path,
            args,
            workingDirectory: workingDirectory,
            mode: mode,
          ));
      started = proc;
      _foxProcess = proc;
      _foxToken = null;
      final processExited = Completer<int?>();
      _foxProcessExited = processExited;
      _foxOpenStreams = 2;
      for (final stream in [proc.stdout, proc.stderr]) {
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .listen((line) {
          if (_foxRun != 0) _emitFox(_foxRun, line);
        }, onDone: () {
          if (_foxUsesDetachedProcess) _foxStreamDone(proc, processExited);
        }, onError: (_) {}, cancelOnError: false);
      }
      if (!_foxUsesDetachedProcess) {
        unawaited(proc.exitCode.then(
          (code) => _finishFoxDaemon(proc, processExited, code),
          onError: (_) => _finishFoxDaemon(proc, processExited, null),
        ));
      }

      final tokenFile = File('$_foxDataDir${_sep}local-api.token');
      for (var i = 0; i < _foxStartupAttempts; i++) {
        if (_foxProcess == null) throw BackendException('Fox core stopped during startup.');
        if (await tokenFile.exists()) {
          final token = (await tokenFile.readAsString()).trim();
          if (token.isNotEmpty) {
            _foxToken = token;
            try {
              await _foxApi('GET', '/api/status');
              completer.complete();
              return;
            } catch (_) {}
          }
        }
        await Future<void>.delayed(_foxStartupDelay);
      }
      throw BackendException('Fox core did not start its local service. Check its log in $_foxDataDir${_sep}logs.');
    } catch (e) {
      final leftover = started;
      if (leftover != null && identical(_foxProcess, leftover)) {
        _foxPoll?.cancel();
        _foxPoll = null;
        _foxProcess = null;
        _foxProcessExited = null;
        _foxOpenStreams = 0;
        _foxToken = null;
        _foxRun = 0;
        try {
          leftover.kill(ProcessSignal.sigkill);
        } catch (_) {}
      }
      if (!completer.isCompleted) completer.completeError(e);
      rethrow;
    } finally {
      _foxStarting = null;
    }
  }

  Future<Map<String, dynamic>> _foxApi(String method, String path, [Object? body]) async {
    final token = _foxToken;
    if (token == null || token.isEmpty) throw BackendException('Fox service token is not ready yet.');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await client.openUrl(method, Uri.parse('http://127.0.0.1:$_foxDashboardPort$path'));
      req.headers.set('X-Local-Token', token);
      if (method != 'GET' && method != 'HEAD') {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body ?? <String, Object?>{}));
      }
      final resp = await req.close().timeout(const Duration(seconds: 45));
      final text = await utf8.decoder.bind(resp).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw BackendException('Fox service returned HTTP ${resp.statusCode}: $text');
      }
      if (text.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      throw BackendException('Fox service returned an unexpected response.');
    } finally {
      client.close(force: true);
    }
  }

  void _emitFox(int run, String line) {
    if (run != _foxRun) return;
    _foxRecent.add(line);
    if (_foxRecent.length > 600) _foxRecent.removeRange(0, _foxRecent.length - 600);
    _events.add(LineEvent(run, line));
    if (Platform.isWindows && _winTun.isRunning) {
      for (final ip in WinTun.extractRemoteIpv4sFromLine(line)) {
        unawaited(_winTun.addBypassHost(ip, log: (m) => _emitFox(run, m)));
      }
    }
  }

  void _foxStreamDone(Process proc, Completer<int?> processExited) {
    if (!identical(_foxProcess, proc) || processExited.isCompleted) return;
    _foxOpenStreams--;
    if (_foxOpenStreams <= 0) {
      _finishFoxDaemon(proc, processExited, null);
    }
  }

  void _finishFoxDaemon(
      Process proc, Completer<int?> processExited, int? code) {
    if (processExited.isCompleted) return;
    if (identical(_foxProcess, proc)) {
      final run = _foxRun;
      _foxPoll?.cancel();
      _foxPoll = null;
      _foxProcess = null;
      _foxProcessExited = null;
      _foxOpenStreams = 0;
      if (Platform.isWindows) {
        if (_winTun.isRunning) unawaited(_winTun.stop());
        if (_foxProxyApplied && WinProxy.restore()) _foxProxyApplied = false;
      }
      _foxToken = null;
      _foxRun = 0;
      if (run != 0) _events.add(ExitEvent(run, code));
    }
    processExited.complete(code);
  }

  Future<void> _startFox(CoreSettings settings, int run) async {
    _foxRun = run;
    _foxReadySent = false;
    _foxStartedAt = DateTime.now();
    _foxLastGateway = null;
    _foxLastCountry = null;
    _foxRecent.clear();
    try {
      await _ensureFoxDaemon(settings: settings);
    } catch (e) {
      _foxRun = 0;
      rethrow;
    }
    _emitFox(run, '[*] Fox service starting');
    try {
      await _foxApi('POST', '/api/power', const <String, Object?>{'on': true});
    } catch (e) {
      _foxRun = 0;
      throw BackendException('Could not start Fox: $e');
    }
    _foxPoll?.cancel();
    _foxPoll = Timer.periodic(const Duration(seconds: 2), (_) => _pollFox(settings, run));
    unawaited(_pollFox(settings, run));
  }

  static int _asInt(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  static String _formatHms(Duration d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final days = d.inDays;
    final hms = '${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return days > 0 ? '${days}d $hms' : hms;
  }

  Future<void> _pollFox(CoreSettings settings, int run) async {
    if (_foxPolling || _foxRun != run || _foxProcess == null) return;
    _foxPolling = true;
    try {
      final status = await _foxApi('GET', '/api/status');
      if (_foxRun != run) return;
      final state = status['state'] is Map ? Map<String, dynamic>.from(status['state'] as Map) : const <String, dynamic>{};
      final phase = state['phase'];
      if (phase == 'running' && status['proxy'] != null && status['connect_pending'] != true) {
        final proxy = status['proxy'] is Map ? Map<String, dynamic>.from(status['proxy'] as Map) : const <String, dynamic>{};
        final exit = status['exit'] is Map ? Map<String, dynamic>.from(status['exit'] as Map) : const <String, dynamic>{};
        final traffic = status['traffic'] is Map ? Map<String, dynamic>.from(status['traffic'] as Map) : const <String, dynamic>{};

        final ipv4 = (exit['ipv4'] as String?)?.trim() ?? '';
        final upstream = (proxy['upstream'] as String?)?.trim() ?? '';
        final gw = ipv4.isNotEmpty ? ipv4 : upstream;
        final foxBypassIps = <String>{
          if (WinTun.isBypassablePublicIpv4(ipv4)) ipv4,
          if (WinTun.isBypassablePublicIpv4(upstream)) upstream,
          ...WinTun.extractRemoteIpv4sFromLine(upstream),
        }.toList();

        if (!_foxReadySent) {
          _foxReadySent = true;
          _foxStartedAt = DateTime.now();
          _emitFox(run, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
          if (Platform.isWindows && settings.winTunMode) {
            unawaited(_startWindowsTunForFox(run, settings, initialBypassIps: foxBypassIps));
          } else if (Platform.isWindows && settings.systemProxy && !_foxProxyApplied) {
            final hostPort = '127.0.0.1:${settings.socksPort}';
            _foxProxyApplied = WinProxy.enable(hostPort, extraOverrides: settings.windowsProxyOverrides);
            _emitFox(
              run,
              _foxProxyApplied
                  ? '[gui] system proxy set to $hostPort'
                  : '[gui] could not set the system proxy',
            );
          }
        }
        if (gw.isNotEmpty && gw != _foxLastGateway) {
          _foxLastGateway = gw;
          _emitFox(run, '[+] using fox gateway $gw');
          if (Platform.isWindows && _winTun.isRunning) {
            for (final ip in foxBypassIps) {
              unawaited(_winTun.addBypassHost(ip, log: (m) => _emitFox(run, m)));
            }
          }
        }

        final foxCandidates = <Object?>[
          proxy['country_code'],
          status['selection'],
          exit['country_code'],
        ];
        var cc = '';
        for (final raw in foxCandidates) {
          final v = (raw is String ? raw : '').trim().toLowerCase();
          if (isCountryCode(v) && v != 'xx' && v != 't1') {
            cc = v;
            break;
          }
        }
        final proxyCountryName = (proxy['country'] as String?)?.trim() ?? '';
        final exitCountryName = (exit['country'] as String?)?.trim() ?? '';
        final cName = proxyCountryName.isNotEmpty ? proxyCountryName : exitCountryName;
        if (isCountryCode(cc) && cc != _foxLastCountry) {
          _foxLastCountry = cc;
          _emitFox(run, '[+] connected country ${cc.toUpperCase()}${cName.isNotEmpty ? ' ($cName)' : ''}');
        }

        final upBytes = _asInt(traffic['up']) + _asInt(traffic['direct_up']);
        final downBytes = _asInt(traffic['down']) + _asInt(traffic['direct_down']);
        final upRate = _asInt(traffic['up_rate']);
        final downRate = _asInt(traffic['down_rate']);
        final startedRaw = proxy['started_at'] as String?;
        final startedAt = (startedRaw != null ? DateTime.tryParse(startedRaw) : null) ?? _foxStartedAt ?? DateTime.now();
        final elapsed = DateTime.now().difference(startedAt);
        final hms = _formatHms(elapsed.isNegative ? Duration.zero : elapsed);
        _emitFox(
          run,
          '[=] up ${CoreController.formatBytes(upBytes)} down ${CoreController.formatBytes(downBytes)} uptime $hms bytes $upBytes $downBytes rate $upRate $downRate',
        );
      } else if ((phase == 'error' || phase == 'waiting') && status['connect_pending'] != true) {
        final message = state['message'] is String ? state['message'] as String : 'Fox could not establish a connection.';
        _emitFox(run, '[-] Fox: $message');
        _foxPoll?.cancel();
        _foxPoll = null;
        _foxRun = 0;
        _events.add(ExitEvent(run, 1));
      }
    } catch (e) {
      // The service can be between restarts; keep polling, but don't spam Activity.
    } finally {
      _foxPolling = false;
    }
  }

  Future<void> _stopFoxConnection() async {
    final run = _foxRun;
    _foxPoll?.cancel();
    _foxPoll = null;
    if (run == 0) return;
    try {
      await _foxApi('POST', '/api/power', const <String, Object?>{'on': false});
    } catch (_) {}
    if (Platform.isWindows && _winTun.isRunning) {
      await _winTun.stop();
      _events.add(VpnEvent(run, false));
    }
    if (Platform.isWindows && _foxProxyApplied) {
      if (WinProxy.restore()) {
        _foxProxyApplied = false;
        _emitFox(run, '[gui] restored the previous Windows system proxy');
      }
    }
    _foxRun = 0;
    _foxReadySent = false;
    _foxLastGateway = null;
    _foxLastCountry = null;
    _events.add(ExitEvent(run, 0));
  }

  Future<void> _stopFoxDaemon() async {
    final proc = _foxProcess;
    if (proc == null) return;
    final processExited = _foxProcessExited;
    await _stopFoxConnection();
    try {
      await _foxApi('POST', '/api/app/exit');
    } catch (_) {}
    try {
      await proc.stdin.close();
    } catch (_) {}
    try {
      if (processExited != null) {
        await processExited.future.timeout(const Duration(seconds: 4));
      }
    } catch (_) {
      try {
        proc.kill(ProcessSignal.sigkill);
      } catch (_) {}
      if (processExited != null) {
        try {
          await processExited.future.timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
    }
    if (identical(_foxProcess, proc)) {
      final exited = _foxProcessExited;
      if (exited != null) {
        _finishFoxDaemon(proc, exited, null);
      } else {
        _foxProcess = null;
        _foxToken = null;
      }
    }
    _foxToken = null;
  }

  Future<bool> _foxPortIsFree(int port) async {
    try {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await socket.close();
      return true;
    } on SocketException {
      return false;
    }
  }
}
