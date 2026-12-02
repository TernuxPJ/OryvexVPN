import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';

/// Proton-style live Ping telemetry card for ALL connections (Auto, WireGuard, MASQUE,
/// MASQUE², Gool, Bypass, Fox, Towix) with auto-testing, min/avg metrics, and spark bars.
class PingCard extends StatelessWidget {
  const PingCard({super.key, required this.controller});

  final CoreController controller;

  (String, Color) _quality(int? ms, bool connected) {
    if (!connected) return ('Disconnected', Ox.tertiary);
    if (ms == null) return ('Measuring…', Ox.cosmicViolet);
    if (ms < 95) return ('Excellent', Ox.ok);
    if (ms < 190) return ('Good', Ox.link);
    if (ms < 360) return ('Fair', Ox.warn);
    return ('High Latency', Ox.danger);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final connected = c.state == CoreState.connected;
    final ms = c.pingMs;
    final (qLabel, qColor) = _quality(ms, connected);
    final routeName = Choices.protocols[c.activeProtocol ?? c.settings.protocol] ?? 'Auto';
    final samples = c.pingSamples;
    int? minMs;
    int? avgMs;
    if (samples.isNotEmpty) {
      var lo = samples.first;
      var sum = 0;
      for (final s in samples) {
        if (s < lo) lo = s;
        sum += s;
      }
      minMs = lo;
      avgMs = (sum / samples.length).round();
    }

    return OxTile(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (connected ? qColor : Ox.secondary).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: (connected ? qColor : Ox.hairline).withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(Icons.speed_rounded, size: 18, color: connected ? qColor : Ox.secondary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Latency', style: Ox.headline(19, weight: FontWeight.w600)),
                    Text('Route · $routeName', style: Ox.body(12, color: Ox.tertiary)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: qColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: qColor.withValues(alpha: 0.40)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: qColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text(qLabel, style: Ox.body(11.5, weight: FontWeight.w600, color: qColor)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedSwitcher(
                duration: Ox.fast,
                child: Text(
                  connected ? (ms != null ? '$ms' : '…') : '—',
                  key: ValueKey('ping_${connected}_$ms'),
                  style: Ox.code(36, weight: FontWeight.w700, color: connected ? qColor : Ox.tertiary, height: 1.0),
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  connected && ms != null ? 'ms' : (connected ? 'testing' : 'offline'),
                  style: Ox.body(13, color: Ox.secondary),
                ),
              ),
              const Spacer(),
              Pressable(
                onTap: connected && !c.pingBusy ? c.measurePing : null,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                  decoration: BoxDecoration(
                    color: connected ? Ox.cosmicViolet.withValues(alpha: 0.16) : Ox.field,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: connected ? Ox.cosmicViolet.withValues(alpha: 0.45) : Ox.hairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.pingBusy)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Ox.cosmicViolet),
                        )
                      else
                        Icon(Icons.refresh_rounded, size: 15, color: connected ? Ox.link : Ox.tertiary),
                      const SizedBox(width: 6),
                      Text(
                        c.pingBusy ? 'Testing…' : 'Test Ping',
                        style: Ox.body(12.5, weight: FontWeight.w600, color: connected ? Ox.text : Ox.tertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              if (minMs != null && avgMs != null)
                Text(
                  'Min ${minMs}ms  ·  Avg ${avgMs}ms',
                  style: Ox.code(11.5, color: Ox.secondary),
                )
              else
                Text(
                  connected ? 'Auto-testing every 12s' : 'Connect to measure live latency',
                  style: Ox.body(12, color: Ox.tertiary),
                ),
              const Spacer(),
              if (samples.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final sample in samples)
                      AnimatedContainer(
                        duration: Ox.fast,
                        curve: Ox.easeOut,
                        width: 7,
                        height: (sample / 380.0).clamp(0.20, 1.0) * 22,
                        margin: const EdgeInsets.only(left: 3.5),
                        decoration: BoxDecoration(
                          color: _quality(sample, true).$2.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(3.5),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
