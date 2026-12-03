import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Flagship Real Black & Electric Blue precision-engineered Connect dial:
/// - Idle (`CONNECT`): obsidian machined core, specular rim arc, dual electric-blue
///   telemetry brackets, and subtle breathing standby halo.
/// - Connecting: fluid electric-blue comet sweep with dual phase-offset energy waves,
///   dynamic tick charge illumination, and clean centered icon (no percentage pill).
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
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));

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
      if (!_pulse.isAnimating) _pulse.repeat();
      _breath.stop();
      _breath.reset();
    } else if (idle) {
      _spin.stop();
      _spin.reset();
      _pulse.stop();
      _pulse.reset();
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    } else {
      _spin.stop();
      _spin.reset();
      _pulse.stop();
      _pulse.reset();
      _breath.stop();
      _breath.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _pulse.dispose();
    _breath.dispose();
    super.dispose();
  }

  Color _accent() => switch (widget.state) {
        CoreState.connected => Ox.ok,
        CoreState.stopping => Ox.warn,
        _ => const Color(0xFF0A6CFF),
      };

  String? _caption() {
    if (widget.state == CoreState.connected) return 'PROTECTED';
    if (widget.state == CoreState.stopping) return 'STOPPING';
    if (widget.state == CoreState.stopped) return 'CONNECT';
    return null;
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
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: SizedBox(
            width: s,
            height: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: widget.progress.clamp(0.08, 1.0)),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  builder: (_, smoothProgress, __) => AnimatedBuilder(
                    animation: Listenable.merge(<Listenable>[_spin, _pulse, _breath]),
                    builder: (_, __) => CustomPaint(
                      size: Size(s, s),
                      painter: _ConnectDialPainter(
                        accent: accent,
                        connected: connected,
                        busy: busy,
                        hovered: _hovered,
                        progress: smoothProgress,
                        spin: _spin.value,
                        pulse: _pulse.value,
                        breath: Curves.easeInOutSine.transform(_breath.value),
                      ),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  width: innerSize,
                  height: innerSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.35),
                      radius: 0.96,
                      colors: connected
                          ? <Color>[
                              accent.withValues(alpha: 0.26),
                              const Color(0xFF05180E),
                              const Color(0xFF020705),
                            ]
                          : busy
                              ? const <Color>[
                                  Color(0xFF133370),
                                  Color(0xFF071632),
                                  Color(0xFF020712),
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
                              ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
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
                        animation: Listenable.merge(<Listenable>[_pulse, _breath]),
                        builder: (_, child) {
                          final wave = math.sin(_pulse.value * math.pi * 2);
                          final scale = busy
                              ? 0.96 + 0.055 * wave
                              : (!connected ? 0.98 + 0.03 * _breath.value : 1.0);
                          return Transform.scale(scale: scale, child: child);
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          reverseDuration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.84, end: 1.0).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Icon(
                            connected ? Icons.verified_user_rounded : Icons.power_settings_new_rounded,
                            key: ValueKey<bool>(connected),
                            size: caption == null ? s * 0.30 : s * 0.255,
                            color: connected
                                ? accent
                                : (busy
                                    ? const Color(0xFF93C5FD)
                                    : (_hovered
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFF3B82F6))),
                          ),
                        ),
                      ),
                      if (caption != null) ...[
                        const SizedBox(height: 8),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          reverseDuration: const Duration(milliseconds: 160),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: child,
                          ),
                          child: Container(
                            key: ValueKey<String>(caption),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: connected
                                  ? accent.withValues(alpha: 0.16)
                                  : const Color(0xFF0A6CFF).withValues(alpha: _hovered ? 0.20 : 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: connected
                                    ? accent.withValues(alpha: 0.48)
                                    : const Color(0xFF0A6CFF).withValues(alpha: _hovered ? 0.65 : 0.38),
                              ),
                            ),
                            child: Text(
                              caption,
                              style: Ox.code(
                                9.5,
                                weight: FontWeight.w700,
                                color: connected ? accent : const Color(0xFFE0ECFF),
                              ).copyWith(letterSpacing: 0.95),
                            ),
                          ),
                        ),
                      ],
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
    required this.pulse,
    required this.breath,
  });

  final Color accent;
  final bool connected;
  final bool busy;
  final bool hovered;
  final double progress;
  final double spin;
  final double pulse;
  final double breath;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 3;
    final tickInner = outerR - 6.5;
    final arcR = outerR - 12.0;

    // 1. 60-tick machined perimeter dial with fluid electric charge sweep when connecting
    const totalTicks = 60;
    final headAngle = -math.pi / 2 + spin * math.pi * 2;
    for (var i = 0; i < totalTicks; i++) {
      final a = -math.pi / 2 + (i / totalTicks) * math.pi * 2;
      final isCardinal = i % 15 == 0;
      final isMajor = i % 5 == 0;
      final r1 = isCardinal ? tickInner - 3.0 : (isMajor ? tickInner - 1.8 : tickInner);
      final r2 = outerR;

      final Color tickColor;
      if (connected) {
        tickColor = accent.withValues(alpha: isCardinal ? 1.0 : (isMajor ? 0.92 : 0.65));
      } else if (busy) {
        // Smooth electric wave traveling around the 60 ticks synced with the comet head
        var delta = (headAngle - a) % (math.pi * 2);
        if (delta < 0) delta += math.pi * 2;
        final proximity = delta < math.pi * 1.15
            ? math.pow(1.0 - (delta / (math.pi * 1.15)), 2.2).toDouble()
            : 0.0;
        final baseAlpha = isCardinal ? 0.36 : (isMajor ? 0.24 : 0.14);
        final alpha = (baseAlpha + proximity * 0.78).clamp(0.0, 1.0);
        tickColor = Color.lerp(
          const Color(0xFF0A6CFF),
          const Color(0xFF7DD3FC),
          proximity,
        )!
            .withValues(alpha: alpha);
      } else if (isCardinal) {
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
      // Dual phase-offset smooth electric pulse waves (zero loop snap)
      for (final offset in const <double>[0.0, 0.5]) {
        final phase = (pulse + offset) % 1.0;
        final eased = Curves.easeOutCubic.transform(phase);
        final waveAlpha = math.sin(phase * math.pi) * 0.30;
        final waveR = (arcR - 14.0) + eased * 16.0;
        canvas.drawCircle(
          c,
          waveR,
          Paint()
            ..color = const Color(0xFF38BDF8).withValues(alpha: waveAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }

      // Primary clockwise electric-blue gradient comet sweep
      const sweep1 = math.pi * 1.10;
      final start1 = headAngle - sweep1;
      final cometShader = SweepGradient(
        startAngle: 0.0,
        endAngle: sweep1,
        colors: const <Color>[
          Color(0x000A6CFF),
          Color(0x880A6CFF),
          Color(0xFF38BDF8),
          Color(0xFFE0F2FE),
        ],
        stops: const <double>[0.0, 0.42, 0.85, 1.0],
        transform: GradientRotation(start1),
      ).createShader(rect);

      canvas.drawArc(
        rect,
        start1,
        sweep1,
        false,
        Paint()
          ..shader = cometShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );

      // Luminous electric plasma node at comet head
      final tip1 = Offset(c.dx + math.cos(headAngle) * arcR, c.dy + math.sin(headAngle) * arcR);
      canvas.drawCircle(tip1, 6.5, Paint()..color = const Color(0xFF0A6CFF).withValues(alpha: 0.22));
      canvas.drawCircle(tip1, 4.0, Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.45));
      canvas.drawCircle(tip1, 2.3, Paint()..color = const Color(0xFFF0F9FF));

      // Counter-rotating silky secondary electric arc
      final innerArcR = arcR - 5.8;
      final innerRect = Rect.fromCircle(center: c, radius: innerArcR);
      const sweep2 = math.pi * 0.72;
      final tail2Angle = math.pi / 2 - spin * math.pi * 2;
      final innerShader = SweepGradient(
        startAngle: 0.0,
        endAngle: sweep2,
        colors: const <Color>[
          Color(0xFF7DD3FC),
          Color(0xAA0A6CFF),
          Color(0x000A6CFF),
        ],
        stops: const <double>[0.0, 0.45, 1.0],
        transform: GradientRotation(tail2Angle),
      ).createShader(innerRect);

      canvas.drawArc(
        innerRect,
        tail2Angle,
        sweep2,
        false,
        Paint()
          ..shader = innerShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );

      final tip2 = Offset(c.dx + math.cos(tail2Angle) * innerArcR, c.dy + math.sin(tail2Angle) * innerArcR);
      canvas.drawCircle(tip2, 3.2, Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.28));
      canvas.drawCircle(tip2, 1.7, Paint()..color = const Color(0xFFE0F2FE));
    } else {
      // Idle CONNECT state: sleek dual electric-blue precision brackets + breathing rim
      final bracketAlpha = hovered ? 0.95 : (0.50 + 0.38 * breath);
      final bracketPaint = Paint()
        ..color = const Color(0xFF0A6CFF).withValues(alpha: bracketAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = hovered ? 2.8 : 2.3
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, -math.pi * 0.72, math.pi * 0.44, false, bracketPaint);
      canvas.drawArc(rect, math.pi * 0.28, math.pi * 0.44, false, bracketPaint);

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
      old.pulse != pulse ||
      old.breath != breath;
}
