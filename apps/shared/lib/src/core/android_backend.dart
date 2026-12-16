import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'args.dart';
import 'dns_engine.dart';
import 'mitm_engine.dart';
import 'shard_engine.dart';
import 'xray_engine.dart';
import 'backend.dart';
import 'network_config_service.dart';
import 'persistent_db.dart';
import 'settings.dart';

/// Talks to OryvexVpnService (apps/android-src/android/.../OryvexVpnService.kt), which runs the
/// core binary from the APK's native library dir and, in VPN mode, feeds a tun device into it
/// through hev-socks5-tunnel.
///
/// Lines reach the UI two ways, and both are needed:
///  * pushed over the `oryvexcore/events` stream as they are written, and
///  * pulled every [_pollEvery] with `since(seq)` while a session is live.
/// Each line carries a sequence number from the service, so a line that arrives both ways is
/// shown once. The pull is what keeps Activity and the Connect page moving if the stream is ever
/// late or silent.
///
/// 2.4.1 subscribed to the stream in this class's constructor, which ran before Flutter's
/// bindings existed (`runOryvex(AndroidBackend())` evaluates the argument first). The subscribe
/// failed silently, no line ever arrived, and the Connect page sat on "Identity" with an empty
/// log. The stream is now attached lazily, after `WidgetsFlutterBinding.ensureInitialized()`.
class AndroidBackend implements CoreBackend {
  AndroidBackend();

  static const _method = MethodChannel('oryvexcore/core');
  static const _eventChannel = EventChannel('oryvexcore/events');
  static const _pollEvery = Duration(milliseconds: 2500);

  final _events = StreamController<BackendEvent>.broadcast();
  StreamSubscription<dynamic>? _native;
  bool _attached = false;

  /// Highest line sequence number already handed to the UI.
  int _seq = 0;

  /// The session we are following, and what we last told the UI about it.
  int _run = 0;
  bool _vpnUp = false;
  final Set<int> _exited = <int>{};

  Timer? _poll;
  bool _polling = false;
  bool _askedNotifications = false;

  /// The run whose exit we are waiting for in [stop].
  Completer<void>? _stopped;
  int _stoppingRun = 0;

  @override
  Stream<BackendEvent> get events {
    _attach();
    return _events.stream;
  }

  @override
  bool get isAndroid => true;

  @override
  bool get supportsVpn => true;

  @override
  bool get supportsSystemProxy => false;

  @override
  bool get supportsWinTun => false;

  @override
  String get platformLabel => 'Android';

  static int _int(Object? v) => v is int ? v : (v is num ? v.toInt() : 0);

  void _attach() {
    if (_attached) return;
    _attached = true;
    try {
      _native = _eventChannel.receiveBroadcastStream().listen(
        _onNative,
        onError: (Object _) {},
        cancelOnError: false,
      );
    } catch (_) {
      // No stream at all: the pull below still carries every line.
      _native = null;
    }
  }

  void _onNative(dynamic event) {
    if (event is! Map) return;
    final run = _int(event['run']);
    switch (event['type']) {
      case 'start':
        if (run > 0) {
          _run = run;
          _exited.remove(run);
          _vpnUp = false;
          _startPolling(run);
          _events.add(StartEvent(run));
        }
      case 'stopping':
        if (run > 0) {
          _startPolling(run);
          _events.add(StoppingEvent(run));
        }
      case 'line':
        if (run > _run) {
          _run = run;
          _exited.remove(run);
          _startPolling(run);
        }
        final line = event['line'];
        if (line is String) _line(run, _int(event['seq']), line);
      case 'exit':
        final code = event['code'];
        _exit(run, code is int ? code : null, userStopped: event['userStopped'] == true);
      case 'vpn':
        if (run > _run) {
          _run = run;
          _exited.remove(run);
          _startPolling(run);
        }
        final error = event['error'];
        _vpn(run, event['up'] == true, error is String ? error : null);
    }
  }

