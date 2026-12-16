import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:oryvex_shared/src/core/backend.dart';
import 'package:oryvex_shared/src/core/cloudflare_relay.dart';
import 'package:oryvex_shared/src/core/controller.dart';
import 'package:oryvex_shared/src/core/settings.dart';
import 'package:oryvex_shared/src/ui/widgets/fox_controls.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Fox can set the system proxy from its connection controls', (tester) async {
    final backend = _FoxBackend();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: FoxControls(backend: backend)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Set system proxy'), findsOneWidget);
    await tester.ensureVisible(find.text('Set system proxy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set system proxy'));
    await tester.pumpAndSettle();

    expect(backend.systemProxyMode, 'set');
    expect(
      backend.requests.any((request) =>
          request['method'] == 'POST' &&
          request['path'] == '/api/system-proxy' &&
          (request['body'] as Map?)?['mode'] == 'set'),
      isTrue,
    );
  });

  testWidgets('Fox hides system proxy on Android', (tester) async {
    final backend = _FoxBackend(isAndroid: true);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: FoxControls(backend: backend)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Set system proxy'), findsNothing);
  });

  testWidgets('Fox Connect opens Custom Modal when no account is added', (tester) async {
    final backend = _FoxBackend();
    final controller = CoreController(backend);
    controller.settings.protocol = 'fox';
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => handleConnectTap(context, controller),
            child: const Text('Connect'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(find.text('Account Required for Fox'), findsOneWidget);
    expect(find.text('Create / Sign in with Mozilla'), findsOneWidget);
    expect(controller.state, CoreState.stopped);
  });

  test('CloudflareRelayStore handles empty storage, remember, and forget cleanly', () async {
    expect(await CloudflareRelayStore.load(), isEmpty);
    await CloudflareRelayStore.remember(
      const CloudflareRelayDeployment(
        scriptName: 'oryvex-fox-abc123',
        publicUrl: 'https://oryvex-fox-abc123.example.workers.dev/',
      ),
    );
    final saved = await CloudflareRelayStore.load();
    expect(saved, hasLength(1));
    expect(saved.first.scriptName, 'oryvex-fox-abc123');
    await CloudflareRelayStore.forget('oryvex-fox-abc123');
    expect(await CloudflareRelayStore.load(), isEmpty);
  });

  test('FoxAccountQuota parses finite, unlimited, and missing usage payloads', () {
    const gib = 1024 * 1024 * 1024;
    final finite = FoxAccountQuota.fromAccount({
      'id': 'acc-1',
      'used_percent': 25.0,
      'usage': {
        'unlimited': false,
        'limit_bytes': 50 * gib,
        'remaining_bytes': 37580963840, // 35 GiB
        'reset_at': '2026-12-01T00:00:00Z',
      },
    });
    expect(finite.hasFiniteLimit, isTrue);
    expect(finite.limitBytes, 50 * gib);
    expect(finite.remainingBytes, 35 * gib);
    expect(finite.usedBytes, 15 * gib);
    expect(finite.usedPercent, 25.0);
    expect(finite.resetAt, isNotNull);

    final unlimited = FoxAccountQuota.fromAccount({
      'id': 'acc-2',
      'usage': {'unlimited': true},
    });
    expect(unlimited.hasUsage, isTrue);
    expect(unlimited.unlimited, isTrue);
    expect(unlimited.hasFiniteLimit, isFalse);

    final empty = FoxAccountQuota.fromAccount({'id': 'acc-3'});
    expect(empty.hasUsage, isFalse);
    expect(empty.hasFiniteLimit, isFalse);
  });

  testWidgets('Fox renders account list without Data Allowance card', (tester) async {
    final backend = _FoxBackend(
      accounts: [
        {
          'id': 'acc-1',
          'email': 'fox@example.com',
          'enabled': true,
          'active': true,
          'status': 'ready',
        },
      ],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: FoxControls(backend: backend)),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('fox@example.com'), findsOneWidget);
    expect(find.text('Data Allowance'), findsNothing);
  });
}

class _FoxBackend implements CoreBackend {
  @override
  Future<List<Map<Object?, Object?>>> listInstalledApps() async => const <Map<Object?, Object?>>[];

  @override
  Future<void> showNotification({required int id, required String title, required String body, String? url}) async {}

  _FoxBackend({this.isAndroid = false, this.accounts = const []});

  @override
  final bool isAndroid;
  final List<Map<String, dynamic>> accounts;
  final requests = <Map<String, dynamic>>[];
  String systemProxyMode = 'clear';

  @override
  bool get supportsWinTun => false;

  @override
  Stream<BackendEvent> get events => const Stream<BackendEvent>.empty();

  @override
  bool get supportsVpn => isAndroid;

  @override
  bool get supportsSystemProxy => !isAndroid;

  @override
  String get platformLabel => isAndroid ? 'Android' : 'test';

  @override
  Future<BackendStatus> status() async => const BackendStatus(running: false);

  @override
  Future<void> start(CoreSettings settings, int run) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<Map<String, dynamic>> foxRequest(
    String method,
    String path, [Map<String, dynamic>? body]
  ) async {
    requests.add({'method': method, 'path': path, 'body': body});
    if (path == '/api/accounts') return {'accounts': accounts};
    if (path == '/api/status') {
      return {
        'selection': '',
        'system_proxy_supported': true,
        'system_proxy': systemProxyMode,
      };
    }
    if (path == '/api/settings') return {'config': {'network': <String, dynamic>{}}};
    if (path == '/api/system-proxy') {
      systemProxyMode = body?['mode'] as String? ?? 'clear';
      return {'mode': systemProxyMode};
    }
    return <String, dynamic>{};
  }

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
