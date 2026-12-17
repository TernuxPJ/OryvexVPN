import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'controller.dart';
import 'repo_fetch.dart';
import 'settings.dart';

// ── Win32 Named Pipe FFI bindings (kernel32.dll) for official Discord Desktop IPC ──

typedef _CreateFileWNative = IntPtr Function(
  Pointer<Utf16> lpFileName,
  Uint32 dwDesiredAccess,
  Uint32 dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  Uint32 dwCreationDisposition,
  Uint32 dwFlagsAndAttributes,
  IntPtr hTemplateFile,
);
typedef _CreateFileWDart = int Function(
  Pointer<Utf16> lpFileName,
  int dwDesiredAccess,
  int dwShareMode,
  Pointer<Void> lpSecurityAttributes,
  int dwCreationDisposition,
  int dwFlagsAndAttributes,
  int hTemplateFile,
);

typedef _WriteFileNative = Int32 Function(
  IntPtr hFile,
  Pointer<Uint8> lpBuffer,
  Uint32 nNumberOfBytesToWrite,
  Pointer<Uint32> lpNumberOfBytesWritten,
  Pointer<Void> lpOverlapped,
);
typedef _WriteFileDart = int Function(
  int hFile,
  Pointer<Uint8> lpBuffer,
  int nNumberOfBytesToWrite,
  Pointer<Uint32> lpNumberOfBytesWritten,
  Pointer<Void> lpOverlapped,
);

typedef _ReadFileNative = Int32 Function(
  IntPtr hFile,
  Pointer<Uint8> lpBuffer,
  Uint32 nNumberOfBytesToRead,
  Pointer<Uint32> lpNumberOfBytesRead,
  Pointer<Void> lpOverlapped,
);
typedef _ReadFileDart = int Function(
  int hFile,
  Pointer<Uint8> lpBuffer,
  int nNumberOfBytesToRead,
  Pointer<Uint32> lpNumberOfBytesRead,
  Pointer<Void> lpOverlapped,
);

typedef _PeekNamedPipeNative = Int32 Function(
  IntPtr hNamedPipe,
  Pointer<Void> lpBuffer,
  Uint32 nBufferSize,
  Pointer<Uint32> lpBytesRead,
  Pointer<Uint32> lpTotalBytesAvail,
  Pointer<Uint32> lpBytesLeftThisMessage,
);
typedef _PeekNamedPipeDart = int Function(
  int hNamedPipe,
  Pointer<Void> lpBuffer,
  int nBufferSize,
  Pointer<Uint32> lpBytesRead,
  Pointer<Uint32> lpTotalBytesAvail,
  Pointer<Uint32> lpBytesLeftThisMessage,
);

typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

typedef _GetLastErrorNative = Uint32 Function();
typedef _GetLastErrorDart = int Function();

typedef DiscordRpcLogCallback = void Function(String level, String message);

/// Realtime timing configuration for Discord Rich Presence.
///
/// Always boots immediately with [DiscordRpcConfig.builtIn] defaults (zero startup delay),
/// then checks `mirror/discord-rpc.json` every [mirrorRefreshHours] hours (default 2h)
/// and hot-applies updated timings while falling back cleanly to built-in values if unreachable.
class DiscordRpcConfig {
  const DiscordRpcConfig({
    this.retrySeconds = 3,
    this.keepaliveSeconds = 4,
    this.presenceSyncSeconds = 5,
    this.androidReconnectSeconds = 5,
    this.mirrorRefreshHours = 2,
    this.fromMirror = false,
  });

  static const DiscordRpcConfig builtIn = DiscordRpcConfig();

  final int retrySeconds;
  final int keepaliveSeconds;
  final int presenceSyncSeconds;
  final int androidReconnectSeconds;
  final int mirrorRefreshHours;
  final bool fromMirror;

  static int _clampInt(dynamic raw, int fallback, int minV, int maxV) {
    final v = raw is int ? raw : int.tryParse('${raw ?? ''}');
    if (v == null) return fallback;
    return v.clamp(minV, maxV);
  }

  factory DiscordRpcConfig.fromJson(Map<String, dynamic> j, {bool fromMirror = true}) {
    return DiscordRpcConfig(
      retrySeconds: _clampInt(j['retry_seconds'], builtIn.retrySeconds, 2, 60),
      keepaliveSeconds: _clampInt(j['keepalive_seconds'], builtIn.keepaliveSeconds, 2, 60),
      presenceSyncSeconds: _clampInt(j['presence_sync_seconds'], builtIn.presenceSyncSeconds, 3, 120),
      androidReconnectSeconds: _clampInt(j['android_reconnect_seconds'], builtIn.androidReconnectSeconds, 3, 60),
      mirrorRefreshHours: _clampInt(j['mirror_refresh_hours'], builtIn.mirrorRefreshHours, 1, 24),
      fromMirror: fromMirror,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': 1,
        'retry_seconds': retrySeconds,
        'keepalive_seconds': keepaliveSeconds,
        'presence_sync_seconds': presenceSyncSeconds,
        'android_reconnect_seconds': androidReconnectSeconds,
        'mirror_refresh_hours': mirrorRefreshHours,
      };

  bool sameTimings(DiscordRpcConfig other) =>
      retrySeconds == other.retrySeconds &&
      keepaliveSeconds == other.keepaliveSeconds &&
      presenceSyncSeconds == other.presenceSyncSeconds &&
      androidReconnectSeconds == other.androidReconnectSeconds &&
      mirrorRefreshHours == other.mirrorRefreshHours;
}

/// Immutable snapshot of OryvexVPN state used to build a Discord Rich Presence activity.
class DiscordPresenceSnapshot {
  const DiscordPresenceSnapshot({
    required this.state,
    required this.protocolKey,
    required this.protocolLabel,
    required this.settings,
    this.countryCode,
    this.countryLabel,
    this.city,
    this.connectedAt,
    this.fullTunnel = false,
  });

  final CoreState state;
  final String protocolKey;
  final String protocolLabel;
  final CoreSettings settings;
  final String? countryCode;
  final String? countryLabel;
  final String? city;
  final DateTime? connectedAt;
  final bool fullTunnel;

