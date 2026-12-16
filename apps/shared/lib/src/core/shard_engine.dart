import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import 'https_client.dart';
import 'network_config_service.dart';
import 'repo_fetch.dart';
import 'settings.dart';
import 'xray_engine.dart';

/// A parsed SHARD VLESS/Trojan node from the mirrored SHARD pool.
class ShardNode {
  const ShardNode({
    required this.protocol,
    required this.credential,
    required this.address,
    required this.port,
    required this.network,
    required this.security,
    required this.path,
    required this.host,
    required this.serverName,
    this.fingerprint = '',
    this.cipherSuites = '',
    this.finalMask = '',
    this.alpn = '',
    this.label = '',
    this.encryption = 'none',
    this.flow = '',
    this.headerType = '',
    this.xhttpMode = '',
    this.extra = '',
    this.serviceName = '',
    this.authority = '',
    this.echConfigList = '',
    this.echOutbound = '',
    this.allowInsecure = false,
    this.verifyPeerCertByName = '',
    this.pinnedPeerCertSha256 = '',
    this.realityPublicKey = '',
    this.realityShortId = '',
    this.realitySpiderX = '',
    this.realityMldsa65Verify = '',
  });

  final String protocol;
  final String credential;
  final String address;
  final int port;
  final String network;
  final String security;
  final String path;
  final String host;
  final String serverName;
  final String fingerprint;
  final String cipherSuites;
  final String finalMask;
  final String alpn;
  final String label;
  final String encryption;
  final String flow;
  final String headerType;
  final String xhttpMode;
  final String extra;
  final String serviceName;
  final String authority;
  final String echConfigList;
  final String echOutbound;
  final bool allowInsecure;
  final String verifyPeerCertByName;
  final String pinnedPeerCertSha256;
  final String realityPublicKey;
  final String realityShortId;
  final String realitySpiderX;
  final String realityMldsa65Verify;

  String get key =>
      '$protocol|$credential|$address|$port|$network|$security|$path|$host|$echConfigList|$echOutbound|$flow|$encryption';

  String get identityKey => '$protocol|$credential|$host|$path|$port';

  String get displayName => '$address:$port';

  ShardNode withAddress(String newAddress) => ShardNode(
        protocol: protocol,
        credential: credential,
        address: newAddress,
        port: port,
        network: network,
        security: security,
        path: path,
        host: host,
        serverName: serverName,
        fingerprint: fingerprint,
        cipherSuites: cipherSuites,
        finalMask: finalMask,
        alpn: alpn,
        label: label,
        encryption: encryption,
        flow: flow,
        headerType: headerType,
        xhttpMode: xhttpMode,
        extra: extra,
        serviceName: serviceName,
        authority: authority,
        echConfigList: echConfigList,
        echOutbound: echOutbound,
        allowInsecure: allowInsecure,
        verifyPeerCertByName: verifyPeerCertByName,
        pinnedPeerCertSha256: pinnedPeerCertSha256,
        realityPublicKey: realityPublicKey,
        realityShortId: realityShortId,
        realitySpiderX: realitySpiderX,
        realityMldsa65Verify: realityMldsa65Verify,
      );
}

/// Summary of the cached / mirrored SHARD pool.
class ShardPoolInfo {
  const ShardPoolInfo({
    required this.nodeCount,
    required this.edgeCount,
    required this.pathCount,
    this.lastUpdatedUtc,
    this.synced = false,
  });

  final int nodeCount;
  final int edgeCount;
  final int pathCount;
  final DateTime? lastUpdatedUtc;
  final bool synced;
}

/// Result of racing SHARD candidates.
class ShardRaceResult {
  const ShardRaceResult(this.node, this.rttMs);
  final ShardNode node;
  final int rttMs;
}

/// SHARD engine: mirror-synced VLESS/Trojan pool + Cloudflare edge expansion +
/// 24-way parallel Xray SOCKS5 race + Smart Split (Direct Iran + TLS Fragment + Proxy Blocked).
class ShardEngine {
  ShardEngine._();

  static const int raceWidth = 24;
  static const int maxRaceSlices = 3;
  static const Duration probeTimeout = Duration(milliseconds: 3000);
  static const Duration raceBudget = Duration(milliseconds: 4500);
  static const Duration winnerGraceWindow = Duration(milliseconds: 350);

  static const List<(String, int, String)> probeTargets = <(String, int, String)>[
    ('cp.cloudflare.com', 80, '/generate_204'),
    ('www.gstatic.com', 80, '/generate_204'),
    ('captive.apple.com', 80, '/hotspot-detect.html'),
  ];

  static const List<String> defaultEdges = <String>[
    '104.16.132.229',
    '104.16.133.229',
    '104.16.51.111',
    '104.16.53.111',
    '104.17.147.22',
    '104.17.148.22',
    '104.17.24.14',
    '104.17.25.14',
    '104.18.2.161',
    '104.18.3.161',
    '104.18.32.7',
    '104.18.33.7',
    '104.19.192.29',
    '104.19.193.29',
    '104.20.16.1',
    '104.20.48.1',
    '104.21.70.21',
    '104.21.33.59',
    '104.21.16.1',
    '104.21.48.1',
    '104.22.10.1',
    '104.24.10.1',
    '104.25.10.1',
    '104.26.10.228',
    '104.26.11.228',
    '104.27.192.1',
    '172.64.155.209',
    '172.64.146.1',
    '172.64.150.1',
    '172.64.32.1',
    '172.65.32.1',
    '172.66.40.1',
    '172.67.141.182',
    '172.67.217.240',
    '172.67.160.1',
    '172.67.182.1',
    '172.67.200.1',
    '188.114.96.1',
    '188.114.96.3',
    '188.114.97.0',
    '188.114.97.6',
    '188.114.98.1',
    '188.114.98.7',
    '188.114.99.1',
    '188.114.99.7',
    '162.159.192.1',
    '162.159.195.1',
    '141.101.120.15',
    '198.41.192.7',
    '108.162.198.1',
  ];

  static const Set<int> cdnPorts = <int>{
    80, 8080, 8880, 2052, 2082, 2086, 2095,
    443, 2053, 2083, 2087, 2096, 8443,
  };

  static int _rotationOffset = 0;
  static const Duration failedCooldown = Duration(minutes: 15);
  static final Map<String, DateTime> _failedKeys = <String, DateTime>{};
  static final List<ShardNode> _recentWinners = <ShardNode>[];

  static bool _isCoolingDown(String key, DateTime now) {
    final ts = _failedKeys[key];
    if (ts == null) return false;
    if (now.difference(ts) >= failedCooldown) {
      _failedKeys.remove(key);
      return false;
    }
    return true;
  }

