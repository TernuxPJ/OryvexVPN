import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Live telemetry snapshot for a single unique client IP connected via Cloudflare.
class RemoteShareClientInfo {
  RemoteShareClientInfo({
    required this.ip,
    required this.connectedAt,
    required this.lastSeenAt,
    required this.activeConnections,
    required this.bytesUp,
    required this.bytesDown,
  });

  final String ip;
  final DateTime connectedAt;
  final DateTime lastSeenAt;
  final int activeConnections;
  final int bytesUp;
  final int bytesDown;
}

class _TrackedClient {
  _TrackedClient(this.ip, this.connectedAt) : lastSeenAt = connectedAt;

  final String ip;
  final DateTime connectedAt;
  DateTime lastSeenAt;
  final Set<Socket> sockets = <Socket>{};
  int bytesUp = 0;
  int bytesDown = 0;

  RemoteShareClientInfo toInfo() => RemoteShareClientInfo(
        ip: ip,
        connectedAt: connectedAt,
        lastSeenAt: lastSeenAt,
        activeConnections: sockets.length,
        bytesUp: bytesUp,
        bytesDown: bytesDown,
      );
}

/// Lightweight local HTTP + WebSocket Reverse Proxy between `cloudflared` and local `xray`.
///
/// Responsibilities:
/// 1. Extracts real client IP from `CF-Connecting-IP` (falling back to `X-Forwarded-For`
///    and peer socket address).
/// 2. Counts **Unique Clients** (`Map<String, _TrackedClient>`) rather than raw TCP/WS streams.
/// 3. Enforces `maxConnectedUsers` (rejecting excess unique IPs with HTTP 429).
/// 4. Supports instant `kickIp(ip, block: true)` which destroys all active sockets for that IP.
/// 5. Forwards WebSocket Upgrade handshakes + raw full-duplex streams with zero overhead.
/// 6. Tracks total upload/download bytes and optional bandwidth/quota caps.
class RemoteShareProxy {
  RemoteShareProxy({
    required this.targetPort,
    this.targetHost = '127.0.0.1',
    this.maxConnectedUsers = 5,
    this.bandwidthLimitMbps = 0,
    this.dataQuotaMb = 0,
    this.onClientsChanged,
    this.onTrafficChanged,
    this.onQuotaExceeded,
  });

  final String targetHost;
  final int targetPort;
  int maxConnectedUsers;
  int bandwidthLimitMbps;
  int dataQuotaMb;

  final void Function(List<RemoteShareClientInfo> clients)? onClientsChanged;
  final void Function(int totalUpBytes, int totalDownBytes)? onTrafficChanged;
  final void Function()? onQuotaExceeded;

  ServerSocket? _server;
  int _listenPort = 0;
  bool _closed = false;
  bool _quotaTriggered = false;

  final Map<String, _TrackedClient> _clients = <String, _TrackedClient>{};
  final Set<String> _blockedIps = <String>{};
  final Set<Socket> _allSockets = <Socket>{};

  int _totalUpBytes = 0;
  int _totalDownBytes = 0;
  int _windowBytes = 0;
  DateTime _windowStart = DateTime.now();

  int get port => _listenPort;
  int get totalUpBytes => _totalUpBytes;
  int get totalDownBytes => _totalDownBytes;
  int get uniqueClientCount => _clients.length;
  Set<String> get blockedIps => Set<String>.unmodifiable(_blockedIps);

  List<RemoteShareClientInfo> get connectedClients =>
      _clients.values.map((c) => c.toInfo()).toList(growable: false);