  /// Compact equality key so identical UI ticks never trigger redundant Discord updates.
  String get dedupeKey => <Object?>[
        state.name,
        protocolKey,
        protocolLabel,
        countryCode ?? '',
        countryLabel ?? '',
        city ?? '',
        connectedAt?.millisecondsSinceEpoch ?? 0,
        fullTunnel,
        settings.discordRpcEnabled,
        settings.discordRpcShowWhenDisconnected,
        settings.discordRpcShowProtocol,
        settings.discordRpcShowLocation,
        settings.discordRpcShowElapsed,
        settings.discordRpcShowButton,
        settings.discordAndroidToken.trim().isNotEmpty ? settings.discordAndroidToken.trim().hashCode : 0,
      ].join('|');
}

/// Cross-platform Discord Rich Presence engine for OryvexVPN.
///
/// - **Windows:** Uses official local Discord Desktop Named Pipe IPC (`\\.\pipe\discord-ipc-0..9`)
///   via native Win32 FFI (`kernel32.dll`) — zero external packages, zero login, 100% official.
///   Waits asynchronously for Discord's `DISPATCH`/`READY` handshake before sending `SET_ACTIVITY`,
///   verifies Discord's `SET_ACTIVITY` ACK/ERROR reply, and logs lifecycle events to Activity.
/// - **Android:** Optional opt-in Discord Gateway WebSocket (`wss://gateway.discord.gg/?v=10&encoding=json`)
///   when the user provides their own token locally in Settings (since Discord Android exposes no local IPC).
/// - **Mirror Timing Sync:** Starts immediately with built-in realtime timings (`3s` retry / `4s` keepalive /
///   `5s` presence heartbeat), then checks `mirror/discord-rpc.json` every 2 hours in the background and
///   falls back seamlessly to built-in values if the mirror is unreachable.
class DiscordRpcService {
  DiscordRpcService({
    void Function()? onStatusChanged,
    DiscordRpcLogCallback? onLog,
    this.allowInTests = false,
  })  : _onStatusChanged = onStatusChanged,
        _onLog = onLog;

  static const String applicationId = '1583062078174789664';
  static const String appName = 'OryvexVPN';
  static const String largeImageKey = 'oryvex_logo';
  static const String disconnectedImageKey = 'status_disconnected';
  static const String websiteUrl = 'https://oryvex.top';
  static const String flagBaseUrl = 'https://oryvex.top/assets/flags';
  static const String mirrorPath = 'mirror/discord-rpc.json';

  static const String _prefConfigJson = 'oryvex_discord_rpc_mirror_cfg_v1';
  static const String _prefLastCheckedMs = 'oryvex_discord_rpc_mirror_checked_v1';

  static const int opHandshake = 0;
  static const int opFrame = 1;
  static const int opClose = 2;
  static const int opPing = 3;
  static const int opPong = 4;

  static final RegExp _isoCountryRe = RegExp(r'^[a-z]{2}$');

  final void Function()? _onStatusChanged;
  final DiscordRpcLogCallback? _onLog;
  final bool allowInTests;

  _WindowsDiscordIpc? _winIpc;
  _AndroidDiscordGateway? _androidGw;
  DiscordPresenceSnapshot? _lastSnapshot;
  Map<String, dynamic>? _activeActivity;
  String? _lastKey;
  Timer? _retryTimer;
  Timer? _keepaliveTimer;
  Timer? _presenceSyncTimer;
  Timer? _mirrorTimer;
  Timer? _initialMirrorTimer;
  bool _disposed = false;
  bool _connected = false;
  bool _reconnecting = false;
  bool _winSyncing = false;
  bool _winSyncPending = false;
  bool _loggedWaiting = false;
  bool _mirrorStarted = false;
  bool _mirrorFetching = false;
  String _statusText = 'Disabled';
  String? _lastError;
  String? _discordUsername;
  String? _activePipe;
  DateTime? _lastMirrorSyncAt;
  DateTime? _lastPresenceSentAt;
  DiscordRpcConfig _config = DiscordRpcConfig.builtIn;

  bool get isConnected => _connected;
  bool get isReconnecting => _reconnecting;
  String get statusText => _statusText;
  String? get lastError => _lastError;
  String? get discordUsername => _discordUsername;
  String? get activePipe => _activePipe;
  DiscordRpcConfig get config => _config;
  String get configSourceLabel => _config.fromMirror ? 'Mirror' : 'Built-in';
  DateTime? get lastMirrorSyncAt => _lastMirrorSyncAt;
  DateTime? get lastPresenceSentAt => _lastPresenceSentAt;
  Map<String, dynamic>? get activeActivity => _activeActivity;

  void _log(String level, String message) {
    if (_disposed) return;
    _onLog?.call(level, message);
  }

  /// Builds the public HTTPS PNG flag URL hosted on oryvex.top for a 2-letter ISO country code.
  static String? flagUrlForCountry(String? rawCode) {
    final code = (rawCode ?? '').trim().toLowerCase();
    if (!_isoCountryRe.hasMatch(code)) return null;
    return '$flagBaseUrl/$code.png';
  }

  /// Encodes a Discord IPC binary frame: `[uint32le opcode][uint32le length][utf8 payload]`.
  static Uint8List encodeIpcFrame(int opcode, Map<String, dynamic> payload) {
    final body = utf8.encode(jsonEncode(payload));
    final out = Uint8List(8 + body.length);
    final bd = ByteData.sublistView(out);
    bd.setUint32(0, opcode, Endian.little);
    bd.setUint32(4, body.length, Endian.little);
    out.setRange(8, 8 + body.length, body);
    return out;
  }

  /// Decodes a Discord IPC binary frame header + JSON body if [bytes] contains a complete frame.
  static ({int opcode, Map<String, dynamic> payload})? decodeIpcFrame(Uint8List bytes) {
    if (bytes.length < 8) return null;
    final bd = ByteData.sublistView(bytes);
    final opcode = bd.getUint32(0, Endian.little);
    final len = bd.getUint32(4, Endian.little);
    if (len <= 0 || bytes.length < 8 + len) return null;
    try {
      final decoded = jsonDecode(utf8.decode(bytes.sublist(8, 8 + len)));
      if (decoded is Map<String, dynamic>) {
        return (opcode: opcode, payload: decoded);
      }
    } catch (_) {}
    return null;
  }

  /// Extracts all complete Discord IPC frames from a mutable byte [buffer],
  /// leaving any trailing partial frame bytes intact for the next read.
  static List<({int opcode, Map<String, dynamic> payload})> drainIpcFrames(List<int> buffer) {
    final frames = <({int opcode, Map<String, dynamic> payload})>[];
    while (buffer.length >= 8) {
      final header = Uint8List.fromList(buffer.sublist(0, 8));
      final bd = ByteData.sublistView(header);
      final opcode = bd.getUint32(0, Endian.little);
      final len = bd.getUint32(4, Endian.little);
      if (len <= 0 || len > 1024 * 1024) {
        buffer.clear();
        break;
      }
      if (buffer.length < 8 + len) break;
      final bodyBytes = buffer.sublist(8, 8 + len);
      buffer.removeRange(0, 8 + len);
      try {
        final decoded = jsonDecode(utf8.decode(bodyBytes));
        if (decoded is Map<String, dynamic>) {
          frames.add((opcode: opcode, payload: decoded));
        }
      } catch (_) {}
    }
    return frames;
  }

