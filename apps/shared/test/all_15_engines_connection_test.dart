import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/args.dart';
import 'package:oryvex_shared/src/core/route_about.dart';
import 'package:oryvex_shared/src/core/settings.dart';
import 'package:oryvex_shared/src/core/steps.dart';

void main() {
  const all15Engines = <String>[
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
    'umbra',
  ];

  test('All 15 routing engines have complete RouteAbout, ConnectionPlan, settings round-trip & CLI args', () {
    expect(all15Engines.length, 15);

    for (final engine in all15Engines) {
      // 1. RouteAbout entry exists and is complete
      final about = routeAbout[engine];
      expect(about, isNotNull, reason: 'Missing routeAbout entry for $engine');
      expect(about!.title.trim(), isNotEmpty, reason: 'Empty title for $engine');
      expect(about.summary.trim(), isNotEmpty, reason: 'Empty summary for $engine');
      expect(about.how, isNotEmpty, reason: 'Empty how steps for $engine');
      expect(about.good, isNotEmpty, reason: 'Empty good points for $engine');
      expect(about.platforms.trim(), isNotEmpty, reason: 'Empty platforms for $engine');

      // 2. Settings round-trip preserves protocol cleanly
      final s = CoreSettings()..protocol = engine;
      final restored = CoreSettings.fromJson(s.toJson());
      expect(restored.protocol, engine, reason: 'Protocol round-trip failed for $engine');

      // 3. ConnectionPlan builds valid steps for both Desktop and Android
      for (final isAndroid in const <bool>[false, true]) {
        final plan = ConnectionPlan.of(s, android: isAndroid);
        expect(plan.steps, isNotEmpty, reason: 'Empty ConnectionPlan for $engine (android=$isAndroid)');
        expect(plan.socksPort, greaterThan(0), reason: 'Invalid socksPort for $engine');

        // 4. buildCoreArgs succeeds cleanly for every engine
        final cliArgs = buildCoreArgs(s, configPath: '/tmp/oryvex_$engine.json', android: isAndroid);
        if (!s.foxOnly && !s.dnsOnly && !s.xrayOnly) {
          expect(cliArgs, isNotEmpty, reason: 'Empty CLI args for core-backed engine $engine');
        }
      }
    }
  });
}
