import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/desktop_backend.dart';
import 'package:oryvex_shared/src/core/network_memory.dart';
import 'package:oryvex_shared/src/core/settings.dart';
import 'package:oryvex_shared/src/core/win_tun.dart';

void main() {
  group('WinTun sing-box v2rayN-grade config', () {
    test('uses safe defaults (mtu=1500, strict_route=false) with route_exclude_address and physical interface pinning', () {
      final settings = CoreSettings()
        ..winTunMode = true
        ..routeIranDirect = true;

      expect(settings.winTunMtu, 1500);
      expect(settings.winTunStrictRoute, isFalse);

      final cfg = WinTun.buildSingBoxConfig(
        socksPort: 1819,
        settings: settings,
        bypassIpv4s: const <String>['162.159.198.2', '63.245.222.79', '127.0.0.1', '1.1.1.1'],
        defaultInterface: 'Wi-Fi',
      );

      // Inbound: Wintun OryvexTUN with safe defaults & route_exclude_address
      final inbounds = (cfg['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(inbounds, hasLength(1));
      final tun = inbounds.first;
      expect(tun['type'], 'tun');
      expect(tun['interface_name'], WinTun.interfaceName);
      expect(tun['auto_route'], isTrue);
      expect(tun['strict_route'], isFalse);
      expect(tun['stack'], 'mixed');
      expect(tun['mtu'], 1500);
      expect(tun['address'], <String>[WinTun.tunIpv4Cidr]);
      final excludes = (tun['route_exclude_address'] as List<dynamic>).cast<String>();
      expect(excludes, containsAll(WinTun.defaultRouteExcludeAddresses));
      expect(excludes, containsAll(<String>['162.159.198.2/32', '63.245.222.79/32']));
      expect(excludes, isNot(contains('127.0.0.1/32')));
      expect(excludes, isNot(contains('1.1.1.1/32')));

      // Outbounds: local SOCKS5 proxy + direct pinned to physical interface
      final outbounds = (cfg['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
      final proxy = outbounds.firstWhere((o) => o['tag'] == 'proxy');
      expect(proxy['type'], 'socks');
      expect(proxy['server'], '127.0.0.1');
      expect(proxy['server_port'], 1819);
      expect(proxy['version'], '5');
      final direct = outbounds.firstWhere((o) => o['tag'] == 'direct');
      expect(direct['bind_interface'], 'Wi-Fi');

      // DNS: TCP over SOCKS5 proxy so TCP-only backends never hit DNS UDP timeout
      final dns = cfg['dns'] as Map<String, dynamic>;
      expect(dns['final'], 'dns-proxy');
      expect(dns['strategy'], 'ipv4_only');
      final servers = (dns['servers'] as List<dynamic>).cast<Map<String, dynamic>>();
      final dnsProxy = servers.firstWhere((s) => s['tag'] == 'dns-proxy');
      expect(dnsProxy['type'], 'tcp');
      expect(dnsProxy['detour'], 'proxy');

      // Route: sniff, hijack-dns, private direct, process_name & /32 bypass, default_interface pinned
      final route = cfg['route'] as Map<String, dynamic>;
      expect(route['auto_detect_interface'], isTrue);
      expect(route['default_interface'], 'Wi-Fi');
      expect(route['final'], 'proxy');
      final rules = (route['rules'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(rules.any((r) => r['action'] == 'sniff'), isTrue);
      expect(rules.any((r) => r['protocol'] == 'dns' && r['action'] == 'hijack-dns'), isTrue);
      final procRule = rules.firstWhere((r) => r.containsKey('process_name'));
      final procs = (procRule['process_name'] as List<dynamic>).cast<String>();
      expect(
        procs,
        containsAll(<String>[
          'oryvexcore.exe',
          'oryvex-aether.exe',
          'oryvex-astral.exe',
          'astral_core.exe',
          'xray.exe',
          'sing-box.exe',
          'fox-core.exe',
        ]),
      );
      expect(procRule['outbound'], 'direct');
      expect(
        rules.any(
          (r) =>
              r['outbound'] == 'direct' &&
              (r['ip_cidr'] as List<dynamic>?)?.contains('162.159.198.2/32') == true,
        ),
        isTrue,
      );

      // Ensure valid JSON serialization
      final encoded = jsonEncode(cfg);
      expect(encoded, contains('OryvexTUN'));
    });

    test('supports IPv6, custom direct/block lists, and MTU/stack/strict_route overrides', () {
      final settings = CoreSettings()
        ..winTunMode = true
        ..winTunStack = 'gvisor'
        ..winTunMtu = 1400
        ..winTunStrictRoute = true
        ..winTunIpv6 = true
        ..routeIranDirect = false
        ..routeDirectList = 'example.ir, 1.2.3.4'
        ..routeBlockList = 'ads.example.com, 5.6.7.0/24';

      final cfg = WinTun.buildSingBoxConfig(
        socksPort: 1823,
        settings: settings,
        defaultInterface: 'OryvexTUN', // virtual interface must never be pinned
      );
      final tun = (cfg['inbounds'] as List<dynamic>).first as Map<String, dynamic>;
      expect(tun['stack'], 'gvisor');
      expect(tun['mtu'], 1400);
      expect(tun['strict_route'], isTrue);
      expect(tun['address'], <String>[WinTun.tunIpv4Cidr, WinTun.tunIpv6Cidr]);
      final excludes = (tun['route_exclude_address'] as List<dynamic>).cast<String>();
      expect(excludes, containsAll(WinTun.defaultIpv6RouteExcludeAddresses));

      final route = cfg['route'] as Map<String, dynamic>;
      expect(route.containsKey('default_interface'), isFalse);
      final rules = (route['rules'] as List<dynamic>).cast<Map<String, dynamic>>();
      expect(rules.any((r) => r['action'] == 'reject'), isTrue);
      expect(
        rules.any((r) => r['outbound'] == 'direct' && (r['ip_cidr'] as List<dynamic>?)?.contains('1.2.3.4/32') == true),
        isTrue,
      );
    });
  });

  group('WinTun physical route & remote IP discovery', () {
    test('extractRemoteIpv4sFromLine captures upstream gateways and ignores private/DNS IPs', () {
      expect(
        WinTun.extractRemoteIpv4sFromLine('[+] using fox gateway 63.245.222.79'),
        <String>['63.245.222.79'],
      );
      expect(
        WinTun.extractRemoteIpv4sFromLine('[*] retrying last known-good gateway 162.159.198.2:4443 before rescanning'),
        <String>['162.159.198.2'],
      );
      expect(
        WinTun.extractRemoteIpv4sFromLine('[+] socks5 server listening on 127.0.0.1:2659 via 192.168.1.1 and 1.1.1.1:53'),
        isEmpty,
      );
    });

    test('parsePhysicalRouteJson skips OryvexTUN and selects lowest-metric physical NIC', () {
      final raw = jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{
          'InterfaceAlias': 'OryvexTUN',
          'InterfaceIndex': 42,
          'NextHop': '172.19.0.2',
          'RouteMetric': 0,
          'InterfaceMetric': 5,
          'LocalIp': '172.19.0.1',
        },
        <String, dynamic>{
          'InterfaceAlias': 'Ethernet',
          'InterfaceIndex': 12,
          'NextHop': '192.168.1.1',
          'RouteMetric': 0,
          'InterfaceMetric': 25,
          'LocalIp': '192.168.1.44',
        },
      ]);
      final route = WinTun.parsePhysicalRouteJson(raw);
      expect(route, isNotNull);
      expect(route!.interfaceName, 'Ethernet');
      expect(route.interfaceIndex, 12);
      expect(route.gatewayIp, '192.168.1.1');
    });

    test('parseNetstatRemoteIpv4s filters by target PIDs and public IPv4s', () {
      const sample = '''
Active Connections
  Proto  Local Address          Foreign Address        State           PID
  TCP    127.0.0.1:2659         0.0.0.0:0              LISTENING       4100
  UDP    192.168.1.44:54321     162.159.198.2:4443                     4100
  TCP    192.168.1.44:54322     63.245.222.79:443      ESTABLISHED     4200
  TCP    192.168.1.44:54323     93.184.216.34:443      ESTABLISHED     9999
''';
      final ips = WinTun.parseNetstatRemoteIpv4s(sample, <int>{4100, 4200});
      expect(ips, containsAll(<String>['162.159.198.2', '63.245.222.79']));
      expect(ips, isNot(contains('93.184.216.34')));
    });
  });

  group('NetworkMemory virtual/TUN filtering', () {
    test('ignores OryvexTUN and virtual adapters so LAN key never flips to 172.19.0', () {
      final key = NetworkMemory.selectLanKeyFromInterfaces(const <({String name, List<String> ipv4s})>[
        (name: 'OryvexTUN', ipv4s: <String>['172.19.0.1']),
        (name: 'Tailscale', ipv4s: <String>['100.88.12.4']),
        (name: 'utun3', ipv4s: <String>['198.18.0.1']),
        (name: 'Wi-Fi', ipv4s: <String>['169.254.10.2', '192.168.1.44']),
      ]);
      expect(key, 'lan:192.168.1');
    });

    test('returns null when only virtual/TUN or link-local interfaces exist', () {
      final key = NetworkMemory.selectLanKeyFromInterfaces(const <({String name, List<String> ipv4s})>[
        (name: 'OryvexTUN', ipv4s: <String>['172.19.0.1']),
        (name: 'Wintun Userspace Tunnel', ipv4s: <String>['172.19.0.1']),
        (name: 'Ethernet', ipv4s: <String>['169.254.4.5', '172.19.0.1']),
      ]);
      expect(key, isNull);
    });
  });

  group('Astral MASQUE TOML pre-flight guard', () {
    test('preserves valid multiline PEM aether-masque.toml files', () {
      const validMasqueToml = '''
device_id = "abc-123"
access_token = "tok-xyz"
cert_pem = """
-----BEGIN CERTIFICATE-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAtest
-----END CERTIFICATE-----
"""
key_pem = """
-----BEGIN TEST KEY FIXTURE-----
DUMMY-MULTILINE-KEY-PAYLOAD-NOT-A-SECRET
-----END TEST KEY FIXTURE-----
"""
ipv4 = "172.16.0.2"
''';
      expect(DesktopBackend.isDamagedTomlBytes(utf8.encode(validMasqueToml)), isFalse);
    });

    test('detects empty or NUL-corrupted TOML files', () {
      expect(DesktopBackend.isDamagedTomlBytes(const <int>[]), isTrue);
      expect(DesktopBackend.isDamagedTomlBytes(<int>[0, 0, 0, 0]), isTrue);
      expect(DesktopBackend.isDamagedTomlBytes(utf8.encode('not valid toml line')), isTrue);
    });
  });
}
