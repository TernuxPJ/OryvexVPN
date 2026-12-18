import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'persistent_db.dart';

/// Host DNS strategy when forwarding Guest traffic over any active VPN core.
enum RemoteShareHostDnsStrategy {
  autoFallback('auto_fallback', 'Auto Fallback (DoH / TCP)'),
  forceDoh('force_doh', 'Force DoH'),
  forceTcpDns('force_tcp', 'Force TCP-DNS');

  const RemoteShareHostDnsStrategy(this.wire, this.label);
  final String wire;
  final String label;

  static RemoteShareHostDnsStrategy fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => autoFallback);
}

/// TryCloudflare transport protocol for `cloudflared`.
enum RemoteShareTunnelProtocol {
  auto('auto', 'Auto'),
  http2('http2', 'HTTP/2'),
  quic('quic', 'QUIC');

  const RemoteShareTunnelProtocol(this.wire, this.label);
  final String wire;
  final String label;

  static RemoteShareTunnelProtocol fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => auto);
}

/// Guest connection mode (system-wide proxy/VPN vs local proxy only).
enum RemoteShareGuestConnectionMode {
  systemVpn('system_vpn', 'TUN / System VPN'),
  localProxyOnly('local_proxy', 'Local Proxy Only');

  const RemoteShareGuestConnectionMode(this.wire, this.label);
  final String wire;
  final String label;

  static RemoteShareGuestConnectionMode fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => systemVpn);
}

/// Guest DNS mode.
enum RemoteShareGuestDnsMode {
  doh('doh', 'DoH (Encrypted)'),
  udp('udp', 'UDP DNS'),
  system('system', 'System DNS');

  const RemoteShareGuestDnsMode(this.wire, this.label);
  final String wire;
  final String label;

  static RemoteShareGuestDnsMode fromWire(String? value) =>
      values.firstWhere((e) => e.wire == value, orElse: () => doh);
}

/// Dedicated Host-side advanced settings for Remote Share.
class RemoteShareHostSettings {
  const RemoteShareHostSettings({
    this.maxConnectedUsers = 5,
    this.autoStopMinutes = defaultAutoStopMinutes,
    this.udpForwarding = true,
    this.dnsStrategy = RemoteShareHostDnsStrategy.autoFallback,
    this.customDnsServer = 'https://1.1.1.1/dns-query',
    this.tunnelProtocol = RemoteShareTunnelProtocol.auto,
    this.autoReconnectTunnel = true,
    this.bandwidthLimitMbps = 0,
    this.dataQuotaMb = 0,
    this.logLevel = 'warning',
  });

  /// 0 = Unlimited, otherwise 1..20 unique connected IPs.
  final int maxConnectedUsers;

  /// Strictly 5..705 minutes (5 minutes to 11 hours 45 minutes); defaults to 120 (2h).
  final int autoStopMinutes;

  final bool udpForwarding;
  final RemoteShareHostDnsStrategy dnsStrategy;
  final String customDnsServer;
  final RemoteShareTunnelProtocol tunnelProtocol;
  final bool autoReconnectTunnel;

  /// 0 = Unlimited, otherwise cap in Mbps at the local proxy layer.
  final int bandwidthLimitMbps;

  /// 0 = Unlimited, otherwise total session transfer cap in MB.
  final int dataQuotaMb;

  /// `none`, `error`, `warning`, `info`, `debug`.
  final String logLevel;

  static const int defaultAutoStopMinutes = 120; // 2 hours
  static const int minAutoStopMinutes = 5;
  static const int maxAutoStopMinutes = 705; // 11 hours 45 minutes
  static const List<int> autoStopPresets = <int>[5, 15, 30, 60, 120, 240, 480, 705];

  /// Normalizes an auto-stop duration strictly into `[5, 705]` minutes (5m to 11h 45m).
  /// Values `<= 0` fall back to [defaultAutoStopMinutes] (2h).
  static int normalizeAutoStopMinutes(int minutes) {
    if (minutes <= 0) return defaultAutoStopMinutes;
    return minutes.clamp(minAutoStopMinutes, maxAutoStopMinutes);
  }

  /// Human-readable label for [minutes] (e.g. `5m`, `2h`, `11h 45m`).
  static String formatAutoStopDuration(int minutes) {
    final m = normalizeAutoStopMinutes(minutes);
    if (m < 60) return '${m}m';
    final h = m ~/ 60;
    final rem = m % 60;
    return rem == 0 ? '${h}h' : '${h}h ${rem}m';
  }
  static const List<String> logLevels = <String>['none', 'error', 'warning', 'info', 'debug'];

