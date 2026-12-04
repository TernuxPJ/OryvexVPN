import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Next-generation OryvexVPN Magnetic Navy Sapphire Connect Button:
/// - Precision 32-tick perimeter dial that fills with luminous cyan/sapphire as connection progresses
///   and locks into solid emerald when connected.
/// - Dual counter-rotating orbital comet arcs while establishing a route.
/// - Deep midnight-navy glassmorphic medallion with top specular bevel, tactile magnetic press depth,
///   and a crisp centered power/shield glyph.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.size = 198,
    this.onTap,
  });

  final CoreState state;
  final double progress;
  final double size;
  final VoidCallback? onTap;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  late final Listenable _painterTick = Listenable.merge(<Listenable>[_spin, _pulse, _breath]);
  bool _pressed = false;
  bool _hovered = false;
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncAnim();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (_appVisible != visible) {
      _appVisible = visible;
      _syncAnim();
    }
  }

  @override
  void didUpdateWidget(ConnectOrb old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _syncAnim();
  }

  void _syncAnim() {
    if (!_appVisible) {
      _spin.stop();
      _pulse.stop();
      _breath.stop();
      return;
    }
    final busy = widget.state.busy || widget.state == CoreState.stopping;
    if (busy) {
      if (!_spin.isAnimating) _spin.repeat();
      if (!_pulse.isAnimating) _pulse.repeat();
      _breath.stop();
      _breath.reset();
    } else {
      _spin.stop();
      _spin.reset();
      _pulse.stop();
      _pulse.reset();
      _breath.stop();
      _breath.value = 0.0;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _spin.dispose();
    _pulse.dispose();
    _breath.dispose();
    super.dispose();
  }

  Color _accent() => switch (widget.state) {
        CoreState.connected => const Color(0xFF22C55E),
        CoreState.stopping => const Color(0xFFF59E0B),
        _ => const Color(0xFF3B82F6),
      };

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final connected = widget.state == CoreState.connected;
    final stopping = widget.state == CoreState.stopping;
    final busy = widget.state.busy || stopping;
    final s = widget.size;
    final coreSize = s * 0.64;

    return RepaintBoundary(
      child: MouseRegion(
        cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
          onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.94 : (_hovered ? 1.03 : 1.0),
            duration: _pressed ? const Duration(milliseconds: 85) : const Duration(milliseconds: 180),
            curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
            child: SizedBox(
              width: s,
              height: s,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      size: Size(s, s),
                      painter: _NavyCoreDialPainter(
                        repaint: _painterTick,
                        accent: accent,
                        connected: connected,
                        stopping: stopping,
                        busy: busy,
                        hovered: _hovered,
                        progress: widget.progress.clamp(0.0, 1.0),
                        spinAnim: _spin,
                        pulseAnim: _pulse,
                        breathAnim: _breath,
                      ),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    width: coreSize,
                    height: coreSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: connected
                            ? const <Color>[Color(0xFF103828), Color(0xFF0A241B), Color(0xFF071712)]
                            : stopping
                                ? const <Color>[Color(0xFF33220A), Color(0xFF1F1507), Color(0xFF120C04)]
                                : busy
                                    ? const <Color>[Color(0xFF1A3A78), Color(0xFF0F234A), Color(0xFF09152E)]
                                    : (_hovered
                                        ? const <Color>[Color(0xFF1B366B), Color(0xFF102247), Color(0xFF0A1630)]
                                        : const <Color>[Color(0xFF142A54), Color(0xFF0D1B38), Color(0xFF081226)]),
                      ),
                      border: Border.all(
                        color: connected
                            ? const Color(0xFF4ADE80).withValues(alpha: 0.92)
                            : stopping
                                ? const Color(0xFFFBBF24).withValues(alpha: 0.85)
                                : (busy
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.90)
                                    : (_hovered
                                        ? const Color(0xFF60A5FA)
                                        : const Color(0xFF3B82F6).withValues(alpha: 0.65))),
                        width: (connected || busy) ? 2.4 : 1.9,
                      ),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Subtle top specular highlight bevel
                        Positioned(
                          top: 4,
                          child: Container(
                            width: coreSize * 0.62,
                            height: coreSize * 0.28,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(coreSize),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  Colors.white.withValues(alpha: 0.16),
                                  Colors.white.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 280),
                          switchInCurve: Curves.easeOutQuart,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.84, end: 1.0).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Column(
                            key: ValueKey<String>('${widget.state.name}-${connected ? 1 : 0}'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                connected
                                    ? Icons.verified_user_rounded
                                    : (stopping ? Icons.power_off_rounded : Icons.power_settings_new_rounded),
                                size: coreSize * 0.42,
                                color: connected
                                    ? const Color(0xFF4ADE80)
                                    : (stopping
                                        ? const Color(0xFFFBBF24)
                                        : (busy ? const Color(0xFF7DD3FC) : const Color(0xFFE0F2FE))),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                connected
                                    ? 'ON'
                                    : (stopping
                                        ? 'STOP'
                                        : (busy && widget.progress > 0.02
                                            ? '${(widget.progress * 100).round().clamp(1, 99)}%'
                                            : (busy ? 'WAIT' : 'CONNECT'))),
                                style: Ox.code(
                                  10.5,
                                  weight: FontWeight.w700,
                                  color: connected
                                      ? const Color(0xFF4ADE80)
                                      : (stopping
                                          ? const Color(0xFFFBBF24)
                                          : (busy ? const Color(0xFF7DD3FC) : const Color(0xFF93C5FD))),
                                ),
                              ),
                            ],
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
      ),
    );
  }
}

