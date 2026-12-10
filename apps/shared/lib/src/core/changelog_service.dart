import 'dart:convert';

import 'https_client.dart';
import 'repo_fetch.dart';

enum ChangelogItemKind { added, improved, fixed, note }

/// One bullet entry inside a release block of `/changelogs/changelog.txt`.
class ChangelogItem {
  const ChangelogItem({required this.kind, required this.text});

  final ChangelogItemKind kind;
  final String text;
}

/// One version section parsed from `/changelogs/changelog.txt`.
class ChangelogRelease {
  const ChangelogRelease({
    required this.version,
    required this.date,
    required this.items,
  });

  final String version;
  final String date;
  final List<ChangelogItem> items;
}

enum ChangelogStatus { loaded, empty, error }

class ChangelogResult {
  const ChangelogResult({
    required this.status,
    this.releases = const <ChangelogRelease>[],
    this.errorMessage,
  });

  final ChangelogStatus status;
  final List<ChangelogRelease> releases;
  final String? errorMessage;
}

final RegExp _releaseHeaderRe = RegExp(r'^\[([^\]]+)\](?:\s+(.*))?$');

/// Parses `/changelogs/changelog.txt`:
///
/// ```text
/// [v1.1.41] 2026-11-20
/// + Added feature
/// * Improved item
/// - Fixed bug
/// ```
List<ChangelogRelease> parseChangelogTxt(String content) {
  final releases = <ChangelogRelease>[];
  String? currentVersion;
  String currentDate = '';
  final items = <ChangelogItem>[];

  void flush() {
    if (currentVersion != null && currentVersion!.isNotEmpty && items.isNotEmpty) {
      releases.add(ChangelogRelease(
        version: currentVersion!,
        date: currentDate,
        items: List<ChangelogItem>.unmodifiable(items),
      ));
    }
    currentVersion = null;
    currentDate = '';
    items.clear();
  }

  for (final rawLine in content.replaceAll('\r\n', '\n').split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('#')) continue;

    final header = _releaseHeaderRe.firstMatch(line);
    if (header != null) {
      flush();
      currentVersion = header.group(1)!.trim();
      currentDate = (header.group(2) ?? '').trim();
      continue;
    }

    currentVersion ??= 'Latest';
    if (line.startsWith('+ ')) {
      items.add(ChangelogItem(kind: ChangelogItemKind.added, text: line.substring(2).trim()));
    } else if (line.startsWith('* ')) {
      items.add(ChangelogItem(kind: ChangelogItemKind.improved, text: line.substring(2).trim()));
    } else if (line.startsWith('- ')) {
      items.add(ChangelogItem(kind: ChangelogItemKind.fixed, text: line.substring(2).trim()));
    } else {
      items.add(ChangelogItem(kind: ChangelogItemKind.note, text: line));
    }
  }

  flush();
  return releases;
}

ChangelogResult? _changelogCache;

void clearChangelogCache() {
  _changelogCache = null;
}

/// Fetches `/changelogs/changelog.txt` live from `https://oryvex.top`.
Future<ChangelogResult> fetchChangelogs({
  int? socksPort,
  bool forceRefresh = false,
}) async {
  if (!forceRefresh && _changelogCache != null) {
    return _changelogCache!;
  }
  if (forceRefresh) PrimarySiteHealth.markHealthy();

  final bust = DateTime.now().millisecondsSinceEpoch;
  final portsToTry = <int?>[if (socksPort != null) socksPort, null];

  // 1. Official JSON API ALWAYS first
  if (forceRefresh || !PrimarySiteHealth.isDegraded) {
    for (final port in portsToTry) {
      try {
        final jReply = await HttpsGet.fetch(
          'oryvex.top',
          forceRefresh ? '/api/changelogs?_t=$bust' : '/api/changelogs',
          socksPort: port,
          headers: <String, String>{
            'Accept': 'application/json',
            'User-Agent': 'OryvexVPN-sync',
            if (forceRefresh) 'Cache-Control': 'no-cache, no-store, max-age=0',
          },
          timeout: const Duration(seconds: 6),
        );
        if (RepoFetch.isUnavailableResponse(jReply.statusCode, jReply.body)) {
          PrimarySiteHealth.markDegraded();
          continue;
        }
        if (jReply.ok && jReply.body.trim().isNotEmpty) {
          final decoded = jsonDecode(jReply.body);
          if (decoded is Map<String, dynamic> && decoded['entries'] is List) {
            final entries = decoded['entries'] as List;
            final parsed = <ChangelogRelease>[];
            for (final raw in entries) {
              if (raw is! Map) continue;
              final ver = (raw['version']?.toString().trim() ?? '');
              if (ver.isEmpty) continue;
              final normVer = ver.startsWith('v') || ver.startsWith('V') ? ver : 'v$ver';
              final date = (raw['date'] ?? raw['release_date'] ?? '').toString().trim();
              final rawItems = raw['items'] is List ? raw['items'] as List : const [];
              final items = <ChangelogItem>[];
              for (final it in rawItems) {
                if (it is! Map) continue;
                final text = (it['text']?.toString().trim() ?? '');
                if (text.isEmpty) continue;
                final pfx = (it['prefix']?.toString().trim() ?? '*');
                final kind = switch (pfx) {
                  '+' => ChangelogItemKind.added,
                  '*' => ChangelogItemKind.improved,
                  '-' => ChangelogItemKind.fixed,
                  _ => ChangelogItemKind.note,
                };
                items.add(ChangelogItem(kind: kind, text: text));
              }
              if (items.isNotEmpty) {
                parsed.add(ChangelogRelease(version: normVer, date: date, items: List.unmodifiable(items)));
              }
            }
            PrimarySiteHealth.markHealthy();
            final res = parsed.isEmpty
                ? const ChangelogResult(status: ChangelogStatus.empty)
                : ChangelogResult(status: ChangelogStatus.loaded, releases: parsed);
            _changelogCache = res;
            return res;
          }
        }
      } on Object {
        // Fall through to .txt / mirror fallback.
      }
    }
  }

  // 2. Official /changelogs/changelog.txt -> TernuxPJ/OryvexVirtualVP mirror fallback
  final ref = await RepoFetch.resolveLiveRef(socksPort: socksPort, forceRefresh: forceRefresh);
  final reply = await RepoFetch.fetchFile(
    'changelogs/changelog.txt',
    ref: ref,
    bust: bust,
    socksPort: socksPort,
    forcePrimary: forceRefresh,
  );

  if (reply == null) {
    return const ChangelogResult(
      status: ChangelogStatus.error,
      errorMessage: 'Could not reach the server. Check your connection and try again.',
    );
  }
  if (reply.statusCode == 404) {
    const res = ChangelogResult(status: ChangelogStatus.empty);
    _changelogCache = res;
    return res;
  }
  if (!reply.ok) {
    return ChangelogResult(
      status: ChangelogStatus.error,
      errorMessage: 'Server returned HTTP ${reply.statusCode}.',
    );
  }

  final releases = parseChangelogTxt(reply.body);
  final res = releases.isEmpty
      ? const ChangelogResult(status: ChangelogStatus.empty)
      : ChangelogResult(status: ChangelogStatus.loaded, releases: releases);
  _changelogCache = res;
  return res;
}
