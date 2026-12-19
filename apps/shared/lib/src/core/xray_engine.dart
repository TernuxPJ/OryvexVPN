import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'settings.dart';

/// Supported Xray outbound proxy protocols.
enum XrayProtocol {
  vless('vless', 'VLESS'),
  vmess('vmess', 'VMess'),
  trojan('trojan', 'Trojan'),
  shadowsocks('shadowsocks', 'SS'),
  wireguard('wireguard', 'WG'),
  socks('socks', 'SOCKS'),
  http('http', 'HTTP'),
  raw('raw', 'JSON');

  const XrayProtocol(this.wire, this.badge);
  final String wire;
  final String badge;

  static XrayProtocol fromWire(String v) => switch (v.toLowerCase()) {
        'vless' => XrayProtocol.vless,
        'vmess' => XrayProtocol.vmess,
        'trojan' => XrayProtocol.trojan,
        'shadowsocks' || 'ss' => XrayProtocol.shadowsocks,
        'wireguard' || 'wg' => XrayProtocol.wireguard,
        'socks' || 'socks5' => XrayProtocol.socks,
        'http' => XrayProtocol.http,
        'raw' => XrayProtocol.raw,
        _ => XrayProtocol.vless,
      };
}

/// A parsed Xray proxy server configuration (VLESS, VMess, Trojan, SS, SOCKS, HTTP, or raw JSON).
class XrayProfile {
  const XrayProfile({
    required this.id,
    required this.name,
    required this.protocol,
    required this.host,
    required this.port,
    required this.credential,
    this.network = 'tcp',
    this.security = 'tls',
    this.sni = '',
    this.headerHost = '',
    this.path = '',
    this.alpn = '',
    this.fingerprint = 'chrome',
    this.allowInsecure = false,
    this.flow = '',
    this.encryption = 'none',
    this.alterId = 0,
    this.serviceName = '',
    this.authority = '',
    this.headerType = '',
    this.xhttpMode = '',
    this.ech = '',
    this.realityPublicKey = '',
    this.realityShortId = '',
    this.realitySpiderX = '',
    this.ssMethod = 'aes-256-gcm',
    this.subscriptionId = '',
    this.rawUri = '',
    this.rawJson = '',
  });

  final String id;
  final String name;
  final XrayProtocol protocol;
  final String host;
  final int port;
  final String credential;
  final String network;
  final String security;
  final String sni;
  final String headerHost;
  final String path;
  final String alpn;
  final String fingerprint;
  final bool allowInsecure;
  final String flow;
  final String encryption;
  final int alterId;
  final String serviceName;
  final String authority;
  final String headerType;
  final String xhttpMode;
  final String ech;
  final String realityPublicKey;
  final String realityShortId;
  final String realitySpiderX;
  final String ssMethod;
  final String subscriptionId;
  final String rawUri;
  final String rawJson;

  String get transportSummary {
    if (protocol == XrayProtocol.raw) return 'Custom JSON';
    final parts = <String>[
      network.toUpperCase(),
      if (security.isNotEmpty && security != 'none') security.toUpperCase(),
    ];
    return parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'protocol': protocol.wire,
        'host': host,
        'port': port,
        'credential': credential,
        'network': network,
        'security': security,
        'sni': sni,
        'headerHost': headerHost,
        'path': path,
        'alpn': alpn,
        'fingerprint': fingerprint,
        'allowInsecure': allowInsecure,
        'flow': flow,
        'encryption': encryption,
        'alterId': alterId,
        'serviceName': serviceName,
        'authority': authority,
        'headerType': headerType,
        'xhttpMode': xhttpMode,
        'ech': ech,
        'realityPublicKey': realityPublicKey,
        'realityShortId': realityShortId,
        'realitySpiderX': realitySpiderX,
        'ssMethod': ssMethod,
        'subscriptionId': subscriptionId,
        'rawUri': rawUri,
        'rawJson': rawJson,
      };

  static XrayProfile? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    final host = j['host'];
    final port = j['port'];
    if (id is! String || host is! String || port is! int) return null;
    String s(String k, [String d = '']) => j[k] is String ? j[k] as String : d;
    bool b(String k, [bool d = false]) => j[k] is bool ? j[k] as bool : d;
    int i(String k, [int d = 0]) => j[k] is int ? j[k] as int : d;
    return XrayProfile(
      id: id,
      name: s('name', host),
      protocol: XrayProtocol.fromWire(s('protocol', 'vless')),
      host: host,
      port: port.clamp(1, 65535),
      credential: s('credential'),
      network: s('network', 'tcp'),
      security: s('security', 'tls'),
      sni: s('sni'),
      headerHost: s('headerHost'),
      path: s('path'),
      alpn: s('alpn'),
      fingerprint: s('fingerprint', 'chrome'),
      allowInsecure: b('allowInsecure'),
      flow: s('flow'),
      encryption: s('encryption', 'none'),
      alterId: i('alterId'),
      serviceName: s('serviceName'),
      authority: s('authority'),
      headerType: s('headerType'),
      xhttpMode: s('xhttpMode'),
      ech: s('ech'),
      realityPublicKey: s('realityPublicKey'),
      realityShortId: s('realityShortId'),
      realitySpiderX: s('realitySpiderX'),
      ssMethod: s('ssMethod', 'aes-256-gcm'),
      subscriptionId: s('subscriptionId'),
      rawUri: s('rawUri'),
      rawJson: s('rawJson'),
    );
  }
}

/// A remote Xray subscription URL with optional traffic/expiry metadata from `Subscription-Userinfo`.
class XraySubscription {
  const XraySubscription({
    required this.id,
    required this.name,
    required this.url,
    this.updatedAtMs = 0,
    this.uploadBytes = 0,
    this.downloadBytes = 0,
    this.totalBytes = 0,
    this.expireEpochSec = 0,
  });

  final String id;
  final String name;
  final String url;
  final int updatedAtMs;
  final int uploadBytes;
  final int downloadBytes;
  final int totalBytes;
  final int expireEpochSec;

  int get usedBytes => uploadBytes + downloadBytes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'updatedAtMs': updatedAtMs,
        'uploadBytes': uploadBytes,
        'downloadBytes': downloadBytes,
        'totalBytes': totalBytes,
        'expireEpochSec': expireEpochSec,
      };

  static XraySubscription? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    final url = j['url'];
    if (id is! String || url is! String) return null;
    String s(String k, [String d = '']) => j[k] is String ? j[k] as String : d;
    int i(String k, [int d = 0]) => j[k] is int ? j[k] as int : d;
    return XraySubscription(
      id: id,
      name: s('name', 'Subscription'),
      url: url,
      updatedAtMs: i('updatedAtMs'),
      uploadBytes: i('uploadBytes'),
      downloadBytes: i('downloadBytes'),
      totalBytes: i('totalBytes'),
      expireEpochSec: i('expireEpochSec'),
    );
  }
}

/// Result of importing a subscription URL.
class XraySubImportResult {
  const XraySubImportResult({required this.subscription, required this.profiles});

  final XraySubscription subscription;
  final List<XrayProfile> profiles;
}

/// Complete Xray URI/JSON/Subscription parser, TCP latency tester, and Xray config.json builder.
enum XrayTestMode { realPing, speedtest, mixedtest }

/// Cooperative instant-cancellation token for Xray Real Ping, Speedtest, and Mixedtest.
/// Terminates all active temporary Xray processes and closes in-flight HTTP clients immediately.
class XrayTestCancelToken {
  bool _cancelled = false;
  final Set<Process> _procs = <Process>{};
  final Set<HttpClient> _clients = <HttpClient>{};

  bool get isCancelled => _cancelled;

  void attachProcess(Process p) {
    if (_cancelled) {
      try {
        p.kill();
      } catch (_) {}
      return;
    }
    _procs.add(p);
  }

  void detachProcess(Process p) => _procs.remove(p);

  void attachClient(HttpClient c) {
    if (_cancelled) {
      try {
        c.close(force: true);
      } catch (_) {}
      return;
    }
    _clients.add(c);
  }

