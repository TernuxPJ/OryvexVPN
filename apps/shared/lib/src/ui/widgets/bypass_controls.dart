import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'ox_toast.dart';
import 'section.dart';

class _ProbeTarget {
  const _ProbeTarget(this.name, this.host);
  final String name;
  final String host;
}

const List<_ProbeTarget> _kBypassTargets = <_ProbeTarget>[
  _ProbeTarget('YouTube', 'www.youtube.com'),
  _ProbeTarget('Instagram', 'www.instagram.com'),
  _ProbeTarget('Discord', 'discord.com'),
  _ProbeTarget('GitHub', 'github.com'),
  _ProbeTarget('ChatGPT', 'chatgpt.com'),
];

enum _ProbeState { idle, testing, ok, ipBlocked }

class _ProbeResult {
  const _ProbeResult({
    this.state = _ProbeState.idle,
    this.latencyMs,
    this.badge,
  });

  final _ProbeState state;
  final int? latencyMs;
  final String? badge;
}

/// Interactive controls, live anti-poisoning telemetry, and Quick Bypass Tester
/// shown on the Connect screen when the Bypass connection route is selected.
class BypassControls extends StatefulWidget {
  const BypassControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<BypassControls> createState() => _BypassControlsState();
}

class _BypassControlsState extends State<BypassControls> {
  final Map<String, _ProbeResult> _results = <String, _ProbeResult>{};
  bool _testing = false;

  Future<void> _runQuickTest() async {
    final c = widget.controller;
    if (c.state != CoreState.connected || !c.settings.bypassOnly) {
      OxToast.show(context, 'Connect Bypass first to run the live tester.');
      return;
    }
    if (_testing) return;
    final port = c.settings.socksPort;
    final profileLabel = Choices.bypassProfiles[c.settings.bypassProfile] ?? 'Balanced';

    setState(() {
      _testing = true;
      for (final t in _kBypassTargets) {
        _results[t.host] = const _ProbeResult(state: _ProbeState.testing);
      }
    });

    await Future.wait<void>(
      _kBypassTargets.map((target) async {
        final res = await _probeThroughSocks5(
          proxyPort: port,
          host: target.host,
          profileBadge: profileLabel,
        );
        if (!mounted) return;
        setState(() {
          _results[target.host] = res;
        });
      }),
    );

    if (mounted) {
      setState(() => _testing = false);
    }
  }

  static List<int> _buildTlsClientHello(String host) {
    final sni = utf8.encode(host);
    final sniListLen = 3 + sni.length;
    final sniExtLen = 2 + sniListLen;
    final extBlock = <int>[
      // Extension: server_name (0x0000)
      0x00, 0x00,
      (sniExtLen >> 8) & 0xff, sniExtLen & 0xff,
      (sniListLen >> 8) & 0xff, sniListLen & 0xff,
      0x00, // host_name
      (sni.length >> 8) & 0xff, sni.length & 0xff,
      ...sni,
      // Extension: supported_versions (TLS 1.3 + 1.2)
      0x00, 0x2b, 0x00, 0x05, 0x04, 0x03, 0x04, 0x03, 0x03,
      // Extension: signature_algorithms
      0x00, 0x0d, 0x00, 0x06, 0x00, 0x04, 0x04, 0x03, 0x08, 0x04,
      // Extension: supported_groups (x25519, secp256r1)
      0x00, 0x0a, 0x00, 0x06, 0x00, 0x04, 0x00, 0x1d, 0x00, 0x17,
    ];
    final body = <int>[
      0x03, 0x03, // ClientVersion TLS 1.2
      ...List<int>.filled(32, 0x42), // 32-byte Random
      0x00, // SessionID len = 0
      0x00, 0x06, // CipherSuites len = 6
      0x13, 0x01, // TLS_AES_128_GCM_SHA256
      0x13, 0x02, // TLS_AES_256_GCM_SHA384
      0xc0, 0x2f, // TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256
      0x01, 0x00, // Compression methods: null
      (extBlock.length >> 8) & 0xff, extBlock.length & 0xff,
      ...extBlock,
    ];
    final hsLen = body.length;
    final recLen = 4 + hsLen;
    return <int>[
      0x16, 0x03, 0x01,
      (recLen >> 8) & 0xff, recLen & 0xff,
      0x01, // HandshakeType: ClientHello
      (hsLen >> 16) & 0xff, (hsLen >> 8) & 0xff, hsLen & 0xff,
      ...body,
    ];
  }

