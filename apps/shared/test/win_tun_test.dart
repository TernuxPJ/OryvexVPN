import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/settings.dart';
import 'package:oryvex_shared/src/core/win_tun.dart';

void main() {
  group('WinTun sing-box v2rayN-grade config', () {
    test('builds valid default TUN config with anti-loop process bypass and TCP DNS hijack', () {
      final settings = CoreSettings()
        ..winTunMode = true
        ..winTunStack = 'mixed'
        ..winTunMtu = 9000
        ..winTunStrictRoute = true
        ..winTunIpv6 = false
        ..routeIranDirect = true;

      final cfg = WinTun.buildSingBoxConfig(socksPort: 1819, settings: settings);

      // Inbound: Wintun OryvexTUN with v2rayN defaults
      final inbounds = (cfg['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(inbounds, hasLength(1));
      final tun = inbounds.first;
      expect(tun['type'], 'tun');
      expect(tun['interface_name'], WinTun.interfaceName);
      expect(tun['auto_route'], isTrue);
      expect(tun['strict_route'], isTrue);
      expect(tun['stack'], 'mixed');
      expect(tun['mtu'], 9000);
      expect(tun['address'], <String>[WinTun.tunIpv4Cidr]);

      // Outbounds: local SOCKS5 proxy + direct
      final outbounds = (cfg['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      final proxy = outbounds.firstWhere((o) => o['tag'] == 'proxy');
      expect(proxy['type'], 'socks');
      expect(proxy['server'], '127.0.0.1');
      expect(proxy['server_port'], 1819);
      expect(proxy['version'], '5');

      // DNS: TCP over SOCKS5 proxy so TCP-only backends never hit DNS UDP timeout
      final dns = cfg['dns'] as Map<String, dynamic>;
      expect(dns['final'], 'dns-proxy');
      expect(dns['strategy'], 'ipv4_only');
      final servers = (dns['servers'] as List<dynamic>).cast<Map<String, dynamic>>();
      final dnsProxy = servers.firstWhere((s) => s['tag'] == 'dns-proxy');
      expect(dnsProxy['type'], 'tcp');
      expect(dnsProxy['detour'], 'proxy');

      // Route: sniff, hijack-dns, private direct, and process_name anti-loop bypass
      final route = cfg['route'] as Map<String, dynamic>;
      expect(route['auto_detect_interface'], isTrue);
      expect(route['final'], 'proxy');
      final rules = (route['rules'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(rules.any((r) => r['action'] == 'sniff'), isTrue);
      expect(rules.any((r) => r['protocol'] == 'dns' && r['action'] == 'hijack-dns'), isTrue);
      final procRule = rules.firstWhere((r) => r.containsKey('process_name'));
      final procs = (procRule['process_name'] as List<dynamic>).cast<String>();
      expect(procs, containsAll(<String>['oryvexcore.exe', 'xray.exe', 'sing-box.exe', 'fox-core.exe']));
      expect(procRule['outbound'], 'direct');

      // Ensure valid JSON serialization
      final encoded = jsonEncode(cfg);
      expect(encoded, contains('OryvexTUN'));
    });

    test('supports IPv6, custom direct/block lists, and MTU/stack overrides', () {
      final settings = CoreSettings()
        ..winTunMode = true
        ..winTunStack = 'gvisor'
        ..winTunMtu = 1500
        ..winTunStrictRoute = false
        ..winTunIpv6 = true
        ..routeIranDirect = false
        ..routeDirectList = 'example.ir, 1.2.3.4'
        ..routeBlockList = 'ads.example.com, 5.6.7.0/24';

      final cfg = WinTun.buildSingBoxConfig(socksPort: 1823, settings: settings);
      final tun = (cfg['inbounds'] as List<dynamic>).first as Map<String, dynamic>;
      expect(tun['stack'], 'gvisor');
      expect(tun['mtu'], 1500);
      expect(tun['strict_route'], isFalse);
      expect(tun['address'], <String>[WinTun.tunIpv4Cidr, WinTun.tunIpv6Cidr]);

      final route = cfg['route'] as Map<String, dynamic>;
      final rules = (route['rules'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(rules.any((r) => r['action'] == 'reject'), isTrue);
      expect(
        rules.any((r) => r['outbound'] == 'direct' && (r['ip_cidr'] as List<dynamic>?)?.contains('1.2.3.4/32') == true),
        isTrue,
      );
    });
  });
}