  void detachClient(HttpClient c) => _clients.remove(c);

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final c in _clients.toList()) {
      try {
        c.close(force: true);
      } catch (_) {}
    }
    _clients.clear();
    for (final p in _procs.toList()) {
      try {
        p.kill();
      } catch (_) {}
    }
    _procs.clear();
  }
}

class XrayEngine {
  XrayEngine._();

  static const String autoProfileId = 'xray:auto';

  static const Map<String, String> dohPresets = <String, String>{
    'https://cloudflare-dns.com/dns-query': 'Cloudflare',
    'https://dns.google/dns-query': 'Google',
    'https://dns.quad9.net/dns-query': 'Quad9',
    'https://dns.adguard-dns.com/dns-query': 'AdGuard',
  };

  static const Map<String, String> domainStrategies = <String, String>{
    'UseIPv4': 'UseIPv4 (Best for Iran)',
    'UseIP': 'UseIP (IPv4 + IPv6)',
    'AsIs': 'AsIs (Server decides)',
  };

  static const Map<String, String> mtuChoices = <String, String>{
    '1280': '1280 (Safest)',
    '1350': '1350 (Balanced)',
    '1400': '1400 (Fast)',
    '1500': '1500 (Wi-Fi)',
  };

  static const Map<String, String> fragmentPacketModes = <String, String>{
    'tlshello': 'tlshello (TLS ClientHello)',
    '1-3': '1-3 (First 3 packets)',
  };

  static String _makeId(String seed) {
    final hash = seed.codeUnits.fold<int>(0x811c9dc5, (h, c) => ((h ^ c) * 0x01000193) & 0x7fffffff);
    return 'xr_${hash.toRadixString(16)}_${seed.length}';
  }

  static String? _tryDecodeBase64(String input) {
    try {
      var s = input.replaceAll(RegExp(r'\s+'), '').replaceAll('-', '+').replaceAll('_', '/');
      if (s.isEmpty) return null;
      final rem = s.length % 4;
      if (rem != 0) s = s.padRight(s.length + (4 - rem), '=');
      return utf8.decode(base64Decode(s), allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  /// Parses any text: single URI, multi-line URIs, Base64-encoded subscription bundle, or raw Xray JSON.
  static List<XrayProfile> parseMany(String rawText, {String subscriptionId = ''}) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return const <XrayProfile>[];

    // 1. Raw Xray JSON object
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic> && decoded.containsKey('outbounds')) {
          return <XrayProfile>[
            XrayProfile(
              id: _makeId('raw:$trimmed'),
              name: (decoded['remarks'] is String && (decoded['remarks'] as String).trim().isNotEmpty)
                  ? (decoded['remarks'] as String).trim()
                  : 'Custom Xray JSON',
              protocol: XrayProtocol.raw,
              host: 'custom-json',
              port: 443,
              credential: '',
              subscriptionId: subscriptionId,
              rawUri: trimmed,
              rawJson: trimmed,
            ),
          ];
        }
      } catch (_) {}
    }

    // 2. Decode Base64 bundle if applicable
    final expanded = _tryDecodeBase64(trimmed) ?? trimmed;
    final out = <XrayProfile>[];
    final seen = <String>{};
    for (final rawLine in expanded.split(RegExp(r'[\r\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final profile = parseUri(line, subscriptionId: subscriptionId);
      if (profile != null && seen.add(profile.id)) {
        out.add(profile);
      }
    }
    return out;
  }

  /// Parses a single proxy URI (`vless://`, `vmess://`, `trojan://`, `ss://`, `socks://`, `http://`).
  static XrayProfile? parseUri(String raw, {String subscriptionId = ''}) {
    final line = raw.trim();
    final lower = line.toLowerCase();
    if (lower.startsWith('vless://')) return _parseVlessOrTrojan(line, XrayProtocol.vless, subscriptionId);
    if (lower.startsWith('trojan://')) return _parseVlessOrTrojan(line, XrayProtocol.trojan, subscriptionId);
    if (lower.startsWith('vmess://')) return _parseVmess(line, subscriptionId);
    if (lower.startsWith('ss://')) return _parseShadowsocks(line, subscriptionId);
    if (lower.startsWith('wireguard://') || lower.startsWith('wg://')) return _parseVlessOrTrojan(line, XrayProtocol.wireguard, subscriptionId);
    if (lower.startsWith('socks://') || lower.startsWith('socks5://')) {
      return _parseSimpleProxy(line, XrayProtocol.socks, subscriptionId);
    }
    if (lower.startsWith('http://')) {
      return _parseSimpleProxy(line, XrayProtocol.http, subscriptionId);
    }
    return null;
  }

  static XrayProfile? _parseVlessOrTrojan(String raw, XrayProtocol proto, String subscriptionId) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return null;
    final q = uri.queryParameters;
    final port = uri.hasPort ? uri.port : 443;
    final name = uri.fragment.isNotEmpty ? Uri.decodeComponent(uri.fragment).trim() : '${proto.badge} ${uri.host}';
    final security = (q['security'] ?? (proto == XrayProtocol.trojan ? 'tls' : 'none')).toLowerCase();
    final network = (q['type'] ?? 'tcp').toLowerCase();
    return XrayProfile(
      id: _makeId(raw),
      name: name.isEmpty ? uri.host : name,
      protocol: proto,
      host: uri.host,
      port: port.clamp(1, 65535),
      credential: Uri.decodeComponent(uri.userInfo),
      network: network,
      security: security,
      sni: q['sni'] ?? q['peer'] ?? '',
      headerHost: q['host'] ?? '',
      path: q['path'] ?? '',
      alpn: q['alpn'] ?? '',
      fingerprint: q['fp'] ?? 'chrome',
      allowInsecure: q['allowInsecure'] == '1' || q['allowInsecure'] == 'true' || q['insecure'] == '1',
      flow: q['flow'] ?? '',
      encryption: q['encryption'] ?? 'none',
      serviceName: q['serviceName'] ?? '',
      authority: q['authority'] ?? '',
      headerType: q['headerType'] ?? '',
      xhttpMode: q['mode'] ?? '',
      ech: q['ech'] ?? '',
      realityPublicKey: q['pbk'] ?? '',
      realityShortId: q['sid'] ?? '',
      realitySpiderX: q['spx'] ?? '',
      subscriptionId: subscriptionId,
      rawUri: raw,
    );
  }

  static XrayProfile? _parseVmess(String raw, String subscriptionId) {
    final payload = raw.substring('vmess://'.length).trim();
    final decoded = _tryDecodeBase64(payload);
    if (decoded == null) return null;
    try {
      final j = jsonDecode(decoded);
      if (j is! Map<String, dynamic>) return null;
      String s(String k, [String d = '']) => j[k]?.toString().trim() ?? d;
      final host = s('add');
      final port = int.tryParse(s('port', '443')) ?? 443;
      if (host.isEmpty) return null;
      final ps = s('ps');
      return XrayProfile(
        id: _makeId(raw),
        name: ps.isNotEmpty ? ps : 'VMess $host',
        protocol: XrayProtocol.vmess,
        host: host,
        port: port.clamp(1, 65535),
        credential: s('id'),
        network: s('net', 'tcp').toLowerCase(),
        security: s('tls').toLowerCase() == 'tls' ? 'tls' : 'none',
        sni: s('sni'),
        headerHost: s('host'),
        path: s('path'),
        alpn: s('alpn'),
        fingerprint: s('fp', 'chrome'),
        encryption: s('scy', 'auto'),
        alterId: int.tryParse(s('aid', '0')) ?? 0,
        headerType: s('type'),
        subscriptionId: subscriptionId,
        rawUri: raw,
      );
    } catch (_) {
      return null;
    }
  }