  void _line(int run, int seq, String line) {
    if (seq > 0) {
      if (seq <= _seq) return; // Already delivered by the other path.
      _seq = seq;
    }
    _events.add(LineEvent(run, line));
  }

  void _vpn(int run, bool up, String? error) {
    _vpnUp = up;
    _events.add(VpnEvent(run, up, error));
  }

  void _exit(int run, int? code, {bool userStopped = false}) {
    if (run != 0 && !_exited.add(run)) return; // Exit already reported for this session.
    _events.add(ExitEvent(run, code, userStopped: userStopped));
    final waiting = _stopped;
    if (waiting != null && !waiting.isCompleted && (run == _stoppingRun || _stoppingRun == 0)) {
      waiting.complete();
    }
    if (run == _run) _stopPolling();
  }

  // --- pull ---------------------------------------------------------------------------------

  void _startPolling(int run) {
    _run = run;
    _poll ??= Timer.periodic(_pollEvery, (_) => _pull());
  }

  void _stopPolling() {
    _poll?.cancel();
    _poll = null;
  }

  Future<void> _pull() async {
    if (_polling) return;
    _polling = true;
    try {
      final r = await _method.invokeMapMethod<String, dynamic>('since', {'seq': _seq});
      if (r == null) return;
      final run = _int(r['run']);
      final lines = (r['lines'] as List?) ?? const [];
      final seqs = (r['seqs'] as List?) ?? const [];
      for (var i = 0; i < lines.length; i++) {
        final text = lines[i];
        if (text is String) _line(run, i < seqs.length ? _int(seqs[i]) : 0, text);
      }
      // A newer live session than the one we follow (the system's always-on VPN started one):
      // follow it from now on. Older sessions are never adopted; their state is history.
      if (r['running'] == true && run > _run) {
        _run = run;
        _exited.remove(run);
        _events.add(StartEvent(run));
      }
      final up = r['vpn'] == true;
      if (up != _vpnUp && run == _run) {
        final err = r['vpnError'];
        _vpn(run, up, !up && err is String ? err : null);
      }
      if (r['running'] != true && run == _run && run != 0) {
        final code = r['exitCode'];
        _exit(run, code is int ? code : null, userStopped: r['userStopped'] == true);
      }
    } catch (_) {
      // The service is between states; the next tick asks again.
    } finally {
      _polling = false;
    }
  }

  // --- CoreBackend --------------------------------------------------------------------------

  /// The service's state. The controller calls this once, on launch, and shows the returned
  /// lines itself, so they count as delivered: the pull will not hand them over a second time.
  @override
  Future<BackendStatus> status() => _snapshot(adopt: true);

  Future<BackendStatus> _snapshot({required bool adopt}) async {
    _attach();
    try {
      final r = await _method.invokeMapMethod<String, dynamic>('status');
      if (r == null) return const BackendStatus(running: false);
      final lines = (r['lines'] as List?)?.whereType<String>().toList() ?? const <String>[];
      final seq = _int(r['seq']);
      if (adopt && seq > _seq) _seq = seq;
      final run = _int(r['run']);
      final running = r['running'] == true;
      _vpnUp = r['vpn'] == true;
      if (running) _startPolling(run);
      return BackendStatus(
        running: running,
        run: run,
        lines: lines,
        vpnUp: _vpnUp,
      );
    } catch (_) {
      return const BackendStatus(running: false);
    }
  }


  @override
  Future<Map<String, dynamic>> foxRequest(String method, String path, [Map<String, dynamic>? body]) async {
    try {
      final raw = await _method.invokeMethod<String>('foxRequest', {
        'method': method, 'path': path, if (body != null) 'body': jsonEncode(body),
      });
      final value = jsonDecode(raw ?? '{}');
      if (value is Map<String, dynamic>) return value;
      throw BackendException('Unexpected response from Fox.');
    } on PlatformException catch (e) {
      throw BackendException(e.message ?? e.code);
    } on MissingPluginException {
      throw BackendException('Fox is not available in this build.');
    }
  }

