import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/remote_share_proxy.dart';

void main() {
  group('RemoteShareProxy CF-Connecting-IP, Max Users & Kick', () {
    test('extractClientIp prefers CF-Connecting-IP over X-Forwarded-For', () {
      const headers = 'GET /ws HTTP/1.1\r\n'
          'Host: example.trycloudflare.com\r\n'
          'X-Forwarded-For: 198.51.100.9, 10.0.0.1\r\n'
          'CF-Connecting-IP: 203.0.113.42\r\n\r\n';
      expect(
        RemoteShareProxy.extractClientIp(headers, fallbackIp: '127.0.0.1'),
        '203.0.113.42',
      );
    });

    test('counts unique users, enforces maxConnectedUsers (429), and kicks/blocks IP (403)', () async {
      // Echo upstream server simulating local Xray WebSocket server
      final upstream = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final upstreamSockets = <Socket>[];
      upstream.listen((sock) {
        upstreamSockets.add(sock);
        sock.listen(
          (data) {
            if (utf8.decode(data, allowMalformed: true).startsWith('GET ')) {
              sock.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n');
            }
          },
          onError: (_) {},
        );
      });

      final proxy = RemoteShareProxy(
        targetPort: upstream.port,
        maxConnectedUsers: 1,
      );
      final proxyPort = await proxy.start();

      Future<Socket> openWsWithIp(String cfIp) async {
        final s = await Socket.connect(InternetAddress.loopbackIPv4, proxyPort);
        s.write(
          'GET /ws HTTP/1.1\r\n'
          'Host: test.trycloudflare.com\r\n'
          'Upgrade: websocket\r\n'
          'Connection: Upgrade\r\n'
          'CF-Connecting-IP: $cfIp\r\n\r\n',
        );
        await s.flush();
        return s;
      }

      try {
        // Two concurrent connections from the SAME IP -> still 1 unique user!
        final c1a = await openWsWithIp('198.51.100.10');
        final c1b = await openWsWithIp('198.51.100.10');
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(proxy.uniqueClientCount, 1);

        // Second distinct IP exceeds maxConnectedUsers=1 -> receives HTTP 429
        final c2 = await openWsWithIp('198.51.100.20');
        final c2Resp = await c2.cast<List<int>>().transform(utf8.decoder).join().timeout(const Duration(seconds: 2));
        expect(c2Resp, contains('429 Too Many Requests'));
        expect(proxy.uniqueClientCount, 1);

        // Kick first IP -> immediately drops count to 0 and blocks reconnect with HTTP 403
        proxy.kickIp('198.51.100.10', block: true);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(proxy.uniqueClientCount, 0);

        final c1Retry = await openWsWithIp('198.51.100.10');
        final c1RetryResp = await c1Retry.cast<List<int>>().transform(utf8.decoder).join().timeout(const Duration(seconds: 2));
        expect(c1RetryResp, contains('403 Forbidden'));

        c1a.destroy();
        c1b.destroy();
        c2.destroy();
        c1Retry.destroy();
      } finally {
        await proxy.stop();
        for (final s in upstreamSockets) {
          s.destroy();
        }
        await upstream.close();
      }
    });
  });
}
