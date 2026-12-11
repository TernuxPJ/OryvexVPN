import 'dart:async';
import 'dart:convert';

import 'https_client.dart';
import 'maintenance_service.dart';
import 'notice_service.dart';
import 'repo_fetch.dart';
import 'update_service.dart';

/// Unified payload returned by `https://oryvex.top/api/app-sync`.
///
/// Consolidates Maintenance, Notices, and Latest Release into a single
/// Cloudflare Worker request so app startup and periodic syncs consume
/// ~70% fewer Worker invocations.
class AppSyncSnapshot {
  const AppSyncSnapshot({
    required this.fetchedAt,
    this.maintenance,
    this.notices,
    this.release,
  });

  final DateTime fetchedAt;
  final MaintenanceState? maintenance;
  final List<NoticeEntry>? notices;
  final ReleaseInfo? release;
}

/// Shared, deduplicated client for `https://oryvex.top/api/app-sync`.
///
/// - Coalesces concurrent calls (e.g. Maintenance + Notice + Update on app launch)
///   into a single HTTP request.
/// - Reuses a freshly fetched snapshot for [_forceCoalesceWindow] even when
///   startup services pass `forceRefresh: true` simultaneously, while manual
///   refreshes after that window (or with `bypassCache: true`) hit the network
///   immediately.
class AppSyncService {
  AppSyncService._();

  static const Duration _normalTtl = Duration(minutes: 15);
  static const Duration _forceCoalesceWindow = Duration(seconds: 30);

  static AppSyncSnapshot? _cached;
  static Future<AppSyncSnapshot?>? _inFlight;

  static void clearCache() {
    _cached = null;
  }

  static Future<AppSyncSnapshot?> fetch({
    int? socksPort,
    bool forceRefresh = false,
    bool bypassCache = false,
  }) async {
    final now = DateTime.now();

    // Serve cached snapshot if still within the appropriate freshness window.
    if (!bypassCache && _cached != null) {
      final age = now.difference(_cached!.fetchedAt);
      if (!forceRefresh && age < _normalTtl) {
        return _cached;
      }
      if (forceRefresh && age < _forceCoalesceWindow) {
        return _cached;
      }
    }

    // Coalesce concurrent callers into one single in-flight request.
    if (!bypassCache && _inFlight != null) {
      return _inFlight;
    }

    if (forceRefresh || bypassCache) {
      PrimarySiteHealth.markHealthy();
    } else if (PrimarySiteHealth.isDegraded) {
      return null;
    }

    final future = _doFetch(socksPort: socksPort, forceRefresh: forceRefresh || bypassCache);
    _inFlight = future;
    try {
      final result = await future;
      if (result != null) {
        _cached = result;
      }
      return result;
    } finally {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    }
  }

  static Future<AppSyncSnapshot?> _doFetch({
    int? socksPort,
    required bool forceRefresh,
  }) async {
    final bust = DateTime.now().millisecondsSinceEpoch;
    final path = forceRefresh ? '/api/app-sync?_t=$bust' : '/api/app-sync';
    final portsToTry = <int?>[if (socksPort != null) socksPort, null];
    final hdrs = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'OryvexVPN-sync',
      if (forceRefresh) 'Cache-Control': 'no-cache, no-store, max-age=0',
    };

    for (final port in portsToTry) {
      try {
        final reply = await HttpsGet.fetch(
          'oryvex.top',
          path,
          socksPort: port,
          headers: hdrs,
          timeout: const Duration(seconds: 7),
        );
        if (RepoFetch.isUnavailableResponse(reply.statusCode, reply.body)) {
          PrimarySiteHealth.markDegraded();
          continue;
        }
        if (reply.ok && reply.body.trim().isNotEmpty) {
          final decoded = jsonDecode(reply.body);
          if (decoded is Map<String, dynamic>) {
            final snap = _parseSnapshot(decoded);
            if (snap != null) {
              PrimarySiteHealth.markHealthy();
              return snap;
            }
          }
        }
        if (reply.statusCode >= 500) {
          PrimarySiteHealth.markDegraded();
        }
      } on Object {
        // Try next port or fall back to mirrors in caller.
      }
    }
    return null;
  }

  static AppSyncSnapshot? _parseSnapshot(Map<String, dynamic> m) {
    // 1. Maintenance
    MaintenanceState? maintenance;
    final rawMaint = m['maintenance'];
    if (rawMaint is Map<String, dynamic>) {
      final statusStr = rawMaint['status']?.toString().trim().toLowerCase() ?? '';
      final active = rawMaint['active'] == true ||
          statusStr == 'on' ||
          statusStr == 'true' ||
          statusStr == '1';
      if (!active) {
        maintenance = MaintenanceState.off;
      } else {
        final titleStr = rawMaint['title']?.toString().trim() ?? '';
        final msgStr = rawMaint['message']?.toString().trim() ?? '';
        maintenance = MaintenanceState(
          enabled: true,
          title: titleStr.isNotEmpty ? titleStr : 'Scheduled Maintenance',
          message: msgStr,
        );
      }
    }

    // 2. Notices
    List<NoticeEntry>? notices;
    final rawNotices = m['notices'];
    if (rawNotices is List) {
      final list = <NoticeEntry>[];
      for (var i = 0; i < rawNotices.length; i++) {
        final item = rawNotices[i];
        if (item is! Map) continue;
        final type = item['type']?.toString().trim().toLowerCase() ?? 'info';
        final title = item['title']?.toString().trim() ?? '';
        final body = (item['body'] ?? item['description'] ?? '').toString().trim();
        if (title.isEmpty && body.isEmpty) continue;
        list.add(NoticeEntry(
          type: kNoticeTypes.contains(type) ? type : 'info',
          number: i + 1,
          title: title.isNotEmpty ? title : 'Notice',
          description: body,
        ));
      }
      notices = list;
    }

    // 3. Release
    ReleaseInfo? release;
    final rawRel = m['release'];
    if (rawRel is Map) {
      release = ReleaseInfo.fromGitHub(jsonEncode(rawRel));
    }

    if (maintenance == null && notices == null && release == null) {
      return null;
    }
    return AppSyncSnapshot(
      fetchedAt: DateTime.now(),
      maintenance: maintenance,
      notices: notices,
      release: release,
    );
  }
}