  /// Requests Android 13+ (API 33+) to add the OryvexVPN Quick Settings tile.
  ///
  /// Returns `'added'`, `'already_added'`, `'not_added'`, `'unsupported'`, or `'error'`.
  Future<String> requestAddQuickTile() async {
    try {
      return await _method.invokeMethod<String>('requestAddQuickTile') ?? 'error';
    } on PlatformException {
      return 'error';
    } on MissingPluginException {
      return 'unsupported';
    }
  }

  @override
  Future<void> start(CoreSettings settings, int run) async {
    _attach();
    final String dir;
    try {
      dir = await _method.invokeMethod<String>('configDir') ?? '';
    } on PlatformException catch (e) {
      throw BackendException(e.message ?? e.code);
    } on MissingPluginException {
      throw BackendException('The Android service is not available in this build.');
    }
    if (dir.isNotEmpty) {
      OryvexDb.setAndroidFilesDir(dir);
      await NetworkConfigService.syncMirrorFirst(
        cachePath: '$dir/network-config.json',
        timeout: const Duration(seconds: 4),
      );
    }
    var args = buildCoreArgs(settings, configPath: '$dir/oryvexcore.toml', android: true);
    if (settings.xrayOnly) {
      if (settings.xrayProfiles.isEmpty) {
        throw BackendException('No Xray servers added yet. Import a VLESS, VMess, Trojan, SS, or subscription link first.');
      }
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
      int apiPort = 18290;
      try {
        final probeSock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        apiPort = probeSock.port;
        await probeSock.close();
      } catch (_) {}
      final cfgPath = '$dir/xray_config.json';
      File(cfgPath).writeAsStringSync(
        XrayEngine.buildXrayConfig(chosen, settings, android: true, apiPort: apiPort),
      );
      args = <String>['run', '-c', cfgPath, '--xray-name', chosen.name, '--xray-api-port', '$apiPort'];
    } else if (settings.mitmOnly) {
      final genErr = await MitmCertService.generateCa(dataDir: dir);
      if (genErr != null) {
        throw BackendException(genErr);
      }
      await MitmEngine.syncMirrorConfig(cacheDir: dir, force: false);
      final activeIp = await MitmEngine.resolveActiveGoogleIp(settings);
      int apiPort = 18292;
      try {
        final probeSock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        apiPort = probeSock.port;
        await probeSock.close();
      } catch (_) {}
      final cfgPath = '$dir/mitm_config.json';
      File(cfgPath).writeAsStringSync(
        MitmEngine.buildLiveConfig(
          settings,
          certPath: MitmCertService.certFile(dir).path,
          keyPath: MitmCertService.keyFile(dir).path,
          android: true,
          activeGoogleIp: activeIp,
          apiPort: apiPort,
        ),
      );
      args = <String>[
        'run', '-c', cfgPath,
        '--xray-name', 'MITM · $activeIp',
        '--xray-api-port', '$apiPort',
      ];
    } else if (settings.shardOnly) {
      await ShardEngine.syncMirrorPool(
        cacheDir: dir,
        customCfIp: settings.shardCustomCfIp,
        force: false,
      );
      var candidates = ShardEngine.buildCandidateQueue(settings: settings);
      if (candidates.isEmpty) {
        await ShardEngine.syncMirrorPool(
          cacheDir: dir,
          customCfIp: settings.shardCustomCfIp,
          force: true,
        );
        candidates = ShardEngine.buildCandidateQueue(settings: settings);
      }
      if (candidates.isEmpty) {
        throw BackendException('SHARD mirror pool is empty right now. Tap Sync Pool and try again.');
      }
      var raced = await ShardEngine.raceCandidatesTcp(
        candidates,
        customSni: settings.shardCustomSni,
      );
      if (raced == null) {
        ShardEngine.advanceRotation(4);
        final freshCandidates = ShardEngine.buildCandidateQueue(settings: settings);
        if (freshCandidates.isNotEmpty) {
          raced = await ShardEngine.raceCandidatesTcp(
            freshCandidates,
            customSni: settings.shardCustomSni,
          );
        }
      }
      if (raced == null) {
        throw BackendException(
          'No live SHARD route passed TLS/TCP verification. Try another Cloudflare IP, Custom SNI, or tap Connect again.',
        );
      }
      final chosen = raced.node;
      ShardEngine.markConnectedIp(
        chosen.address,
        summary: '${chosen.address}:${chosen.port} · ${raced.rttMs}ms',
      );
      int apiPort = 18290;
      try {
        final probeSock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        apiPort = probeSock.port;
        await probeSock.close();
      } catch (_) {}
      final cfgPath = '$dir/shard_config.json';
      File(cfgPath).writeAsStringSync(
        ShardEngine.buildLiveConfig(chosen, settings, android: true, apiPort: apiPort),
      );
      args = <String>[
        'run', '-c', cfgPath,
        '--xray-name', 'SHARD · ${chosen.address}:${chosen.port}',
        '--xray-api-port', '$apiPort',
      ];
    } else if (settings.astralOnly) {
      final mode = settings.astralCoreMode.trim().toLowerCase();
      final region = settings.astralRegion.trim().toUpperCase();
      final astralDir = '$dir/astral';
      final relayUrl = settings.effectiveAstralRelay;
      final cdnSets = settings.astralCdnSets.isEmpty
          ? ''
          : settings.astralCdnSets.join(',');
      final fragSize = settings.astralFragmentSize.trim().isEmpty ? '8-16' : settings.astralFragmentSize.trim();
      final fragDelay = settings.astralFragmentDelay.trim().isEmpty ? '2-10' : settings.astralFragmentDelay.trim();
      final extraPulse = <String>[
        '--astral-carrier', settings.astralCarrier,
        '--astral-transport', settings.astralTransport,
        '--astral-sni', settings.astralMasqueSni.trim().isEmpty ? 'chatgpt.com' : settings.astralMasqueSni.trim(),
        '--astral-scan', settings.astralScan,
        '--astral-ip', settings.astralIp,
        '--astral-fragment', settings.astralFragment ? '1' : '0',
        '--astral-fragment-size', fragSize,
        '--astral-fragment-delay', fragDelay,
        '--astral-noize', settings.astralNoize.trim().isEmpty ? 'auto' : settings.astralNoize.trim(),
        '--astral-core-transport', settings.astralCoreTransport.trim().isEmpty ? 'auto' : settings.astralCoreTransport.trim(),
        '--astral-cdn-sets', cdnSets,
        if (relayUrl.isNotEmpty) ...['--astral-relay-url', relayUrl],
      ];
      if (mode == 'only') {
        args = <String>[
          '--astral-mode', 'only',
          '--astral-country', region,
          '--astral-data-dir', astralDir,
          ...extraPulse,
        ];
      } else {
        int carrierPort = 18294;
        try {
          final sock = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
          carrierPort = sock.port;
          await sock.close();
        } catch (_) {}
        final carrierSettings = CoreSettings.fromJson(settings.toJson())
          ..socksPort = (mode == 'reverse') ? settings.socksPort : carrierPort
          ..httpProxy = false
          ..systemProxy = false
          ..shareLan = false;
        if (mode == 'reverse') {
          // Psiphon carries TCP only; WARP over Psiphon requires MASQUE/Gool/MiM over HTTP/2.
          if (carrierSettings.astralCarrier == 'wg' || carrierSettings.astralCarrier == 'auto') {
            carrierSettings.astralCarrier = 'masque';
          }
          carrierSettings.astralTransport = 'h2';
        }
        final carrierArgs = buildCoreArgs(
          carrierSettings,
          configPath: '$dir/oryvexcore.toml',
          android: true,
        );
        args = <String>[
          ...carrierArgs,
          '--astral-mode', mode,
          '--astral-country', region,
          '--astral-data-dir', astralDir,
          '--astral-carrier-port', '$carrierPort',
          ...extraPulse,
        ];
      }
    } else if (settings.dnsOnly) {
      var primary = settings.dnsPrimary.trim();
      var secondary = settings.dnsSecondary.trim();
      if (!DirectDnsEngine.isIpv4(primary)) primary = '';
      if (!DirectDnsEngine.isIpv4(secondary)) secondary = '';
      if (settings.dnsAutoSelect || primary.isEmpty) {
        final servers = DirectDnsEngine.activeServers(
          userList: settings.dnsUserList,
          disabledDefaults: settings.dnsDisabledDefaults,
        );
        final domains = DirectDnsEngine.parseDomains(settings.dnsRaceDomains);
        final ranked = DirectDnsEngine.rank(
          await DirectDnsEngine.race(servers: servers, domains: domains),
        );
        if (ranked.isNotEmpty) {
          primary = ranked.first.server.ip;
          if (ranked.length > 1) secondary = ranked[1].server.ip;
        } else if (primary.isEmpty) {
          final dnsList = DirectDnsEngine.effectiveDefaults();
          primary = dnsList.first.ip;
          secondary = dnsList.length > 1 ? dnsList[1].ip : dnsList.first.ip;
        }
      }
      args = <String>['--dns-primary', primary, if (secondary.isNotEmpty) ...<String>['--dns-secondary', secondary]];
    } else if (settings.sniSpoofOnly) {
      final snap = NetworkConfigService.current;
      final customPool = settings.sniSpoofCustomScanList
          .split(RegExp(r'[\r\n,]+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e.contains('.'))
          .toList();
      final pool = <String>[...customPool, ...snap.sniSpoofScanSnis];
      final fakeSni = (settings.sniSpoofAutoSelectSni || settings.sniSpoofFakeSni.trim().isEmpty)
          ? (pool.isNotEmpty ? pool.first : snap.sniSpoofDefaultFakeSni)
          : settings.sniSpoofFakeSni.trim();
      final listenPort = settings.sniSpoofListenPort >= 1024 && settings.sniSpoofListenPort <= 65535
          ? settings.sniSpoofListenPort
          : snap.sniSpoofDefaultListenPort;
      if (settings.sniSpoofMode == 'xray') {
        final xrayProfile = settings.resolveSniSpoofXrayProfile();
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
        final target = '$formattedHost:${xrayProfile.port}';
        final spoofDir = Directory('$dir/snispoof');
        if (!await spoofDir.exists()) await spoofDir.create(recursive: true);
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
        await File('${spoofDir.path}/config.json')
            .writeAsString(const JsonEncoder.withIndent('  ').convert(cfgMap));

        final chainedJson = Map<String, dynamic>.from(xrayProfile.toJson());
        if ((chainedJson['sni'] as String? ?? '').isEmpty) {
          chainedJson['sni'] = xrayProfile.host;
        }
        chainedJson['host'] = '127.0.0.1';
        chainedJson['port'] = listenPort;
        final chainedProfile = XrayProfile.fromJson(chainedJson) ?? xrayProfile;
        final xrayCfgPath = '$dir/xray_config.json';
        await File(xrayCfgPath).writeAsString(
          XrayEngine.buildXrayConfig(chainedProfile, settings, android: true),
        );
        args = <String>['run', '-c', xrayCfgPath, '--snispoof-xray', '--xray-name', xrayProfile.name];
      }
    }
    _exited.remove(run);
    _vpnUp = false;
    _startPolling(run);
    try {
      await _method.invokeMethod('start', {
        'args': args,
        'vpn': settings.vpnMode,
        'protocol': settings.protocol,
        'socksPort': settings.socksPort,
        'fakeDns': settings.fakeDns || settings.bypassOnly || settings.veyloOnly,
        'ipv6': settings.vpnIpv6,
        'runId': run,
        'veyloBypassApps': settings.veyloOnly && settings.veyloFirewallEnabled ? settings.veyloBypassApps : const <String>[],
        'veyloBlockedApps': settings.veyloOnly && settings.veyloFirewallEnabled ? settings.veyloBlockedApps : const <String>[],
      });
    } on PlatformException catch (e) {
      _stopPolling();
      if (e.code == 'VPN_DENIED') {
        throw BackendException('VPN permission was not granted. Allow it, or turn off Whole-device VPN.');
      }
      throw BackendException(e.message ?? e.code);
    } on MissingPluginException {
      _stopPolling();
      throw BackendException('The Android service is not available in this build.');
    }
    if (!_askedNotifications) {
      _askedNotifications = true;
      try {
        await _method.invokeMethod('requestNotifications');
      } catch (_) {}
    }
  }

  @override
  Future<void> stop() async {
    final st = await _snapshot(adopt: false);
    if (!st.running) return;
    final waiting = Completer<void>();
    _stopped = waiting;
    _stoppingRun = st.run;
    _startPolling(st.run);
    try {
      await _method.invokeMethod('stop');
    } catch (_) {}
    await waiting.future.timeout(const Duration(seconds: 8), onTimeout: () {});
    _stopped = null;
    _stoppingRun = 0;
  }

  /// On Android the service keeps running when the UI closes; that is the point of it.
  @override
  Future<void> showNotification({required int id, required String title, required String body, String? url}) async {
    try {
      await _method.invokeMethod<void>('showNotification', {
        'id': id,
        'title': title,
        'body': body,
        if (url != null) 'url': url,
      });
    } catch (_) {}
  }

  @override
  Future<List<Map<Object?, Object?>>> listInstalledApps() async {
    try {
      final raw = await _method.invokeMethod<List<Object?>>('listInstalledApps');
      if (raw == null) return const <Map<Object?, Object?>>[];
      return raw.whereType<Map<Object?, Object?>>().toList();
    } catch (_) {
      return const <Map<Object?, Object?>>[];
    }
  }

  @override
  Future<int> resetWarpIdentity() async {
    var removed = 0;
    try {
      final dir = await _method.invokeMethod<String>('configDir') ?? '';
      if (dir.isEmpty) return 0;
      final candidates = <String>[
        '$dir/oryvexcore.toml',
        '$dir/aether.toml',
        '$dir/aether-masque.toml',
        '$dir/aether-masque-gool.toml',
        '$dir/astral/aether.toml',
        '$dir/astral/aether-masque.toml',
        '$dir/astral/aether-masque-gool.toml',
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
    } catch (_) {}
    return removed;
  }

  @override
  Future<AppPermissionsStatus> checkPermissions() async {
    try {
      final raw = await _method.invokeMethod<Map<Object?, Object?>>('checkPermissions');
      if (raw == null) return const AppPermissionsStatus(platform: 'android');
      return AppPermissionsStatus(
        platform: (raw['platform'] as String?) ?? 'android',
        vpnGranted: raw['vpnGranted'] == true,
        notificationsGranted: raw['notificationsGranted'] == true,
        batteryUnrestricted: raw['batteryUnrestricted'] == true,
        elevatedOrRoot: raw['elevatedOrRoot'] == true,
        sniSpoofNativeReady: raw['sniSpoofNativeReady'] == true,
        detail: (raw['detail'] as String?) ?? '',
      );
    } catch (_) {
      return const AppPermissionsStatus(platform: 'android');
    }
  }

  @override
  Future<bool> requestVpnPermission() async {
    try {
      return await _method.invokeMethod<bool>('requestVpnPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    try {
      return await _method.invokeMethod<bool>('requestNotificationPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openBatteryOptimizationSettings() async {
    try {
      return await _method.invokeMethod<bool>('openBatteryOptimizationSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestElevatedOrRoot() async {
    try {
      return await _method.invokeMethod<bool>('requestElevatedOrRoot') ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> shutdown() async {}

  /// Not part of [CoreBackend]: lets tests and hot restarts drop the native subscription.
  Future<void> detach() async {
    _stopPolling();
    await _native?.cancel();
    _native = null;
    _attached = false;
  }
}
