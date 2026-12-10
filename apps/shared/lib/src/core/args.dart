import 'settings.dart';
import 'veylo_engine.dart';

bool usesMasqueCarrier(String protocol) =>
    protocol == 'masque' || protocol == 'gool' || protocol == 'mim';

/// Builds the oryvexcore command line for [s]. Every question the core could ask is answered
/// here, and stdin is never a terminal under the GUI, so the core never stops to prompt.
List<String> buildCoreArgs(
  CoreSettings s, {
  required String configPath,
  required bool android,
}) {
  // Fox is a separate Mozilla VPN service with its own account store and API.
  // Its platform backend starts that service; it is not an OryvexCore protocol.
  if (s.foxOnly || s.dnsOnly || s.xrayOnly) return const <String>[];
  final host = s.shareLan ? '0.0.0.0' : '127.0.0.1';
  final args = <String>[
    '--config', configPath,
    '--bind', '$host:${s.socksPort}',
  ];

  if (s.bypassOnly) {
    // No tunnel and no WARP identity: the core runs its bypass engine on the SOCKS5 port.
    args.add('--bypass');
    switch (s.ip) {
      case 'v6':
        args.add('-6');
      case 'both':
        args.add('--dual');
      default:
        args.add('-4');
    }
    args.add(s.bypassDoh ? '--bypass-doh' : '--bypass-no-doh');
    final quicMode = s.bypassQuicMode == 'desync'
        ? 'desync'
        : (s.bypassQuicMode == 'keep' || !s.bypassDropQuic ? 'keep' : 'drop');
    switch (quicMode) {
      case 'desync':
        args.add('--bypass-desync-quic');
      case 'keep':
        args.add('--bypass-keep-quic');
      default:
        args.add('--bypass-drop-quic');
    }
    final profile = Choices.bypassProfiles.containsKey(s.bypassProfile) ? s.bypassProfile : 'balanced';
    if (profile != 'balanced') {
      args.addAll(['--bypass-profile', profile]);
    }
    final trimmedCfg = configPath.trim();
    if (trimmedCfg.isNotEmpty) {
      final sep = trimmedCfg.contains('\\') ? '\\' : '/';
      final idx = trimmedCfg.lastIndexOf(sep);
      final cachePath = idx < 0
          ? 'bypass_strategy_cache.tsv'
          : '${trimmedCfg.substring(0, idx)}${sep}bypass_strategy_cache.tsv';
      args.addAll(['--bypass-strategy-cache', cachePath]);
    }
    final dohUrls = s.bypassDohUrls.trim();
    if (dohUrls.isNotEmpty) {
      args.addAll(['--bypass-doh-urls', dohUrls]);
    }
  } else if (s.veyloOnly) {
    // Veylo: serverless local shield combining DPI desync, encrypted DNS (DoH/DoT/ODoH/DNSCrypt),
    // curated Pi-hole style blocklists, live monitoring, and per-app firewall rules.
    args.add('--bypass');
    switch (s.ip) {
      case 'v6':
        args.add('-6');
      case 'both':
        args.add('--dual');
      default:
        args.add('-4');
    }
    args.add('--bypass-doh');
    args.add('--bypass-drop-quic');
    if (s.veyloDesyncEnabled) {
      args.addAll(['--bypass-profile', 'balanced']);
    }
    final trimmedCfg = configPath.trim();
    if (trimmedCfg.isNotEmpty) {
      final sep = trimmedCfg.contains('\\') ? '\\' : '/';
      final idx = trimmedCfg.lastIndexOf(sep);
      final cachePath = idx < 0
          ? 'veylo_strategy_cache.tsv'
          : '${trimmedCfg.substring(0, idx)}${sep}veylo_strategy_cache.tsv';
      args.addAll(['--bypass-strategy-cache', cachePath]);
    }
    final veyloDoh = VeyloCatalog.resolveEffectiveDohUrls(s);
    if (veyloDoh.isNotEmpty) {
      args.addAll(['--bypass-doh-urls', veyloDoh]);
    }
  } else if (s.towixOnly) {
    // Towix Core: full-auto obfuscated engine with warm-cache fast resume.
    args.add('--towix');
    final relay = s.towixRelayUrl.trim();
    if (s.towixRelayEnabled && relay.isNotEmpty) {
      args.addAll(['--towix-relay', relay]);
    }
  } else if (s.astralOnly) {
    // Astral: runs user-selected carrier (masque | wg | gool | mim) with OryvexPulse-style
    // MASQUE SNI, TLS fragmentation, scan, obfuscation, and Astral Core exit routing.
    final carrier = const <String>{'masque', 'wg', 'gool', 'mim'}.contains(s.astralCarrier)
        ? s.astralCarrier
        : 'masque';
    args.addAll(['--protocol', carrier, '--scan', s.astralScan]);
    switch (s.astralIp) {
      case 'v6':
        args.add('-6');
      case 'both':
        args.add('--dual');
      default:
        args.add('-4');
    }
    if (usesMasqueCarrier(carrier)) {
      args.add(s.astralTransport == 'h2' ? '--h2' : '--h3');
      final sni = s.astralMasqueSni.trim();
      if (sni.isNotEmpty) args.addAll(['--masque-sni', sni]);
    }
    if (s.astralFragment) args.add('--fragment');
    if (s.astralNoize != 'auto') args.addAll(['--noize', s.astralNoize]);
  } else if (s.torOnly) {
    // No tunnel: protocol, scan and carrier mean nothing, and Tor needs no WARP identity.
    args.add('--tor-only');
  } else {
    // auto is the app's own choice: the controller swaps in the protocol each Auto attempt
    // uses. WireGuard is the safe answer if one slips by.
    final protocol = Choices.autoOrder.contains(s.protocol) ? s.protocol : Choices.autoOrder.first;
    args.addAll(['--protocol', protocol, '--scan', s.scan]);
    switch (s.ip) {
      case 'v6':
        args.add('-6');
      case 'both':
        args.add('--dual');
      default:
        args.add('-4');
    }
    if (usesMasqueCarrier(protocol)) {
      args.add(s.transport == 'h2' ? '--h2' : '--h3');
    }
    if (s.fragment) args.add('--fragment');
    if (s.noize != 'auto') args.addAll(['--noize', s.noize]);
    args.add(s.quickReconnect ? '--quick-reconnect' : '--no-quick-reconnect');

    if (s.chain == 'tor') {
      args.addAll(['--tor', '--tor-bind', '$host:${s.torPort}']);
    }

    final peer = s.peer.trim();
    if (peer.isNotEmpty) args.addAll(['--peer', peer]);
    final dns = s.dns.trim();
    if (dns.isNotEmpty) args.addAll(['--dns', dns]);
  }

  if (s.usesTorExit && s.torExit != 'auto') {
    args.addAll(['--tor-exit', s.torExit]);
    if (s.torExitStrict) {
      args.add('--tor-exit-strict');
    }
    final isCountry = Choices.torExitMode(s.torExit) == 'country';
    if (isCountry && s.torExitBest) {
      args.add('--tor-exit-best');
    }
  }

  // Global whitelist (direct routing) & blocklist applied to every OryvexCore connection.
  final directRules = <String>[
    if (s.routeIranDirect) ...const <String>['ir', 'private'],
    ...s.parsedRouteDirectEntries,
  ];
  if (directRules.isNotEmpty) {
    args.addAll(['--route-direct', directRules.join(',')]);
  }
  final blockRules = <String>{
    ...s.parsedRouteBlockEntries,
    if (s.veyloOnly) ...VeyloCatalog.buildEffectiveBlockRules(s),
  }.toList();
  if (blockRules.isNotEmpty) {
    args.addAll(['--route-block', blockRules.join(',')]);
  }

  // On Windows, Bypass can route the system proxy directly to its local HTTP forwarder.
  // Android's whole-device VPN handles traffic below the app proxy layer, so it does not need
  // this extra listener unless the user explicitly asked for one.
  final wantHttp = s.hasHttpProxyListener(android: android);
  if (wantHttp) {
    args.addAll(['--http-proxy', '$host:${s.httpPort}']);
  }

  // Live traffic counters for the dashboard.
  args.addAll(['--stats', '--stats-secs', '2']);
  if (s.verbose) args.add('--verbose');

  args.addAll(splitArgs(s.extraArgs));
  return args;
}

/// Splits a user-typed argument string, honouring "double" and 'single' quotes.
List<String> splitArgs(String input) {
  final out = <String>[];
  final buf = StringBuffer();
  String? quote;
  var has = false;
  for (final ch in input.split('')) {
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      } else {
        buf.write(ch);
      }
      continue;
    }
    if (ch == '"' || ch == "'") {
      quote = ch;
      has = true;
    } else if (ch.trim().isEmpty) {
      if (has || buf.isNotEmpty) {
        out.add(buf.toString());
        buf.clear();
        has = false;
      }
    } else {
      buf.write(ch);
    }
  }
  if (has || buf.isNotEmpty) out.add(buf.toString());
  return out;
}
