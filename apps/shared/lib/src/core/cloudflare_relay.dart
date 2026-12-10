import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'persistent_db.dart';

import 'backend.dart';

class CloudflareAccount {
  const CloudflareAccount({required this.id, required this.name});
  final String id;
  final String name;
}

class CloudflareRelayDeployment {
  const CloudflareRelayDeployment({required this.scriptName, required this.publicUrl, this.relayUrl});
  final String scriptName;
  final String publicUrl;
  final String? relayUrl;
}

/// A relay created on this device. Only the public Worker address and name are
/// kept here; API tokens and the private relay secret are never stored.
class CloudflareRelayRecord {
  const CloudflareRelayRecord({
    required this.scriptName,
    required this.publicUrl,
    required this.addedAt,
  });

  final String scriptName;
  final String publicUrl;
  final DateTime addedAt;

  String get endpointKey {
    final uri = Uri.tryParse(publicUrl);
    if (uri == null) return publicUrl;
    return '${uri.host}:${uri.hasPort ? uri.port : 443}${uri.path}';
  }

  Map<String, dynamic> toJson() => {
        'scriptName': scriptName,
        'publicUrl': publicUrl,
        'addedAt': addedAt.toUtc().toIso8601String(),
      };
}

/// Device-local index of deployed relays. It intentionally omits the private
/// `?secret=` address and never retains a Cloudflare API token.
class CloudflareRelayStore {
  static const _key = 'oryvex.fox-relays.v1';
  static const _maxRecords = 25;
  static List<CloudflareRelayRecord>? _memoryCache;

  static File? _fallbackFile() {
    try {
      if (Platform.isWindows) {
        final base = Platform.environment['LOCALAPPDATA'] ?? Platform.environment['APPDATA'];
        if (base != null && base.trim().isNotEmpty) {
          return File('$base\\OryvexVPN\\fox_relays.json');
        }
      } else if (Platform.isLinux) {
        final home = Platform.environment['HOME'];
        if (home != null && home.trim().isNotEmpty) {
          return File('$home/.config/oryvexvpn/fox_relays.json');
        }
      }
    } catch (_) {}
    return null;
  }

  static List<CloudflareRelayRecord> _decode(String? encoded) {
    if (encoded == null || encoded.trim().isEmpty) return <CloudflareRelayRecord>[];
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return <CloudflareRelayRecord>[];
      final records = <CloudflareRelayRecord>[];
      for (final item in decoded.whereType<Map>()) {
        final name = item['scriptName'];
        final rawUrl = item['publicUrl'];
        final date = item['addedAt'];
        if (name is! String || name.trim().isEmpty || rawUrl is! String) continue;
        final uri = Uri.tryParse(rawUrl.trim());
        if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) continue;
        final publicUrl = Uri(
          scheme: 'https',
          host: uri.host,
          port: uri.hasPort ? uri.port : null,
          path: uri.path.isEmpty ? '/' : uri.path,
        ).toString();
        records.add(CloudflareRelayRecord(
          scriptName: name.trim(),
          publicUrl: publicUrl,
          addedAt: DateTime.tryParse(date is String ? date : '')?.toUtc() ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        ));
      }
      records.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      return records.take(_maxRecords).toList(growable: true);
    } catch (_) {
      return <CloudflareRelayRecord>[];
    }
  }

  static Future<void> _persist(List<CloudflareRelayRecord> records) async {
    final trimmed = records.take(_maxRecords).toList(growable: true);
    _memoryCache = List<CloudflareRelayRecord>.of(trimmed);
    final payload = jsonEncode(trimmed.map((record) => record.toJson()).toList());
    var savedToPrefs = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, payload);
      savedToPrefs = true;
    } catch (_) {
      // Fall back to local file storage when SharedPreferences is locked or unavailable.
    }
    OryvexDb.writeRawSync('fox_relays', payload);
    final file = _fallbackFile();
    if (file != null && (!savedToPrefs || file.existsSync())) {
      try {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(payload, flush: true);
      } catch (_) {}
    }
  }

  static Future<List<CloudflareRelayRecord>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(_key);
      if (raw is String && raw.trim().isNotEmpty) {
        final parsed = _decode(raw);
        _memoryCache = List<CloudflareRelayRecord>.of(parsed);
        return parsed;
      }
      if (raw == null) {
        final dbRaw = OryvexDb.readFirstSync('fox_relays');
        if (dbRaw != null) {
          final parsed = _decode(dbRaw);
          _memoryCache = List<CloudflareRelayRecord>.of(parsed);
          return parsed;
        }
        // Check fallback file synchronously (FakeAsync-safe in widget tests).
        final file = _fallbackFile();
        if (file != null && file.existsSync()) {
          final parsed = _decode(file.readAsStringSync());
          _memoryCache = List<CloudflareRelayRecord>.of(parsed);
          return parsed;
        }
        return <CloudflareRelayRecord>[];
      }
    } catch (_) {
      // A locked or unreadable SharedPreferences store must never break the relay list.
    }
    try {
      final file = _fallbackFile();
      if (file != null && file.existsSync()) {
        final parsed = _decode(file.readAsStringSync());
        _memoryCache = List<CloudflareRelayRecord>.of(parsed);
        return parsed;
      }
    } catch (_) {}
    return List<CloudflareRelayRecord>.of(_memoryCache ?? const <CloudflareRelayRecord>[]);
  }

  static Future<void> remember(CloudflareRelayDeployment deployment) async {
    final name = deployment.scriptName.trim();
    final uri = Uri.tryParse(deployment.publicUrl.trim());
    if (name.isEmpty || uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;
    final publicUrl = Uri(
      scheme: 'https',
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path.isEmpty ? '/' : uri.path,
    ).toString();
    final records = List<CloudflareRelayRecord>.of(await load());
    final key = '${uri.host}:${uri.hasPort ? uri.port : 443}${uri.path.isEmpty ? '/' : uri.path}';
    records.removeWhere((record) => record.scriptName == name && record.endpointKey == key);
    records.insert(0, CloudflareRelayRecord(scriptName: name, publicUrl: publicUrl, addedAt: DateTime.now().toUtc()));
    await _persist(records);
  }

  static Future<void> forget(String scriptName) async {
    final records = List<CloudflareRelayRecord>.of(await load());
    records.removeWhere((record) => record.scriptName == scriptName);
    await _persist(records);
  }
}

