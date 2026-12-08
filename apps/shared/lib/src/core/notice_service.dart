import 'dart:convert';
import 'dart:typed_data';

import 'https_client.dart';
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

/// Clears the in-memory notice cache (used by Refresh and tests).
void clearNoticesCache() {
  _noticesCache = null;
}

/// Fetches all active notices from `/notice/<type>.txt` and matching `<type>.svg`/`.png`
/// icons from the GitHub repository. Returns `null` when the network is unreachable so
/// callers preserve any already-loaded notices instead of clearing them.
Future<List<NoticeEntry>?> fetchNotices({
  int? socksPort,
  bool forceRefresh = false,
}) async {
  if (!forceRefresh && _noticesCache != null) {
    return _noticesCache!;
  }
  if (forceRefresh) PrimarySiteHealth.markHealthy();

  final bust = DateTime.now().millisecondsSinceEpoch;
  final portsToTry = <int?>[if (socksPort != null) socksPort, null];

  // 1. Official JSON API ALWAYS first
  if (forceRefresh || !PrimarySiteHealth.isDegraded) {
    for (final port in portsToTry) {
      try {
        final reply = await HttpsGet.fetch(
          'oryvex.top',
          '/api/notices?_t=$bust',
          socksPort: port,
          headers: const <String, String>{
            'Accept': 'application/json',
            'User-Agent': 'OryvexVPN-sync',
            'Cache-Control': 'no-cache, no-store, max-age=0',
          },
          timeout: const Duration(seconds: 6),
        );
        if (RepoFetch.isUnavailableResponse(reply.statusCode, reply.body)) {
          PrimarySiteHealth.markDegraded();
          continue;
        }
        if (reply.ok && reply.body.trim().isNotEmpty) {
          final decoded = jsonDecode(reply.body);
          if (decoded is Map<String, dynamic> && decoded['notices'] is List) {
            PrimarySiteHealth.markHealthy();
            final rawList = decoded['notices'] as List;
            final all = <NoticeEntry>[];
            for (var i = 0; i < rawList.length; i++) {
              final item = rawList[i];
              if (item is! Map) continue;
              final type = (item['type']?.toString().trim().toLowerCase() ?? 'info');
              final title = (item['title']?.toString().trim() ?? '');
              final body = (item['body'] ?? item['description'] ?? '').toString().trim();
              if (title.isEmpty && body.isEmpty) continue;
              all.add(NoticeEntry(
                type: kNoticeTypes.contains(type) ? type : 'info',
                number: i + 1,
                title: title.isNotEmpty ? title : 'Notice',
                description: body,
              ));
            }
            _noticesCache = all;
            return all;
          }
        }
      } on Object {
        // Fall through to .txt / mirror fallback.
      }
    }
  }

  // 2. Fallback: official /notice/<type>.txt -> TernuxPJ/OryvexVirtualVP mirror
  final ref = await RepoFetch.resolveLiveRef(socksPort: socksPort, forceRefresh: forceRefresh);
  final perType = await Future.wait(
    kNoticeTypes.map((type) => _fetchNoticeType(type, ref: ref, bust: bust, socksPort: socksPort, forcePrimary: forceRefresh)),
  );

  // If every single type failed to reach the network, signal a network error (null).
  if (perType.every((list) => list == null)) {
    return null;
  }

  final all = <NoticeEntry>[
    for (final list in perType)
      if (list != null) ...list,
  ];
  _noticesCache = all;
  return all;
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
