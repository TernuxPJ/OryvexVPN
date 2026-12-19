import 'args.dart';
import 'settings.dart';

enum StepStatus { pending, active, done, retrying }

/// One stage of bringing a route up. [starts] and [finishes] are lowercase fragments of the
/// core's own log lines (see oryvexcore/src/lib.rs); a later stage seen in the log closes every
/// stage before it, so a missed line never leaves the progress stuck.
class ConnStep {
  ConnStep(this.id, this.title, {this.starts = const [], this.finishes = const [], this.idle = ''})
      : detail = idle;

  final String id;
  final String title;
  final List<String> starts;
  final List<String> finishes;
  final String idle;

  StepStatus status = StepStatus.pending;
  String detail;
}

/// The stages a connection goes through for the chosen protocol, fed from the core's log.
class ConnectionPlan {
  ConnectionPlan._(this.steps, this.socksPort, {this.umbraStealth = false});

  final List<ConnStep> steps;
  final int socksPort;
  final bool umbraStealth;

  static final RegExp _umbraSensitiveRe = RegExp(
    r'\b(tor|onion|arti|warp|cloudflare)\b',
    caseSensitive: false,
  );

  String _sanitizeDetail(String text) {
    if (!umbraStealth || !_umbraSensitiveRe.hasMatch(text)) return text;
    return text
        .replaceAll(RegExp(r'\bcloudflare\b', caseSensitive: false), 'outer')
        .replaceAll(RegExp(r'\bwarp\b', caseSensitive: false), 'carrier')
        .replaceAll(RegExp(r'\b(tor|onion|arti)\b', caseSensitive: false), 'shadow');
  }

  static const _identity = [
    'loaded existing',
    'provisioned and saved',
    'identities ready',
    'masque key enrolled',
    'warp enabled for device',
    'loaded the gool wireguard identity',
    'selected protocol',
    'reusing the saved enrolment',
  ];

  static const _scanStarts = [
    'hunting for',
    'candidate ok',
    'wg endpoint',
    'verifying cached',
    'retrying last known-good',
    'scanning fresh',
    'obfuscation profile',
    'oryvexnoize',
  ];

  static const _scanDone = [
    'using cloudflare edge',
    'using forced peer',
    'still works; skipping scan',
    'the assigned endpoint',
    'best gateway',
  ];

