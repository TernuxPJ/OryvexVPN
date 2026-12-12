import 'dart:async';
import 'dart:io';

import 'network_config_service.dart';

/// Fast, censorship-resilient internet connectivity check.
///
/// Races multiple independent probes in parallel and resolves `true` as soon as
/// ANY probe succeeds (never waiting for blocked/slow endpoints to time out).
/// Always bypasses any stale OS proxy (`DIRECT`) so leftover desktop proxy
/// settings never trigger a false "No internet connection" dialog.
///
/// Intentionally does NOT probe `oryvex.top/api/health` to keep Cloudflare
/// Workers request usage strictly within the free tier.
Future<bool> hasInternetAccess() async {
  final cfg = NetworkConfigService.current;
  final probes = <Future<bool>>[
    for (final uri in cfg.probeUrls)
      _httpProbe(uri, accept200: uri.host.contains('cloudflare')),
    for (final tcp in cfg.tcpProbes)
      _tcpProbe(tcp.$1, tcp.$2),
  ];

  final completer = Completer<bool>();
  var remaining = probes.length;

  for (final future in probes) {
    unawaited(
      future.then((ok) {
        if (ok && !completer.isCompleted) {
          completer.complete(true);
          return;
        }
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(false);
        }
      }).catchError((_) {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(false);
        }
      }),
    );
  }

  return completer.future.timeout(const Duration(seconds: 6), onTimeout: () => false);
}

Future<bool> _httpProbe(Uri uri, {required bool accept200}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 4)
    ..findProxy = (_) => 'DIRECT';
  try {
    final request = await client.getUrl(uri).timeout(const Duration(seconds: 4));
    request.followRedirects = false;
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final response = await request.close().timeout(const Duration(seconds: 4));
    await response.drain<void>().timeout(const Duration(seconds: 2));
    if (response.statusCode == HttpStatus.noContent) return true;
    if (accept200 && response.statusCode >= 200 && response.statusCode < 300) return true;
    return false;
  } on Object {
    return false;
  } finally {
    client.close(force: true);
  }
}

Future<bool> _tcpProbe(String ip, int port) async {
  Socket? sock;
  try {
    sock = await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
    return true;
  } on Object {
    return false;
  } finally {
    sock?.destroy();
  }
}
