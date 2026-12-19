import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'args.dart';
import 'astral_engine.dart';
import 'backend.dart';
import 'network_config_service.dart';
import 'country_names.dart';
import 'discord_rpc.dart';
import 'dns_engine.dart';
import 'xray_engine.dart';
import 'errors.dart';
import 'history.dart';
import 'https_client.dart';
import 'log_line.dart';
import 'network_memory.dart';
import 'port_conflict.dart';
import 'ports.dart';
import 'settings.dart';
import 'veylo_engine.dart';
import 'steps.dart';
import 'tor_exits.dart';
import 'win_dns_backup.dart';
import 'win_proxy.dart';
import 'win_startup.dart';

enum CoreState { stopped, starting, connecting, connected, reconnecting, stopping }

extension CoreStateText on CoreState {
  /// The big headline on the Connect page.
  String get headline => switch (this) {
        CoreState.stopped => 'Not Connected.',
        CoreState.starting => 'Getting Ready.',
        CoreState.connecting => 'Finding a Route.',
        CoreState.connected => 'Connected.',
        CoreState.reconnecting => 'Reconnecting.',
        CoreState.stopping => 'Disconnecting.',
      };

  String get label => switch (this) {
        CoreState.stopped => 'Off',
        CoreState.starting => 'Starting',
        CoreState.connecting => 'Connecting',
        CoreState.connected => 'Connected',
        CoreState.reconnecting => 'Reconnecting',
        CoreState.stopping => 'Stopping',
      };

  bool get busy =>
      this == CoreState.starting ||
      this == CoreState.connecting ||
      this == CoreState.reconnecting ||
      this == CoreState.stopping;
}

/// The one place app state lives. Turns the core's log stream into state a person can read.
///
/// Every connection is a session with its own id. Events that belong to an older session are
/// dropped, starts and stops never overlap, and a new start waits until the previous core has
/// let go of its ports. That is what makes Connect / Disconnect / Connect work every time.
class CoreController extends ChangeNotifier {
  CoreController(this.backend) : plan = ConnectionPlan.of(CoreSettings(), android: backend.isAndroid);

  final CoreBackend backend;
  final VeyloNetworkMonitor veyloMonitor = VeyloNetworkMonitor();
  late final DiscordRpcService discordRpc = DiscordRpcService(
    onStatusChanged: () {
      if (!_disposed) notifyListeners();
    },
    onLog: (level, message) {
      if (_disposed) return;
      final ts = DateTime.now().toUtc().toIso8601String();
      _ingest('[$ts $level  discord_rpc] $message');
    },
  );

  CoreSettings settings = CoreSettings();
  CoreState state = CoreState.stopped;
  ConnectionPlan plan;

  final List<LogLine> logs = <LogLine>[];
  static const maxLogs = 2000;

  /// Bumped on every change to [logs], so views can tell cheaply whether to rebuild.
  int logRevision = 0;

  String? edge;
  String up = '0 B';
  String down = '0 B';
  String? coreUptime;
  DateTime? connectedAt;
  String? lastError;
  bool vpnUp = false;
  bool settingsDirty = false;

  /// Connected exit location details resolved live through the active VPN tunnel.
  String? connectedCountryCode;
  bool locationUnavailable = false;
  String? connectedCountryLabel;
  String? connectedCity;
  String? connectedIsp;
  String? connectedIp;
  double? connectedLat;
  double? connectedLon;
  bool _resolvingLocation = false;
  bool get locationBusy => _resolvingLocation;

  /// Maps Cloudflare edge IATA datacenter codes (`colo`) to real exit country, city & coordinates.
  static const Map<String, (String, String, double, double)> _cfColoGeo =
      <String, (String, String, double, double)>{
    // Europe
    'FRA': ('de', 'Frankfurt', 50.1109, 8.6821),
    'DUS': ('de', 'Düsseldorf', 51.2277, 6.7735),
    'MUC': ('de', 'Munich', 48.1351, 11.5820),
    'HAM': ('de', 'Hamburg', 53.5511, 9.9937),
    'TXL': ('de', 'Berlin', 52.5200, 13.4050),
    'BER': ('de', 'Berlin', 52.5200, 13.4050),
    'STR': ('de', 'Stuttgart', 48.7758, 9.1829),
    'AMS': ('nl', 'Amsterdam', 52.3676, 4.9041),
    'LHR': ('gb', 'London', 51.5074, -0.1278),
    'MAN': ('gb', 'Manchester', 53.4808, -2.2426),
    'EDI': ('gb', 'Edinburgh', 55.9533, -3.1883),
    'CDG': ('fr', 'Paris', 48.8566, 2.3522),
    'MRS': ('fr', 'Marseille', 43.2965, 5.3698),
    'LYS': ('fr', 'Lyon', 45.7640, 4.8357),
    'ARN': ('se', 'Stockholm', 59.3293, 18.0686),
    'GOT': ('se', 'Gothenburg', 57.7089, 11.9746),
    'HEL': ('fi', 'Helsinki', 60.1699, 24.9384),
    'OSL': ('no', 'Oslo', 59.9139, 10.7522),
    'CPH': ('dk', 'Copenhagen', 55.6761, 12.5683),
    'VIE': ('at', 'Vienna', 48.2082, 16.3738),
    'ZRH': ('ch', 'Zurich', 47.3769, 8.5417),
    'GVA': ('ch', 'Geneva', 46.2044, 6.1432),
    'BRU': ('be', 'Brussels', 50.8503, 4.3517),
    'LUX': ('lu', 'Luxembourg', 49.6116, 6.1319),
    'KEF': ('is', 'Reykjavik', 64.1466, -21.9426),
    'WAW': ('pl', 'Warsaw', 52.2297, 21.0122),
    'PRG': ('cz', 'Prague', 50.0755, 14.4378),
    'BUD': ('hu', 'Budapest', 47.4979, 19.0402),
    'OTP': ('ro', 'Bucharest', 44.4268, 26.1025),
    'SOF': ('bg', 'Sofia', 42.6977, 23.3219),
    'ATH': ('gr', 'Athens', 37.9838, 23.7275),
    'MXP': ('it', 'Milan', 45.4642, 9.1900),
    'FCO': ('it', 'Rome', 41.9028, 12.4964),
    'MAD': ('es', 'Madrid', 40.4168, -3.7038),
    'BCN': ('es', 'Barcelona', 41.3874, 2.1686),
    'LIS': ('pt', 'Lisbon', 38.7223, -9.1393),
    'DUB': ('ie', 'Dublin', 53.3498, -6.2603),
    'RIX': ('lv', 'Riga', 56.9496, 24.1052),
    'TLL': ('ee', 'Tallinn', 59.4370, 24.7536),
    'VNO': ('lt', 'Vilnius', 54.6872, 25.2797),
    'ZAG': ('hr', 'Zagreb', 45.8150, 15.9819),
    'BEG': ('rs', 'Belgrade', 44.7866, 20.4489),
    'KBP': ('ua', 'Kyiv', 50.4501, 30.5234),
    // Middle East & Caucasus
    'IST': ('tr', 'Istanbul', 41.0082, 28.9784),
    'DXB': ('ae', 'Dubai', 25.2048, 55.2708),
    'BAH': ('bh', 'Manama', 26.2285, 50.5860),
    'DOH': ('qa', 'Doha', 25.2854, 51.5310),
    'MCT': ('om', 'Muscat', 23.5880, 58.3829),
    'KWI': ('kw', 'Kuwait City', 29.3759, 47.9774),
    'RUH': ('sa', 'Riyadh', 24.7136, 46.6753),
    'JED': ('sa', 'Jeddah', 21.4858, 39.1925),
    'AMM': ('jo', 'Amman', 31.9454, 35.9284),
    'EVN': ('am', 'Yerevan', 40.1792, 44.4991),
    'TBS': ('ge', 'Tbilisi', 41.7151, 44.8271),
    'GYD': ('az', 'Baku', 40.4093, 49.8671),
    'ALA': ('kz', 'Almaty', 43.2220, 76.8512),
    'CAI': ('eg', 'Cairo', 30.0444, 31.2357),
    'TLV': ('il', 'Tel Aviv', 32.0853, 34.7818),
    // North America
    'IAD': ('us', 'Ashburn', 39.0438, -77.4874),
    'EWR': ('us', 'Newark', 40.7357, -74.1724),
    'JFK': ('us', 'New York', 40.7128, -74.0060),
    'BOS': ('us', 'Boston', 42.3601, -71.0589),
    'ORD': ('us', 'Chicago', 41.8781, -87.6298),
    'ATL': ('us', 'Atlanta', 33.7490, -84.3880),
    'MIA': ('us', 'Miami', 25.7617, -80.1918),
    'DFW': ('us', 'Dallas', 32.7767, -96.7970),
    'IAH': ('us', 'Houston', 29.7604, -95.3698),
    'DEN': ('us', 'Denver', 39.7392, -104.9903),
    'PHX': ('us', 'Phoenix', 33.4484, -112.0740),
    'LAX': ('us', 'Los Angeles', 34.0522, -118.2437),
    'SJC': ('us', 'San Jose', 37.3382, -121.8863),
    'SEA': ('us', 'Seattle', 47.6062, -122.3321),
    'CLT': ('us', 'Charlotte', 35.2271, -80.8431),
    'DTW': ('us', 'Detroit', 42.3314, -83.0458),
    'MSP': ('us', 'Minneapolis', 44.9778, -93.2650),
    'YYZ': ('ca', 'Toronto', 43.6532, -79.3832),
    'YUL': ('ca', 'Montreal', 45.5017, -73.5673),
    'YVR': ('ca', 'Vancouver', 49.2827, -123.1207),
    'MEX': ('mx', 'Mexico City', 19.4326, -99.1332),
    // Asia-Pacific & South America & Africa
    'SIN': ('sg', 'Singapore', 1.3521, 103.8198),
    'HKG': ('hk', 'Hong Kong', 22.3193, 114.1694),
    'TPE': ('tw', 'Taipei', 25.0330, 121.5654),
    'NRT': ('jp', 'Tokyo', 35.6762, 139.6503),
    'KIX': ('jp', 'Osaka', 34.6937, 135.5023),
    'ICN': ('kr', 'Seoul', 37.5665, 126.9780),
    'BOM': ('in', 'Mumbai', 19.0760, 72.8777),
    'DEL': ('in', 'New Delhi', 28.6139, 77.2090),
    'MAA': ('in', 'Chennai', 13.0827, 80.2707),
    'BLR': ('in', 'Bengaluru', 12.9716, 77.5946),
    'KUL': ('my', 'Kuala Lumpur', 3.1390, 101.6869),
    'BKK': ('th', 'Bangkok', 13.7563, 100.5018),
    'CGK': ('id', 'Jakarta', -6.2088, 106.8456),
    'MNL': ('ph', 'Manila', 14.5995, 120.9842),
    'SGN': ('vn', 'Ho Chi Minh City', 10.8231, 106.6297),
    'SYD': ('au', 'Sydney', -33.8688, 151.2093),
    'MEL': ('au', 'Melbourne', -37.8136, 144.9631),
    'BNE': ('au', 'Brisbane', -27.4698, 153.0251),
    'AKL': ('nz', 'Auckland', -36.8485, 174.7633),
    'GRU': ('br', 'São Paulo', -23.5505, -46.6333),
    'EZE': ('ar', 'Buenos Aires', -34.6037, -58.3816),
    'SCL': ('cl', 'Santiago', -33.4489, -70.6693),
    'BOG': ('co', 'Bogotá', 4.7110, -74.0721),
    'JNB': ('za', 'Johannesburg', -26.2041, 28.0473),
    'CPT': ('za', 'Cape Town', -33.9249, 18.4241),
  };

  /// Live round-trip ping in milliseconds through the active connection (all protocols).
  int? pingMs;
  bool pingBusy = false;
  DateTime? pingAt;
  bool testingRealConnection = false;
  bool? lastRealTestPassed;
  int? lastRealTestMs;
  String? lastRealTestHost;
  final List<int> pingSamples = <int>[];
  Timer? _pingTimer;
  bool _verifying = false;
  int? _coreVerifiedMs;
  String? _astralTraceIp;
  String? _astralTraceCc;
  String? _astralTraceColo;
  int _consecutivePingFails = 0;
  int _stallReconnects = 0;
  static const int _maxStallReconnects = 3;
  String? _connectedNetworkKey;
  int _astralCarrierRotationOffset = 0;

  /// Cached count of Fox accounts and revision counter so the Connect button and FoxControls stay in sync.
  int? foxAccountCount;
  int foxAccountsRevision = 0;

  /// Download and upload rate in bytes per second, newest last, for the live graph.
  final List<double> downRate = <double>[];
  final List<double> upRate = <double>[];
  static const _rateSamples = 48;

  /// Bumped for every new rate sample (the graphs animate the newest point in).
  int rateTick = 0;

  /// When the stage the Connect page is showing began, for its "taking a while" hint.
  DateTime? stageSince;
  String? _stageId;
  double? _lastUpBytes;
  double? _lastDownBytes;
  DateTime? _lastStatsAt;

  StreamSubscription<BackendEvent>? _sub;
  Timer? _notifyTimer;
  int _run = 0;
  bool _busy = false;
  bool _cancelRequested = false;
  bool _disposed = false;

  // --- Auto ---------------------------------------------------------------------------------

  /// The protocol the running (or last) attempt uses. In Auto it changes as Auto moves on.
  String? activeProtocol;

  /// Which entry of [_autoOrderForRun] Auto is on.
  int autoIndex = 0;
  int _autoCascadeStage = 0;
  List<String> _autoOrderForRun = Choices.autoOrder;
  Timer? _attemptTimer;
  bool _switching = false;

  /// Current 1-based connection attempt (1..maxConnectAttempts) for automatic retry on failure.
  static const int maxConnectAttempts = 5;
  int connectAttempt = 0;

  /// Concrete carrier currently in use when Astral Carrier Protocol is set to `auto`.
  String? activeAstralCarrier;

  // --- Auto reconnect -------------------------------------------------------------------------

  Timer? _reconnectTimer;
  int _reconnectTries = 0;
  static const _maxReconnectTries = 5;

  /// Waiting to bring a dropped connection back (shown on the Connect page).
  bool get reconnectPending => _reconnectTimer != null;

  // --- Tor exits (Windows and Android) --------------------------------------------------------

  /// The countries Tor can leave from: the bundled list until the core reports the directory it
  /// fetched through Tor, which is then saved for the next start.
  TorExitDirectory torExits = TorExitDirectory.bundled();

  /// The exit the running Tor proxy settled on: 'auto' or a lowercase country code.
  String? torExitInUse;

  /// Number of failed attempts to reach an exit node during the current connect run.
  int exitNodeFailCount = 0;

  /// Monotonically incremented once per run when [exitNodeFailCount] reaches 5,
  /// prompting the UI to present a custom diagnostic modal.
  int exitNodeFailModalVersion = 0;

  /// Label of the exit country or route that failed after 5 attempts.
  String? exitNodeFailTarget;

  bool _exitNodeModalTriggered = false;

  /// Monotonically incremented when a local port (e.g. 127.0.0.1:1819) is detected as already
  /// in use, prompting the UI to open the custom Port Conflict modal.
  int portConflictModalVersion = 0;

  /// The conflicting port number for the active port-in-use error, if any.
  int? portConflictPort;

  /// The host:port label (e.g. "127.0.0.1:1819") for the active port conflict.
  String? portConflictAddress;

  /// Raw error text associated with the active port conflict.
  String? portConflictRawError;

  bool _portConflictModalTriggered = false;

  /// True while [lastError] corresponds to a detected local port conflict.
  bool get hasPortConflict => portConflictPort != null && lastError != null;

  /// How long the chosen exit took to answer, when the core measured it.
  int? torExitMs;

  /// Live Direct / DNS race state & results.
  bool dnsRacing = false;
  List<DnsRaceResult> dnsRaceResults = const <DnsRaceResult>[];
  String? activeDnsLabel;

  /// Live Xray server latency cache (profileId -> ms; -1 = timeout/failed).
  final Map<String, int> xrayPings = <String, int>{};
  /// Live Xray server download speed cache (profileId -> MB/s; 0 = skipped/failed).
  final Map<String, double> xraySpeeds = <String, double>{};
  bool xrayPinging = false;
  XrayTestMode? xrayTestMode;
  int xrayTestDone = 0;
  int xrayTestTotal = 0;
  XrayTestCancelToken? _xrayCancelToken;
  bool xraySubBusy = false;
  String? activeXrayLabel;

  // --- History --------------------------------------------------------------------------------

  /// Past sessions and lifetime totals (local only, see Settings > Privacy).
  SessionHistory history = SessionHistory();

  /// The session that is up right now, folded into [history] when it ends.
  SessionRecord? _session;

  /// Exact bytes the running core has moved, from its newest stats line.
  double sessionUpBytes = 0;
  double sessionDownBytes = 0;

  /// Live Bypass anti-poisoning and learned strategy cache telemetry.
  int bypassPoisonedBlocked = 0;
  int bypassCacheHits = 0;
  int bypassCachedStrategies = 0;
  int bypassDohMs = 0;
  String bypassActiveProfile = 'balanced';