  factory ConnectionPlan.of(CoreSettings s, {required bool android}) {
    final steps = <ConnStep>[];
    if (s.xrayOnly) {
      steps.add(ConnStep('xray-cfg', 'Prepare Xray config',
          starts: const ['xray: preparing', 'xray: selecting'],
          finishes: const ['xray: starting', 'xray is ready'],
          idle: 'Building Xray configuration…'));
      steps.add(ConnStep('xray-run', 'Connect Xray server',
          starts: const ['xray: starting'],
          finishes: const ['xray is ready', 'socks5 server listening'],
          idle: 'Starting Xray core…'));
    } else if (s.dnsOnly) {
      steps.add(ConnStep('dns-race', 'Select DNS resolver',
          starts: const ['dns: racing', 'dns: using'],
          finishes: const ['dns: applying', 'dns is ready'],
          idle: 'Finding fastest DNS resolver…'));
      steps.add(ConnStep('dns-apply', 'Apply Direct DNS',
          starts: const ['dns: applying'],
          finishes: const ['dns is ready'],
          idle: 'Applying system DNS'));
    } else if (s.foxOnly) {
      steps.add(ConnStep('fox', 'Start Fox', starts: const ['fox service starting'], idle: 'Starting Fox'));
    } else if (s.bypassOnly) {
      steps.add(ConnStep('start', 'Start the core',
          finishes: const ['starting the bypass engine'], idle: 'Launching'));
      steps.add(ConnStep('bypass', 'Start the bypass engine',
          starts: const ['starting the bypass engine'],
          finishes: const ['bypass is ready'],
          idle: 'Reshaping the first packets of each connection'));
    } else if (s.veyloOnly) {
      steps.add(ConnStep('start', 'Start Veylo shield',
          finishes: const ['starting the bypass engine'], idle: 'Launching Veylo'));
      steps.add(ConnStep('veylo', 'Activate Firewall, Encrypted DNS & Blocklists',
          starts: const ['starting the bypass engine'],
          finishes: const ['bypass is ready'],
          idle: 'Activating serverless Veylo shield'));
    } else if (s.towixOnly) {
      steps.add(ConnStep('start', 'Start Towix core',
          finishes: const ['bootstrapping towix', 'towix: full-auto'], idle: 'Launching Towix…'));
      steps.add(ConnStep('scan', 'Probe Towix nodes',
          starts: const ['towix: probing', 'looking for bridges', 'asking bridgedb'],
          finishes: const ['towix: fast-resume', 'webtunnel-batch-', 'tor will try', 'bridgedb answered'],
          idle: 'Testing & ranking live Towix nodes…'));
      steps.add(ConnStep('tor', 'Connect via Towix',
          starts: const ['towix: fast-resume', 'webtunnel-batch-', 'over bridges', 'tor over bridges'],
          finishes: const ['towix is ready', 'tor is ready'],
          idle: 'Building encrypted Towix Core circuit…'));
      steps.add(_exitStep(s));
    } else if (s.mitmOnly) {
      steps.add(ConnStep('cert', 'Verify MITM Root CA',
          starts: const ['mitm: checking', 'mitm: generating'],
          finishes: const ['mitm: ca ready', 'mitm: syncing'],
          idle: 'Verifying local OryvexVPN MITM Root CA certificate…'));
      steps.add(ConnStep('sync', 'Sync clean Google IPs & DoH',
          starts: const ['mitm: syncing'],
          finishes: const ['mitm: selected google ip', 'mitm: starting'],
          idle: 'Loading mirrored Google IPs & DoH servers…'));
      steps.add(ConnStep('tunnel', 'Start MITM Domain Fronting',
          starts: const ['mitm: starting'],
          finishes: const ['mitm is ready', 'xray is ready'],
          idle: 'Launching Xray v26 TLS-repack engine…'));
    } else if (s.shardOnly) {
      steps.add(ConnStep('sync', 'Sync SHARD pool',
          starts: const ['shard: syncing'],
          finishes: const ['shard: loaded', 'shard: racing'],
          idle: 'Loading mirrored SHARD nodes & Cloudflare edges…'));
      steps.add(ConnStep('race', 'Race edge routes',
          starts: const ['shard: racing'],
          finishes: const ['shard: selected', 'shard: starting live tunnel'],
          idle: 'Testing 24 Cloudflare edge routes in parallel…'));
      steps.add(ConnStep('tunnel', 'Start SHARD tunnel',
          starts: const ['shard: starting live tunnel'],
          finishes: const ['shard is ready', 'xray is ready'],
          idle: 'Launching live Xray tunnel…'));
    } else if (s.sniSpoofOnly) {
      steps.add(ConnStep('start', 'Start SNI Spoofing',
          finishes: const ['snispoof: starting', 'sni_spoof_rs'],
          idle: 'Launching packet-level SNI engine…'));
      steps.add(ConnStep('snispoof', 'Open SNI injector',
          starts: const ['snispoof: starting', 'opening windivert'],
          finishes: const ['snispoof ready', 'socks5 server listening', 'listening on'],
          idle: s.sniSpoofMode == 'xray'
              ? 'Opening SNI Spoofing + Xray chain…'
              : 'Injecting clean fake SNI on TLS ClientHello…'));
    } else if (s.umbraOnly) {
      steps.add(ConnStep('identity', 'Prepare Umbra core',
          starts: _identity,
          finishes: const [
            ..._scanStarts,
            ..._scanDone,
            'starting outer carrier',
            'bootstrapping',
          ],
          idle: 'Initializing Umbra identity & carrier…'));
      steps.add(ConnStep('scan', 'Scan & rank carrier nodes',
          starts: _scanStarts,
          finishes: const [
            ..._scanDone,
            'gool ready',
            'masque-in-masque ready',
            'tunnel validated',
            'bootstrapping',
          ],
          idle: 'Testing & ranking fastest carrier edges…'));
      steps.add(ConnStep('shadow', 'Build encrypted shadow circuit',
          starts: const [
            'bootstrapping',
            'tor over',
            'seeded pre-bootstrapped',
            'building circuit',
            'gool ready',
            'masque-in-masque ready',
            'tunnel validated',
          ],
          finishes: const ['tor is ready', 'socks5 server listening'],
          idle: 'Building encrypted multi-hop shadow circuit…'));
      steps.add(_exitStep(s));
    } else if (s.astralOnly) {
      if (s.astralCoreMode.trim().toLowerCase() != 'only') {
        steps.add(ConnStep('carrier', 'Start outer carrier',
            starts: const ['starting outer carrier', 'verifying', 'obfuscation profile', 'masque transport', 'validating wireguard'],
            finishes: const ['gool ready', 'tunnel validated', 'masque-in-masque ready', 'starting astral core'],
            idle: 'Connecting outer carrier…'));
      }
      steps.add(ConnStep('astral', 'Open Astral tunnel',
          starts: const ['starting astral core', 'chaining via carrier', 'preloaded signed server entries', 'astral can leave from'],
          finishes: const ['astral core tunnel ready', 'socks5 server listening'],
          idle: 'Connecting via Astral…'));
    } else if (s.torOnly) {
      steps.add(ConnStep('start', 'Start the core', finishes: const ['bootstrapping tor'], idle: 'Launching'));
      steps.add(ConnStep('tor', 'Bootstrap Tor',
          starts: const ['bootstrapping tor'], finishes: const ['tor is ready'], idle: 'Building a circuit'));
      steps.add(_exitStep(s));
    } else {
      final carrier = usesMasqueCarrier(s.protocol) ? Choices.transports[s.transport] ?? '' : '';
      steps.add(ConnStep('identity', 'Set up identity',
          starts: const ['provisioning', 'registering', 'enrolling'],
          finishes: _identity,
          idle: 'Loading your WARP identity…'));
      final carrierIdle = carrier.isNotEmpty ? 'Connecting over $carrier…' : 'Opening encrypted tunnel…';
      final (scanTitle, tunnelTitle, tunnelIdle) = switch (s.protocol) {
        'wg' => ('Find an endpoint', 'Verify the tunnel', 'Checking the WireGuard handshake and data'),
        'gool' => ('Find a gateway', 'WireGuard in MASQUE', 'Opening the inner WireGuard hop…'),
        'mim' => ('Find the outer gateway', 'Inner MASQUE hop', 'Opening the inner MASQUE hop…'),
        'astral' => ('Find a gateway', 'Open Astral tunnel', 'Connecting via Astral…'),
        _ => ('Find a gateway', 'Open the tunnel', carrierIdle),
      };
      steps.add(ConnStep('scan', scanTitle,
          starts: _scanStarts, finishes: _scanDone, idle: '${Choices.scans[s.scan]} scan…'));
      steps.add(ConnStep('tunnel', tunnelTitle,
          starts: const [
            'establishing',
            'validating wireguard',
            'masque transport',
            'edge assigned',
            'registering the gool',
            'rides inside the masque',
          ],
          finishes: const [
            'tunnel validated',
            'gool ready',
            'masque-in-masque ready',
            'inner masque tunnel established',
          ],
          idle: tunnelIdle));
    }
    if (!s.dnsOnly) {
      steps.add(ConnStep('ready', 'Proxy ready', idle: 'SOCKS5 on port ${s.socksPort}'));
    }
    if (s.noTunnel) {
      // Tor's exit step, if any, is already in the list above; Bypass has nothing more.
    } else if (s.chain == 'tor') {
      steps.add(ConnStep('tor', 'Tor via tunnel',
          starts: const ['bootstrapping tor'], finishes: const ['tor is ready'], idle: 'Port ${s.torPort}'));
      steps.add(_exitStep(s));
    }
    if (android && s.vpnMode) {
      steps.add(ConnStep('vpn', 'Device VPN', idle: 'Routing every app'));
    }
    return ConnectionPlan._(steps, s.socksPort, umbraStealth: s.umbraOnly);
  }

