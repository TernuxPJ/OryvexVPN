import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/route_about.dart';
import 'package:oryvex_shared/src/core/settings.dart';
import 'package:oryvex_shared/src/core/steps.dart';

void main() {
  final forbidden = RegExp(r'\b(tor|onion|arti|warp|cloudflare)\b', caseSensitive: false);

  test('Umbra routeAbout metadata exposes zero Tor/Onion/Arti/WARP/Cloudflare wording', () {
    final about = routeAbout['umbra'];
    expect(about, isNotNull);
    final texts = <String>[
      about!.title,
      about.summary,
      about.platforms,
      ...about.how,
      ...about.good,
      ...about.limits,
    ];
    for (final t in texts) {
      expect(forbidden.hasMatch(t), isFalse, reason: 'Found forbidden token in Umbra routeAbout: "$t"');
    }
  });

  test('Umbra protocol labels, hints, and taglines expose zero forbidden tokens', () {
    final texts = <String>[
      Choices.protocols['umbra'] ?? '',
      Choices.protocolHints['umbra'] ?? '',
      Choices.protocolTaglines['umbra'] ?? '',
    ];
    expect(texts.every((t) => t.isNotEmpty), isTrue);
    for (final t in texts) {
      expect(forbidden.hasMatch(t), isFalse, reason: 'Found forbidden token in Umbra Choices: "$t"');
    }
  });

  test('Umbra ConnectionPlan steps and sanitized details expose zero forbidden tokens', () {
    for (final android in <bool>[false, true]) {
      final s = CoreSettings()..protocol = 'umbra';
      final plan = ConnectionPlan.of(s, android: android);
      expect(plan.umbraStealth, isTrue);
      expect(plan.steps, isNotEmpty);
      for (final step in plan.steps) {
        expect(forbidden.hasMatch(step.title), isFalse, reason: 'Forbidden token in step.title: "${step.title}"');
        expect(forbidden.hasMatch(step.idle), isFalse, reason: 'Forbidden token in step.idle: "${step.idle}"');
      }

      // Verify runtime log ingestion sanitizes any leaked detail strings while Umbra is active.
      plan.begin();
      plan.ingest('using cloudflare edge 162.159.192.1:2408');
      plan.ingest('tor exit: using auto');
      for (final step in plan.steps) {
        expect(forbidden.hasMatch(step.detail), isFalse, reason: 'Forbidden token in step.detail: "${step.detail}"');
      }
    }
  });
}
