import 'dart:convert';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'controller.dart';
import 'repo_fetch.dart';

/// Parsed live maintenance state from `/maintenance/maintenance.txt`.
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

Future<MaintenanceState?> fetchMaintenanceState({int? socksPort}) async {
  final ref = await RepoFetch.resolveLiveRef(socksPort: socksPort, forceRefresh: true);
  final bust = DateTime.now().millisecondsSinceEpoch;
  final reply = await RepoFetch.fetchFile(
    'maintenance/maintenance.txt',
    ref: ref,
    bust: bust,
    socksPort: socksPort,
  );
  MaintenanceState? state;
  if (reply != null && reply.statusCode == 404) {
    return MaintenanceState.off;
  }
  if (reply != null && reply.ok && reply.bodyBytes.isNotEmpty) {
    state = parseMaintenanceTxt(reply.body);
  } else {
    final jsonReply = await RepoFetch.fetchFile(
      'api/maintenance',
      ref: ref,
      bust: bust,
      socksPort: socksPort,
    );
    if (jsonReply != null && jsonReply.ok && jsonReply.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(jsonReply.body);
        if (decoded is Map<String, dynamic>) {
          final active = decoded['active'] == true ||
              decoded['status']?.toString().toLowerCase() == 'on';
          state = active
              ? MaintenanceState(
                  enabled: true,
                  title: (decoded['title']?.toString().trim().isNotEmpty ?? false)
                      ? decoded['title'].toString().trim()
                      : 'Scheduled Maintenance',
                  message: decoded['message']?.toString().trim() ?? '',
                )
              : MaintenanceState.off;
        }
      } on Object {
        // Ignore malformed fallback payload.
      }
    }
  }
  if (state == null) return null;
  if (!state.enabled) return state;

  String? svgIcon;
  Uint8List? pngIcon;
  final svg = await RepoFetch.fetchFile(
    'maintenance/maintenance.svg',
    ref: ref,
    bust: bust,
    socksPort: socksPort,
  );
  if (svg != null && svg.ok && svg.bodyBytes.isNotEmpty) {
    final markup = svg.body.trim();
    if (markup.contains('<svg')) svgIcon = markup;
  }
  if (svgIcon == null) {
    final png = await RepoFetch.fetchFile(
      'maintenance/maintenance.png',
      ref: ref,
      bust: bust,
      socksPort: socksPort,
    );
    if (png != null && png.ok && png.bodyBytes.isNotEmpty) {
      pngIcon = png.bodyBytes;
    }
  }

  return state.copyWith(svgIcon: svgIcon, pngIcon: pngIcon);
}

/// Polls `/maintenance/maintenance.txt` live. When `status: on`, immediately disconnects any
/// active VPN/proxy session and locks the entire app onto the Maintenance screen.
class MaintenanceController extends ChangeNotifier {
  MaintenanceController(this.core);

  final CoreController core;

  static const pollInterval = Duration(seconds: 45);

  MaintenanceState state = MaintenanceState.off;
  bool checking = false;
  Timer? _timer;
  bool _disposed = false;
  CoreState? _lastCoreState;

  bool get enabled => state.enabled;

  void init() {
    _lastCoreState = core.state;
    core.addListener(_onCoreChanged);
    unawaited(checkNow());
    _timer = Timer.periodic(pollInterval, (_) => unawaited(checkNow()));
  }

  void _onCoreChanged() {
    final now = core.state;
    final becameConnected = now == CoreState.connected && _lastCoreState != CoreState.connected;
    _lastCoreState = now;

    // Enforce kill-switch if something tries to connect while maintenance is active.
    if (state.enabled && core.isActive) {
      unawaited(core.stop());
      return;
    }
    if (becameConnected) {
      unawaited(checkNow());
    }
  }

  Future<void> checkNow() async {
    if (checking || _disposed) return;
    checking = true;
    _notify();
    try {
      final port = core.state == CoreState.connected ? core.settings.socksPort : null;
      final fetched = await fetchMaintenanceState(socksPort: port);
      if (_disposed || fetched == null) return;
      state = fetched;
      if (state.enabled && core.isActive) {
        await core.stop();
      }
    } finally {
      checking = false;
      _notify();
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