  // "[=] up 1.2 MiB down 8.4 MiB uptime 00:03:02 bytes 1258291 8808038 [rate 1024 4096]".
  static final _stats = RegExp(
    r'\[=\] up (.+?) down (.+?) uptime ((?:\d+d )?\d+:\d{2}:\d{2})(?: bytes (\d+) (\d+))?(?: rate (\d+) (\d+))?\s*$',
  );
  static final _edgePatterns = <RegExp>[
    RegExp(r'using cloudflare edge (\S+)'),
    RegExp(r'selected WireGuard endpoint (\S+)'),
    RegExp(r'using forced peer (\S+)'),
    RegExp(r'cached gateway (\S+) still works'),
    RegExp(r'cached endpoint (\S+) still works'),
    RegExp(r'the assigned endpoint (\S+) works'),
    RegExp(r'gool ready: masque (\S+)'),
    RegExp(r'masque-in-masque ready: (\S+)'),
    RegExp(r'using fox gateway (\S+)'),
  ];
  static final _countryPattern = RegExp(
    r'\[\+\] connected country ([a-zA-Z]{2})(?:\s*\(([^)]+)\))?',
  );

  bool get isActive => state != CoreState.stopped;

  /// Auto is picking the protocol for this connection.
  bool get isAuto => settings.protocol == 'auto';

  /// Tor is in play: as the whole route, or as the extra exit carried by the tunnel.
  bool get usesTor => !settings.foxOnly && (settings.torOnly || settings.towixOnly || settings.umbraOnly || settings.chain == 'tor');

  /// The protocol to show: the one in use, or the one that will be tried first.
  String get routeProtocol => activeProtocol ?? (isAuto ? Choices.autoOrder.first : settings.protocol);

  /// The 2-letter lowercase ISO country code for the active connection (when known).
  String? get effectiveCountryCode {
    final cc = connectedCountryCode;
    if (cc != null && isCountryCode(cc)) return cc.toLowerCase();
    if (usesTor) {
      final inUse = torExitInUse;
      if (inUse != null && isCountryCode(inUse)) return inUse.toLowerCase();
      final wanted = settings.torExit;
      if (isCountryCode(wanted)) return wanted.toLowerCase();
    }
    return null;
  }

  /// Human-readable country name for [effectiveCountryCode].
  String? get effectiveCountryName {
    final cc = effectiveCountryCode;
    if (cc == null) return null;
    if (cc == connectedCountryCode &&
        connectedCountryLabel != null &&
        connectedCountryLabel!.trim().isNotEmpty) {
      return connectedCountryLabel!.trim();
    }
    return countryName(cc);
  }

  /// Gateway / endpoint string for the Gateway card. Always shows a meaningful value when connected.
  String get displayGateway {
    final e = edge?.trim();
    if (e != null && e.isNotEmpty) return e;
    if (state == CoreState.connected || state == CoreState.reconnecting) {
      if (settings.foxOnly) return '127.0.0.1:${settings.socksPort}';
      if (settings.towixOnly) {
        final cc = effectiveCountryCode;
        if (cc != null) {
          final ms = torExitMs != null ? ' · $torExitMs ms' : '';
          return 'Towix ${cc.toUpperCase()}$ms';
        }
        return 'Towix Core';
      }
      if (settings.torOnly) {
        final cc = effectiveCountryCode;
        if (cc != null) {
          final ms = torExitMs != null ? ' · $torExitMs ms' : '';
          return 'Tor ${cc.toUpperCase()}$ms';
        }
        return 'Tor network';
      }
      if (settings.xrayOnly) {
        if (activeXrayLabel != null && activeXrayLabel!.isNotEmpty) return 'Xray · $activeXrayLabel';
        final sel = selectedXrayProfile;
        return sel != null ? 'Xray · ${sel.name}' : 'Xray · Auto';
      }
      if (settings.dnsOnly) {
        if (activeDnsLabel != null && activeDnsLabel!.isNotEmpty) return 'DNS · $activeDnsLabel';
        final p = settings.dnsPrimary.trim();
        if (p.isNotEmpty) return 'DNS · $p';
        return 'Direct DNS';
      }
      if (settings.veyloOnly) {
        final proto = VeyloCatalog.dnsProtocols[settings.veyloDnsProtocol] ?? 'DoH';
        return 'Veylo · $proto';
      }
      if (settings.bypassOnly) {
        final dns = settings.dns.trim();
        if (dns.isEmpty) return 'Direct';
        return 'Direct · ${dns.split(',').first.trim()}';
      }
      return '127.0.0.1:${settings.socksPort}';
    }
    return '—';
  }

  /// Loads installed apps on Android for Veylo's Per-App Firewall.
  Future<List<VeyloAppInfo>> listInstalledApps() async {
    final raw = await backend.listInstalledApps();
    return raw.map(VeyloAppInfo.fromMap).where((a) => a.packageName.isNotEmpty).toList();
  }

  /// Adds or removes [domain] from Veylo's custom denylist (1-click block in Live Monitor).
  Future<void> toggleVeyloBlockDomain(String domain) async {
    final d = domain.trim().toLowerCase();
    if (d.isEmpty) return;
    await updateSettings((s) {
      final deny = s.veyloCustomDenylist
          .split(RegExp(r'[\s,;]+'))
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toSet();
      final allow = s.veyloCustomAllowlist
          .split(RegExp(r'[\s,;]+'))
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toSet();
      if (deny.contains(d)) {
        deny.remove(d);
      } else {
        deny.add(d);
        allow.remove(d);
      }
      s.veyloCustomDenylist = (deny.toList()..sort()).join('\n');
      s.veyloCustomAllowlist = (allow.toList()..sort()).join('\n');
    });
  }

  /// Updates the cached Fox account count and notifies listeners.
  void updateFoxAccountCount(int count, {bool bumpRevision = false}) {
    final changed = foxAccountCount != count || bumpRevision;
    foxAccountCount = count;
    if (bumpRevision) foxAccountsRevision++;
    if (changed) _notify();
  }

  /// Checks whether at least one Firefox Account is configured in the Fox service.
  Future<bool> hasFoxAccount({bool refresh = true}) async {
    if (!refresh && foxAccountCount != null) {
      return foxAccountCount! > 0;
    }
    try {
      final res = await backend.foxRequest('GET', '/api/accounts');
      final list = res['accounts'];
      if (list is List) {
        updateFoxAccountCount(list.length);
        return list.isNotEmpty;
      }
    } catch (_) {
      // If cached count is known, fall back to it; otherwise treat as 0 so modal can guide user.
      if (foxAccountCount != null) return foxAccountCount! > 0;
    }
    return false;
  }

  /// "Auto · MASQUE over HTTP/3 (2 of 4)", "WireGuard", "Tor · fastest exit".
  String get routeLabel {
    final s = settings;
    if (s.foxOnly) return 'Fox · Firefox Account VPN';
    if (s.xrayOnly) {
      final sel = selectedXrayProfile;
      final label = activeXrayLabel ?? sel?.name ?? 'Auto (Fastest)';
      return 'Xray · $label';
    }
    if (s.dnsOnly) {
      final label = activeDnsLabel ?? (s.dnsPrimary.trim().isNotEmpty ? s.dnsPrimary.trim() : 'Auto fastest');
      return 'DNS · $label';
    }
    if (s.veyloOnly) return 'Veylo · serverless shield (${VeyloCatalog.dnsProtocols[s.veyloDnsProtocol] ?? 'DoH'})';
    if (s.astralOnly) {
      const labels = <String, String>{'masque': 'MASQUE', 'wg': 'WireGuard', 'gool': 'Gool', 'mim': 'MIM'};
      final car = s.astralCarrier == 'auto'
          ? (activeAstralCarrier != null ? 'Auto · ${labels[activeAstralCarrier] ?? 'MASQUE'}' : 'Auto')
          : (labels[s.astralCarrier] ?? 'MASQUE');
      final reg = s.astralRegion.trim().isEmpty ? 'Auto' : s.astralRegion.trim().toUpperCase();
      final retryTag = (connectAttempt > 1 && state != CoreState.connected && state != CoreState.stopped)
          ? ' · Attempt $connectAttempt/$maxConnectAttempts'
          : '';
      return 'Astral Core · $car ($reg)$retryTag';
    }
    if (s.umbraOnly) {
      const labels = <String, String>{'masque': 'MASQUE', 'wg': 'WireGuard', 'gool': 'Gool', 'mim': 'MIM'};
      final car = s.umbraCarrier == 'auto' ? 'Auto' : (labels[s.umbraCarrier] ?? 'Auto');
      final exit = switch (s.torExit) {
        'auto' => 'Automatic exit',
        'fastest' => 'Fastest exit',
        _ => 'Exit in ${torExits.nameOf(s.torExit)}',
      };
      return 'Umbra · $car ($exit)';
    }
    if (s.bypassOnly) return 'Bypass · direct, packets reshaped';
    if (s.towixOnly) {
      final exit = switch (s.torExit) {
        'auto' => 'Automatic exit',
        'fastest' => 'Fastest exit',
        _ => 'Exit in ${torExits.nameOf(s.torExit)}',
      };
      return 'Towix · $exit';
    }
    if (s.torOnly) {
      final exit = switch (s.torExit) {
        'auto' => 'Automatic exit',
        'fastest' => 'Fastest exit',
        _ => 'Exit in ${torExits.nameOf(s.torExit)}',
      };
      return 'Tor · $exit';
    }
    final shown = routeProtocol;
    final carrier = usesMasqueCarrier(shown) ? ' over ${Choices.transports[s.transport]}' : '';
    final step = autoStepLabel;
    return isAuto
        ? 'Auto · ${Choices.protocolLong(shown)}$carrier${step == null ? '' : ' ($step)'}'
        : '${Choices.protocolLong(shown)}$carrier';
  }

  /// "2 of 4" while Auto is working through its list.
  String? get autoStepLabel =>
      isAuto && activeProtocol != null && state != CoreState.stopped
          ? '${autoIndex + 1} of ${_autoOrderForRun.length}'
          : null;

  /// hh:mm:ss since the tunnel came up, ticking locally between the core's stats lines.
  String get uptime {
    if (coreUptime != null && coreUptime!.isNotEmpty && state == CoreState.connected && connectedAt == null) {
      return coreUptime!;
    }
    final at = connectedAt;
    if (at == null || state != CoreState.connected) return coreUptime ?? '—';
    final d = DateTime.now().difference(at);
    String two(int v) => v.toString().padLeft(2, '0');
    final days = d.inDays;
    final hms = '${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return days > 0 ? '${days}d $hms' : hms;
  }

  static Duration? _parseUptimeDuration(String raw) {
    final m = RegExp(r'^(?:(\d+)d\s+)?(\d+):(\d{2}):(\d{2})$').firstMatch(raw.trim());
    if (m == null) return null;
    final days = int.tryParse(m.group(1) ?? '0') ?? 0;
    final hours = int.tryParse(m.group(2) ?? '0') ?? 0;
    final minutes = int.tryParse(m.group(3) ?? '0') ?? 0;
    final seconds = int.tryParse(m.group(4) ?? '0') ?? 0;
    return Duration(days: days, hours: hours, minutes: minutes, seconds: seconds);
  }

  /// The power button may be pressed: never while a stop is being carried out.
  bool get canToggle => true;

  Future<void> init() async {
    settings = await CoreSettings.load();
    plan = ConnectionPlan.of(settings, android: backend.isAndroid);
    torExits = await TorExitDirectory.load();
    unawaited(TorExitDirectory.fetchRemote().then((remote) {
      if (_disposed) return;
      if (remote != null && remote.countries.isNotEmpty) {
        torExits = remote;
        unawaited(remote.save());
        notifyListeners();
      }
    }));
    history = await SessionHistory.load();
    _syncDiscordRpc();
    if (Platform.isWindows) {
      if (WinProxy.hasBackup) {
        _gui(WinProxy.restore()
            ? '[gui] restored the Windows proxy settings saved by the previous run'
            : '[gui] could not restore the previous Windows proxy; recovery settings were kept');
      }
      if (WinDnsBackup.hasBackup) {
        final dnsRestored = await WinDnsBackup.restore();
        _gui(dnsRestored
            ? '[gui] restored the Windows DNS settings saved by the previous run'
            : '[gui] could not restore the previous Windows DNS; recovery settings were kept');
      }
      final atStartup = WinStartup.isEnabled();
      if (atStartup != settings.launchAtStartup) {
        settings.launchAtStartup = atStartup;
        await settings.save();
      }
    }
    _sub = backend.events.listen(_onEvent);
    await syncWithBackend();
    _notify();
    if (settings.autoConnect && state == CoreState.stopped) {
      _gui('[gui] connect on launch is on: connecting');
      unawaited(start());
    }
  }


  bool _syncing = false;

  /// Reconciles Flutter UI state with the live native service (essential on Android when the
  /// user connects or disconnects via the Quick Settings tile or notification shade).
  Future<void> syncWithBackend() async {
    if (_disposed || _syncing || _busy) return;
    _syncing = true;
    try {
      final st = await backend.status();
      if (_disposed) return;
      if (st.running) {
        final isNewSession = state == CoreState.stopped || (st.run != 0 && st.run != _run);
        if (isNewSession) {
          _cancelReconnect();
          _run = st.run;
          lastError = null;
          edge = null;
          coreUptime = null;
          connectedAt = null;
          connectedCountryCode = null;
          connectedCountryLabel = null;
          _resolvingLocation = false;
          state = CoreState.connecting;
          vpnUp = st.vpnUp;
          plan = ConnectionPlan.of(settings, android: backend.isAndroid)..begin();
          for (final l in st.lines) {
            _ingest(l);
          }
          plan.vpn(vpnUp);
          if (plan.ready || coreUptime != null || vpnUp) {
            state = CoreState.connected;
            final d = coreUptime != null ? _parseUptimeDuration(coreUptime!) : null;
            connectedAt ??= d != null ? DateTime.now().subtract(d) : DateTime.now();
            _openSession();
            unawaited(_resolveConnectedLocation(_run));
          }
          _notify();
        } else {
          final vpnChanged = vpnUp != st.vpnUp;
          vpnUp = st.vpnUp;
          plan.vpn(vpnUp);
          if (vpnUp && state == CoreState.connecting) {
            state = CoreState.connected;
            connectedAt ??= DateTime.now();
            _openSession();
            unawaited(_resolveConnectedLocation(_run));
            _notify();
          } else if (vpnChanged) {
            _notify();
          }
        }
      } else if (state != CoreState.stopped && state != CoreState.starting) {
        _markStopped();
        _notify();
      }
    } finally {
      _syncing = false;
    }
  }

  bool maintenanceBlocked = false;

  Future<void> setMaintenanceBlocked(bool blocked) async {
    maintenanceBlocked = blocked;
    if (blocked) {
      _cancelReconnect();
      if (state != CoreState.stopped || _busy) {
        await stop();
      }
      if (!backend.isAndroid) {
        try {
          WinProxy.restore();
        } catch (_) {}
      }
      _notify();
    } else {
      _notify();
    }
  }

  Future<void> toggle() async {
    if (maintenanceBlocked) {
      if (state != CoreState.stopped || _busy) {
        await stop();
      }
      return;
    }
    switch (state) {
      case CoreState.stopped:
        if (_cancelReconnect()) {
          // The power button while a reconnect waits means "stop trying".
          _gui('[gui] auto reconnect cancelled');
          _notify();
          return;
        }
        await start();
      case CoreState.stopping:
        _busy = false;
        _markStopped();
        _notify();
        break;
      default:
        await stop();
    }
  }

