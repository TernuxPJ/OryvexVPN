import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'section.dart';

/// Modern flat-matte live Latency / Ping telemetry card with signal bars,
/// compact Test Ping button, Min/Avg/Jitter metrics, and sparkline history.
class PingCard extends StatelessWidget {
  const PingCard({super.key, required this.controller, this.compact = false});

  final CoreController controller;
  final bool compact;

  (String, Color, int) _quality(int? ms, bool connected) {
    if (!connected) return ('Disconnected', Ox.tertiary, 0);
    if (ms == null) return ('Measuring…', Ox.blue, 2);
    if (ms <= 260) return ('Excellent', Ox.ok, 4);
    if (ms <= 520) return ('Good', Ox.ok, 3);
    if (ms <= 900) return ('Fair', Ox.warn, 2);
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

    if (compact) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF0B1120) : Ox.tile,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: connected ? qColor.withValues(alpha: 0.26) : Ox.hairline,
            width: 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.speed_rounded, size: 15, color: connected ? qColor : Ox.secondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Latency',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.text),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: connected
                        ? qColor.withValues(alpha: 0.14)
                        : (dark ? const Color(0xFF131A29) : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: connected ? qColor.withValues(alpha: 0.4) : Ox.hairline,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(color: qColor, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 4),
                      Text(qLabel, style: Ox.body(10, weight: FontWeight.w600, color: qColor)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF0C1220) : const Color(0xFFF5F7FB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Ox.hairline),
              ),
              child: Row(
                children: [
                  _SignalBars(activeBars: bars, color: qColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: connected
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  ms != null ? '$ms' : '…',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Ox.headline(
                                    18,
                                    weight: FontWeight.w700,
                                    color: ms != null ? qColor : Ox.text,
                                  ),
                                ),
                              ),
                              if (ms != null) ...[
                                const SizedBox(width: 3),
                                Text('ms', style: Ox.code(10.5, color: Ox.secondary)),
                              ],
                            ],
                          )
                        : Text(
                            'Offline',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary),
                          ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: (!connected || testing) ? null : c.measurePing,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: connected ? Ox.blue.withValues(alpha: testing ? 0.55 : 1.0) : Ox.field,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: connected ? Ox.blue : Ox.hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (testing)
                            const SizedBox(
                              width: 10,
                              height: 10,
                              child: CircularProgressIndicator(strokeWidth: 1.8, color: Colors.white),
                            )
                          else
                            Icon(
                              Icons.refresh_rounded,
                              size: 12,
                              color: connected ? Colors.white : Ox.tertiary,
                            ),
                          const SizedBox(width: 4),
                          Text(
                            testing ? '...' : 'Ping',
                            style: Ox.body(
                              11,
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
              const SizedBox(height: 10),
              _metricKpiStrip(minMs: minMs, avgMs: avgMs, jitterMs: jitterMs, accent: qColor, compactStrip: true),
            ],
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < 380;
        return OxTile(
          padding: EdgeInsets.all(narrow ? 15 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top header row
              Row(
                children: [
                  Container(
                    width: narrow ? 32 : 36,
                    height: narrow ? 32 : 36,
                    decoration: BoxDecoration(
                      color: (connected ? qColor : Ox.secondary).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: (connected ? qColor : Ox.hairline).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(Icons.speed_rounded, size: narrow ? 16 : 18, color: connected ? qColor : Ox.secondary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Latency', style: Ox.headline(narrow ? 16.5 : 18.5, weight: FontWeight.w600)),
                        const SizedBox(height: 1),
                        Text(
                          'Route · $routeName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Ox.body(12, color: Ox.tertiary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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
                        const SizedBox(width: 5),
                        Text(qLabel, style: Ox.body(11, weight: FontWeight.w600, color: qColor)),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: narrow ? 12 : 16),
              // Main metric + signal bars + Test Ping action
              Container(
                padding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 14, vertical: narrow ? 11 : 13),
                decoration: BoxDecoration(
                  color: dark ? const Color(0xFF0C101B) : const Color(0xFFF5F7FB),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Ox.hairline),
                ),
                child: Row(
                  children: [
                    _SignalBars(activeBars: bars, color: qColor),
                    SizedBox(width: narrow ? 10 : 14),
                    Expanded(
                      child: connected
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Flexible(
                                  child: Text(
                                    ms != null ? '$ms' : '…',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Ox.headline(
                                      narrow ? 22 : 26,
                                      weight: FontWeight.w700,
                                      color: ms != null ? qColor : Ox.text,
                                    ),
                                  ),
                                ),
                                if (ms != null) ...[
                                  const SizedBox(width: 4),
                                  Text('ms', style: Ox.code(12, color: Ox.secondary)),
                                ],
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Offline', style: Ox.body(14, weight: FontWeight.w600, color: Ox.secondary)),
                                Text(
                                  'Connect to measure tunnel ping',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Ox.body(11.5, color: Ox.tertiary),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: (!connected || testing) ? null : c.measurePing,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: EdgeInsets.symmetric(horizontal: narrow ? 11 : 13, vertical: 8),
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
                            const SizedBox(width: 5),
                            Text(
                              testing ? 'Testing…' : (narrow ? 'Ping' : 'Test Ping'),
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
                _metricKpiStrip(minMs: minMs, avgMs: avgMs, jitterMs: jitterMs, accent: qColor, compactStrip: false),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('Latency history', style: Ox.body(11, color: Ox.tertiary)),
                    const Spacer(),
                    _MiniSparkBars(samples: samples, color: qColor),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _metricKpiStrip({
    required int? minMs,
    required int? avgMs,
    required int? jitterMs,
    required Color accent,
    required bool compactStrip,
  }) {
    Widget cell(String label, String value, {bool highlight = false}) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: compactStrip ? 8 : 10, vertical: compactStrip ? 6 : 8),
            decoration: BoxDecoration(
              color: highlight ? accent.withValues(alpha: 0.08) : Ox.field,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: highlight ? accent.withValues(alpha: 0.38) : Ox.hairline,
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(compactStrip ? 9.5 : 10, weight: FontWeight.w600, color: Ox.tertiary),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: Ox.code(
                      compactStrip ? 11.5 : 12.5,
                      weight: FontWeight.w700,
                      color: highlight ? accent : Ox.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Row(
      children: [
        cell('MIN', minMs != null ? '$minMs ms' : '--'),
        SizedBox(width: compactStrip ? 6 : 8),
        cell('AVG', avgMs != null ? '$avgMs ms' : '--', highlight: true),
        SizedBox(width: compactStrip ? 6 : 8),
        cell('JITTER', jitterMs != null ? '±$jitterMs ms' : '--'),
      ],
    );
  }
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
