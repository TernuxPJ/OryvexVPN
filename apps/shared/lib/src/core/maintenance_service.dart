import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'controller.dart';
import 'https_client.dart';
import 'repo_fetch.dart';

/// Parsed live maintenance state from official `https://oryvex.top/api/maintenance`
/// (with `/api/app-sync`, `/maintenance/maintenance.txt`, and mirror fallback).
class MaintenanceState {
  const MaintenanceState({
    required this.enabled,
    required this.title,
    required this.message,
    this.svgIcon,
    this.pngIcon,
  });

  static const off = MaintenanceState(enabled: false, title: '', message: '');

  final bool enabled;
  final String title;
  final String message;
  final String? svgIcon;
  final Uint8List? pngIcon;

  MaintenanceState copyWith({String? svgIcon, Uint8List? pngIcon}) => MaintenanceState(
        enabled: enabled,
        title: title,
        message: message,
        svgIcon: svgIcon ?? this.svgIcon,
        pngIcon: pngIcon ?? this.pngIcon,
      );
}

/// Parses `/maintenance/maintenance.txt`:
///
/// ```text
/// status: on
///
/// Scheduled Maintenance:
/// We are upgrading servers and will be back shortly.
/// ```
MaintenanceState parseMaintenanceTxt(String content) {
  var enabled = false;
  String? title;
  final bodyLines = <String>[];

  for (final rawLine in content.replaceAll('\r\n', '\n').split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;

    final lower = line.toLowerCase();
    if (lower.startsWith('status:')) {
      final val = line.substring(line.indexOf(':') + 1).trim().toLowerCase();
      enabled = val == 'on' || val == 'true' || val == '1' || val == 'yes';
      continue;
    }

    if (title == null) {
      if (line.endsWith(':')) {
        title = line.substring(0, line.length - 1).trim();
      } else {
        final colon = line.indexOf(':');
        if (colon > 0 && colon < line.length - 1) {
          title = line.substring(0, colon).trim();
          final rest = line.substring(colon + 1).trim();
          if (rest.isNotEmpty) bodyLines.add(rest);
        } else {
          title = line;
        }
      }
    } else {
      bodyLines.add(line);
    }
  }

  return MaintenanceState(
    enabled: enabled,
    title: (title == null || title.isEmpty) ? 'Under Maintenance' : title,
    message: bodyLines.join('\n').trim(),
  );
}

MaintenanceState? _parseMaintenanceJsonMap(Map<String, dynamic> m) {
  final raw = m['maintenance'] is Map<String, dynamic> ? m['maintenance'] as Map<String, dynamic> : m;
  if (!raw.containsKey('active') && !raw.containsKey('status')) return null;
  final statusStr = raw['status']?.toString().trim().toLowerCase() ?? '';
  final active = raw['active'] == true ||
      statusStr == 'on' ||
      statusStr == 'true' ||
      statusStr == '1';
  if (!active) return MaintenanceState.off;
  final titleStr = raw['title']?.toString().trim() ?? '';
  final msgStr = raw['message']?.toString().trim() ?? '';
  return MaintenanceState(
    enabled: true,
    title: titleStr.isNotEmpty ? titleStr : 'Scheduled Maintenance',
    message: msgStr,
  );
}

Future<MaintenanceState?> fetchMaintenanceState({
  int? socksPort,
  bool forceRefresh = false,
}) async {
  if (forceRefresh) PrimarySiteHealth.markHealthy();
  final bust = DateTime.now().millisecondsSinceEpoch;
  final portsToTry = <int?>[if (socksPort != null) socksPort, null];
  const hdrs = <String, String>{
    'Accept': 'application/json, text/plain, */*',
    'User-Agent': 'OryvexVPN-sync',
    'Cache-Control': 'no-cache, no-store, max-age=0',
  };

  // 1. Official JSON API endpoints ALWAYS first (zero-cache on Worker)
  if (forceRefresh || !PrimarySiteHealth.isDegraded) {
    for (final apiPath in <String>['/api/maintenance?_t=$bust', '/api/app-sync?_t=$bust']) {
      for (final port in portsToTry) {
        try {
          final reply = await HttpsGet.fetch(
            'oryvex.top',
            apiPath,
            socksPort: port,
            headers: hdrs,
            timeout: const Duration(seconds: 6),
          );
          if (RepoFetch.isUnavailableResponse(reply.statusCode, reply.body)) {
            PrimarySiteHealth.markDegraded();
            continue;
          }
          if (reply.ok && reply.body.trim().isNotEmpty) {
            final decoded = jsonDecode(reply.body);
            if (decoded is Map<String, dynamic>) {
              final parsed = _parseMaintenanceJsonMap(decoded);
              if (parsed != null) {
                PrimarySiteHealth.markHealthy();
                return parsed;
              }
            }
          }
        } on Object {
          // Try next port/endpoint.
        }
      }
    }
  }

  // 2. Plain-text official endpoint -> TernuxPJ/OryvexVirtualVP mirror fallback
  final ref = await RepoFetch.resolveLiveRef(socksPort: socksPort, forceRefresh: forceRefresh);
  final reply = await RepoFetch.fetchFile(
    'maintenance/maintenance.txt',
    ref: ref,
    bust: bust,
    socksPort: socksPort,
    forcePrimary: forceRefresh,
  );
  if (reply != null && reply.statusCode == 404) {
    return MaintenanceState.off;
  }
  if (reply != null && reply.ok && reply.bodyBytes.isNotEmpty) {
    return parseMaintenanceTxt(reply.body);
  }
  return null;
}

/// Polls official OryvexVPN maintenance API every 2 minutes (and immediately on launch /
/// resume / manual refresh). When active, immediately disconnects any active VPN/proxy
/// session, disables Windows system proxy, and locks the app onto the Maintenance screen.
class MaintenanceController extends ChangeNotifier {
  MaintenanceController(this.core);

  final CoreController core;

  static const pollInterval = Duration(minutes: 2);

  MaintenanceState state = MaintenanceState.off;
  bool checking = false;
  bool _pendingForce = false;
  Timer? _timer;
  bool _disposed = false;
  CoreState? _lastCoreState;

  bool get enabled => state.enabled;

  void init() {
    _lastCoreState = core.state;
    core.addListener(_onCoreChanged);
    unawaited(checkNow(force: true));
    _timer = Timer.periodic(pollInterval, (_) => unawaited(checkNow()));
  }

  void _onCoreChanged() {
    final now = core.state;
    final becameConnected = now == CoreState.connected && _lastCoreState != CoreState.connected;
    _lastCoreState = now;

    // Enforce kill-switch if something tries to connect while maintenance is active.
    if (state.enabled && core.isActive) {
      unawaited(core.setMaintenanceBlocked(true));
      return;
    }
    if (becameConnected) {
      unawaited(checkNow(force: true));
    }
  }

  Future<void> checkNow({bool force = false}) async {
    if (_disposed) return;
    if (checking) {
      if (force) _pendingForce = true;
      return;
    }
    checking = true;
    _pendingForce = false;
    _notify();
    try {
      final port = core.state == CoreState.connected ? core.settings.socksPort : null;
      final fetched = await fetchMaintenanceState(socksPort: port, forceRefresh: force);
      if (_disposed || fetched == null) return;
      state = fetched;
      await core.setMaintenanceBlocked(state.enabled);
    } finally {
      checking = false;
      _notify();
      if (_pendingForce && !_disposed) {
        _pendingForce = false;
        unawaited(checkNow(force: true));
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    core.removeListener(_onCoreChanged);
    super.dispose();
  }
}
