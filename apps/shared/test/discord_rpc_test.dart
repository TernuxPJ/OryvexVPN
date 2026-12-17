import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/controller.dart';
import 'package:oryvex_shared/src/core/discord_rpc.dart';
import 'package:oryvex_shared/src/core/settings.dart';

void main() {
  group('DiscordRpcService payload & framing', () {
    test('builds Disconnected payload with oryvex_logo and status_disconnected', () {
      final settings = CoreSettings();
      final snap = DiscordPresenceSnapshot(
        state: CoreState.stopped,
        protocolKey: 'fox',
        protocolLabel: 'Fox',
        settings: settings,
      );

      final act = DiscordRpcService.buildIpcActivity(snap);
      expect(act, isNotNull);
      expect(act!['details'], 'Disconnected');
      expect(act['state'], 'Standby · Not protected');
      final assets = act['assets'] as Map<String, dynamic>;
      expect(assets['large_image'], 'oryvex_logo');
      expect(assets['small_image'], 'status_disconnected');
      final buttons = (act['buttons'] as List<dynamic>).cast<Map<String, String>>();
      expect(buttons.first['label'], 'Download OryvexVPN');
      expect(buttons.first['url'], 'https://oryvex.top');
    });

    test('returns null when disconnected and discordRpcShowWhenDisconnected is false', () {
      final settings = CoreSettings()..discordRpcShowWhenDisconnected = false;
      final snap = DiscordPresenceSnapshot(
        state: CoreState.stopped,
        protocolKey: 'auto',
        protocolLabel: 'Auto',
        settings: settings,
      );
      expect(DiscordRpcService.buildIpcActivity(snap), isNull);
    });

    test('builds Connected payload with protocol, TUN badge, city/country, flag URL & elapsed timer', () {
      final settings = CoreSettings();
      final started = DateTime.fromMillisecondsSinceEpoch(1797500000000);
      final snap = DiscordPresenceSnapshot(
        state: CoreState.connected,
        protocolKey: 'fox',
        protocolLabel: 'Fox',
        countryCode: 'US',
        countryLabel: 'United States',
        city: 'Newark',
        connectedAt: started,
        fullTunnel: true,
        settings: settings,
      );

      final act = DiscordRpcService.buildIpcActivity(snap);
      expect(act, isNotNull);
      expect(act!['details'], 'Connected · Fox (TUN)');
      expect(act['state'], 'Newark, United States');
      final assets = act['assets'] as Map<String, dynamic>;
      expect(assets['large_image'], 'oryvex_logo');
      expect(assets['small_image'], 'https://oryvex.top/assets/flags/us.png');
      expect(assets['small_text'], 'United States');
      final ts = act['timestamps'] as Map<String, dynamic>;
      expect(ts['start'], started.millisecondsSinceEpoch ~/ 1000);
    });

    test('respects privacy toggles when disabled', () {
      final settings = CoreSettings()
        ..discordRpcShowProtocol = false
        ..discordRpcShowLocation = false
        ..discordRpcShowElapsed = false
        ..discordRpcShowButton = false;
      final snap = DiscordPresenceSnapshot(
        state: CoreState.connected,
        protocolKey: 'astral',
        protocolLabel: 'Astral',
        countryCode: 'DE',
        countryLabel: 'Germany',
        city: 'Frankfurt',
        connectedAt: DateTime.now(),
        settings: settings,
      );

      final act = DiscordRpcService.buildIpcActivity(snap);
      expect(act, isNotNull);
      expect(act!['details'], 'Connected · Protected');
      expect(act['state'], 'Encrypted Tunnel');
      expect(act.containsKey('timestamps'), isFalse);
      expect(act.containsKey('buttons'), isFalse);
      final assets = act['assets'] as Map<String, dynamic>;
      expect(assets.containsKey('small_image'), isFalse);
    });

    test('encodes and decodes Discord IPC binary frame cleanly', () {
      final payload = <String, dynamic>{
        'v': 1,
        'client_id': DiscordRpcService.applicationId,
      };
      final encoded = DiscordRpcService.encodeIpcFrame(DiscordRpcService.opHandshake, payload);
      final decoded = DiscordRpcService.decodeIpcFrame(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.opcode, DiscordRpcService.opHandshake);
      expect(decoded.payload['client_id'], '1583062078174789664');
    });

    test('builds Android Gateway OP 3 activity with application_id and button_urls metadata', () {
      final settings = CoreSettings();
      final started = DateTime.fromMillisecondsSinceEpoch(1797500000000);
      final snap = DiscordPresenceSnapshot(
        state: CoreState.connected,
        protocolKey: 'masque',
        protocolLabel: 'MASQUE',
        countryCode: 'nl',
        countryLabel: 'Netherlands',
        city: 'Amsterdam',
        connectedAt: started,
        fullTunnel: true,
        settings: settings,
      );

      final gw = DiscordRpcService.buildGatewayActivity(
        snap,
        resolvedSmallImage: 'mp:external/demo-nl-flag',
      );
      expect(gw, isNotNull);
      expect(gw!['application_id'], '1583062078174789664');
      expect(gw['name'], 'OryvexVPN');
      expect(gw['type'], 0);
      expect((gw['timestamps'] as Map<String, dynamic>)['start'], 1797500000000);
      expect((gw['assets'] as Map<String, dynamic>)['small_image'], 'mp:external/demo-nl-flag');
      expect((gw['metadata'] as Map<String, dynamic>)['button_urls'], <String>['https://oryvex.top']);
    });

    test('CoreSettings persists and restores all Discord RPC preferences', () {
      final orig = CoreSettings()
        ..discordRpcEnabled = false
        ..discordRpcShowWhenDisconnected = false
        ..discordRpcShowProtocol = false
        ..discordRpcShowLocation = true
        ..discordRpcShowElapsed = false
        ..discordRpcShowButton = false
        ..discordAndroidToken = 'sample-local-value';

      final restored = CoreSettings.fromJson(orig.toJson());
      expect(restored.discordRpcEnabled, isFalse);
      expect(restored.discordRpcShowWhenDisconnected, isFalse);
      expect(restored.discordRpcShowProtocol, isFalse);
      expect(restored.discordRpcShowLocation, isTrue);
      expect(restored.discordRpcShowElapsed, isFalse);
      expect(restored.discordRpcShowButton, isFalse);
      expect(restored.discordAndroidToken, 'sample-local-value');
    });

    test('drainIpcFrames extracts coalesced frames and preserves trailing partial bytes', () {
      final f1 = DiscordRpcService.encodeIpcFrame(DiscordRpcService.opFrame, <String, dynamic>{
        'cmd': 'DISPATCH',
        'evt': 'READY',
        'data': <String, dynamic>{
          'user': <String, dynamic>{'username': 'oryvex_tester'},
        },
      });
      final f2 = DiscordRpcService.encodeIpcFrame(DiscordRpcService.opFrame, <String, dynamic>{
        'cmd': 'SET_ACTIVITY',
        'nonce': 'oryvex-1',
        'evt': null,
      });
      final partial = DiscordRpcService.encodeIpcFrame(DiscordRpcService.opClose, <String, dynamic>{
        'code': 4000,
        'message': 'Invalid Client ID',
      });
      final buf = <int>[...f1, ...f2, ...partial.sublist(0, 12)];
      final frames = DiscordRpcService.drainIpcFrames(buf);
      expect(frames.length, 2);
      expect(frames[0].payload['evt'], 'READY');
      expect(frames[1].payload['cmd'], 'SET_ACTIVITY');
      expect(buf.length, 12);

      buf.addAll(partial.sublist(12));
      final rest = DiscordRpcService.drainIpcFrames(buf);
      expect(rest.length, 1);
      expect(rest[0].opcode, DiscordRpcService.opClose);
      expect(rest[0].payload['code'], 4000);
      expect(buf, isEmpty);
    });

    test('reconnect logs to onLog callback cleanly in test mode', () async {
      final logged = <String>[];
      final svc = DiscordRpcService(
        onLog: (level, msg) => logged.add('$level:$msg'),
      );
      final snap = DiscordPresenceSnapshot(
        state: CoreState.stopped,
        protocolKey: 'auto',
        protocolLabel: 'Auto',
        settings: CoreSettings(),
      );
      await svc.reconnect(snapshot: snap);
      expect(logged.any((l) => l.contains('Manual reconnect requested')), isTrue);
      expect(svc.statusText, 'Test mode');
      await svc.dispose();
    });

    test('DiscordRpcConfig uses built-in realtime defaults and clamps mirror JSON safely', () {
      expect(DiscordRpcConfig.builtIn.retrySeconds, 3);
      expect(DiscordRpcConfig.builtIn.keepaliveSeconds, 4);
      expect(DiscordRpcConfig.builtIn.presenceSyncSeconds, 5);
      expect(DiscordRpcConfig.builtIn.mirrorRefreshHours, 2);
      expect(DiscordRpcConfig.builtIn.fromMirror, isFalse);

      final parsed = DiscordRpcConfig.fromJson(<String, dynamic>{
        'retry_seconds': 2,
        'keepalive_seconds': 6,
        'presence_sync_seconds': 10,
        'android_reconnect_seconds': 4,
        'mirror_refresh_hours': 2,
      });
      expect(parsed.fromMirror, isTrue);
      expect(parsed.retrySeconds, 2);
      expect(parsed.keepaliveSeconds, 6);
      expect(parsed.presenceSyncSeconds, 10);
      expect(parsed.androidReconnectSeconds, 4);
      expect(parsed.mirrorRefreshHours, 2);

      // Out-of-range values are safely clamped
      final clamped = DiscordRpcConfig.fromJson(<String, dynamic>{
        'retry_seconds': 0,
        'keepalive_seconds': 999,
        'presence_sync_seconds': 1,
        'mirror_refresh_hours': 99,
      });
      expect(clamped.retrySeconds, 2);
      expect(clamped.keepaliveSeconds, 60);
      expect(clamped.presenceSyncSeconds, 3);
      expect(clamped.mirrorRefreshHours, 24);
    });
  });
}