/// Safe-to-display details for the relay currently configured in Fox.
/// The private URL, including its query-string secret, is never exposed here.
class FoxRelayInfo {
  const FoxRelayInfo({required this.displayAddress, required this.endpointKey, required this.enabled});
  final String displayAddress;
  final String endpointKey;
  final bool enabled;
}

class CloudflareRelayException implements Exception {
  const CloudflareRelayException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

/// The Worker was created, but its private URL could not be saved in Fox.
/// Keep the URL only in memory so the UI can retry without creating another Worker.
class CloudflareRelayUnlinkedException extends CloudflareRelayException {
  const CloudflareRelayUnlinkedException(this.relayUrl, this.publicUrl)
      : super('Worker created, but Fox settings could not be saved. Retry linking.');
  final String relayUrl;
  final String publicUrl;
}

/// Calls Cloudflare directly from the native Flutter app. The token is never
/// persisted and is only sent in an Authorization header to api.cloudflare.com.
class CloudflareRelayClient {
  CloudflareRelayClient() : _http = HttpClient()..connectionTimeout = const Duration(seconds: 12);

  static const _apiRoot = 'https://api.cloudflare.com/client/v4';
  static const tokenTemplateUrl =
      'https://dash.cloudflare.com/profile/api-tokens?permissionGroupKeys=%5B%7B%22key%22%3A%22account_settings%22%2C%22type%22%3A%22read%22%7D%2C%7B%22key%22%3A%22workers_scripts%22%2C%22type%22%3A%22edit%22%7D%5D&accountId=*&zoneId=all&name=OryvexVPN%20Fox%20Relay';

  final HttpClient _http;
  bool _disposed = false;

  Future<List<CloudflareAccount>> listAccounts(String token) async {
    final accounts = <CloudflareAccount>[];
    for (var page = 1; page <= 10; page++) {
      final data = await _request(token, 'GET', '/accounts', query: {'page': '$page', 'per_page': '50'});
      final raw = data['result'];
      if (raw is! List) throw const CloudflareRelayException('Cloudflare returned an unexpected account list.');
      for (final item in raw) {
        if (item is Map) {
          final id = item['id'];
          final name = item['name'];
          if (id is String && id.isNotEmpty && name is String && name.isNotEmpty) {
            accounts.add(CloudflareAccount(id: id, name: name));
          }
        }
      }
      if (raw.length < 50) break;
    }
    if (accounts.isEmpty) throw const CloudflareRelayException('This token did not return any Cloudflare accounts. Check its account scope.');
    return accounts;
  }

