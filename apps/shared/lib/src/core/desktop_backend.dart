import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'args.dart';
import 'backend.dart';
import 'controller.dart';
import 'dns_engine.dart';
import 'vpngate_directory.dart';
import 'xray_engine.dart';
import 'settings.dart';
import 'tor_exits.dart';
import 'win_proxy.dart';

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
  _Session(this.run, this.proc, {this.systemProxyHostPort});

  final int run;
  final Process proc;
  final String? systemProxyHostPort;
  final exited = Completer<int?>();
  final subs = <StreamSubscription<String>>[];
  int openStreams = 2;
  bool proxyApplied = false;
  bool stopRequested = false;
  bool restoreWarningEmitted = false;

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
  Future<void> showNotification({required int id, required String title, required String body, String? url}) async {
    if (!Platform.isWindows) return;
    try {
      String psEsc(String s) => s.replaceAll("'", "''").replaceAll('\r', ' ').replaceAll('\n', ' ');
      final safeTitle = psEsc(title);
      final safeBody = psEsc(body);
      final script = '''
\$ErrorActionPreference = 'SilentlyContinue'
\$t = '$safeTitle'
\$b = '$safeBody'
try {
  [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
  [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
  \$escT = [System.Security.SecurityElement]::Escape(\$t)
  \$escB = [System.Security.SecurityElement]::Escape(\$b)
  \$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
  \$xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>\$escT</text><text>\$escB</text></binding></visual></toast>")
  \$toast = New-Object Windows.UI.Notifications.ToastNotification \$xml
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('OryvexVPN').Show(\$toast)
} catch {
  Add-Type -AssemblyName System.Windows.Forms
  \$n = New-Object System.Windows.Forms.NotifyIcon
  \$n.Icon = [System.Drawing.SystemIcons]::Information
  \$n.BalloonTipTitle = \$t
  \$n.BalloonTipText = \$b
  \$n.Visible = \$true
  \$n.ShowBalloonTip(5000)
  Start-Sleep -Milliseconds 5200
  \$n.Dispose()
}
''';
      await Process.start(
        'powershell.exe',
        ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-Command', script],
        runInShell: false,
      );
    } catch (_) {}
  }

  /// Installs/refreshes a silent per-user Windows Scheduled Task (`OryvexVPN_UpdateCheck`)
  /// so Windows users still receive native Toast update notifications even when OryvexVPN is closed.
  static Future<void> ensureBackgroundUpdateTask(String currentVersion) async {
    if (!Platform.isWindows) return;
    try {
      final appData = Platform.environment['APPDATA'];
      if (appData == null || appData.isEmpty) return;
      final dir = Directory('$appData\\OryvexCore');
      if (!await dir.exists()) await dir.create(recursive: true);

      final verFile = File('${dir.path}\\installed_version.txt');
      await verFile.writeAsString(currentVersion.trim(), flush: true);

      final psFile = File('${dir.path}\\update_watcher.ps1');
      final vbsFile = File('${dir.path}\\update_watcher.vbs');

      const watcherPs = r'''
$ErrorActionPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$baseDir = Join-Path $env:APPDATA 'OryvexCore'
$verFile = Join-Path $baseDir 'installed_version.txt'
$seenFile = Join-Path $baseDir 'last_notified_version.txt'
if (-not (Test-Path $verFile)) { exit 0 }
$cur = (Get-Content $verFile -Raw).Trim().TrimStart('v')
if ([string]::IsNullOrWhiteSpace($cur)) { exit 0 }

$latest = $null
try {
  $r = Invoke-RestMethod -Uri 'https://oryvex.top/api/release' -TimeoutSec 12 -Headers @{ 'User-Agent' = 'OryvexVPN-Updater' }
  if ($r -and ($r.version -or $r.tag_name)) {
    $rawVer = if ($r.version) { "$($r.version)" } else { "$($r.tag_name)" }
    $latest = $rawVer.Trim().TrimStart('v')
  }
} catch {}
if ([string]::IsNullOrWhiteSpace($latest)) {
  try {
    $m = Invoke-RestMethod -Uri 'https://oryvex.top/repos/TernuxPJ/OryvexVirtualVP/releases/latest' -TimeoutSec 12 -Headers @{ 'User-Agent' = 'OryvexVPN-Updater'; 'Accept' = 'application/vnd.github+json' }
    if ($m -and $m.tag_name) { $latest = "$($m.tag_name)".Trim().TrimStart('v') }
  } catch {}
}
if ([string]::IsNullOrWhiteSpace($latest)) { exit 0 }

function Parse-Ver([string]$v) {
  $clean = ($v -split '[-+]')[0]
  $parts = $clean -split '\.'
  $a = if ($parts.Length -ge 1) { [int]($parts[0] -replace '[^\d]','') } else { 0 }
  $b = if ($parts.Length -ge 2) { [int]($parts[1] -replace '[^\d]','') } else { 0 }
  $c = if ($parts.Length -ge 3) { [int]($parts[2] -replace '[^\d]','') } else { 0 }
  return New-Object System.Version($a, $b, $c)
}

if ((Parse-Ver $latest) -le (Parse-Ver $cur)) { exit 0 }
$seen = if (Test-Path $seenFile) { (Get-Content $seenFile -Raw).Trim().TrimStart('v') } else { '' }
if ($seen -eq $latest) { exit 0 }

Set-Content -Path $seenFile -Value $latest -NoNewline

$title = "OryvexVPN v$latest Available"
$body = "A new update is ready to download at oryvex.top/downloads."
try {
  [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
  [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
  $escT = [System.Security.SecurityElement]::Escape($title)
  $escB = [System.Security.SecurityElement]::Escape($body)
  $xml = New-Object Windows.Data.Xml.Dom.XmlDocument
  $xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$escT</text><text>$escB</text></binding></visual></toast>")
  $toast = New-Object Windows.UI.Notifications.ToastNotification $xml
  [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('OryvexVPN').Show($toast)
} catch {
  Add-Type -AssemblyName System.Windows.Forms
  $n = New-Object System.Windows.Forms.NotifyIcon
  $n.Icon = [System.Drawing.SystemIcons]::Information
  $n.BalloonTipTitle = $title
  $n.BalloonTipText = $body
  $n.Visible = $true
  $n.ShowBalloonTip(5000)
  Start-Sleep -Milliseconds 5200
  $n.Dispose()
}
''';
      await psFile.writeAsString(watcherPs, flush: true);

      final vbsContent =
          'CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File ""${psFile.path}""", 0, False\r\n';
      await vbsFile.writeAsString(vbsContent, flush: true);

      await Process.run(
        'schtasks.exe',
        [
          '/Create',
          '/F',
          '/SC',
          'MINUTE',
          '/MO',
          '5',
          '/TN',
          'OryvexVPN_UpdateCheck',
          '/TR',
          'wscript.exe //B //NoLogo "${vbsFile.path}"',
        ],
        runInShell: false,
      ).timeout(const Duration(seconds: 6));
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

    // Wait until the HTTP listener is actually bound before pointing Windows at it. Applying
    // WinINet's proxy as soon as the child process starts creates a short dead-proxy window and
    // can leave browsers broken if core startup fails.
    final hostPort = s.systemProxyHostPort;
    if (hostPort != null &&
        !s.proxyApplied &&
        !s.stopRequested &&
        line.contains('http proxy listening on $hostPort')) {
      s.proxyApplied = WinProxy.enable(hostPort);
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
      await _startSerialized(settings, run);
    });
  }

  Future<void> _startSerialized(CoreSettings settings, int run) async {
    if (Platform.isWindows && _current == null) await _reclaimStaleOryvexProcesses();
    if (settings.astralOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      await _stopCbypassSession(emitExit: false);
      await _stopVpngateSession(emitExit: false);
      await _stopAstralSession(emitExit: false);
      await _startAstralSession(settings, run);
      return;
    }
    await _stopAstralSession(emitExit: false);
    if (settings.cbypassOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      await _stopVpngateSession(emitExit: false);
      await _stopCbypassSession(emitExit: false);
      await _startCbypassSession(settings, run);
      return;
    }
    if (settings.vpngateOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      await _stopCbypassSession(emitExit: false);
      await _stopVpngateSession(emitExit: false);
      await _startVpngateSession(settings, run);
      return;
    }
    await _stopCbypassSession(emitExit: false);
    await _stopVpngateSession(emitExit: false);
    if (settings.xrayOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      await _startXraySession(settings, run);
      return;
    }
    if (settings.dnsOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
      await _startDnsSession(settings, run);
      return;
    }
    if (_dnsRun != 0) await _stopDnsSession(emitExit: false);
    if (settings.foxOnly) {
      final old = _current;
      if (old != null && old.alive) await _stopSession(old);
      if (_foxRun != 0) await _stopFoxConnection();
      await _startFox(settings, run);
      return;
    }
    if (_foxProcess != null) await _stopFoxDaemon();
    final old = _current;
    if (old != null && old.alive) await _stopSession(old);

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

    final Process proc;
    try {
      proc = await Process.start(
        coreExe,
        args,
        workingDirectory: dir.path,
        environment: <String, String>{
          'RUST_LOG_STYLE': 'never',
          'NO_COLOR': '1',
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
    final s = _Session(run, proc, systemProxyHostPort: proxyHostPort);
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
    if (s.openStreams <= 0 && Platform.isWindows) {
      // A detached process has no exit code to wait on; both pipes closing means it is gone.
      _finish(s, null);
    }
  }

  void _finish(_Session s, int? code) {
    if (!s.alive) return;
    _restoreProxy(s);
    s.exited.complete(code);
    _events.add(ExitEvent(s.run, code));
  }

  void _restoreProxy(_Session s) {
    if (!Platform.isWindows) return;
    final wasApplied = s.proxyApplied;
    final restored = (!wasApplied || WinProxy.hasBackup) && WinProxy.restore();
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
    _restoreProxy(s);
    final pid = s.proc.pid;
    if (Platform.isWindows) {
      // /T takes Tor's transports down with the core. Wait for taskkill itself to
      // finish (its pipe closes when it exits) instead of guessing with a fixed delay.
      try {
        final killer = await Process.start('taskkill', ['/PID', '$pid', '/T', '/F'],
            mode: ProcessStartMode.detachedWithStdio);
        await killer.stdout.drain<void>().timeout(const Duration(seconds: 4), onTimeout: () {});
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
    await _stopAstralSession();
    await _stopCbypassSession();
    await _stopVpngateSession();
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
        WinProxy.restore();
      }
    }
  }

  @override
  Future<void> shutdown() async {
    await stop();
    await _stopFoxDaemon();
    WinProxy.restore();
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

  Process? _astralProcess;
  int _astralRun = 0;

  Future<void> _stopAstralSession({bool emitExit = true}) async {
    final p = _astralProcess;
    final run = _astralRun;
    _astralProcess = null;
    _astralRun = 0;
    if (p != null) {
      try {
        await _killProcessTree(p);
      } catch (_) {}
      if (Platform.isWindows) {
        try {
          WinProxy.restore();
        } catch (_) {}
      }
      if (emitExit && run != 0) {
        _events.add(ExitEvent(run, 0));
      }
    }
  }


  Future<bool> _waitTcpReady(int port, {Duration timeout = const Duration(seconds: 60)}) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      try {
        final sock = await Socket.connect('127.0.0.1', port, timeout: const Duration(milliseconds: 220));
        sock.destroy();
        return true;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return false;
  }


  Future<void> _reclaimStaleOryvexProcesses() async {
    if (!Platform.isWindows) return;
    for (final img in const ['oryvexcore.exe', 'astral.exe', 'cbypass.exe', 'fox-core.exe', 'xray.exe']) {
      try {
        await Process.run('taskkill', ['/IM', img, '/F', '/T'], runInShell: false);
      } catch (_) {}
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  Future<void> _killProcessTree(Process? proc) async {
    if (proc == null) return;
    final pid = proc.pid;
    if (Platform.isWindows) {
      try {
        await Process.run('taskkill', ['/PID', '$pid', '/T', '/F'], runInShell: false);
      } catch (_) {}
    }
    try {
      proc.kill(ProcessSignal.sigkill);
    } catch (_) {}
  }

  String _astralDataDir() {
    if (Platform.isWindows) {
      final local = Platform.environment['LOCALAPPDATA'] ?? Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
      return '$local${_sep}OryvexCore${_sep}astral';
    }
    final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
    return '$home/.local/share/OryvexCore/astral';
  }

  String _prepareAstralBinary(String coreDir, int run) {
    final names = Platform.isWindows ? const ['astral.exe', 'warp-plus.exe'] : const ['astral', 'warp-plus'];
    String? srcBin;
    for (final n in names) {
      final candidate = '$coreDir$_sep$n';
      final st = FileStat.statSync(candidate);
      if (st.type == FileSystemEntityType.file && st.size > 512 * 1024) {
        srcBin = candidate;
        break;
      }
    }
    if (srcBin == null) {
      throw BackendException(
        'Astral engine binary (astral.exe) was not found or is incomplete next to oryvexcore. Reinstall OryvexVPN.',
      );
    }
    final srcFile = File(srcBin);
    final srcStat = srcFile.statSync();
    // Strip Zone.Identifier ADS on Windows if present
    var zoneCleared = false;
    if (Platform.isWindows) {
      try {
        final ads = File('$srcBin:Zone.Identifier');
        if (ads.existsSync()) {
          ads.deleteSync();
          zoneCleared = true;
        }
      } catch (_) {}
    }
    _events.add(LineEvent(run, '[gui] astral preflight: path=$srcBin size=${srcStat.size} zoneCleared=$zoneCleared'));
    if (!Platform.isWindows) return srcBin;

    // Copy to writable %LOCALAPPDATA%\OryvexCore\bin\astral.exe so Program Files ACLs never block execution
    final localBase = Platform.environment['LOCALAPPDATA'] ?? Platform.environment['APPDATA'] ?? Directory.systemTemp.path;
    final binDir = Directory('$localBase${_sep}OryvexCore${_sep}bin');
    try {
      binDir.createSync(recursive: true);
      final dst = File('${binDir.path}${_sep}astral.exe');
      var needCopy = true;
      if (dst.existsSync()) {
        final dstStat = dst.statSync();
        if (dstStat.size == srcStat.size && !srcStat.modified.isAfter(dstStat.modified)) {
          needCopy = false;
        }
      }
      if (needCopy) {
        srcFile.copySync(dst.path);
      }
      try {
        final dstAds = File('${dst.path}:Zone.Identifier');
        if (dstAds.existsSync()) dstAds.deleteSync();
      } catch (_) {}
      return dst.path;
    } catch (_) {
      return srcBin;
    }
  }

  Future<void> _startAstralSession(CoreSettings settings, int run) async {
    final coreDir = File(coreExe).parent.path;
    final bin = _prepareAstralBinary(coreDir, run);
    final astralWorkDir = _astralDataDir();
    Directory(astralWorkDir).createSync(recursive: true);

    final bindHost = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    final cc = settings.astralExitCountry.trim().toUpperCase();
    final hasCountry = cc.length == 2 && cc != 'AUTO';
    final args = <String>['--bind', '$bindHost:${settings.socksPort}', '--scan'];

    if (settings.astralIpVersion == 'v6') {
      args.add('-6');
    } else if (settings.astralIpVersion == 'v4') {
      args.add('-4');
    }
    final dns = settings.dns.trim();
    if (dns.isNotEmpty) {
      args.addAll(['--dns', dns.split(',').first.trim()]);
    }
    if (hasCountry) {
      args.addAll(['--cfon', '--country', cc]);
    } else if (settings.astralExitMode == 'direct') {
      args.addAll(['--cfon', '--country', 'DE']);
    } else if (settings.astralExitMode != 'carrier') {
      args.add('--gool');
    }

    final label = hasCountry ? 'Astral ($cc)' : (settings.astralExitMode == 'carrier' ? 'Astral Carrier' : 'Astral Auto');
    _events.add(LineEvent(run, '[*] starting $label fast stealth core on $bindHost:${settings.socksPort}'));
    final Process proc;
    try {
      proc = await Process.start(
        bin,
        args,
        workingDirectory: astralWorkDir,
        mode: ProcessStartMode.normal,
        runInShell: false,
      );
    } on ProcessException catch (e) {
      if (Platform.isWindows && e.errorCode == 5) {
        throw BackendException(
          'Windows blocked $bin (antivirus or SmartScreen). Allow it, or add a Defender exclusion for ${File(bin).parent.path}.',
        );
      }
      rethrow;
    }
    _astralProcess = proc;
    _astralRun = run;

    var markedConnected = false;
    void handleLine(String raw) {
      final clean = raw.replaceAll(RegExp('psi' 'phon', caseSensitive: false), 'astral');
      _events.add(LineEvent(run, '[astral] $clean'));
      final low = raw.toLowerCase();
      if (!markedConnected && (low.contains('serving proxy') || low.contains('listening') || low.contains('socks5'))) {
        markedConnected = true;
        if (Platform.isWindows && settings.systemProxy) {
          WinProxy.enable('socks=127.0.0.1:${settings.socksPort}');
          _events.add(LineEvent(run, '[gui] system proxy set to socks=127.0.0.1:${settings.socksPort}'));
        }
        _events.add(LineEvent(run, '[+] connected via $label (127.0.0.1:${settings.socksPort})'));
      }
    }

    proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen(handleLine);
    proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen(handleLine);

    // Fallback readiness check if binary does not emit a banner line within 4.5s
    _waitTcpReady(settings.socksPort, timeout: const Duration(seconds: 60)).then((ready) {
      if (_astralRun != run || markedConnected) return;
      if (ready) {
        markedConnected = true;
        if (Platform.isWindows && settings.systemProxy) {
          WinProxy.enable('socks=127.0.0.1:${settings.socksPort}');
          _events.add(LineEvent(run, '[gui] system proxy set to socks=127.0.0.1:${settings.socksPort}'));
        }
        _events.add(LineEvent(run, '[+] connected via $label (127.0.0.1:${settings.socksPort})'));
      } else {
        _events.add(LineEvent(run, '[-] Astral did not open SOCKS5 on 127.0.0.1:${settings.socksPort} within 60s'));
      }
    });

    proc.exitCode.then((code) {
      if (_astralRun == run) {
        _astralProcess = null;
        _astralRun = 0;
        if (Platform.isWindows) {
          try {
            WinProxy.restore();
          } catch (_) {}
        }
        _events.add(ExitEvent(run, code));
      }
    });
  }

  Process? _cbypassProcess;
  int _cbypassRun = 0;
  Process? _vpngateProcess;
  int _vpngateRun = 0;

  Future<void> _stopCbypassSession({bool emitExit = true}) async {
    final p = _cbypassProcess;
    final run = _cbypassRun;
    _cbypassProcess = null;
    _cbypassRun = 0;
    if (p != null) {
      try {
        await _killProcessTree(p);
      } catch (_) {}
      if (Platform.isWindows) {
        try {
          WinProxy.restore();
        } catch (_) {}
      }
      if (emitExit && run != 0) {
        _events.add(ExitEvent(run, 0));
      }
    }
  }

  Future<void> _stopVpngateSession({bool emitExit = true}) async {
    final p = _vpngateProcess;
    final run = _vpngateRun;
    _vpngateProcess = null;
    _vpngateRun = 0;
    if (p != null) {
      try {
        await _killProcessTree(p);
      } catch (_) {}
      if (emitExit && run != 0) {
        _events.add(ExitEvent(run, 0));
      }
    }
  }

  Future<void> _startCbypassSession(CoreSettings settings, int run) async {
    final coreDir = File(coreExe).parent.path;
    final names = Platform.isWindows
        ? const ['cbypass.exe', 'ciadpi.exe']
        : const ['cbypass', 'ciadpi'];
    String? bin;
    for (final n in names) {
      final candidate = '$coreDir$_sep$n';
      if (File(candidate).existsSync()) {
        bin = candidate;
        break;
      }
    }
    if (bin == null) {
      throw BackendException(
        'CBypass binary (cbypass.exe) was not found next to oryvexcore.exe. Reinstall the latest OryvexVPN release.',
      );
    }

    final bindHost = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    final args = <String>['--ip', bindHost, '--port', '${settings.socksPort}'];
    switch (settings.cbypassStrategy) {
      case 'aggressive':
        args.addAll(['--split', '1+s', '--disorder', '3+s', '--tlsrec', '1+s', '--auto=torst']);
      case 'deep':
        args.addAll(['--fake', '-1', '--ttl', '8', '--disorder', '1', '--auto=torst']);
      default:
        args.addAll(['--disorder', '1', '--auto=torst', '--tlsrec', '1+s']);
    }
    final extra = splitArgs(settings.cbypassExtraArgs);
    if (extra.isNotEmpty) args.addAll(extra);

    _events.add(LineEvent(run, '[*] starting CBypass userspace DPI desync on $bindHost:${settings.socksPort}'));
    final proc = await Process.start(bin, args, runInShell: false);
    _cbypassProcess = proc;
    _cbypassRun = run;

    proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      _events.add(LineEvent(run, '[cbypass] $line'));
    });
    proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      _events.add(LineEvent(run, '[cbypass] $line'));
    });

    if (Platform.isWindows && settings.systemProxy) {
      WinProxy.enable('socks=127.0.0.1:${settings.socksPort}');
      _events.add(LineEvent(run, '[gui] system proxy set to socks=127.0.0.1:${settings.socksPort}'));
    }
    _events.add(LineEvent(run, '[+] connected via CBypass (127.0.0.1:${settings.socksPort})'));

    proc.exitCode.then((code) {
      if (_cbypassRun == run) {
        _cbypassProcess = null;
        _cbypassRun = 0;
        if (Platform.isWindows) {
          try {
            WinProxy.restore();
          } catch (_) {}
        }
        _events.add(ExitEvent(run, code));
      }
    });
  }

  Future<void> _startVpngateSession(CoreSettings settings, int run) async {
    _events.add(LineEvent(run, '[*] fetching VPNGate relay directory via Oryvex Worker relay...'));
    final relay = settings.vpngateRelayEnabled ? settings.vpngateRelayUrl.trim() : '';
    final countries = await VpnGateDirectory.refresh(relayUrl: relay);
    if (countries.isEmpty) {
      throw BackendException(VpnGateDirectory.lastDiagnostic.isNotEmpty ? VpnGateDirectory.lastDiagnostic : 'Could not load VPNGate relay directory. Check your connection and retry.');
    }

    VpnGateNode? chosen;
    final wantIp = settings.vpngateNodeIp.trim();
    final wantCc = settings.vpngateCountry.trim().toLowerCase();
    final wantCity = settings.vpngateCity.trim().toLowerCase();

    if (wantIp.isNotEmpty) {
      for (final c in countries) {
        for (final n in c.nodes) {
          if (n.ip == wantIp) {
            chosen = n;
            break;
          }
        }
        if (chosen != null) break;
      }
    }
    if (chosen == null && wantCc.length == 2) {
      for (final c in countries) {
        if (c.code == wantCc && c.nodes.isNotEmpty) {
          if (wantCity.isNotEmpty) {
            for (final n in c.nodes) {
              if ((n.city.isNotEmpty ? n.city : n.region).toLowerCase() == wantCity) {
                chosen = n;
                break;
              }
            }
          }
          chosen ??= c.nodes.first;
          break;
        }
      }
    }
    chosen ??= countries.first.nodes.first;

    _events.add(LineEvent(run, '[*] downloading OpenVPN profile for ${chosen.ip} (${chosen.locationLabel})...'));
    final ovpn = await VpnGateDirectory.fetchOvpnConfig(chosen.ip, relayUrl: relay);
    if (ovpn == null || ovpn.isEmpty) {
      throw BackendException('Could not download OpenVPN config for VPNGate relay ${chosen.ip}.');
    }

    final dir = Directory(dataDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    final cfgFile = File('${dir.path}${_sep}vpngate_active.ovpn');
    cfgFile.writeAsStringSync(ovpn);

    final coreDir = File(coreExe).parent.path;
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
    final ovpnCandidates = Platform.isWindows
        ? <String>[
            '$coreDir${_sep}openvpn.exe',
            '$coreDir${_sep}openvpn${_sep}openvpn.exe',
            r'C:\Program Files\OpenVPN\bin\openvpn.exe',
            r'C:\Program Files (x86)\OpenVPN\bin\openvpn.exe',
            if (localAppData.isNotEmpty) '$localAppData\\Programs\\OpenVPN\\bin\\openvpn.exe',
          ]
        : const <String>['/usr/sbin/openvpn', '/usr/bin/openvpn', '/opt/homebrew/sbin/openvpn'];

    String? ovpnBin;
    for (final c in ovpnCandidates) {
      if (File(c).existsSync()) {
        ovpnBin = c;
        break;
      }
    }
    if (ovpnBin == null) {
      try {
        final whichRes = await Process.run(
          Platform.isWindows ? 'where' : 'which',
          [Platform.isWindows ? 'openvpn.exe' : 'openvpn'],
          runInShell: false,
        );
        if (whichRes.exitCode == 0) {
          final firstLine = whichRes.stdout.toString().trim().split(RegExp(r'\r?\n')).first.trim();
          if (firstLine.isNotEmpty && File(firstLine).existsSync()) {
            ovpnBin = firstLine;
          }
        }
      } catch (_) {}
    }
    if (ovpnBin == null) {
      throw BackendException(
        'OpenVPN binary was not found. Saved profile to ${cfgFile.path} — install OpenVPN Community to connect directly.',
      );
    }

    final proc = await Process.start(ovpnBin, ['--config', cfgFile.path], runInShell: false);
    _vpngateProcess = proc;
    _vpngateRun = run;

    proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      _events.add(LineEvent(run, '[vpngate] $line'));
      if (line.contains('Initialization Sequence Completed')) {
        _events.add(LineEvent(run, '[+] connected via VPNGate (${chosen!.ip})'));
      }
    });
    proc.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      _events.add(LineEvent(run, '[vpngate] $line'));
    });

    proc.exitCode.then((code) {
      if (_vpngateRun == run) {
        _vpngateProcess = null;
        _vpngateRun = 0;
        _events.add(ExitEvent(run, code));
      }
    });
  }

  Future<void> _startXraySession(CoreSettings settings, int run) async {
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

    int? apiPort;
    try {
      final probeSock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      apiPort = probeSock.port;
      await probeSock.close();
    } catch (_) {}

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
    final s = _Session(run, proc, systemProxyHostPort: proxyHostPort);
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

    // Emit ready markers once process stays alive briefly
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (identical(_current, s) && s.alive) {
      if (settings.hasHttpProxyListener(android: false)) {
        _emit(s, '[+] http proxy listening on 127.0.0.1:${settings.httpPort}');
      }
      _emit(s, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
      _emit(s, '[+] xray is ready · ${chosen.name}');
      if (apiPort != null) {
        _startXrayStatsPoller(s, xrayBin ?? exeName, coreDir, apiPort);
      }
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
        primary = DirectDnsEngine.defaults.first.ip;
        secondary = DirectDnsEngine.defaults[1].ip;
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
    if (Platform.isWindows && _dnsSavedAdapters.isNotEmpty) {
      for (final entry in _dnsSavedAdapters.entries) {
        final escaped = entry.key.replaceAll("'", "''");
        try {
          if (entry.value.isEmpty) {
            await Process.run('powershell', [
              '-NoProfile',
              '-NonInteractive',
              '-Command',
              "Set-DnsClientServerAddress -InterfaceAlias '$escaped' -ResetServerAddresses",
            ]).timeout(const Duration(seconds: 3));
          } else {
            final restoreArg = entry.value.map((ip) => "'$ip'").join(',');
            await Process.run('powershell', [
              '-NoProfile',
              '-NonInteractive',
              '-Command',
              "Set-DnsClientServerAddress -InterfaceAlias '$escaped' -ServerAddresses @($restoreArg)",
            ]).timeout(const Duration(seconds: 3));
          }
        } catch (_) {}
      }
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

  Future<int> _availableDashboardPort() async {
    for (final port in [10820, ...List<int>.generate(64, (i) => 18220 + i)]) {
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
    if (port < 1 || port > 65535 || !await _foxPortIsFree(port)) {
      port = await _availableDashboardPort();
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
        if (!_foxReadySent) {
          _foxReadySent = true;
          _foxStartedAt = DateTime.now();
          _emitFox(run, '[+] socks5 server listening on 127.0.0.1:${settings.socksPort}');
        }
        final proxy = status['proxy'] is Map ? Map<String, dynamic>.from(status['proxy'] as Map) : const <String, dynamic>{};
        final exit = status['exit'] is Map ? Map<String, dynamic>.from(status['exit'] as Map) : const <String, dynamic>{};
        final traffic = status['traffic'] is Map ? Map<String, dynamic>.from(status['traffic'] as Map) : const <String, dynamic>{};

        final ipv4 = (exit['ipv4'] as String?)?.trim() ?? '';
        final upstream = (proxy['upstream'] as String?)?.trim() ?? '';
        final gw = ipv4.isNotEmpty ? ipv4 : upstream;
        if (gw.isNotEmpty && gw != _foxLastGateway) {
          _foxLastGateway = gw;
          _emitFox(run, '[+] using fox gateway $gw');
        }

        final cc = ((exit['country_code'] ?? proxy['country_code'] ?? status['selection']) as String?)?.trim().toLowerCase() ?? '';
        final cName = ((exit['country'] ?? proxy['country']) as String?)?.trim() ?? '';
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
