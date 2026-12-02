import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'section.dart';

/// Modern flat-matte live Latency / Ping telemetry card with signal bars,
/// compact Test Ping button, Min/Avg/Jitter metrics, and sparkline history.
class PingCard extends StatelessWidget {
  const PingCard({super.key, required this.controller});

  final CoreController controller;

  (String, Color, int) _quality(int? ms, bool connected) {
    if (!connected) return ('Disconnected', Ox.tertiary, 0);
    if (ms == null) return ('Measuring…', Ox.blue, 2);
    if (ms < 95) return ('Excellent', Ox.ok, 4);
    if (ms < 190) return ('Good', Ox.link, 3);
    if (ms < 360) return ('Fair', Ox.warn, 2);
    return ('High', Ox.danger, 1);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final connected = c.state == CoreState.connected;
    final testing = c.pingBusy;
    final ms = c.pingMs;
    final (qLabel, qColor, bars) = _quality(ms, connected);
    final routeName = Choices.protocols[c.activeProtocol ?? c.settings.protocol] ?? 'Auto';
    final samples = c.pingSamples;
    final dark = Ox.darkMode;

    int? minMs;
    int? avgMs;
    int? jitterMs;
    if (samples.isNotEmpty) {
      var lo = samples.first;
      var hi = samples.first;
      var sum = 0;
      for (final s in samples) {
        if (s < lo) lo = s;
        if (s > hi) hi = s;
        sum += s;
      }
      minMs = lo;
      avgMs = (sum / samples.length).round();
      if (samples.length >= 2) jitterMs = ((hi - lo) / 2).round();
    }

    return OxTile(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top header row
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: (connected ? qColor : Ox.secondary).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: (connected ? qColor : Ox.hairline).withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(Icons.speed_rounded, size: 18, color: connected ? qColor : Ox.secondary),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Latency', style: Ox.headline(18.5, weight: FontWeight.w600)),
                    const SizedBox(height: 1),
                    Text('Route · $routeName', style: Ox.body(12, color: Ox.tertiary)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: connected
                      ? qColor.withValues(alpha: 0.14)
                      : (dark ? const Color(0xFF161D2C) : const Color(0xFFF1F5F9)),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: connected ? qColor.withValues(alpha: 0.42) : Ox.hairline,
                  ),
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
          // Main metric + signal bars + Test Ping action
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF0C101B) : const Color(0xFFF5F7FB),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: Ox.hairline),
            ),
            child: Row(
              children: [
                _SignalBars(activeBars: bars, color: qColor),
                const SizedBox(width: 14),
                Expanded(
                  child: connected
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              ms != null ? '$ms' : '…',
                              style: Ox.headline(26, weight: FontWeight.w700, color: ms != null ? qColor : Ox.text),
                            ),
                            if (ms != null) ...[
                              const SizedBox(width: 4),
                              Text('ms', style: Ox.code(12.5, color: Ox.secondary)),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Offline', style: Ox.body(14.5, weight: FontWeight.w600, color: Ox.secondary)),
                            Text(
                              'Connect to measure live tunnel ping',
                              style: Ox.body(11.5, color: Ox.tertiary),
                            ),
                          ],
                        ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: (!connected || testing) ? null : c.measurePing,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(
                      color: connected ? Ox.blue.withValues(alpha: testing ? 0.55 : 1.0) : Ox.field,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: connected ? Ox.blue : Ox.hairline,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (testing)
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        else
                          Icon(
                            Icons.refresh_rounded,
                            size: 14,
                            color: connected ? Colors.white : Ox.tertiary,
                          ),
                        const SizedBox(width: 6),
                        Text(
                          testing ? 'Testing…' : 'Test Ping',
                          style: Ox.body(
                            12,
                            weight: FontWeight.w600,
                            color: connected ? Colors.white : Ox.tertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (connected && samples.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (minMs != null) _metricPill('Min', '$minMs ms'),
                if (avgMs != null) ...[
                  const SizedBox(width: 8),
                  _metricPill('Avg', '$avgMs ms'),
                ],
                if (jitterMs != null) ...[
                  const SizedBox(width: 8),
                  _metricPill('Jitter', '±$jitterMs ms'),
                ],
                const Spacer(),
                _MiniSparkBars(samples: samples, color: qColor),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _metricPill(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Ox.field,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: Ox.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$label ', style: Ox.body(10.5, color: Ox.tertiary)),
            Text(value, style: Ox.code(10.5, weight: FontWeight.w600, color: Ox.text)),
          ],
        ),
      );
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.activeBars, required this.color});

  final int activeBars;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const heights = <double>[7, 11, 16, 21];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 4,
            height: heights[i],
            margin: EdgeInsets.only(right: i < 3 ? 3 : 0),
            decoration: BoxDecoration(
              color: i < activeBars ? color : Ox.hairline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}

class _MiniSparkBars extends StatelessWidget {
  const _MiniSparkBars({required this.samples, required this.color});

  final List<int> samples;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final recent = samples.length > 10 ? samples.sublist(samples.length - 10) : samples;
    var maxVal = 100;
    for (final s in recent) {
      if (s > maxVal) maxVal = s;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < recent.length; i++)
          Container(
            width: 4,
            height: (4 + (recent[i] / maxVal) * 18).clamp(4.0, 22.0),
            margin: EdgeInsets.only(left: i > 0 ? 2.5 : 0),
            decoration: BoxDecoration(
              color: color.withValues(alpha: i == recent.length - 1 ? 0.95 : 0.45),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    );
  }
}
