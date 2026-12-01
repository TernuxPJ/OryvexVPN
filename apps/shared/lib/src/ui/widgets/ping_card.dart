import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'section.dart';

/// Dedicated live Ping section for ALL connections (Auto, WireGuard, MASQUE,
/// MASQUE², Gool, Bypass, Fox, Towix) with one-tap re-test & signal quality badge.
class PingCard extends StatelessWidget {
  const PingCard({super.key, required this.controller});

  final CoreController controller;

  (String, Color) _quality(int? ms, bool connected) {
    if (!connected) return ('Disconnected', Ox.tertiary);
    if (ms == null) return ('Measuring…', Ox.blue);
    if (ms < 95) return ('Excellent', Ox.ok);
    if (ms < 190) return ('Good', Ox.blue);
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

    return OxTile(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, size: 20, color: connected ? qColor : Ox.secondary),
              const SizedBox(width: 9),
              Expanded(
                child: Text('Ping', style: Ox.headline(20, weight: FontWeight.w600)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: qColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: qColor.withValues(alpha: 0.42)),
                ),
                child: Text(qLabel, style: Ox.body(11.5, weight: FontWeight.w600, color: qColor)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                connected ? (ms != null ? '$ms' : '…') : '—',
                style: Ox.code(34, weight: FontWeight.w700, color: connected ? qColor : Ox.tertiary),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  connected && ms != null ? 'ms' : (connected ? 'testing' : 'connect to measure'),
                  style: Ox.body(13, color: Ox.secondary),
                ),
              ),
              const Spacer(),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: connected && !c.pingBusy ? c.measurePing : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Ox.field,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: connected ? Ox.blue.withValues(alpha: 0.45) : Ox.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.pingBusy)
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Ox.blue),
                        )
                      else
                        Icon(Icons.refresh_rounded, size: 15, color: connected ? Ox.link : Ox.tertiary),
                      const SizedBox(width: 6),
                      Text(
                        c.pingBusy ? 'Testing…' : 'Test Ping',
                        style: Ox.body(12.5, weight: FontWeight.w600, color: connected ? Ox.link : Ox.tertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text('Active: $routeName', style: Ox.body(12, color: Ox.tertiary)),
              const Spacer(),
              if (c.pingSamples.isNotEmpty)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final sample in c.pingSamples)
                      Container(
                        width: 6,
                        height: (sample / 400.0).clamp(0.18, 1.0) * 20,
                        margin: const EdgeInsets.only(left: 3),
                        decoration: BoxDecoration(
                          color: _quality(sample, true).$2.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(3),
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