  Future<CloudflareRelayDeployment> deployAndConfigureFox({
    required String token,
    required CloudflareAccount account,
    required CoreBackend backend,
  }) async {
    final suffix = _randomHex(6);
    final workerName = 'oryvex-fox-$suffix';
    final secret = _randomSecret();
    final accountSubdomain = await _ensureAccountSubdomain(token, account.id);
    final workerSource = await _fetchWorkerSource();

    await _uploadWorker(token, account.id, workerName, workerSource);
    await _request(token, 'PUT', '/accounts/${_path(account.id)}/workers/scripts/${_path(workerName)}/secrets',
        jsonBody: {'name': 'SECRET', 'text': secret, 'type': 'secret_text'});
    await _request(token, 'POST', '/accounts/${_path(account.id)}/workers/scripts/${_path(workerName)}/subdomain',
        jsonBody: {'enabled': true, 'previews_enabled': false});

    final host = '$workerName.$accountSubdomain.workers.dev';
    final publicUri = Uri.https(host, '/');
    final relayUri = Uri.https(host, '/', {'secret': secret});
    try {
      await configureFoxRelay(backend, relayUri.toString());
    } catch (_) {
      throw CloudflareRelayUnlinkedException(relayUri.toString(), publicUri.toString());
    }
    // Give Cloudflare workers.dev edge 2s to propagate before immediate health tests.
    await Future<void>.delayed(const Duration(seconds: 2));
    return CloudflareRelayDeployment(
      scriptName: workerName,
      publicUrl: publicUri.toString(),
      relayUrl: relayUri.toString(),
    );
  }

  /// Deploys a personal Cloudflare Relay Worker for optional Towix WebTunnel routing.
  Future<CloudflareRelayDeployment> deployTowixRelay({
    required String token,
    required CloudflareAccount account,
  }) async {
    final suffix = _randomHex(6);
    final workerName = 'oryvex-towix-$suffix';
    final secret = _randomSecret();
    final accountSubdomain = await _ensureAccountSubdomain(token, account.id);
    final workerSource = await _fetchWorkerSource(towix: true);

    await _uploadWorker(token, account.id, workerName, workerSource);
    await _request(token, 'PUT', '/accounts/${_path(account.id)}/workers/scripts/${_path(workerName)}/secrets',
        jsonBody: {'name': 'SECRET', 'text': secret, 'type': 'secret_text'});
    await _request(token, 'POST', '/accounts/${_path(account.id)}/workers/scripts/${_path(workerName)}/subdomain',
        jsonBody: {'enabled': true, 'previews_enabled': false});

    final host = '$workerName.$accountSubdomain.workers.dev';
    final publicUri = Uri.https(host, '/');
    final relayUri = Uri.https(host, '/', {'secret': secret});
    await Future<void>.delayed(const Duration(seconds: 2));
    return CloudflareRelayDeployment(
      scriptName: workerName,
      publicUrl: publicUri.toString(),
      relayUrl: relayUri.toString(),
    );
  }


  /// Deploys a personal Cloudflare Relay Worker for optional Astral ECH DoH & server list sync.
  Future<CloudflareRelayDeployment> deployAstralRelay({
    required String token,
    required CloudflareAccount account,
  }) async {
    final suffix = _randomHex(6);
    final workerName = 'oryvex-astral-$suffix';
    final secret = _randomSecret();
    final accountSubdomain = await _ensureAccountSubdomain(token, account.id);
    final workerSource = await _fetchWorkerSource(astral: true);

    await _uploadWorker(token, account.id, workerName, workerSource);
    await _request(token, 'PUT', '/accounts/${_path(account.id)}/workers/scripts/${_path(workerName)}/secrets',
        jsonBody: {'name': 'SECRET', 'text': secret, 'type': 'secret_text'});
    await _request(token, 'POST', '/accounts/${_path(account.id)}/workers/scripts/${_path(workerName)}/subdomain',
        jsonBody: {'enabled': true, 'previews_enabled': false});

    final host = '$workerName.$accountSubdomain.workers.dev';
    final publicUri = Uri.https(host, '/');
    final relayUri = Uri.https(host, '/', {'secret': secret});
    await Future<void>.delayed(const Duration(seconds: 2));
    return CloudflareRelayDeployment(
      scriptName: workerName,
      publicUrl: publicUri.toString(),
      relayUrl: relayUri.toString(),
    );
  }