class _NavyCoreDialPainter extends CustomPainter {
  _NavyCoreDialPainter({
    required super.repaint,
    required this.accent,
    required this.connected,
    required this.stopping,
    required this.busy,
    required this.hovered,
    required this.progress,
    required this.spinAnim,
    required this.pulseAnim,
    required this.breathAnim,
  });

  final Color accent;
  final bool connected;
  final bool stopping;
  final bool busy;
  final bool hovered;
  final double progress;
  final Animation<double> spinAnim;
  final Animation<double> pulseAnim;
  final Animation<double> breathAnim;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // 1. Soft radial navy-sapphire ambient bloom
    final breath = 0.5 + 0.5 * math.sin(breathAnim.value * math.pi);
    final bloomAlpha = connected ? 0.22 : (busy ? 0.26 : (hovered ? 0.20 : 0.10 + 0.06 * breath));
    final bloomPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          accent.withValues(alpha: bloomAlpha),
          accent.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, bloomPaint);

    // 2. Outward pulse wave when connecting
    if (busy) {
      final t = pulseAnim.value;
      final waveRadius = radius * (0.64 + 0.34 * t);
      final waveAlpha = (1.0 - t) * 0.42;
      canvas.drawCircle(
        center,
        waveRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF38BDF8).withValues(alpha: waveAlpha),
      );
    }

    // 3. Precision 32-tick outer dial
    const tickCount = 32;
    final outerR = radius * 0.91;
    final innerR = radius * 0.84;
    final activeTicks = connected
        ? tickCount
        : (busy ? (progress * tickCount).round().clamp(2, tickCount) : 0);

    for (var i = 0; i < tickCount; i++) {
      final angle = -math.pi / 2 + (i * 2 * math.pi / tickCount);
      final p1 = Offset(center.dx + math.cos(angle) * innerR, center.dy + math.sin(angle) * innerR);
      final p2 = Offset(center.dx + math.cos(angle) * outerR, center.dy + math.sin(angle) * outerR);
      final isLit = i < activeTicks;
      final tickColor = isLit
          ? (connected ? const Color(0xFF4ADE80) : const Color(0xFF38BDF8))
          : (hovered ? const Color(0xFF3B82F6).withValues(alpha: 0.42) : const Color(0xFF1E3563).withValues(alpha: 0.72));
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = tickColor
          ..strokeWidth = isLit ? 2.4 : 1.5
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4. Dual counter-rotating orbital comet arcs while connecting/stopping
    if (busy) {
      final arcRect = Rect.fromCircle(center: center, radius: radius * 0.76);
      final start1 = spinAnim.value * 2 * math.pi - math.pi / 2;
      final paint1 = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: start1,
          endAngle: start1 + math.pi * 1.15,
          colors: <Color>[
            accent.withValues(alpha: 0.0),
            const Color(0xFF38BDF8).withValues(alpha: 0.95),
          ],
          transform: GradientRotation(start1),
        ).createShader(arcRect);
      canvas.drawArc(arcRect, start1, math.pi * 0.85, false, paint1);

      final innerArcRect = Rect.fromCircle(center: center, radius: radius * 0.71);
      final start2 = -spinAnim.value * 2 * math.pi + math.pi / 4;
      canvas.drawArc(
        innerArcRect,
        start2,
        math.pi * 0.55,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFF60A5FA).withValues(alpha: 0.55),
      );
    } else if (connected) {
      // Crisp solid emerald perimeter lock ring
      canvas.drawCircle(
        center,
        radius * 0.76,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = const Color(0xFF4ADE80).withValues(alpha: 0.65),
      );
    } else {
      // Calm hairline navy sapphire ring
      canvas.drawCircle(
        center,
        radius * 0.76,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF3B82F6).withValues(alpha: hovered ? 0.55 : 0.28 + 0.14 * breath),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _NavyCoreDialPainter old) =>
      old.accent != accent ||
      old.connected != connected ||
      old.stopping != stopping ||
      old.busy != busy ||
      old.hovered != hovered ||
      old.progress != progress;
}
