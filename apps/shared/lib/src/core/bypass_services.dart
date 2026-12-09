import 'dart:typed_data';

import 'https_client.dart';
import 'repo_fetch.dart';
import 'settings.dart';

/// One service entry parsed from `/bypasslist/<ConnectionName>/bypass.txt` on `oryvex.top`.
class BypassServiceEntry {
  const BypassServiceEntry({
    required this.name,
    required this.description,
    this.svgIcon,
    this.pngIcon,
  });

  /// Exact service/platform name from `bypass.txt` (matches `<name>.svg` or `<name>.png`).
  final String name;

  /// Description line(s) from `bypass.txt`.
  final String description;

  /// Raw SVG markup fetched from `/bypasslist/<ConnectionName>/<name>.svg`, if present.
  final String? svgIcon;

  /// Raw PNG bytes fetched from `/bypasslist/<ConnectionName>/<name>.png`, if present.
  final Uint8List? pngIcon;

  BypassServiceEntry copyWith({String? svgIcon, Uint8List? pngIcon}) => BypassServiceEntry(
        name: name,
        description: description,
        svgIcon: svgIcon ?? this.svgIcon,
        pngIcon: pngIcon ?? this.pngIcon,
      );
}

enum BypassListStatus { loaded, notRegistered, error }

/// Result of fetching `/bypasslist/<ConnectionName>/` from `oryvex.top`.
class BypassListResult {
  const BypassListResult({
    required this.connectionName,
    required this.folderName,
    required this.status,
    this.entries = const [],
    this.errorMessage,
  });

  final String connectionName;
  final String folderName;
  final BypassListStatus status;
  final List<BypassServiceEntry> entries;
  final String? errorMessage;
}

/// Maps an internal protocol key to its route name inside `/bypasslist/`.
String bypassFolderNameForProtocol(String protocol) => switch (protocol) {
      'auto' => 'Auto',
      'wg' => 'WireGuard',
      'masque' => 'MASQUE',
      'mim' => 'MASQUE2',
      'gool' => 'Gool',
      'tor' => 'Tor',
      'bypass' => 'Bypass',
      'fox' => 'Fox',
      'towix' => 'Towix',
      _ => Choices.protocols[protocol] ?? protocol,
    };

/// Parses the `bypass.txt` format:
///
/// ```text
/// YouTube:
/// Site and App, Video server included
/// ```
///
/// Also accepts single-line `Name: Description` entries when present.
List<BypassServiceEntry> parseBypassTxt(String content) {
  final entries = <BypassServiceEntry>[];
  String? currentName;
  final descLines = <String>[];

  void flush() {
    if (currentName != null && currentName!.isNotEmpty) {
      entries.add(BypassServiceEntry(
        name: currentName!,
        description: descLines.join(' ').trim(),
      ));
    }
    currentName = null;
    descLines.clear();
  }

  for (final rawLine in content.replaceAll('\r\n', '\n').split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) {
      flush();
      continue;
    }
    if (line.startsWith('#')) continue;

    if (line.endsWith(':')) {
      flush();
      currentName = line.substring(0, line.length - 1).trim();
    } else if (currentName == null) {
      final colon = line.indexOf(':');
      if (colon > 0) {
        final name = line.substring(0, colon).trim();
        final desc = line.substring(colon + 1).trim();
        if (name.isNotEmpty) {
          entries.add(BypassServiceEntry(name: name, description: desc));
        }
      }
    } else {
      descLines.add(line);
    }
  }
  flush();
  return entries;
}

const _siteHost = 'oryvex.top';
const _headers = <String, String>{
  'User-Agent': 'OryvexVPN-bypass-list',
};
const _noCacheHeaders = <String, String>{
  'User-Agent': 'OryvexVPN-bypass-list',
  'Cache-Control': 'no-cache, no-store, max-age=0',
  'Pragma': 'no-cache',
};

