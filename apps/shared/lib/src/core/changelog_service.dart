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

  final ref = await RepoFetch.resolveLiveRef(socksPort: socksPort, forceRefresh: forceRefresh);
  final bust = DateTime.now().millisecondsSinceEpoch;
  final reply = await RepoFetch.fetchFile(
    'changelogs/changelog.txt',
    ref: ref,
    bust: bust,
    socksPort: socksPort,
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