  /// Where Tor leaves: measured, a country tried, or Tor's own pick. Every core path ends in one
  /// "tor exit: using" line (see oryvexcore/src/tor.rs, choose_exit).
  static ConnStep _exitStep(CoreSettings s) {
    final idle = switch (s.torExit) {
      'auto' => 'Selecting optimal exit…',
      'fastest' => 'Finding the fastest exit…',
      _ => 'Using exit in ${s.torExit.toUpperCase()}',
    };
    return ConnStep('exit', s.umbraOnly ? 'Select exit node' : (s.towixOnly ? 'Towix exit country' : 'Tor exit'),
        starts: const [
          'tor exit: measuring',
          'tor exit: trying',
          'tor exit: searching',
          'tor exit: wave ',
          'tor exit: rejected circuit',
          'tor exit: verified ',
        ],
        finishes: const ['tor exit: using'],
        idle: idle);
  }

  static final _exitUsing = RegExp(r'tor exit: using (auto|[a-z]{2})\b(?:.*?(\d+) ms)?', caseSensitive: false);
  static final _exitTrying = RegExp(r'tor exit: trying ([a-z]{2})', caseSensitive: false);
  static final _exitWave = RegExp(r'tor exit: wave (\d+/\d+).*?for ([^.]+)', caseSensitive: false);
  static final _exitWavePlain = RegExp(r'tor exit: wave (\d+/\d+)', caseSensitive: false);
  static final _exitRejected = RegExp(r'tor exit: rejected circuit #(\d+)\s+\(([^,)]+)', caseSensitive: false);
  static final _exitVerified = RegExp(r'tor exit: verified ([^,]+),\s*([a-z]{2}).*?(\d+) ms', caseSensitive: false);