  static void _markFailed(ShardNode node) {
    _failedKeys[node.key] = DateTime.now().toUtc();
    _recentWinners.removeWhere((n) => n.key == node.key);
  }

  static void _markWinner(ShardNode node) {
    _failedKeys.remove(node.key);
    _recentWinners.removeWhere((n) => n.key == node.key);
    _recentWinners.insert(0, node);
    if (_recentWinners.length > 12) {
      _recentWinners.removeRange(12, _recentWinners.length);
    }
  }
  static String _lastConnectedIp = '';
  static String _lastWinnerSummary = '';
  static String get lastWinnerSummary => _lastWinnerSummary;
  static ShardPoolInfo _cachedInfo = const ShardPoolInfo(
    nodeCount: 0,
    edgeCount: 50,
    pathCount: 0,
  );
  static List<ShardNode> _memoryNodes = const <ShardNode>[];
  static List<String> _memoryEdges = defaultEdges;
  static DateTime? _lastSyncUtc;

  static ShardPoolInfo get currentInfo => _cachedInfo;
  static int get rotationOffset => _rotationOffset;

  static void advanceRotation([int step = 1]) {
    _rotationOffset += step;
  }

  static void markConnectedIp(String ip, {String summary = ''}) {
    _lastConnectedIp = ip;
    if (summary.isNotEmpty) _lastWinnerSummary = summary;
  }

  static Future<String?> _loadBuiltinAsset(String filename) async {
    for (final path in <String>[
      'packages/oryvex_shared/assets/builtin/$filename',
      'assets/builtin/$filename',
    ]) {
      try {
        final content = await rootBundle.loadString(path);
        if (content.trim().isNotEmpty) return content;
      } catch (_) {}
    }
    return null;
  }

  static Future<void> _writeFileAtomic(File target, String content) async {
    try {
      await target.parent.create(recursive: true);
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsString(content, flush: true);
      await tmp.rename(target.path);
    } catch (_) {
      try {
        await target.writeAsString(content, flush: true);
      } catch (_) {}
    }
  }

  /// Seeds `_memoryNodes` and `_memoryEdges` from the build-time bundled
  /// assets (`assets/builtin/`) if the local disk cache does not have them yet,
  /// and persists them to disk so offline first-launch works immediately.
  static Future<void> _seedFromBuiltinIfNeeded(File nodesFile, File policyFile) async {
    if (_memoryEdges.length <= defaultEdges.length && !policyFile.existsSync()) {
      final rawPolicy = await _loadBuiltinAsset('shard-policy.json');
      if (rawPolicy != null) {
        final edges = parsePolicyEdges(rawPolicy);
        if (edges.isNotEmpty) {
          _memoryEdges = edges;
          await _writeFileAtomic(policyFile, rawPolicy);
        }
      }
    }
    if (_memoryNodes.isEmpty) {
      final rawNodes = await _loadBuiltinAsset('shard-nodes.txt');
      if (rawNodes != null) {
        final parsed = parseNodes(rawNodes);
        if (parsed.isNotEmpty) {
          _memoryNodes = parsed;
          if (!nodesFile.existsSync()) {
            await _writeFileAtomic(nodesFile, rawNodes);
          }
        }
      }
    }
  }

  /// Syncs `mirror/shard-nodes.txt` and `mirror/shard-policy.json` using a
  /// 3-layer offline-first architecture:
  /// 1. Local persistent disk cache (`$cacheDir/shard/`) for instant startup.
  /// 2. Build-time bundled built-in assets (`assets/builtin/`) on fresh install.
  /// 3. Official OryvexVPN mirror (`oryvex.top` -> `OryvexVirtualVP`) as live
  ///    updater that atomically refreshes the local disk cache.
  static Future<ShardPoolInfo> syncMirrorPool({
    required String cacheDir,
    String customCfIp = '',
    int? socksPort,
    bool force = false,
  }) async {
    final sep = Platform.pathSeparator;
    final shardDir = Directory('$cacheDir${sep}shard');
    if (!await shardDir.exists()) {
      await shardDir.create(recursive: true);
    }
    final nodesFile = File('${shardDir.path}${sep}shard-nodes.txt');
    final policyFile = File('${shardDir.path}${sep}shard-policy.json');

    // Layer 1: Load existing persistent disk cache first.
    _loadFromDisk(nodesFile, policyFile);
    // Layer 2: Seed from build-time built-in snapshot if cache is missing/empty.
    await _seedFromBuiltinIfNeeded(nodesFile, policyFile);

    final now = DateTime.now().toUtc();
    final stale = force ||
        _memoryNodes.isEmpty ||
        _lastSyncUtc == null ||
        now.difference(_lastSyncUtc!).inHours >= 6;

    var synced = false;
    if (stale) {
      final bust = force ? now.millisecondsSinceEpoch : 0;
      final snap = NetworkConfigService.current;
      final results = await Future.wait<HttpsBytesReply?>(<Future<HttpsBytesReply?>>[
        RepoFetch.fetchFile(snap.shardNodesPath, ref: 'live', bust: bust, socksPort: socksPort)
            .catchError((_) => null),
        RepoFetch.fetchFile(snap.shardPolicyPath, ref: 'live', bust: bust, socksPort: socksPort)
            .catchError((_) => null),
      ]);

      final nodesReply = results[0];
      if (nodesReply != null && nodesReply.ok && nodesReply.bodyBytes.isNotEmpty) {
        final rawText = utf8.decode(nodesReply.bodyBytes, allowMalformed: true);
        final parsed = parseNodes(rawText);
        if (parsed.isNotEmpty) {
          // Client-side shrink-protection: never collapse a healthy local pool
          // if the mirror momentarily returned a tiny dip (< 50 nodes).
          if (parsed.length < 50 && _memoryNodes.length >= 50) {
            final merged = <ShardNode>[...parsed];
            final seenKeys = parsed.map((n) => n.key).toSet();
            for (final existing in _memoryNodes) {
              if (seenKeys.add(existing.key)) {
                merged.add(existing);
              }
            }
            _memoryNodes = merged;
          } else {
            _memoryNodes = parsed;
            await _writeFileAtomic(nodesFile, rawText);
          }
          _lastSyncUtc = now;
          synced = true;
        }
      }

      final policyReply = results[1];
      if (policyReply != null && policyReply.ok && policyReply.bodyBytes.isNotEmpty) {
        final rawPolicy = utf8.decode(policyReply.bodyBytes, allowMalformed: true);
        final edges = parsePolicyEdges(rawPolicy);
        if (edges.isNotEmpty) {
          _memoryEdges = edges;
          await _writeFileAtomic(policyFile, rawPolicy);
        }
      }
    }

    final custom = normalizeCustomCfIp(customCfIp);
    final edgeCount = custom != null ? 1 : math.max(1, _memoryEdges.length);
    var cdnCount = 0;
    for (final n in _memoryNodes) {
      if (n.host.isNotEmpty && cdnPorts.contains(n.port)) cdnCount++;
    }
    final directCount = _memoryNodes.length - cdnCount;
    _cachedInfo = ShardPoolInfo(
      nodeCount: _memoryNodes.length,
      edgeCount: edgeCount,
      pathCount: custom != null ? _memoryNodes.length : (cdnCount * edgeCount) + directCount,
      lastUpdatedUtc: _lastSyncUtc,
      synced: synced,
    );
    return _cachedInfo;
  }

