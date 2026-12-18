import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/remote_share_crypto.dart';
import 'package:oryvex_shared/src/core/remote_share_settings.dart';
import 'package:oryvex_shared/src/core/remote_share_xray_config.dart';

void main() {
  group('RemoteShareXrayConfig', () {
    test('builds protocol-agnostic Host config chaining to active VPN SOCKS5 port with DNS fallback', () {
      final cfg = RemoteShareXrayConfig.buildHostConfig(
        xrayPort: 45123,
        uuid: '11111111-2222-4333-8444-555555555555',
        wsPath: '/rs-test',
        activeVpnPort: 10808,
        activeVpnType: ActiveVpnProxyType.socks5,
        settings: const RemoteShareHostSettings(
          udpForwarding: false,
          dnsStrategy: RemoteShareHostDnsStrategy.forceTcpDns,
          customDnsServer: '1.1.1.1',
          logLevel: 'error',
        ),
      );

      final inbounds = (cfg['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(inbounds.single['port'], 45123);
      expect(inbounds.single['protocol'], 'vless');
      expect((inbounds.single['streamSettings'] as Map<String, dynamic>)['network'], 'ws');

      final outbounds = (cfg['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      final activeOut = outbounds.firstWhere((o) => o['tag'] == 'active-vpn');
      expect(activeOut['protocol'], 'socks');
      final servers = ((activeOut['settings'] as Map<String, dynamic>)['servers'] as List<dynamic>);
      expect((servers.single as Map<String, dynamic>)['port'], 10808);

      final dns = cfg['dns'] as Map<String, dynamic>;
      expect((dns['servers'] as List<dynamic>).first, 'tcp://1.1.1.1');

      final rules = ((cfg['routing'] as Map<String, dynamic>)['rules'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(rules.any((r) => r['network'] == 'udp' && r['outboundTag'] == 'block'), isTrue);
    });

    test('builds Guest config in Direct mode without Clean IP', () {
      const invite = RemoteShareInvitePayload(
        subdomain: 'fast-eagle-9001',
        uuid: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
        path: '/ws-guest',
      );

      final cfg = RemoteShareXrayConfig.buildGuestConfig(
        invite: invite,
        localMixedPort: 49200,
        settings: const RemoteShareGuestSettings(
          fragmentEnabled: false,
          muxEnabled: false,
          utlsFingerprint: 'firefox',
          alpn: 'http/1.1',
        ),
      );

      expect((cfg['log'] as Map<String, dynamic>)['loglevel'], 'none');
      final outbounds = (cfg['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      final proxy = outbounds.firstWhere((o) => o['tag'] == 'proxy');
      final vnext = ((proxy['settings'] as Map<String, dynamic>)['vnext'] as List<dynamic>).single as Map<String, dynamic>;
      expect(vnext['address'], 'fast-eagle-9001.trycloudflare.com');
      expect(vnext['port'], 443);

      final stream = proxy['streamSettings'] as Map<String, dynamic>;
      final tls = stream['tlsSettings'] as Map<String, dynamic>;
      expect(tls['serverName'], 'fast-eagle-9001.trycloudflare.com');
      expect(tls['fingerprint'], 'firefox');
      expect(tls['alpn'], <String>['http/1.1']);
      expect(outbounds.any((o) => o['tag'] == 'fragment'), isFalse);
    });

    test('builds Guest config with Clean IP override, Fragment, Mux & Bypass LAN', () {
      const invite = RemoteShareInvitePayload(
        subdomain: 'clean-edge-777',
        uuid: 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
        path: '/ws-clean',
      );

      final cfg = RemoteShareXrayConfig.buildGuestConfig(
        invite: invite,
        localMixedPort: 49201,
        cleanIp: '104.16.132.229',
        cleanPort: 2053,
        settings: const RemoteShareGuestSettings(
          fragmentEnabled: true,
          fragmentPackets: 'tlshello',
          fragmentLength: '10-20',
          fragmentInterval: '10-20',
          muxEnabled: true,
          muxConcurrency: 8,
          bypassLan: true,
        ),
      );

      final outbounds = (cfg['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      final proxy = outbounds.firstWhere((o) => o['tag'] == 'proxy');
      final vnext = ((proxy['settings'] as Map<String, dynamic>)['vnext'] as List<dynamic>).single as Map<String, dynamic>;
      expect(vnext['address'], '104.16.132.229');
      expect(vnext['port'], 2053);

      final stream = proxy['streamSettings'] as Map<String, dynamic>;
      expect((stream['tlsSettings'] as Map<String, dynamic>)['serverName'], 'clean-edge-777.trycloudflare.com');
      expect(((stream['wsSettings'] as Map<String, dynamic>)['headers'] as Map<String, dynamic>)['Host'], 'clean-edge-777.trycloudflare.com');
      expect((stream['sockopt'] as Map<String, dynamic>)['dialerProxy'], 'fragment');
      expect((proxy['mux'] as Map<String, dynamic>)['enabled'], isTrue);
      expect((proxy['mux'] as Map<String, dynamic>)['concurrency'], 8);

      final frag = outbounds.firstWhere((o) => o['tag'] == 'fragment');
      expect(frag['protocol'], 'freedom');
      final fragSettings = (frag['settings'] as Map<String, dynamic>)['fragment'] as Map<String, dynamic>;
      expect(fragSettings['packets'], 'tlshello');
    });
  });
}
