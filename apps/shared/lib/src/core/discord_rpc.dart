import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'controller.dart';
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
/// - **Android:** Optional opt-in Discord Gateway WebSocket (`wss://gateway.discord.gg/?v=10&encoding=json`)
///   when the user provides their own token locally in Settings (since Discord Android exposes no local IPC).
class DiscordRpcService {
  DiscordRpcService({void Function()? onStatusChanged, this.allowInTests = false}) : _onStatusChanged = onStatusChanged;

  static const String applicationId = '1583062078174789664';
  static const String appName = 'OryvexVPN';
  static const String largeImageKey = 'oryvex_logo';
  static const String disconnectedImageKey = 'status_disconnected';
  static const String websiteUrl = 'https://oryvex.top';
  static const String flagBaseUrl = 'https://oryvex.top/assets/flags';

  static const int opHandshake = 0;
  static const int opFrame = 1;
  static const int opClose = 2;
  static const int opPing = 3;
  static const int opPong = 4;

  static final RegExp _isoCountryRe = RegExp(r'^[a-z]{2}$');

  final void Function()? _onStatusChanged;
  final bool allowInTests;

  _WindowsDiscordIpc? _winIpc;
  _AndroidDiscordGateway? _androidGw;
  DiscordPresenceSnapshot? _lastSnapshot;
  String? _lastKey;
  Timer? _retryTimer;
  bool _disposed = false;
  bool _connected = false;
  String _statusText = 'Disabled';

  bool get isConnected => _connected;
  String get statusText => _statusText;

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

  /// Updates Discord Rich Presence whenever connection state, location, or settings change.
  void update(DiscordPresenceSnapshot snapshot) {
    if (_disposed) return;
    final key = snapshot.dedupeKey;
    if (key == _lastKey) return;
    _lastKey = key;
    _lastSnapshot = snapshot;

    if (!snapshot.settings.discordRpcEnabled) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _setStatus(false, 'Disabled');
      unawaited(_clearAndDisconnect());
      return;
    }

    if (!allowInTests && Platform.environment.containsKey('FLUTTER_TEST')) {
      _setStatus(false, 'Test mode');
      return;
    }

