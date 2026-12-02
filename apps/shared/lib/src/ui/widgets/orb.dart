import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Flagship Real Black & Electric Blue precision-engineered Connect dial:
/// - Idle (`CONNECT`): obsidian machined core, specular rim arc, dual electric-blue
///   telemetry brackets, and subtle breathing standby halo.
/// - Connecting (`SYNC · XX%`): counter-rotating electric-blue sweep arcs with bright
///   orbital telemetry nodes, progressive 60-tick illumination, and radar pulse ring.
/// - Connected (`PROTECTED`): full emerald perimeter lock, illuminated 60-tick dial,
///   and crisp shield emblem.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.size = 192,
    this.onTap,
  });

  final CoreState state;
  final double progress;
  final double size;
  final VoidCallback? onTap;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb> with TickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1350));
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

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
    final idle = widget.state == CoreState.stopped;
    if (busy) {
      if (!_spin.isAnimating) _spin.repeat();
      _breath.stop();
      _breath.reset();
    } else if (idle) {
      _spin.stop();
      _spin.reset();
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    } else {
      _spin.stop();
      _spin.reset();
      _breath.stop();
      _breath.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _breath.dispose();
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
    return 'CONNECTING · $pct%';
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final connected = widget.state == CoreState.connected;
    final busy = widget.state.busy || widget.state == CoreState.stopping;
    final s = widget.size;
    final innerSize = s * 0.71;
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
          scale: _pressed ? 0.94 : (_hovered ? 1.028 : 1.0),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: SizedBox(
            width: s,
            height: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[_spin, _breath]),
                  builder: (_, __) => CustomPaint(
                    size: Size(s, s),
                    painter: _ConnectDialPainter(
                      accent: accent,
                      connected: connected,
                      busy: busy,
                      hovered: _hovered,
                      progress: widget.progress.clamp(0.08, 1.0),
                      spin: _spin.value,
                      breath: Curves.easeInOutSine.transform(_breath.value),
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
                      center: const Alignment(0, -0.38),
                      radius: 0.94,
                      colors: connected
                          ? <Color>[
                              accent.withValues(alpha: 0.26),
                              const Color(0xFF05180E),
                              const Color(0xFF020705),
                            ]
                          : busy
                              ? const <Color>[
                                  Color(0xFF102A5C),
                                  Color(0xFF071329),
                                  Color(0xFF03070F),
                                ]
                              : (_hovered
                                  ? const <Color>[
                                      Color(0xFF122752),
                                      Color(0xFF081226),
                                      Color(0xFF03060D),
                                    ]
                                  : const <Color>[
                                      Color(0xFF0D1B38),
                                      Color(0xFF060C18),
                                      Color(0xFF020408),
                                    ]),
                    ),
                    border: Border.all(
                      color: connected
                          ? accent.withValues(alpha: 0.88)
                          : (busy
                              ? const Color(0xFF3B82F6)
                              : (_hovered
                                  ? const Color(0xFF3B82F6)
                                  : const Color(0xFF0A6CFF).withValues(alpha: 0.55))),
                      width: (connected || busy) ? 2.0 : 1.6,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: Listenable.merge(<Listenable>[_spin, _breath]),
                        builder: (_, child) {
                          final scale = busy
                              ? 0.94 + 0.07 * math.sin(_spin.value * math.pi * 2)
                              : (!connected ? 0.98 + 0.03 * _breath.value : 1.0);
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
                            size: s * 0.255,
                            color: connected
                                ? accent
                                : (busy
                                    ? const Color(0xFF60A5FA)
                                    : (_hovered
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFF3B82F6))),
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
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: connected
                                ? accent.withValues(alpha: 0.16)
                                : (busy
                                    ? const Color(0xFF0A6CFF).withValues(alpha: 0.22)
                                    : const Color(0xFF0A6CFF).withValues(alpha: _hovered ? 0.20 : 0.12)),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: connected
                                  ? accent.withValues(alpha: 0.48)
                                  : (busy
                                      ? const Color(0xFF60A5FA).withValues(alpha: 0.65)
                                      : const Color(0xFF0A6CFF).withValues(alpha: _hovered ? 0.65 : 0.38)),
                            ),
                          ),
                          child: Text(
                            caption,
                            style: Ox.code(
                              9.5,
                              weight: FontWeight.w700,
                              color: connected
                                  ? accent
                                  : (busy ? const Color(0xFFBFDBFE) : const Color(0xFFE0ECFF)),
                            ).copyWith(letterSpacing: 0.95),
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
    required this.breath,
  });

  final Color accent;
  final bool connected;
  final bool busy;
  final bool hovered;
  final double progress;
  final double spin;
  final double breath;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 3;
    final tickInner = outerR - 6.5;
    final arcR = outerR - 12.0;

    // 1. 60-tick machined perimeter dial with cardinal accent markers
    const totalTicks = 60;
    final litTicks = connected ? totalTicks : (busy ? (progress * totalTicks).round() : 0);
    for (var i = 0; i < totalTicks; i++) {
      final a = -math.pi / 2 + (i / totalTicks) * math.pi * 2;
      final isCardinal = i % 15 == 0;
      final isMajor = i % 5 == 0;
      final r1 = isCardinal ? tickInner - 3.0 : (isMajor ? tickInner - 1.8 : tickInner);
      final r2 = outerR;
      final lit = i < litTicks;

      final Color tickColor;
      if (lit) {
        tickColor = accent.withValues(alpha: isCardinal ? 1.0 : (isMajor ? 0.92 : 0.65));
      } else if (!connected && !busy && isCardinal) {
        tickColor = const Color(0xFF0A6CFF).withValues(alpha: 0.55 + 0.35 * breath);
      } else if (hovered) {
        tickColor = const Color(0xFF2563EB).withValues(alpha: isMajor ? 0.75 : 0.40);
      } else {
        tickColor = const Color(0xFF162544).withValues(alpha: isMajor ? 0.85 : 0.45);
      }

      final p = Paint()
        ..color = tickColor
        ..strokeWidth = isCardinal ? 2.0 : (isMajor ? 1.5 : 0.95)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(c.dx + math.cos(a) * r1, c.dy + math.sin(a) * r1),
        Offset(c.dx + math.cos(a) * r2, c.dy + math.sin(a) * r2),
        p,
      );
    }

    // 2. Crisp base track ring
    final trackPaint = Paint()
      ..color = const Color(0xFF13223F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(c, arcR, trackPaint);

    // 3. State-specific orbital telemetry rings
    final rect = Rect.fromCircle(center: c, radius: arcR);
    if (connected) {
      final okPaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8;
      canvas.drawCircle(c, arcR, okPaint);

      final innerEcho = Paint()
        ..color = accent.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawCircle(c, arcR - 5.2, innerEcho);
    } else if (busy) {
      // Expanding radar pulse ring
      final pulseR = (arcR - 14) + spin * 14;
      final pulsePaint = Paint()
        ..color = const Color(0xFF0A6CFF).withValues(alpha: (1.0 - spin) * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawCircle(c, pulseR, pulsePaint);

      // Primary clockwise electric-blue sweep arc
      final start1 = -math.pi / 2 + spin * math.pi * 2;
      final sweep1 = math.pi * 0.65 + progress * math.pi * 0.45;
      final arc1 = Paint()
        ..color = const Color(0xFF0A6CFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, start1, sweep1, false, arc1);

      // Bright leading orbital node on primary arc
      final tip1Angle = start1 + sweep1;
      final tip1 = Offset(c.dx + math.cos(tip1Angle) * arcR, c.dy + math.sin(tip1Angle) * arcR);
      canvas.drawCircle(tip1, 4.2, Paint()..color = const Color(0xFF60A5FA).withValues(alpha: 0.35));
      canvas.drawCircle(tip1, 2.5, Paint()..color = const Color(0xFFE0F2FE));

      // Counter-rotating secondary telemetry arc + node
      final innerArcR = arcR - 5.8;
      final innerRect = Rect.fromCircle(center: c, radius: innerArcR);
      final start2 = math.pi / 2 - spin * math.pi * 2 * 1.4;
      const sweep2 = math.pi * 0.48;
      final arc2 = Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.80)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(innerRect, start2, sweep2, false, arc2);

      final tip2Angle = start2;
      final tip2 = Offset(c.dx + math.cos(tip2Angle) * innerArcR, c.dy + math.sin(tip2Angle) * innerArcR);
      canvas.drawCircle(tip2, 2.0, Paint()..color = const Color(0xFF7DD3FC));
    } else {
      // Idle CONNECT state: sleek dual electric-blue precision brackets + breathing rim
      final bracketAlpha = hovered ? 0.95 : (0.50 + 0.38 * breath);
      final bracketPaint = Paint()
        ..color = const Color(0xFF0A6CFF).withValues(alpha: bracketAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = hovered ? 2.8 : 2.3
        ..strokeCap = StrokeCap.round;
      // Top-right & bottom-left symmetrical telemetry arcs
      canvas.drawArc(rect, -math.pi * 0.72, math.pi * 0.44, false, bracketPaint);
      canvas.drawArc(rect, math.pi * 0.28, math.pi * 0.44, false, bracketPaint);

      // Fine inner specular ring
      final innerSpecular = Paint()
        ..color = const Color(0xFF3B82F6).withValues(alpha: hovered ? 0.34 : 0.16 + 0.12 * breath)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1;
      canvas.drawCircle(c, arcR - 5.2, innerSpecular);
    }
  }

  @override
  bool shouldRepaint(_ConnectDialPainter old) =>
      old.accent != accent ||
      old.connected != connected ||
      old.busy != busy ||
      old.hovered != hovered ||
      old.progress != progress ||
      old.spin != spin ||
      old.breath != breath;
}