  /// Directly verifies a deployed Cloudflare Relay URL (`?health=1`) and returns latency in ms (or null on failure).
  static Future<int?> testRelayUrl(String relayUrl) async {
    final uri = Uri.tryParse(relayUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final params = Map<String, String>.from(uri.queryParameters);
    params['health'] = '1';
    final probeUri = uri.replace(queryParameters: params);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    final sw = Stopwatch()..start();
    try {
      final req = await client.getUrl(probeUri).timeout(const Duration(seconds: 10));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 10));
      final body = await resp.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
      sw.stop();
      if (resp.statusCode == 200 && (body.contains('"ready":true') || body.contains('"ok":true'))) {
        return sw.elapsedMilliseconds;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static const List<String> _foxWorkerSourceUrls = <String>[
    'https://oryvex.top/api/relay/fox-worker.js',
    'https://oryvex.top/fox-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/fox-relay-worker.js',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/fox-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/fox-relay-worker.js',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/fox-relay-worker.js',
  ];

  static const List<String> _towixWorkerSourceUrls = <String>[
    'https://oryvex.top/api/relay/towix-worker.js',
    'https://oryvex.top/towix-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/towix-relay-worker.js',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/towix-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/towix-relay-worker.js',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/towix-relay-worker.js',
  ];


  static const List<String> _astralWorkerSourceUrls = <String>[
    'https://oryvex.top/api/relay/astral-worker.js',
    'https://oryvex.top/astral-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/mirror/astral-relay-worker.js',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/mirror/astral-relay-worker.js',
    'https://cdn.jsdelivr.net/gh/TernuxPJ/OryvexVirtualVP@main/astral-relay/worker.js',
    'https://raw.githubusercontent.com/TernuxPJ/OryvexVirtualVP/main/astral-relay/worker.js',
  ];

  Future<String> _fetchWorkerSource({bool towix = false, bool astral = false}) async {
    final urls = astral ? _astralWorkerSourceUrls : (towix ? _towixWorkerSourceUrls : _foxWorkerSourceUrls);
    CloudflareRelayException? lastError;
    for (final rawUrl in urls) {
      if (_disposed) throw const CloudflareRelayException('Cloudflare setup has already closed.');
      try {
        final uri = Uri.parse(rawUrl);
        final request = await _http.getUrl(uri).timeout(const Duration(seconds: 15));
        request.followRedirects = true;
        request.headers.set(HttpHeaders.acceptHeader, 'application/javascript, text/javascript, text/plain, */*');
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        final response = await request.close().timeout(const Duration(seconds: 20));
        final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
        if (response.statusCode >= 200 &&
            response.statusCode < 300 &&
            body.contains('export default') &&
            body.contains('ALLOWED_HOSTS')) {
          return body;
        }
        lastError = CloudflareRelayException(
          'Could not load ${astral ? 'Astral' : (towix ? 'Towix' : 'Fox')} Relay template from ${uri.host} (HTTP ${response.statusCode}).',
          statusCode: response.statusCode,
        );
      } catch (e) {
        lastError = CloudflareRelayException(
          'Could not download ${astral ? 'Astral' : (towix ? 'Towix' : 'Fox')} Relay template from $rawUrl.',
        );
      }
    }
    // Embedded fallback template so deployment succeeds even if oryvex.top is blocked.
    if (astral) return _embeddedAstralWorkerFallback;
    if (lastError != null) {
      return _embeddedWorkerFallback;
    }
    return _embeddedWorkerFallback;
  }


  static const String _embeddedAstralWorkerFallback = r'''// OryvexVPN — Optional Astral Cloudflare Relay Worker
// Provides:
//   - GET  /?health=1          -> health check JSON ({"ready":true, ...})
//   - GET/POST /dns-query      -> DNS-over-HTTPS proxy (for --ech-dns when UDP/53 is blocked)
//   - GET  /ech-key            -> live cloudflare-ech.com HTTPS/SVCB ECH key lookup
//   - GET  /psiphon-servers    -> signed Astral/Psiphon server_list_compressed mirror
//   - ALL  /v0a*               -> Cloudflare WARP / MASQUE registration API relay

const ALLOWED_HOSTS = [
  "cloudflare-dns.com",
  "api.cloudflareclient.com",
  "s3.amazonaws.com",
  "github.com",
  "githubusercontent.com",
  "jsdelivr.net",
];

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Accept, Authorization",
};

const PSIPHON_LIST_URL =
  "https://s3.amazonaws.com/psiphon/web/mjr4-p23r-puwl/server_list_compressed";

function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length !== b.length) return false;
  let m = 0;
  for (let i = 0; i < b.length; i++) m |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return m === 0;
}

function checkSecret(url, env) {
  const secret = env && typeof env.SECRET === "string" ? env.SECRET : "";
  if (secret.length < 16) return true; // open mode when no SECRET binding is configured
  const supplied = url.searchParams.get("secret") || url.searchParams.get("key") || "";
  return safeEqual(supplied, secret);
}

const STATUS_HTML = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>OryvexVPN — Astral Relay</title>
<style>
body{margin:0;min-height:100vh;display:grid;place-items:center;background:#080b11;color:#f3f6fb;font:15px/1.6 system-ui,-apple-system,Segoe UI,sans-serif}
.card{max-width:460px;padding:28px;border-radius:16px;background:#0f141e;border:1px solid #222b3d}
.badge{display:inline-block;padding:3px 10px;border-radius:999px;background:#0e2118;border:1px solid #1d4d35;color:#34d399;font-size:12px;font-weight:700}
h1{margin:12px 0 8px;font-size:20px}p{margin:0;color:#8f9cb3;font-size:14px}
</style>
</head>
<body><div class="card"><span class="badge">ACTIVE</span><h1>OryvexVPN Astral Relay</h1><p>Optional personal Cloudflare Worker relay for Astral ECH DoH, signed server list sync, and MASQUE edge bootstrap.</p></div></body>
</html>`;

export default {
  async fetch(request, env = {}) {
    const url = new URL(request.url);

    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    // Health check (?health=1 or /health)
    if (url.searchParams.get("health") === "1" || url.pathname === "/health") {
      if (!checkSecret(url, env)) {
        return new Response(JSON.stringify({ ready: false, error: "unauthorized" }), {
          status: 403,
          headers: { "Content-Type": "application/json; charset=utf-8", ...CORS_HEADERS },
        });
      }
      return new Response(
        JSON.stringify({
          ready: true,
          ok: true,
          service: "oryvex-astral-relay",
          version: "1.0.0",
          endpoints: ["/dns-query", "/ech-key", "/psiphon-servers"],
        }),
        {
          status: 200,
          headers: {
            "Content-Type": "application/json; charset=utf-8",
            "Cache-Control": "no-store",
            ...CORS_HEADERS,
          },
        }
      );
    }

    // Status page on bare GET /
    if (url.pathname === "/" && !url.searchParams.has("url") && request.method === "GET") {
      return new Response(STATUS_HTML, {
        status: 200,
        headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" },
      });
    }

    // DNS-over-HTTPS proxy (/dns-query) for Aether --ech-dns
    if (url.pathname === "/dns-query") {
      const upstream = new URL("https://cloudflare-dns.com/dns-query");
      upstream.search = url.search;
      upstream.searchParams.delete("secret");
      upstream.searchParams.delete("key");
      const fwdHeaders = new Headers();
      fwdHeaders.set("Accept", request.headers.get("Accept") || "application/dns-message");
      const ct = request.headers.get("Content-Type");
      if (ct) fwdHeaders.set("Content-Type", ct);
      const resp = await fetch(upstream.toString(), {
        method: request.method,
        headers: fwdHeaders,
        body: request.method === "POST" ? await request.arrayBuffer() : undefined,
      });
      const outHeaders = new Headers(resp.headers);
      for (const [k, v] of Object.entries(CORS_HEADERS)) outHeaders.set(k, v);
      return new Response(resp.body, { status: resp.status, headers: outHeaders });
    }

    // Live ECH key lookup (/ech-key)
    if (url.pathname === "/ech-key") {
      const domain = url.searchParams.get("domain") || "cloudflare-ech.com";
      const dohResp = await fetch(
        `https://cloudflare-dns.com/dns-query?name=${encodeURIComponent(domain)}&type=HTTPS`,
        { headers: { Accept: "application/dns-json" } }
      );
      const data = await dohResp.json();
      const answers = Array.isArray(data.Answer) ? data.Answer : [];
      let ech = null;
      for (const ans of answers) {
        const m = String(ans.data || "").match(/ech=([A-Za-z0-9+/=]+)/);
        if (m) {
          ech = m[1];
          break;
        }
      }
      return new Response(JSON.stringify({ ok: Boolean(ech), domain, ech }), {
        status: ech ? 200 : 404,
        headers: { "Content-Type": "application/json; charset=utf-8", ...CORS_HEADERS },
      });
    }

    // Signed server list mirror (/psiphon-servers)
    if (url.pathname === "/psiphon-servers") {
      const resp = await fetch(PSIPHON_LIST_URL, {
        headers: { "User-Agent": "OryvexVPN-AstralRelay/1.0" },
      });
      return new Response(resp.body, {
        status: resp.status,
        headers: {
          "Content-Type": "application/octet-stream",
          "Cache-Control": "public, max-age=1800",
          ...CORS_HEADERS,
        },
      });
    }

    // WARP / MASQUE registration API relay (/v0a*)
    if (url.pathname.startsWith("/v0a")) {
      const target = new URL(`https://api.cloudflareclient.com${url.pathname}${url.search}`);
      const fwdHeaders = new Headers();
      for (const key of ["content-type", "authorization", "cf-client-version", "user-agent"]) {
        const val = request.headers.get(key);
        if (val) fwdHeaders.set(key, val);
      }
      const resp = await fetch(target.toString(), {
        method: request.method,
        headers: fwdHeaders,
        body: ["GET", "HEAD"].includes(request.method) ? undefined : await request.arrayBuffer(),
      });
      const outHeaders = new Headers(resp.headers);
      for (const [k, v] of Object.entries(CORS_HEADERS)) outHeaders.set(k, v);
      return new Response(resp.body, { status: resp.status, headers: outHeaders });
    }

    return new Response(
      JSON.stringify({ ready: true, service: "oryvex-astral-relay", allowed: ALLOWED_HOSTS.length }),
      { status: 200, headers: { "Content-Type": "application/json; charset=utf-8", ...CORS_HEADERS } }
    );
  },
};
''';

  static const String _embeddedWorkerFallback = r'''const ALLOWED_HOSTS=["mozilla.org","mozilla.com","firefox.com","github.com","githubusercontent.com","jsdelivr.net","torproject.org"];
const DROP_HEADERS=new Set(["host","connection","content-length","keep-alive","proxy-authenticate","proxy-authorization","te","trailer","transfer-encoding","upgrade","forwarded","x-forwarded-for","x-forwarded-proto","x-forwarded-host","x-real-ip","true-client-ip"]);
const METHODS=new Set(["GET","HEAD","POST","PUT","PATCH","DELETE"]);
function fail(s,r){return new Response(r,{status:s,headers:{"X-Relay-Error":r,"Content-Type":"text/plain; charset=utf-8","Cache-Control":"no-store"}});}
function safeEqual(a,b){if(typeof a!=="string"||a.length!==b.length)return false;let m=0;for(let i=0;i<b.length;i++)m|=a.charCodeAt(i)^b.charCodeAt(i);return m===0;}
function allowedHost(h){return ALLOWED_HOSTS.some((d)=>h===d||h.endsWith(`.${d}`));}
function isSafePublicHost(h){const s=(h||"").toLowerCase().trim();if(!s||s.length>253||!s.includes("."))return false;if(s==="localhost"||s.endsWith(".local")||s.endsWith(".internal"))return false;if(/^[0-9.]+$/.test(s)||s.includes(":"))return false;return /^[a-z0-9.-]+$/.test(s);}
function cleanHeaders(inp){const o=new Headers();for(const[k,v]of inp){const l=k.toLowerCase();if(DROP_HEADERS.has(l)||l.startsWith("cf-"))continue;o.set(k,v);}return o;}
export default{
  async fetch(request,env={}){
    const here=new URL(request.url);
    if(here.pathname.startsWith("/wt/")){
      const secret=env.SECRET;
      if(typeof secret!=="string"||secret.length<32)return fail(503,"no secret is set in the relay");
      const rest=here.pathname.slice(4);const i=rest.indexOf("/");if(i<=0)return fail(400,"invalid webtunnel path");
      if(!safeEqual(rest.slice(0,i),secret))return fail(403,"wrong secret");
      const targetPart=rest.slice(i+1);const s=targetPart.indexOf("/");
      const rawHost=s===-1?targetPart:targetPart.slice(0,s);const rawPath=s===-1?"/":targetPart.slice(s);
      if(!isSafePublicHost(rawHost.split(":")[0]))return fail(403,"invalid bridge host");
      const fwd=new Headers();for(const[k,v]of request.headers){const l=k.toLowerCase();if(l==="host"||l.startsWith("cf-")||l==="x-forwarded-for"||l==="x-real-ip"||l==="true-client-ip")continue;fwd.set(k,v);}
      fwd.set("Host",rawHost);
      try{return await fetch(`https://${rawHost}${rawPath}`,{method:request.method,headers:fwd,body:request.method==="GET"||request.method==="HEAD"?undefined:request.body,redirect:"manual"});}catch(_){return fail(502,"webtunnel upstream failed");}
    }
    const probe=here.searchParams.get("health")==="1";const geo=here.searchParams.get("geo")==="1"||here.pathname==="/geo";const hasTarget=here.searchParams.has("url");
    if(!hasTarget&&!probe&&!geo&&request.method==="GET")return new Response("OryvexVPN Relay Active",{status:200,headers:{"Content-Type":"text/plain; charset=utf-8"}});
    const secret=env.SECRET;if(typeof secret!=="string"||secret.length<32)return fail(503,"no secret is set in the relay");
    const supplied=here.searchParams.get("secret")||here.searchParams.get("key")||"";
    if(!safeEqual(supplied,secret))return fail(403,"wrong secret");
    if(probe)return new Response(JSON.stringify({relay:"oryvex-vpn",version:2,ready:true,geo:true}),{status:200,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
    if(geo){const cf=request.cf||{};return new Response(JSON.stringify({ip:request.headers.get("cf-connecting-ip")||"",country_code:cf.country||"",country:cf.country||"",city:cf.city||"",region:cf.region||""}),{status:200,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});}
    if(!METHODS.has(request.method))return fail(405,"method not allowed");
    let target;try{target=new URL(here.searchParams.get("url")||"");}catch(_){return fail(400,"url must be an https URL");}
    if(target.protocol!=="https:")return fail(400,"url must be an https URL");
    if(!allowedHost(target.hostname.toLowerCase()))return fail(403,`host not allowed: ${target.hostname}`);
    try{const up=await fetch(target,{method:request.method,headers:cleanHeaders(request.headers),body:request.method==="GET"||request.method==="HEAD"?undefined:request.body,redirect:"manual"});const rh=cleanHeaders(up.headers);rh.set("X-Oryvex-Relay","1");return new Response(up.body,{status:up.status,statusText:up.statusText,headers:rh});}catch(_){return fail(502,"upstream request failed");}
  }
};''';

  Future<String> _ensureAccountSubdomain(String token, String accountId) async {
    final path = '/accounts/${_path(accountId)}/workers/subdomain';
    try {
      final response = await _request(token, 'GET', path);
      final result = response['result'];
      final value = result is Map ? result['subdomain'] : null;
      if (value is String && value.trim().isNotEmpty) return value.trim();
    } on CloudflareRelayException catch (e) {
      if (e.statusCode != 404) rethrow;
    }

    // Some accounts have not claimed a workers.dev hostname yet. Claim a unique
    // Oryvex-prefixed one instead of asking the user to leave the setup flow.
    for (var attempt = 0; attempt < 3; attempt++) {
      final candidate = 'oryvex-${_randomHex(5)}';
      try {
        final created = await _request(token, 'PUT', path, jsonBody: {'subdomain': candidate});
        final result = created['result'];
        final value = result is Map ? result['subdomain'] : null;
        if (value is String && value.trim().isNotEmpty) return value.trim();
        return candidate;
      } on CloudflareRelayException catch (e) {
        final text = e.message.toLowerCase();
        if (e.statusCode == 409 || text.contains('already') || text.contains('taken') || text.contains('available')) {
          continue;
        }
        rethrow;
      }
    }
    throw const CloudflareRelayException('Could not claim a workers.dev subdomain. Choose one in Cloudflare and try again.');
  }

  Future<void> _uploadWorker(String token, String accountId, String workerName, String source) async {
    final boundary = 'oryvex_${_randomHex(18)}';
    final bytes = BytesBuilder(copy: false);
    void text(String value) => bytes.add(utf8.encode(value));
    text('--$boundary\r\nContent-Disposition: form-data; name="metadata"\r\nContent-Type: application/json\r\n\r\n');
    text(jsonEncode({'main_module': 'worker.js', 'compatibility_date': '2025-01-01'}));
    text('\r\n--$boundary\r\nContent-Disposition: form-data; name="worker.js"; filename="worker.js"\r\nContent-Type: application/javascript+module\r\n\r\n');
    bytes.add(utf8.encode(source));
    text('\r\n--$boundary--\r\n');
    await _request(
      token,
      'PUT',
      '/accounts/${_path(accountId)}/workers/scripts/${_path(workerName)}',
      rawBody: bytes.takeBytes(),
      contentType: 'multipart/form-data; boundary=$boundary',
    );
  }

  Future<void> configureFoxRelay(CoreBackend backend, String relayUrl) async {
    await _updateFoxNetwork(backend, (network) {
      network['api_relay'] = relayUrl;
      network['api_relay_enabled'] = true;
    });
  }

  static Future<FoxRelayInfo?> readFoxRelay(CoreBackend backend) async {
    final view = await backend.foxRequest('GET', '/api/settings');
    final config = view['config'];
    final network = config is Map ? config['network'] : null;
    if (network is! Map) return null;
    final rawUrl = network['api_relay'];
    if (rawUrl is! String || rawUrl.trim().isEmpty) return null;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    final path = uri.path.isEmpty ? '/' : uri.path;
    final port = uri.hasPort ? uri.port : null;
    return FoxRelayInfo(
      displayAddress: Uri(scheme: 'https', host: uri.host, port: port, path: path).toString(),
      endpointKey: '${uri.host}:${uri.hasPort ? uri.port : 443}$path',
      enabled: network['api_relay_enabled'] == true,
    );
  }

  static Future<void> setFoxRelayEnabled(CoreBackend backend, bool enabled) async {
    await _updateFoxNetwork(backend, (network) {
      if (network['api_relay'] is! String || (network['api_relay'] as String).trim().isEmpty) {
        throw const CloudflareRelayException('Add a relay before enabling it.');
      }
      network['api_relay_enabled'] = enabled;
    });
  }

  static Future<void> clearFoxRelay(CoreBackend backend) async {
    await _updateFoxNetwork(backend, (network) {
      network['api_relay'] = '';
      network['api_relay_enabled'] = false;
    });
  }

  static Future<void> _updateFoxNetwork(
    CoreBackend backend,
    void Function(Map<String, dynamic> network) update,
  ) async {
    final view = await backend.foxRequest('GET', '/api/settings');
    final rawConfig = view['config'];
    if (rawConfig is! Map) throw const CloudflareRelayException('Fox returned an unexpected settings response.');
    final config = Map<String, dynamic>.from(rawConfig);
    final rawNetwork = config['network'];
    if (rawNetwork is! Map) throw const CloudflareRelayException('Fox settings did not include network settings.');
    final network = Map<String, dynamic>.from(rawNetwork);
    update(network);
    config['network'] = network;
    final saved = await backend.foxRequest('PUT', '/api/settings', {'config': config});
    if (saved['saved'] != true) throw const CloudflareRelayException('Fox did not confirm that the relay setting was saved.');
  }

  Future<Map<String, dynamic>> _request(
    String token,
    String method,
    String path, {
    Map<String, String>? query,
    Object? jsonBody,
    Uint8List? rawBody,
    String? contentType,
  }) async {
    if (_disposed) throw const CloudflareRelayException('Cloudflare setup has already closed.');
    final uri = Uri.parse('$_apiRoot$path').replace(queryParameters: query);
    try {
      final request = await _http.openUrl(method, uri).timeout(const Duration(seconds: 20));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (jsonBody != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(jsonBody));
      } else if (rawBody != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, contentType ?? 'application/octet-stream');
        request.add(rawBody);
      }
      final response = await request.close().timeout(const Duration(seconds: 30));
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
      Map<String, dynamic> decoded;
      try {
        final value = jsonDecode(body);
        if (value is! Map<String, dynamic>) throw const FormatException();
        decoded = value;
      } on FormatException {
        throw CloudflareRelayException('Cloudflare returned an unreadable response (HTTP ${response.statusCode}).', statusCode: response.statusCode);
      }
      if (response.statusCode < 200 || response.statusCode >= 300 || decoded['success'] == false) {
        final errors = decoded['errors'];
        var message = 'Cloudflare rejected the request (HTTP ${response.statusCode}).';
        if (errors is List && errors.isNotEmpty && errors.first is Map) {
          final candidate = (errors.first as Map)['message'];
          if (candidate is String && candidate.trim().isNotEmpty) message = candidate.trim();
        }
        message = message.replaceAll(token, '[hidden]');
        if (jsonBody is Map && jsonBody['text'] is String) {
          final secret = jsonBody['text'] as String;
          if (secret.isNotEmpty) message = message.replaceAll(secret, '[hidden]');
        }
        if (message.length > 240) message = '${message.substring(0, 240)}…';
        throw CloudflareRelayException(message, statusCode: response.statusCode);
      }
      return decoded;
    } on CloudflareRelayException {
      rethrow;
    } on SocketException {
      throw const CloudflareRelayException('Could not reach Cloudflare. Check your connection and try again.');
    } on HttpException {
      throw const CloudflareRelayException('Cloudflare closed the connection before deployment finished.');
    } on HandshakeException {
      throw const CloudflareRelayException('Cloudflare TLS verification failed. Check your device date and network.');
    } on FormatException {
      throw const CloudflareRelayException('Cloudflare returned an unreadable response.');
    } catch (_) {
      throw const CloudflareRelayException('Cloudflare deployment failed. No token was saved.');
    }
  }

  static String _path(String value) => Uri.encodeComponent(value);

  static String _randomHex(int length) {
    final random = Random.secure();
    return List.generate(length, (_) => random.nextInt(16).toRadixString(16)).join();
  }

  static String _randomSecret() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  void close() {
    _disposed = true;
    _http.close(force: true);
  }
}
