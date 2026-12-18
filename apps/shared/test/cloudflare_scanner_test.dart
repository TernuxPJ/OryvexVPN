import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/cloudflare_ip_ranges.dart';
import 'package:oryvex_shared/src/core/cloudflare_scanner.dart';

void main() {
  group('CloudflareIpRanges & CloudflareScannerEngine', () {
    test('built-in fallback contains all official Cloudflare IPv4/IPv6 ranges and ports', () {
      CloudflareIpRangesService.resetForTest();
      final snap = CloudflareIpRangesService.current;
      expect(snap.ipv4Cidrs, containsAll(<String>[
        '173.245.48.0/20',
        '104.16.0.0/13',
        '172.64.0.0/13',
        '131.0.72.0/22',
      ]));
      expect(snap.ipv6Cidrs.length, greaterThanOrEqualTo(7));
      expect(snap.tlsPorts, containsAll(<int>[443, 2053, 2083, 2087, 2096, 8443]));
      expect(snap.httpPorts, containsAll(<int>[80, 8080, 8880, 2052, 2082, 2086, 2095]));
    });

    test('parses IPv4 & IPv6 CIDRs and samples valid endpoints', () {
      final parsed = CloudflareScannerEngine.parseIpv4Cidr('104.16.0.0/24');
      expect(parsed, isNotNull);
      final sampledV4 = CloudflareScannerEngine.sampleIpv4FromCidr('104.16.0.0/24', 5, rng: Random(42));
      expect(sampledV4.length, 5);
      for (final ip in sampledV4) {
        expect(ip.startsWith('104.16.0.'), isTrue);
      }

      final sampledV6 = CloudflareScannerEngine.sampleIpv6FromCidr('2606:4700::/32', 3, rng: Random(42));
      expect(sampledV6.length, 3);
      for (final ip in sampledV6) {
        expect(ip.startsWith('2606:4700:'), isTrue);
      }
    });

    test('computes Jitter accurately and exports/imports TXT, CSV, JSON', () {
      expect(CloudflareScannerEngine.computeJitter(<int>[100, 120, 80]), closeTo(13.33, 0.05));

      final sample = <CloudflareScanResult>[
        CloudflareScanResult(
          ip: '104.16.132.229',
          port: 443,
          latencyMs: 95,
          jitterMs: 4.5,
          packetLossPct: 0,
          downloadMbps: 42.8,
          testedAt: DateTime.utc(2026, 12, 18),
        ),
      ];
      expect(CloudflareScannerEngine.exportTxt(sample), '104.16.132.229:443');
      expect(CloudflareScannerEngine.exportCsv(sample), contains('104.16.132.229,443,95,4.5,0.0,42.80'));
      expect(CloudflareScannerEngine.exportJson(sample), contains('"ip": "104.16.132.229"'));

      final (cidrs, ips) = CloudflareScannerEngine.parseImportedText(
        '# comment\nip,port\n104.16.0.0/24\n172.64.10.5,443\n',
      );
      expect(cidrs, <String>['104.16.0.0/24']);
      expect(ips, <String>['172.64.10.5']);
    });

    test('probeEndpoint respects cancellation token immediately', () async {
      final token = ScannerRunToken()..cancel();
      final res = await CloudflareScannerEngine.probeEndpoint(
        ip: '192.0.2.1',
        port: 443,
        settings: const CloudflareScannerSettings(timeoutMs: 300, testCount: 1),
        token: token,
      );
      expect(res, isNull);
    });
  });
}