  /// Builds the Discord Rich Presence `activity` object for Windows IPC (`SET_ACTIVITY`).
  /// Returns `null` when presence should be cleared (disabled or hidden while disconnected).
  static Map<String, dynamic>? buildIpcActivity(DiscordPresenceSnapshot snap) {
    final s = snap.settings;
    if (!s.discordRpcEnabled) return null;

    final buttons = s.discordRpcShowButton
        ? <Map<String, String>>[
            const <String, String>{
              'label': 'Download OryvexVPN',
              'url': websiteUrl,
            },
          ]
        : null;

    if (snap.state == CoreState.stopped || snap.state == CoreState.stopping) {
      if (!s.discordRpcShowWhenDisconnected) return null;
      return <String, dynamic>{
        'details': 'Disconnected',
        'state': 'Standby · Not protected',
        'assets': <String, dynamic>{
          'large_image': largeImageKey,
          'large_text': appName,
          'small_image': disconnectedImageKey,
          'small_text': 'Disconnected',
        },
        if (buttons != null) 'buttons': buttons,
      };
    }

    if (snap.state == CoreState.starting ||
        snap.state == CoreState.connecting ||
        snap.state == CoreState.reconnecting) {
      final verb = snap.state == CoreState.reconnecting ? 'Reconnecting' : 'Connecting';
      final details = s.discordRpcShowProtocol && snap.protocolLabel.isNotEmpty
          ? '$verb · ${snap.protocolLabel}'
          : '$verb…';
      return <String, dynamic>{
        'details': details,
        'state': 'Establishing encrypted tunnel',
        'assets': <String, dynamic>{
          'large_image': largeImageKey,
          'large_text': appName,
          'small_image': disconnectedImageKey,
          'small_text': verb,
        },
        if (buttons != null) 'buttons': buttons,
      };
    }

    // CoreState.connected
    final protoSuffix = snap.fullTunnel ? ' (TUN)' : '';
    final details = s.discordRpcShowProtocol && snap.protocolLabel.isNotEmpty
        ? 'Connected · ${snap.protocolLabel}$protoSuffix'
        : 'Connected · Protected';

    final city = (snap.city ?? '').trim();
    final country = (snap.countryLabel ?? '').trim();
    final cc = (snap.countryCode ?? '').trim().toLowerCase();
    final flagUrl = flagUrlForCountry(cc);

    String stateLine = 'Encrypted Tunnel';
    if (s.discordRpcShowLocation) {
      if (city.isNotEmpty && country.isNotEmpty) {
        stateLine = '$city, $country';
      } else if (country.isNotEmpty) {
        stateLine = country;
      } else if (cc.isNotEmpty) {
        stateLine = cc.toUpperCase();
      }
    }

    final assets = <String, dynamic>{
      'large_image': largeImageKey,
      'large_text': appName,
      if (s.discordRpcShowLocation && flagUrl != null) ...<String, dynamic>{
        'small_image': flagUrl,
        'small_text': country.isNotEmpty ? country : cc.toUpperCase(),
      },
    };

    return <String, dynamic>{
      'details': details,
      'state': stateLine,
      if (s.discordRpcShowElapsed && snap.connectedAt != null)
        'timestamps': <String, dynamic>{
          'start': snap.connectedAt!.millisecondsSinceEpoch ~/ 1000,
        },
      'assets': assets,
      if (buttons != null) 'buttons': buttons,
    };
  }

  /// Builds the Discord Gateway `OP 3` activity payload for Android.
  static Map<String, dynamic>? buildGatewayActivity(
    DiscordPresenceSnapshot snap, {
    String? resolvedSmallImage,
    String? resolvedLargeImage,
  }) {
    final ipc = buildIpcActivity(snap);
    if (ipc == null) return null;

    final assets = Map<String, dynamic>.from(ipc['assets'] as Map<String, dynamic>);
    if (resolvedLargeImage != null && resolvedLargeImage.isNotEmpty) {
      assets['large_image'] = resolvedLargeImage;
    }
    if (resolvedSmallImage != null && resolvedSmallImage.isNotEmpty) {
      assets['small_image'] = resolvedSmallImage;
    }

    final out = <String, dynamic>{
      'application_id': applicationId,
      'name': appName,
      'type': 0, // Playing
      'details': ipc['details'],
      'state': ipc['state'],
      'assets': assets,
    };

    if (snap.settings.discordRpcShowElapsed &&
        snap.state == CoreState.connected &&
        snap.connectedAt != null) {
      out['timestamps'] = <String, dynamic>{
        'start': snap.connectedAt!.millisecondsSinceEpoch,
      };
    }

    if (snap.settings.discordRpcShowButton) {
      out['buttons'] = const <String>['Download OryvexVPN'];
      out['metadata'] = const <String, dynamic>{
        'button_urls': <String>[websiteUrl],
      };
    }

    return out;
  }

  /// Starts the built-in-first + 2-hour background mirror sync lifecycle (safe no-op in tests).
  void _ensureMirrorSyncStarted() {
    if (_mirrorStarted || _disposed) return;
    if (!allowInTests && Platform.environment.containsKey('FLUTTER_TEST')) return;
    _mirrorStarted = true;
    unawaited(_bootMirrorConfigLifecycle());
  }

  Future<void> _bootMirrorConfigLifecycle() async {
    // 1. Always start immediately with built-in defaults (already active),
    //    then hydrate any cached mirror config if present.
    DateTime? lastChecked;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_prefConfigJson);
      final checkedMs = prefs.getInt(_prefLastCheckedMs);
      if (checkedMs != null && checkedMs > 0) {
        lastChecked = DateTime.fromMillisecondsSinceEpoch(checkedMs);
        _lastMirrorSyncAt = lastChecked;
      }
      if (cachedJson != null && cachedJson.isNotEmpty) {
        final decoded = jsonDecode(cachedJson);
        if (decoded is Map<String, dynamic>) {
          _applyConfig(DiscordRpcConfig.fromJson(decoded, fromMirror: true), quiet: true);
        }
      }
    } catch (_) {
      // Built-in defaults remain active.
    }
    if (_disposed) return;

    // 2. Schedule the 2-hour periodic mirror check (never blocks initial connection).
    _scheduleMirrorPeriodicTimer();

