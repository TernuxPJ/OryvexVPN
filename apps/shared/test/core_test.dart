import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oryvex_shared/src/core/args.dart';
import 'package:oryvex_shared/src/core/backend.dart';
import 'package:oryvex_shared/src/core/veylo_engine.dart';
import 'package:oryvex_shared/src/core/controller.dart';
import 'package:oryvex_shared/src/core/log_line.dart';
import 'package:oryvex_shared/src/core/network_config_service.dart';
import 'package:oryvex_shared/src/core/repo_fetch.dart';
import 'package:oryvex_shared/src/core/route_about.dart';
import 'package:oryvex_shared/src/core/settings.dart';
import 'package:oryvex_shared/src/core/mitm_engine.dart';
import 'package:oryvex_shared/src/core/shard_engine.dart';
import 'package:oryvex_shared/src/core/update_service.dart';
import 'package:oryvex_shared/src/core/tor_exits.dart';
import 'package:oryvex_shared/src/core/version.dart';
import 'package:oryvex_shared/src/core/steps.dart';
import 'package:oryvex_shared/src/core/win_startup.dart';
import 'package:oryvex_shared/src/core/xray_engine.dart';
import 'package:oryvex_shared/src/ui/theme.dart';

void main() {
  test('default settings build a prompt-free command line', () {
    final args = buildCoreArgs(CoreSettings()..protocol = 'masque', configPath: '/tmp/o.toml', android: true);
    expect(args, containsAllInOrder(['--config', '/tmp/o.toml', '--bind', '127.0.0.1:10808']));
    expect(args, containsAll(['--protocol', 'masque', '--scan', 'balanced', '-4', '--h2']));
    expect(args, contains('--quick-reconnect'));
  });

  test('HTTP/2 is the default carrier, and old HTTP/3 defaults move to it once', () {
    expect(CoreSettings().transport, 'h2');
    expect(Choices.transports.keys.first, 'h2');
    expect(CoreSettings.fromJson({'transport': 'h3'}).transport, 'h2');
    final kept = CoreSettings()..transport = 'h3';
    expect(CoreSettings.fromJson(kept.toJson()).transport, 'h3');
  });

  test('best exit node is asked for with a single country only', () {
    final country = buildCoreArgs(CoreSettings()
      ..protocol = 'tor'
      ..torExit = 'de', configPath: 'x', android: false);
    expect(country, containsAllInOrder(['--tor-exit', 'de', '--tor-exit-best']));
    final off = buildCoreArgs(CoreSettings()
      ..protocol = 'tor'
      ..torExit = 'de'
      ..torExitBest = false, configPath: 'x', android: false);
    expect(off, isNot(contains('--tor-exit-best')));
    final fastest = buildCoreArgs(CoreSettings()
      ..protocol = 'tor'
      ..torExit = 'fastest', configPath: 'x', android: false);
    expect(fastest, isNot(contains('--tor-exit-best')));
  });

  test('every bundled exit country has a flag picture', () {
    expect(bundledTorExitCodes.length, greaterThanOrEqualTo(60));
    for (final cc in bundledTorExitCodes) {
      expect(flagAsset(cc), 'assets/flags/$cc.png');
      expect(hasFlagAsset(cc), isTrue, reason: cc);
    }
  });

  test('wireguard never gets a MASQUE carrier flag', () {
    final s = CoreSettings()..protocol = 'wg';
    final args = buildCoreArgs(s, configPath: 'x', android: false);
    expect(args, isNot(contains('--h3')));
    expect(args, isNot(contains('--h2')));
  });

  test('auto is the default and starts with WireGuard', () {
    expect(CoreSettings().protocol, 'auto');
    expect(Choices.autoOrder, ['wg', 'masque', 'mim', 'gool']);
    final args = buildCoreArgs(CoreSettings(), configPath: 'x', android: false);
    expect(args, containsAllInOrder(['--protocol', 'wg']));
  });

  test('settings saved with the old MASQUE default move to auto once', () {
    expect(CoreSettings.fromJson({'protocol': 'masque'}).protocol, 'auto');
    final kept = CoreSettings()..protocol = 'masque';
    expect(CoreSettings.fromJson(kept.toJson()).protocol, 'masque');
  });

  test('SSTP is gone: old SSTP settings move to Auto', () {
    expect(Choices.protocols.containsKey('sstp'), isFalse);
    final s = CoreSettings.fromJson({'protocol': 'sstp', 'protocolVersion': 2, 'sstpServer': 'x.opengw.net'});
    expect(s.protocol, 'auto');
    expect(s.toJson().containsKey('sstpServer'), isFalse);
  });

  test('Tor is a route of its own, and the old "Tor only" exit becomes it', () {
    expect(Choices.protocols.containsKey('tor'), isFalse);
    expect((CoreSettings()..protocol = 'tor').torOnly, isTrue);
    final old = CoreSettings.fromJson({'protocol': 'wg', 'protocolVersion': 2, 'chain': 'tor-only'});
    expect(old.protocol, 'auto');
    expect(old.chain, 'off');
    expect(CoreSettings.fromJson({'tor': 'only'}).protocol, 'auto');
  });

  test('the Tor route asks for no tunnel and passes the exit choice', () {
    final auto = buildCoreArgs(CoreSettings()..protocol = 'tor', configPath: 'x', android: true);
    expect(auto, contains('--tor-only'));
    expect(auto, isNot(contains('--protocol')));
    expect(auto, isNot(contains('--tor-exit')));

    final fastest = buildCoreArgs(CoreSettings()
      ..protocol = 'tor'
      ..torExit = 'fastest', configPath: 'x', android: false);
    expect(fastest, containsAllInOrder(['--tor-exit', 'fastest']));

    final strict = buildCoreArgs(CoreSettings()
      ..protocol = 'wg'
      ..chain = 'tor'
      ..torExit = 'de'
      ..torExitStrict = true, configPath: 'x', android: false);
    expect(strict, containsAllInOrder(['--tor', '--tor-bind']));
    expect(strict, containsAllInOrder(['--tor-exit', 'de', '--tor-exit-strict']));

    // Without Tor in play the exit choice is not passed.
    final none = buildCoreArgs(CoreSettings()
      ..protocol = 'wg'
      ..torExit = 'de', configPath: 'x', android: false);
    expect(none, isNot(contains('--tor-exit')));
  });

  test('Towix location mode emits country-only args without city or IP filters', () {
    final s = CoreSettings()
      ..protocol = 'towix'
      ..torExit = 'us'
      ..torExitCity = 'New York'
      ..torExitIps = '147.90.235.20'
      ..torExitBest = true
      ..torExitStrict = true;
    final args = buildCoreArgs(s, configPath: 'x', android: false);
    expect(args, contains('--towix'));
    expect(args, containsAllInOrder(['--tor-exit', 'us']));
    expect(args, contains('--tor-exit-strict'));
    expect(args, contains('--tor-exit-best'));
    expect(args, isNot(contains('--tor-exit-city')));
    expect(args, isNot(contains('--tor-exit-ips')));
  });

  test('global whitelist emits --route-direct for .ir and custom domains across connections', () {
    final s = CoreSettings()
      ..protocol = 'towix'
      ..routeIranDirect = true
      ..routeDirectList = 'digikala.com, 192.168.50.0/24'
      ..routeBlockList = 'ads.example.com';
    final args = buildCoreArgs(s, configPath: 'x', android: false);
    expect(args, containsAllInOrder(['--route-direct', 'ir,private,digikala.com,192.168.50.0/24']));
    expect(args, containsAllInOrder(['--route-block', 'ads.example.com']));
  });

  test('whitelist supports *. subdomain wildcards, mid-wildcards, and pasted URLs across Xray and Windows', () {
    final s = CoreSettings()
      ..routeIranDirect = true
      ..routeDirectList = '*.digikala.com, *.google.*, api-*.bank.ir, https://sub.snapp.ir/ride, 10.20.0.0/16';
    expect(
      s.parsedRouteDirectEntries,
      equals(<String>['*.digikala.com', '*.google.*', 'api-*.bank.ir', 'sub.snapp.ir', '10.20.0.0/16']),
    );
    expect(s.windowsProxyOverrides, containsAll(<String>['*.ir', '*.digikala.com', 'digikala.com', '*.google.*', 'api-*.bank.ir', '*.sub.snapp.ir']));

    final rules = XrayEngine.buildCustomXrayRules(s.parsedRouteDirectEntries, 'direct', android: false);
    final domainRule = rules.firstWhere((r) => r.containsKey('domain'));
    final ipRule = rules.firstWhere((r) => r.containsKey('ip'));
    final domains = (domainRule['domain'] as List).cast<String>();
    expect(domains, contains('domain:digikala.com'));
    expect(domains, contains('domain:sub.snapp.ir'));
    expect(domains.any((d) => d.startsWith('regexp:') && d.contains('google')), isTrue);
    expect(domains.any((d) => d.startsWith('regexp:') && d.contains('bank')), isTrue);
    expect((ipRule['ip'] as List).cast<String>(), contains('10.20.0.0/16'));
  });

  test('all 13 connection engines are registered and SHARD applies wildcard whitelist in Full & Split modes', () {
    const all13 = <String>[
      'auto',
      'wg',
      'masque',
      'mim',
      'gool',
      'bypass',
      'veylo',
      'fox',
      'towix',
      'xray',
      'shard',
      'mitm',
      'astral',
      'snispoof',
    ];
    for (final proto in all13) {
      expect(Choices.protocols.containsKey(proto), isTrue, reason: 'Missing $proto in Choices.protocols');
      expect(routeAbout.containsKey(proto), isTrue, reason: 'Missing $proto in routeAbout');
    }

    const sampleNode = ShardNode(
      protocol: 'vless',
      credential: '11111111-1111-1111-1111-111111111111',
      address: '104.16.51.111',
      port: 443,
      network: 'ws',
      security: 'tls',
      path: '/',
      host: 'example.com',
      serverName: 'example.com',
    );
    final s = CoreSettings()
      ..protocol = 'shard'
      ..routeIranDirect = true
      ..routeDirectList = '*.digikala.com, api-*.bank.ir'
      ..routeBlockList = '*.ads.example.com';

    // Full Tunnel mode
    s.shardSmartSplit = false;
    final fullCfg = jsonDecode(ShardEngine.buildLiveConfig(sampleNode, s, android: false)) as Map<String, dynamic>;
    final fullOutbounds = (fullCfg['outbounds'] as List).cast<Map<String, dynamic>>();
    expect(fullOutbounds.any((o) => o['tag'] == 'direct-plain'), isTrue);
    final fullRules = ((fullCfg['routing'] as Map<String, dynamic>)['rules'] as List).cast<Map<String, dynamic>>();
    expect(
      fullRules.any((r) => r['outboundTag'] == 'direct-plain' && ((r['domain'] as List?)?.contains('domain:digikala.com') ?? false)),
      isTrue,
    );
    expect(
      fullRules.any((r) => r['outboundTag'] == 'blackhole' && ((r['domain'] as List?)?.contains('domain:ads.example.com') ?? false)),
      isTrue,
    );

    // Smart Split mode (must never emit fragile geosite:/geoip: tags)
    s.shardSmartSplit = true;
    final splitJson = ShardEngine.buildLiveConfig(sampleNode, s, android: true);
    expect(splitJson.contains('geosite:'), isFalse);
    expect(splitJson.contains('geoip:'), isFalse);
    final splitCfg = jsonDecode(splitJson) as Map<String, dynamic>;
    final splitRules = ((splitCfg['routing'] as Map<String, dynamic>)['rules'] as List).cast<Map<String, dynamic>>();
    expect(
      splitRules.any((r) => r['outboundTag'] == 'direct-plain' && ((r['domain'] as List?)?.contains('domain:digikala.com') ?? false)),
      isTrue,
    );
  });

  test('Astral defaults and mirror core_fallback profile parse cleanly', () {
    final s = CoreSettings();
    expect(s.astralCarrier, 'gool');
    expect(s.astralTransport, 'h2');
    expect(s.astralMasqueSni, 'chatgpt.com');
    expect(s.astralFragment, isFalse);
    expect(s.astralIp, 'both');

    final snap = NetworkConfigSnapshot.defaults;
    expect(snap.astralDefaultCarrier, 'gool');
    expect(snap.astralDefaultTransport, 'h2');
    expect(snap.astralDefaultMasqueSni, 'chatgpt.com');
    expect(snap.astralDefaultFragment, isFalse);
    expect(snap.astralDefaultIp, 'both');
    expect(snap.coreFallbackEnabled, isTrue);
    expect(snap.coreFallbackTransport, 'h3');
    expect(snap.coreFallbackUdpOpener, 'stun');
    expect(snap.coreFallbackAutoTestSni, isTrue);
    expect(snap.coreFallbackProtocols, containsAll(<String>['wg', 'gool', 'masque', 'mim']));
    expect(snap.realPingTestUrl, 'https://www.gstatic.com/generate_204');
    expect(snap.realPingTimeoutMs, 12000);
    expect(snap.realPingInterPassDelayMs, 100);
    expect(snap.realPingFallbackUrls, isNotEmpty);
  });

  test('MITM engine builds Xray v26 Domain Fronting config with DoH, Google IP & wildcard whitelist', () {
    final s = CoreSettings()
      ..protocol = 'mitm'
      ..mitmDohUrl = 'https://8.8.8.8/dns-query'
      ..mitmGoogleIp = '142.250.180.14'
      ..mitmAdBlock = true
      ..routeDirectList = '*.bankmellat.ir\nhttps://example.ir/login'
      ..routeBlockList = '*.tracker.test';

    final raw = MitmEngine.buildLiveConfig(
      s,
      certPath: '/tmp/mycert.crt',
      keyPath: '/tmp/mycert.key',
      android: true,
      activeGoogleIp: '142.250.180.14',
    );
    expect(raw.contains('geosite:'), isFalse);
    expect(raw.contains('geoip:'), isFalse);
    expect(raw.contains('h2c://8.8.8.8/dns-query'), isTrue);
    expect(raw.contains('142.250.180.14'), isTrue);
    expect(raw.contains('fromMitM'), isTrue);
    expect(raw.contains('tls-decrypt-h211'), isTrue);
    expect(raw.contains('tls-repack-google'), isTrue);
    expect(raw.contains('doubleclick.net'), isTrue);
    expect(raw.contains('bankmellat'), isTrue);
    expect(raw.contains('tracker'), isTrue);
  });

  test('Bypass asks for no tunnel, no scan and no WARP identity', () {
    final s = CoreSettings()..protocol = 'bypass';
    expect(s.bypassOnly, isTrue);
    expect(s.noTunnel, isTrue);
    expect(s.torOnly, isFalse);
    final args = buildCoreArgs(s, configPath: '/tmp/o.toml', android: false);
    expect(args, containsAll(['--bypass', '-4', '--bypass-doh', '--bypass-drop-quic']));

    final agg = CoreSettings()
      ..protocol = 'bypass'
      ..bypassProfile = 'aggressive'
      ..bypassQuicMode = 'desync'
      ..bypassDohUrls = 'https://1.1.1.1/dns-query,https://8.8.8.8/dns-query'
      ..bypassStrategy = 'tlsrec(sni_mid)'
      ..bypassDnsStrict = true
      ..bypassDecoyNames = 'www.google.com,www.cloudflare.com'
      ..bypassBlockIps = '10.10.34.34'
      ..bypassFakeNets = '198.18.0.0/15'
      ..bypassWatchDomains = 'discord.media'
      ..bypassHttpOpen = true
      ..bypassUpstreamProxy = 'socks5://127.0.0.1:9050'
      ..bypassFallbackProxy = 'http://127.0.0.1:8080'
      ..bypassAllowDomains = 'example.com'
      ..bypassExtraArgs = '--raw-local';
    final aggArgs = buildCoreArgs(agg, configPath: '/tmp/oryvex/config.json', android: false);
    expect(aggArgs, containsAll([
      '--bypass',
      '--bypass-desync-quic',
      '--bypass-profile',
      'aggressive',
      '--bypass-strategy-cache',
      '/tmp/oryvex/bypass_strategy_cache.tsv',
      '--bypass-doh-urls',
      'https://1.1.1.1/dns-query,https://8.8.8.8/dns-query',
    ]));
    expect(args, isNot(contains('--protocol')));
    expect(args, isNot(contains('--scan')));
    expect(args, isNot(contains('--tor-only')));
  });

  test('Fox is a separate provider, not an OryvexCore command-line protocol', () {
    final s = CoreSettings()
      ..protocol = 'fox'
      ..peer = 'not-a-peer'
      ..httpProxy = true
      ..systemProxy = true;
    expect(Choices.protocols['fox'], 'Fox');
    expect(s.foxOnly, isTrue);
    expect(s.noTunnel, isTrue);
    expect(s.hasHttpProxyListener(android: false), isFalse);
    expect(buildCoreArgs(s, configPath: '/tmp/unused.toml', android: false), isEmpty);
    expect(s.problem(android: false), isNull);
    expect(Choices.autoOrder, isNot(contains('fox')));

    final plan = ConnectionPlan.of(s, android: false)..begin();
    expect(plan.steps.map((x) => x.id), ['fox', 'ready']);
    plan.ingest('[*] Fox service starting');
    plan.ingest('[+] socks5 server listening on 127.0.0.1:10808');
    expect(plan.steps.every((x) => x.status == StepStatus.done), isTrue);
  });

  test('every connection has an About text', () {
    for (final id in Choices.protocols.keys) {
      expect(routeAbout[id], isNotNull, reason: id);
      expect(routeAbout[id]!.how, isNotEmpty, reason: id);
    }
  });

  test('Windows Bypass automatically gets an HTTP listener for the system proxy', () {
    final s = CoreSettings()..protocol = 'bypass';
    final windows = buildCoreArgs(s, configPath: 'x', android: false);
    expect(windows, containsAll(['--http-proxy', '127.0.0.1:10809']));
    expect(s.hasHttpProxyListener(android: false), isTrue);
    expect(s.portsInUse(android: false), {'SOCKS5': 10808, 'HTTP': 10809});

    // Android routes traffic through VpnService and must not bind the extra Windows listener.
    final android = buildCoreArgs(s, configPath: 'x', android: true);
    expect(android, isNot(contains('--http-proxy')));
    expect(s.hasHttpProxyListener(android: true), isFalse);
    expect(s.portsInUse(android: true), {'SOCKS5': 10808});
  });

  test('an automatic Windows Bypass HTTP-port collision is caught before launch', () {
    final s = CoreSettings()
      ..protocol = 'bypass'
      ..socksPort = 10809;
    expect(s.problem(android: false), contains('both want port 10809'));
    expect(s.problem(android: true), isNull);
  });

  test('the optional Windows system proxy still adds HTTP support to other routes', () {
    final s = CoreSettings()
      ..protocol = 'wg'
      ..systemProxy = true;
    final windows = buildCoreArgs(s, configPath: 'x', android: false);
    expect(windows, containsAll(['--http-proxy', '127.0.0.1:10809']));
    final android = buildCoreArgs(s, configPath: 'x', android: true);
    expect(android, isNot(contains('--http-proxy')));
  });

  test('Bypass options reach the core and survive a save/load round trip', () {
    final s = CoreSettings()
      ..protocol = 'bypass'
      ..bypassDoh = false
      ..bypassDropQuic = false
      ..ip = 'both';
    final args = buildCoreArgs(s, configPath: '', android: true);
    expect(args, containsAll(['--bypass-no-doh', '--bypass-keep-quic', '--dual']));
    final back = CoreSettings.fromJson(s.toJson());
    expect(back.protocol, 'bypass');
    expect(back.bypassDoh, isFalse);
    expect(back.bypassDropQuic, isFalse);
    expect(Choices.protocols.containsKey('bypass'), isTrue);
    expect(Choices.autoOrder, isNot(contains('bypass')));
  });

  test('the Bypass route has its own stages and closes them from the core\'s lines', () {
    final plan = ConnectionPlan.of(CoreSettings()..protocol = 'bypass', android: false)..begin();
    expect(plan.steps.map((x) => x.id), ['start', 'bypass', 'ready']);
    plan.ingest('[*] starting the bypass engine from /x/oryvex-bypass');
    plan.ingest('[+] socks5 server listening on 127.0.0.1:10808');
    plan.ingest('[+] bypass is ready; 127.0.0.1:1819 reaches the internet directly');
    expect(plan.steps.every((x) => x.status == StepStatus.done), isTrue);
  });

  test('tor exit choices are validated on load', () {
    expect(CoreSettings.fromJson({'torExit': 'nl'}).torExit, 'nl');
    expect(CoreSettings.fromJson({'torExit': 'fastest'}).torExit, 'fastest');
    expect(CoreSettings.fromJson({'torExit': 'Germany'}).torExit, 'auto');
    expect(Choices.torExitMode('de'), 'country');
    expect(Choices.torExitMode('auto'), 'auto');
  });

  test('the core\'s exit directory line is read', () {
    const line = '[=] tor-exits {"updated":1793000000,"source":"onionoo","countries":['
        '{"cc":"de","name":"Germany","relays":412,"bandwidth":2300000000,"probability":0.31},'
        '{"cc":"nl","name":"Netherlands","relays":190,"bandwidth":900000000,"probability":0.12},'
        '{"cc":"XX1","name":"broken"}]}';
    final dir = TorExitDirectory.fromLogLine(line);
    expect(dir, isNotNull);
    expect(dir!.source, 'onionoo');
    expect(dir.countries.map((c) => c.code), ['de', 'nl']);
    expect(dir.totalRelays, 602);
    expect(dir.countries.first.detail, '412 exits · 18.4 Gbit/s');
    expect(TorExitDirectory.decode(dir.encode())!.countries.length, 2);
    expect(TorExitDirectory.fromLogLine('[+] tor is ready'), isNull);
  });

  test('the bundled exit list stands in before the first fetch', () {
    final dir = TorExitDirectory.bundled();
    expect(dir.isBundled, isTrue);
    expect(dir.countries.length, bundledTorExitCodes.length);
    expect(dir.countries.every((c) => isCountryCode(c.code)), isTrue);
    expect(dir.nameOf('de'), 'Germany');
  });

  test('the exit the core settled on is read', () {
    expect(TorExitDirectory.exitInUse('[+] tor exit: using de (Germany), the fastest at 842 ms'), ('de', 842));
    expect(TorExitDirectory.exitInUse('[+] tor exit: using auto (tor picks a fast exit, weighted by bandwidth)'),
        ('auto', null));
    expect(TorExitDirectory.exitInUse('[*] tor exit: trying DE (Germany)'), isNull);
  });

  test('the Tor route shows a Tor exit stage that the core closes', () {
    final s = CoreSettings()
      ..protocol = 'tor'
      ..torExit = 'fastest';
    final plan = ConnectionPlan.of(s, android: false)..begin();
    expect(plan.steps.map((x) => x.id), ['start', 'tor', 'exit', 'ready']);
    plan.ingest('[*] bootstrapping tor with no tunnel underneath it');
    plan.ingest('[+] tor is ready; 127.0.0.1:1819 leaves through tor');
    plan.ingest('[*] tor exit: trying NL (Netherlands)');
    expect(plan.steps[2].detail, 'Trying NL');
    plan.ingest('[+] tor exit: using nl (Netherlands), the fastest at 610 ms');
    expect(plan.steps[2].status, StepStatus.done);
    expect(plan.steps[2].detail, 'NL · 610 ms');
  });

  test('dark mode is the default and old settings retain the default', () {
    expect(CoreSettings().darkTheme, isTrue);
    expect(CoreSettings.fromJson({'protocol': 'wg'}).darkTheme, isTrue);
    expect(CoreSettings.fromJson({'darkTheme': false}).darkTheme, isFalse);
    expect((CoreSettings()..darkTheme = false).toJson()['darkTheme'], isFalse);
  });

  test('theme choice survives a settings save/load round trip', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = CoreSettings()..darkTheme = false;
    await settings.save();
    expect((await CoreSettings.load()).darkTheme, isFalse);
  });

  test('selected theme builds the matching full palette', () {
    final light = buildOxTheme(dark: false);
    expect(light.brightness, Brightness.light);
    expect(Ox.darkMode, isFalse);
    expect(Ox.canvas, const Color(0xFFF4F5F8));
    expect(Ox.text, const Color(0xFF111318));

    final dark = buildOxTheme(dark: true);
    expect(dark.brightness, Brightness.dark);
    expect(Ox.darkMode, isTrue);
    expect(Ox.canvas, Color.lerp(const Color(0xFF08080A), Ox.accentDeep, 0.04));
    expect(Ox.text, const Color(0xFFF8FAFC));
  });

  test('update versions compare numerically', () {
    expect(isNewerVersion('1.2.10', '1.2.9'), isTrue);
    expect(isNewerVersion('v1.1.0', '1.1.0'), isFalse);
    expect(isNewerVersion('2.0', '1.9.9+300'), isTrue);
  });

  test('release tags accept only complete numeric versions', () {
    ReleaseInfo? release(String tag) => ReleaseInfo.fromGitHub(jsonEncode({'tag_name': tag}));

    for (final tag in ['v1', '1.2', 'v1.2.3', '2.3.4.5']) {
      expect(release(tag)?.version, tag.replaceFirst(RegExp(r'^[vV]'), ''), reason: tag);
    }
    for (final tag in ['1.2.3junk', '1.2.3-rc1', '1.2.3+build', '1..2', '1.2.3.4.5']) {
      expect(release(tag), isNull, reason: tag);
    }
  });

  test('release assets open the browser download URL, not GitHub API JSON', () {
    const direct =
        'https://github.com/$kReleasesRepo/releases/download/v1.1.26/OryvexVPN-Setup-1.1.26-x64.exe';
    final release = ReleaseInfo.fromGitHub(jsonEncode({
      'tag_name': 'v1.1.26',
      'html_url': 'https://github.com/$kReleasesRepo/releases/tag/v1.1.26',
      'assets': [
        {
          'url': 'https://api.github.com/repos/$kReleasesRepo/releases/assets/744851213',
          'browser_download_url': direct,
          'name': 'OryvexVPN-Setup-1.1.26-x64.exe',
          'size': 123,
        }
      ],
    }));

    expect(release?.assets.single.url, direct);
    expect(pickAsset(release!.assets, platform: 'windows')?.url, direct);
    expect(
      ReleaseAsset.fromJson({
        'url': 'https://api.github.com/repos/$kReleasesRepo/releases/assets/744851213',
        'name': 'OryvexVPN-Setup-1.1.26-x64.exe',
      }),
      isNull,
    );
  });

  test('partial settings import is rejected without changing existing settings', () async {
    final controller = CoreController(_TestBackend());
    controller.settings
      ..protocol = 'wg'
      ..socksPort = 2222
      ..darkTheme = false;
    final before = controller.settings.toJson();

    expect(await controller.importSettings('{"protocol":"bypass"}'), isFalse);
    expect(controller.settings.toJson(), before);
    controller.dispose();
  });

  test('settings import preserves all exported app behavior and update fields', () async {
    SharedPreferences.setMockInitialValues({});
    final imported = CoreSettings()
      ..launchAtStartup = true
      ..startInTray = false
      ..skippedVersion = '9.8.7';
    final controller = CoreController(_TestBackend());
    controller.settings
      ..launchAtStartup = false
      ..startInTray = true
      ..skippedVersion = '';

    expect(await controller.importSettings(jsonEncode(imported.toJson())), isTrue);
    expect(controller.settings.launchAtStartup, isTrue);
    expect(controller.settings.startInTray, isFalse);
    expect(controller.settings.skippedVersion, '9.8.7');
    controller.dispose();
  });

  test('app behaviour options round-trip and validate', () {
    final d = CoreSettings();
    expect(d.autoConnect, isFalse);
    expect(d.autoReconnect, isTrue);
    expect(d.launchAtStartup, isFalse);
    expect(d.startInTray, isTrue);
    expect(d.closeAction, 'ask');
    final s = CoreSettings()
      ..autoConnect = true
      ..autoReconnect = false
      ..launchAtStartup = true
      ..startInTray = false
      ..closeAction = 'tray';
    final back = CoreSettings.fromJson(s.toJson());
    expect(back.autoConnect, isTrue);
    expect(back.autoReconnect, isFalse);
    expect(back.launchAtStartup, isTrue);
    expect(back.startInTray, isFalse);
    expect(back.closeAction, 'tray');
    expect(CoreSettings.fromJson({'closeAction': 'explode'}).closeAction, 'ask');
  });

  test('sign-in command quotes the exe and adds the tray flag', () {
    const exe = r'C:\Program Files\OryvexVPN\OryvexVPN.exe';
    expect(WinStartup.commandFor(exe, inTray: true), '"$exe" --background');
    expect(WinStartup.commandFor(exe, inTray: false), '"$exe"');
  });

  test('extra args honour quotes', () {
    expect(splitArgs('--a "b c" \'d\''), ['--a', 'b c', 'd']);
  });

  test('env_logger lines parse', () {
    final l = LogLine.parse('[2026-10-29T18:00:00.123Z INFO  oryvexcore::socks] [+] socks5 server listening on 127.0.0.1:1819');
    expect(l.level, LogLevel.info);
    expect(l.message, '[+] socks5 server listening on 127.0.0.1:1819');
  });

  test('Veylo serverless route builds args, encrypted DNS, blocklists, and live monitor events', () {
    expect(Choices.protocols['veylo'], 'Veylo');
    expect(Choices.protocols['mitm'], 'MITM');

    final s = CoreSettings()
      ..protocol = 'veylo'
      ..veyloDnsProtocol = 'odoh'
      ..veyloOdohRelay = 'https://odoh1.surfdomeinen.nl/proxy'
      ..veyloCustomDenylist = 'ads.test.local'
      ..veyloCustomAllowlist = 'doubleclick.net';

    expect(s.veyloOnly, isTrue);
    expect(s.directOnly, isTrue);
    expect(s.noTunnel, isTrue);

    final rules = VeyloCatalog.buildEffectiveBlockRules(s);
    expect(rules.contains('ads.test.local'), isTrue);
    expect(rules.contains('doubleclick.net'), isFalse);
    expect(rules.contains('googlesyndication.com'), isTrue);

    final args = buildCoreArgs(s, configPath: '/tmp/cfg.json', android: false);
    expect(args.contains('--bypass'), isTrue);
    expect(args.contains('--bypass-doh'), isTrue);
    expect(args.contains('--bypass-doh-urls'), isTrue);
    expect(args.contains('--route-block'), isTrue);

    final mon = VeyloNetworkMonitor();
    mon.ingestCoreLine(
      '[+] dns lookup ads.test.local blocked',
      enabled: true,
      blockedDomains: rules.toSet(),
    );
    expect(mon.totalCount, 1);
    expect(mon.blockedCount, 1);
    expect(mon.entries.first.target, 'ads.test.local');
  });
  test('stats lines with explicit rate and connected country lines update controller telemetry', () async {
    SharedPreferences.setMockInitialValues({});
    await (CoreSettings()..protocol = 'fox').save();
    final backend = _StreamTestBackend(
      initialStatus: const BackendStatus(
        running: true,
        run: 1,
        vpnUp: true,
        lines: <String>[
          '[*] Fox service starting',
          '[+] using fox gateway us-nyc-wg-001',
          '[+] connected country us (United States)',
          '[+] socks5 server listening on 127.0.0.1:1819',
          '[=] up 1.2 MiB down 8.4 MiB uptime 00:02:15 bytes 1258291 8808038 rate 16384 131072',
        ],
      ),
    );
    final controller = CoreController(backend);
    await controller.init();

    expect(controller.state, CoreState.connected);
    expect(controller.vpnUp, isTrue);
    expect(controller.up, '1.2 MiB');
    expect(controller.down, '8.4 MiB');
    expect(controller.upNow, 16384);
    expect(controller.downNow, 131072);
    expect(controller.displayGateway, 'us-nyc-wg-001');
    expect(controller.effectiveCountryCode, 'us');
    expect(controller.effectiveCountryName, 'United States');
    // Telemetry [+] lines remain in logs, while [=] stats noise is filtered from the log buffer.
    expect(controller.logs.any((l) => l.message.startsWith('[=] up ')), isFalse);

    backend.emit(const LineEvent(
      1,
      '[=] up 2.0 MiB down 10.0 MiB uptime 00:02:17 bytes 2097152 10485760 rate 32768 262144',
    ));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.up, '2.0 MiB');
    expect(controller.down, '10.0 MiB');
    expect(controller.upNow, 32768);
    expect(controller.downNow, 262144);

    controller.dispose();
    await backend.close();
  });

  test('Towix wave, rejected, and verified logs update exit step live', () {
    final s = CoreSettings()
      ..protocol = 'towix'
      ..torExit = 'us'
      ..torExitCity = 'New York';
    final plan = ConnectionPlan.of(s, android: true)..begin();
    plan.ingest('[*] tor exit: wave 1/5 — probing 12 circuits in US for New York...');
    final exitStep = plan.steps.firstWhere((x) => x.id == 'exit');
    expect(exitStep.detail, contains('Wave 1/5'));
    plan.ingest('[*] tor exit: rejected circuit #3 (Dallas, Texas / 147.90.234.34) in 420 ms via ipwho.is — wanted New York');
    expect(exitStep.detail, contains('Dallas'));
    plan.ingest('[+] tor exit: verified New York, US (198.98.62.158) in 310 ms via ipwho.is (wave 1/5)');
    expect(exitStep.detail, contains('Verified New York'));
  });

  test('PrimarySiteHealth circuit-breaker degrades and recovers cleanly', () {
    PrimarySiteHealth.resetForTest();
    expect(PrimarySiteHealth.isDegraded, isFalse);
    PrimarySiteHealth.markDegraded(const Duration(minutes: 3));
    expect(PrimarySiteHealth.isDegraded, isTrue);
    PrimarySiteHealth.markHealthy();
    expect(PrimarySiteHealth.isDegraded, isFalse);
  });

  test('Mirror release assets from OryvexVirtualVP parse cleanly for custom update modal', () {
    const mirrorUrl =
        'https://github.com/$kMirrorReleasesRepo/releases/download/v3.0.99/OryvexVPN-android-universal.apk';
    final rel = ReleaseInfo.fromGitHub(jsonEncode({
      'tag_name': 'v3.0.99',
      'html_url': 'https://github.com/$kMirrorReleasesRepo/releases/tag/v3.0.99',
      'body': 'Mirror release notes',
      'assets': [
        {
          'browser_download_url': mirrorUrl,
          'name': 'OryvexVPN-android-universal.apk',
          'size': 42000000,
        }
      ],
    }));
    expect(rel, isNotNull);
    expect(rel!.version, '3.0.99');
    expect(rel.assets.single.url, mirrorUrl);
  });


  test('Aether / OryvexCore full tuning settings have smart defaults, serialize, and emit CLI flags', () {
    final def = CoreSettings()..protocol = 'masque';
    expect(def.masqueOpener, 'auto');
    expect(def.masqueSni, 'auto');
    expect(def.fragmentSize, '8-16');
    expect(def.fragmentDelay, '2-10');
    expect(def.echMode, 'off');
    expect(def.dataCheck, isTrue);
    expect(def.tlsGrease, isTrue);
    expect(def.tlsExtPermutation, isTrue);
    expect(def.wgKeepalive, 5);
    expect(def.perfProfile, 'auto');
    expect(def.logLevel, 'info');

    // Default values stay clean and do not emit redundant flags.
    final defArgs = buildCoreArgs(def, configPath: '/tmp/o.toml', android: true);
    expect(defArgs, isNot(contains('--opener')));
    expect(defArgs, isNot(contains('--masque-sni')));
    expect(defArgs, isNot(contains('--no-data-check')));
    expect(defArgs, isNot(contains('--ech')));
    expect(defArgs, isNot(contains('--perf')));

    // Customized Aether settings round-trip through JSON and emit exact CLI flags.
    final custom = CoreSettings()
      ..protocol = 'masque'
      ..masqueOpener = 'quic-v2'
      ..masqueSni = 'www.cloudflare.com,cdnjs.cloudflare.com'
      ..fragment = true
      ..fragmentSize = '10-20'
      ..fragmentDelay = '5-15'
      ..echMode = 'auto'
      ..echDomain = 'cloudflare-ech.com'
      ..echDns = 'https://dns.google/dns-query'
      ..echGrease = true
      ..tlsCertCompression = 'brotli'
      ..tlsAlps = 'new'
      ..tlsGrease = false
      ..tlsGreaseSigalgs = true
      ..tlsExtPermutation = false
      ..tlsOcspStapling = false
      ..tlsSct = false
      ..tlsSessionTicket = false
      ..tlsGroups = 'X25519:P-256'
      ..tlsServerPadding = 6000
      ..wgKeepalive = 15
      ..wgProfileRetry = false
      ..dataCheck = false
      ..validateSecs = 15
      ..startupSecs = 45
      ..reconnectSecs = 5
      ..upstreamProxy = 'socks5://127.0.0.1:1080'
      ..h2Peer = '162.159.198.1:443'
      ..apiHost = 'api.cloudflareclient.com'
      ..perfProfile = 'high'
      ..logLevel = 'debug';

    final roundTrip = CoreSettings.fromJson(custom.toJson());
    expect(roundTrip.masqueOpener, 'quic-v2');
    expect(roundTrip.masqueSni, 'www.cloudflare.com,cdnjs.cloudflare.com');
    expect(roundTrip.echMode, 'auto');
    expect(roundTrip.tlsCertCompression, 'brotli');
    expect(roundTrip.tlsAlps, 'new');
    expect(roundTrip.tlsServerPadding, 6000);
    expect(roundTrip.dataCheck, isFalse);
    expect(roundTrip.perfProfile, 'high');

    final args = buildCoreArgs(roundTrip, configPath: '/tmp/o.toml', android: true);
    expect(args, containsAllInOrder(['--opener', 'quic-v2']));
    expect(args, containsAllInOrder(['--masque-sni', 'www.cloudflare.com,cdnjs.cloudflare.com']));
    expect(args, containsAllInOrder(['--fragment-size', '10-20']));
    expect(args, containsAllInOrder(['--fragment-delay', '5-15']));
    expect(args, containsAllInOrder(['--ech', 'auto']));
    expect(args, containsAllInOrder(['--ech-domain', 'cloudflare-ech.com']));
    expect(args, containsAllInOrder(['--ech-dns', 'https://dns.google/dns-query']));
    expect(args, contains('--enable-ech-grease'));
    expect(args, containsAllInOrder(['--tls-cert-compression', 'brotli']));
    expect(args, containsAllInOrder(['--tls-alps', 'new']));
    expect(args, contains('--disable-grease'));
    expect(args, contains('--enable-grease-sigalgs'));
    expect(args, contains('--disable-extension-permutation'));
    expect(args, contains('--disable-ocsp-stapling'));
    expect(args, contains('--disable-sct'));
    expect(args, contains('--disable-session-ticket'));
    expect(args, containsAllInOrder(['--tls-groups', 'X25519:P-256']));
    expect(args, containsAllInOrder(['--tls-server-padding', '6000']));
    expect(args, containsAllInOrder(['--keepalive', '15']));
    expect(args, contains('--no-profile-retry'));
    expect(args, contains('--no-data-check'));
    expect(args, containsAllInOrder(['--validate-secs', '15']));
    expect(args, containsAllInOrder(['--startup-secs', '45']));
    expect(args, containsAllInOrder(['--reconnect-secs', '5']));
    expect(args, containsAllInOrder(['--upstream', 'socks5://127.0.0.1:1080']));
    expect(args, containsAllInOrder(['--h2-peer', '162.159.198.1:443']));
    expect(args, containsAllInOrder(['--api-host', 'api.cloudflareclient.com']));
    expect(args, containsAllInOrder(['--perf', 'high']));
    expect(args, containsAllInOrder(['--log-level', 'debug']));

    roundTrip.resetCoreTuningDefaults();
    expect(roundTrip.masqueOpener, 'auto');
    expect(roundTrip.masqueSni, 'auto');
    expect(roundTrip.echMode, 'off');
    expect(roundTrip.dataCheck, isTrue);
    expect(roundTrip.perfProfile, 'auto');
  });

  test('SNI Spoofing settings defaults, round-trip, and built-in offline SNI pool', () {
    expect(Choices.protocols.containsKey('snispoof'), isTrue);
    final s = CoreSettings()
      ..protocol = 'snispoof'
      ..sniSpoofMode = 'xray'
      ..sniSpoofFakeSni = 'www.cloudflare.com'
      ..sniSpoofTarget = '172.67.139.236:443'
      ..sniSpoofListenPort = 41443
      ..sniSpoofAutoSelectSni = true
      ..sniSpoofBufferSize = 16
      ..sniSpoofConnTimeoutSec = 8
      ..sniSpoofHandshakeTimeoutSec = 3
      ..sniSpoofKeepaliveTimeSec = 15
      ..sniSpoofKeepaliveIntervalSec = 4
      ..sniSpoofIdleTimeoutSec = 120
      ..sniSpoofGracefulShutdownSec = 5;
    final restored = CoreSettings.fromJson(s.toJson());
    expect(restored.sniSpoofOnly, isTrue);
    expect(restored.noTunnel, isTrue);
    expect(restored.sniSpoofMode, 'xray');
    expect(restored.sniSpoofFakeSni, 'www.cloudflare.com');
    expect(restored.sniSpoofListenPort, 41443);
    expect(restored.sniSpoofAutoSelectSni, isTrue);
    expect(restored.sniSpoofBufferSize, 16);
    expect(restored.sniSpoofIdleTimeoutSec, 120);
    expect(NetworkConfigSnapshot.defaults.sniSpoofScanSnis.length, greaterThanOrEqualTo(40));
    expect(NetworkConfigSnapshot.defaults.masqueSniList.length, greaterThanOrEqualTo(15));
    expect(NetworkConfigSnapshot.defaults.masqueOpener, 'auto');
    expect(routeAbout.containsKey('snispoof'), isTrue);
    expect(routeAbout['snispoof']!.title, 'SNI Spoofing');
  });

  test('Android SNI Spoofing buildCoreArgs includes --config, spoofed SNI, fragmentation and stats', () {
    final s = CoreSettings()
      ..protocol = 'snispoof'
      ..sniSpoofAutoSelectSni = false
      ..sniSpoofFakeSni = 'www.cloudflare.com'
      ..socksPort = 1808;
    final args = buildCoreArgs(s, configPath: '/data/oryvexcore.toml', android: true);
    expect(args, containsAllInOrder(<String>['--config', '/data/oryvexcore.toml']));
    expect(args, containsAllInOrder(<String>['--bind', '127.0.0.1:1808']));
    expect(args, containsAllInOrder(<String>['--protocol', 'masque']));
    expect(args, containsAllInOrder(<String>['--masque-sni', 'www.cloudflare.com']));
    expect(args, contains('--fragment'));
    expect(args, containsAllInOrder(<String>['--stats', '--stats-secs', '2']));

    // Auto-select picks from custom list first, then Mirror/Built-in pool
    s.sniSpoofAutoSelectSni = true;
    s.sniSpoofCustomScanList = 'cdn.custom.example\nother.example';
    final autoArgs = buildCoreArgs(s, configPath: '/data/oryvexcore.toml', android: true);
    expect(autoArgs, containsAllInOrder(<String>['--masque-sni', 'cdn.custom.example']));
  });

  test('SNI + Xray resolves active XrayControls profile before Settings override URI', () {
    final p1 = XrayEngine.parseUri('vless://11111111-1111-1111-1111-111111111111@1.2.3.4:443?security=tls&sni=example.com#NodeOne')!;
    final p2 = XrayEngine.parseUri('trojan://secret@5.6.7.8:443?sni=two.example.com#NodeTwo')!;
    final s = CoreSettings()
      ..protocol = 'snispoof'
      ..sniSpoofMode = 'xray';
    expect(s.resolveSniSpoofXrayProfile(), isNull);
    expect(s.problem(android: false), isNotNull);

    s.xrayProfiles = <XrayProfile>[p1, p2];
    s.xraySelectedId = p2.id;
    expect(s.resolveSniSpoofXrayProfile()?.id, p2.id);
    expect(s.problem(android: false), isNull);

    s.xraySelectedId = XrayEngine.autoProfileId;
    expect(s.resolveSniSpoofXrayProfile()?.id, p1.id);
  });



  test('Umbra (WARP + Tor) builds chain, reverse, and direct Tor arguments', () {
    final s = CoreSettings()
      ..protocol = 'umbra'
      ..umbraCarrier = 'masque'
      ..umbraMode = 'chain'
      ..umbraTransport = 'h2'
      ..umbraMasqueSni = 'chatgpt.com'
      ..umbraFragment = true
      ..socksPort = 10808
      ..httpPort = 10809
      ..httpProxy = true
      ..torExit = 'de';
    final args = buildCoreArgs(s, configPath: 'oryvexcore.toml', android: false);
    expect(args, contains('--bind'));
    expect(args, contains('127.0.0.1:0'));
    expect(args, contains('--tor'));
    expect(args, contains('--tor-bind'));
    expect(args, contains('127.0.0.1:10808'));
    expect(args, contains('--tor-http'));
    expect(args, contains('127.0.0.1:10809'));
    expect(args, contains('--masque-sni'));
    expect(args, contains('chatgpt.com'));
    expect(args, contains('--fragment'));
    expect(args, contains('--tor-exit'));
    expect(args, contains('de'));
    expect(args, contains('--no-tor-bridges'));

    s.umbraMode = 'reverse';
    s.umbraCarrier = 'wg';
    final revArgs = buildCoreArgs(s, configPath: 'oryvexcore.toml', android: false);
    expect(revArgs, contains('--tor-reverse'));
    expect(revArgs, contains('masque'));
    expect(revArgs, contains('--h2'));

    final plan = ConnectionPlan.of(s, android: false);
    expect(plan.steps.isNotEmpty, isTrue);
  });

  test('XrayTestCancelToken cancels cleanly and buildXrayTestConfig uses mixed inbound + REALITY 1-3 fragment', () {
    final token = XrayTestCancelToken();
    expect(token.isCancelled, isFalse);
    token.cancel();
    expect(token.isCancelled, isTrue);

    final s = CoreSettings()
      ..xrayFragmentEnabled = true
      ..xrayFragmentPackets = 'tlshello';
    final p = XrayProfile(
      id: 'test-reality',
      name: 'Reality Node',
      protocol: XrayProtocol.vless,
      host: '1.2.3.4',
      port: 443,
      rawUri: 'vless://11111111-1111-1111-1111-111111111111@1.2.3.4:443?security=reality&pbk=test&sni=example.com#Reality',
      credential: '11111111-1111-1111-1111-111111111111',
      security: 'reality',
      sni: 'example.com',
      realityPublicKey: 'test',
    );
    final cfg = jsonDecode(XrayEngine.buildXrayTestConfig(<(int, XrayProfile)>[(23456, p)], s)) as Map<String, dynamic>;
    final inbounds = cfg['inbounds'] as List<dynamic>;
    expect((inbounds.first as Map<String, dynamic>)['protocol'], 'mixed');
    final outbounds = cfg['outbounds'] as List<dynamic>;
    final fragOut = outbounds.cast<Map<String, dynamic>>().firstWhere((o) => o['tag'] == 'fragment-out');
    expect((fragOut['settings'] as Map<String, dynamic>)['fragment']['packets'], '1-3');
  });
}