  static void _loadFromDisk(File nodesFile, File policyFile) {
    try {
      if (policyFile.existsSync()) {
        final edges = parsePolicyEdges(policyFile.readAsStringSync());
        if (edges.isNotEmpty) _memoryEdges = edges;
      }
    } catch (_) {}

    try {
      if (nodesFile.existsSync()) {
        final parsed = parseNodes(nodesFile.readAsStringSync());
        if (parsed.isNotEmpty) {
          _memoryNodes = parsed;
          _lastSyncUtc ??= nodesFile.lastModifiedSync().toUtc();
        }
      }
    } catch (_) {}
  }

  static List<String> parsePolicyEdges(String rawJson) {
    final out = <String>[];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic> && decoded['edges'] is List) {
        for (final item in decoded['edges'] as List) {
          if (item is String) {
            final ip = item.trim();
            if (ip.isNotEmpty && InternetAddress.tryParse(ip) != null && !out.contains(ip)) {
              out.add(ip);
            }
          }
        }
      }
    } catch (_) {}
    return out;
  }

  static String? normalizeCustomCfIp(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('/') || trimmed.contains(RegExp(r'\s'))) return null;
    return trimmed;
  }

  static List<ShardNode> parseNodes(String text) {
    final result = <ShardNode>[];
    final seen = <String>{};
    for (final rawLine in const LineSplitter().convert(text)) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final node = parseOneNode(line);
      if (node != null && seen.add(node.key)) {
        result.add(node);
      }
    }
    return result;
  }

  static ShardNode? parseOneNode(String line) {
    try {
      final sep = line.indexOf('://');
      if (sep <= 0) return null;
      final scheme = line.substring(0, sep).toLowerCase();
      if (scheme != 'vless' && scheme != 'trojan') return null;

      final rest = line.substring(sep + 3);
      final hashIdx = rest.indexOf('#');
      final label = hashIdx >= 0 ? Uri.decodeComponent(rest.substring(hashIdx + 1)) : '';
      final withoutLabel = hashIdx >= 0 ? rest.substring(0, hashIdx) : rest;

      final atIdx = withoutLabel.indexOf('@');
      if (atIdx <= 0) return null;

      final credential = Uri.decodeComponent(withoutLabel.substring(0, atIdx));
      final hostPortAndQuery = withoutLabel.substring(atIdx + 1);
      final qIdx = hostPortAndQuery.indexOf('?');
      final hostPort = qIdx >= 0 ? hostPortAndQuery.substring(0, qIdx) : hostPortAndQuery;
      final query = qIdx >= 0 ? hostPortAndQuery.substring(qIdx + 1) : '';

      if (hostPort.contains('[') || hostPort.contains(']')) return null;
      final lastColon = hostPort.lastIndexOf(':');
      if (lastColon <= 0) return null;

      final address = hostPort.substring(0, lastColon).trim();
      if (address.isEmpty ||
          address == '127.0.0.1' ||
          address == 'localhost' ||
          address == '0.0.0.0' ||
          address.startsWith('127.')) {
        return null;
      }
      final port = int.tryParse(hostPort.substring(lastColon + 1));
      if (port == null || port < 1 || port > 65535) return null;

      final qp = _parseQuery(query);
      String g(String k, [String d = '']) => qp[k.toLowerCase()] ?? d;

      var network = g('type', 'tcp').toLowerCase();
      if (network == 'http') network = 'h2';
      if (network == 'splithttp') network = 'xhttp';
      if (network != 'ws' &&
          network != 'httpupgrade' &&
          network != 'xhttp' &&
          network != 'grpc' &&
          network != 'h2' &&
          network != 'tcp') {
        return null;
      }

      final security = g('security', 'none').toLowerCase();
      final host = g('host');
      final sni = g('sni');
      var path = g('path', '/');
      if (path.isEmpty) path = '/';

      final serverName = sni.isNotEmpty
          ? sni
          : host.isNotEmpty
              ? host
              : (InternetAddress.tryParse(address) != null ? '' : address);

      final insecureRaw = g('allowinsecure', g('insecure', '0')).toLowerCase();
      final allowInsecure = insecureRaw == '1' || insecureRaw == 'true';
      final enc = g('encryption', 'none');
      // Xray v26.11+ strictly forbids plaintext VLESS on public IPs (exit code 23).
      if (scheme == 'vless' &&
          security != 'tls' &&
          security != 'reality' &&
          (enc.isEmpty || enc.toLowerCase() == 'none')) {
        return null;
      }

      return ShardNode(
        protocol: scheme,
        credential: credential,
        address: address,
        port: port,
        network: network,
        security: security,
        path: path,
        host: host,
        serverName: serverName,
        fingerprint: g('fp'),
        cipherSuites: g('cs'),
        finalMask: g('fm'),
        alpn: g('alpn'),
        label: label,
        encryption: enc.isEmpty ? 'none' : enc,
        flow: g('flow'),
        headerType: g('headertype'),
        xhttpMode: g('mode'),
        extra: g('extra'),
        serviceName: g('servicename'),
        authority: g('authority'),
        echConfigList: g('ech'),
        echOutbound: g('echoutbound'),
        allowInsecure: allowInsecure,
        verifyPeerCertByName: g('vcn', g('verifypeercertbyname')),
        pinnedPeerCertSha256: g('pcs', g('pinnedpeercertsha256')),
        realityPublicKey: g('pbk'),
        realityShortId: g('sid'),
        realitySpiderX: g('spx'),
        realityMldsa65Verify: g('pqv'),
      );
    } catch (_) {
      return null;
    }
  }

  static Map<String, String> _parseQuery(String query) {
    final map = <String, String>{};
    if (query.isEmpty) return map;
    for (final pair in query.split('&')) {
      if (pair.isEmpty) continue;
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final k = pair.substring(0, eq).trim().toLowerCase();
      String v;
      try {
        v = Uri.decodeComponent(pair.substring(eq + 1));
      } catch (_) {
        v = pair.substring(eq + 1);
      }
      map[k] = v;
    }
    return map;
  }

  /// Builds a bounded, O(1)-rotated candidate queue (at most [maxCandidates]
  /// objects) so even a 5,000-node x 50-edge pool connects in < 2 ms with near-zero
  /// RAM overhead on Android & Windows while still rotating across every node and edge.
  static List<ShardNode> buildCandidateQueue({
    required CoreSettings settings,
    int maxCandidates = 240,
  }) {
    final total = _memoryNodes.length;
    if (total == 0) return const <ShardNode>[];

    final rotate = settings.shardRotateIp && _rotationOffset > 0;
    final nodeStart = (total > 1 && rotate) ? (_rotationOffset * 37) % total : 0;

    final customIp = normalizeCustomCfIp(settings.shardCustomCfIp);
    if (customIp != null) {
      final take = math.min(total, maxCandidates);
      final list = <ShardNode>[];
      for (var i = 0; i < take; i++) {
        list.add(_memoryNodes[(nodeStart + i) % total].withAddress(customIp));
      }
      return list;
    }

    final fallbackEdges = NetworkConfigService.current.shardDefaultEdges;
    var edges = List<String>.from(
      _memoryEdges.isNotEmpty
          ? _memoryEdges
          : (fallbackEdges.isNotEmpty ? fallbackEdges : defaultEdges),
    );
    if (edges.length > 1 && rotate) {
      final shift = _rotationOffset % edges.length;
      edges = <String>[...edges.skip(shift), ...edges.take(shift)];
    }
    if (_lastConnectedIp.isNotEmpty && rotate && edges.length > 1) {
      final idx = edges.indexOf(_lastConnectedIp);
      if (idx >= 0) {
        edges.removeAt(idx);
        edges.add(_lastConnectedIp);
      }
    }

    final now = DateTime.now().toUtc();
    final expanded = <ShardNode>[];
    final pickedKeys = <String>{};

    // Fast-path: prioritize recently proven working nodes first (unless rotating away).
    if (!rotate) {
      for (final w in _recentWinners) {
        if (expanded.length >= maxCandidates) break;
        if (!_isCoolingDown(w.key, now) && pickedKeys.add(w.key)) {
          expanded.add(w);
        }
      }
    }

    final edgeCount = math.max(1, edges.length);
    for (var pass = 0; pass < 2 && expanded.length < maxCandidates; pass++) {
      final ignoreCooldown = pass == 1;
      for (var edgeRound = 0; edgeRound < edgeCount && expanded.length < maxCandidates; edgeRound++) {
        var scanned = 0;
        for (var i = 0; i < total && expanded.length < maxCandidates; i++) {
          final node = _memoryNodes[(nodeStart + i) % total];
          final isCdn = node.host.isNotEmpty && cdnPorts.contains(node.port);
          ShardNode candidate;
          if (!isCdn) {
            if (edgeRound > 0) continue;
            candidate = node;
          } else {
            final edge = edges[(i + edgeRound) % edges.length];
            candidate = node.withAddress(edge);
          }
          if (!ignoreCooldown && _isCoolingDown(candidate.key, now)) {
            continue;
          }
          if (pickedKeys.add(candidate.key)) {
            expanded.add(candidate);
          }
          scanned++;
          if (scanned >= maxCandidates) break;
        }
        if (expanded.isEmpty && !ignoreCooldown) break;
      }
      if (expanded.isNotEmpty) break;
      // All candidates cooled down: clear stale failures so we can retry fresh.
      _failedKeys.clear();
    }

    final diversified = _diversify(expanded);
    if (diversified.isEmpty) return diversified;

    if (_lastConnectedIp.isNotEmpty && rotate) {
      final diff = diversified.where((n) => n.address != _lastConnectedIp).toList();
      final same = diversified.where((n) => n.address == _lastConnectedIp).toList();
      return <ShardNode>[...diff, ...same];
    }
    return diversified;
  }

  static List<ShardNode> _diversify(List<ShardNode> nodes) {
    final groups = <String, List<ShardNode>>{};
    for (final n in nodes) {
      groups.putIfAbsent(n.identityKey, () => <ShardNode>[]).add(n);
    }
    final out = <ShardNode>[];
    var maxLen = 0;
    for (final g in groups.values) {
      if (g.length > maxLen) maxLen = g.length;
    }
    for (var round = 0; round < maxLen; round++) {
      for (final g in groups.values) {
        if (round < g.length) out.add(g[round]);
      }
    }
    return out;
  }

  /// Desktop 24-way parallel Xray SOCKS5 + HTTP 204 race.
  static Future<ShardRaceResult?> raceCandidatesDesktop({
    required List<ShardNode> candidates,
    required String xrayBin,
    required String workDir,
    required String assetDir,
    required void Function(String line) onLog,
    required bool Function() isCancelled,
    int? customRaceWidth,
    String customSni = '',
  }) async {
    if (candidates.isEmpty) return null;
    final snap = NetworkConfigService.current;
    final width = (customRaceWidth ?? snap.shardRaceWidth).clamp(8, 48);
    final slices = math.max(snap.shardMaxSlices, 6).clamp(1, 8);
    final pTimeout = Duration(milliseconds: snap.shardProbeTimeoutMs);
    final rBudget = Duration(milliseconds: snap.shardRaceBudgetMs);
    final sep = Platform.pathSeparator;
    final probeCfgFile = File('$workDir${sep}shard_probe.json');

    for (var slice = 0; slice < slices; slice++) {
      if (isCancelled()) return null;
      final sliceNodes = candidates.skip(slice * width).take(width).toList();
      if (sliceNodes.isEmpty) break;

      onLog('[*] shard: racing slice ${slice + 1}/$slices (${sliceNodes.length} edge routes)...');
      final basePort = await _findFreePortBlock(21100 + (slice * width), sliceNodes.length);
      await probeCfgFile.writeAsString(_buildProbeConfig(sliceNodes, basePort, customSni: customSni));

      Process? proc;
      try {
        proc = await Process.start(
          xrayBin,
          <String>['run', '-c', probeCfgFile.path],
          workingDirectory: workDir,
          environment: <String, String>{'XRAY_LOCATION_ASSET': assetDir},
          mode: Platform.isWindows ? ProcessStartMode.detachedWithStdio : ProcessStartMode.normal,
        );
        unawaited(proc.stdin.close().catchError((_) {}));
        unawaited(proc.stdout.drain<void>().catchError((_) {}));
        unawaited(proc.stderr.drain<void>().catchError((_) {}));

        final listening = await _awaitPortReady(basePort, const Duration(milliseconds: 3500), isCancelled);
        if (!listening || isCancelled()) continue;

        final winners = <ShardRaceResult>[];
        final firstWinner = Completer<void>();
        var raceDone = false;

        final futures = <Future<void>>[];
        for (var i = 0; i < sliceNodes.length; i++) {
          final node = sliceNodes[i];
          final port = basePort + i;
          futures.add(() async {
            final sw = Stopwatch()..start();
            final ok = await _probeSocksCandidate(port, pTimeout, () => raceDone || isCancelled());
            sw.stop();
            if (ok && !raceDone) {
              final rtt = sw.elapsedMilliseconds;
              winners.add(ShardRaceResult(node, rtt));
              onLog('[+] shard: live route ${node.address}:${node.port} (${node.protocol.toUpperCase()}) · ${rtt}ms');
              if (!firstWinner.isCompleted) firstWinner.complete();
            }
          }());
        }

        final allDone = Future.wait<void>(futures);
        await Future.any<void>(<Future<void>>[
          firstWinner.future,
          allDone,
          Future<void>.delayed(rBudget),
        ]);

        if (winners.isNotEmpty) {
          await Future.any<void>(<Future<void>>[
            allDone,
            Future<void>.delayed(winnerGraceWindow),
          ]);
          raceDone = true;
          winners.sort((a, b) => a.rttMs.compareTo(b.rttMs));
          final best = winners.first;
          _markWinner(best.node);
          return best;
        }
        raceDone = true;
        for (final failed in sliceNodes) {
          _markFailed(failed);
        }
        advanceRotation(1);
      } catch (e) {
        onLog('[!] shard: probe slice ${slice + 1} error: $e');
      } finally {
        if (proc != null) {
          try {
            proc.kill(ProcessSignal.sigkill);
          } catch (_) {
            try {
              proc.kill();
            } catch (_) {}
          }
        }
      }
    }
    return null;
  }

  /// Progressive multi-wave TCP candidate race for Android (where Xray is
  /// launched by Kotlin VPN service). Stops immediately on the first wave with
  /// a live low-latency route, marks dead nodes on cooldown, and automatically
  /// digs deeper into subsequent waves (up to 8 waves x 24 = 192 candidates).
  static Future<ShardRaceResult?> raceCandidatesTcp(
    List<ShardNode> candidates, {
    int limit = 24,
    int maxWaves = 8,
    Duration timeout = const Duration(milliseconds: 2200),
    String customSni = '',
  }) async {
    if (candidates.isEmpty) return null;
    final waves = maxWaves.clamp(1, 10);
    final overrideSni = customSni.trim();
    for (var wave = 0; wave < waves; wave++) {
      final slice = candidates.skip(wave * limit).take(limit).toList();
      if (slice.isEmpty) break;
      final results = await Future.wait<ShardRaceResult?>(
        slice.map((n) async {
          final sw = Stopwatch()..start();
          Socket? rawSock;
          SecureSocket? tlsSock;
          try {
            rawSock = await Socket.connect(n.address, n.port, timeout: timeout);
            final needsTls = n.security == 'tls' || n.security == 'reality';
            if (needsTls) {
              final sni = (overrideSni.isNotEmpty && n.security == 'tls')
                  ? overrideSni
                  : (n.serverName.isNotEmpty ? n.serverName : n.address);
              tlsSock = await SecureSocket.secure(
                rawSock,
                host: sni,
                onBadCertificate: (_) => true,
              ).timeout(timeout);
            }
            sw.stop();
            return ShardRaceResult(n, sw.elapsedMilliseconds);
          } catch (_) {
            _markFailed(n);
            return null;
          } finally {
            try {
              tlsSock?.destroy();
            } catch (_) {}
            try {
              rawSock?.destroy();
            } catch (_) {}
          }
        }),
      );
      final live = results.whereType<ShardRaceResult>().toList()
        ..sort((a, b) => a.rttMs.compareTo(b.rttMs));
      if (live.isNotEmpty) {
        final best = live.first;
        _markWinner(best.node);
        return best;
      }
      advanceRotation(1);
    }
    return null;
  }

  static Future<int> _findFreePortBlock(int preferredStart, int count) async {
    for (var base = preferredStart; base < 58000; base += math.max(1, count)) {
      final bound = <ServerSocket>[];
      var ok = true;
      for (var i = 0; i < count; i++) {
        try {
          bound.add(await ServerSocket.bind(InternetAddress.loopbackIPv4, base + i));
        } catch (_) {
          ok = false;
          break;
        }
      }
      for (final s in bound) {
        try {
          await s.close();
        } catch (_) {}
      }
      if (ok) return base;
    }
    return preferredStart;
  }

  static Future<bool> _awaitPortReady(int port, Duration timeout, bool Function() isCancelled) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline) && !isCancelled()) {
      try {
        final sock = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 250),
        );
        sock.destroy();
        return true;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    return false;
  }

  static Future<bool> _probeSocksCandidate(
    int socksPort,
    Duration timeout,
    bool Function() isCancelled,
  ) async {
    final deadline = DateTime.now().add(timeout);
    for (final (host, port, path) in probeTargets) {
      if (isCancelled() || DateTime.now().isAfter(deadline)) break;
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) break;
      final ok = await _probeSingleTarget(socksPort, host, port, path, remaining);
      if (ok) return true;
    }
    return false;
  }

  static Future<bool> _probeSingleTarget(
    int socksPort,
    String host,
    int port,
    String path,
    Duration timeout,
  ) async {
    Socket? sock;
    try {
      sock = await Socket.connect(InternetAddress.loopbackIPv4, socksPort, timeout: timeout);
      final buf = <int>[];
      final completer = Completer<bool>();
      var phase = 0; // 0=greeting, 1=connect, 2=http

      sock.listen(
        (chunk) {
          buf.addAll(chunk);
          if (completer.isCompleted) return;
          if (phase == 0 && buf.length >= 2) {
            if (buf[0] != 0x05 || buf[1] != 0x00) {
              completer.complete(false);
              return;
            }
            buf.removeRange(0, 2);
            phase = 1;
            final hostBytes = ascii.encode(host);
            final req = <int>[
              0x05, 0x01, 0x00, 0x03, hostBytes.length,
              ...hostBytes,
              (port >> 8) & 0xFF, port & 0xFF,
            ];
            sock?.add(req);
          }
          if (phase == 1 && buf.length >= 4) {
            if (buf[1] != 0x00) {
              completer.complete(false);
              return;
            }
            int needed;
            if (buf[3] == 0x01) {
              needed = 4 + 4 + 2;
            } else if (buf[3] == 0x04) {
              needed = 4 + 16 + 2;
            } else if (buf[3] == 0x03) {
              if (buf.length < 5) return;
              needed = 4 + 1 + buf[4] + 2;
            } else {
              completer.complete(false);
              return;
            }
            if (buf.length < needed) return;
            buf.removeRange(0, needed);
            phase = 2;
            sock?.add(ascii.encode(
              'GET $path HTTP/1.1\r\nHost: $host\r\nUser-Agent: Mozilla/5.0\r\nAccept: */*\r\nConnection: close\r\n\r\n',
            ));
          }
          if (phase == 2 && buf.isNotEmpty) {
            final text = ascii.decode(buf, allowInvalid: true);
            final nl = text.indexOf('\n');
            if (nl >= 0) {
              final line = text.substring(0, nl);
              completer.complete(line.contains(' 204') || line.contains(' 200'));
            }
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(false);
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(false);
        },
        cancelOnError: true,
      );

      sock.add(const <int>[0x05, 0x01, 0x00]);
      return await completer.future.timeout(timeout, onTimeout: () => false);
    } catch (_) {
      return false;
    } finally {
      try {
        sock?.destroy();
      } catch (_) {}
    }
  }

  static ShardNode _applyCustomSni(ShardNode node, String customSni) {
    final sni = customSni.trim();
    if (sni.isEmpty || node.security != 'tls') return node;
    return ShardNode(
      protocol: node.protocol,
      credential: node.credential,
      address: node.address,
      port: node.port,
      network: node.network,
      security: node.security,
      path: node.path,
      host: node.host,
      serverName: sni,
      fingerprint: node.fingerprint,
      cipherSuites: node.cipherSuites,
      finalMask: node.finalMask,
      alpn: node.alpn,
      label: node.label,
      encryption: node.encryption,
      flow: node.flow,
      headerType: node.headerType,
      xhttpMode: node.xhttpMode,
      extra: node.extra,
      serviceName: node.serviceName,
      authority: node.authority,
      echConfigList: node.echConfigList,
      echOutbound: node.echOutbound,
      allowInsecure: node.allowInsecure,
      verifyPeerCertByName: node.verifyPeerCertByName,
      pinnedPeerCertSha256: node.pinnedPeerCertSha256,
      realityPublicKey: node.realityPublicKey,
      realityShortId: node.realityShortId,
      realitySpiderX: node.realitySpiderX,
      realityMldsa65Verify: node.realityMldsa65Verify,
    );
  }

  static String _buildProbeConfig(List<ShardNode> candidates, int basePort, {String customSni = ''}) {
    final inbounds = <Map<String, dynamic>>[];
    final outbounds = <Map<String, dynamic>>[
      <String, dynamic>{'tag': 'blackhole', 'protocol': 'blackhole'},
    ];
    final rules = <Map<String, dynamic>>[];

    for (var i = 0; i < candidates.length; i++) {
      final inTag = 'in-$i';
      final outTag = 'out-$i';
      inbounds.add(<String, dynamic>{
        'tag': inTag,
        'listen': '127.0.0.1',
        'port': basePort + i,
        'protocol': 'socks',
        'settings': <String, dynamic>{'auth': 'noauth', 'udp': false},
      });
      outbounds.add(_buildOutbound(_applyCustomSni(candidates[i], customSni), outTag, mux: false));
      rules.add(<String, dynamic>{
        'type': 'field',
        'inboundTag': <String>[inTag],
        'outboundTag': outTag,
      });
    }

    return jsonEncode(<String, dynamic>{
      'log': <String, dynamic>{'loglevel': 'none', 'access': 'none'},
      'inbounds': inbounds,
      'outbounds': outbounds,
      'routing': <String, dynamic>{'rules': rules},
    });
  }

  /// Builds the live Xray config for the winning [node] with optional Smart Split + TLS Fragment.
  static String buildLiveConfig(
    ShardNode node,
    CoreSettings settings, {
    required bool android,
    int? apiPort,
  }) {
    final bindAddr = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    final inbounds = <Map<String, dynamic>>[
      <String, dynamic>{
        'tag': 'in-socks',
        'listen': bindAddr,
        'port': settings.socksPort,
        'protocol': 'socks',
        'settings': <String, dynamic>{
          'auth': 'noauth',
          'udp': true,
          'ip': bindAddr,
        },
        'sniffing': <String, dynamic>{
          'enabled': true,
          'destOverride': <String>['http', 'tls', 'quic'],
          'routeOnly': true,
        },
      },
    ];

    if (settings.hasHttpProxyListener(android: android)) {
      inbounds.add(<String, dynamic>{
        'tag': 'in-http',
        'listen': bindAddr,
        'port': settings.httpPort,
        'protocol': 'http',
        'sniffing': <String, dynamic>{
          'enabled': true,
          'destOverride': <String>['http', 'tls', 'quic'],
          'routeOnly': true,
        },
      });
    }

    if (apiPort != null && apiPort > 0) {
      inbounds.add(<String, dynamic>{
        'tag': 'api',
        'listen': '127.0.0.1',
        'port': apiPort,
        'protocol': 'dokodemo-door',
        'settings': <String, dynamic>{'address': '127.0.0.1'},
      });
    }

    final isSmartSplit = settings.shardSmartSplit;
    final effectiveSni = settings.shardCustomSni.trim();
    final effectiveNode = (effectiveSni.isNotEmpty && node.security == 'tls')
        ? ShardNode(
            protocol: node.protocol,
            credential: node.credential,
            address: node.address,
            port: node.port,
            network: node.network,
            security: node.security,
            path: node.path,
            host: node.host,
            serverName: effectiveSni,
            fingerprint: node.fingerprint,
            cipherSuites: node.cipherSuites,
            finalMask: node.finalMask,
            alpn: node.alpn,
            label: node.label,
            encryption: node.encryption,
            flow: node.flow,
            headerType: node.headerType,
            xhttpMode: node.xhttpMode,
            extra: node.extra,
            serviceName: node.serviceName,
            authority: node.authority,
            echConfigList: node.echConfigList,
            echOutbound: node.echOutbound,
            allowInsecure: node.allowInsecure,
            verifyPeerCertByName: node.verifyPeerCertByName,
            pinnedPeerCertSha256: node.pinnedPeerCertSha256,
            realityPublicKey: node.realityPublicKey,
            realityShortId: node.realityShortId,
            realitySpiderX: node.realitySpiderX,
            realityMldsa65Verify: node.realityMldsa65Verify,
          )
        : node;
    final outbounds = <Map<String, dynamic>>[
      _buildOutbound(effectiveNode, 'proxy', mux: settings.shardMux),
      <String, dynamic>{'tag': 'direct-plain', 'protocol': 'freedom'},
      <String, dynamic>{'tag': 'blackhole', 'protocol': 'blackhole'},
    ];

    if (!isSmartSplit) {
      outbounds.add(<String, dynamic>{
        'tag': 'doh-resolver',
        'protocol': 'dns',
        'settings': <String, dynamic>{'userLevel': 1},
      });
    } else {
      outbounds.add(<String, dynamic>{
        'tag': 'direct-frag',
        'protocol': 'freedom',
        'settings': <String, dynamic>{
          'fragment': <String, dynamic>{
            'packets': 'tlshello',
            'length': '10-20',
            'interval': '10-20',
          },
        },
        'streamSettings': <String, dynamic>{
          'sockopt': <String, dynamic>{
            'domainStrategy': 'ForceIP',
          },
        },
      });
      outbounds.add(<String, dynamic>{
        'tag': 'dns-out',
        'protocol': 'dns',
        'settings': <String, dynamic>{},
      });
    }

    final rules = <Map<String, dynamic>>[
      if (apiPort != null && apiPort > 0)
        <String, dynamic>{
          'type': 'field',
          'inboundTag': <String>['api'],
          'outboundTag': 'api',
        },
    ];

    Map<String, dynamic> dnsConfig;
    if (!isSmartSplit) {
      dnsConfig = <String, dynamic>{
        'tag': 'dns-internal',
        'queryStrategy': 'UseIPv4',
        'servers': <dynamic>[
          '1.1.1.1',
          '8.8.8.8',
          'https://1.1.1.1/dns-query',
          'localhost',
        ],
      };
      rules.addAll(<Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'field',
          'inboundTag': <String>['dns-internal', 'doh-resolver', 'doh-resolver-fallback'],
          'outboundTag': 'proxy',
        },
        <String, dynamic>{
          'type': 'field',
          'ip': <String>['1.1.1.1', '1.0.0.1', '8.8.8.8', '8.8.4.4'],
          'outboundTag': 'proxy',
        },
        <String, dynamic>{
          'type': 'field',
          'port': '53',
          'outboundTag': 'proxy',
        },
        if (settings.routeIranDirect) ...<Map<String, dynamic>>[
          <String, dynamic>{'type': 'field', 'domain': <String>[r'regexp:.*\.ir$'], 'outboundTag': 'direct-plain'},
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
            'outboundTag': 'direct-plain',
          },
        ],
        ...XrayEngine.buildCustomXrayRules(settings.parsedRouteBlockEntries, 'blackhole', android: android),
        ...XrayEngine.buildCustomXrayRules(settings.parsedRouteDirectEntries, 'direct-plain', android: android),
      ]);
    } else {
      // Pure self-contained domain rules (zero geosite.dat / geoip.dat dependency so Xray 25.x
      // never crashes on missing/outdated .dat lists on Windows or Android).
      const blockedDomains = <String>[
        'domain:youtube.com', 'domain:youtu.be', 'domain:googlevideo.com', 'domain:ytimg.com', 'domain:ggpht.com',
        'domain:google.com', 'domain:googleapis.com', 'domain:gstatic.com', 'domain:googleusercontent.com', 'domain:gmail.com',
        'domain:instagram.com', 'domain:cdninstagram.com', 'domain:facebook.com', 'domain:fbcdn.net', 'domain:meta.com',
        'domain:twitter.com', 'domain:x.com', 'domain:twimg.com', 'domain:t.co',
        'domain:tiktok.com', 'domain:tiktokcdn.com', 'domain:spotify.com', 'domain:scdn.co',
        'domain:netflix.com', 'domain:nflxvideo.net', 'domain:amazon.com', 'domain:apple.com',
        'domain:openai.com', 'domain:chatgpt.com', 'domain:anthropic.com', 'domain:claude.ai',
        'domain:x.ai', 'domain:grok.com', 'domain:deepmind.com', 'domain:gemini.google.com',
        'domain:reddit.com', 'domain:redd.it', 'domain:twitch.tv', 'domain:discord.com', 'domain:discord.gg', 'domain:discordapp.com',
        'domain:pinterest.com', 'domain:medium.com', 'domain:soundcloud.com', 'domain:bbc.com', 'domain:bbc.co.uk',
        'domain:signal.org', 'domain:clubhouse.com', 'domain:quora.com', 'domain:patreon.com',
        'domain:binance.com', 'domain:coingecko.com', 'domain:coinmarketcap.com',
        'domain:telegram.org', 'domain:t.me', 'domain:telegra.ph', 'domain:whatsapp.com', 'domain:whatsapp.net',
      ];
      const privateCidrs = <String>[
        '10.0.0.0/8',
        '127.0.0.0/8',
        '169.254.0.0/16',
        '172.16.0.0/12',
        '192.168.0.0/16',
        '::1/128',
        'fc00::/7',
        'fe80::/10',
      ];
      dnsConfig = <String, dynamic>{
        'tag': 'dns-internal',
        'queryStrategy': 'UseIPv4',
        'servers': <dynamic>[
          <String, dynamic>{
            'address': '8.8.8.8',
            'domains': blockedDomains,
            'skipFallback': true,
          },
          <String, dynamic>{
            'address': 'localhost',
            'domains': <String>[r'regexp:.*\.ir$', 'full:challenges.cloudflare.com'],
            'skipFallback': true,
          },
          '1.1.1.1',
          '8.8.8.8',
          'localhost',
        ],
      };
      rules.addAll(<Map<String, dynamic>>[
        <String, dynamic>{
          'type': 'field',
          'inboundTag': <String>['dns-internal'],
          'outboundTag': 'proxy',
        },
        <String, dynamic>{
          'type': 'field',
          'ip': <String>['1.1.1.1', '1.0.0.1', '8.8.8.8', '8.8.4.4'],
          'outboundTag': 'proxy',
        },
        <String, dynamic>{'type': 'field', 'port': '53', 'outboundTag': 'dns-out'},
        ...XrayEngine.buildCustomXrayRules(settings.parsedRouteBlockEntries, 'blackhole', android: android),
        ...XrayEngine.buildCustomXrayRules(settings.parsedRouteDirectEntries, 'direct-plain', android: android),
        if (settings.routeIranDirect)
          <String, dynamic>{
            'type': 'field',
            'domain': <String>[r'regexp:.*\.ir$'],
            'outboundTag': 'direct-plain',
          },
        <String, dynamic>{
          'type': 'field',
          'ip': privateCidrs,
          'outboundTag': 'direct-plain',
        },
        <String, dynamic>{
          'type': 'field',
          'ip': <String>['10.10.34.0/24'],
          'outboundTag': 'blackhole',
        },
        <String, dynamic>{
          'type': 'field',
          'domain': blockedDomains,
          'outboundTag': 'proxy',
        },
        <String, dynamic>{
          'type': 'field',
          'ip': <String>['91.108.4.0/22', '91.108.8.0/22', '91.108.56.0/22', '149.154.160.0/20', '15.197.128.0/17', '3.33.128.0/17'],
          'outboundTag': 'proxy',
        },
        <String, dynamic>{
          'type': 'field',
          'network': 'udp',
          'port': '443',
          'outboundTag': 'blackhole',
        },
        <String, dynamic>{
          'type': 'field',
          'network': 'tcp',
          'protocol': <String>['tls'],
          'outboundTag': 'direct-frag',
        },
        <String, dynamic>{
          'type': 'field',
          'network': 'tcp',
          'port': '443',
          'outboundTag': 'direct-frag',
        },
        <String, dynamic>{'type': 'field', 'network': 'tcp', 'outboundTag': 'direct-plain'},
        <String, dynamic>{'type': 'field', 'network': 'udp', 'outboundTag': 'direct-plain'},
      ]);
    }

    final root = <String, dynamic>{
      'log': <String, dynamic>{'loglevel': 'warning', 'access': 'none'},
      if (apiPort != null && apiPort > 0) ...<String, dynamic>{
        'stats': <String, dynamic>{},
        'api': <String, dynamic>{
          'tag': 'api',
          'services': <String>['StatsService'],
        },
        'policy': <String, dynamic>{
          'system': <String, dynamic>{
            'statsInboundUplink': true,
            'statsInboundDownlink': true,
            'statsOutboundUplink': true,
            'statsOutboundDownlink': true,
          },
        },
      },
      'inbounds': inbounds,
      'outbounds': outbounds,
      'dns': dnsConfig,
      'routing': <String, dynamic>{
        'domainStrategy': 'AsIs',
        'rules': rules,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(root);
  }

  static Map<String, dynamic> _buildOutbound(ShardNode node, String tag, {required bool mux}) {
    final settings = <String, dynamic>{};
    if (node.protocol == 'vless') {
      final user = <String, dynamic>{
        'id': node.credential,
        'encryption': node.encryption.isEmpty ? 'none' : node.encryption,
        if (node.flow.isNotEmpty) 'flow': node.flow,
      };
      settings['vnext'] = <Map<String, dynamic>>[
        <String, dynamic>{
          'address': node.address,
          'port': node.port,
          'users': <Map<String, dynamic>>[user],
        },
      ];
    } else {
      settings['servers'] = <Map<String, dynamic>>[
        <String, dynamic>{
          'address': node.address,
          'port': node.port,
          'password': node.credential,
          if (node.flow.isNotEmpty) 'flow': node.flow,
        },
      ];
    }

    final streamSettings = <String, dynamic>{
      'network': node.network,
      'security': node.security,
    };

    if (node.finalMask.isNotEmpty) {
      try {
        streamSettings['finalmask'] = jsonDecode(node.finalMask);
      } catch (_) {}
    }

    if (node.security == 'tls' || node.security == 'reality') {
      final tlsSettings = <String, dynamic>{
        'serverName': node.serverName,
        'allowInsecure': node.allowInsecure && node.pinnedPeerCertSha256.isEmpty,
        if (node.fingerprint.isNotEmpty) 'fingerprint': node.fingerprint,
        if (node.cipherSuites.isNotEmpty) 'cipherSuites': node.cipherSuites,
        if (node.echConfigList.isNotEmpty) 'echConfigList': node.echConfigList,
        if (node.verifyPeerCertByName.isNotEmpty) 'verifyPeerCertByName': node.verifyPeerCertByName,
        if (node.pinnedPeerCertSha256.isNotEmpty) 'pinnedPeerCertSha256': node.pinnedPeerCertSha256,
        if (node.realityPublicKey.isNotEmpty) 'publicKey': node.realityPublicKey,
        if (node.realityShortId.isNotEmpty) 'shortId': node.realityShortId,
        if (node.realitySpiderX.isNotEmpty) 'spiderX': node.realitySpiderX,
        if (node.realityMldsa65Verify.isNotEmpty) 'mldsa65Verify': node.realityMldsa65Verify,
      };
      if (node.alpn.isNotEmpty) {
        final alpnList = node.alpn.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        if (alpnList.isNotEmpty) tlsSettings['alpn'] = alpnList;
      } else if (node.network == 'xhttp' && node.security == 'tls') {
        tlsSettings['alpn'] = <String>['h2'];
      }

      if (node.security == 'tls') {
        if (node.echOutbound.isNotEmpty) tlsSettings['echOutbound'] = node.echOutbound;
        streamSettings['tlsSettings'] = tlsSettings;
      } else {
        streamSettings['realitySettings'] = tlsSettings;
      }
    }

    final wsPath = node.path.isEmpty ? '/' : (node.path.startsWith('/') ? node.path : '/${node.path}');
    final wsHost = node.host.isNotEmpty ? node.host : node.serverName;

    switch (node.network) {
      case 'httpupgrade':
        streamSettings['httpupgradeSettings'] = <String, dynamic>{'path': wsPath, 'host': wsHost};
      case 'xhttp':
        final xhttp = <String, dynamic>{
          'path': wsPath,
          'host': wsHost,
          if (node.xhttpMode.isNotEmpty) 'mode': node.xhttpMode,
        };
        if (node.extra.isNotEmpty) {
          try {
            xhttp['extra'] = jsonDecode(node.extra);
          } catch (_) {}
        }
        streamSettings['xhttpSettings'] = xhttp;
      case 'grpc':
        streamSettings['grpcSettings'] = <String, dynamic>{
          'multiMode': node.xhttpMode.toLowerCase() == 'multi',
          'serviceName': node.serviceName,
          'authority': node.authority.isNotEmpty ? node.authority : wsHost,
          'idle_timeout': 60,
          'health_check_timeout': 20,
        };
      case 'h2':
        final hosts = wsHost.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        streamSettings['http2Settings'] = <String, dynamic>{
          'host': hosts.isEmpty ? <String>[''] : hosts,
          'path': wsPath,
        };
      case 'tcp':
        final isHttp = node.headerType.toLowerCase() == 'http';
        final header = <String, dynamic>{'type': isHttp ? 'http' : 'none'};
        if (isHttp) {
          final hosts = wsHost.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
          header['request'] = <String, dynamic>{
            'headers': <String, dynamic>{'Host': hosts},
            'path': <String>[wsPath],
          };
        }
        streamSettings['tcpSettings'] = <String, dynamic>{'header': header};
      default:
        streamSettings['wsSettings'] = <String, dynamic>{
          'path': wsPath,
          'headers': <String, dynamic>{'Host': wsHost},
        };
    }

    return <String, dynamic>{
      'tag': tag,
      'protocol': node.protocol,
      'settings': settings,
      'streamSettings': streamSettings,
      if (mux && node.protocol == 'vless')
        'mux': <String, dynamic>{
          'enabled': true,
          'concurrency': 8,
          'xudpConcurrency': 16,
          'xudpProxyUDP443': 'skip',
        },
    };
  }
}