  Future<void> start() async {
    if (maintenanceBlocked) return;
    if (state != CoreState.stopped || _busy) return;
    final problem = settings.problem(android: backend.isAndroid);
    if (problem != null) {
      lastError = problem;
      _notify();
      return;
    }

    _busy = true;
    _cancelRequested = false;
    state = CoreState.starting;
    lastError = null;
    _notify();
    up = '0 B';
    down = '0 B';
    settingsDirty = false;
    downRate.clear();
    upRate.clear();
    rateTick++;
    autoIndex = 0;
      _autoCascadeStage = 0;
    connectAttempt = 1;
    activeAstralCarrier = null;
    _cachedFallbackSni = null;
    torExitInUse = null;
    exitNodeFailCount = 0;
    exitNodeFailTarget = null;
    _exitNodeModalTriggered = false;
    _portConflictModalTriggered = false;
    portConflictPort = null;
    portConflictAddress = null;
    portConflictRawError = null;
    torExitMs = null;
    connectedCountryCode = null;
    locationUnavailable = false;
    connectedCountryLabel = null;
    connectedCity = null;
    connectedIsp = null;
    connectedIp = null;
    connectedLat = null;
    connectedLon = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    pingMs = null;
    lastRealTestPassed = null;
    lastRealTestMs = null;
    lastRealTestHost = null;
    testingRealConnection = false;
    pingBusy = false;
    pingAt = null;
    pingSamples.clear();

    final remoteOrder = NetworkConfigService.current.autoOrder;
    _autoOrderForRun = List<String>.of(remoteOrder.isNotEmpty ? remoteOrder : Choices.autoOrder);
    if (isAuto) {
      try {
        final hint = await NetworkMemory.hintForCurrentNetwork()
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (hint != null && _autoOrderForRun.contains(hint.protocol) && _autoOrderForRun.first != hint.protocol) {
          _autoOrderForRun.remove(hint.protocol);
          _autoOrderForRun.insert(0, hint.protocol);
          _gui('[gui] smart memory (${hint.networkKey}): trying ${Choices.protocolLong(hint.protocol)} first');
        }
        final demoted = await NetworkMemory.demotedProtocolsForCurrentNetwork()
            .timeout(const Duration(seconds: 2), onTimeout: () => const <String>{});
        if (demoted.isNotEmpty && _autoOrderForRun.length > 1) {
          final healthy = _autoOrderForRun.where((p) => !demoted.contains(p)).toList();
          final failed = _autoOrderForRun.where((p) => demoted.contains(p)).toList();
          if (healthy.isNotEmpty && failed.isNotEmpty) {
            _autoOrderForRun = <String>[...healthy, ...failed];
            _gui('[gui] smart memory: demoted recently failed routes (${failed.map(Choices.protocolLong).join(', ')})');
          }
        }
      } catch (_) {}
      _gui('[gui] auto: will try ${_autoOrderForRun.map(Choices.protocolLong).join(', then ')}');
    }
    if (_cancelRequested) {
      _busy = false;
      _markStopped();
      _notify();
      return;
    }
    await _launch();
  }

  String? _cachedFallbackSni;

  /// Probes candidate SNIs over TLS-443 in parallel and returns the fastest responsive host.
  Future<String?> _pickFastestPingingSni(List<String> candidates) async {
    if (_cachedFallbackSni != null && _cachedFallbackSni!.isNotEmpty) {
      return _cachedFallbackSni;
    }
    final hosts = candidates.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().take(8).toList();
    if (hosts.isEmpty) return null;
    final results = await Future.wait<(String, int)?>(hosts.map((host) async {
      final sw = Stopwatch()..start();
      SecureSocket? sock;
      try {
        sock = await SecureSocket.connect(
          host,
          443,
          timeout: const Duration(milliseconds: 2200),
          onBadCertificate: (_) => true,
        );
        sw.stop();
        return (host, sw.elapsedMilliseconds);
      } catch (_) {
        return null;
      } finally {
        try {
          sock?.destroy();
        } catch (_) {}
      }
    }));
    final ok = results.whereType<(String, int)>().toList()..sort((a, b) => a.$2.compareTo(b.$2));
    if (ok.isEmpty) return null;
    _cachedFallbackSni = ok.first.$1;
    return _cachedFallbackSni;
  }

  /// The settings one attempt runs with: Auto's current protocol and Astral Auto's current carrier.
  CoreSettings _attemptSettings() {
    final s = settings.copy();
    if (isAuto) s.protocol = _autoOrderForRun[autoIndex % _autoOrderForRun.length];
    if (s.umbraOnly && s.umbraCarrier == 'auto') {
      const order = <String>['masque', 'gool', 'wg', 'mim'];
      final idx = (connectAttempt > 0 ? connectAttempt - 1 : 0) % order.length;
      s.umbraCarrier = order[idx];
    }
    if (s.astralOnly && s.astralCarrier == 'auto') {
      final remoteCarriers = NetworkConfigService.current.astralCarrierOrder;
      final carrierOrder = remoteCarriers.isNotEmpty ? remoteCarriers : AstralCatalog.autoCarrierOrder;
      final idx = ((connectAttempt > 0 ? connectAttempt - 1 : 0) + _astralCarrierRotationOffset) % carrierOrder.length;
      final resolved = carrierOrder[idx];
      s.astralCarrier = resolved;
      activeAstralCarrier = resolved;
    } else if (s.astralOnly) {
      activeAstralCarrier = s.astralCarrier;
    } else {
      activeAstralCarrier = null;
    }
    return s;
  }

  /// Starts one core session with [_attemptSettings].
  Future<void> _launch() async {
    _busy = true;
    final run = math.max(DateTime.now().millisecondsSinceEpoch, _run + 1);
    _run = run;
    final attempt = _attemptSettings();
    final netCfg = NetworkConfigService.current;
    if (attempt.astralOnly && connectAttempt == 1 && settings.astralCarrier == 'gool' && settings.astralMasqueSni == 'chatgpt.com' && !settings.astralFragment && settings.astralIp == 'both') {
      // Allow live mirror overrides for default Astral preset when user keeps defaults.
      attempt.astralCarrier = netCfg.astralDefaultCarrier == 'auto'
          ? (netCfg.astralCarrierOrder.isNotEmpty ? netCfg.astralCarrierOrder.first : 'gool')
          : netCfg.astralDefaultCarrier;
      attempt.astralTransport = netCfg.astralDefaultTransport;
      attempt.astralMasqueSni = netCfg.astralDefaultMasqueSni;
      attempt.astralFragment = netCfg.astralDefaultFragment;
      attempt.astralIp = netCfg.astralDefaultIp;
      activeAstralCarrier = attempt.astralCarrier;
    }
    // Apply Smart Cascade stage across ALL 4 core protocols (wg, masque, mim, gool)
    // in Auto mode, plus live auto-SNI ping selection whenever SNI is auto/empty
    // (covering wg, masque, mim, gool, and astral).
    final isFourCore = attempt.protocol == 'wg' ||
        attempt.protocol == 'masque' ||
        attempt.protocol == 'mim' ||
        attempt.protocol == 'gool';
    if (isAuto && isFourCore && _autoCascadeStage > 0 && netCfg.coreFallbackEnabled) {
      if (attempt.protocol == 'wg') {
        attempt.masqueOpener = netCfg.coreFallbackUdpOpener;
        attempt.noize = _autoCascadeStage == 1 ? 'firewall' : 'aggressive';
        _gui('[gui] auto cascade stage ${_autoCascadeStage + 1} (WireGuard): '
            'Noize=${attempt.noize}, Opener=${attempt.masqueOpener.toUpperCase()}');
      } else if (_autoCascadeStage == 1) {
        attempt.transport = netCfg.coreFallbackTransport; // h3
        attempt.masqueOpener = netCfg.coreFallbackUdpOpener; // stun
        final candidates = netCfg.coreFallbackSniCandidates.isNotEmpty
            ? netCfg.coreFallbackSniCandidates
            : netCfg.masqueSniList;
        final picked = await _pickFastestPingingSni(candidates);
        if (picked != null && picked.isNotEmpty) {
          attempt.masqueSni = picked;
        }
        _gui('[gui] auto cascade stage 2 (Shatel/Fiber): Carrier=${attempt.transport.toUpperCase()}, '
            'Opener=${attempt.masqueOpener.toUpperCase()}, SNI=${attempt.masqueSni}');
      } else {
        attempt.transport = 'h2';
        attempt.masqueOpener = netCfg.coreFallbackUdpOpener;
        attempt.fragment = true;
        final candidates = netCfg.coreFallbackSniCandidates.isNotEmpty
            ? netCfg.coreFallbackSniCandidates
            : netCfg.masqueSniList;
        final picked = await _pickFastestPingingSni(candidates);
        if (picked != null && picked.isNotEmpty) {
          attempt.masqueSni = picked;
        }
        _gui('[gui] auto cascade stage 3 (TCP H2 + Fragment): Carrier=H2, '
            'SNI=${attempt.masqueSni}, Fragment=ON');
      }
    } else if (isFourCore &&
        connectAttempt >= 2 &&
        attempt.protocol != 'wg' &&
        netCfg.coreFallbackAutoTestSni &&
        (attempt.masqueSni.trim().isEmpty || attempt.masqueSni.trim().toLowerCase() == 'auto') &&
        (settings.connectionProfile == 'shatel_fiber' ||
            settings.connectionProfile == 'smart_auto' ||
            settings.connectionProfile == 'mobile_h2' ||
            settings.connectionProfile == 'dpi_stealth')) {
      final candidates = netCfg.coreFallbackSniCandidates.isNotEmpty
          ? netCfg.coreFallbackSniCandidates
          : netCfg.masqueSniList;
      final picked = await _pickFastestPingingSni(candidates);
      if (picked != null && picked.isNotEmpty) {
        attempt.masqueSni = picked;
        _gui('[gui] auto-selected fastest pinging SNI: $picked');
      }
    } else if (attempt.astralOnly && connectAttempt >= 2 && netCfg.coreFallbackAutoTestSni) {
      // Astral retry escalation: test fastest SNI & alternate H3/H2 if Attempt 1 failed
      if (connectAttempt == 2) {
        attempt.astralTransport = 'h3';
      } else if (connectAttempt >= 3) {
        attempt.astralTransport = 'h2';
        attempt.astralFragment = true;
      }
      final candidates = netCfg.coreFallbackSniCandidates.isNotEmpty
          ? netCfg.coreFallbackSniCandidates
          : netCfg.masqueSniList;
      final picked = await _pickFastestPingingSni(candidates);
      if (picked != null && picked.isNotEmpty) {
        attempt.astralMasqueSni = picked;
      }
      _gui('[gui] Astral fallback (Attempt $connectAttempt): Carrier=${attempt.astralCarrier}, '
          'Transport=${attempt.astralTransport.toUpperCase()}, SNI=${attempt.astralMasqueSni}'
          '${attempt.astralFragment ? ', Fragment=ON' : ''}');
    }
    if (!isAuto &&
        connectAttempt >= 2 &&
        netCfg.coreFallbackEnabled &&
        netCfg.coreFallbackProtocols.contains(attempt.protocol)) {
      if (attempt.protocol == 'wg') {
        attempt.masqueOpener = netCfg.coreFallbackUdpOpener;
        if (connectAttempt == 3) {
          attempt.noize = 'firewall';
        } else if (connectAttempt >= 4) {
          attempt.noize = 'aggressive';
        }
        _gui('[gui] WireGuard fallback (Attempt $connectAttempt): '
            'Noize=${attempt.noize}, Opener=${attempt.masqueOpener.toUpperCase()}');
      } else {
        // Attempt 2: Mirror State 2 (H3 + STUN + fastest pinging SNI).
        // Attempt 3+: Auto-escalate to HTTP/2 (TCP) + fastest SNI (+ TLS fragment on Attempt 4+)
        // so MASQUE, MASQUE², and Gool connect reliably even when UDP/QUIC is blocked.
        attempt.transport = connectAttempt == 2 ? netCfg.coreFallbackTransport : 'h2';
        attempt.masqueOpener = netCfg.coreFallbackUdpOpener;
        if (connectAttempt >= 4) {
          attempt.fragment = true;
        }
        if (netCfg.coreFallbackAutoTestSni) {
          final candidates = netCfg.coreFallbackSniCandidates.isNotEmpty
              ? netCfg.coreFallbackSniCandidates
              : netCfg.masqueSniList;
          final picked = await _pickFastestPingingSni(candidates);
          if (picked != null && picked.isNotEmpty) {
            attempt.masqueSni = picked;
          }
        }
        final stageLabel = connectAttempt == 2 ? 'State 2' : 'State 3 (TCP H2)';
        _gui('[gui] fallback profile ($stageLabel): Carrier=${attempt.transport.toUpperCase()}, '
            'Opener=${attempt.masqueOpener.toUpperCase()}, SNI=${attempt.masqueSni}'
            '${attempt.fragment ? ', Fragment=ON' : ''}');
      }
    }
    activeProtocol = attempt.protocol;
    edge = null;
    coreUptime = null;
    connectedAt = null;
    connectedCountryCode = null;
    locationUnavailable = false;
    connectedCountryLabel = null;
    connectedCity = null;
    connectedIsp = null;
    connectedIp = null;
    connectedLat = null;
    connectedLon = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    pingMs = null;
    lastRealTestPassed = null;
    lastRealTestMs = null;
    lastRealTestHost = null;
    testingRealConnection = false;
    pingBusy = false;
    pingAt = null;
    pingSamples.clear();
    _resolvingLocation = false;
    vpnUp = false;
    _lastUpBytes = null;
    _lastDownBytes = null;
    _lastStatsAt = null;
    sessionUpBytes = 0;
    sessionDownBytes = 0;
    plan = ConnectionPlan.of(attempt, android: backend.isAndroid)..begin();
    state = CoreState.starting;
    _notify();

    try {
      // An earlier core may still be letting go of its ports: give it a moment, then say so.
      var busy = await waitForPorts(
        attempt.portsInUse(android: backend.isAndroid),
        shareLan: attempt.shareLan,
      );
      if (_cancelRequested) {
        _finishCancelled(run);
        return;
      }
      if (busy.isNotEmpty) {
        try {
          await backend.stop();
        } catch (_) {}
        busy = await busyPorts(
          attempt.portsInUse(android: backend.isAndroid),
          shareLan: attempt.shareLan,
        );
      }
      if (busy.isNotEmpty) {
        final used = <int>{attempt.socksPort, attempt.httpPort, attempt.torPort};
        var switched = false;
        for (final entry in attempt.portsInUse(android: backend.isAndroid).entries) {
          final stillBusy = await busyPorts(<String, int>{entry.key: entry.value}, shareLan: attempt.shareLan);
          if (stillBusy.isEmpty) continue;
          final free = await pickFreePort(shareLan: attempt.shareLan, avoid: used);
          if (free != null) {
            used.add(free);
            if (entry.key == 'SOCKS5') {
              attempt.socksPort = free;
            } else if (entry.key == 'HTTP') {
              attempt.httpPort = free;
            } else if (entry.key == 'Tor') {
              attempt.torPort = free;
            }
            switched = true;
            _gui('[gui] ${entry.key} port ${entry.value} was busy (another app); using $free for this session');
          }
        }
        if (switched) {
          _notify();
        }
        busy = await busyPorts(
          attempt.portsInUse(android: backend.isAndroid),
          shareLan: attempt.shareLan,
        );
        if (busy.isNotEmpty) {
          throw BackendException(
              '${busy.join(' and ')} ${busy.length == 1 ? 'is' : 'are'} still unavailable. '
              'Try another port in Settings.');
        }
      }
      if (isAuto) {
        _gui('[gui] auto: trying ${Choices.protocolLong(attempt.protocol)} '
            '(${autoIndex + 1} of ${_autoOrderForRun.length})');
      } else if (attempt.astralOnly && settings.astralCarrier == 'auto') {
        _gui('[gui] astral auto carrier: trying ${AstralCatalog.carrierLabel(attempt.astralCarrier)} '
            '(attempt $connectAttempt/$maxConnectAttempts)');
      } else if (connectAttempt > 1) {
        _gui('[gui] retry attempt $connectAttempt/$maxConnectAttempts…');
      }
      // Port check is done — transition out of CoreState.starting immediately so UI
      // never sticks on "Checking your ports..." while multi-hop cores (Astral/Towix) start.
      if (state == CoreState.starting) {
        state = CoreState.connecting;
        _notify();
      }
      final startTimeout = (attempt.astralOnly || attempt.umbraOnly || attempt.towixOnly || attempt.torOnly)
          ? const Duration(seconds: 95)
          : const Duration(seconds: 45);
      await backend.start(attempt, run).timeout(
        startTimeout,
        onTimeout: () {
          unawaited(backend.stop());
          throw BackendException(
            'Connection startup timed out. Check your internet connection or try another protocol.',
          );
        },
      );
      if (_run != run) return;
      if (_cancelRequested) {
        await backend.stop();
        _finishCancelled(run);
        return;
      }
      if (state == CoreState.starting) state = CoreState.connecting;
      _armAttempt(run);
    } on BackendException catch (e) {
      _failStart(run, e.message);
    } catch (e) {
      _failStart(run, friendlyError('$e'));
    } finally {
      if (_run == run) {
        _busy = false;
        _notify();
      }
    }
  }

  /// Gives an Auto attempt its time to come up; past it, Auto moves on to the next protocol.
  void _armAttempt(int run) {
    _attemptTimer?.cancel();
    _attemptTimer = null;
    if (!isAuto || state == CoreState.connected) return;
    final secs = Choices.autoTimeout(activeProtocol ?? Choices.autoOrder.first, settings.scan);
    _attemptTimer = Timer(Duration(seconds: secs), () {
      _attemptTimer = null;
      if (_run != run) return;
      // Never abort a tunnel that already came up and is currently running
      // end-to-end internet verification (_verifyAndMarkConnected has its own
      // bounded timeout and fails over if verification fails).
      if (state == CoreState.connecting && !_verifying) {
        unawaited(_failover(run, 'nothing after $secs s'));
      }
    });
  }