    // 3. If never checked or >= mirrorRefreshHours since last check, run a non-blocking
    //    background check shortly after startup so built-in runs first.
    final interval = Duration(hours: _config.mirrorRefreshHours);
    final due = lastChecked == null || DateTime.now().difference(lastChecked) >= interval;
    if (due) {
      _initialMirrorTimer?.cancel();
      _initialMirrorTimer = Timer(const Duration(seconds: 8), () {
        if (!_disposed) {
          unawaited(refreshMirrorConfig());
        }
      });
    }
  }

  void _scheduleMirrorPeriodicTimer() {
    _mirrorTimer?.cancel();
    if (_disposed) return;
    _mirrorTimer = Timer.periodic(Duration(hours: _config.mirrorRefreshHours), (_) {
      if (!_disposed) {
        unawaited(refreshMirrorConfig());
      }
    });
  }

  /// Checks `mirror/discord-rpc.json` (oryvex.top → OryvexVirtualVP fallback) and updates
  /// realtime intervals if reachable; silently keeps built-in defaults if unreachable.
  Future<bool> refreshMirrorConfig({bool force = false}) async {
    if (_disposed || _mirrorFetching) return false;
    if (!allowInTests && Platform.environment.containsKey('FLUTTER_TEST')) return false;
    _mirrorFetching = true;
    try {
      final reply = await RepoFetch.fetchFile(
        mirrorPath,
        ref: 'live',
        bust: force ? DateTime.now().millisecondsSinceEpoch : 0,
      );
      if (_disposed) return false;
      if (reply != null && reply.statusCode == 200 && reply.bytes.isNotEmpty) {
        final decoded = jsonDecode(utf8.decode(reply.bytes));
        if (decoded is Map<String, dynamic>) {
          final next = DiscordRpcConfig.fromJson(decoded, fromMirror: true);
          _lastMirrorSyncAt = DateTime.now();
          _applyConfig(next, quiet: false);
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefConfigJson, jsonEncode(next.toJson()));
            await prefs.setInt(_prefLastCheckedMs, _lastMirrorSyncAt!.millisecondsSinceEpoch);
          } catch (_) {}
          return true;
        }
      }
      _log(
        'INFO',
        '[*] [Discord RPC] Mirror config unavailable — keeping ${_config.fromMirror ? 'cached' : 'built-in'} timings '
        '(retry=${_config.retrySeconds}s, keepalive=${_config.keepaliveSeconds}s, sync=${_config.presenceSyncSeconds}s)',
      );
      return false;
    } catch (_) {
      return false;
    } finally {
      _mirrorFetching = false;
    }
  }

  void _applyConfig(DiscordRpcConfig next, {required bool quiet}) {
    final changed = !_config.sameTimings(next) || _config.fromMirror != next.fromMirror;
    final refreshChanged = _config.mirrorRefreshHours != next.mirrorRefreshHours;
    _config = next;
    _androidGw?.reconnectSeconds = next.androidReconnectSeconds;

    if (!quiet) {
      _log(
        'INFO',
        '[+] [Discord RPC] Mirror config synced: retry=${next.retrySeconds}s, '
        'keepalive=${next.keepaliveSeconds}s, sync=${next.presenceSyncSeconds}s, refresh=${next.mirrorRefreshHours}h',
      );
    }

    if (changed) {
      if (_retryTimer != null) {
        _retryTimer?.cancel();
        _retryTimer = null;
        _ensureWindowsRetryTimer();
      }
      if (_keepaliveTimer != null) {
        _keepaliveTimer?.cancel();
        _keepaliveTimer = null;
        _ensureWindowsKeepaliveTimer();
      }
      if (_presenceSyncTimer != null) {
        _presenceSyncTimer?.cancel();
        _presenceSyncTimer = null;
        _ensureWindowsPresenceSyncTimer();
      }
      if (refreshChanged && _mirrorTimer != null) {
        _scheduleMirrorPeriodicTimer();
      }
      _onStatusChanged?.call();
    }
  }

  /// Updates Discord Rich Presence whenever connection state, location, or settings change.
  void update(DiscordPresenceSnapshot snapshot) {
    if (_disposed) return;
    final key = snapshot.dedupeKey;
    if (key == _lastKey) return;
    _lastKey = key;
    _lastSnapshot = snapshot;
    _activeActivity = buildIpcActivity(snapshot);

    if (!snapshot.settings.discordRpcEnabled) {
      _stopWindowsTimers();
      _loggedWaiting = false;
      _discordUsername = null;
      _activePipe = null;
      _activeActivity = null;
      if (_connected || _statusText != 'Disabled') {
        _log('INFO', '[*] [Discord RPC] Disabled — clearing presence');
      }
      _setStatus(false, 'Disabled', error: null);
      unawaited(_clearAndDisconnect());
      return;
    }

    if (!allowInTests && Platform.environment.containsKey('FLUTTER_TEST')) {
      _setStatus(false, 'Test mode', error: null);
      return;
    }

    _ensureMirrorSyncStarted();

    if (Platform.isWindows) {
      _scheduleWindowsSync();
    } else if (Platform.isAndroid) {
      _syncAndroid(snapshot);
    } else {
      _setStatus(false, 'Supported on Windows and Android', error: null);
    }
  }

  /// Forces a clean disconnect, fresh handshake, and immediate presence resend.
  Future<void> reconnect({DiscordPresenceSnapshot? snapshot}) async {
    if (_disposed) return;
    if (snapshot != null) {
      _lastSnapshot = snapshot;
      _activeActivity = buildIpcActivity(snapshot);
    }
    _log('INFO', '[*] [Discord RPC] Manual reconnect requested');
    _stopWindowsTimers();
    _loggedWaiting = false;
    _lastKey = null;
    _reconnecting = true;
    _discordUsername = null;
    _activePipe = null;
    _setStatus(false, 'Reconnecting to Discord…', error: null);

    await _clearAndDisconnect();
    if (_disposed) return;

    final snap = _lastSnapshot;
    if (snap == null || !snap.settings.discordRpcEnabled) {
      _reconnecting = false;
      _setStatus(false, 'Disabled', error: null);
      return;
    }

    if (!allowInTests && Platform.environment.containsKey('FLUTTER_TEST')) {
      _reconnecting = false;
      _setStatus(false, 'Test mode', error: null);
      return;
    }

    _lastKey = snap.dedupeKey;
    if (Platform.isWindows) {
      await _runWindowsSyncLoop();
      _reconnecting = false;
      _onStatusChanged?.call();
    } else if (Platform.isAndroid) {
      _reconnecting = false;
      _syncAndroid(snap);
    } else {
      _reconnecting = false;
      _setStatus(false, 'Supported on Windows and Android', error: null);
    }
  }

  void _stopWindowsTimers() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _keepaliveTimer?.cancel();
    _keepaliveTimer = null;
    _presenceSyncTimer?.cancel();
    _presenceSyncTimer = null;
  }

  void _setStatus(bool connected, String text, {String? error}) {
    if (_connected == connected && _statusText == text && _lastError == error) return;
    _connected = connected;
    _statusText = text;
    _lastError = error;
    _onStatusChanged?.call();
  }

  void _scheduleWindowsSync({bool silent = false}) {
    if (_winSyncing) {
      _winSyncPending = true;
      return;
    }
    unawaited(_runWindowsSyncLoop(silent: silent));
  }

  Future<void> _runWindowsSyncLoop({bool silent = false}) async {
    if (_winSyncing) {
      _winSyncPending = true;
      return;
    }
    _winSyncing = true;
    try {
      while (!_disposed) {
        _winSyncPending = false;
        final snap = _lastSnapshot;
        if (snap == null || !snap.settings.discordRpcEnabled) break;
        await _syncWindowsOnce(snap, silent: silent);
        silent = false;
        if (!_winSyncPending) break;
      }
    } finally {
      _winSyncing = false;
    }
  }

  Future<void> _syncWindowsOnce(DiscordPresenceSnapshot snapshot, {bool silent = false}) async {
    _winIpc ??= _WindowsDiscordIpc(applicationId: applicationId, onLog: _log);
    final ipc = _winIpc!;

    if (!ipc.isReady) {
      if (!silent) {
        _setStatus(false, 'Connecting to Discord Desktop…', error: null);
      }
      final conn = await ipc.connect();
      if (_disposed || !snapshot.settings.discordRpcEnabled) return;
      if (!conn.ok) {
        _discordUsername = null;
        _activePipe = null;
        if (conn.accessDenied) {
          const msg = 'Pipe access denied (run OryvexVPN and Discord at the same privilege level)';
          if (!_loggedWaiting) {
            _log('WARN', '[!] [Discord RPC] $msg');
            _loggedWaiting = true;
          }
          _setStatus(false, 'Permission mismatch with Discord', error: msg);
        } else {
          final err = conn.error;
          if (!_loggedWaiting) {
            _log(
              'WARN',
              err != null
                  ? '[!] [Discord RPC] Could not connect to Discord Desktop ($err) — retrying every ${_config.retrySeconds}s'
                  : '[!] [Discord RPC] Discord Desktop not detected on discord-ipc-0..9 — retrying every ${_config.retrySeconds}s',
            );
            _loggedWaiting = true;
          }
          _setStatus(false, 'Waiting for Discord Desktop…', error: err);
        }
        _ensureWindowsRetryTimer();
        return;
      }
      _loggedWaiting = false;
      _activePipe = conn.pipeName;
      _discordUsername = conn.username;
      final who = (conn.username != null && conn.username!.isNotEmpty) ? ' (@${conn.username})' : '';
      _log('INFO', '[+] [Discord RPC] Connected on ${conn.pipeName}$who (handshake READY)');
    }

    final activity = buildIpcActivity(snapshot);
    _activeActivity = activity;
    final res = await ipc.setActivity(activity);
    if (_disposed || !snapshot.settings.discordRpcEnabled) return;

    if (res.ok) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _lastPresenceSentAt = DateTime.now();
      _ensureWindowsKeepaliveTimer();
      _ensureWindowsPresenceSyncTimer();
      final userSuffix = (_discordUsername != null && _discordUsername!.isNotEmpty)
          ? ' (@$_discordUsername)'
          : '';
      if (activity == null) {
        if (!silent) {
          _log('INFO', '[*] [Discord RPC] Presence cleared (hidden while disconnected)');
        }
        _setStatus(true, 'Connected$userSuffix (hidden while disconnected)', error: null);
      } else {
        if (!silent) {
          final d = activity['details']?.toString() ?? '';
          final st = activity['state']?.toString() ?? '';
          _log('INFO', '[+] [Discord RPC] Presence active: "$d — $st"');
        }
        _setStatus(true, 'Connected to Discord Desktop$userSuffix', error: null);
      }
    } else if (res.pipeClosed) {
      ipc.close();
      _discordUsername = null;
      _activePipe = null;
      _keepaliveTimer?.cancel();
      _keepaliveTimer = null;
      _presenceSyncTimer?.cancel();
      _presenceSyncTimer = null;
      _log('WARN', '[!] [Discord RPC] IPC pipe closed (${res.error ?? 'disconnected'}) — retrying every ${_config.retrySeconds}s');
      _setStatus(false, 'Waiting for Discord Desktop…', error: res.error);
      _ensureWindowsRetryTimer();
    } else {
      final err = res.error ?? 'SET_ACTIVITY rejected by Discord';
      _log('ERROR', '[-] [Discord RPC] $err');
      _setStatus(false, 'Discord rejected presence update', error: err);
      ipc.close();
      _discordUsername = null;
      _activePipe = null;
      _keepaliveTimer?.cancel();
      _keepaliveTimer = null;
      _presenceSyncTimer?.cancel();
      _presenceSyncTimer = null;
      _ensureWindowsRetryTimer();
    }
  }

  void _ensureWindowsRetryTimer() {
    if (_retryTimer != null || _disposed) return;
    _retryTimer = Timer.periodic(Duration(seconds: _config.retrySeconds), (_) {
      final snap = _lastSnapshot;
      if (_disposed || snap == null || !snap.settings.discordRpcEnabled) {
        _retryTimer?.cancel();
        _retryTimer = null;
        return;
      }
      _scheduleWindowsSync();
    });
  }

  void _ensureWindowsKeepaliveTimer() {
    if (_keepaliveTimer != null || _disposed) return;
    _keepaliveTimer = Timer.periodic(Duration(seconds: _config.keepaliveSeconds), (_) {
      final ipc = _winIpc;
      final snap = _lastSnapshot;
      if (_disposed || snap == null || !snap.settings.discordRpcEnabled || ipc == null) {
        _keepaliveTimer?.cancel();
        _keepaliveTimer = null;
        return;
      }
      if (_winSyncing) return;
      if (!ipc.checkHealth()) {
        _keepaliveTimer?.cancel();
        _keepaliveTimer = null;
        _presenceSyncTimer?.cancel();
        _presenceSyncTimer = null;
        _discordUsername = null;
        _activePipe = null;
        _log('WARN', '[!] [Discord RPC] Discord Desktop disconnected — auto-reconnecting every ${_config.retrySeconds}s');
        _setStatus(false, 'Waiting for Discord Desktop…', error: 'Discord Desktop closed');
        _ensureWindowsRetryTimer();
      }
    });
  }

  void _ensureWindowsPresenceSyncTimer() {
    if (_presenceSyncTimer != null || _disposed) return;
    _presenceSyncTimer = Timer.periodic(Duration(seconds: _config.presenceSyncSeconds), (_) {
      final ipc = _winIpc;
      final snap = _lastSnapshot;
      if (_disposed || snap == null || !snap.settings.discordRpcEnabled || ipc == null || !ipc.isReady) {
        _presenceSyncTimer?.cancel();
        _presenceSyncTimer = null;
        return;
      }
      if (_winSyncing) return;
      _scheduleWindowsSync(silent: true);
    });
  }

  void _syncAndroid(DiscordPresenceSnapshot snapshot) {
    final token = snapshot.settings.discordAndroidToken.trim();
    if (token.isEmpty) {
      _setStatus(false, 'Enter your Discord token in Settings to enable on Android', error: null);
      unawaited(_androidGw?.disconnect());
      _androidGw = null;
      return;
    }

    _androidGw ??= _AndroidDiscordGateway(
      applicationId: applicationId,
      reconnectSeconds: _config.androidReconnectSeconds,
      onLog: _log,
      onStatusChanged: (connected, status) {
        if (!_disposed) {
          if (connected) _lastPresenceSentAt = DateTime.now();
          _setStatus(connected, status, error: connected ? null : status);
        }
      },
    );
    unawaited(_androidGw!.sync(token: token, snapshot: snapshot));
  }

  Future<void> _clearAndDisconnect() async {
    final ipc = _winIpc;
    if (ipc != null) {
      if (ipc.isReady) {
        await ipc.setActivity(null);
      }
      ipc.close();
      _winIpc = null;
    }
    final gw = _androidGw;
    if (gw != null) {
      await gw.disconnect();
      _androidGw = null;
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _stopWindowsTimers();
    _mirrorTimer?.cancel();
    _mirrorTimer = null;
    _initialMirrorTimer?.cancel();
    _initialMirrorTimer = null;
    await _clearAndDisconnect();
  }
}