final Map<String, BypassListResult> _bypassListCache = <String, BypassListResult>{};

/// Clears the in-memory bypass list cache (used by Refresh and tests).
void clearBypassListCache([String? protocol]) {
  if (protocol == null) {
    _bypassListCache.clear();
  } else {
    _bypassListCache.remove(protocol);
  }
}

/// Fetches `/bypasslist/<ConnectionName>/bypass.txt` and matching `<ServiceName>.svg`/`.png`
/// icons directly from `https://oryvex.top`.
Future<BypassListResult> fetchBypassList(
  String protocol, {
  int? socksPort,
  bool forceRefresh = false,
}) async {
  if (!forceRefresh && _bypassListCache.containsKey(protocol)) {
    return _bypassListCache[protocol]!;
  }

  final connectionName = Choices.protocols[protocol] ?? protocol;
  final folderName = bypassFolderNameForProtocol(protocol);
  final encodedFolder = Uri.encodeComponent(folderName);
  final txtPath = '/bypasslist/$encodedFolder/bypass.txt';

  HttpsBytesReply? reply;
  Object? lastError;

  if (forceRefresh) PrimarySiteHealth.markHealthy();
  final bust = DateTime.now().millisecondsSinceEpoch;
  final primaryTxtPath = forceRefresh ? '$txtPath?_t=$bust' : txtPath;

  // Try official oryvex.top first, then fall back to the OryvexVirtualVP mirror.
  final endpoints = <(String, String)>[
    if (forceRefresh || !PrimarySiteHealth.isDegraded) (_siteHost, primaryTxtPath),
    ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/bypasslist/$encodedFolder/bypass.txt'),
    ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/mirror/bypasslist/$encodedFolder/bypass.txt'),
    ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/bypasslist/$encodedFolder/bypass.txt'),
    ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/bypasslist/$encodedFolder/bypass.txt'),
  ];
  final portsToTry = <int?>[if (socksPort != null) socksPort, null];
  outer:
  for (final (host, reqPath) in endpoints) {
    for (final port in portsToTry) {
      try {
        final candidate = await HttpsGet.fetchBytes(
          host,
          reqPath,
          socksPort: port,
          headers: forceRefresh ? _noCacheHeaders : _headers,
          timeout: const Duration(seconds: 12),
        );
        final low = candidate.body.trimLeft().toLowerCase();
        final blocked = candidate.statusCode == 429 ||
            candidate.statusCode == 502 ||
            candidate.statusCode == 503 ||
            low.startsWith('<!doctype html') ||
            low.startsWith('<html') ||
            low.contains('error 1027');
        if (blocked) {
          if (host == _siteHost) PrimarySiteHealth.markDegraded();
          continue;
        }
        if (candidate.ok || host != _siteHost) {
          reply = candidate;
          lastError = null;
          break outer;
        }
        reply = candidate;
      } on Object catch (e) {
        lastError = e;
      }
    }
  }

  if (reply == null) {
    return BypassListResult(
      connectionName: connectionName,
      folderName: folderName,
      status: BypassListStatus.error,
      errorMessage: 'Could not reach the server. Check your connection and try again.',
    );
  }

  if (reply.statusCode == 404) {
    final result = BypassListResult(
      connectionName: connectionName,
      folderName: folderName,
      status: BypassListStatus.notRegistered,
    );
    _bypassListCache[protocol] = result;
    return result;
  }

  if (!reply.ok) {
    return BypassListResult(
      connectionName: connectionName,
      folderName: folderName,
      status: BypassListStatus.error,
      errorMessage: 'Server returned HTTP ${reply.statusCode} ($lastError).',
    );
  }

  final parsed = parseBypassTxt(reply.body);
  if (parsed.isEmpty) {
    final result = BypassListResult(
      connectionName: connectionName,
      folderName: folderName,
      status: BypassListStatus.notRegistered,
    );
    _bypassListCache[protocol] = result;
    return result;
  }

  final activePort = socksPort;
  final enriched = await Future.wait(
    parsed.map((entry) => _fetchEntryIcon(encodedFolder, entry, socksPort: activePort)),
  );

  final result = BypassListResult(
    connectionName: connectionName,
    folderName: folderName,
    status: BypassListStatus.loaded,
    entries: enriched,
  );
  _bypassListCache[protocol] = result;
  return result;
}