  RemoteShareHostSettings copyWith({
    int? maxConnectedUsers,
    int? autoStopMinutes,
    bool? udpForwarding,
    RemoteShareHostDnsStrategy? dnsStrategy,
    String? customDnsServer,
    RemoteShareTunnelProtocol? tunnelProtocol,
    bool? autoReconnectTunnel,
    int? bandwidthLimitMbps,
    int? dataQuotaMb,
    String? logLevel,
  }) =>
      RemoteShareHostSettings(
        maxConnectedUsers: (maxConnectedUsers ?? this.maxConnectedUsers).clamp(0, 100),
        autoStopMinutes: normalizeAutoStopMinutes(autoStopMinutes ?? this.autoStopMinutes),
        udpForwarding: udpForwarding ?? this.udpForwarding,
        dnsStrategy: dnsStrategy ?? this.dnsStrategy,
        customDnsServer: customDnsServer ?? this.customDnsServer,
        tunnelProtocol: tunnelProtocol ?? this.tunnelProtocol,
        autoReconnectTunnel: autoReconnectTunnel ?? this.autoReconnectTunnel,
        bandwidthLimitMbps: (bandwidthLimitMbps ?? this.bandwidthLimitMbps).clamp(0, 10000),
        dataQuotaMb: (dataQuotaMb ?? this.dataQuotaMb).clamp(0, 1048576),
        logLevel: logLevels.contains(logLevel) ? logLevel! : this.logLevel,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'maxConnectedUsers': maxConnectedUsers,
        'autoStopMinutes': autoStopMinutes,
        'udpForwarding': udpForwarding,
        'dnsStrategy': dnsStrategy.wire,
        'customDnsServer': customDnsServer,
        'tunnelProtocol': tunnelProtocol.wire,
        'autoReconnectTunnel': autoReconnectTunnel,
        'bandwidthLimitMbps': bandwidthLimitMbps,
        'dataQuotaMb': dataQuotaMb,
        'logLevel': logLevel,
      };

  static RemoteShareHostSettings fromJson(Map<String, dynamic>? j) {
    if (j == null) return const RemoteShareHostSettings();
    final level = j['logLevel'] is String ? j['logLevel'] as String : 'warning';
    return RemoteShareHostSettings(
      maxConnectedUsers: (j['maxConnectedUsers'] is int ? j['maxConnectedUsers'] as int : 5).clamp(0, 100),
      autoStopMinutes: normalizeAutoStopMinutes(j['autoStopMinutes'] is int ? j['autoStopMinutes'] as int : defaultAutoStopMinutes),
      udpForwarding: j['udpForwarding'] is bool ? j['udpForwarding'] as bool : true,
      dnsStrategy: RemoteShareHostDnsStrategy.fromWire(j['dnsStrategy'] as String?),
      customDnsServer: j['customDnsServer'] is String && (j['customDnsServer'] as String).trim().isNotEmpty
          ? (j['customDnsServer'] as String).trim()
          : 'https://1.1.1.1/dns-query',
      tunnelProtocol: RemoteShareTunnelProtocol.fromWire(j['tunnelProtocol'] as String?),
      autoReconnectTunnel: j['autoReconnectTunnel'] is bool ? j['autoReconnectTunnel'] as bool : true,
      bandwidthLimitMbps: (j['bandwidthLimitMbps'] is int ? j['bandwidthLimitMbps'] as int : 0).clamp(0, 10000),
      dataQuotaMb: (j['dataQuotaMb'] is int ? j['dataQuotaMb'] as int : 0).clamp(0, 1048576),
      logLevel: logLevels.contains(level) ? level : 'warning',
    );
  }
}

/// Dedicated Guest-side advanced settings for Remote Share.
class RemoteShareGuestSettings {
  const RemoteShareGuestSettings({
    this.alwaysUseCleanIp = false,
    this.defaultCleanIp = '',
    this.defaultCleanPort = 443,
    this.showCleanIpModalOnFail = true,
    this.fragmentEnabled = true,
    this.fragmentPackets = 'tlshello',
    this.fragmentLength = '10-20',
    this.fragmentInterval = '10-20',
    this.utlsFingerprint = 'chrome',
    this.alpn = 'h2,http/1.1',
    this.allowInsecure = false,
    this.muxEnabled = false,
    this.muxConcurrency = 8,
    this.connectionMode = RemoteShareGuestConnectionMode.systemVpn,
    this.dnsMode = RemoteShareGuestDnsMode.doh,
    this.customDns = 'https://1.1.1.1/dns-query',
    this.bypassLan = true,
    this.connectionTimeoutSec = 12,
    this.healthCheckUrl = 'https://www.gstatic.com/generate_204',
  });