  /// Auto: drops the attempt of [run] and starts the next protocol, or gives up after Gool.
  Future<void> _failover(int run, String why) async {
    if (_run != run || _switching || !isAuto || _cancelRequested) return;
    if (state == CoreState.stopping || state == CoreState.stopped || state == CoreState.connected) return;
    _switching = true;
    _attemptTimer?.cancel();
    _attemptTimer = null;
    final failedProto = activeProtocol ?? '';
    if (failedProto.isNotEmpty) {
      unawaited(NetworkMemory.recordFailure(protocol: failedProto));
    }
    final from = Choices.protocolLong(failedProto);
    final endOfPass = autoIndex + 1 >= _autoOrderForRun.length;
    final canCascadeStage = endOfPass &&
        backend.platformLabel != 'test' &&
        settings.connectionProfile != 'default_clean' &&
        NetworkConfigService.current.coreFallbackEnabled &&
        _autoCascadeStage < 2;
    final last = endOfPass && !canCascadeStage;
    // Whatever the dropped session still says no longer counts.
    _run = run + 1;
    state = last ? CoreState.stopping : CoreState.starting;
    _notify();
    try {
      await backend.stop();
    } catch (_) {}
    _switching = false;

    if (last) {
      _markStopped();
      lastError = 'Auto tried WireGuard, MASQUE, MASQUE² and Gool across all fallback profiles, and none connected. '
          'Try Astral, SHARD, MITM, or Towix Core.';
      _gui('[gui] auto: $from did not connect either ($why); giving up');
      _notify();
      return;
    }
    if (canCascadeStage) {
      _autoCascadeStage++;
      autoIndex = -1; // incremented to 0 right below
      final stageName = _autoCascadeStage == 1
          ? 'Stage 2 (H3 + STUN + Auto-SNI)'
          : 'Stage 3 (HTTP/2 TCP + Auto-SNI + Fragment)';
      _gui('[gui] auto: Pass $_autoCascadeStage finished — escalating all 4 protocols to $stageName');
    }
    if (_cancelRequested) {
      _cancelRequested = false;
      _markStopped();
      _gui('[gui] cancelled');
      _notify();
      return;
    }
    autoIndex++;
    lastError = null;
    _gui('[gui] auto: $from did not connect ($why), moving on to '
        '${Choices.protocolLong(_autoOrderForRun[autoIndex])}');
    await _launch();
  }

  /// Automatically retries failed non-Auto connection attempts up to [maxConnectAttempts] (5) times.
  /// When Astral Carrier Protocol is `auto`, rotates through MASQUE -> WireGuard -> Gool -> MIM.
  Future<void> _retryOrFail(
    int run,
    String why, {
    required String finalError,
  }) async {
    if (_run != run || _switching || _cancelRequested) return;
    if (state == CoreState.stopping || state == CoreState.stopped || state == CoreState.connected) return;

    final canRetry = backend.platformLabel != 'test' &&
        !isAuto &&
        connectAttempt > 0 &&
        connectAttempt < maxConnectAttempts;

    if (!canRetry) {
      _switching = true;
      _attemptTimer?.cancel();
      _attemptTimer = null;
      _run = run + 1;
      state = CoreState.stopping;
      _notify();
      try {
        await backend.stop();
      } catch (_) {}
      _switching = false;
      _markStopped();
      lastError = finalError;
      _gui('[gui] attempt $connectAttempt/$maxConnectAttempts failed ($why); giving up');
      _notify();
      return;
    }

    _switching = true;
    _attemptTimer?.cancel();
    _attemptTimer = null;
    final failedAttempt = connectAttempt;
    _run = run + 1;
    final nextRun = _run;
    state = CoreState.starting;
    _notify();
    try {
      await backend.stop();
    } catch (_) {}
    _switching = false;

    if (_cancelRequested || _run != nextRun) {
      _finishCancelled(nextRun);
      return;
    }

    connectAttempt = failedAttempt + 1;
    lastError = null;
    if (settings.astralOnly && settings.astralCarrier == 'auto') {
      final nextCarrier = AstralCatalog.autoCarrierOrder[(connectAttempt - 1) % AstralCatalog.autoCarrierOrder.length];
      _gui('[gui] attempt $failedAttempt/$maxConnectAttempts failed ($why) — '
          'retrying attempt $connectAttempt/$maxConnectAttempts with ${AstralCatalog.carrierLabel(nextCarrier)}…');
    } else {
      _gui('[gui] attempt $failedAttempt/$maxConnectAttempts failed ($why) — '
          'retrying attempt $connectAttempt/$maxConnectAttempts…');
    }
    _notify();

    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (_cancelRequested || _run != nextRun) {
      _finishCancelled(nextRun);
      return;
    }
    await _launch();
  }

  void _failStart(int run, String message) {
    if (_run != run) return;
    _checkPortConflictError(message);
    if (!_cancelRequested &&
        !isAuto &&
        portConflictPort == null &&
        backend.platformLabel != 'test' &&
        connectAttempt > 0 &&
        connectAttempt < maxConnectAttempts) {
      unawaited(_retryOrFail(run, message, finalError: message));
      return;
    }
    _markStopped();
    lastError = message;
    _gui('[gui] could not connect: $message');
  }

  void _checkPortConflictError(String rawMessage) {
    final busyPort = PortConflictInspector.extractBusyPort(
      rawMessage,
      fallbackPort: settings.socksPort,
    );
    if (busyPort == null) return;
    final host = settings.shareLan ? '0.0.0.0' : '127.0.0.1';
    portConflictPort = busyPort;
    portConflictAddress = '$host:$busyPort';
    portConflictRawError = rawMessage;
    if (!_portConflictModalTriggered) {
      _portConflictModalTriggered = true;
      portConflictModalVersion++;
    }
  }

  /// Re-opens the custom Port Conflict modal for the current port error (e.g. from the error banner).
  void openPortConflictModal() {
    if (portConflictPort == null) return;
    portConflictModalVersion++;
    _notify();
  }

  void _finishCancelled(int run) {
    if (_run != run) return;
    _markStopped();
    _cancelRequested = false;
    _gui('[gui] cancelled');
  }

  Future<void> stop() async {
    final hadPendingReconnect = _cancelReconnect();
    if (state == CoreState.stopped || state == CoreState.stopping) {
      if (hadPendingReconnect) {
        _gui('[gui] auto reconnect cancelled');
        _notify();
      }
      return;
    }
    if (state == CoreState.starting) {
      _cancelRequested = true;
      _run++;
      _busy = false;
      state = CoreState.stopping;
      _notify();
      try {
        await backend.stop().timeout(const Duration(seconds: 4));
      } catch (_) {}
      if (state == CoreState.stopping) _markStopped();
      _notify();
      return;
    }
    final run = _run;
    state = CoreState.stopping;
    _notify();
    try {
      await backend.stop().timeout(const Duration(seconds: 4));
    } catch (_) {}
    if (_run == run && state == CoreState.stopping) _markStopped();
    _notify();
  }

  /// Cancels a scheduled auto reconnect. Returns whether one was pending.
  bool _cancelReconnect() {
    final pending = _reconnectTimer != null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    return pending;
  }

  bool _isFatalLocalError(String? err) {
    if (hasPortConflict) return true;
    if (settings.problem(android: backend.isAndroid) != null) return true;
    if (err == null || err.trim().isEmpty) return false;
    final lower = err.toLowerCase();
    return lower.contains('already in use') ||
        lower.contains('excludedportrange') ||
        lower.contains('is missing') ||
        lower.contains('not found') ||
        lower.contains('unknown option') ||
        lower.contains('requires a value') ||
        lower.contains('not valid json');
  }

  /// The tunnel dropped by itself after it had been connected: try again, a few times.
  void _scheduleReconnect({bool fast = false}) {
    if (!settings.autoReconnect || _disposed || _reconnectTimer != null) return;
    if (_isFatalLocalError(lastError)) {
      _gui('[gui] auto reconnect skipped due to local port or configuration error');
      return;
    }
    if (_reconnectTries >= _maxReconnectTries) {
      _gui('[gui] auto reconnect: gave up after $_maxReconnectTries tries');
      return;
    }
    _reconnectTries++;
    final wait = fast ? const Duration(seconds: 2) : Duration(seconds: 2 * _reconnectTries + 1);
    _gui('[gui] auto reconnect: try $_reconnectTries of $_maxReconnectTries in ${wait.inSeconds} s');
    _reconnectTimer = Timer(wait, () {
      _reconnectTimer = null;
      if (_disposed || state != CoreState.stopped) return;
      unawaited(start());
    });
  }

  void _markStopped() {
    _busy = false;
    _switching = false;
    _pingTimer?.cancel();
    _pingTimer = null;
    _verifying = false;
    _coreVerifiedMs = null;
    _astralTraceIp = null;
    _astralTraceCc = null;
    _astralTraceColo = null;
    _consecutivePingFails = 0;
    _connectedNetworkKey = null;
    pingBusy = false;
    pingMs = null;
    lastRealTestPassed = null;
    lastRealTestMs = null;
    lastRealTestHost = null;
    testingRealConnection = false;
    pingSamples.clear();
    connectedCity = null;
    connectedIsp = null;
    connectedIp = null;
    connectedLat = null;
    connectedLon = null;
    _closeSession(state == CoreState.stopping ? SessionEnd.disconnected : SessionEnd.dropped);
    state = CoreState.stopped;
    vpnUp = false;
    connectedAt = null;
    coreUptime = null;
    activeProtocol = null;
    activeAstralCarrier = null;
    connectAttempt = 0;
    torExitInUse = null;
    exitNodeFailCount = 0;
    exitNodeFailTarget = null;
    _exitNodeModalTriggered = false;
    torExitMs = null;
    connectedCountryCode = null;
    locationUnavailable = false;
    connectedCountryLabel = null;
    connectedCity = null;
    connectedIsp = null;
    connectedIp = null;
    connectedLat = null;
    connectedLon = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    pingMs = null;
    lastRealTestPassed = null;
    lastRealTestMs = null;
    lastRealTestHost = null;
    testingRealConnection = false;
    pingBusy = false;
    pingAt = null;
    pingSamples.clear();
    _resolvingLocation = false;
    _attemptTimer?.cancel();
    _attemptTimer = null;
    // The speed tiles fall back to zero instead of freezing on the last sample.
    downRate.clear();
    upRate.clear();
    rateTick++;
    plan.reset();
  }

  /// What a running core was started with: only a change here needs a reconnect. Appearance,
  /// updates, history and window options apply at once.
  String _coreKey(CoreSettings s) => jsonEncode([
        buildCoreArgs(s, configPath: '', android: backend.isAndroid),
        s.protocol,
        s.vpnMode,
        s.fakeDns,
        s.vpnIpv6,
        s.systemProxy,
      ]);

  /// Clears the persisted per-network Bypass strategy cache and resets live counters.
  Future<void> resetBypassCache() async {
    bypassPoisonedBlocked = 0;
    bypassCacheHits = 0;
    bypassCachedStrategies = 0;
    bypassDohMs = 0;
    try {
      final home = Platform.environment['APPDATA'] ??
          Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['XDG_CONFIG_HOME'] ??
          Platform.environment['HOME'];
      if (home != null && home.isNotEmpty) {
        final candidates = <String>[
          '$home${Platform.pathSeparator}oryvex${Platform.pathSeparator}bypass_strategy_cache.tsv',
          '$home${Platform.pathSeparator}OryvexVPN${Platform.pathSeparator}bypass_strategy_cache.tsv',
          '$home${Platform.pathSeparator}.config${Platform.pathSeparator}oryvex${Platform.pathSeparator}bypass_strategy_cache.tsv',
        ];
        for (final path in candidates) {
          final f = File(path);
          if (await f.exists()) {
            await f.delete();
          }
        }
      }
    } catch (_) {}
    _scheduleNotify();
  }

    Future<void> updateSettings(void Function(CoreSettings s) edit) async {
    final startupBefore = (settings.launchAtStartup, settings.startInTray);
    final coreBefore = _coreKey(settings);
    final protoBefore = settings.protocol;
    final proxyBefore = settings.systemProxy;
    final tunBefore = settings.fullTunnel;
    final themeBefore = settings.accentTheme;
    final xrayBefore = settings.xraySelectedId;
    edit(settings);
    if (settings.protocol != protoBefore) {
      final label = Choices.protocols[settings.protocol] ?? settings.protocol;
      logActivity('settings', 'Active route switched to $label');
    }
    if (settings.systemProxy != proxyBefore) {
      logActivity('settings', 'System proxy ${settings.systemProxy ? 'enabled' : 'disabled'}');
    }
    if (settings.fullTunnel != tunBefore) {
      logActivity('settings', 'Full Tunnel (TUN) ${settings.fullTunnel ? 'enabled' : 'disabled'}');
    }
    if (settings.accentTheme != themeBefore) {
      logActivity('settings', 'Theme accent changed to ${settings.accentTheme}');
    }
    if (settings.xraySelectedId != xrayBefore) {
      final matched = settings.xrayProfiles.where((p) => p.id == settings.xraySelectedId);
      final sel = settings.xraySelectedId == XrayEngine.autoProfileId
          ? 'Auto (Fastest)'
          : (matched.isNotEmpty ? matched.first.name : settings.xraySelectedId);
      logActivity('xray', 'Selected Xray profile: $sel');
    }
    if (Platform.isWindows && (settings.launchAtStartup, settings.startInTray) != startupBefore) {
      final applied = WinStartup.apply(enabled: settings.launchAtStartup, inTray: settings.startInTray);
      if (!applied) {
        lastError = 'Windows did not accept the sign-in setting. Try again, or run the installer.';
        settings.launchAtStartup = WinStartup.isEnabled();
      }
    }
    if (!settings.autoReconnect) _cancelReconnect();
    if (isActive && _coreKey(settings) != coreBefore) settingsDirty = true;
    if (!isActive) plan = ConnectionPlan.of(settings, android: backend.isAndroid);
    _notify();
    await settings.save();
  }

  /// Disconnects, then connects again with the current settings.
  Future<void> reconnect() async {
    await stop();
    await start();
  }

  /// Puts every connection option back to its default. App behaviour, appearance and history
  /// stay as they are.
  Future<void> resetConnectionSettings() async {
    final d = CoreSettings();
    await updateSettings((s) {
      s
        ..protocol = d.protocol
        ..torExit = d.torExit
        ..torExitStrict = d.torExitStrict
        ..torExitBest = d.torExitBest
        ..bypassDoh = d.bypassDoh
        ..bypassDropQuic = d.bypassDropQuic
        ..bypassProfile = d.bypassProfile
        ..bypassQuicMode = d.bypassQuicMode
        ..bypassDohUrls = d.bypassDohUrls
        ..bypassStrategy = d.bypassStrategy
        ..bypassDnsStrict = d.bypassDnsStrict
        ..bypassDecoyNames = d.bypassDecoyNames
        ..bypassBlockIps = d.bypassBlockIps
        ..bypassFakeNets = d.bypassFakeNets
        ..bypassWatchDomains = d.bypassWatchDomains
        ..bypassHttpOpen = d.bypassHttpOpen
        ..bypassUpstreamProxy = d.bypassUpstreamProxy
        ..bypassFallbackProxy = d.bypassFallbackProxy
        ..bypassAllowDomains = d.bypassAllowDomains
        ..bypassExtraArgs = d.bypassExtraArgs
        ..transport = d.transport
        ..scan = d.scan
        ..noize = d.noize
        ..ip = d.ip
        ..socksPort = d.socksPort
        ..shareLan = d.shareLan
        ..httpProxy = d.httpProxy
        ..httpPort = d.httpPort
        ..fragment = d.fragment
        ..quickReconnect = d.quickReconnect
        ..chain = d.chain
        ..torPort = d.torPort
        ..dns = d.dns
        ..peer = d.peer
        ..vpnMode = d.vpnMode
        ..fakeDns = d.fakeDns
        ..vpnIpv6 = d.vpnIpv6
        ..systemProxy = d.systemProxy
        ..verbose = d.verbose
        ..extraArgs = d.extraArgs;
    });
  }

  /// Every setting as JSON, for "Copy settings".
  String exportSettings() => const JsonEncoder.withIndent('  ').convert(settings.toJson());

