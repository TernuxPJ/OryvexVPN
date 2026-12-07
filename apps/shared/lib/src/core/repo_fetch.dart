import 'dart:convert';

import 'https_client.dart';

/// Shared live data fetcher for `/notice/`, `/maintenance/`, and `/changelogs/`
/// served directly from `https://oryvex.top` (Cloudflare Worker + D1).
class RepoFetch {
  RepoFetch._();

  static const _siteHost = 'oryvex.top';
  static const _headers = <String, String>{
    'User-Agent': 'OryvexVPN-sync',
    'Accept': 'text/plain, application/json, */*',
  };

  /// Returns true when the server responded with Cloudflare Error 1027, HTTP 429/502/503,
  /// or an HTML error page instead of plain-text/JSON API data.
  static bool isUnavailableResponse(int statusCode, String bodyPreview) {
    if (statusCode == 429 || statusCode == 502 || statusCode == 503 || statusCode == 520 || statusCode == 522) {
      return true;
    }
    final low = bodyPreview.trimLeft().toLowerCase();
    if (low.startsWith('<!doctype html') || low.startsWith('<html')) {
      return true;
    }
    if (low.contains('error 1027') || low.contains('temporarily rate limited')) {
      return true;
    }
    return false;
  }

  /// Returns a constant live ref identifier (server serves live D1 data directly).
  static Future<String> resolveLiveRef({int? socksPort, bool forceRefresh = false}) async => 'live';

  /// Fetches a live file (e.g. `notice/info.txt`, `maintenance/maintenance.txt`,
  /// `changelogs/changelog.txt`) from `https://oryvex.top`.
  /// Returns `null` on network failure or temporary service outage (Error 1027 / 429 / 503 / HTML).
  static Future<HttpsBytesReply?> fetchFile(
    String relativePath, {
    required String ref,
    required int bust,
    int? socksPort,
    String? ifNoneMatch,
  }) async {
    final clean = relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
    final extra = (ifNoneMatch != null && ifNoneMatch.isNotEmpty)
        ? <String, String>{'If-None-Match': ifNoneMatch}
        : null;
    final sources = <(String, String)>[
      (_siteHost, '/$clean'),
      ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/$clean'),
      ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/$clean'),
    ];
    for (final (host, reqPath) in sources) {
      final reply = await _tryHost(
        host,
        reqPath,
        socksPort: socksPort,
        timeout: const Duration(seconds: 8),
        extraHeaders: host == _siteHost ? extra : null,
      );
      if (reply == null) continue;
      if (reply.statusCode == 304) return reply;
      final sampleLen = reply.bodyBytes.length > 512 ? 512 : reply.bodyBytes.length;
      final preview = utf8.decode(reply.bodyBytes.sublist(0, sampleLen), allowMalformed: true);
      if (isUnavailableResponse(reply.statusCode, preview)) {
        continue;
      }
      if (reply.ok) return reply;
    }
    return null;
  }

  static Future<HttpsBytesReply?> _tryHost(
    String host,
    String path, {
    int? socksPort,
    required Duration timeout,
    Map<String, String>? extraHeaders,
  }) async {
    final headers = extraHeaders == null ? _headers : <String, String>{..._headers, ...extraHeaders};
    final ports = <int?>[if (socksPort != null) socksPort, null];
    for (final port in ports) {
      try {
        return await HttpsGet.fetchBytes(
          host,
          path,
          socksPort: port,
          headers: headers,
          timeout: timeout,
        );
      } on Object {
        // Try next route or return null.
      }
    }
    return null;
  }
}