  final bool alwaysUseCleanIp;
  final String defaultCleanIp;
  final int defaultCleanPort;
  final bool showCleanIpModalOnFail;

  // Anti-DPI Fragment
  final bool fragmentEnabled;
  final String fragmentPackets;
  final String fragmentLength;
  final String fragmentInterval;

  // TLS & uTLS
  final String utlsFingerprint;
  final String alpn;
  final bool allowInsecure;

  // Multiplexing
  final bool muxEnabled;
  final int muxConcurrency;

  // Network, DNS & Routing
  final RemoteShareGuestConnectionMode connectionMode;
  final RemoteShareGuestDnsMode dnsMode;
  final String customDns;
  final bool bypassLan;
  final int connectionTimeoutSec;
  final String healthCheckUrl;

  static const List<String> utlsChoices = <String>[
    'chrome',
    'firefox',
    'safari',
    'ios',
    'android',
    'edge',
    'random',
  ];

  static const List<String> alpnChoices = <String>[
    'h2,http/1.1',
    'http/1.1',
    'h2',
  ];

  static const List<String> fragmentPacketChoices = <String>[
    'tlshello',
    '1-3',
    '1-5',
  ];

  RemoteShareGuestSettings copyWith({
    bool? alwaysUseCleanIp,
    String? defaultCleanIp,
    int? defaultCleanPort,
    bool? showCleanIpModalOnFail,
    bool? fragmentEnabled,
    String? fragmentPackets,
    String? fragmentLength,
    String? fragmentInterval,
    String? utlsFingerprint,
    String? alpn,
    bool? allowInsecure,
    bool? muxEnabled,
    int? muxConcurrency,
    RemoteShareGuestConnectionMode? connectionMode,
    RemoteShareGuestDnsMode? dnsMode,
    String? customDns,
    bool? bypassLan,
    int? connectionTimeoutSec,
    String? healthCheckUrl,
  }) =>
      RemoteShareGuestSettings(
        alwaysUseCleanIp: alwaysUseCleanIp ?? this.alwaysUseCleanIp,
        defaultCleanIp: defaultCleanIp ?? this.defaultCleanIp,
        defaultCleanPort: (defaultCleanPort ?? this.defaultCleanPort).clamp(1, 65535),
        showCleanIpModalOnFail: showCleanIpModalOnFail ?? this.showCleanIpModalOnFail,
        fragmentEnabled: fragmentEnabled ?? this.fragmentEnabled,
        fragmentPackets: fragmentPackets ?? this.fragmentPackets,
        fragmentLength: fragmentLength ?? this.fragmentLength,
        fragmentInterval: fragmentInterval ?? this.fragmentInterval,
        utlsFingerprint: utlsChoices.contains(utlsFingerprint) ? utlsFingerprint! : this.utlsFingerprint,
        alpn: alpnChoices.contains(alpn) ? alpn! : this.alpn,
        allowInsecure: allowInsecure ?? this.allowInsecure,
        muxEnabled: muxEnabled ?? this.muxEnabled,
        muxConcurrency: (muxConcurrency ?? this.muxConcurrency).clamp(1, 64),
        connectionMode: connectionMode ?? this.connectionMode,
        dnsMode: dnsMode ?? this.dnsMode,
        customDns: customDns ?? this.customDns,
        bypassLan: bypassLan ?? this.bypassLan,
        connectionTimeoutSec: (connectionTimeoutSec ?? this.connectionTimeoutSec).clamp(3, 60),
        healthCheckUrl: healthCheckUrl ?? this.healthCheckUrl,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'alwaysUseCleanIp': alwaysUseCleanIp,
        'defaultCleanIp': defaultCleanIp,
        'defaultCleanPort': defaultCleanPort,
        'showCleanIpModalOnFail': showCleanIpModalOnFail,
        'fragmentEnabled': fragmentEnabled,
        'fragmentPackets': fragmentPackets,
        'fragmentLength': fragmentLength,
        'fragmentInterval': fragmentInterval,
        'utlsFingerprint': utlsFingerprint,
        'alpn': alpn,
        'allowInsecure': allowInsecure,
        'muxEnabled': muxEnabled,
        'muxConcurrency': muxConcurrency,
        'connectionMode': connectionMode.wire,
        'dnsMode': dnsMode.wire,
        'customDns': customDns,
        'bypassLan': bypassLan,
        'connectionTimeoutSec': connectionTimeoutSec,
        'healthCheckUrl': healthCheckUrl,
      };