  static XrayProfile? _parseShadowsocks(String raw, String subscriptionId) {
    try {
      var body = raw.substring('ss://'.length).trim();
      var name = '';
      final hashIdx = body.indexOf('#');
      if (hashIdx >= 0) {
        name = _safeDecodeComponent(body.substring(hashIdx + 1)).trim();
        body = body.substring(0, hashIdx);
      }

      var queryStr = '';
      final qIdx = body.indexOf('?');
      if (qIdx >= 0) {
        queryStr = body.substring(qIdx + 1);
        body = body.substring(0, qIdx);
      }
      if (body.endsWith('/')) body = body.substring(0, body.length - 1);

      String method = 'aes-256-gcm';
      String password = '';
      String host = '';
      int port = 443;

      if (body.contains('@')) {
        final atIdx = body.lastIndexOf('@');
        final rawUser = body.substring(0, atIdx).trim();
        final hostPart = body.substring(atIdx + 1).trim();
        final unescapedUser = _safeDecodeComponent(rawUser).trim();

        String decodedUser = unescapedUser;
        if (!unescapedUser.contains(':')) {
          final b64 = _tryDecodeBase64(unescapedUser) ?? _tryDecodeBase64(rawUser);
          if (b64 != null && b64.contains(':')) {
            decodedUser = b64;
          }
        }
        final colonIdx = decodedUser.indexOf(':');
        if (colonIdx > 0) {
          method = decodedUser.substring(0, colonIdx).trim();
          password = decodedUser.substring(colonIdx + 1);
        }
        final parsedHost = Uri.tryParse('http://$hostPart');
        if (parsedHost == null || parsedHost.host.isEmpty) return null;
        host = parsedHost.host;
        port = parsedHost.hasPort ? parsedHost.port : 443;
      } else {
        final unescapedBody = _safeDecodeComponent(body).trim();
        final decoded = _tryDecodeBase64(unescapedBody) ?? _tryDecodeBase64(body);
        if (decoded == null || !decoded.contains('@')) return null;
        final atIdx = decoded.lastIndexOf('@');
        final userPart = decoded.substring(0, atIdx);
        final hostPart = decoded.substring(atIdx + 1).trim();
        final colonIdx = userPart.indexOf(':');
        if (colonIdx > 0) {
          method = userPart.substring(0, colonIdx).trim();
          password = userPart.substring(colonIdx + 1);
        }
        final parsedHost = Uri.tryParse('http://$hostPart');
        if (parsedHost == null || parsedHost.host.isEmpty) return null;
        host = parsedHost.host;
        port = parsedHost.hasPort ? parsedHost.port : 443;
      }

      if (method.isEmpty || password.isEmpty) return null;

      String network = 'tcp';
      String security = 'none';
      String headerHost = '';
      String sni = '';
      String path = '';
      if (queryStr.isNotEmpty) {
        final qp = Uri.splitQueryString(queryStr);
        final pluginRaw = _safeDecodeComponent(qp['plugin'] ?? '');
        if (pluginRaw.isNotEmpty) {
          final parts = pluginRaw.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty);
          for (final item in parts) {
            final lowerItem = item.toLowerCase();
            if (lowerItem == 'tls') {
              security = 'tls';
            } else if (lowerItem == 'mode=websocket' || lowerItem == 'mode=ws') {
              network = 'ws';
            } else if (lowerItem.startsWith('host=')) {
              headerHost = item.substring(5).trim();
              if (sni.isEmpty) sni = headerHost;
            } else if (lowerItem.startsWith('path=')) {
              path = item.substring(5).trim();
            } else if (lowerItem.startsWith('sni=')) {
              sni = item.substring(4).trim();
            }
          }
        }
      }

      return XrayProfile(
        id: _makeId(raw),
        name: name.isNotEmpty ? name : 'SS $host',
        protocol: XrayProtocol.shadowsocks,
        host: host,
        port: port.clamp(1, 65535),
        credential: password,
        ssMethod: method,
        network: network,
        security: security,
        sni: sni,
        headerHost: headerHost,
        path: path,
        subscriptionId: subscriptionId,
        rawUri: raw,
      );
    } catch (_) {
      return null;
    }
  }

  static String _safeDecodeComponent(String s) {
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return s;
    }
  }

  static XrayProfile? _parseSimpleProxy(String raw, XrayProtocol proto, String subscriptionId) {
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return null;
    final name = uri.fragment.isNotEmpty ? Uri.decodeComponent(uri.fragment).trim() : '${proto.badge} ${uri.host}';
    return XrayProfile(
      id: _makeId(raw),
      name: name,
      protocol: proto,
      host: uri.host,
      port: (uri.hasPort ? uri.port : (proto == XrayProtocol.socks ? 1080 : 8080)).clamp(1, 65535),
      credential: Uri.decodeComponent(uri.userInfo),
      network: 'tcp',
      security: 'none',
      subscriptionId: subscriptionId,
      rawUri: raw,
    );
  }

  /// Fetches a remote subscription URL, parses `Subscription-Userinfo`, and returns parsed profiles.
  static Future<XraySubImportResult> fetchSubscription({
    required String url,
    String? customName,
    String? existingId,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      throw const FormatException('Subscription URL must start with http:// or https://');
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN/Xray');
      final res = await req.close().timeout(const Duration(seconds: 18));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('Subscription returned HTTP ${res.statusCode}');
      }
      final body = await res.transform(utf8.decoder).join();
      final subId = existingId ?? _makeId('sub:${uri.toString()}');

      var upload = 0;
      var download = 0;
      var total = 0;
      var expire = 0;
      final infoHeader = res.headers.value('subscription-userinfo') ?? '';
      for (final part in infoHeader.split(';')) {
        final kv = part.trim().split('=');
        if (kv.length != 2) continue;
        final val = int.tryParse(kv[1].trim()) ?? 0;
        switch (kv[0].trim().toLowerCase()) {
          case 'upload':
            upload = val;
          case 'download':
            download = val;
          case 'total':
            total = val;
          case 'expire':
            expire = val;
        }
      }

      var title = customName?.trim() ?? '';
      if (title.isEmpty) {
        final rawTitle = res.headers.value('profile-title') ?? '';
        if (rawTitle.startsWith('base64:')) {
          title = _tryDecodeBase64(rawTitle.substring(7))?.trim() ?? '';
        } else {
          title = rawTitle.trim();
        }
      }
      if (title.isEmpty) {
        final h = uri.host.replaceFirst(RegExp(r'^www\.'), '');
        final firstLabel = h.split('.').first;
        title = (firstLabel.length >= 3 && (h.endsWith('.workers.dev') || h.endsWith('.pages.dev')))
            ? firstLabel
            : h;
      }

      final profiles = parseMany(body, subscriptionId: subId);
      final sub = XraySubscription(
        id: subId,
        name: title,
        url: uri.toString(),
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        uploadBytes: upload,
        downloadBytes: download,
        totalBytes: total,
        expireEpochSec: expire,
      );
      return XraySubImportResult(subscription: sub, profiles: profiles);
    } finally {
      client.close(force: true);
    }
  }

  /// Measures direct TCP handshake latency (ms) to a server's `host:port`, or returns null on timeout/error.
  static Future<int?> pingProfile(
    XrayProfile profile, {
    Duration timeout = const Duration(milliseconds: 2800),
  }) async {
    if (profile.protocol == XrayProtocol.raw || profile.host.isEmpty) return null;
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(profile.host, profile.port, timeout: timeout);
      final ms = math.max(1, sw.elapsedMilliseconds);
      socket.destroy();
      return ms;
    } catch (_) {
      return null;
    }
  }

  static const List<String> _privateCidrs = <String>[
    '10.0.0.0/8',
    '127.0.0.0/8',
    '169.254.0.0/16',
    '172.16.0.0/12',
    '192.168.0.0/16',
    '::1/128',
    'fc00::/7',
    'fe80::/10',
  ];

  /// Converts a wildcard domain pattern (e.g. `*.google.*`, `api-*.bank.ir`, `*shaparak*`)
  /// into an Xray `regexp:` rule. Leading `*.` matches both the root domain and all subdomains.
  static String _globToXrayRegexp(String glob) {
    final g = glob.trim().toLowerCase();
    final startsWithSubdomainWildcard = g.startsWith('*.');
    final body = startsWithSubdomainWildcard ? g.substring(2) : g;
    final buf = StringBuffer(startsWithSubdomainWildcard ? r'(?:^|\.)' : '^');
    for (var i = 0; i < body.length; i++) {
      final ch = body[i];
      if (ch == '*') {
        buf.write('.*');
      } else if (ch == '?') {
        buf.write('.');
      } else if (r'.+^${}()|[]'.contains(ch) || ch == r'\') {
        buf.write(r'\');
        buf.write(ch);
      } else {
        buf.write(ch);
      }
    }
    buf.write(r'$');
    return 'regexp:${buf.toString()}';
  }

  /// Compiles user whitelist/blocklist entries (including `*.domain.com` and `*` globs)
  /// into Xray routing rule maps for both Xray and SHARD engines.
  static List<Map<String, dynamic>> buildCustomXrayRules(
    List<String> entries,
    String outboundTag, {
    required bool android,
  }) {
    final domains = <String>[];
    final ips = <String>[];
    final ipLike = RegExp(r'^[0-9a-fA-F:.]+(/[0-9]+)?$');
    for (final raw in entries) {
      final e = raw.trim();
      if (e.isEmpty) continue;
      final lower = e.toLowerCase();
      if (lower == 'private' || lower == 'geoip:private') {
        for (final cidr in _privateCidrs) {
          if (!ips.contains(cidr)) ips.add(cidr);
        }
        continue;
      }
      if (lower == 'ir' || lower == '*.ir' || lower == '.ir') {
        if (!domains.contains(r'regexp:.*\.ir$')) domains.add(r'regexp:.*\.ir$');
        continue;
      }
      if (android && (lower.startsWith('geosite:') || lower.startsWith('geoip:'))) continue;
      if (lower.startsWith('ip:') || lower.startsWith('cidr:')) {
        final v = e.substring(e.indexOf(':') + 1).trim();
        if (v.isNotEmpty) ips.add(v);
      } else if (ipLike.hasMatch(e) && (e.contains('.') || e.contains(':'))) {
        ips.add(e);
      } else if (lower.startsWith('domain:') || lower.startsWith('suffix:')) {
        final v = e.substring(e.indexOf(':') + 1).trim().replaceFirst(RegExp(r'^\*\.?'), '').replaceFirst(RegExp(r'^\.+'), '');
        if (v.isNotEmpty) domains.add(v.contains('*') ? _globToXrayRegexp(v) : 'domain:$v');
      } else if (lower.startsWith('full:') || lower.startsWith('exact:')) {
        final v = e.substring(e.indexOf(':') + 1).trim().replaceFirst(RegExp(r'^\*\.?'), '').replaceFirst(RegExp(r'^\.+'), '');
        if (v.isNotEmpty) domains.add('full:$v');
      } else if (lower.startsWith('regexp:') || lower.startsWith('regex:')) {
        final v = e.substring(e.indexOf(':') + 1).trim();
        if (v.isNotEmpty) domains.add('regexp:$v');
      } else if (lower.startsWith('geosite:')) {
        domains.add(e);
      } else if (lower.startsWith('geoip:')) {
        ips.add(e);
      } else if (lower.startsWith('keyword:')) {
        final v = e.substring(e.indexOf(':') + 1).trim();
        if (v.isNotEmpty) domains.add(v);
      } else {
        // Bare domain or wildcard:
        //   *.example.com / .example.com / example.com -> domain:example.com (root + all subdomains)
        //   *.google.* / api-*.bank.ir / *shaparak*    -> regexp:...
        final stripped = e.replaceFirst(RegExp(r'^\*\.?'), '').replaceFirst(RegExp(r'^\.+'), '').replaceFirst(RegExp(r'\.+$'), '');
        if (stripped.isEmpty) continue;
        if (stripped.contains('*') || stripped.contains('?')) {
          domains.add(_globToXrayRegexp(e));
        } else {
          domains.add('domain:${stripped.toLowerCase()}');
        }
      }
    }
    return <Map<String, dynamic>>[
      if (domains.isNotEmpty) <String, dynamic>{'type': 'field', 'domain': domains, 'outboundTag': outboundTag},
      if (ips.isNotEmpty) <String, dynamic>{'type': 'field', 'ip': ips, 'outboundTag': outboundTag},
    ];
  }

  static String buildXrayConfig(XrayProfile profile, CoreSettings settings, {required bool android, int? apiPort}) {
    if (profile.protocol == XrayProtocol.raw && profile.rawJson.trim().isNotEmpty) {
      return profile.rawJson;
    }
    final bindHost = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    final inbounds = <Map<String, dynamic>>[
      <String, dynamic>{
        'tag': 'socks-in',
        'listen': bindHost,
        'port': settings.socksPort,
        'protocol': 'socks',
        'settings': <String, dynamic>{'auth': 'noauth', 'udp': true},
        'sniffing': <String, dynamic>{
          'enabled': settings.xraySniffing,
          'destOverride': <String>['http', 'tls', 'quic'],
          'routeOnly': true,
        },
      },
      if (settings.hasHttpProxyListener(android: android))
        <String, dynamic>{
          'tag': 'http-in',
          'listen': bindHost,
          'port': settings.httpPort,
          'protocol': 'http',
          'sniffing': <String, dynamic>{
            'enabled': settings.xraySniffing,
            'destOverride': <String>['http', 'tls', 'quic'],
            'routeOnly': true,
          },
        },
      if (apiPort != null && apiPort > 0)
        <String, dynamic>{
          'tag': 'api-in',
          'listen': '127.0.0.1',
          'port': apiPort,
          'protocol': 'dokodemo-door',
          'settings': <String, dynamic>{'address': '127.0.0.1'},
        },
    ];

    final outbounds = <Map<String, dynamic>>[
      _buildProxyOutbound(profile, settings),
      <String, dynamic>{'tag': 'direct', 'protocol': 'freedom', 'settings': <String, dynamic>{}},
      <String, dynamic>{'tag': 'block', 'protocol': 'blackhole', 'settings': <String, dynamic>{}},
      if (settings.xrayFragmentEnabled)
        <String, dynamic>{
          'tag': 'fragment-out',
          'protocol': 'freedom',
          'settings': <String, dynamic>{
            'fragment': <String, dynamic>{
              'packets': settings.xrayFragmentPackets,
              'length': settings.xrayFragmentLength,
              'interval': settings.xrayFragmentInterval,
            },
          },
        },
    ];

    final rules = <Map<String, dynamic>>[
      if (apiPort != null && apiPort > 0)
        <String, dynamic>{'type': 'field', 'inboundTag': <String>['api-in'], 'outboundTag': 'api'},
      if (settings.xrayBlockQuic)
        <String, dynamic>{'type': 'field', 'network': 'udp', 'port': '443', 'outboundTag': 'block'},
      if (settings.xrayBlockAds && !android)
        <String, dynamic>{'type': 'field', 'domain': <String>['geosite:category-ads-all'], 'outboundTag': 'block'},
      if (settings.routeIranDirect || settings.xrayIranDirect) ...<Map<String, dynamic>>[
        <String, dynamic>{'type': 'field', 'domain': <String>['regexp:.*\\.ir\$'], 'outboundTag': 'direct'},
        <String, dynamic>{
          'type': 'field',
          'ip': <String>[
            '10.0.0.0/8',
            '127.0.0.0/8',
            '169.254.0.0/16',
            '172.16.0.0/12',
            '192.168.0.0/16',
            '::1/128',
            'fc00::/7',
            'fe80::/10',
          ],
          'outboundTag': 'direct',
        },
      ],
      ...buildCustomXrayRules(settings.parsedRouteDirectEntries, 'direct', android: android),
      ...buildCustomXrayRules(settings.parsedRouteBlockEntries, 'block', android: android),
    ];

    final config = <String, dynamic>{
      'log': <String, dynamic>{'loglevel': settings.verbose ? 'debug' : 'warning', if (!settings.verbose) 'access': 'none'},
      if (apiPort != null && apiPort > 0) 'stats': <String, dynamic>{},
      if (apiPort != null && apiPort > 0)
        'api': <String, dynamic>{
          'tag': 'api',
          'services': <String>['StatsService'],
        },
      if (apiPort != null && apiPort > 0)
        'policy': <String, dynamic>{
          'system': <String, dynamic>{
            'statsInboundUplink': true,
            'statsInboundDownlink': true,
            'statsOutboundUplink': true,
            'statsOutboundDownlink': true,
          },
        },
      'dns': <String, dynamic>{
        'servers': <dynamic>['1.1.1.1', '8.8.8.8'],
        'queryStrategy': settings.xrayDomainStrategy,
      },
      'inbounds': inbounds,
      'outbounds': outbounds,
      'routing': <String, dynamic>{
        'domainStrategy': settings.xrayDomainStrategy == 'AsIs' ? 'AsIs' : 'IPIfNonMatch',
        'rules': rules,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(config);
  }

  static Map<String, dynamic> _buildProxyOutbound(XrayProfile p, CoreSettings s) {
    final Map<String, dynamic> protoSettings;
    switch (p.protocol) {
      case XrayProtocol.vless:
        protoSettings = <String, dynamic>{
          'vnext': <Map<String, dynamic>>[
            <String, dynamic>{
              'address': p.host,
              'port': p.port,
              'users': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': p.credential,
                  'encryption': p.encryption.isEmpty ? 'none' : p.encryption,
                  if (p.flow.isNotEmpty) 'flow': p.flow,
                },
              ],
            },
          ],
        };
      case XrayProtocol.vmess:
        protoSettings = <String, dynamic>{
          'vnext': <Map<String, dynamic>>[
            <String, dynamic>{
              'address': p.host,
              'port': p.port,
              'users': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': p.credential,
                  'alterId': p.alterId,
                  'security': p.encryption.isEmpty ? 'auto' : p.encryption,
                },
              ],
            },
          ],
        };
      case XrayProtocol.trojan:
        protoSettings = <String, dynamic>{
          'servers': <Map<String, dynamic>>[
            <String, dynamic>{'address': p.host, 'port': p.port, 'password': p.credential},
          ],
        };
      case XrayProtocol.shadowsocks:
        protoSettings = <String, dynamic>{
          'servers': <Map<String, dynamic>>[
            <String, dynamic>{
              'address': p.host,
              'port': p.port,
              'method': p.ssMethod,
              'password': p.credential,
            },
          ],
        };
      case XrayProtocol.socks:
      case XrayProtocol.http:
        protoSettings = <String, dynamic>{
          'servers': <Map<String, dynamic>>[
            <String, dynamic>{'address': p.host, 'port': p.port},
          ],
        };
      case XrayProtocol.wireguard:
        protoSettings = <String, dynamic>{
          'secretKey': p.credential,
          'address': <String>['172.16.0.2/32'],
          'peers': <Map<String, dynamic>>[
            <String, dynamic>{
              'endpoint': '${p.host}:${p.port}',
              if (p.realityPublicKey.isNotEmpty) 'publicKey': p.realityPublicKey,
            },
          ],
          'mtu': s.xrayTunMtu,
        };
      case XrayProtocol.raw:
        protoSettings = <String, dynamic>{};
    }

    final stream = <String, dynamic>{
      'network': p.network.isEmpty ? 'tcp' : p.network,
      'security': p.security.isEmpty ? 'none' : p.security,
    };

    if (p.security == 'tls') {
      stream['tlsSettings'] = <String, dynamic>{
        'serverName': p.sni.isNotEmpty ? p.sni : p.host,
        'allowInsecure': p.allowInsecure || s.xrayAllowInsecure,
        if (p.fingerprint.isNotEmpty) 'fingerprint': p.fingerprint,
        if (p.alpn.isNotEmpty)
          'alpn': p.alpn.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      };
    } else if (p.security == 'reality') {
      stream['realitySettings'] = <String, dynamic>{
        'serverName': p.sni.isNotEmpty ? p.sni : p.host,
        'fingerprint': p.fingerprint.isNotEmpty ? p.fingerprint : 'chrome',
        'publicKey': p.realityPublicKey,
        'shortId': p.realityShortId,
        'spiderX': p.realitySpiderX,
      };
    }

    switch (p.network) {
      case 'ws':
        stream['wsSettings'] = <String, dynamic>{
          'path': p.path.isEmpty ? '/' : p.path,
          if (p.headerHost.isNotEmpty) 'host': p.headerHost,
        };
      case 'grpc':
        stream['grpcSettings'] = <String, dynamic>{
          'serviceName': p.serviceName,
          if (p.authority.isNotEmpty) 'authority': p.authority,
        };
      case 'xhttp' || 'splithttp':
        stream['xhttpSettings'] = <String, dynamic>{
          'path': p.path.isEmpty ? '/' : p.path,
          if (p.headerHost.isNotEmpty) 'host': p.headerHost,
          if (p.xhttpMode.isNotEmpty) 'mode': p.xhttpMode,
        };
      case 'httpupgrade':
        stream['httpupgradeSettings'] = <String, dynamic>{
          'path': p.path.isEmpty ? '/' : p.path,
          if (p.headerHost.isNotEmpty) 'host': p.headerHost,
        };
      case 'h2' || 'http':
        stream['httpSettings'] = <String, dynamic>{
          'path': p.path.isEmpty ? '/' : p.path,
          if (p.headerHost.isNotEmpty) 'host': <String>[p.headerHost],
        };
      case 'kcp':
        stream['kcpSettings'] = <String, dynamic>{
          'mtu': 1350,
          'tti': 20,
          'uplinkCapacity': 5,
          'downlinkCapacity': 20,
          'congestion': false,
          if (p.headerType.isNotEmpty) 'header': <String, dynamic>{'type': p.headerType},
        };
      case 'quic':
        stream['quicSettings'] = <String, dynamic>{
          'security': 'none',
          if (p.headerType.isNotEmpty) 'header': <String, dynamic>{'type': p.headerType},
        };
    }

    final sockopt = <String, dynamic>{
      if (s.xrayTcpFastOpen) 'tcpFastOpen': true,
      if (s.xrayFragmentEnabled) 'dialerProxy': 'fragment-out',
    };
    if (sockopt.isNotEmpty) stream['sockopt'] = sockopt;

    return <String, dynamic>{
      'tag': 'proxy',
      'protocol': p.protocol.wire,
      'settings': protoSettings,
      'streamSettings': stream,
      if (s.xrayMuxEnabled && p.flow.isEmpty)
        'mux': <String, dynamic>{'enabled': true, 'concurrency': s.xrayMuxConcurrency},
    };
  }

  static const MethodChannel _androidCoreChannel = MethodChannel('com.oryvex.oryvexcore/core');

  static Future<String?> _findXrayBinaryAsync() async {
    if (Platform.isAndroid) {
      try {
        final nativeDir = await _androidCoreChannel.invokeMethod<String>('nativeLibDir');
        if (nativeDir != null && nativeDir.isNotEmpty) {
          final so = '$nativeDir/libxray.so';
          if (File(so).existsSync()) return so;
        }
      } catch (_) {}
    }
    return _findXrayBinary();
  }

  static String? _findXrayBinary() {
    try {
      if (Platform.isWindows) {
        final exeDir = File(Platform.resolvedExecutable).parent.path;
        final candidates = <String>[
          '$exeDir\\core\\xray.exe',
          '$exeDir\\xray.exe',
          '${Directory.current.path}\\core\\xray.exe',
        ];
        for (final c in candidates) {
          if (File(c).existsSync()) return c;
        }
        return null;
      }
      if (Platform.isAndroid) {
        // Resolve nativeLibraryDir from /proc/self/maps where Android extracts libxray.so.
        try {
          final maps = File('/proc/self/maps').readAsStringSync();
          for (final line in maps.split('\n')) {
            final idx = line.indexOf('/lib/');
            if (idx == -1 || !line.contains('com.oryvex.oryvexcore')) continue;
            final start = line.indexOf('/');
            if (start == -1) continue;
            final path = line.substring(start).trim();
            final dir = File(path).parent.path;
            final candidate = '$dir/libxray.so';
            if (File(candidate).existsSync()) return candidate;
          }
        } catch (_) {}
        return null;
      }
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      for (final c in <String>['$exeDir/core/xray', '$exeDir/xray']) {
        if (File(c).existsSync()) return c;
      }
    } catch (_) {}
    return null;
  }

  /// Builds a lightweight, isolated Xray config for v2rayN-style real-delay testing.
  /// Each `(port, profile)` pair gets its own ephemeral `http` inbound routed 1:1 to its
  /// proxy outbound — zero port 1820 conflicts, zero `geosite.dat` overhead, zero blocked local DoH.
  static String buildXrayTestConfig(
    List<(int, XrayProfile)> entries,
    CoreSettings settings,
  ) {
    final inbounds = <Map<String, dynamic>>[];
    final outbounds = <Map<String, dynamic>>[];
    final rules = <Map<String, dynamic>>[];
    var anyReality = false;

    for (var i = 0; i < entries.length; i++) {
      final (port, profile) = entries[i];
      final inTag = 'http$port';
      final outTag = 'proxy$port';
      // Xray-core native HTTP/HTTPS CONNECT proxy inbound (required by Xray-core v25+).
      inbounds.add(<String, dynamic>{
        'tag': inTag,
        'listen': '127.0.0.1',
        'port': port,
        'protocol': 'http',
      });
      final outbound = _buildProxyOutbound(profile, settings);
      outbound['tag'] = outTag;
      if (profile.security.toLowerCase() == 'reality') {
        anyReality = true;
      }
      outbounds.add(outbound);
      rules.add(<String, dynamic>{
        'type': 'field',
        'inboundTag': <String>[inTag],
        'outboundTag': outTag,
      });
    }

    if (settings.xrayFragmentEnabled) {
      // v2rayN/v2rayNG fix: `tlshello` breaks VLESS+REALITY on Xray-core; use `1-3` when REALITY is present.
      final rawPackets = settings.xrayFragmentPackets.trim();
      final effectivePackets = (anyReality && (rawPackets.isEmpty || rawPackets == 'tlshello'))
          ? '1-3'
          : (rawPackets.isEmpty ? 'tlshello' : rawPackets);
      outbounds.add(<String, dynamic>{
        'tag': 'fragment-out',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          'fragment': <String, dynamic>{
            'packets': effectivePackets,
            'length': settings.xrayFragmentLength,
            'interval': settings.xrayFragmentInterval,
          },
        },
      });
    }

    outbounds.add(<String, dynamic>{'tag': 'direct', 'protocol': 'freedom', 'settings': <String, dynamic>{}});
    final config = <String, dynamic>{
      'log': <String, dynamic>{'loglevel': 'none'},
      'dns': <String, dynamic>{
        'servers': <String>['1.1.1.1', '8.8.8.8'],
      },
      'inbounds': inbounds,
      'outbounds': outbounds,
      'routing': <String, dynamic>{
        'domainStrategy': 'AsIs',
        'rules': rules,
      },
    };
    return jsonEncode(config);
  }

  static Map<String, String> _cleanXrayEnv(String assetDir) => <String, String>{
        'XRAY_LOCATION_ASSET': assetDir,
        'HTTP_PROXY': '',
        'HTTPS_PROXY': '',
        'ALL_PROXY': '',
        'http_proxy': '',
        'https_proxy': '',
        'all_proxy': '',
        'NO_PROXY': '*',
        'no_proxy': '*',
      };

  /// Reserves [count] free ephemeral loopback ports for real-delay or speedtest runs.
  static Future<List<int>> _reserveFreePorts(int count) async {
    final sockets = <ServerSocket>[];
    final ports = <int>[];
    try {
      for (var i = 0; i < count; i++) {
        final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        sockets.add(s);
        ports.add(s.port);
      }
    } finally {
      for (final s in sockets) {
        try {
          await s.close();
        } catch (_) {}
      }
    }
    return ports;
  }

  /// v2rayN-exact 2-shot Real Ping through local mixed HTTP/SOCKS5 proxy on `127.0.0.1:[proxyPort]`.
  /// Sends 2 consecutive HTTP GET requests spaced 100ms apart and returns the minimum positive RTT
  /// (minimizing cold-connection/TLS-handshake skew). Falls back to secondary generate_204 URL if needed.
  static Future<int?> _mixedRealPingProbe({
    required int proxyPort,
    required List<Uri> targetUris,
    required Duration timeout,
    XrayTestCancelToken? cancelToken,
  }) async {
    for (final targetUri in targetUris) {
      if (cancelToken?.isCancelled ?? false) return null;
      final client = HttpClient()
        ..connectionTimeout = timeout
        ..idleTimeout = const Duration(seconds: 6)
        ..maxConnectionsPerHost = 1
        ..autoUncompress = false
        ..findProxy = (_) => 'PROXY 127.0.0.1:$proxyPort';
      client.badCertificateCallback = (_, __, ___) => true;
      cancelToken?.attachClient(client);
      try {
        int? bestMs;
        for (var pass = 0; pass < 2; pass++) {
          if (cancelToken?.isCancelled ?? false) return null;
          final sw = Stopwatch()..start();
          try {
            final req = await client.getUrl(targetUri).timeout(timeout);
            req.persistentConnection = true;
            req.followRedirects = false;
            req.headers.set(HttpHeaders.acceptHeader, '*/*');
            req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN/2.0');
            final res = await req.close().timeout(timeout);
            sw.stop();
            final ok = res.statusCode >= 200 && res.statusCode < 400;
            try {
              await res.drain<void>().timeout(const Duration(seconds: 2));
            } catch (_) {}
            if (ok) {
              final ms = sw.elapsedMilliseconds.clamp(1, 9999);
              if (bestMs == null || ms < bestMs) bestMs = ms;
              if (pass == 0 && !(cancelToken?.isCancelled ?? false)) {
                await Future<void>.delayed(const Duration(milliseconds: 100));
              }
            } else {
              break;
            }
          } catch (_) {
            sw.stop();
            if (pass == 0) break;
          }
        }
        if (bestMs != null) return bestMs;
      } finally {
        cancelToken?.detachClient(client);
        try {
          client.close(force: true);
        } catch (_) {}
      }
    }
    return null;
  }

  /// v2rayN-exact streaming download speed measurement (in MB/s, peak instantaneous throughput)
  /// through local mixed HTTP/SOCKS5 proxy on `127.0.0.1:[proxyPort]`. Discards bytes in memory
  /// (never writes to disk), supports up to 2 retries and live 1s progress updates.
  static Future<double> _mixedSpeedDownload({
    required int proxyPort,
    required List<Uri> downloadUris,
    required Duration timeout,
    XrayTestCancelToken? cancelToken,
    void Function(double mbps)? onProgress,
  }) async {
    double bestMbps = 0.0;
    for (final uri in downloadUris) {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (cancelToken?.isCancelled ?? false) return bestMbps;
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 5)
          ..idleTimeout = const Duration(seconds: 5)
          ..autoUncompress = false
          ..findProxy = (_) => 'PROXY 127.0.0.1:$proxyPort';
        cancelToken?.attachClient(client);
        try {
          final req = await client.getUrl(uri).timeout(const Duration(seconds: 5));
          req.headers.set(HttpHeaders.userAgentHeader, 'OryvexVPN/2.0');
          req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
          final res = await req.close().timeout(const Duration(seconds: 5));
          if (res.statusCode < 200 || res.statusCode >= 400) {
            try {
              await res.drain<void>().timeout(const Duration(seconds: 1));
            } catch (_) {}
            continue;
          }
          final totalSw = Stopwatch()..start();
          final windowSw = Stopwatch()..start();
          var totalBytes = 0;
          var windowBytes = 0;
          var lastReportMs = 0;

          final subCompleter = Completer<void>();
          late StreamSubscription<List<int>> sub;
          final timer = Timer(timeout, () {
            if (!subCompleter.isCompleted) {
              unawaited(sub.cancel().catchError((_) {}));
              subCompleter.complete();
            }
          });

          sub = res.listen(
            (chunk) {
              if (cancelToken?.isCancelled ?? false) {
                if (!subCompleter.isCompleted) {
                  unawaited(sub.cancel().catchError((_) {}));
                  subCompleter.complete();
                }
                return;
              }
              totalBytes += chunk.length;
              windowBytes += chunk.length;
              final elapsedWindow = windowSw.elapsedMilliseconds;
              if (elapsedWindow >= 1000) {
                final mbps = (windowBytes / (elapsedWindow / 1000.0)) / 1000000.0;
                if (mbps > bestMbps) bestMbps = mbps;
                windowBytes = 0;
                windowSw
                  ..reset()
                  ..start();
                final nowMs = totalSw.elapsedMilliseconds;
                if (nowMs - lastReportMs >= 950) {
                  lastReportMs = nowMs;
                  onProgress?.call(double.parse(bestMbps.toStringAsFixed(1)));
                }
              }
            },
            onDone: () {
              if (!subCompleter.isCompleted) subCompleter.complete();
            },
            onError: (_) {
              if (!subCompleter.isCompleted) subCompleter.complete();
            },
            cancelOnError: true,
          );

          await subCompleter.future;
          timer.cancel();
          totalSw.stop();
          if (totalBytes > 0 && totalSw.elapsedMilliseconds > 0) {
            final avgMbps = (totalBytes / (totalSw.elapsedMilliseconds / 1000.0)) / 1000000.0;
            if (avgMbps > bestMbps) bestMbps = avgMbps;
          }
          if (bestMbps > 0) {
            return double.parse(bestMbps.toStringAsFixed(1));
          }
        } catch (_) {
          if (bestMbps > 0) return double.parse(bestMbps.toStringAsFixed(1));
        } finally {
          cancelToken?.detachClient(client);
          try {
            client.close(force: true);
          } catch (_) {}
        }
      }
    }
    return double.parse(bestMbps.toStringAsFixed(1));
  }

  static List<Uri> _resolvePingUris(CoreSettings settings, String? overrideUrl) {
    final raw = (overrideUrl ?? settings.xrayPingUrl).trim();
    final list = <Uri>[];
    void addIfValid(String u) {
      final parsed = Uri.tryParse(u.trim());
      if (parsed != null && parsed.host.isNotEmpty && !list.any((e) => e.toString() == parsed.toString())) {
        list.add(parsed);
      }
    }
    if (raw.isNotEmpty) addIfValid(raw);
    addIfValid('http://cp.cloudflare.com/generate_204');
    addIfValid('http://www.gstatic.com/generate_204');
    addIfValid('https://www.gstatic.com/generate_204');
    addIfValid('https://cp.cloudflare.com/generate_204');
    return list;
  }

  static List<Uri> _resolveSpeedtestUris(CoreSettings settings) {
    final list = <Uri>[];
    void addIfValid(String u) {
      final parsed = Uri.tryParse(u.trim());
      if (parsed != null && parsed.host.isNotEmpty && !list.any((e) => e.toString() == parsed.toString())) {
        list.add(parsed);
      }
    }
    if (settings.xraySpeedtestUrl.trim().isNotEmpty) addIfValid(settings.xraySpeedtestUrl);
    addIfValid('https://speed.cloudflare.com/__down?bytes=15000000');
    addIfValid('https://cachefly.cachefly.net/10mb.test');
    return list;
  }

  /// Tests a batch of [profiles] using the v2rayN multi-inbound/multi-outbound engine with:
  /// - 1000ms startup warm-up, clean proxy env, 2-shot Real Ping
  /// - Automatic batch halving & individual 1-by-1 fallback if any malformed config crashes Xray
  /// - Optional [sequential] (1-by-1 ordered) probing & instant [cancelToken] cancellation.
  static Future<Map<String, int?>> realPingBatch(
    List<XrayProfile> profiles,
    CoreSettings settings, {
    String? testUrl,
    Duration? timeout,
    bool sequential = false,
    int maxConcurrency = 6,
    XrayTestCancelToken? cancelToken,
    void Function(String profileId, int? ms)? onResult,
  }) async {
    final results = <String, int?>{};
    if (profiles.isEmpty || (cancelToken?.isCancelled ?? false)) return results;

    final effectiveTimeout = timeout ?? Duration(milliseconds: settings.xrayPingTimeoutMs.clamp(3000, 12000));
    final pingUris = _resolvePingUris(settings, testUrl);
    final bin = await _findXrayBinaryAsync();

    if (bin == null || pingUris.isEmpty) {
      for (final p in profiles) {
        if (cancelToken?.isCancelled ?? false) break;
        final ms = await pingProfile(p, timeout: effectiveTimeout);
        results[p.id] = ms;
        onResult?.call(p.id, ms);
      }
      return results;
    }

    final valid = <XrayProfile>[];
    for (final p in profiles) {
      if (cancelToken?.isCancelled ?? false) break;
      if (p.protocol == XrayProtocol.raw) {
        final ms = await pingProfile(p, timeout: effectiveTimeout);
        results[p.id] = ms;
        onResult?.call(p.id, ms);
      } else if (p.port <= 0 || p.host.trim().isEmpty) {
        results[p.id] = null;
        onResult?.call(p.id, null);
      } else {
        valid.add(p);
      }
    }
    if (valid.isEmpty || (cancelToken?.isCancelled ?? false)) return results;

    Future<bool> runSingleBatch(List<XrayProfile> batch) async {
      if (batch.isEmpty || (cancelToken?.isCancelled ?? false)) return true;
      List<int> ports;
      try {
        ports = await _reserveFreePorts(batch.length);
      } catch (_) {
        return false;
      }
      final pairs = <(int, XrayProfile)>[
        for (var i = 0; i < batch.length; i++) (ports[i], batch[i]),
      ];
      final cfgJson = buildXrayTestConfig(pairs, settings);
      final cfgFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}ox_xbatch_${ports.first}_${DateTime.now().microsecondsSinceEpoch}.json',
      );
      Process? proc;
      try {
        await cfgFile.writeAsString(cfgJson, flush: true);
        if (cancelToken?.isCancelled ?? false) return true;
        final assetDir = File(bin).parent.path;
        proc = await Process.start(
          bin,
          <String>['run', '-c', cfgFile.path],
          environment: _cleanXrayEnv(assetDir),
        );
        cancelToken?.attachProcess(proc);
        var procExited = false;
        unawaited(proc.exitCode.then((_) => procExited = true).catchError((_) => procExited = true));
        unawaited(proc.stdout.drain<void>().catchError((_) {}));
        unawaited(proc.stderr.drain<void>().catchError((_) {}));

        // Wait up to 2.5s for first HTTP inbound to open, breaking immediately if xray exits.
        final readyDeadline = DateTime.now().add(const Duration(milliseconds: 4500));
        var ready = false;
        while (DateTime.now().isBefore(readyDeadline) && !procExited && !(cancelToken?.isCancelled ?? false)) {
          try {
            final probe = await Socket.connect(
              InternetAddress.loopbackIPv4,
              ports.first,
              timeout: const Duration(milliseconds: 220),
            );
            probe.destroy();
            ready = true;
            break;
          } catch (_) {
            await Future<void>.delayed(const Duration(milliseconds: 80));
          }
        }
        if (cancelToken?.isCancelled ?? false) return true;
        if (!ready) return false;
        if (pairs.length > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
        if (cancelToken?.isCancelled ?? false) return true;

        var nextIdx = 0;
        final workers = sequential ? 1 : math.min(maxConcurrency.clamp(1, 8), pairs.length);
        await Future.wait(List<Future<void>>.generate(workers, (_) async {
          while (!(cancelToken?.isCancelled ?? false)) {
            final idx = nextIdx++;
            if (idx >= pairs.length) break;
            final (port, profile) = pairs[idx];
            final ms = await _mixedRealPingProbe(
              proxyPort: port,
              targetUris: pingUris,
              timeout: effectiveTimeout,
              cancelToken: cancelToken,
            );
            if (cancelToken?.isCancelled ?? false) break;
            results[profile.id] = ms;
            onResult?.call(profile.id, ms);
          }
        }));
        return true;
      } catch (_) {
        return false;
      } finally {
        if (proc != null) {
          cancelToken?.detachProcess(proc);
          try {
            proc.kill();
          } catch (_) {}
        }
        try {
          if (await cfgFile.exists()) await cfgFile.delete();
        } catch (_) {}
      }
    }

    // v2rayN Batch Failure Halving & Individual Fallback:
    // If a batch crashes Xray on startup (e.g. one malformed config), halve batch size recursively
    // until individual 1-by-1 isolation so healthy servers are never marked Fail.
    Future<void> runWithFallback(List<XrayProfile> list, int pageSize) async {
      if (list.isEmpty || (cancelToken?.isCancelled ?? false)) return;
      final failedBatches = <XrayProfile>[];
      for (var i = 0; i < list.length; i += pageSize) {
        if (cancelToken?.isCancelled ?? false) return;
        final chunk = list.sublist(i, math.min(i + pageSize, list.length));
        final started = await runSingleBatch(chunk);
        if (!started && !(cancelToken?.isCancelled ?? false)) {
          failedBatches.addAll(chunk);
        }
        if (i + pageSize < list.length && !(cancelToken?.isCancelled ?? false)) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }
      if (failedBatches.isEmpty || (cancelToken?.isCancelled ?? false)) return;
      if (pageSize <= 1) {
        for (final p in failedBatches) {
          if (cancelToken?.isCancelled ?? false) break;
          final tcpMs = await pingProfile(p, timeout: effectiveTimeout);
          results[p.id] = tcpMs;
          onResult?.call(p.id, tcpMs);
        }
        return;
      }
      final nextSize = pageSize <= 4 ? 1 : (pageSize ~/ 2);
      await runWithFallback(failedBatches, nextSize);
    }

    final configuredPage = settings.xraySpeedtestPageSize.clamp(8, 500);
    final initialPageSize = math.min(valid.length, configuredPage);
    await runWithFallback(valid, math.max(1, initialPageSize));
    return results;
  }

  /// v2rayN-style Speedtest (`concurrency = 1`) and Mixedtest (`concurrency = mixedConcurrency`):
  /// Stage 1: Real Ping; if alive (`> 0 ms`), Stage 2: Streaming Download Speedtest (`MB/s`).
  /// Supports instant cancellation via [cancelToken].
  static Future<void> speedTestProfiles(
    List<XrayProfile> profiles,
    CoreSettings settings, {
    bool mixed = false,
    int mixedConcurrency = 4,
    Duration? pingTimeout,
    Duration? downloadTimeout,
    XrayTestCancelToken? cancelToken,
    void Function(String profileId, int? ms)? onPing,
    void Function(String profileId, double mbps)? onSpeed,
  }) async {
    if (profiles.isEmpty || (cancelToken?.isCancelled ?? false)) return;
    final bin = await _findXrayBinaryAsync();
    if (bin == null) {
      for (final p in profiles) {
        if (cancelToken?.isCancelled ?? false) break;
        final ms = await pingProfile(p);
        onPing?.call(p.id, ms);
        onSpeed?.call(p.id, 0.0);
      }
      return;
    }

    final pTimeout = pingTimeout ?? Duration(milliseconds: settings.xrayPingTimeoutMs.clamp(3000, 10000));
    final dTimeout = downloadTimeout ?? Duration(seconds: settings.xraySpeedtestTimeoutSecs.clamp(4, 30));
    final pingUris = _resolvePingUris(settings, null);
    final downloadUris = _resolveSpeedtestUris(settings);
    final concurrency = mixed ? (mixedConcurrency > 0 ? mixedConcurrency : settings.xrayMixedConcurrency).clamp(2, 6) : 1;

    var nextIdx = 0;
    await Future.wait(List<Future<void>>.generate(math.min(concurrency, profiles.length), (_) async {
      while (!(cancelToken?.isCancelled ?? false)) {
        final idx = nextIdx++;
        if (idx >= profiles.length) break;
        final profile = profiles[idx];
        if (profile.protocol == XrayProtocol.raw || profile.port <= 0 || profile.host.trim().isEmpty) {
          onPing?.call(profile.id, null);
          onSpeed?.call(profile.id, 0.0);
          continue;
        }
        List<int> ports;
        try {
          ports = await _reserveFreePorts(1);
        } catch (_) {
          onPing?.call(profile.id, null);
          onSpeed?.call(profile.id, 0.0);
          continue;
        }
        final port = ports.first;
        final cfgJson = buildXrayTestConfig(<(int, XrayProfile)>[(port, profile)], settings);
        final cfgFile = File(
          '${Directory.systemTemp.path}${Platform.pathSeparator}ox_xspeed_${port}_${DateTime.now().microsecondsSinceEpoch}.json',
        );
        Process? proc;
        try {
          await cfgFile.writeAsString(cfgJson, flush: true);
          if (cancelToken?.isCancelled ?? false) break;
          final assetDir = File(bin).parent.path;
          proc = await Process.start(
            bin,
            <String>['run', '-c', cfgFile.path],
            environment: _cleanXrayEnv(assetDir),
          );
          cancelToken?.attachProcess(proc);
          var procExited = false;
          unawaited(proc.exitCode.then((_) => procExited = true).catchError((_) => procExited = true));
          unawaited(proc.stdout.drain<void>().catchError((_) {}));
          unawaited(proc.stderr.drain<void>().catchError((_) {}));

          final deadline = DateTime.now().add(const Duration(milliseconds: 3000));
          var ready = false;
          while (DateTime.now().isBefore(deadline) && !procExited && !(cancelToken?.isCancelled ?? false)) {
            try {
              final s = await Socket.connect(
                InternetAddress.loopbackIPv4,
                port,
                timeout: const Duration(milliseconds: 200),
              );
              s.destroy();
              ready = true;
              break;
            } catch (_) {
              await Future<void>.delayed(const Duration(milliseconds: 70));
            }
          }
          if (cancelToken?.isCancelled ?? false) break;
          if (!ready) {
            final tcpMs = await pingProfile(profile, timeout: pTimeout);
            onPing?.call(profile.id, tcpMs);
            onSpeed?.call(profile.id, 0.0);
            continue;
          }

          // Stage 1: Real Ping
          final ms = await _mixedRealPingProbe(
            proxyPort: port,
            targetUris: pingUris,
            timeout: pTimeout,
            cancelToken: cancelToken,
          );
          if (cancelToken?.isCancelled ?? false) break;
          onPing?.call(profile.id, ms);

          // Stage 2: Streaming Download Speedtest (skip if Real Ping failed)
          if (ms == null || ms <= 0) {
            onSpeed?.call(profile.id, 0.0);
            continue;
          }
          final mbps = await _mixedSpeedDownload(
            proxyPort: port,
            downloadUris: downloadUris,
            timeout: dTimeout,
            cancelToken: cancelToken,
            onProgress: (liveMbps) {
              if (!(cancelToken?.isCancelled ?? false)) {
                onSpeed?.call(profile.id, liveMbps);
              }
            },
          );
          if (!(cancelToken?.isCancelled ?? false)) {
            onSpeed?.call(profile.id, mbps);
          }
        } catch (_) {
          if (!(cancelToken?.isCancelled ?? false)) {
            onPing?.call(profile.id, null);
            onSpeed?.call(profile.id, 0.0);
          }
        } finally {
          if (proc != null) {
            cancelToken?.detachProcess(proc);
            try {
              proc.kill();
            } catch (_) {}
          }
          try {
            if (await cfgFile.exists()) await cfgFile.delete();
          } catch (_) {}
        }
      }
    }));
  }

  /// Measures real end-to-end HTTP delay through [profile] using a temporary Xray core
  /// instance connected to [testUrl] (default `https://www.google.com/generate_204`).
  /// Falls back to TCP ping when the Xray binary is unavailable (e.g. in unit tests).
  static Future<int?> realPingProfile(
    XrayProfile profile,
    CoreSettings settings, {
    String? testUrl,
    Duration? timeout,
    XrayTestCancelToken? cancelToken,
  }) async {
    final effectiveTimeout = timeout ?? Duration(milliseconds: settings.xrayPingTimeoutMs.clamp(3000, 12000));
    if (profile.protocol != XrayProtocol.raw) {
      final res = await realPingBatch(
        <XrayProfile>[profile],
        settings,
        testUrl: testUrl,
        timeout: effectiveTimeout,
        sequential: true,
        cancelToken: cancelToken,
      );
      return res[profile.id];
    }
    return pingProfile(profile, timeout: effectiveTimeout);
  }
}