  int get _readyIndex => steps.indexWhere((x) => x.id == 'ready');

  bool get ready => steps[_readyIndex].status == StepStatus.done;

  /// 0..1, for the progress bar.
  double get progress {
    var p = 0.0;
    for (final x in steps) {
      if (x.status == StepStatus.done) {
        p += 1;
      } else if (x.status == StepStatus.active || x.status == StepStatus.retrying) {
        p += 0.45;
      }
    }
    return steps.isEmpty ? 0 : p / steps.length;
  }

  ConnStep? get current {
    for (final x in steps) {
      if (x.status != StepStatus.done) return x;
    }
    return null;
  }

  void begin() {
    for (final x in steps) {
      x.status = StepStatus.pending;
      x.detail = x.idle;
    }
    steps.first.status = StepStatus.active;
  }

  String _doneFallback(ConnStep st) {
    if (st.detail != st.idle && !st.detail.endsWith('…') && !st.detail.endsWith('...')) {
      return _sanitizeDetail(st.detail);
    }
    return switch (st.id) {
      'identity' => umbraStealth ? 'Outer carrier ready' : 'WARP identity ready',
      'scan' => 'Gateway selected',
      'tunnel' => 'Tunnel established',
      _ => _sanitizeDetail(st.detail),
    };
  }

  void _activate(int i, {String? detail}) {
    for (var k = 0; k < i; k++) {
      if (steps[k].status != StepStatus.done) {
        steps[k].status = StepStatus.done;
        steps[k].detail = _doneFallback(steps[k]);
      }
    }
    if (steps[i].status != StepStatus.done) {
      steps[i].status = StepStatus.active;
      if (detail != null) steps[i].detail = _sanitizeDetail(detail);
    }
  }

  void _finish(int i, {String? detail}) {
    _activate(i);
    steps[i].status = StepStatus.done;
    if (detail != null) steps[i].detail = _sanitizeDetail(detail);
    if (i + 1 < steps.length && steps[i + 1].status == StepStatus.pending) {
      steps[i + 1].status = StepStatus.active;
    }
  }

  /// The socks5 listener the user dials has come up: "[+] socks5 server listening on 127.0.0.1:1819".
  /// The port check skips the throwaway listener gool opens while it registers.
  bool isReadyLine(String m) {
    final l = m.toLowerCase();
    if (l.contains('http proxy')) return false;
    final hasPort = RegExp(':$socksPort(?:\\D|\$)').hasMatch(l);
    return ((l.contains('listening on') || l.contains('is ready')) && hasPort) ||
        l.contains('bypass is ready') ||
        l.contains('astral is ready') ||
        l.contains('astral core tunnel ready');
  }