    if (Platform.isWindows) {
      _syncWindows(snapshot);
    } else if (Platform.isAndroid) {
      _syncAndroid(snapshot);
    } else {
      _setStatus(false, 'Supported on Windows and Android');
    }
  }

  void _setStatus(bool connected, String text) {
    if (_connected == connected && _statusText == text) return;
    _connected = connected;
    _statusText = text;
    _onStatusChanged?.call();
  }

  void _syncWindows(DiscordPresenceSnapshot snapshot) {
    _winIpc ??= _WindowsDiscordIpc(applicationId: applicationId);
    final ipc = _winIpc!;

    if (!ipc.isConnected) {
      final ok = ipc.connect();
      if (!ok) {
        _setStatus(false, 'Waiting for Discord Desktop…');
        _ensureWindowsRetryTimer();
        return;
      }
    }

    final activity = buildIpcActivity(snapshot);
    final sent = ipc.setActivity(activity);
    if (sent) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _setStatus(true, activity == null ? 'Connected (hidden while disconnected)' : 'Connected to Discord Desktop');
    } else {
      ipc.close();
      _setStatus(false, 'Waiting for Discord Desktop…');
      _ensureWindowsRetryTimer();
    }
  }

  void _ensureWindowsRetryTimer() {
    if (_retryTimer != null || _disposed) return;
    _retryTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      final snap = _lastSnapshot;
      if (_disposed || snap == null || !snap.settings.discordRpcEnabled) {
        _retryTimer?.cancel();
        _retryTimer = null;
        return;
      }
      _syncWindows(snap);
    });
  }

  void _syncAndroid(DiscordPresenceSnapshot snapshot) {
    final token = snapshot.settings.discordAndroidToken.trim();
    if (token.isEmpty) {
      _setStatus(false, 'Enter your Discord token in Settings to enable on Android');
      unawaited(_androidGw?.disconnect());
      _androidGw = null;
      return;
    }

    _androidGw ??= _AndroidDiscordGateway(
      applicationId: applicationId,
      onStatusChanged: (connected, status) {
        if (!_disposed) _setStatus(connected, status);
      },
    );
    unawaited(_androidGw!.sync(token: token, snapshot: snapshot));
  }

  Future<void> _clearAndDisconnect() async {
    final ipc = _winIpc;
    if (ipc != null) {
      if (ipc.isConnected) {
        ipc.setActivity(null);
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
    _retryTimer?.cancel();
    _retryTimer = null;
    await _clearAndDisconnect();
  }
}

/// Official Windows Named Pipe IPC client (`\\.\pipe\discord-ipc-0..9`) via `kernel32.dll`.
class _WindowsDiscordIpc {
  _WindowsDiscordIpc({required this.applicationId});

  static const int _genericRead = 0x80000000;
  static const int _genericWrite = 0x40000000;
  static const int _openExisting = 3;
  static const int _invalidHandle = -1;

  static DynamicLibrary? _kernel32;
  static _CreateFileWDart? _createFileW;
  static _WriteFileDart? _writeFile;
  static _ReadFileDart? _readFile;
  static _PeekNamedPipeDart? _peekNamedPipe;
  static _CloseHandleDart? _closeHandle;

  final String applicationId;
  int _handle = _invalidHandle;
  int _nonceCounter = 0;

  bool get isConnected => _handle != _invalidHandle;

  static void _ensureBindings() {
    if (_kernel32 != null) return;
    final lib = DynamicLibrary.open('kernel32.dll');
    _kernel32 = lib;
    _createFileW = lib.lookupFunction<_CreateFileWNative, _CreateFileWDart>('CreateFileW');
    _writeFile = lib.lookupFunction<_WriteFileNative, _WriteFileDart>('WriteFile');
    _readFile = lib.lookupFunction<_ReadFileNative, _ReadFileDart>('ReadFile');
    _peekNamedPipe = lib.lookupFunction<_PeekNamedPipeNative, _PeekNamedPipeDart>('PeekNamedPipe');
    _closeHandle = lib.lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
  }

  bool connect() {
    if (!Platform.isWindows) return false;
    close();
    try {
      _ensureBindings();
    } catch (_) {
      return false;
    }

    for (var i = 0; i < 10; i++) {
      final pathPtr = '\\\\.\\pipe\\discord-ipc-$i'.toNativeUtf16();
      try {
        final h = _createFileW!(
          pathPtr,
          _genericRead | _genericWrite,
          0,
          nullptr,
          _openExisting,
          0,
          0,
        );
        if (h != _invalidHandle && h != 0) {
          _handle = h;
          final ok = _writeFrame(DiscordRpcService.opHandshake, <String, dynamic>{
            'v': 1,
            'client_id': applicationId,
          });
          if (ok) {
            _drainIncomingNonBlocking();
            return true;
          }
          close();
        }
      } finally {
        calloc.free(pathPtr);
      }
    }
    return false;
  }

  bool setActivity(Map<String, dynamic>? activity) {
    if (!isConnected) return false;
    _drainIncomingNonBlocking();
    _nonceCounter++;
    final payload = <String, dynamic>{
      'cmd': 'SET_ACTIVITY',
      'args': <String, dynamic>{
        'pid': pid,
        'activity': activity,
      },
      'nonce': 'oryvex-${DateTime.now().millisecondsSinceEpoch}-$_nonceCounter',
    };
    final ok = _writeFrame(DiscordRpcService.opFrame, payload);
    if (ok) {
      _drainIncomingNonBlocking();
    }
    return ok;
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

  void _drainIncomingNonBlocking() {
    if (!isConnected) return;
    final avail = calloc<Uint32>();
    try {
      for (var round = 0; round < 4; round++) {
        avail.value = 0;
        final peekOk = _peekNamedPipe!(_handle, nullptr, 0, nullptr, avail, nullptr);
        if (peekOk == 0 || avail.value == 0) break;
        final toRead = avail.value.clamp(1, 16384);
        final buf = calloc<Uint8>(toRead);
        final read = calloc<Uint32>();
        try {
          final ok = _readFile!(_handle, buf, toRead, read, nullptr);
          if (ok == 0 || read.value == 0) break;
          final frame = DiscordRpcService.decodeIpcFrame(
            Uint8List.fromList(buf.asTypedList(read.value)),
          );
          if (frame != null && frame.opcode == DiscordRpcService.opPing) {
            _writeFrame(DiscordRpcService.opPong, frame.payload);
          }
        } finally {
          calloc.free(buf);
          calloc.free(read);
        }
      }
    } catch (_) {
      // Ignore transient read errors; next write will reconnect if pipe closed.
    } finally {
      calloc.free(avail);
    }
  }

  void close() {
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
    required this.onStatusChanged,
  });

  static const String _gatewayUrl = 'wss://gateway.discord.gg/?v=10&encoding=json';

  final String applicationId;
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
              onStatusChanged(false, 'Invalid Discord token (4004)');
              return;
            }
            _scheduleReconnect('Discord Gateway disconnected — retrying…');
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
    onStatusChanged(false, reason);
    unawaited(_dropSocket());
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 10), () {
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