/// Official Windows Named Pipe IPC client (`\\.\pipe\discord-ipc-0..9`) via `kernel32.dll`.
class _WindowsDiscordIpc {
  _WindowsDiscordIpc({required this.applicationId, required this.onLog});

  static const int _genericRead = 0x80000000;
  static const int _genericWrite = 0x40000000;
  static const int _openExisting = 3;
  static const int _invalidHandle = -1;
  static const int _errAccessDenied = 5;

  static DynamicLibrary? _kernel32;
  static _CreateFileWDart? _createFileW;
  static _WriteFileDart? _writeFile;
  static _ReadFileDart? _readFile;
  static _PeekNamedPipeDart? _peekNamedPipe;
  static _CloseHandleDart? _closeHandle;
  static _GetLastErrorDart? _getLastError;

  final String applicationId;
  final DiscordRpcLogCallback onLog;
  final List<int> _readBuffer = <int>[];

  int _handle = _invalidHandle;
  int _nonceCounter = 0;
  bool _ready = false;

  bool get isConnected => _handle != _invalidHandle;
  bool get isReady => _handle != _invalidHandle && _ready;

  static void _ensureBindings() {
    if (_kernel32 != null) return;
    final lib = DynamicLibrary.open('kernel32.dll');
    _kernel32 = lib;
    _createFileW = lib.lookupFunction<_CreateFileWNative, _CreateFileWDart>('CreateFileW');
    _writeFile = lib.lookupFunction<_WriteFileNative, _WriteFileDart>('WriteFile');
    _readFile = lib.lookupFunction<_ReadFileNative, _ReadFileDart>('ReadFile');
    _peekNamedPipe = lib.lookupFunction<_PeekNamedPipeNative, _PeekNamedPipeDart>('PeekNamedPipe');
    _closeHandle = lib.lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
    _getLastError = lib.lookupFunction<_GetLastErrorNative, _GetLastErrorDart>('GetLastError');
  }

