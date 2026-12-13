import 'dart:typed_data';

import 'app_sync_service.dart';
import 'repo_fetch.dart';

/// Supported lowercase notice types under `/notice/` in priority display order.
const List<String> kNoticeTypes = <String>['error', 'warn', 'info', 'success'];

/// One announcement entry parsed from `/notice/<type>.txt` in the repository.
class NoticeEntry {
  const NoticeEntry({
    required this.type,
    required this.number,
    required this.title,
    required this.description,
    this.svgIcon,
    this.pngIcon,
  });

  /// Lowercase notice type (`error`, `warn`, `info`, `success`).
  final String type;

  /// 1-based item number from the `.txt` file (`1.`, `2.`, `3.`, ...).
  final int number;

  /// Notice headline (left side of `Title : Description`).
  final String title;

  /// Notice body (right side of `Title : Description`).
  final String description;

  /// Raw SVG markup fetched from `/notice/<type>.svg`, if present.
  final String? svgIcon;

  /// Raw PNG bytes fetched from `/notice/<type>.png`, if present.
  final Uint8List? pngIcon;

  /// Stable key for per-session dismissal.
  String get id => '$type:$number:$title:$description';

  NoticeEntry copyWith({String? svgIcon, Uint8List? pngIcon}) => NoticeEntry(
        type: type,
        number: number,
        title: title,
        description: description,
        svgIcon: svgIcon ?? this.svgIcon,
        pngIcon: pngIcon ?? this.pngIcon,
      );
}

final RegExp _numberOnlyLine = RegExp(r'^(\d+)\.$');
final RegExp _numberInlineLine = RegExp(r'^(\d+)\.\s+(.+)$');

/// Parses `/notice/<type>.txt` content using the numbered format:
///
/// ```text
/// 1.
/// Title : Description
///
/// 2.
/// Second Title : Second Description
/// ```
///
/// Also supports inline `1. Title : Description` and multi-line descriptions.
/// Lines starting with `#` are treated as comments and ignored.
List<NoticeEntry> parseNoticeTxt(String type, String content) {
  final normalizedType = type.trim().toLowerCase();
  final entries = <NoticeEntry>[];

  int? currentNumber;
  String? currentTitle;
  final descLines = <String>[];

  void flush() {
    if (currentTitle != null && currentTitle!.isNotEmpty) {
      entries.add(NoticeEntry(
        type: normalizedType,
        number: currentNumber ?? (entries.length + 1),
        title: currentTitle!,
        description: descLines.join(' ').trim(),
      ));
    }
    currentNumber = null;
    currentTitle = null;
    descLines.clear();
  }

  void ingestBody(String line) {
    if (currentTitle == null) {
      final colon = line.indexOf(':');
      if (colon > 0) {
        currentTitle = line.substring(0, colon).trim();
        final rest = line.substring(colon + 1).trim();
        if (rest.isNotEmpty) descLines.add(rest);
      } else {
        currentTitle = line;
      }
    } else {
      descLines.add(line);
    }
  }

  for (final rawLine in content.replaceAll('\r\n', '\n').split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      flush();
      continue;
    }
    if (line.startsWith('#')) continue;

    final numOnly = _numberOnlyLine.firstMatch(line);
    if (numOnly != null) {
      flush();
      currentNumber = int.tryParse(numOnly.group(1)!);
      continue;
    }

    final numInline = _numberInlineLine.firstMatch(line);
    if (numInline != null) {
      flush();
      currentNumber = int.tryParse(numInline.group(1)!);
      ingestBody(numInline.group(2)!.trim());
      continue;
    }

    ingestBody(line);
  }

  flush();
  return entries;
}

List<NoticeEntry>? _noticesCache;

/// Returns the last successfully fetched notices (for instant sticky render across tab switches).
List<NoticeEntry> get cachedNotices => _noticesCache ?? const <NoticeEntry>[];

/// Clears the in-memory notice cache (used by Refresh and tests).
void clearNoticesCache() {
  _noticesCache = null;
}

/// Fetches all active notices from `/notice/<type>.txt` and `/api/app-sync`.
/// Never allows a stale/empty static `/api/app-sync` response or a partial network
/// failure to wipe out active notices. Returns `null` when completely unreachable.
Future<List<NoticeEntry>?> fetchNotices({
  int? socksPort,
  bool forceRefresh = false,
}) async {
  if (!forceRefresh && _noticesCache != null) {
    return _noticesCache!;
  }
  if (forceRefresh) PrimarySiteHealth.markHealthy();

  final bust = DateTime.now().millisecondsSinceEpoch;

  // 1. Check live /notice/<type>.txt from TernuxPJ/OryvexVirtualVP (and oryvex.top)
  final ref = await RepoFetch.resolveLiveRef(socksPort: socksPort, forceRefresh: forceRefresh);
  final perType = await Future.wait(
    kNoticeTypes.map(
      (type) => _fetchNoticeType(
        type,
        ref: ref,
        bust: bust,
        socksPort: socksPort,
        forcePrimary: forceRefresh,
      ),
    ),
  );

  final liveSucceeded = perType.any((list) => list != null);
  if (liveSucceeded) {
    final prevByType = <String, List<NoticeEntry>>{};
    for (final existing in _noticesCache ?? const <NoticeEntry>[]) {
      prevByType.putIfAbsent(existing.type, () => <NoticeEntry>[]).add(existing);
    }
    final all = <NoticeEntry>[];
    for (var i = 0; i < kNoticeTypes.length; i++) {
      final type = kNoticeTypes[i];
      final fetched = perType[i];
      if (fetched != null) {
        all.addAll(fetched);
      } else if (prevByType.containsKey(type)) {
        // Preserve previously loaded notices of a type whose fetch transiently failed.
        all.addAll(prevByType[type]!);
      }
    }
    if (all.isNotEmpty) {
      _noticesCache = all;
      return all;
    }
    // Live files confirmed empty: still check /api/app-sync in case notices were set there.
    final snap = await AppSyncService.fetch(socksPort: socksPort, forceRefresh: false);
    if (snap?.notices != null && snap!.notices!.isNotEmpty) {
      _noticesCache = snap.notices;
      return snap.notices;
    }
    _noticesCache = all;
    return all;
  }

  // 2. Fallback to unified /api/app-sync when direct live files were unreachable
  final snap = await AppSyncService.fetch(socksPort: socksPort, forceRefresh: forceRefresh);
  if (snap?.notices != null) {
    // Only overwrite non-empty cache if app-sync actually returned notices,
    // preventing a stale empty app-sync from wiping already-loaded live notices.
    if (snap!.notices!.isNotEmpty || _noticesCache == null || _noticesCache!.isEmpty) {
      _noticesCache = snap.notices;
    }
    return _noticesCache;
  }

  return null;
}

Future<List<NoticeEntry>?> _fetchNoticeType(
  String type, {
  required String ref,
  required int bust,
  int? socksPort,
  bool forcePrimary = false,
}) async {
  final reply = await RepoFetch.fetchFile(
    'notice/$type.txt',
    ref: ref,
    bust: bust,
    socksPort: socksPort,
    forcePrimary: forcePrimary,
  );
  if (reply == null) return null;
  if (reply.statusCode == 404 || !reply.ok || reply.bodyBytes.isEmpty) {
    return const <NoticeEntry>[];
  }

  final parsed = parseNoticeTxt(type, reply.body);
  if (parsed.isEmpty) return const <NoticeEntry>[];

  return parsed;
}