  /// Reads settings copied with [exportSettings]. Returns false when [raw] is not such a copy.
  Future<bool> importSettings(String raw) async {
    try {
      final decoded = jsonDecode(raw.trim());
      if (decoded is! Map<String, dynamic> ||
          !decoded.keys.toSet().containsAll(CoreSettings().toJson().keys)) {
        return false;
      }
      final loaded = CoreSettings.fromJson(decoded);
      await updateSettings((s) {
        final j = loaded.toJson();
        final next = CoreSettings.fromJson(j);
        // Copy field by field through JSON so every validation in fromJson applies.
        s.protocol = next.protocol;
        s.torExit = next.torExit;
        s.torExitStrict = next.torExitStrict;
        s.torExitBest = next.torExitBest;
        s.bypassDoh = next.bypassDoh;
        s.bypassDropQuic = next.bypassDropQuic;
        s.bypassProfile = next.bypassProfile;
        s.bypassQuicMode = next.bypassQuicMode;
        s.bypassDohUrls = next.bypassDohUrls;
        s.bypassStrategy = next.bypassStrategy;
        s.bypassDnsStrict = next.bypassDnsStrict;
        s.bypassDecoyNames = next.bypassDecoyNames;
        s.bypassBlockIps = next.bypassBlockIps;
        s.bypassFakeNets = next.bypassFakeNets;
        s.bypassWatchDomains = next.bypassWatchDomains;
        s.bypassHttpOpen = next.bypassHttpOpen;
        s.bypassUpstreamProxy = next.bypassUpstreamProxy;
        s.bypassFallbackProxy = next.bypassFallbackProxy;
        s.bypassAllowDomains = next.bypassAllowDomains;
        s.bypassExtraArgs = next.bypassExtraArgs;
        s.transport = next.transport;
        s.scan = next.scan;
        s.noize = next.noize;
        s.ip = next.ip;
        s.socksPort = next.socksPort;
        s.shareLan = next.shareLan;
        s.httpProxy = next.httpProxy;
        s.httpPort = next.httpPort;
        s.fragment = next.fragment;
        s.quickReconnect = next.quickReconnect;
        s.chain = next.chain;
        s.torPort = next.torPort;
        s.dns = next.dns;
        s.peer = next.peer;
        s.darkTheme = next.darkTheme;
        s.vpnMode = next.vpnMode;
        s.fakeDns = next.fakeDns;
        s.vpnIpv6 = next.vpnIpv6;
        s.systemProxy = next.systemProxy;
        s.verbose = next.verbose;
        s.extraArgs = next.extraArgs;
        s.autoConnect = next.autoConnect;
        s.autoReconnect = next.autoReconnect;
        s.launchAtStartup = next.launchAtStartup;
        s.startInTray = next.startInTray;
        s.closeAction = next.closeAction;
        s.checkUpdates = next.checkUpdates;
        s.skippedVersion = next.skippedVersion;
        s.keepHistory = next.keepHistory;
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  // --- History --------------------------------------------------------------------------------

  void _openSession() {
    if (_session != null || !settings.keepHistory) return;
    _session = SessionRecord(start: DateTime.now(), route: routeLabel, gateway: edge ?? displayGateway);
  }

  void _closeSession(SessionEnd how) {
    final r = _session;
    _session = null;
    if (r == null) return;
    r
      ..end = DateTime.now()
      ..upBytes = sessionUpBytes
      ..downBytes = sessionDownBytes
      ..ended = how;
    // A blip shorter than two seconds is not worth a line.
    if (r.duration.inSeconds < 2) return;
    history.add(r);
    unawaited(history.save());
  }

  Future<void> clearHistory() async {
    history.clear();
    _notify();
    await history.save();
  }

  void dismissError() {
    lastError = null;
    portConflictPort = null;
    portConflictAddress = null;
    portConflictRawError = null;
    _notify();
  }

  /// Appends a structured Activity log entry from any app module (Remote Share,
  /// Cloudflare IP Scanner, Network Doctor, Xray, Ping, Settings, etc.) without
  /// disturbing the VPN connection state machine.
  void logActivity(
    String module,
    String message, {
    LogLevel level = LogLevel.info,
    bool success = false,
    bool progress = false,
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    final prefix = switch (level) {
      LogLevel.error => '[-] ',
      LogLevel.warn => '[!] ',
      _ => success ? '[+] ' : (progress ? '[*] ' : ''),
    };
    final line = LogLine(
      DateTime.now(),
      level,
      '$prefix$trimmed',
      module: module.trim().toLowerCase(),
    );
    if (logs.isNotEmpty && logs.last.sameAs(line)) {
      logs.last.repeat++;
    } else {
      logs.add(line);
      if (logs.length > maxLogs) logs.removeRange(0, logs.length - maxLogs);
    }
    logRevision++;
    _scheduleNotify();
  }

  void clearLogs() {
    logs.clear();
    logRevision++;
    _notify();
  }

  String exportLogs() => logs.map((l) => l.toString()).join('\n');

  void _onEvent(BackendEvent e) {
    if (e is StartEvent) {
      if (e.run != 0 && (e.run != _run || state == CoreState.stopped)) {
        _run = e.run;
        unawaited(syncWithBackend());
      }
      return;
    }
    // If the Quick Settings tile or always-on VPN started a newer session while the app was idle,
    // adopt it immediately instead of dropping its events.
    if (e.run != 0 && _run != 0 && e.run != _run) {
      if (state == CoreState.stopped && e is! ExitEvent && e.run > _run) {
        _run = e.run;
        unawaited(syncWithBackend());
      }
      return;
    }
    switch (e) {
      case StartEvent():
        break;
      case StoppingEvent():
        _cancelRequested = true;
        _cancelReconnect();
        if (state != CoreState.stopped) {
          state = CoreState.stopping;
        }
      case LineEvent(:final line):
        if (settings.veyloOnly && settings.veyloMonitorEnabled) {
          veyloMonitor.ingestCoreLine(
            line,
            enabled: true,
            blockedDomains: VeyloCatalog.buildEffectiveBlockRules(
              settings,
              cachedPackDomains: veyloMonitor.cachedPacks,
            ).toSet(),
          );
        }
        _ingest(line);
      case ExitEvent(:final code, :final userStopped):
        if (state == CoreState.stopped) break;
        final wasStopping = state == CoreState.stopping || userStopped || _cancelRequested;
        if (!wasStopping && isAuto && !_switching && state == CoreState.connecting) {
          // The attempt died before it connected: Auto moves on instead of stopping.
          unawaited(_failover(_run, code != null && code != 0 ? 'the core exited with code $code' : 'the core exited'));
          break;
        }
        if (!wasStopping &&
            !isAuto &&
            !_switching &&
            backend.platformLabel != 'test' &&
            (state == CoreState.connecting || state == CoreState.starting) &&
            connectAttempt > 0 &&
            connectAttempt < maxConnectAttempts) {
          final reason = code != null && code != 0 ? 'the core exited with code $code' : 'the core exited';
          unawaited(_retryOrFail(
            _run,
            reason,
            finalError: code != null && code != 0
                ? 'The core stopped (exit code $code) after $maxConnectAttempts attempts. Open Activity to see why.'
                : 'The core stopped unexpectedly after $maxConnectAttempts attempts. Open Activity to see why.',
          ));
          break;
        }
        final wasUp = state == CoreState.connected || state == CoreState.reconnecting;
        _cancelReconnect();
        _markStopped();
        if (!wasStopping && lastError == null) {
          lastError = code != null && code != 0
              ? 'The core stopped (exit code $code). Open Activity to see why.'
              : 'The core stopped unexpectedly. Open Activity to see why.';
        }
        if (!wasStopping && (wasUp)) {
          final rotateAstral = settings.astralOnly && settings.astralCarrier == 'auto';
          if (rotateAstral) {
            _astralCarrierRotationOffset++;
            _gui('[gui] astral: carrier dropped mid-session — rotating to next carrier');
          }
          _scheduleReconnect(fast: rotateAstral);
        }
      case VpnEvent(:final up, :final error):
        vpnUp = up;
        plan.vpn(up);
        if (up && state == CoreState.connected) {
          if (connectedCountryCode == null || connectedCity == null) {
            unawaited(_resolveConnectedLocation(_run));
          }
          if (pingMs == null) {
            unawaited(measurePing());
          }
        }
        if (error != null) lastError = error;
    }
    _scheduleNotify();
  }

  void _gui(String text) => _ingest(text);

  void _ingest(String raw) {
    if (raw.trim().isEmpty) return;
    final line = LogLine.parse(raw);
    final msg = line.message;

    // The core's exit directory: one machine-readable line, kept out of Activity.
    final directory = TorExitDirectory.fromLogLine(msg);
    if (directory != null) {
      torExits = torExits.mergeCoreUpdate(directory);
      if (directory.source != 'bundled') unawaited(directory.save());
      _scheduleNotify();
      return;
    }

    // Periodic stats telemetry line: update counters and sparklines without flooding Activity logs.
    const bypassStatsPrefix = '[=] bypass-stats ';
    final bsIdx = msg.indexOf(bypassStatsPrefix);
    if (bsIdx >= 0) {
      final rawJson = msg.substring(bsIdx + bypassStatsPrefix.length).trim();
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) {
          final poisoned = decoded['poisoned_blocked'];
          final hits = decoded['cache_hits'];
          final cached = decoded['cached_strategies'];
          final dohMs = decoded['doh_ms'];
          final prof = decoded['active_profile'];
          if (poisoned is num) bypassPoisonedBlocked = poisoned.toInt();
          if (hits is num) bypassCacheHits = hits.toInt();
          if (cached is num) bypassCachedStrategies = cached.toInt();
          if (dohMs is num) bypassDohMs = dohMs.toInt();
          if (prof is String && prof.isNotEmpty) bypassActiveProfile = prof;
          _scheduleNotify();
        }
      } catch (_) {}
      return;
    }

    final s = _stats.firstMatch(msg);
    if (s != null) {
      up = s.group(1)!;
      down = s.group(2)!;
      coreUptime = s.group(3)!.trim();
      final exactUp = double.tryParse(s.group(4) ?? '');
      final exactDown = double.tryParse(s.group(5) ?? '');
      final explicitUpRate = double.tryParse(s.group(6) ?? '');
      final explicitDownRate = double.tryParse(s.group(7) ?? '');
      _sampleBytes(
        exactUp ?? parseBytes(up),
        exactDown ?? parseBytes(down),
        line.time,
        explicitUpRate: explicitUpRate,
        explicitDownRate: explicitDownRate,
      );
      if (connectedAt == null && state == CoreState.connected && coreUptime != null) {
        final d = _parseUptimeDuration(coreUptime!);
        if (d != null) connectedAt = DateTime.now().subtract(d);
      }
      _scheduleNotify();
      return;
    }

    final xrayReadyIdx = msg.indexOf('xray is ready · ');
    if (xrayReadyIdx >= 0) {
      activeXrayLabel = msg.substring(xrayReadyIdx + 'xray is ready · '.length).trim();
    }
    final dnsReadyIdx = msg.indexOf('dns is ready · ');
    if (dnsReadyIdx >= 0) {
      activeDnsLabel = msg.substring(dnsReadyIdx + 'dns is ready · '.length).trim();
    }
    final exit = TorExitDirectory.exitInUse(msg);
    if (exit != null) {
      torExitInUse = exit.$1;
      torExitMs = exit.$2;
      if (isCountryCode(exit.$1)) {
        connectedCountryCode = exit.$1.toLowerCase();
        connectedCountryLabel = countryName(connectedCountryCode!);
      }
    }

    final cm = _countryPattern.firstMatch(msg);
    if (cm != null) {
      final lowerMsg = msg.toLowerCase();
      final isCarrierExitLine = (settings.astralOnly || settings.umbraOnly) &&
          (_astralTraceCc != null ||
              lowerMsg.contains('[carrier]') ||
              ((lowerMsg.contains('gool') || lowerMsg.contains('masque') || lowerMsg.contains('wireguard')) &&
                  !lowerMsg.contains('astral') &&
                  !lowerMsg.contains('psiphon')));
      if (!isCarrierExitLine) {
        final cc = cm.group(1)!.toLowerCase();
        if (isCountryCode(cc)) {
          connectedCountryCode = cc;
          final label = cm.group(2)?.trim();
          connectedCountryLabel = (label != null && label.isNotEmpty) ? label : countryName(cc);
        }
      }
    }

    if (logs.isNotEmpty && logs.last.sameAs(line)) {
      logs.last.repeat++;
    } else {
      logs.add(line);
      if (logs.length > maxLogs) logs.removeRange(0, logs.length - maxLogs);
    }
    logRevision++;

    final coreVerifyMatch = RegExp(
      r'(?:(?:live (?:throughput|traffic)|astral traffic) verified(?:\s+in)?\s*\(?(\d+)\s*ms\)?|astral through the tunnel exit:.*?(\d+)\s*ms to cloudflare)',
      caseSensitive: false,
    ).firstMatch(msg);
    if (coreVerifyMatch != null) {
      _coreVerifiedMs = int.tryParse(coreVerifyMatch.group(1) ?? coreVerifyMatch.group(2) ?? '');
    }

    final astralTraceMatch = RegExp(
      r'astral through the tunnel exit:\s*([0-9a-fA-F:.]+),\s*([A-Z]{2})\s+via\s+([A-Z]{3})',
      caseSensitive: false,
    ).firstMatch(msg);
    if (astralTraceMatch != null) {
      final traceIp = astralTraceMatch.group(1)!.trim();
      final traceCc = astralTraceMatch.group(2)!.trim().toLowerCase();
      final traceColo = astralTraceMatch.group(3)!.trim().toUpperCase();
      if (isCountryCode(traceCc) && traceCc != 'xx' && traceCc != 't1') {
        _astralTraceIp = traceIp;
        _astralTraceCc = traceCc;
        _astralTraceColo = traceColo;
        connectedIp = traceIp;
        edge = traceIp;
        _session?.gateway = traceIp;
        connectedCountryCode = traceCc;
        connectedCountryLabel = countryName(traceCc);
        final cg = _cfColoGeo[traceColo];
        if (cg != null && cg.$1 == traceCc) {
          connectedCity = cg.$2;
          connectedLat = cg.$3;
          connectedLon = cg.$4;
        }
      }
    }

    if (plan.ingest(msg) &&
        plan.ready &&
        (state == CoreState.connecting ||
            state == CoreState.reconnecting ||
            state == CoreState.starting)) {
      unawaited(_verifyAndMarkConnected(_run));
    }
    if (isAuto && state == CoreState.connecting && !_switching) {
      final lower = msg.toLowerCase();
      if (lower.contains('no clean endpoint') || lower.contains('scan deadline')) {
        unawaited(_failover(_run, 'no gateway answered'));
      }
    }
    if (msg.contains('reconnecting') && state == CoreState.connected) {
      state = CoreState.reconnecting;
    }

    if (state != CoreState.connected && state != CoreState.stopping && state != CoreState.stopped) {
      final lowerMsg = msg.toLowerCase();
      final isExitNodeFail = lowerMsg.contains('no exit in ') ||
          lowerMsg.contains('failed to obtain exit circuit') ||
          (lowerMsg.contains('live traffic check') && lowerMsg.contains('failed')) ||
          lowerMsg.contains('bridge passed bootstrap but carried 0 bytes') ||
          lowerMsg.contains('did not get through') ||
          lowerMsg.contains('no clean endpoint') ||
          lowerMsg.contains('connectivity test failed');
      if (isExitNodeFail) {
        exitNodeFailCount++;
        if (exitNodeFailCount >= 5 && !_exitNodeModalTriggered) {
          _exitNodeModalTriggered = true;
          final target = usesTor && isCountryCode(settings.torExit)
              ? countryName(settings.torExit.toLowerCase())
              : Choices.protocolLong(activeProtocol ?? settings.protocol);
          exitNodeFailTarget = target;
          exitNodeFailModalVersion++;
        }
      }
    }

    if (!(settings.astralOnly && _astralTraceIp != null)) {
      for (final p in _edgePatterns) {
        final m = p.firstMatch(msg);
        if (m != null) {
          edge = m.group(1);
          _session?.gateway = edge;
          break;
        }
      }
    }
    if (line.level == LogLevel.error &&
        state != CoreState.connected &&
        state != CoreState.stopping &&
        !isAuto) {
      // In Auto an attempt's errors are Auto's business: it moves on, and says so if all fail.
      lastError = friendlyError(msg);
      _checkPortConflictError(msg);
    } else if (state != CoreState.connected && state != CoreState.stopping) {
      _checkPortConflictError(msg);
    }
    _scheduleNotify();
  }

  static double? parseBytes(String text) {
    final m = RegExp(r'^([0-9.]+)\s*([KMGT]?i?B)$').firstMatch(text.trim());
    if (m == null) return null;
    final v = double.tryParse(m.group(1)!) ?? 0;
    const mult = {'B': 1, 'KiB': 1024, 'MiB': 1048576, 'GiB': 1073741824, 'TiB': 1099511627776};
    final unit = m.group(2)!.replaceAll('i', '').replaceAll('B', '');
    final key = unit.isEmpty ? 'B' : '${unit}iB';
    return v * (mult[key] ?? 1);
  }

  /// Formats a byte count into "0 B", "420 KiB", "12.4 MiB", etc.
  static String formatBytes(num bytes) {
    const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
    var v = bytes < 0 ? 0.0 : bytes.toDouble();
    var u = 0;
    while (v >= 1024 && u < units.length - 1) {
      v /= 1024;
      u++;
    }
    if (u == 0) return '${v.toInt()} B';
    return '${v.toStringAsFixed(1)} ${units[u]}';
  }

  void _sampleBytes(
    double? u,
    double? d,
    DateTime now, {
    double? explicitUpRate,
    double? explicitDownRate,
  }) {
    if (u == null || d == null) return;
    sessionUpBytes = u;
    sessionDownBytes = d;

    if (explicitUpRate != null && explicitDownRate != null) {
      downRate.add(explicitDownRate < 0 ? 0 : explicitDownRate);
      upRate.add(explicitUpRate < 0 ? 0 : explicitUpRate);
      rateTick++;
      if (downRate.length > _rateSamples) downRate.removeAt(0);
      if (upRate.length > _rateSamples) upRate.removeAt(0);
      _lastUpBytes = u;
      _lastDownBytes = d;
      _lastStatsAt = now;
      return;
    }

    final lastAt = _lastStatsAt;
    if (lastAt == null || _lastUpBytes == null || _lastDownBytes == null) {
      downRate.add(0);
      upRate.add(0);
      rateTick++;
      _lastUpBytes = u;
      _lastDownBytes = d;
      _lastStatsAt = now;
      return;
    }

    final dt = now.difference(lastAt).inMilliseconds / 1000.0;
    if (dt < 0.2) return; // Same second (a replayed backlog): wait for a real interval.
    double rate(double curr, double before) => curr >= before ? (curr - before) / dt : 0;
    downRate.add(rate(d, _lastDownBytes!));
    upRate.add(rate(u, _lastUpBytes!));
    rateTick++;
    if (downRate.length > _rateSamples) downRate.removeAt(0);
    if (upRate.length > _rateSamples) upRate.removeAt(0);
    _lastUpBytes = u;
    _lastDownBytes = d;
    _lastStatsAt = now;
  }

  void _notify() {
    if (_disposed) return;
    final busy = state == CoreState.starting || state == CoreState.connecting || state == CoreState.reconnecting;
    final id = busy ? plan.current?.id : null;
    if (id != _stageId) {
      _stageId = id;
      stageSince = id == null ? null : DateTime.now();
    }
    _syncDiscordRpc();
    notifyListeners();
  }

  DiscordPresenceSnapshot _buildDiscordSnapshot() {
    final protoKey = activeProtocol ?? settings.protocol;
    final protoLabel = Choices.protocols[protoKey] ?? protoKey;
    final fullTunnel = backend.isAndroid && settings.vpnMode;
    return DiscordPresenceSnapshot(
      state: state,
      protocolKey: protoKey,
      protocolLabel: protoLabel,
      settings: settings,
      countryCode: connectedCountryCode,
      countryLabel: connectedCountryLabel,
      city: connectedCity,
      connectedAt: connectedAt,
      fullTunnel: fullTunnel,
    );
  }

  void _syncDiscordRpc() {
    if (_disposed) return;
    discordRpc.update(_buildDiscordSnapshot());
  }

  /// Forces a clean Discord Rich Presence reconnect and presence refresh.
  Future<void> reconnectDiscordRpc() async {
    if (_disposed) return;
    await discordRpc.reconnect(snapshot: _buildDiscordSnapshot());
  }

  /// Current download / upload speed in bytes per second (the newest sample).
  double get downNow => downRate.isEmpty ? 0 : downRate.last;
  double get upNow => upRate.isEmpty ? 0 : upRate.last;

  /// "1.4 MB/s", "820 KB/s", "0 B/s".
  static String formatRate(double bytesPerSecond) {
    const units = ['B/s', 'KB/s', 'MB/s', 'GB/s'];
    var v = bytesPerSecond < 0 ? 0.0 : bytesPerSecond;
    var u = 0;
    while (v >= 1000 && u < units.length - 1) {
      v /= 1024;
      u++;
    }
    final text = u == 0 || v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return '$text ${units[u]}';
  }

  void _scheduleNotify() {
    // Batch bursts of log lines: cheap phones stay smooth even with verbose logs.
    _notifyTimer ??= Timer(const Duration(milliseconds: 450), () {
      _notifyTimer = null;
      _notify();
    });
  }

  /// Resets cached WARP/MASQUE/Gool keys so a brand-new WARP identity is
  /// automatically generated on the next connection (normal connections also
  /// provision a WARP key automatically whenever one is missing).
  Future<String> regenerateWarpKey() async {
    if (state != CoreState.stopped) {
      await stop();
    }
    final removed = await backend.resetWarpIdentity();
    _gui(
      removed > 0
          ? '[gui] cleared $removed saved WARP identity file(s) — a fresh WARP key will be generated automatically on next connect'
          : '[gui] WARP identity reset — a fresh WARP key will be generated automatically on next connect',
    );
    _notify();
    return removed > 0
        ? 'WARP key reset ($removed cached identity file${removed == 1 ? '' : 's'} cleared). A fresh key will be generated automatically on your next connect.'
        : 'Ready — a fresh WARP key will be generated automatically on your next connect.';
  }

  Future<void> shutdown() async {
    if (_session != null) {
      _closeSession(SessionEnd.appClosed);
      await history.save();
    }
    await backend.shutdown();
  }

  /// Verifies REAL end-to-end internet traffic through the tunnel before marking Connected.
  /// - If traffic passes: records the real measured RTT (ms) immediately and transitions to Connected.
  /// - If traffic fails: in Auto mode automatically fails over to the next protocol; in manual mode
  ///   stops the dead tunnel and reports a clear error instead of falsely showing Connected.
  Future<bool> _verifyAndMarkConnected(int run) async {
    if (_verifying || _run != run || state == CoreState.stopped || state == CoreState.stopping) {
      return false;
    }
    _verifying = true;
    _attemptTimer?.cancel();
    _attemptTimer = null;
    int? verifiedMs;

    try {
      if (backend.platformLabel != 'test' && !settings.dnsOnly && !settings.verifyRealConnection) {
        _gui('[gui] real connection pre-test is OFF — connecting directly');
      } else if (backend.platformLabel != 'test' && !settings.dnsOnly && (usesTor || settings.astralOnly) && _coreVerifiedMs != null) {
        verifiedMs = _coreVerifiedMs;
        _gui('[gui] using core-verified ${settings.astralOnly ? 'Astral' : 'Towix'} throughput ($verifiedMs ms)');
      } else if (backend.platformLabel != 'test' && !settings.dnsOnly) {
        _gui('[gui] testing real internet connectivity through tunnel…');
        _notify();

        // Give the local SOCKS5 / Android VPN interface a brief moment to settle.
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (_run != run || state == CoreState.stopped || state == CoreState.stopping) {
          return false;
        }

        // For Astral (Aether + Psiphon), probe via its local HTTP proxy first (single
        // lightweight HTTP 204, identical to OryvexPulse) instead of blasting 6 parallel
        // HTTPS connections through Psiphon's SOCKS5 server.
        if (settings.astralOnly) {
          final httpProxyPort = backend.platformLabel == 'android'
              ? (settings.socksPort + 1)
              : settings.httpPort;
          final mirrorProbes = NetworkConfigService.current.probeUrls
              .map((u) => 'http://${u.host}${u.path.isEmpty ? '/' : u.path}')
              .toList(growable: false);
          final httpProbeUrls = mirrorProbes.isNotEmpty
              ? mirrorProbes
              : const <String>[
                  'http://cp.cloudflare.com/generate_204',
                  'http://connectivitycheck.gstatic.com/generate_204',
                  'http://1.1.1.1/cdn-cgi/trace',
                ];
          for (final u in httpProbeUrls) {
            if (_run != run || state == CoreState.stopped || state == CoreState.stopping) {
              return false;
            }
            if (_coreVerifiedMs != null) {
              verifiedMs = _coreVerifiedMs;
              break;
            }
            final sw = Stopwatch()..start();
            final client = HttpClient()
              ..connectionTimeout = const Duration(seconds: 6)
              ..findProxy = (_) => 'PROXY 127.0.0.1:$httpProxyPort';
            try {
              final req = await client.getUrl(Uri.parse(u)).timeout(const Duration(seconds: 7));
              req.followRedirects = false;
              final res = await req.close().timeout(const Duration(seconds: 7));
              await res.drain<void>().timeout(const Duration(seconds: 2));
              sw.stop();
              if (res.statusCode >= 200 && res.statusCode < 400) {
                verifiedMs = sw.elapsedMilliseconds.clamp(1, 9999);
                break;
              }
            } catch (_) {
              sw.stop();
            } finally {
              client.close(force: true);
            }
          }
        }

        final port = (settings.bypassOnly || settings.veyloOnly) ? null : settings.socksPort;
        // Put non-Cloudflare endpoints first so Cloudflare Worker VLESS/Trojan/SS tunnels
        // (which block outbound connect() to Cloudflare-proxied domains) verify immediately.
        final netCfg = NetworkConfigService.current;
        final probes = usesTor ? netCfg.torTunnelProbes : netCfg.tunnelProbes;
        final probeTimeout = (usesTor || settings.astralOnly) ? const Duration(seconds: 16) : const Duration(seconds: 12);
        // Reject 3xx captive-portal / ISP block-page redirects on non-Tor probes.
        final maxOkStatus = usesTor ? 400 : 300;
        String? verifiedHost;

        for (var round = 0; round < 2 && verifiedMs == null; round++) {
          if ((usesTor || settings.astralOnly) && _coreVerifiedMs != null) {
            verifiedMs = _coreVerifiedMs;
            verifiedHost = settings.astralOnly ? 'astral-core' : 'towix-core';
            break;
          }
          if (_run != run || state == CoreState.stopped || state == CoreState.stopping) {
            return false;
          }
          if (round > 0) {
            await Future<void>.delayed(const Duration(milliseconds: 600));
            if (_run != run || state == CoreState.stopped || state == CoreState.stopping) {
              return false;
            }
          }
          // Race to FIRST successful 2xx probe instead of waiting for slow/blocked probes to time out.
          final winner = Completer<(int, String)?>();
          var remaining = probes.length;
          for (final target in probes) {
            unawaited(() async {
              final sw = Stopwatch()..start();
              try {
                final reply = await HttpsGet.fetch(
                  target.$1,
                  target.$2,
                  socksPort: port,
                  timeout: probeTimeout,
                );
                sw.stop();
                if (reply.statusCode >= 200 && reply.statusCode < maxOkStatus) {
                  if (!winner.isCompleted) {
                    winner.complete((sw.elapsedMilliseconds.clamp(1, 9999), target.$1));
                  }
                  return;
                }
              } catch (_) {
                sw.stop();
              } finally {
                remaining--;
                if (remaining == 0 && !winner.isCompleted) winner.complete(null);
              }
            }());
          }
          final res = await winner.future;
          if (res != null) {
            verifiedMs = res.$1;
            verifiedHost = res.$2;
          }
        }
        if (verifiedMs != null) {
          lastRealTestPassed = true;
          lastRealTestMs = verifiedMs;
          lastRealTestHost = verifiedHost;
        } else {
          lastRealTestPassed = false;
        }

        if (_run != run || state == CoreState.stopped || state == CoreState.stopping) {
          return false;
        }

        if (verifiedMs == null && (usesTor || settings.astralOnly) && _coreVerifiedMs != null) {
          verifiedMs = _coreVerifiedMs;
          _gui('[gui] using core-verified ${settings.astralOnly ? 'Astral' : 'Towix'} throughput ($verifiedMs ms)');
        }

        if (verifiedMs == null) {
          _gui('[gui] connectivity test failed: tunnel did not pass real traffic');
          if (isAuto && !_switching) {
            unawaited(_failover(run, 'tunnel opened but internet test failed'));
          } else {
            unawaited(_retryOrFail(
              run,
              'tunnel opened but internet test failed',
              finalError: 'Tunnel opened, but real internet test failed after $maxConnectAttempts attempts. Try Auto or another connection.',
            ));
          }
          return false;
        }
      }

      if (_run != run || state == CoreState.stopped || state == CoreState.stopping) {
        return false;
      }

      _attemptTimer?.cancel();
      _attemptTimer = null;
      final first = connectedAt == null;
      state = CoreState.connected;
      _reconnectTries = 0;
      if (backend.platformLabel != 'test') {
        unawaited(NetworkConfigService.refreshInBackground(
          socksPort: (settings.bypassOnly || settings.veyloOnly) ? null : settings.socksPort,
          force: NetworkConfigService.source != NetworkConfigSource.mirror,
        ));
      }
      _consecutivePingFails = 0;
      exitNodeFailCount = 0;
      _exitNodeModalTriggered = false;
      connectedAt ??= DateTime.now();
      lastError = null;
      if (verifiedMs != null) {
        pingMs = verifiedMs;
        pingAt = DateTime.now();
        pingSamples.add(verifiedMs);
        if (pingSamples.length > 16) pingSamples.removeAt(0);
        final via = lastRealTestHost != null ? ' via $lastRealTestHost' : '';
        _gui('[gui] connected: real internet verified$via ($verifiedMs ms)');
      } else {
        _gui('[gui] connected: tunnel and proxy are up');
      }
      _openSession();
      _stallReconnects = 0;
      if (backend.platformLabel != 'test') {
        unawaited(NetworkMemory.detectCurrentNetworkKey().then((k) {
          if (_run == run && state == CoreState.connected) _connectedNetworkKey = k;
        }));
      }
      final connectedProto = activeProtocol ?? settings.protocol;
      if (connectedProto.isNotEmpty && connectedProto != 'auto') {
        unawaited(NetworkMemory.recordSuccess(protocol: connectedProto, pingMs: verifiedMs));
      }
      if (first && isAuto && activeProtocol != null) {
        _gui('[gui] auto: connected with ${Choices.protocolLong(activeProtocol!)}');
      }
      _notify();
      unawaited(_resolveConnectedLocation(run));
      _startAutoPing(run);
      return true;
    } finally {
      _verifying = false;
    }
  }

  /// Runs an on-demand end-to-end real internet connectivity check through the active tunnel,
  /// rejecting 3xx ISP hijack redirects and updating live latency & verified telemetry.
  Future<bool> runManualRealConnectionTest() async {
    if (state != CoreState.connected || testingRealConnection) return false;
    final run = _run;
    testingRealConnection = true;
    _notify();
    try {
      final usesTor = activeProtocol == 'tor' || settings.torOnly || settings.towixOnly;
      final directMode = settings.bypassOnly || settings.veyloOnly || settings.mitmOnly;
      final port = directMode ? null : settings.socksPort;
      final netCfg = NetworkConfigService.current;
      final timeout = Duration(
        milliseconds: (usesTor || settings.astralOnly)
            ? math.max(netCfg.realPingTimeoutMs, 12000)
            : math.min(netCfg.realPingTimeoutMs, 9000),
      );
      final interPass = Duration(milliseconds: netCfg.realPingInterPassDelayMs);
      final urls = <String>[
        netCfg.realPingTestUrl,
        ...netCfg.realPingFallbackUrls,
      ].where((u) => u.startsWith('https://')).toSet().toList();

      // Race all real-ping endpoints in parallel (v2rayN/NG 2-pass Keep-Alive 200/204 check)
      // so the fastest verified endpoint resolves immediately instead of waiting sequentially.
      final winner = Completer<(int, String)?>();
      var pending = 0;

      void launchProbe(Future<(int, String)?> Function() fn) {
        pending++;
        unawaited(fn().then((val) {
          if (val != null && !winner.isCompleted) {
            winner.complete(val);
          }
        }).catchError((_) {}).whenComplete(() {
          pending--;
          if (pending == 0 && !winner.isCompleted) {
            winner.complete(null);
          }
        }));
      }

      if (settings.astralOnly) {
        final httpProxyPort = backend.platformLabel == 'android'
            ? (settings.socksPort + 1)
            : settings.httpPort;
        for (final url in urls.take(3)) {
          final httpUrl = url.replaceFirst('https://', 'http://');
          launchProbe(() async {
            final ms = await HttpsGet.probeViaHttpProxy(
              httpUrl,
              proxyPort: httpProxyPort,
              timeout: timeout,
            );
            if (ms != null && ms > 0) {
              return (ms, Uri.tryParse(url)?.host ?? url);
            }
            return null;
          });
        }
      }

      for (final url in urls) {
        launchProbe(() async {
          final ms = await HttpsGet.measureRealPingUrl(
            url,
            socksPort: port,
            timeout: timeout,
            interPassDelay: interPass,
          );
          if (ms != null && ms > 0) {
            return (ms, Uri.tryParse(url)?.host ?? url);
          }
          return null;
        });
      }

      final res = pending == 0 ? null : await winner.future;
      if (_run != run || state != CoreState.connected) return false;
      if (res != null) {
        lastRealTestPassed = true;
        lastRealTestMs = res.$1;
        lastRealTestHost = res.$2;
        pingMs = res.$1;
        pingAt = DateTime.now();
        pingSamples.add(res.$1);
        if (pingSamples.length > 16) pingSamples.removeAt(0);
        _gui('[gui] real connection verified via ${res.$2} (${res.$1} ms)');
        return true;
      } else {
        lastRealTestPassed = false;
        _gui('[gui] real connection test failed: no 2xx response through tunnel');
        return false;
      }
    } finally {
      testingRealConnection = false;
      _notify();
    }
  }

  void _startAutoPing(int run) {
    _pingTimer?.cancel();
    if (backend.platformLabel == 'test') return;
    // Warm up briefly so local SOCKS5/VPN is ready, then retry quickly if first probe missed.
    Future<void>.delayed(const Duration(milliseconds: 650), () async {
      if (_run != run || state != CoreState.connected) return;
      await measurePing();
      if (_run == run && state == CoreState.connected && pingMs == null) {
        await Future<void>.delayed(const Duration(milliseconds: 2200));
        if (_run == run && state == CoreState.connected) {
          await measurePing();
        }
      }
    });
    _pingTimer = Timer.periodic(const Duration(seconds: 12), (_) async {
      if (_run != run || state != CoreState.connected) {
        _pingTimer?.cancel();
        _pingTimer = null;
        return;
      }
      // Lightweight local interface check (no external traffic) to catch Wi-Fi <-> 4G/5G
      // or adapter changes on Windows/Android and verify/recover the tunnel immediately.
      try {
        final currentNet = await NetworkMemory.detectCurrentNetworkKey()
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (_run != run || state != CoreState.connected) return;
        if (currentNet != null &&
            _connectedNetworkKey != null &&
            currentNet != _connectedNetworkKey) {
          final prevNet = _connectedNetworkKey;
          _connectedNetworkKey = currentNet;
          _gui('[gui] network changed ($prevNet -> $currentNet) — verifying tunnel');
          await measurePing();
          if (_run == run &&
              state == CoreState.connected &&
              pingMs == null &&
              settings.autoReconnect &&
              !_switching) {
            _gui('[gui] network switch broke active sockets — reconnecting immediately');
            if (isAuto && _autoOrderForRun.length > 1) {
              unawaited(_midSessionAutoFailover(run));
            } else {
              unawaited(reconnect());
            }
          }
          return;
        } else if (currentNet != null && _connectedNetworkKey == null) {
          _connectedNetworkKey = currentNet;
        }
      } catch (_) {}
      if (!pingBusy) unawaited(measurePing());
    });
  }

  /// Public manual refresh for My Location card.
  Future<void> refreshLocation() async {
    if (state != CoreState.connected || _resolvingLocation) return;
    connectedCountryCode = null;
    locationUnavailable = false;
    connectedCountryLabel = null;
    connectedCity = null;
    connectedIsp = null;
    connectedIp = null;
    connectedLat = null;
    connectedLon = null;
    _notify();
    await _resolveConnectedLocation(_run);
  }

  /// Returns the currently selected Xray profile, or null when Auto is selected.
  XrayProfile? get selectedXrayProfile {
    if (settings.xraySelectedId == XrayEngine.autoProfileId) return null;
    for (final p in settings.xrayProfiles) {
      if (p.id == settings.xraySelectedId) return p;
    }
    return null;
  }

  /// Imports one or more Xray URIs, Base64 bundles, or raw Xray JSON configs.
  Future<int> importXrayText(String rawText) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return 0;
    // If the pasted text is a single http(s) subscription URL, fetch it as a subscription.
    if (!trimmed.contains('\n') &&
        (trimmed.startsWith('http://') || trimmed.startsWith('https://')) &&
        !trimmed.contains('@')) {
      final res = await addXraySubscription(trimmed);
      return res.profiles.length;
    }
    final parsed = XrayEngine.parseMany(trimmed);
    if (parsed.isEmpty) return 0;
    var added = 0;
    await updateSettings((x) {
      final byId = <String, XrayProfile>{for (final p in x.xrayProfiles) p.id: p};
      for (final p in parsed) {
        if (!byId.containsKey(p.id)) added++;
        byId[p.id] = p;
      }
      x.xrayProfiles = byId.values.toList();
      if (parsed.length == 1) x.xraySelectedId = parsed.first.id;
    });
    return added > 0 ? added : parsed.length;
  }

  /// Fetches and saves an Xray subscription URL and imports its servers.
  Future<XraySubImportResult> addXraySubscription(String url, {String? name, String? existingId}) async {
    xraySubBusy = true;
    _notify();
    try {
      final res = await XrayEngine.fetchSubscription(url: url, customName: name, existingId: existingId);
      await updateSettings((x) {
        final subs = x.xraySubscriptions.where((s) => s.id != res.subscription.id).toList()
          ..add(res.subscription);
        x.xraySubscriptions = subs;
        final kept = x.xrayProfiles.where((p) => p.subscriptionId != res.subscription.id).toList()
          ..addAll(res.profiles);
        x.xrayProfiles = kept;
      });
      return res;
    } finally {
      xraySubBusy = false;
      _notify();
    }
  }

  /// Refreshes all saved Xray subscriptions.
  Future<int> refreshAllXraySubscriptions() async {
    if (xraySubBusy || settings.xraySubscriptions.isEmpty) return 0;
    xraySubBusy = true;
    _notify();
    var total = 0;
    try {
      final subs = List<XraySubscription>.of(settings.xraySubscriptions);
      for (final sub in subs) {
        try {
          final res = await XrayEngine.fetchSubscription(url: sub.url, customName: sub.name, existingId: sub.id);
          total += res.profiles.length;
          await updateSettings((x) {
            x.xraySubscriptions = x.xraySubscriptions
                .map((s) => s.id == sub.id ? res.subscription : s)
                .toList();
            x.xrayProfiles = x.xrayProfiles.where((p) => p.subscriptionId != sub.id).toList()
              ..addAll(res.profiles);
          });
        } catch (_) {}
      }
      return total;
    } finally {
      xraySubBusy = false;
      _notify();
    }
  }

  Future<void> deleteXrayProfile(String id) async {
    await updateSettings((x) {
      x.xrayProfiles = x.xrayProfiles.where((p) => p.id != id).toList();
      if (x.xraySelectedId == id) x.xraySelectedId = XrayEngine.autoProfileId;
    });
    xrayPings.remove(id);
    _notify();
  }

  Future<void> deleteXraySubscription(String subId) async {
    await updateSettings((x) {
      x.xraySubscriptions = x.xraySubscriptions.where((s) => s.id != subId).toList();
      x.xrayProfiles = x.xrayProfiles.where((p) => p.subscriptionId != subId).toList();
      if (x.xrayProfiles.every((p) => p.id != x.xraySelectedId)) {
        x.xraySelectedId = XrayEngine.autoProfileId;
      }
    });
    _notify();
  }

  /// Rotates to the next protocol in [_autoOrderForRun] when an active Auto tunnel stalls.
  Future<void> _midSessionAutoFailover(int run) async {
    if (_run != run || _switching || !isAuto || state != CoreState.connected) return;
    final stalledProto = activeProtocol ?? '';
    if (stalledProto.isNotEmpty) {
      unawaited(NetworkMemory.recordFailure(protocol: stalledProto));
    }
    _switching = true;
    _run = run + 1;
    state = CoreState.reconnecting;
    _notify();
    try {
      await backend.stop();
    } catch (_) {}
    _switching = false;
    if (_cancelRequested || _disposed) {
      _cancelRequested = false;
      _markStopped();
      _notify();
      return;
    }
    autoIndex = (autoIndex + 1) % _autoOrderForRun.length;
    lastError = null;
    await _launch();
  }

  /// Removes duplicate Xray servers and any servers that failed ping (-1).
  Future<({int duplicatesRemoved, int deadRemoved})> cleanXrayProfiles() async {
    final before = settings.xrayProfiles;
    if (before.isEmpty) return (duplicatesRemoved: 0, deadRemoved: 0);

    final seenKeys = <String>{};
    final kept = <XrayProfile>[];
    var duplicatesRemoved = 0;
    var deadRemoved = 0;

    for (final p in before) {
      final ping = xrayPings[p.id];
      if (ping != null && ping < 0) {
        deadRemoved++;
        continue;
      }
      final sig = '${p.protocol.name}|${p.host.toLowerCase()}|${p.port}|${p.rawUri}';
      if (!seenKeys.add(sig)) {
        duplicatesRemoved++;
        continue;
      }
      kept.add(p);
    }

    if (duplicatesRemoved > 0 || deadRemoved > 0) {
      await updateSettings((x) {
        x.xrayProfiles = kept;
        if (x.xraySelectedId != XrayEngine.autoProfileId &&
            x.xrayProfiles.every((p) => p.id != x.xraySelectedId)) {
          x.xraySelectedId = XrayEngine.autoProfileId;
        }
      });
      final keptIds = kept.map((p) => p.id).toSet();
      xrayPings.removeWhere((id, _) => !keptIds.contains(id));
      _notify();
    }

    return (duplicatesRemoved: duplicatesRemoved, deadRemoved: deadRemoved);
  }

  /// Refreshes a single saved Xray subscription by ID.
  Future<int> refreshXraySubscription(String subId) async {
    if (xraySubBusy) return 0;
    final idx = settings.xraySubscriptions.indexWhere((s) => s.id == subId);
    if (idx < 0) return 0;
    final sub = settings.xraySubscriptions[idx];
    xraySubBusy = true;
    _notify();
    try {
      final res = await XrayEngine.fetchSubscription(url: sub.url, customName: sub.name, existingId: sub.id);
      await updateSettings((x) {
        x.xraySubscriptions = x.xraySubscriptions
            .map((s) => s.id == sub.id ? res.subscription : s)
            .toList();
        x.xrayProfiles = x.xrayProfiles.where((p) => p.subscriptionId != sub.id).toList()
          ..addAll(res.profiles);
      });
      return res.profiles.length;
    } finally {
      xraySubBusy = false;
      _notify();
    }
  }

  /// Tests real HTTP delay (v2rayN style) or TCP latency across all or a [subset] of Xray profiles.
  /// Immediately cancels any running Xray Real Ping, SpeedTest, or MixedTest,
  /// terminating all active temporary Xray processes and keeping already-measured results.
  void stopXrayTests() {
    _xrayCancelToken?.cancel();
    _xrayCancelToken = null;
    if (xrayPinging) {
      xrayPinging = false;
      xrayTestMode = null;
      _gui('[gui] stopped Xray test ($xrayTestDone/$xrayTestTotal completed)');
      _notify();
    }
  }

  /// Removes profiles in [subset] (or all saved Xray profiles) whose last ping failed (`-1`).
  Future<int> cleanFailedXrayProfiles({List<XrayProfile>? subset}) async {
    final targetIds = (subset ?? settings.xrayProfiles).map((p) => p.id).toSet();
    final failedIds = targetIds.where((id) => (xrayPings[id] ?? 0) < 0).toSet();
    if (failedIds.isEmpty) return 0;
    await updateSettings((s) {
      s.xrayProfiles.removeWhere((p) => failedIds.contains(p.id));
      if (failedIds.contains(s.xraySelectedId)) {
        s.xraySelectedId = XrayEngine.autoProfileId;
      }
    });
    for (final id in failedIds) {
      xrayPings.remove(id);
      xraySpeeds.remove(id);
    }
    _notify();
    return failedIds.length;
  }

  Future<void> pingAllXrayProfiles({List<XrayProfile>? subset, bool sequential = false}) async {
    final profiles = List<XrayProfile>.of(subset ?? settings.xrayProfiles);
    if (xrayPinging || profiles.isEmpty) return;
    final token = XrayTestCancelToken();
    _xrayCancelToken = token;
    xrayPinging = true;
    xrayTestMode = XrayTestMode.realPing;
    xrayTestDone = 0;
    xrayTestTotal = profiles.length;
    for (final p in profiles) {
      xrayPings.remove(p.id);
    }
    _notify();
    final useReal = settings.xrayRealPing;
    final nameById = <String, String>{for (final p in profiles) p.id: p.name};
    var okCount = 0;
    logActivity(
      'xray',
      'Starting Xray ${useReal ? 'Real Ping' : 'TCP Ping'} for ${profiles.length} profile(s)…',
      progress: true,
    );
    try {
      if (useReal) {
        final seen = <String>{};
        await XrayEngine.realPingBatch(
          profiles,
          settings,
          sequential: sequential,
          maxConcurrency: sequential ? 1 : settings.xrayPingConcurrency.clamp(4, 8),
          cancelToken: token,
          onResult: (id, ms) {
            if (token.isCancelled) return;
            xrayPings[id] = ms ?? -1;
            if (seen.add(id)) {
              xrayTestDone = seen.length;
              final pname = nameById[id] ?? id;
              if (ms != null && ms > 0) {
                okCount++;
                logActivity('xray', '$pname -> $ms ms', success: true);
              } else {
                logActivity('xray', '$pname -> unreachable (timeout/fail)', level: LogLevel.warn);
              }
            }
            _notify();
          },
        );
      } else {
        final workers = sequential ? 1 : 6;
        var idx = 0;
        await Future.wait(List<Future<void>>.generate(math.min(workers, profiles.length), (_) async {
          while (!token.isCancelled) {
            final i = idx++;
            if (i >= profiles.length) break;
            final p = profiles[i];
            final ms = await XrayEngine.pingProfile(p);
            if (token.isCancelled) break;
            xrayPings[p.id] = ms ?? -1;
            xrayTestDone++;
            if (ms != null && ms > 0) {
              okCount++;
              logActivity('xray', '${p.name} -> $ms ms (TCP)', success: true);
            } else {
              logActivity('xray', '${p.name} -> unreachable (TCP)', level: LogLevel.warn);
            }
            _notify();
          }
        }));
      }
      if (!token.isCancelled) {
        logActivity(
          'xray',
          'Xray ping finished: $okCount/${profiles.length} reachable',
          success: okCount > 0,
          level: okCount > 0 ? LogLevel.info : LogLevel.warn,
        );
      } else {
        logActivity('xray', 'Xray ping cancelled by user', level: LogLevel.warn);
      }
    } finally {
      if (identical(_xrayCancelToken, token)) {
        _xrayCancelToken = null;
        xrayPinging = false;
        xrayTestMode = null;
        _notify();
      }
    }
  }

  /// Runs v2rayN-style SpeedTest (sequential `concurrency = 1`) or MixedTest (`concurrency = 4`):
  /// Stage 1 Real Ping -> Stage 2 Streaming Download Speed (`MB/s`). Cancellable via [stopXrayTests].
  Future<void> speedTestXrayProfiles({List<XrayProfile>? subset, bool mixed = false}) async {
    final profiles = List<XrayProfile>.of(subset ?? settings.xrayProfiles);
    if (xrayPinging || profiles.isEmpty) return;
    final token = XrayTestCancelToken();
    _xrayCancelToken = token;
    xrayPinging = true;
    xrayTestMode = mixed ? XrayTestMode.mixedtest : XrayTestMode.speedtest;
    xrayTestDone = 0;
    xrayTestTotal = profiles.length;
    for (final p in profiles) {
      xrayPings.remove(p.id);
      xraySpeeds[p.id] = 0.0;
    }
    _notify();
    final nameById = <String, String>{for (final p in profiles) p.id: p.name};
    logActivity(
      'xray',
      'Starting Xray ${mixed ? 'MixedTest' : 'SpeedTest'} for ${profiles.length} profile(s)…',
      progress: true,
    );
    try {
      final doneIds = <String>{};
      await XrayEngine.speedTestProfiles(
        profiles,
        settings,
        mixed: mixed,
        mixedConcurrency: settings.xrayMixedConcurrency,
        cancelToken: token,
        onPing: (id, ms) {
          if (token.isCancelled) return;
          xrayPings[id] = ms ?? -1;
          _notify();
        },
        onSpeed: (id, mbps) {
          if (token.isCancelled) return;
          xraySpeeds[id] = mbps;
          if (doneIds.add(id)) {
            xrayTestDone = doneIds.length;
            final pname = nameById[id] ?? id;
            if (mbps > 0) {
              logActivity('xray', '$pname -> ${mbps.toStringAsFixed(2)} MB/s', success: true);
            } else {
              logActivity('xray', '$pname -> speed test failed', level: LogLevel.warn);
            }
          }
          _notify();
        },
      );
      if (!token.isCancelled) {
        logActivity('xray', 'Xray ${mixed ? 'MixedTest' : 'SpeedTest'} finished (${doneIds.length}/${profiles.length})', success: true);
      }
    } finally {
      if (identical(_xrayCancelToken, token)) {
        _xrayCancelToken = null;
        xrayPinging = false;
        xrayTestMode = null;
        _notify();
      }
    }
  }

  /// Runs a live UDP port-53 race across all enabled Direct/DNS resolvers and updates
  /// [dnsRaceResults]. When [applyWinner] is true, saves the top Primary and Secondary IPs.
  Future<List<DnsRaceResult>> runDnsRace({bool applyWinner = true}) async {
    if (dnsRacing) return dnsRaceResults;
    dnsRacing = true;
    _notify();
    try {
      final servers = DirectDnsEngine.activeServers(
        userList: settings.dnsUserList,
        disabledDefaults: settings.dnsDisabledDefaults,
      );
      final domains = DirectDnsEngine.parseDomains(settings.dnsRaceDomains);
      final partial = <DnsRaceResult>[];
      final results = await DirectDnsEngine.race(
        servers: servers,
        domains: domains,
        onEach: (r) {
          partial.add(r);
          dnsRaceResults = List<DnsRaceResult>.of(partial)
            ..sort((a, b) => a.cost.compareTo(b.cost));
          _notify();
        },
      );
      dnsRaceResults = results;
      final ranked = DirectDnsEngine.rank(results);
      if (applyWinner && ranked.isNotEmpty) {
        await updateSettings((x) {
          x.dnsPrimary = ranked.first.server.ip;
          if (ranked.length > 1) x.dnsSecondary = ranked[1].server.ip;
        });
      }
      return results;
    } finally {
      dnsRacing = false;
      _notify();
    }
  }

  /// Measures live real-delay latency (ms) through the active VPN/proxy connection
  /// using V2rayN's exact 2-pass Keep-Alive HTTP `/generate_204` method:
  /// Pass 1 warms up the SOCKS5/TLS socket; Pass 2 measures true 1-RTT response headers
  /// on the warmed socket, with an instant 1-shot outlier guard against single-packet spikes.
  Future<void> measurePing() async {
    if (pingBusy || state != CoreState.connected || backend.platformLabel == 'test') return;
    final run = _run;
    pingBusy = true;
    _notify();
    try {
      final int? port = (settings.bypassOnly || settings.veyloOnly || settings.dnsOnly) ? null : settings.socksPort;
      final netCfg = NetworkConfigService.current;
      final rpTimeout = Duration(milliseconds: netCfg.realPingTimeoutMs);
      final rpDelay = Duration(milliseconds: netCfg.realPingInterPassDelayMs);
      final rpUrls = <String>[
        netCfg.realPingTestUrl,
        ...netCfg.realPingFallbackUrls,
      ].where((u) => u.startsWith('https://')).toSet().toList();

      int? measured;
      String? winningUrl;

      for (final url in rpUrls) {
        if (_run != run || state != CoreState.connected) return;
        final ms = await HttpsGet.measureRealPingUrl(
          url,
          socksPort: port,
          timeout: rpTimeout,
          interPassDelay: rpDelay,
        );
        if (ms != null && ms > 0) {
          measured = ms;
          winningUrl = url;
          break;
        }
      }

      // Outlier spike guard: if a single sample jumps > 2.2x recent median (and > 350ms),
      // run one instant confirmation probe on the same URL and keep the lower value.
      if (measured != null && winningUrl != null && pingSamples.length >= 2 && _run == run && state == CoreState.connected) {
        final recent = pingSamples.length > 5
            ? pingSamples.sublist(pingSamples.length - 5)
            : List<int>.of(pingSamples);
        recent.sort();
        final median = recent[recent.length ~/ 2];
        if (measured > 350 && measured > (median * 2.2).round()) {
          final confirm = await HttpsGet.measureRealPingUrl(
            winningUrl,
            socksPort: port,
            timeout: rpTimeout,
            interPassDelay: rpDelay,
          );
          if (confirm != null && confirm > 0 && confirm < measured) {
            measured = confirm;
          }
        }
      }

      if (_run == run && state == CoreState.connected) {
        if (measured != null) {
          _consecutivePingFails = 0;
          _stallReconnects = 0;
          final prevPing = pingMs;
          pingMs = measured;
          pingAt = DateTime.now();
          pingSamples.add(measured);
          if (pingSamples.length > 16) pingSamples.removeAt(0);
          if (prevPing == null || (measured - prevPing).abs() >= 25) {
            final host = winningUrl != null ? (Uri.tryParse(winningUrl)?.host ?? 'probe') : 'probe';
            logActivity('ping', 'Live latency: $measured ms via $host', success: true);
          }
        } else {
          _consecutivePingFails++;
          logActivity('ping', 'Latency check failed (attempt $_consecutivePingFails/5)', level: LogLevel.warn);
          if (_consecutivePingFails >= 5) {
            _gui('[gui] warning: 5 consecutive ping checks failed — connection may be stalled');
            pingMs = null;
            lastRealTestPassed = null;
            lastRealTestMs = null;
            lastRealTestHost = null;
            testingRealConnection = false;
            if (settings.autoReconnect && !_switching) {
              if (isAuto && _autoOrderForRun.length > 1) {
                _consecutivePingFails = 0;
                _gui('[gui] smart failover: switching to next Auto route');
                unawaited(_midSessionAutoFailover(run));
              } else if (settings.xrayOnly &&
                  settings.xraySelectedId == XrayEngine.autoProfileId &&
                  settings.xrayProfiles.length > 1) {
                _consecutivePingFails = 0;
                _gui('[gui] smart failover: re-selecting fastest Xray server');
                unawaited(reconnect());
              } else if (_stallReconnects < _maxStallReconnects) {
                _consecutivePingFails = 0;
                _stallReconnects++;
                if (settings.astralOnly && settings.astralCarrier == 'auto') {
                  _astralCarrierRotationOffset++;
                }
                _gui('[gui] watchdog: silent tunnel stall detected — reconnecting (attempt $_stallReconnects/$_maxStallReconnects)');
                unawaited(reconnect());
              }
            }
          }
        }
      }
    } catch (_) {
      // Best-effort ping measurement; never interrupts active tunnel.
    } finally {
      if (_run == run) {
        pingBusy = false;
        _notify();
      }
    }
  }

  /// Resolves the connected exit country and gateway in the background without blocking Connect.
  /// Works across ALL routes (Auto, WireGuard, MASQUE, MASQUE², Gool, Tor, Bypass, Fox)
  /// on both Desktop (SOCKS5) and Android (whole-device VPN or SOCKS5).
  Future<void> _resolveConnectedLocation(int run) async {
    if (_resolvingLocation || _run != run || state != CoreState.connected) return;
    _resolvingLocation = true;
    _notify();
    try {
      // 1. If Fox is active, inspect Fox status first.
      if (settings.foxOnly) {
        try {
          final status = await backend.foxRequest('GET', '/api/status');
          if (_run != run || state != CoreState.connected) return;
          final exit = status['exit'] is Map ? Map<String, dynamic>.from(status['exit'] as Map) : const <String, dynamic>{};
          final proxy = status['proxy'] is Map ? Map<String, dynamic>.from(status['proxy'] as Map) : const <String, dynamic>{};
          final ip = (exit['ipv4'] as String?)?.trim();
          final upstream = (proxy['upstream'] as String?)?.trim();
          if (ip != null && ip.isNotEmpty) {
            edge = ip;
          } else if (upstream != null && upstream.isNotEmpty) {
            edge ??= upstream;
          }
          final foxCandidates = <Object?>[
            proxy['country_code'],
            status['selection'],
            exit['country_code'],
          ];
          var cc = '';
          for (final raw in foxCandidates) {
            final v = (raw is String ? raw : '').trim().toLowerCase();
            if (isCountryCode(v) && v != 'xx' && v != 't1') {
              cc = v;
              break;
            }
          }
          final proxyName = (proxy['country'] as String?)?.trim() ?? '';
          final exitName = (exit['country'] as String?)?.trim() ?? '';
          final name = proxyName.isNotEmpty ? proxyName : exitName;
          final proxyCity = ((proxy['city'] ?? proxy['city_name']) as String?)?.trim() ?? '';
          if (isCountryCode(cc)) {
            connectedCountryCode = cc;
            connectedCountryLabel = name.isNotEmpty ? name : countryName(cc);
            if (proxyCity.isNotEmpty) connectedCity = proxyCity;
            _notify();
          }
        } catch (_) {}
      }

      // 2. If Tor or Astral already reported a concrete exit country, use it.
      if (usesTor && connectedCountryCode == null) {
        final inUse = torExitInUse;
        if (inUse != null && isCountryCode(inUse)) {
          connectedCountryCode = inUse.toLowerCase();
          connectedCountryLabel = countryName(connectedCountryCode!);
          _notify();
        } else if (isCountryCode(settings.torExit)) {
          connectedCountryCode = (settings.torExit).toLowerCase();
          connectedCountryLabel = countryName(connectedCountryCode!);
          _notify();
        }
      }
      if (settings.astralOnly) {
        if (_astralTraceCc != null && isCountryCode(_astralTraceCc!)) {
          connectedCountryCode = _astralTraceCc!;
          connectedCountryLabel = countryName(_astralTraceCc!);
          _notify();
        } else if (connectedCountryCode == null) {
          final wanted = settings.astralRegion.trim().toLowerCase();
          if (isCountryCode(wanted)) {
            connectedCountryCode = wanted;
            connectedCountryLabel = countryName(wanted);
            _notify();
          }
        }
      }

      // 3. Probe GeoIP / Cloudflare trace through the active tunnel for ALL connection types
      //    (WireGuard, MASQUE, MASQUE², Gool, Tor, Bypass, Auto, and Fox fallback).
      //    Retries once after 2s in case the tunnel or SOCKS5 listener is still warming up.
      if (backend.platformLabel != 'test' && (connectedCountryCode == null || connectedCity == null || connectedIp == null || connectedLat == null || connectedLon == null)) {
        // Strictly probe exit IP/GeoIP through the active SOCKS5 tunnel (never direct)
        // unless running in Bypass-only mode. On Android the app is excluded from its own
        // VpnService, so a direct socket leaks the user's raw ISP location (e.g. Iran).
        final portsToTry = <int?>[
          if (settings.bypassOnly || settings.veyloOnly || settings.dnsOnly) null else settings.socksPort,
        ];

        for (var attempt = 0; attempt < 2; attempt++) {
          if (_run != run || state != CoreState.connected) return;
          if (attempt > 0) {
            await Future<void>.delayed(const Duration(milliseconds: 2200));
            if (_run != run || state != CoreState.connected) return;
          }
          for (final port in portsToTry) {
            if (connectedCountryCode != null && connectedCity != null && connectedIp != null && connectedLat != null && connectedLon != null) break;
            final found = await _probeExitCountry(run, socksPort: port);
            if (found && connectedCountryCode != null && connectedLat != null && connectedLon != null) break;
          }
          if (connectedCountryCode != null && connectedLat != null && connectedLon != null) break;
        }
      }
    } catch (_) {
      // Location probe is best-effort and never interrupts the active session.
    } finally {
      _resolvingLocation = false;
      _notify();
    }
  }

  /// Probes OryvexVPN's own Location APIs first, then falls back cleanly across
  /// 6 free external HTTPS GeoIP mirror APIs through the active tunnel so My Location
  /// resolves reliably even if one provider is rate-limited or unreachable.
  Future<bool> _probeExitCountry(int run, {int? socksPort}) async {
    if (_run == run && state == CoreState.connected && (connectedCity == null || connectedLat == null)) {
      locationUnavailable = false;
      final geoEndpoints = <(String, String)>[
        // Synced with GitHub Pages WhatIsMyIPAddress catalog (oryvex.top/myip/api/providers.json)
        ('ipwho.is', '/'),
        ('ipinfo.io', '/json'),
        ('api.ipquery.io', '/?format=json'),
        ('api.seeip.org', '/geoip'),
        ('freeipapi.com', '/api/json'),
        ('get.geojs.io', '/v1/ip/geo.json'),
        ('api.ip.sb', '/geoip'),
        ('ipapi.co', '/json/'),
        ('ipinfo.io', '/json'),
        ('reallyfreegeoip.org', '/json/'),
        ('ifconfig.co', '/json'),
        ('ip.guide', '/'),
        ('ident.me', '/json'),
      ];
      for (final (host, path) in geoEndpoints) {
        if (_run != run || state != CoreState.connected) return false;
        try {
          final reply = await HttpsGet.fetch(
            host,
            path,
            socksPort: socksPort,
            headers: const <String, String>{
              'User-Agent': 'OryvexVPN/2.0',
              'Accept': 'application/json',
            },
            timeout: (usesTor)
                ? const Duration(seconds: 9)
                : const Duration(seconds: 5),
          );
          if (!reply.ok || reply.body.isEmpty) continue;
          final low = reply.body.trimLeft().toLowerCase();
          if (low.startsWith('<!doctype html') || low.startsWith('<html') || low.contains('error 1027')) {
            continue;
          }
          final decoded = jsonDecode(reply.body);
          if (decoded is! Map) continue;
          if (decoded['success'] == false || decoded['error'] == true) continue;

          final locObj = decoded['location'] is Map ? decoded['location'] as Map : const <String, dynamic>{};
          final cc = ((decoded['country_code'] ??
                      decoded['countryCode'] ??
                      decoded['country_iso'] ??
                      locObj['country_code'] ??
                      locObj['countryCode'] ??
                      decoded['country'] ??
                      locObj['country']) as String?)
                  ?.trim()
                  .toLowerCase() ??
              '';
          final cname = (decoded['country_name'] ??
                  decoded['countryName'] ??
                  locObj['country'] ??
                  decoded['country'])
              ?.toString()
              .trim() ??
              '';
          final city = ((decoded['city'] ?? decoded['cityName'] ?? locObj['city']) as String?)?.trim() ?? '';
          final ip = ((decoded['ip'] ??
                      decoded['clientIp'] ??
                      decoded['ipAddress'] ??
                      decoded['query']) as String?)
                  ?.trim() ??
              '';

          double? parseCoord(Object? raw) {
            if (raw is num) return raw.toDouble();
            if (raw is String) return double.tryParse(raw.trim());
            return null;
          }

          double? lat = parseCoord(decoded['latitude'] ?? decoded['lat'] ?? locObj['latitude'] ?? locObj['lat']);
          double? lon = parseCoord(decoded['longitude'] ?? decoded['lon'] ?? locObj['longitude'] ?? locObj['lon']);
          if ((lat == null || lon == null) && decoded['loc'] is String) {
            final parts = (decoded['loc'] as String).split(',');
            if (parts.length == 2) {
              lat ??= double.tryParse(parts[0].trim());
              lon ??= double.tryParse(parts[1].trim());
            }
          }

          var resolvedCc = cc;
          var resolvedName = (cname.length > 2) ? cname : (isCountryCode(cc) ? countryName(cc) : '');
          var resolvedCity = city;
          final coloCode = (decoded['colo'] as String?)?.trim().toUpperCase() ?? '';
          final isCloudflareIp = ip.startsWith('104.28.') ||
              ip.startsWith('172.70.') ||
              ip.startsWith('172.71.') ||
              ip.startsWith('162.158.') ||
              ip.toLowerCase().startsWith('2a09:bac') ||
              ip.toLowerCase().startsWith('2a06:98c0:');
          if (!settings.bypassOnly && !settings.veyloOnly &&
              isCloudflareIp &&
              coloCode.isNotEmpty &&
              _cfColoGeo.containsKey(coloCode)) {
            final cg = _cfColoGeo[coloCode]!;
            resolvedCc = cg.$1;
            resolvedName = countryName(cg.$1);
            resolvedCity = cg.$2;
            lat = cg.$3;
            lon = cg.$4;
          } else if (settings.astralOnly &&
              _astralTraceCc != null &&
              isCountryCode(_astralTraceCc!) &&
              (_astralTraceIp == null || ip.isEmpty || ip == _astralTraceIp) &&
              resolvedCc != _astralTraceCc) {
            // Authoritative Cloudflare trace location from Astral beats stale OVH/Linode WHOIS HQ GeoIP.
            resolvedCc = _astralTraceCc!;
            resolvedName = countryName(resolvedCc);
            final cg = _astralTraceColo != null ? _cfColoGeo[_astralTraceColo!] : null;
            if (cg != null && cg.$1 == resolvedCc) {
              resolvedCity = cg.$2;
              lat = cg.$3;
              lon = cg.$4;
            } else {
              resolvedCity = '';
            }
          }

          if (isCountryCode(resolvedCc) && resolvedCc != 'xx' && resolvedCc != 't1') {
            locationUnavailable = false;
            final foxLockedCc = (settings.foxOnly &&
                    connectedCountryCode != null &&
                    isCountryCode(connectedCountryCode!) &&
                    connectedCountryCode != resolvedCc)
                ? connectedCountryCode!
                : null;
            if (foxLockedCc == null) {
              connectedCountryCode = resolvedCc;
              connectedCountryLabel = resolvedName.isNotEmpty ? resolvedName : countryName(resolvedCc);
              if (resolvedCity.isNotEmpty) connectedCity = resolvedCity;
              if (lat != null && lon != null) {
                connectedLat = lat;
                connectedLon = lon;
              }
            }
            if (ip.isNotEmpty) {
              connectedIp = ip;
              edge = ip;
              _session?.gateway = ip;
            }
            final shownCc = (connectedCountryCode ?? resolvedCc).toUpperCase();
            final shownCity = (foxLockedCc != null ? (connectedCity ?? '') : resolvedCity);
            _gui('[+] connected location ${shownCity.isNotEmpty ? "$shownCity, " : ""}${connectedCountryLabel!} ($shownCc)${ip.isNotEmpty ? " · $ip" : ""}');
            final wantedAstral = settings.astralRegion.trim().toLowerCase();
            if (settings.astralOnly && wantedAstral.length == 2 && resolvedCc != wantedAstral) {
              _gui('[!] astral: requested ${wantedAstral.toUpperCase()} was unavailable at handshake; exited via ${resolvedCc.toUpperCase()}');
            }
            _notify();
            return true;
          }
        } catch (_) {
          continue;
        }
      }
      if (connectedCountryCode == null && _run == run && state == CoreState.connected) {
        locationUnavailable = true;
        _notify();
      }
    }
    return connectedCountryCode != null;
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelReconnect();
    _sub?.cancel();
    _notifyTimer?.cancel();
    _pingTimer?.cancel();
    unawaited(discordRpc.dispose());
    super.dispose();
  }
}
