import 'network_config_service.dart';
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
  final umbraChain = s.umbraOnly && s.umbraMode == 'chain';
  final args = <String>[
    '--config', configPath,
    '--bind', umbraChain ? '127.0.0.1:0' : '$host:${s.socksPort}',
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
    final strat = s.bypassStrategy.trim();
    if (strat.isNotEmpty) {
      args.addAll(['--bypass-strategy', strat]);
    }
    if (s.bypassDnsStrict) {
      args.add('--bypass-dns-strict');
    }
    final decoys = s.bypassDecoyNames.trim();
    if (decoys.isNotEmpty) {
      args.addAll(['--bypass-decoy-names', decoys]);
    }
    final blockIps = s.bypassBlockIps.trim();
    if (blockIps.isNotEmpty) {
      args.addAll(['--bypass-block-ips', blockIps]);
    }
    final fakeNetParts = <String>{
      if (android) '198.18.0.0/15',
      ...s.bypassFakeNets.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty),
    }.toList();
    if (fakeNetParts.isNotEmpty) {
      args.addAll(['--bypass-fake-nets', fakeNetParts.join(',')]);
    }
    final watchDomains = s.bypassWatchDomains.trim();
    if (watchDomains.isNotEmpty) {
      args.addAll(['--bypass-watch', watchDomains]);
    }
    if (s.bypassHttpOpen) {
      args.add('--bypass-http-open');
    }
    final upstream = s.bypassUpstreamProxy.trim();
    if (upstream.isNotEmpty) {
      args.addAll(['--bypass-upstream', upstream]);
    }
    final fallback = s.bypassFallbackProxy.trim();
    if (fallback.isNotEmpty) {
      args.addAll(['--bypass-fallback', fallback]);
    }
    final allowDomains = s.bypassAllowDomains.trim();
    if (allowDomains.isNotEmpty) {
      args.addAll(['--bypass-allow', allowDomains]);
    }
    final extraArgs = s.bypassExtraArgs.trim();
    if (extraArgs.isNotEmpty) {
      args.addAll(['--bypass-args', extraArgs]);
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
    if (android) {
      args.addAll(['--bypass-fake-nets', '198.18.0.0/15']);
    }
  } else if (s.towixOnly) {
    // Towix Core: full-auto obfuscated engine with warm-cache fast resume.
    args.add('--towix');
    final relay = s.effectiveTowixRelay;
    if (relay.isNotEmpty) {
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
      // TLS ClientHello fragmentation requires TCP (HTTP/2); force --h2 whenever fragment is enabled.
      args.add((s.astralTransport == 'h2' || s.astralFragment) ? '--h2' : '--h3');
      final sni = s.astralMasqueSni.trim();
      if (sni.isNotEmpty) args.addAll(['--masque-sni', sni]);
      if (s.astralFragment) {
        final fSize = s.astralFragmentSize.trim().isEmpty ? '8-16' : s.astralFragmentSize.trim();
        final fDelay = s.astralFragmentDelay.trim().isEmpty ? '2-10' : s.astralFragmentDelay.trim();
        args.addAll(['--fragment', '--fragment-size', fSize, '--fragment-delay', fDelay]);
      }
    }
    if (s.astralNoize != 'auto') args.addAll(['--noize', s.astralNoize]);
  } else if (s.umbraOnly) {
    // Umbra: WARP (MASQUE | WireGuard | Gool | MIM) + embedded Arti Tor onion exit.
    final mode = const <String>{'chain', 'reverse', 'only'}.contains(s.umbraMode)
        ? s.umbraMode
        : 'chain';
    if (mode == 'only') {
      args.add('--tor-only');
      if (s.umbraUseBridges) {
        args.add('--tor-bridges');
      } else {
        args.add('--no-tor-bridges');
      }
    } else {
      final rawCarrier = const <String>{'masque', 'wg', 'gool', 'mim'}.contains(s.umbraCarrier)
          ? s.umbraCarrier
          : 'masque';
      // Tor carries TCP only; Reverse mode upgrades UDP-only WireGuard to MASQUE H2.
      final carrier = (mode == 'reverse' && rawCarrier == 'wg') ? 'masque' : rawCarrier;
      args.addAll(['--protocol', carrier, '--scan', s.umbraScan]);
      switch (s.umbraIp) {
        case 'v6':
          args.add('-6');
        case 'both':
          args.add('--dual');
        default:
          args.add('-4');
      }
      if (usesMasqueCarrier(carrier)) {
        final useH2 = mode == 'reverse' || s.umbraTransport == 'h2' || s.umbraFragment;
        args.add(useH2 ? '--h2' : '--h3');
        final sni = s.umbraMasqueSni.trim();
        if (sni.isNotEmpty && sni.toLowerCase() != 'auto') {
          args.addAll(['--masque-sni', sni]);
        }
        if (s.umbraFragment) {
          final fSize = s.umbraFragmentSize.trim().isEmpty ? '10-30' : s.umbraFragmentSize.trim();
          final fDelay = s.umbraFragmentDelay.trim().isEmpty ? '10-20' : s.umbraFragmentDelay.trim();
          args.addAll(['--fragment', '--fragment-size', fSize, '--fragment-delay', fDelay]);
        }
      }
      if (s.umbraNoize != 'auto') args.addAll(['--noize', s.umbraNoize]);
      if (mode == 'reverse') {
        args.add('--tor-reverse');
        args.add(s.umbraUseBridges ? '--tor-bridges' : '--no-tor-bridges');
      } else {
        args.addAll(['--tor', '--tor-bind', '$host:${s.socksPort}']);
        if (s.hasHttpProxyListener(android: android)) {
          args.addAll(['--tor-http', '$host:${s.httpPort}']);
        }
        args.add(s.umbraUseBridges ? '--tor-bridges' : '--no-tor-bridges');
      }
    }
  } else if (s.sniSpoofOnly) {
    final snap = NetworkConfigService.current;
    final customPool = s.sniSpoofCustomScanList
        .split(RegExp(r'[\r\n,]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e.contains('.'))
        .toList();
    final pool = <String>[...customPool, ...snap.sniSpoofScanSnis];
    final fakeSni = (s.sniSpoofAutoSelectSni || s.sniSpoofFakeSni.trim().isEmpty)
        ? (pool.isNotEmpty ? pool.first : snap.sniSpoofDefaultFakeSni)
        : s.sniSpoofFakeSni.trim();
    args.addAll([
      '--protocol',
      'masque',
      '--masque-sni',
      fakeSni,
      '--opener',
      'auto',
      '--fragment',
      '--fragment-size',
      s.fragmentSize.trim().isEmpty ? '8-16' : s.fragmentSize.trim(),
      '--fragment-delay',
      s.fragmentDelay.trim().isEmpty ? '2-10' : s.fragmentDelay.trim(),
    ]);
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
      if (s.masqueOpener != 'auto' && Choices.openers.containsKey(s.masqueOpener)) {
        args.addAll(['--opener', s.masqueOpener]);
      }
      final sni = s.masqueSni.trim();
      if (sni.isNotEmpty && sni.toLowerCase() != 'auto') {
        args.addAll(['--masque-sni', sni]);
      }
      final h2Peer = s.h2Peer.trim();
      if (h2Peer.isNotEmpty) args.addAll(['--h2-peer', h2Peer]);
    }
    if (s.fragment) {
      args.add('--fragment');
      final fSize = s.fragmentSize.trim();
      if (fSize.isNotEmpty && fSize != '8-16') {
        args.addAll(['--fragment-size', fSize]);
      }
      final fDelay = s.fragmentDelay.trim();
      if (fDelay.isNotEmpty && fDelay != '2-10') {
        args.addAll(['--fragment-delay', fDelay]);
      }
    }
    if (s.noize != 'auto') args.addAll(['--noize', s.noize]);
    args.add(s.quickReconnect ? '--quick-reconnect' : '--no-quick-reconnect');

    // TLS Fingerprint & ECH
    if (s.echMode == 'auto') {
      args.addAll(['--ech', 'auto']);
    } else if (s.echMode == 'custom' && s.echConfigBase64.trim().isNotEmpty) {
      args.addAll(['--ech', s.echConfigBase64.trim()]);
    }
    if (s.echDomain.trim().isNotEmpty) {
      args.addAll(['--ech-domain', s.echDomain.trim()]);
    }
    if (s.echDns.trim().isNotEmpty) {
      args.addAll(['--ech-dns', s.echDns.trim()]);
    }
    if (s.echGrease) args.add('--enable-ech-grease');
    if (s.tlsCertCompression.trim().isNotEmpty) {
      args.addAll(['--tls-cert-compression', s.tlsCertCompression.trim()]);
    }
    if (s.tlsAlps.trim().isNotEmpty) {
      args.addAll(['--tls-alps', s.tlsAlps.trim()]);
    }
    if (!s.tlsGrease) args.add('--disable-grease');
    if (s.tlsGreaseSigalgs) args.add('--enable-grease-sigalgs');
    if (!s.tlsExtPermutation) args.add('--disable-extension-permutation');
    if (!s.tlsOcspStapling) args.add('--disable-ocsp-stapling');
    if (!s.tlsSct) args.add('--disable-sct');
    if (!s.tlsSessionTicket) args.add('--disable-session-ticket');
    if (s.tlsGroups.trim().isNotEmpty) {
      args.addAll(['--tls-groups', s.tlsGroups.trim()]);
    }
    if (s.tlsCiphers.trim().isNotEmpty) {
      args.addAll(['--tls-ciphers', s.tlsCiphers.trim()]);
    }
    if (s.tls13Ciphers.trim().isNotEmpty) {
      args.addAll(['--tls13-ciphers', s.tls13Ciphers.trim()]);
    }
    if (s.tlsServerPadding > 0) {
      args.addAll(['--tls-server-padding', '${s.tlsServerPadding}']);
    }

    // WireGuard, Data-Plane Validation & Timeouts
    if (s.wgKeepalive != 5) {
      args.addAll(['--keepalive', '${s.wgKeepalive}']);
    }
    if (!s.wgProfileRetry) args.add('--no-profile-retry');
    if (!s.dataCheck) args.add('--no-data-check');
    if (s.validateSecs != 10) {
      args.addAll(['--validate-secs', '${s.validateSecs}']);
    }
    if (s.startupSecs != 30) {
      args.addAll(['--startup-secs', '${s.startupSecs}']);
    }
    if (s.reconnectSecs != 2) {
      args.addAll(['--reconnect-secs', '${s.reconnectSecs}']);
    }

    // Multi-Hop overrides (Gool / Classic WIW / MIM)
    if (protocol == 'gool') {
      if (s.goolClassic) args.add('--gool-classic');
      if (s.goolPeer.trim().isNotEmpty) {
        args.addAll(['--gool-peer', s.goolPeer.trim()]);
      }
      if (s.wiwOuter.trim().isNotEmpty) {
        args.addAll(['--wiw-outer', s.wiwOuter.trim()]);
      }
      if (s.wiwInner.trim().isNotEmpty) {
        args.addAll(['--wiw-inner', s.wiwInner.trim()]);
      }
    }
    if (protocol == 'mim') {
      if (s.mimOuter.trim().isNotEmpty) {
        args.addAll(['--mim-outer', s.mimOuter.trim()]);
      }
      if (s.mimInner.trim().isNotEmpty) {
        args.addAll(['--mim-inner', s.mimInner.trim()]);
      }
    }

    // WARP API overrides
    if (s.apiHost.trim().isNotEmpty) {
      args.addAll(['--api-host', s.apiHost.trim()]);
    }
    if (s.apiSni.trim().isNotEmpty) {
      args.addAll(['--api-sni', s.apiSni.trim()]);
    }
    if (s.apiAddress.trim().isNotEmpty) {
      args.addAll(['--api-address', s.apiAddress.trim()]);
    }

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
  if (wantHttp && !umbraChain) {
    args.addAll(['--http-proxy', '$host:${s.httpPort}']);
  }

  // Upstream proxy, resource profile & log verbosity.
  if (s.upstreamProxy.trim().isNotEmpty) {
    args.addAll(['--upstream', s.upstreamProxy.trim()]);
  }
  if (s.perfProfile != 'auto' && Choices.perfProfiles.containsKey(s.perfProfile)) {
    args.addAll(['--perf', s.perfProfile]);
  }

  // Live traffic counters for the dashboard.
  args.addAll(['--stats', '--stats-secs', '2']);
  if (s.verbose) {
    args.add('--verbose');
  } else if (s.logLevel != 'info' && Choices.logLevels.containsKey(s.logLevel)) {
    args.addAll(['--log-level', s.logLevel]);
  }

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