Future<BypassServiceEntry> _fetchEntryIcon(
  String encodedFolder,
  BypassServiceEntry entry, {
  int? socksPort,
}) async {
  final encodedName = Uri.encodeComponent(entry.name);
  final compactName = Uri.encodeComponent(entry.name.replaceAll(RegExp(r'\s+'), ''));
  final base = '/bypasslist/$encodedFolder/$encodedName';

  // Serve static SVG icons from GitHub Pages (/assets/services/*) first (0 Worker invocations),
  // then fall back to /bypasslist/<folder>/<name>.svg and mirrors.
  final staticSvg = await _tryFetchStaticAsset('/assets/services/$compactName.svg', socksPort: socksPort);
  if (staticSvg != null && staticSvg.ok && staticSvg.bodyBytes.isNotEmpty) {
    final text = staticSvg.body.trim();
    if (text.contains('<svg')) {
      return entry.copyWith(svgIcon: text);
    }
  }

  // Exact match: <ServiceName>.svg first, then <ServiceName>.png.
  final svg = await _tryFetch('$base.svg', socksPort: socksPort);
  if (svg != null && svg.ok && svg.bodyBytes.isNotEmpty) {
    final text = svg.body.trim();
    if (text.contains('<svg')) {
      return entry.copyWith(svgIcon: text);
    }
  }

  final png = await _tryFetch('$base.png', socksPort: socksPort);
  if (png != null && png.ok && png.bodyBytes.isNotEmpty) {
    return entry.copyWith(pngIcon: png.bodyBytes);
  }

  return entry;
}

Future<HttpsBytesReply?> _tryFetchStaticAsset(String path, {int? socksPort}) async {
  if (PrimarySiteHealth.isDegraded) return null;
  final ports = <int?>[if (socksPort != null) socksPort, null];
  for (final port in ports) {
    try {
      final reply = await HttpsGet.fetchBytes(
        _siteHost,
        path,
        socksPort: port,
        headers: _headers,
        timeout: const Duration(seconds: 6),
      );
      if (reply.ok && reply.bodyBytes.isNotEmpty) {
        final low = reply.body.trimLeft().toLowerCase();
        if (low.startsWith('<!doctype html') || low.startsWith('<html') || low.contains('error 1027')) {
          continue;
        }
        return reply;
      }
      if (reply.statusCode == 404) return null;
    } on Object {
      // Try next port or fall back to /bypasslist/.
    }
  }
  return null;
}

Future<HttpsBytesReply?> _tryFetch(String path, {int? socksPort}) async {
  final clean = path.startsWith('/') ? path.substring(1) : path;
  final sources = <(String, String)>[
    if (!PrimarySiteHealth.isDegraded) (_siteHost, '/$clean'),
    ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/$clean'),
    ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/mirror/$clean'),
    ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/$clean'),
    ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/$clean'),
  ];
  final ports = <int?>[if (socksPort != null) socksPort, null];
  for (final (host, reqPath) in sources) {
    for (final port in ports) {
      try {
        final reply = await HttpsGet.fetchBytes(
          host,
          reqPath,
          socksPort: port,
          headers: _headers,
          timeout: const Duration(seconds: 8),
        );
        if (reply.ok && reply.bodyBytes.isNotEmpty) {
          final low = reply.body.trimLeft().toLowerCase();
          if (low.startsWith('<!doctype html') || low.startsWith('<html') || low.contains('error 1027')) {
            continue;
          }
          return reply;
        }
      } on Object {
        // Try next route or mirror.
      }
    }
  }
  return null;
}