  /// Binds the reverse proxy on `127.0.0.1:<port>` (0 = OS ephemeral port).
  Future<int> start({int bindPort = 0}) async {
    _closed = false;
    _quotaTriggered = false;
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, bindPort);
    _listenPort = _server!.port;
    _server!.listen(
      _handleIncomingConnection,
      onError: (_) {},
      cancelOnError: false,
    );
    return _listenPort;
  }

  /// Immediately disconnects all active sockets belonging to [ip].
  void kickIp(String ip, {bool block = true}) {
    if (block) {
      _blockedIps.add(ip);
    }
    final tracked = _clients.remove(ip);
    if (tracked != null) {
      for (final s in tracked.sockets.toList()) {
        try {
          s.destroy();
        } catch (_) {}
        _allSockets.remove(s);
      }
      tracked.sockets.clear();
      _notifyClients();
    }
  }

  /// Removes [ip] from the session blocklist.
  void unblockIp(String ip) {
    _blockedIps.remove(ip);
  }

  /// Stops the proxy server and destroys every active socket immediately.
  Future<void> stop() async {
    _closed = true;
    final srv = _server;
    _server = null;
    if (srv != null) {
      try {
        await srv.close();
      } catch (_) {}
    }
    for (final s in _allSockets.toList()) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _allSockets.clear();
    _clients.clear();
    _notifyClients();
  }

  Future<void> _handleIncomingConnection(Socket clientSocket) async {
    if (_closed) {
      clientSocket.destroy();
      return;
    }
    _allSockets.add(clientSocket);

    // Read the initial HTTP upgrade/request header block to inspect CF-Connecting-IP.
    final headerBuf = <int>[];
    final headerCompleter = Completer<void>();
    late final StreamSubscription<List<int>> initialSub;
    var headerEndIdx = -1;

    initialSub = clientSocket.listen(
      (chunk) {
        headerBuf.addAll(chunk);
        headerEndIdx = _findHeaderEnd(headerBuf);
        if (headerEndIdx >= 0 || headerBuf.length > 32768) {
          initialSub.pause();
          if (!headerCompleter.isCompleted) headerCompleter.complete();
        }
      },
      onError: (_) {
        if (!headerCompleter.isCompleted) headerCompleter.complete();
      },
      onDone: () {
        if (!headerCompleter.isCompleted) headerCompleter.complete();
      },
      cancelOnError: true,
    );

    try {
      await headerCompleter.future.timeout(const Duration(seconds: 8));
    } catch (_) {
      await initialSub.cancel();
      _destroySocket(clientSocket);
      return;
    }

    if (_closed || headerBuf.isEmpty || headerEndIdx < 0) {
      await initialSub.cancel();
      _destroySocket(clientSocket);
      return;
    }

    final headerText = latin1.decode(headerBuf.sublist(0, headerEndIdx), allowInvalid: true);
    final clientIp = extractClientIp(
      headerText,
      fallbackIp: clientSocket.remoteAddress.address,
    );

    // 1. Check blocklist (Kicked IPs)
    if (_blockedIps.contains(clientIp)) {
      await initialSub.cancel();
      _sendHttpErrorAndClose(clientSocket, 403, 'Forbidden', 'Client access revoked by host.');
      return;
    }

    // 2. Check data quota
    if (dataQuotaMb > 0 && (_totalUpBytes + _totalDownBytes) >= dataQuotaMb * 1024 * 1024) {
      await initialSub.cancel();
      _sendHttpErrorAndClose(clientSocket, 429, 'Too Many Requests', 'Session data quota reached.');
      return;
    }

    // 3. Enforce Max Unique Connected Users
    final isExisting = _clients.containsKey(clientIp);
    if (!isExisting && maxConnectedUsers > 0 && _clients.length >= maxConnectedUsers) {
      await initialSub.cancel();
      _sendHttpErrorAndClose(
        clientSocket,
        429,
        'Too Many Requests',
        'Maximum concurrent users reached.',
      );
      return;
    }

    // Connect upstream to local Xray VLESS+WS server
    Socket upstreamSocket;
    try {
      upstreamSocket = await Socket.connect(
        targetHost,
        targetPort,
        timeout: const Duration(seconds: 5),
      );
    } catch (_) {
      await initialSub.cancel();
      _sendHttpErrorAndClose(clientSocket, 502, 'Bad Gateway', 'Local Xray core unavailable.');
      return;
    }

    if (_closed) {
      await initialSub.cancel();
      _destroySocket(clientSocket);
      _destroySocket(upstreamSocket);
      return;
    }

    _allSockets.add(upstreamSocket);
    final now = DateTime.now();
    final tracked = _clients.putIfAbsent(clientIp, () => _TrackedClient(clientIp, now));
    tracked.lastSeenAt = now;
    tracked.sockets.add(clientSocket);
    tracked.sockets.add(upstreamSocket);
    _notifyClients();

    // Flush the already-buffered HTTP/WebSocket Upgrade request bytes to Xray
    try {
      upstreamSocket.add(headerBuf);
      _recordUpBytes(tracked, headerBuf.length);
    } catch (_) {
      await initialSub.cancel();
      _cleanupPair(clientIp, tracked, clientSocket, upstreamSocket);
      return;
    }

    var cleaned = false;
    void cleanup() {
      if (cleaned) return;
      cleaned = true;
      _cleanupPair(clientIp, tracked, clientSocket, upstreamSocket);
    }

    // Client -> Upstream (Xray)
    initialSub.onData((data) {
      if (_closed || _blockedIps.contains(clientIp)) {
        cleanup();
        return;
      }
      try {
        upstreamSocket.add(data);
        _recordUpBytes(tracked, data.length);
        _applyThrottleIfNeeded(initialSub, data.length);
      } catch (_) {
        cleanup();
      }
    });
    initialSub.onDone(cleanup);
    initialSub.onError((Object _) => cleanup());
    initialSub.resume();

    // Upstream (Xray) -> Client
    late final StreamSubscription<List<int>> upSub;
    upSub = upstreamSocket.listen(
      (data) {
        if (_closed || _blockedIps.contains(clientIp)) {
          cleanup();
          return;
        }
        try {
          clientSocket.add(data);
          _recordDownBytes(tracked, data.length);
          _applyThrottleIfNeeded(upSub, data.length);
        } catch (_) {
          cleanup();
        }
      },
      onDone: cleanup,
      onError: (_) => cleanup(),
      cancelOnError: true,
    );
  }

  void _recordUpBytes(_TrackedClient tracked, int count) {
    tracked.bytesUp += count;
    tracked.lastSeenAt = DateTime.now();
    _totalUpBytes += count;
    _checkQuota();
    onTrafficChanged?.call(_totalUpBytes, _totalDownBytes);
  }

  void _recordDownBytes(_TrackedClient tracked, int count) {
    tracked.bytesDown += count;
    tracked.lastSeenAt = DateTime.now();
    _totalDownBytes += count;
    _checkQuota();
    onTrafficChanged?.call(_totalUpBytes, _totalDownBytes);
  }

  void _checkQuota() {
    if (_quotaTriggered || dataQuotaMb <= 0) return;
    if ((_totalUpBytes + _totalDownBytes) >= dataQuotaMb * 1024 * 1024) {
      _quotaTriggered = true;
      onQuotaExceeded?.call();
    }
  }

  void _applyThrottleIfNeeded(StreamSubscription<List<int>> sub, int bytes) {
    if (bandwidthLimitMbps <= 0) return;
    final now = DateTime.now();
    final elapsedMs = now.difference(_windowStart).inMilliseconds;
    if (elapsedMs >= 250) {
      _windowStart = now;
      _windowBytes = 0;
    }
    _windowBytes += bytes;
    // bytes per 250ms budget
    final budgetBytes = (bandwidthLimitMbps * 1000 * 1000) ~/ 32;
    if (_windowBytes > budgetBytes && !sub.isPaused) {
      sub.pause();
      final waitMs = (250 - elapsedMs).clamp(20, 250);
      Timer(Duration(milliseconds: waitMs), () {
        if (!_closed) {
          try {
            sub.resume();
          } catch (_) {}
        }
      });
    }
  }

  void _cleanupPair(
    String ip,
    _TrackedClient tracked,
    Socket clientSocket,
    Socket upstreamSocket,
  ) {
    _destroySocket(clientSocket);
    _destroySocket(upstreamSocket);
    tracked.sockets.remove(clientSocket);
    tracked.sockets.remove(upstreamSocket);
    if (tracked.sockets.isEmpty) {
      _clients.remove(ip);
      _notifyClients();
    }
  }

  void _destroySocket(Socket s) {
    _allSockets.remove(s);
    try {
      s.destroy();
    } catch (_) {}
  }

  void _sendHttpErrorAndClose(Socket s, int status, String reason, String body) {
    try {
      s.write(
        'HTTP/1.1 $status $reason\r\n'
        'Content-Type: text/plain; charset=utf-8\r\n'
        'Content-Length: ${utf8.encode(body).length}\r\n'
        'Connection: close\r\n\r\n'
        '$body',
      );
      s.flush().then((_) => _destroySocket(s)).catchError((_) => _destroySocket(s));
    } catch (_) {
      _destroySocket(s);
    }
  }

  void _notifyClients() {
    onClientsChanged?.call(connectedClients);
  }

  static int _findHeaderEnd(List<int> buf) {
    for (var i = 0; i <= buf.length - 4; i++) {
      if (buf[i] == 13 && buf[i + 1] == 10 && buf[i + 2] == 13 && buf[i + 3] == 10) {
        return i + 4;
      }
    }
    return -1;
  }

  /// Extracts `CF-Connecting-IP` (primary) or first `X-Forwarded-For` IP from raw HTTP headers.
  static String extractClientIp(String rawHeaders, {required String fallbackIp}) {
    String? xff;
    for (final line in rawHeaders.split('\r\n')) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final name = line.substring(0, colon).trim().toLowerCase();
      final val = line.substring(colon + 1).trim();
      if (name == 'cf-connecting-ip' && val.isNotEmpty) {
        return val;
      }
      if (name == 'x-forwarded-for' && val.isNotEmpty && xff == null) {
        xff = val.split(',').first.trim();
      }
    }
    return (xff != null && xff.isNotEmpty) ? xff : fallbackIp;
  }
}
