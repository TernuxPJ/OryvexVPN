import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Flagship Real Black & Blue precision-engineered Connect button with 60-tick telemetry dial,
/// dual counter-rotating connecting arcs, machined metallic bezel, and smooth IN/OUT state transitions.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.size = 188,
    this.onTap,
  });

  final CoreState state;
  final double progress;
  final double size;
  final VoidCallback? onTap;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  bool _pressed = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _syncAnim();
  }

  @override
  void didUpdateWidget(ConnectOrb old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _syncAnim();
  }

  void _syncAnim() {
    final busy = widget.state.busy || widget.state == CoreState.stopping;
    if (busy) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
      _spin.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Color _accent() => switch (widget.state) {
        CoreState.connected => Ox.ok,
        CoreState.stopping => Ox.warn,
        _ => const Color(0xFF0A6CFF),
      };

  String _caption() {
    if (widget.state == CoreState.connected) return 'PROTECTED';
    if (widget.state == CoreState.stopping) return 'STOPPING';
    if (widget.state == CoreState.stopped) return 'CONNECT';
    final pct = (widget.progress.clamp(0.05, 0.99) * 100).round();
    return 'SYNC · $pct%';
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final connected = widget.state == CoreState.connected;
    final busy = widget.state.busy || widget.state == CoreState.stopping;
    final s = widget.size;
    final innerSize = s * 0.72;
    final caption = _caption();

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : (_hovered ? 1.025 : 1.0),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: SizedBox(
            width: s,
            height: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _spin,
                  builder: (_, __) => CustomPaint(
                    size: Size(s, s),
                    painter: _ConnectDialPainter(
                      accent: accent,
                      connected: connected,
                      busy: busy,
                      hovered: _hovered,
                      progress: widget.progress.clamp(0.08, 1.0),
                      spin: _spin.value,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  width: innerSize,
                  height: innerSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.35),
                      radius: 0.92,
                      colors: connected
                          ? <Color>[
                              accent.withValues(alpha: 0.24),
                              const Color(0xFF06160E),
                              const Color(0xFF030806),
                            ]
                          : busy
                              ? const <Color>[
                                  Color(0xFF0D234A),
                                  Color(0xFF071124),
                                  Color(0xFF040810),
                                ]
                              : (_hovered
                                  ? const <Color>[
                                      Color(0xFF10203F),
                                      Color(0xFF081020),
                                      Color(0xFF04070D),
                                    ]
                                  : const <Color>[
                                      Color(0xFF0B1426),
                                      Color(0xFF060A13),
                                      Color(0xFF03050A),
                                    ]),
                    ),
                    border: Border.all(
                      color: connected
                          ? accent.withValues(alpha: 0.85)
                          : (busy
                              ? const Color(0xFF3B82F6)
                              : (_hovered ? const Color(0xFF2563EB) : const Color(0xFF1B2B4B))),
                      width: (connected || busy) ? 2.0 : 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _spin,
                        builder: (_, child) {
                          final scale = busy ? 0.94 + 0.07 * math.sin(_spin.value * math.pi * 2) : 1.0;
                          return Transform.scale(scale: scale, child: child);
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          reverseDuration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Icon(
                            connected ? Icons.verified_user_rounded : Icons.power_settings_new_rounded,
                            key: ValueKey<CoreState>(widget.state),
                            size: s * 0.25,
                            color: connected
                                ? accent
                                : (busy ? const Color(0xFF60A5FA) : const Color(0xFFF4F6FA)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        reverseDuration: const Duration(milliseconds: 160),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeOutCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(begin: const Offset(0, 0.22), end: Offset.zero).animate(anim),
                            child: child,
                          ),
                        ),
                        child: Container(
                          key: ValueKey<String>(caption),
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: connected
                                ? accent.withValues(alpha: 0.16)
                                : (busy
                                    ? const Color(0xFF0A6CFF).withValues(alpha: 0.18)
                                    : const Color(0xFF0D1628)),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: connected
                                  ? accent.withValues(alpha: 0.45)
                                  : (busy ? const Color(0xFF3B82F6).withValues(alpha: 0.50) : const Color(0xFF1A2945)),
                            ),
                          ),
                          child: Text(
                            caption,
                            style: Ox.code(
                              9.8,
                              weight: FontWeight.w700,
                              color: connected
                                  ? accent
                                  : (busy ? const Color(0xFF93C5FD) : Ox.secondary),
                            ).copyWith(letterSpacing: 0.9),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectDialPainter extends CustomPainter {
  const _ConnectDialPainter({
    required this.accent,
    required this.connected,
    required this.busy,
    required this.hovered,
    required this.progress,
    required this.spin,
  });

  final Color accent;
  final bool connected;
  final bool busy;
  final bool hovered;
  final double progress;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 3;
    final tickInner = outerR - 6.5;
    final arcR = outerR - 11.5;

    // 1. 60-tick machined perimeter dial
    const totalTicks = 60;
    final litTicks = connected ? totalTicks : (busy ? (progress * totalTicks).round() : 0);
    for (var i = 0; i < totalTicks; i++) {
      final a = -math.pi / 2 + (i / totalTicks) * math.pi * 2;
      final isMajor = i % 5 == 0;
      final r1 = isMajor ? tickInner - 2.0 : tickInner;
      final r2 = outerR;
      final lit = i < litTicks;
      final p = Paint()
        ..color = lit
            ? accent.withValues(alpha: isMajor ? 0.95 : 0.70)
            : (hovered
                ? const Color(0xFF1F3560).withValues(alpha: isMajor ? 0.9 : 0.55)
                : const Color(0xFF14213B).withValues(alpha: isMajor ? 0.85 : 0.45))
        ..strokeWidth = isMajor ? 1.7 : 1.0
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(c.dx + math.cos(a) * r1, c.dy + math.sin(a) * r1),
        Offset(c.dx + math.cos(a) * r2, c.dy + math.sin(a) * r2),
        p,
      );
    }

    // 2. Crisp base track ring
    final trackPaint = Paint()
      ..color = const Color(0xFF13203A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4;
    canvas.drawCircle(c, arcR, trackPaint);

    // 3. Connected solid ring OR dual counter-rotating connecting arcs + orbital dot
    if (connected) {
      final okPaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8;
      canvas.drawCircle(c, arcR, okPaint);
    } else if (busy) {
      final rect = Rect.fromCircle(center: c, radius: arcR);
      final start1 = -math.pi / 2 + spin * math.pi * 2;
      final sweep1 = math.pi * 0.68 + progress * math.pi * 0.42;
      final arc1 = Paint()
        ..color = const Color(0xFF0A6CFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, start1, sweep1, false, arc1);

      final innerRect = Rect.fromCircle(center: c, radius: arcR - 5.5);
      final start2 = math.pi / 2 - spin * math.pi * 2 * 1.35;
      final arc2 = Paint()
        ..color = const Color(0xFF60A5FA).withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(innerRect, start2, math.pi * 0.52, false, arc2);

      // Leading orbital telemetry dot
      final headAngle = start1 + sweep1;
      final headPos = Offset(c.dx + math.cos(headAngle) * arcR, c.dy + math.sin(headAngle) * arcR);
      canvas.drawCircle(headPos, 3.2, Paint()..color = const Color(0xFF93C5FD));
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectDialPainter old) =>
      old.accent != accent ||
      old.connected != connected ||
      old.busy != busy ||
      old.hovered != hovered ||
      old.progress != progress ||
      old.spin != spin;
}