  static RemoteShareGuestSettings fromJson(Map<String, dynamic>? j) {
    if (j == null) return const RemoteShareGuestSettings();
    String s(String k, String d) =>
        j[k] is String && (j[k] as String).trim().isNotEmpty ? (j[k] as String).trim() : d;
    final fp = s('utlsFingerprint', 'chrome');
    final alpnVal = s('alpn', 'h2,http/1.1');
    return RemoteShareGuestSettings(
      alwaysUseCleanIp: j['alwaysUseCleanIp'] is bool ? j['alwaysUseCleanIp'] as bool : false,
      defaultCleanIp: j['defaultCleanIp'] is String ? (j['defaultCleanIp'] as String).trim() : '',
      defaultCleanPort: (j['defaultCleanPort'] is int ? j['defaultCleanPort'] as int : 443).clamp(1, 65535),
      showCleanIpModalOnFail: j['showCleanIpModalOnFail'] is bool ? j['showCleanIpModalOnFail'] as bool : true,
      fragmentEnabled: j['fragmentEnabled'] is bool ? j['fragmentEnabled'] as bool : true,
      fragmentPackets: s('fragmentPackets', 'tlshello'),
      fragmentLength: s('fragmentLength', '10-20'),
      fragmentInterval: s('fragmentInterval', '10-20'),
      utlsFingerprint: utlsChoices.contains(fp) ? fp : 'chrome',
      alpn: alpnChoices.contains(alpnVal) ? alpnVal : 'h2,http/1.1',
      allowInsecure: j['allowInsecure'] is bool ? j['allowInsecure'] as bool : false,
      muxEnabled: j['muxEnabled'] is bool ? j['muxEnabled'] as bool : false,
      muxConcurrency: (j['muxConcurrency'] is int ? j['muxConcurrency'] as int : 8).clamp(1, 64),
      connectionMode: RemoteShareGuestConnectionMode.fromWire(j['connectionMode'] as String?),
      dnsMode: RemoteShareGuestDnsMode.fromWire(j['dnsMode'] as String?),
      customDns: s('customDns', 'https://1.1.1.1/dns-query'),
      bypassLan: j['bypassLan'] is bool ? j['bypassLan'] as bool : true,
      connectionTimeoutSec: (j['connectionTimeoutSec'] is int ? j['connectionTimeoutSec'] as int : 12).clamp(3, 60),
      healthCheckUrl: s('healthCheckUrl', 'https://www.gstatic.com/generate_204'),
    );
  }
}

/// Complete persistent settings bundle for Remote Share.
class RemoteShareSettings {
  const RemoteShareSettings({
    this.host = const RemoteShareHostSettings(),
    this.guest = const RemoteShareGuestSettings(),
  });

  final RemoteShareHostSettings host;
  final RemoteShareGuestSettings guest;

  static const String _prefKey = 'oryvex_remote_share_settings_v1';
  static const String _dbName = 'remote_share_settings';

  RemoteShareSettings copyWith({
    RemoteShareHostSettings? host,
    RemoteShareGuestSettings? guest,
  }) =>
      RemoteShareSettings(
        host: host ?? this.host,
        guest: guest ?? this.guest,
      );

  static RemoteShareSettings defaults() => const RemoteShareSettings();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'schema': 1,
        'host': host.toJson(),
        'guest': guest.toJson(),
      };

  static RemoteShareSettings fromJson(Map<String, dynamic> j) => RemoteShareSettings(
        host: RemoteShareHostSettings.fromJson(j['host'] is Map<String, dynamic> ? j['host'] as Map<String, dynamic> : null),
        guest: RemoteShareGuestSettings.fromJson(j['guest'] is Map<String, dynamic> ? j['guest'] as Map<String, dynamic> : null),
      );

  Future<void> save() async {
    final encoded = jsonEncode(toJson());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, encoded);
    } catch (_) {}
    try {
      await OryvexDb.writeRaw(_dbName, encoded);
    } catch (_) {}
  }

  static Future<RemoteShareSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return RemoteShareSettings.fromJson(decoded);
        }
      }
    } catch (_) {}
    return RemoteShareSettings.defaults();
  }
}
