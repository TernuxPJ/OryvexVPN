import 'https_client.dart';

/// Shared live data fetcher for `/notice/`, `/maintenance/`, and `/changelogs/`
/// served directly from `https://oryvex.top` (Cloudflare Worker + D1).
class RepoFetch {
  RepoFetch._();

  static const _siteHost = 'oryvex.top';
  static const _headers = <String, String>{
    'User-Agent': 'OryvexVPN-sync',
    'Cache-Control': 'no-cache, no-store, max-age=0',
    'Pragma': 'no-cache',
  };

  /// Returns a constant live ref identifier (server serves live D1 data directly).
  static Future<String> resolveLiveRef({int? socksPort, bool forceRefresh = false}) async => 'live';

  /// Fetches a live file (e.g. `notice/info.txt`, `maintenance/maintenance.txt`,
  /// `changelogs/changelog.txt`) from `https://oryvex.top`.
  /// Returns `null` only on network failure (HTTP 404 returns the 404 reply).
  static Future<HttpsBytesReply?> fetchFile(
    String relativePath, {
    required String ref,
    required int bust,
    int? socksPort,
  }) async {
    final clean = relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
    return _tryHost(
      _siteHost,
      '/$clean?cb=$bust',
      socksPort: socksPort,
      timeout: const Duration(seconds: 8),
    );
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