  static Future<_ProbeResult> _probeThroughSocks5({
    required int proxyPort,
    required String host,
    required String profileBadge,
  }) async {
    final sw = Stopwatch()..start();
    Socket? raw;
    _SocketReader? reader;
    try {
      raw = await Socket.connect(
        InternetAddress.loopbackIPv4,
        proxyPort,
        timeout: const Duration(seconds: 4),
      );
      reader = _SocketReader(raw);

      // SOCKS5 greeting: version 5, 1 method, no-auth (0x00)
      raw.add(const <int>[0x05, 0x01, 0x00]);
      await raw.flush();
      final greet = await reader.readExact(2, const Duration(seconds: 4));
      if (greet == null || greet[0] != 0x05 || greet[1] != 0x00) {
        return const _ProbeResult(state: _ProbeState.ipBlocked);
      }

      // SOCKS5 CONNECT to host:443 (ATYP=0x03 domain)
      final hostBytes = utf8.encode(host);
      raw.add(<int>[
        0x05, 0x01, 0x00, 0x03,
        hostBytes.length,
        ...hostBytes,
        0x01, 0xBB, // port 443
      ]);
      await raw.flush();

      final head = await reader.readExact(4, const Duration(seconds: 5));
      if (head == null || head[0] != 0x05 || head[1] != 0x00) {
        return const _ProbeResult(state: _ProbeState.ipBlocked);
      }
      final atyp = head[3];
      int skip = 0;
      if (atyp == 0x01) {
        skip = 4 + 2;
      } else if (atyp == 0x04) {
        skip = 16 + 2;
      } else if (atyp == 0x03) {
        final lenBuf = await reader.readExact(1, const Duration(seconds: 3));
        if (lenBuf == null) return const _ProbeResult(state: _ProbeState.ipBlocked);
        skip = lenBuf[0] + 2;
      }
      if (skip > 0) {
        final tail = await reader.readExact(skip, const Duration(seconds: 3));
        if (tail == null) return const _ProbeResult(state: _ProbeState.ipBlocked);
      }

      // Send a minimal TLS ClientHello with SNI so oryvex-bypass exercises its
      // real DPI desync path and wait for a TLS ServerHello record (0x16 0x03).
      raw.add(_buildTlsClientHello(host));
      await raw.flush();
      final tlsHead = await reader.readExact(2, const Duration(seconds: 6));
      if (tlsHead == null || tlsHead[0] != 0x16 || tlsHead[1] != 0x03) {
        return const _ProbeResult(state: _ProbeState.ipBlocked);
      }

      sw.stop();
      return _ProbeResult(
        state: _ProbeState.ok,
        latencyMs: sw.elapsedMilliseconds,
        badge: profileBadge,
      );
    } catch (_) {
      return const _ProbeResult(state: _ProbeState.ipBlocked);
    } finally {
      try {
        await reader?.detach();
      } catch (_) {}
      try {
        raw?.destroy();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final connected = c.state == CoreState.connected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bypass profile', style: Ox.body(15, weight: FontWeight.w500)),
        const SizedBox(height: 10),
        Segmented(
          options: Choices.bypassProfiles,
          value: s.bypassProfile,
          onChanged: (v) => c.updateSettings((x) => x.bypassProfile = v),
        ),
        const SizedBox(height: 8),
        Text(
          Choices.bypassProfileHints[s.bypassProfile] ?? '',
          style: Ox.body(12.5, color: Ox.secondary),
        ),
        const SizedBox(height: 16),
        Text('QUIC / UDP handling', style: Ox.body(15, weight: FontWeight.w500)),
        const SizedBox(height: 10),
        Segmented(
          options: Choices.bypassQuicModes,
          value: s.bypassQuicMode,
          onChanged: (v) => c.updateSettings((x) {
            x.bypassQuicMode = v;
            x.bypassDropQuic = v == 'drop';
          }),
        ),
        const SizedBox(height: 8),
        Text(
          Choices.bypassQuicModeHints[s.bypassQuicMode] ?? '',
          style: Ox.body(12.5, color: Ox.secondary),
        ),
        const SizedBox(height: 16),
        // Live Anti-Poisoning & Strategy Cache Telemetry Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Ox.tileHi,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Ox.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.shield_outlined, size: 16, color: Ox.link),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bypass telemetry',
                      style: Ox.body(13.5, weight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await c.resetBypassCache();
                      if (context.mounted) {
                        OxToast.show(context, 'Learned strategy cache cleared.');
                      }
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Reset cache',
                      style: Ox.body(12, color: Ox.link, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  _StatChip(
                    label: 'Poisoned DNS blocked',
                    value: '${c.bypassPoisonedBlocked}',
                    accent: c.bypassPoisonedBlocked > 0 ? Ox.ok : Ox.secondary,
                  ),
                  _StatChip(
                    label: 'Cached strategies',
                    value: '${c.bypassCachedStrategies}',
                    accent: Ox.link,
                  ),
                  if (c.bypassDohMs > 0)
                    _StatChip(
                      label: 'DoH race',
                      value: '${c.bypassDohMs} ms',
                      accent: Ox.ok,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Quick Bypass Tester
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Ox.tileHi,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Ox.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.speed_rounded, size: 16, color: Ox.link),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Quick Bypass Tester',
                      style: Ox.body(13.5, weight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  FilledButton(
                    onPressed: _testing ? null : _runQuickTest,
                    style: FilledButton.styleFrom(
                      backgroundColor: connected ? Ox.blue : Ox.tileTop,
                      foregroundColor: connected ? Ox.onAccent : Ox.secondary,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(
                      _testing ? 'Testing…' : 'Test 5 Sites',
                      style: Ox.body(
                        12.5,
                        weight: FontWeight.w600,
                        color: connected ? Ox.onAccent : Ox.secondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                connected
                    ? 'Probes YouTube, Instagram, Discord, GitHub & ChatGPT through your local Bypass proxy.'
                    : 'Connect Bypass to verify which sites open directly vs. need a full Tunnel.',
                style: Ox.body(12, color: Ox.secondary),
              ),
              if (_results.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final target in _kBypassTargets)
                  _ProbeRow(
                    name: target.name,
                    result: _results[target.host] ?? const _ProbeResult(),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: Ox.body(12, color: Ox.secondary),
          ),
          Text(
            value,
            style: TextStyle(
              fontFamily: Ox.mono,
              fontFamilyFallback: Ox.monoFallback,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProbeRow extends StatelessWidget {
  const _ProbeRow({required this.name, required this.result});

  final String name;
  final _ProbeResult result;

  @override
  Widget build(BuildContext context) {
    final (String label, Color color) = switch (result.state) {
      _ProbeState.idle => ('—', Ox.secondary),
      _ProbeState.testing => ('Testing…', Ox.link),
      _ProbeState.ok => (
        result.latencyMs != null ? '${result.latencyMs} ms' : 'OK',
        Ox.ok,
      ),
      _ProbeState.ipBlocked => ('IP-Blocked — Use Tunnel', Ox.warn),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: Ox.body(13, weight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (result.state == _ProbeState.ok && result.badge != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: Ox.blueWash,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                result.badge!,
                style: Ox.body(11, color: Ox.link, weight: FontWeight.w600),
              ),
            ),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: result.state == _ProbeState.ok ? Ox.mono : Ox.sans,
                fontFamilyFallback: Ox.fallback,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Minimal buffered byte reader for the SOCKS5 handshake before TLS upgrade.
class _SocketReader {
  _SocketReader(Socket socket) {
    _sub = socket.listen(
      (chunk) {
        _buf.addAll(chunk);
        _notify();
      },
      onError: (_) {
        _closed = true;
        _notify();
      },
      onDone: () {
        _closed = true;
        _notify();
      },
      cancelOnError: true,
    );
  }

  late final StreamSubscription<List<int>> _sub;
  final List<int> _buf = <int>[];
  bool _closed = false;
  Completer<void>? _waiter;

  void _notify() {
    final w = _waiter;
    if (w != null && !w.isCompleted) {
      _waiter = null;
      w.complete();
    }
  }

  Future<List<int>?> readExact(int count, Duration timeout) async {
    final deadline = DateTime.now().add(timeout);
    while (_buf.length < count) {
      if (_closed) return null;
      final remaining = deadline.difference(DateTime.now());
      if (remaining.isNegative) return null;
      _waiter = Completer<void>();
      try {
        await _waiter!.future.timeout(remaining);
      } on TimeoutException {
        return null;
      }
    }
    final out = _buf.sublist(0, count);
    _buf.removeRange(0, count);
    return out;
  }

  Future<void> detach() async {
    await _sub.cancel();
  }
}