  static final _rtt = RegExp(r'(?:candidate ok|wg endpoint|best gateway)\s+(\S+)\s+rtt=([0-9.]+\w*)');
  static final _edge = RegExp(r'(?:using cloudflare edge|using forced peer|cached gateway)\s+(\S+)');

  /// Feeds one log message. Returns true when anything changed.
  bool ingest(String message) {
    final m = message.toLowerCase();

    if (m.contains('reconnecting') || m.contains('rescanning')) {
      final scan = steps.indexWhere((x) => x.id == 'scan' || x.id == 'tor');
      if (scan >= 0) {
        for (var k = scan; k < steps.length; k++) {
          steps[k].status = StepStatus.pending;
          steps[k].detail = steps[k].idle;
        }
        steps[scan].status = StepStatus.retrying;
        steps[scan].detail = m.contains('no usable') || m.contains('no remembered')
            ? 'No gateway responded yet. Retrying…'
            : 'The tunnel dropped. Searching for a new route…';
        return true;
      }
    }

    final ready = _readyIndex;
    if (isReadyLine(message)) {
      _finish(ready, detail: steps[ready].idle);
      return true;
    }

    for (var i = steps.length - 1; i >= 0; i--) {
      final x = steps[i];
      if (i == ready) continue;
      if (x.finishes.any(m.contains)) {
        String? detail;
        final e = _edge.firstMatch(message);
        if (x.id == 'scan' && e != null) detail = e.group(1);
        if (x.id == 'tor') detail = 'Ready';
        if (x.id == 'bypass' || x.id == 'veylo') detail = 'Ready';
        if (x.id == 'exit') {
          final u = _exitUsing.firstMatch(message);
          if (u != null) {
            final code = u.group(1)!.toLowerCase();
            final ms = u.group(2);
            detail = code == 'auto' ? (umbraStealth ? 'Automatic exit' : 'Tor\'s own pick') : '${code.toUpperCase()}${ms == null ? '' : ' · $ms ms'}';
          }
        }
        _finish(i, detail: detail);
        return true;
      }
      if (x.starts.any(m.contains)) {
        String? detail;
        final r = _rtt.firstMatch(message);
        if (r != null) detail = '${r.group(1)} · ${r.group(2)}';
        if (x.id == 'exit') {
          final v = _exitVerified.firstMatch(message);
          final w = _exitWave.firstMatch(message);
          final wp = _exitWavePlain.firstMatch(message);
          final rj = _exitRejected.firstMatch(message);
          final t = _exitTrying.firstMatch(message);
          if (v != null) {
            detail = 'Verified ${v.group(1)!.trim()} · ${v.group(3)} ms';
          } else if (w != null) {
            detail = 'Wave ${w.group(1)} · probing ${w.group(2)!.trim()}…';
          } else if (wp != null) {
            detail = 'Wave ${wp.group(1)} · probing exits…';
          } else if (rj != null) {
            detail = 'Checked #${rj.group(1)} (saw ${rj.group(2)!.trim()})…';
          } else if (t != null) {
            detail = 'Trying ${t.group(1)!.toUpperCase()}';
          }
        }
        if (m.contains('registering') || m.contains('provisioning') || m.contains('enrolling')) {
          detail = 'Registering a new identity';
        }
        if (m.contains('verifying cached') || m.contains('retrying last known-good')) {
          detail = 'Trying the last gateway that worked';
        }
        _activate(i, detail: detail);
        return true;
      }
    }
    return false;
  }

  void vpn(bool up) {
    final i = steps.indexWhere((x) => x.id == 'vpn');
    if (i < 0) return;
    if (up) {
      _finish(i, detail: 'Every app is protected');
    } else if (steps[i].status == StepStatus.done) {
      steps[i].status = StepStatus.pending;
      steps[i].detail = steps[i].idle;
    }
  }

  /// Marks every stage done, for routes whose readiness the app learns itself.
  void completeAll({String? readyDetail}) {
    for (final x in steps) {
      x.status = StepStatus.done;
    }
    final i = _readyIndex;
    if (i >= 0 && readyDetail != null) steps[i].detail = readyDetail;
  }

  void reset() {
    for (final x in steps) {
      x.status = StepStatus.pending;
      x.detail = x.idle;
    }
  }
}
