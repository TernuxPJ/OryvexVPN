import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oryvex_shared/src/core/remote_share_crypto.dart';
import 'package:oryvex_shared/src/core/remote_share_proxy.dart';
import 'package:oryvex_shared/src/core/remote_share_settings.dart';
import 'package:oryvex_shared/src/core/remote_share_xray_config.dart';

Future<int> _pickFreePort() async {
  final srv = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = srv.port;
  await srv.close();
  return port;
}

Future<void> _waitForPort(int port, {Duration timeout = const Duration(seconds: 8)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    try {
      final s = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(milliseconds: 250),
      );
      s.destroy();
      return;
    } catch (_) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }
  throw TimeoutException('Port 127.0.0.1:$port did not become ready within ${timeout.inSeconds}s');
}

/// Minimal local HTTP CONNECT + plain HTTP upstream proxy used in CI to simulate
/// the Host's active VPN local proxy without external dependencies.
class _MockActiveVpnHttpProxy {
  HttpServer? _server;
  int get port => _server!.port;

  Future<int> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_handle);
    return _server!.port;
  }

  Future<void> _handle(HttpRequest req) async {
    if (req.method.toUpperCase() == 'CONNECT') {
      final rawTarget = req.uri.host.isNotEmpty
          ? '${req.uri.host}:${req.uri.hasPort ? req.uri.port : 443}'
          : (req.headers.host != null && req.headers.host!.isNotEmpty
              ? req.headers.host!
              : req.uri.path);
      final parts = rawTarget.split(':');
      final host = parts[0];
      final targetPort = parts.length > 1 ? int.tryParse(parts[1]) ?? 443 : 443;
      try {
        final remote = await Socket.connect(host, targetPort, timeout: const Duration(seconds: 6));
        final client = await req.response.detachSocket(writeHeaders: false);
        client.write('HTTP/1.1 200 Connection Established\r\n\r\n');
        await client.flush();
        client.listen(remote.add, onDone: remote.destroy, onError: (_) => remote.destroy());
        remote.listen(client.add, onDone: client.destroy, onError: (_) => client.destroy());
      } catch (_) {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
      }
      return;
    }
    // Plain HTTP request (e.g. generate_204 health check)
    req.response.statusCode = HttpStatus.noContent;
    await req.response.close();
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}