class _StreamTestBackend extends _TestBackend {
  _StreamTestBackend({this.initialStatus = const BackendStatus(running: false)});

  final BackendStatus initialStatus;
  final _controller = StreamController<BackendEvent>.broadcast();

  @override
  Stream<BackendEvent> get events => _controller.stream;

  @override
  Future<BackendStatus> status() async => initialStatus;

  void emit(BackendEvent e) => _controller.add(e);

  Future<void> close() => _controller.close();


}



class _TestBackend implements CoreBackend {
  @override
  Future<List<Map<Object?, Object?>>> listInstalledApps() async => const <Map<Object?, Object?>>[];

  @override
  Future<void> showNotification({required int id, required String title, required String body, String? url}) async {}

  @override
  Stream<BackendEvent> get events => const Stream<BackendEvent>.empty();

  @override
  bool get isAndroid => false;

  @override
  bool get supportsSystemProxy => false;


  @override
  bool get supportsVpn => false;

  @override
  String get platformLabel => 'test';

  @override
  Future<BackendStatus> status() async => const BackendStatus(running: false);

  @override
  Future<void> start(CoreSettings settings, int run) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<Map<String, dynamic>> foxRequest(String method, String path, [Map<String, dynamic>? body]) async => <String, dynamic>{};

  @override
  Future<int> resetWarpIdentity() async => 0;

  @override
  Future<AppPermissionsStatus> checkPermissions() async => const AppPermissionsStatus(platform: 'test', vpnGranted: true, notificationsGranted: true);

  @override
  Future<bool> requestVpnPermission() async => true;

  @override
  Future<bool> requestNotificationPermission() async => true;

  @override
  Future<bool> openBatteryOptimizationSettings() async => true;

  @override
  Future<bool> requestElevatedOrRoot() async => false;

  @override
  Future<void> shutdown() async {}


}