  Future<({bool ok, String? pipeName, String? username, String? error, bool accessDenied})> connect() async {
    if (!Platform.isWindows) {
      return (ok: false, pipeName: null, username: null, error: 'Not Windows', accessDenied: false);
    }
    close();
    try {
      _ensureBindings();
    } catch (e) {
      return (ok: false, pipeName: null, username: null, error: 'kernel32.dll bind failed: $e', accessDenied: false);
    }

    var sawAccessDenied = false;
    String? lastErr;

    for (var i = 0; i < 10; i++) {
      final pipePath = '\\\\.\\pipe\\discord-ipc-$i';
      final pathPtr = pipePath.toNativeUtf16();
      int h = _invalidHandle;
      try {
        h = _createFileW!(
          pathPtr,
          _genericRead | _genericWrite,
          0,
          nullptr,
          _openExisting,
          0,
          0,
        );
        if (h == _invalidHandle || h == 0) {
          final winErr = _getLastError?.call() ?? 0;
          if (winErr == _errAccessDenied) {
            sawAccessDenied = true;
            onLog('WARN', '[!] [Discord RPC] Access denied opening $pipePath (Win32 error 5)');
          }
          continue;
        }
      } finally {
        calloc.free(pathPtr);
      }

      _handle = h;
      _readBuffer.clear();
      _ready = false;

      onLog('INFO', '[*] [Discord RPC] Opened $pipePath — sending handshake (app $applicationId)…');
      final wrote = _writeFrame(DiscordRpcService.opHandshake, <String, dynamic>{
        'v': 1,
        'client_id': applicationId,
      });
      if (!wrote) {
        final winErr = _getLastError?.call() ?? 0;
        lastErr = 'Handshake write failed on $pipePath (Win32 error $winErr)';
        onLog('WARN', '[!] [Discord RPC] $lastErr');
        close();
        continue;
      }

      final deadline = DateTime.now().add(const Duration(milliseconds: 3000));
      while (DateTime.now().isBefore(deadline) && isConnected) {
        final poll = _pollFrames();
        if (poll.broken) {
          lastErr = 'Pipe $pipePath closed during handshake (Win32 error ${poll.winErr})';
          onLog('WARN', '[!] [Discord RPC] $lastErr');
          close();
          break;
        }
        for (final frame in poll.frames) {
          if (frame.opcode == DiscordRpcService.opClose) {
            final code = frame.payload['code'];
            final msg = frame.payload['message'];
            lastErr = 'Discord rejected handshake on $pipePath (code $code: $msg)';
            onLog('WARN', '[!] [Discord RPC] $lastErr');
            close();
            break;
          }
          if (frame.opcode == DiscordRpcService.opPing) {
            _writeFrame(DiscordRpcService.opPong, frame.payload);
            continue;
          }
          if (frame.opcode == DiscordRpcService.opFrame &&
              frame.payload['cmd'] == 'DISPATCH' &&
              frame.payload['evt'] == 'READY') {
            String? user;
            final data = frame.payload['data'];
            if (data is Map && data['user'] is Map) {
              user = (data['user'] as Map)['username']?.toString();
            }
            _ready = true;
            return (ok: true, pipeName: pipePath, username: user, error: null, accessDenied: false);
          }
        }
        if (!isConnected) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }

      if (isConnected && !_ready) {
        lastErr = 'Timed out waiting for READY on $pipePath';
        onLog('WARN', '[!] [Discord RPC] $lastErr');
        close();
      }
    }

    return (
      ok: false,
      pipeName: null,
      username: null,
      error: lastErr,
      accessDenied: sawAccessDenied,
    );
  }