void main() {
  final xrayBin = Platform.environment['ORYVEX_E2E_XRAY']?.trim() ?? '';
  final cfBin = Platform.environment['ORYVEX_E2E_CLOUDFLARED']?.trim() ?? '';

  group('Remote Share End-to-End Verification', () {
    test('invite crypto round-trip + Host/Guest config invariants hold', () {
      final uuid = RemoteShareCrypto.generateUuidV4();
      final path = RemoteShareCrypto.generateRandomPath();
      final payload = RemoteShareInvitePayload(
        subdomain: 'ci-health-check-tunnel',
        uuid: uuid,
        path: path,
      );
      final code = RemoteShareCrypto.encodeInvite(payload);
      expect(code.startsWith('RS-'), isTrue);
      final decoded = RemoteShareCrypto.decodeInvite(code);
      expect(decoded.subdomain, payload.subdomain);
      expect(decoded.uuid, uuid);
      expect(decoded.path, path);

      final hostCfg = RemoteShareXrayConfig.buildHostConfig(
        xrayPort: 19001,
        uuid: uuid,
        wsPath: path,
        activeVpnPort: 10808,
        activeVpnType: ActiveVpnProxyType.http,
        settings: RemoteShareSettings.defaults().host,
      );
      final guestCfg = RemoteShareXrayConfig.buildGuestConfig(
        invite: decoded,
        localMixedPort: 19002,
        settings: RemoteShareSettings.defaults().guest,
      );
      expect((hostCfg['inbounds'] as List).first['protocol'], 'vless');
      expect((guestCfg['inbounds'] as List).first['protocol'], 'http');
    });

    test(
      'live Xray Host & Guest configs pass `xray run -test` and bind real ports (zero exit 23)',
      () async {
        final tmpDir = await Directory.systemTemp.createTemp('ox_rs_e2e_');
        final upstream = _MockActiveVpnHttpProxy();
        Process? hostProc;
        Process? guestProc;
        RemoteShareProxy? proxy;
        try {
          final upstreamPort = await upstream.start();
          final hostXrayPort = await _pickFreePort();
          final guestHttpPort = await _pickFreePort();
          final uuid = RemoteShareCrypto.generateUuidV4();
          final wsPath = RemoteShareCrypto.generateRandomPath();
          final defaults = RemoteShareSettings.defaults();

          final hostCfg = RemoteShareXrayConfig.buildHostConfig(
            xrayPort: hostXrayPort,
            uuid: uuid,
            wsPath: wsPath,
            activeVpnPort: upstreamPort,
            activeVpnType: ActiveVpnProxyType.http,
            settings: defaults.host,
          );
          final hostCfgFile = File('${tmpDir.path}${Platform.pathSeparator}host.json');
          await hostCfgFile.writeAsString(jsonEncode(hostCfg), flush: true);

          final invite = RemoteShareInvitePayload(
            subdomain: 'ci-smoke-test',
            uuid: uuid,
            path: wsPath,
          );
          final guestCfgDirect = RemoteShareXrayConfig.buildGuestConfig(
            invite: invite,
            localMixedPort: guestHttpPort,
            settings: defaults.guest,
          );
          final guestDirectFile = File('${tmpDir.path}${Platform.pathSeparator}guest_direct.json');
          await guestDirectFile.writeAsString(jsonEncode(guestCfgDirect), flush: true);

          final guestCfgClean = RemoteShareXrayConfig.buildGuestConfig(
            invite: invite,
            localMixedPort: guestHttpPort,
            settings: defaults.guest,
            cleanIp: '104.16.132.229',
            cleanPort: 443,
          );
          final guestCleanFile = File('${tmpDir.path}${Platform.pathSeparator}guest_clean.json');
          await guestCleanFile.writeAsString(jsonEncode(guestCfgClean), flush: true);

          // 1. Validate all 3 configs with real `xray run -test` (catches exit 23 immediately)
          for (final entry in <(String, File)>[
            ('Host', hostCfgFile),
            ('Guest Direct', guestDirectFile),
            ('Guest Clean IP', guestCleanFile),
          ]) {
            final res = await Process.run(xrayBin, <String>['run', '-test', '-c', entry.$2.path]);
            expect(
              res.exitCode,
              0,
              reason: '${entry.$1} Xray config rejected (exit ${res.exitCode}): ${res.stdout}\n${res.stderr}',
            );
          }

          // 2. Boot real Host Xray + Reverse Proxy + Guest Xray and verify ports bind
          hostProc = await Process.start(xrayBin, <String>['run', '-c', hostCfgFile.path]);
          await _waitForPort(hostXrayPort);

          proxy = RemoteShareProxy(targetPort: hostXrayPort, maxConnectedUsers: 5);
          final proxyPort = await proxy.start();
          await _waitForPort(proxyPort);

          guestProc = await Process.start(xrayBin, <String>['run', '-c', guestDirectFile.path]);
          await _waitForPort(guestHttpPort);
        } finally {
          hostProc?.kill(ProcessSignal.sigkill);
          guestProc?.kill(ProcessSignal.sigkill);
          await proxy?.stop();
          await upstream.stop();
          try {
            await tmpDir.delete(recursive: true);
          } catch (_) {}
        }
      },
      skip: xrayBin.isEmpty ? 'Set ORYVEX_E2E_XRAY to run live Xray E2E test' : false,
      timeout: const Timeout(Duration(seconds: 45)),
    );

    test(
      'live TryCloudflare tunnel opens and routes real Guest -> Host HTTP 204 end-to-end',
      () async {
        final tmpDir = await Directory.systemTemp.createTemp('ox_rs_cf_e2e_');
        final upstream = _MockActiveVpnHttpProxy();
        Process? hostProc;
        Process? cfProc;
        Process? guestProc;
        RemoteShareProxy? proxy;
        try {
          final upstreamPort = await upstream.start();
          final hostXrayPort = await _pickFreePort();
          final guestHttpPort = await _pickFreePort();
          final uuid = RemoteShareCrypto.generateUuidV4();
          final wsPath = RemoteShareCrypto.generateRandomPath();
          final defaults = RemoteShareSettings.defaults();

          // Start Host Xray
          final hostCfg = RemoteShareXrayConfig.buildHostConfig(
            xrayPort: hostXrayPort,
            uuid: uuid,
            wsPath: wsPath,
            activeVpnPort: upstreamPort,
            activeVpnType: ActiveVpnProxyType.http,
            settings: defaults.host,
          );
          final hostCfgFile = File('${tmpDir.path}${Platform.pathSeparator}host.json');
          await hostCfgFile.writeAsString(jsonEncode(hostCfg), flush: true);
          hostProc = await Process.start(xrayBin, <String>['run', '-c', hostCfgFile.path]);
          await _waitForPort(hostXrayPort);

          // Start Host Reverse Proxy
          proxy = RemoteShareProxy(targetPort: hostXrayPort, maxConnectedUsers: 5);
          final proxyPort = await proxy.start();

          // Launch real TryCloudflare tunnel (HTTP/2 for CI runner compatibility)
          cfProc = await Process.start(
            cfBin,
            <String>[
              'tunnel',
              '--url',
              'http://127.0.0.1:$proxyPort',
              '--no-autoupdate',
              '--protocol',
              'http2',
            ],
          );
          final subCompleter = Completer<String>();
          final urlRe = RegExp(r'https://([a-z0-9-]+)\.trycloudflare\.com', caseSensitive: false);
          void scan(String line) {
            if (subCompleter.isCompleted) return;
            final m = urlRe.firstMatch(line);
            if (m != null && m.group(1) != null) {
              subCompleter.complete(m.group(1)!);
            }
          }

          cfProc.stderr.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).listen(scan);
          cfProc.stdout.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).listen(scan);

          final subdomain = await subCompleter.future.timeout(const Duration(seconds: 30));
          expect(subdomain.isNotEmpty, isTrue);

          // Wait for TryCloudflare edge DNS propagation (up to 20s)
          final cfHost = '$subdomain.trycloudflare.com';
          for (var i = 0; i < 20; i++) {
            try {
              final addrs = await InternetAddress.lookup(cfHost);
              if (addrs.isNotEmpty) break;
            } catch (_) {}
            await Future<void>.delayed(const Duration(seconds: 1));
          }

          // Encode & decode real encrypted invite
          final inviteCode = RemoteShareCrypto.encodeInvite(
            RemoteShareInvitePayload(subdomain: subdomain, uuid: uuid, path: wsPath),
          );
          final decoded = RemoteShareCrypto.decodeInvite(inviteCode);

          // Start Guest Xray pointing at live TryCloudflare tunnel
          final guestCfg = RemoteShareXrayConfig.buildGuestConfig(
            invite: decoded,
            localMixedPort: guestHttpPort,
            settings: defaults.guest,
          );
          final guestCfgFile = File('${tmpDir.path}${Platform.pathSeparator}guest.json');
          await guestCfgFile.writeAsString(jsonEncode(guestCfg), flush: true);
          guestProc = await Process.start(xrayBin, <String>['run', '-c', guestCfgFile.path]);
          await _waitForPort(guestHttpPort);

          // Real end-to-end HTTP 204 request through Guest Xray -> TryCloudflare -> Host Proxy -> Host Xray -> Upstream
          var passed = false;
          final probeErrors = <String>[];
          for (var attempt = 1; attempt <= 4 && !passed; attempt++) {
            final client = HttpClient()
              ..connectionTimeout = const Duration(seconds: 10)
              ..findProxy = (_) => 'PROXY 127.0.0.1:$guestHttpPort';
            try {
              final req = await client
                  .getUrl(Uri.parse('http://connectivitycheck.gstatic.com/generate_204'))
                  .timeout(const Duration(seconds: 10));
              final res = await req.close().timeout(const Duration(seconds: 10));
              await res.drain<void>();
              if (res.statusCode == 204 || (res.statusCode >= 200 && res.statusCode < 400)) {
                passed = true;
              } else {
                probeErrors.add('attempt $attempt: HTTP ${res.statusCode}');
              }
            } catch (e) {
              probeErrors.add('attempt $attempt: $e');
              await Future<void>.delayed(const Duration(seconds: 2));
            } finally {
              client.close(force: true);
            }
          }
          expect(
            passed,
            isTrue,
            reason: 'End-to-end Guest -> TryCloudflare -> Host HTTP 204 failed: ${probeErrors.join('; ')}',
          );
        } finally {
          guestProc?.kill(ProcessSignal.sigkill);
          cfProc?.kill(ProcessSignal.sigkill);
          hostProc?.kill(ProcessSignal.sigkill);
          await proxy?.stop();
          await upstream.stop();
          try {
            await tmpDir.delete(recursive: true);
          } catch (_) {}
        }
      },
      skip: (xrayBin.isEmpty || cfBin.isEmpty)
          ? 'Set ORYVEX_E2E_XRAY and ORYVEX_E2E_CLOUDFLARED to run live TryCloudflare E2E test'
          : false,
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });
}
