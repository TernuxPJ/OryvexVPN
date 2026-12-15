import 'dart:convert';

import 'https_client.dart';

/// Shared circuit-breaker tracking whether primary `oryvex.top` (`/myip`)
/// is currently unreachable or rate-limited (e.g. Cloudflare Error 1027 / 429 / 503 / timeout).
/// When degraded, all services skip straight to the `TernuxPJ/OryvexVirtualVP` mirror
/// or external GeoIP APIs with 0ms penalty for [cooldown].
class PrimarySiteHealth {
  PrimarySiteHealth._();

  static DateTime? _degradedUntil;

  static bool get isDegraded {
    final until = _degradedUntil;
    if (until == null) return false;
    if (DateTime.now().isAfter(until)) {
      _degradedUntil = null;
      return false;
    }
    return true;
  }

  static void markDegraded([Duration cooldown = const Duration(seconds: 30)]) {
    _degradedUntil = DateTime.now().add(cooldown);
  }

  static void markHealthy() {
    _degradedUntil = null;
  }

  static void resetForTest() {
    _degradedUntil = null;
  }
}

/// Shared live data fetcher for `/notice/`, `/maintenance/`, and `/changelogs/`
/// served directly from `https://oryvex.top` (Cloudflare Worker + D1) with automatic
/// fast failover to the public `TernuxPJ/OryvexVirtualVP` mirror.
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
  /// `changelogs/changelog.txt`) from `https://oryvex.top`, failing over immediately
  /// to `TernuxPJ/OryvexVirtualVP` via jsDelivr and GitHub Raw when primary is unavailable.
  static Future<HttpsBytesReply?> fetchFile(
    String relativePath, {
    required String ref,
    required int bust,
    int? socksPort,
    String? ifNoneMatch,
    bool forcePrimary = false,
  }) async {
    if (forcePrimary) PrimarySiteHealth.markHealthy();
    final clean = relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
    final primaryPath = bust > 0
        ? (clean.contains('?') ? '/$clean&_t=$bust' : '/$clean?_t=$bust')
        : '/$clean';
    final extra = <String, String>{
      if (ifNoneMatch != null && ifNoneMatch.isNotEmpty) 'If-None-Match': ifNoneMatch,
      if (bust > 0 || forcePrimary) 'Cache-Control': 'no-cache, no-store, max-age=0',
    };
    final isLiveControlFile = clean.startsWith('notice/') || clean.startsWith('maintenance/');
    final rawSuffix = bust > 0 ? '?_t=$bust' : '';
    final sources = <(String, String)>[
      if (isLiveControlFile) ...[
        // Live notice & maintenance files: primary oryvex.top, then jsDelivr CDNs before GitHub raw.
        if (forcePrimary || !PrimarySiteHealth.isDegraded) (_siteHost, primaryPath),
        ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/$clean'),
        ('fastly.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/$clean'),
        ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/$clean'),
        ('fastly.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/$clean'),
        ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/$clean$rawSuffix'),
        ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/mirror/$clean$rawSuffix'),
      ] else ...[
        // 1. jsDelivr CDN mirror FIRST (works reliably on restricted ISPs where GitHub raw is blocked)
        if (!clean.startsWith('mirror/'))
          ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/$clean'),
        ('cdn.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/$clean'),
        if (!clean.startsWith('mirror/'))
          ('fastly.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/mirror/$clean'),
        ('fastly.jsdelivr.net', '/gh/TernuxPJ/OryvexVirtualVP@main/$clean'),
        // 2. Official primary API
        if (forcePrimary || !PrimarySiteHealth.isDegraded) (_siteHost, primaryPath),
        // 3. GitHub Raw last-resort fallback
        if (!clean.startsWith('mirror/'))
          ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/mirror/$clean$rawSuffix'),
        ('raw.githubusercontent.com', '/TernuxPJ/OryvexVirtualVP/main/$clean$rawSuffix'),
      ],
    ];
    for (final (host, reqPath) in sources) {
      final isPrimary = host == _siteHost;
      final reply = await _tryHost(
        host,
        reqPath,
        socksPort: socksPort,
        timeout: isPrimary ? const Duration(seconds: 6) : const Duration(seconds: 8),
        extraHeaders: isPrimary && extra.isNotEmpty ? extra : null,
      );
      if (reply == null) {
        if (isPrimary) PrimarySiteHealth.markDegraded();
        continue;
      }
      if (reply.statusCode == 304) {
        if (isPrimary) PrimarySiteHealth.markHealthy();
        return reply;
      }
      final sampleLen = reply.bodyBytes.length > 512 ? 512 : reply.bodyBytes.length;
      final preview = utf8.decode(reply.bodyBytes.sublist(0, sampleLen), allowMalformed: true);
      if (isUnavailableResponse(reply.statusCode, preview)) {
        if (isPrimary) PrimarySiteHealth.markDegraded();
        continue;
      }
      if (reply.ok) {
        if (isPrimary) PrimarySiteHealth.markHealthy();
        return reply;
      }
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