  Future<({bool ok, String? error, bool pipeClosed})> setActivity(Map<String, dynamic>? activity) async {
    if (!isReady) {
      return (ok: false, error: 'IPC not ready', pipeClosed: true);
    }

    final pre = _pollFrames();
    if (pre.broken) {
      return (ok: false, error: 'Pipe broken before write (Win32 error ${pre.winErr})', pipeClosed: true);
    }
    for (final frame in pre.frames) {
      if (frame.opcode == DiscordRpcService.opPing) {
        _writeFrame(DiscordRpcService.opPong, frame.payload);
      } else if (frame.opcode == DiscordRpcService.opClose) {
        return (
          ok: false,
          error: 'OP_CLOSE code=${frame.payload['code']} ${frame.payload['message'] ?? ''}'.trim(),
          pipeClosed: true,
        );
      }
    }

    _nonceCounter++;
    final nonce = 'oryvex-${DateTime.now().millisecondsSinceEpoch}-$_nonceCounter';
    final payload = <String, dynamic>{
      'cmd': 'SET_ACTIVITY',
      'args': <String, dynamic>{
        'pid': pid,
        'activity': activity,
      },
      'nonce': nonce,
    };

    if (!_writeFrame(DiscordRpcService.opFrame, payload)) {
      final winErr = _getLastError?.call() ?? 0;
      return (ok: false, error: 'WriteFile failed (Win32 error $winErr)', pipeClosed: true);
    }

    final deadline = DateTime.now().add(const Duration(milliseconds: 2500));
    while (DateTime.now().isBefore(deadline) && isConnected) {
      final poll = _pollFrames();
      if (poll.broken) {
        return (ok: false, error: 'Pipe broken waiting for ACK (Win32 error ${poll.winErr})', pipeClosed: true);
      }
      for (final frame in poll.frames) {
        if (frame.opcode == DiscordRpcService.opPing) {
          _writeFrame(DiscordRpcService.opPong, frame.payload);
          continue;
        }
        if (frame.opcode == DiscordRpcService.opClose) {
          return (
            ok: false,
            error: 'OP_CLOSE code=${frame.payload['code']} ${frame.payload['message'] ?? ''}'.trim(),
            pipeClosed: true,
          );
        }
        if (frame.opcode == DiscordRpcService.opFrame &&
            (frame.payload['nonce'] == nonce || frame.payload['cmd'] == 'SET_ACTIVITY')) {
          if (frame.payload['evt'] == 'ERROR') {
            final data = frame.payload['data'];
            final code = data is Map ? data['code'] : null;
            final msg = data is Map ? data['message'] : frame.payload.toString();
            return (
              ok: false,
              error: 'Discord SET_ACTIVITY error (code $code): $msg',
              pipeClosed: false,
            );
          }
          return (ok: true, error: null, pipeClosed: false);
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }

    return (ok: false, error: 'Timed out waiting for Discord SET_ACTIVITY ACK', pipeClosed: true);
  }

  /// Non-blocking health check for periodic keepalive; responds to OP_PING and detects OP_CLOSE.
  bool checkHealth() {
    if (!isReady) return false;
    final poll = _pollFrames();
    if (poll.broken) {
      close();
      return false;
    }
    for (final frame in poll.frames) {
      if (frame.opcode == DiscordRpcService.opPing) {
        _writeFrame(DiscordRpcService.opPong, frame.payload);
      } else if (frame.opcode == DiscordRpcService.opClose) {
        close();
        return false;
      }
    }
    return isReady;
  }

  bool _writeFrame(int opcode, Map<String, dynamic> payload) {
    if (!isConnected) return false;
    final bytes = DiscordRpcService.encodeIpcFrame(opcode, payload);
    final buf = calloc<Uint8>(bytes.length);
    final written = calloc<Uint32>();
    try {
      buf.asTypedList(bytes.length).setAll(0, bytes);
      final ok = _writeFile!(_handle, buf, bytes.length, written, nullptr);
      return ok != 0 && written.value == bytes.length;
    } catch (_) {
      return false;
    } finally {
      calloc.free(buf);
      calloc.free(written);
    }
  }

  ({List<({int opcode, Map<String, dynamic> payload})> frames, bool broken, int winErr}) _pollFrames() {
    if (!isConnected) {
      return (frames: const [], broken: true, winErr: 0);
    }
    final avail = calloc<Uint32>();
    try {
      for (var round = 0; round < 8; round++) {
        avail.value = 0;
        final peekOk = _peekNamedPipe!(_handle, nullptr, 0, nullptr, avail, nullptr);
        if (peekOk == 0) {
          final winErr = _getLastError?.call() ?? 0;
          return (frames: const [], broken: true, winErr: winErr);
        }
        if (avail.value == 0) break;
        final toRead = avail.value.clamp(1, 32768);
        final buf = calloc<Uint8>(toRead);
        final read = calloc<Uint32>();
        try {
          final ok = _readFile!(_handle, buf, toRead, read, nullptr);
          if (ok == 0) {
            final winErr = _getLastError?.call() ?? 0;
            return (frames: const [], broken: true, winErr: winErr);
          }
          if (read.value == 0) break;
          _readBuffer.addAll(buf.asTypedList(read.value));
        } finally {
          calloc.free(buf);
          calloc.free(read);
        }
      }
      final frames = DiscordRpcService.drainIpcFrames(_readBuffer);
      return (frames: frames, broken: false, winErr: 0);
    } catch (_) {
      return (frames: const [], broken: true, winErr: 0);
    } finally {
      calloc.free(avail);
    }
  }

  void close() {
    _ready = false;
    _readBuffer.clear();
    if (_handle != _invalidHandle) {
      try {
        _closeHandle?.call(_handle);
      } catch (_) {}
      _handle = _invalidHandle;
    }
  }
}

/// Optional Android Discord Gateway WebSocket client (`wss://gateway.discord.gg/?v=10&encoding=json`).
///
/// Activated only when the user explicitly provides their own Discord token in Android Settings.
/// Never logs or transmits the token anywhere other than Discord's official Gateway & external-assets API.
class _AndroidDiscordGateway {
  _AndroidDiscordGateway({
    required this.applicationId,
    required this.reconnectSeconds,
    required this.onLog,
    required this.onStatusChanged,
  });

  static const String _gatewayUrl = 'wss://gateway.discord.gg/?v=10&encoding=json';

  final String applicationId;
  int reconnectSeconds;
  final DiscordRpcLogCallback onLog;
  final void Function(bool connected, String status) onStatusChanged;

  WebSocket? _ws;
  StreamSubscription<dynamic>? _sub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  int? _lastSeq;
  bool _identified = false;
  bool _connecting = false;
  bool _closedByUser = false;
  String _token = '';
  DiscordPresenceSnapshot? _pendingSnapshot;
  final Map<String, String> _externalAssetCache = <String, String>{};

  Future<void> sync({
    required String token,
    required DiscordPresenceSnapshot snapshot,
  }) async {
    _closedByUser = false;
    _pendingSnapshot = snapshot;

    final tokenChanged = _token != token;
    _token = token;

    if (tokenChanged && _ws != null) {
      await _dropSocket();
    }

    if (_ws != null && _identified) {
      await _sendPresenceUpdate(snapshot);
      return;
    }

    if (!_connecting) {
      await _connect();
    }
  }

  Future<void> _connect() async {
    if (_closedByUser || _token.isEmpty || _connecting) return;
    _connecting = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    onLog('INFO', '[*] [Discord RPC] Connecting to Discord Gateway (Android)…');
    onStatusChanged(false, 'Connecting to Discord Gateway…');

    try {
      final ws = await WebSocket.connect(_gatewayUrl).timeout(const Duration(seconds: 12));
      if (_closedByUser) {
        await ws.close();
        _connecting = false;
        return;
      }
      _ws = ws;
      _identified = false;
      _lastSeq = null;
      _sub = ws.listen(
        _onMessage,
        onError: (_) => _scheduleReconnect('Discord Gateway error — retrying…'),
        onDone: () {
          if (!_closedByUser) {
            final code = ws.closeCode;
            if (code == 4004) {
              onLog('ERROR', '[-] [Discord RPC] Discord Gateway rejected token (close code 4004)');
              onStatusChanged(false, 'Invalid Discord token (4004)');
              return;
            }
            _scheduleReconnect('Discord Gateway disconnected (code ${code ?? 0}) — retrying…');
          }
        },
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect('Unable to reach Discord Gateway — retrying…');
    } finally {
      _connecting = false;
    }
  }

  void _onMessage(dynamic raw) {
    if (raw is! String) return;
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map<String, dynamic>) return;

    final seq = decoded['s'];
    if (seq is int) _lastSeq = seq;
    final op = decoded['op'];

    switch (op) {
      case 10: // Hello
        final data = decoded['d'];
        final intervalMs = data is Map ? (data['heartbeat_interval'] as int? ?? 41250) : 41250;
        _startHeartbeat(intervalMs);
        unawaited(_sendIdentify());
        break;
      case 1: // Heartbeat request
        _sendHeartbeat();
        break;
      case 7: // Reconnect
      case 9: // Invalid session
        _scheduleReconnect('Discord requested reconnect…');
        break;
      case 0: // Dispatch
        if (decoded['t'] == 'READY') {
          _identified = true;
          onLog('INFO', '[+] [Discord RPC] Connected via Discord Gateway (READY)');
          onStatusChanged(true, 'Connected via Discord Gateway');
          final snap = _pendingSnapshot;
          if (snap != null) {
            unawaited(_sendPresenceUpdate(snap));
          }
        }
        break;
    }
  }

  void _startHeartbeat(int intervalMs) {
    _heartbeatTimer?.cancel();
    final safeMs = intervalMs.clamp(10000, 120000);
    _heartbeatTimer = Timer.periodic(Duration(milliseconds: safeMs), (_) => _sendHeartbeat());
  }

  void _sendHeartbeat() {
    _sendJson(<String, dynamic>{'op': 1, 'd': _lastSeq});
  }

  Future<void> _sendIdentify() async {
    final snap = _pendingSnapshot;
    final activity = snap != null ? await _buildResolvedGatewayActivity(snap) : null;
    _sendJson(<String, dynamic>{
      'op': 2,
      'd': <String, dynamic>{
        'token': _token,
        'intents': 0,
        'properties': const <String, String>{
          'os': 'Android',
          'browser': 'Discord Android',
          'device': 'OryvexVPN',
        },
        'presence': <String, dynamic>{
          'since': 0,
          'activities': activity != null ? <Map<String, dynamic>>[activity] : <Map<String, dynamic>>[],
          'status': 'online',
          'afk': false,
        },
      },
    });
  }

  Future<void> _sendPresenceUpdate(DiscordPresenceSnapshot snap) async {
    if (_ws == null || !_identified) return;
    final activity = await _buildResolvedGatewayActivity(snap);
    _sendJson(<String, dynamic>{
      'op': 3,
      'd': <String, dynamic>{
        'since': 0,
        'activities': activity != null ? <Map<String, dynamic>>[activity] : <Map<String, dynamic>>[],
        'status': 'online',
        'afk': false,
      },
    });
    if (activity == null) {
      onLog('INFO', '[*] [Discord RPC] Presence cleared on Android Gateway');
    } else {
      onLog('INFO', '[+] [Discord RPC] Gateway presence updated: "${activity['details']} — ${activity['state']}"');
    }
  }

  Future<Map<String, dynamic>?> _buildResolvedGatewayActivity(DiscordPresenceSnapshot snap) async {
    String? resolvedFlag;
    if (snap.state == CoreState.connected && snap.settings.discordRpcShowLocation) {
      final url = DiscordRpcService.flagUrlForCountry(snap.countryCode);
      if (url != null) {
        resolvedFlag = await _resolveExternalAsset(url) ?? url;
      }
    }
    return DiscordRpcService.buildGatewayActivity(
      snap,
      resolvedSmallImage: resolvedFlag,
    );
  }

  /// Resolves an HTTPS image URL into a Discord `mp:external/...` media proxy key (cached).
  Future<String?> _resolveExternalAsset(String url) async {
    final cached = _externalAssetCache[url];
    if (cached != null) return cached;
    if (_token.isEmpty) return null;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.postUrl(
        Uri.parse('https://discord.com/api/v9/applications/$applicationId/external-assets'),
      );
      req.headers.set('Authorization', _token);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(<String, dynamic>{
        'urls': <String>[url],
      }));
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        final decoded = jsonDecode(body);
        if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
          final path = (decoded.first as Map)['external_asset_path']?.toString() ?? '';
          if (path.isNotEmpty) {
            final mp = path.startsWith('mp:') ? path : 'mp:$path';
            _externalAssetCache[url] = mp;
            return mp;
          }
        }
      }
    } catch (_) {
      // Fall back to raw URL if external-assets endpoint is unavailable.
    } finally {
      client.close(force: true);
    }
    return null;
  }

  void _sendJson(Map<String, dynamic> obj) {
    final ws = _ws;
    if (ws == null) return;
    try {
      ws.add(jsonEncode(obj));
    } catch (_) {}
  }

  void _scheduleReconnect(String reason) {
    if (_closedByUser) return;
    onLog('WARN', '[!] [Discord RPC] $reason');
    onStatusChanged(false, reason);
    unawaited(_dropSocket());
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: reconnectSeconds), () {
      if (!_closedByUser && _token.isNotEmpty) {
        unawaited(_connect());
      }
    });
  }

  Future<void> _dropSocket() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _identified = false;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    final ws = _ws;
    _ws = null;
    try {
      await ws?.close();
    } catch (_) {}
  }

  Future<void> disconnect() async {
    _closedByUser = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_ws != null && _identified) {
      _sendJson(const <String, dynamic>{
        'op': 3,
        'd': <String, dynamic>{
          'since': 0,
          'activities': <Map<String, dynamic>>[],
          'status': 'online',
          'afk': false,
        },
      });
    }
    await _dropSocket();
  }
}
