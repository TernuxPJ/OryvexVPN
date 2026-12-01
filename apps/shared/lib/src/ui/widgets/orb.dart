import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'motion.dart';

/// Creative, ring-free Hero Connect button: a sculpted obsidian kinetic core with
/// precision machined bevel, subtle internal energy pulse, crisp perimeter progress
/// arc while connecting, and an iconic state-reactive power emblem.
/// (Zero external orbital rings.)
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    required this.onTap,
    this.size = 240,
  });

  final CoreState state;

  /// 0..1: how far along the connection plan is.
  final double progress;
  final VoidCallback? onTap;
  final double size;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb> with TickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final AnimationController _breathe =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  late final AnimationController _on =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _hunt =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final AnimationController _prog =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 580));

  bool _reduce = false;
  bool _pressed = false;
  bool _hovered = false;
  double _progTarget = 0;

  static bool _isHunting(CoreState s) =>
      s == CoreState.starting || s == CoreState.connecting || s == CoreState.reconnecting;

  double _targetProgress() {
    final s = widget.state;
    if (s == CoreState.connected) return 1.0;
    if (s == CoreState.stopped || s == CoreState.stopping) return 0.0;
    return widget.progress.clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _on.value = widget.state == CoreState.connected ? 1 : 0;
    _hunt.value = _isHunting(widget.state) ? 1 : 0;
    _progTarget = _targetProgress();
    _prog.value = _progTarget;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = context.reduceMotion;
    _syncLoops();
  }

  @override
  void didUpdateWidget(covariant ConnectOrb old) {
    super.didUpdateWidget(old);
    final s = widget.state;
    if (s != old.state) {
      final nowOn = s == CoreState.connected;
      final wasOn = old.state == CoreState.connected;
      if (nowOn && !wasOn) {
        _on.animateTo(1, duration: _reduce ? Duration.zero : null, curve: Ox.easeOut);
        HapticFeedback.mediumImpact();
      } else if (!nowOn && wasOn) {
        _on.animateTo(0, duration: _reduce ? Duration.zero : const Duration(milliseconds: 420), curve: Ox.easeInOut);
      }
      final wasH = _isHunting(old.state);
      final isH = _isHunting(s);
      if (wasH != isH) {
        _hunt.animateTo(isH ? 1 : 0, duration: _reduce ? Duration.zero : null, curve: Ox.easeInOut);
      }
      _syncLoops();
    }
    final target = _targetProgress();
    if ((target - _progTarget).abs() > 0.001) {
      _progTarget = target;
      _prog.animateTo(target, duration: _reduce ? Duration.zero : null, curve: Ox.easeOut);
    }
  }

  void _syncLoops() {
    if (_reduce) {
      _spin.stop();
      _breathe.stop();
      return;
    }
    if (_isHunting(widget.state)) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
    }
    if (widget.state == CoreState.connected) {
      if (!_breathe.isAnimating) _breathe.repeat(reverse: true);
    } else {
      _breathe.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _breathe.dispose();
    _on.dispose();
    _hunt.dispose();
    _prog.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final dark = Ox.darkMode;
    final label = switch (s) {
      CoreState.connected => 'CONNECTED',
      CoreState.starting => 'STARTING',
      CoreState.connecting => 'CONNECTING',
      CoreState.reconnecting => 'RECONNECTING',
      CoreState.stopping => 'STOPPING',
      CoreState.stopped => 'TAP TO CONNECT',
    };

    return Semantics(
      button: true,
      label: label,
      child: MouseRegion(
        cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.94 : (_hovered ? 1.025 : 1.0),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: AnimatedBuilder(
                animation: Listenable.merge([_spin, _breathe, _on, _hunt, _prog]),
                builder: (context, _) {
                  final on = _on.value;
                  final hunt = _hunt.value;
                  final accent = Color.lerp(
                    hunt > 0.3 ? Ox.blue : (dark ? const Color(0xFF475569) : const Color(0xFF64748B)),
                    Ox.ok,
                    on,
                  )!;
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: Size.square(widget.size),
                        painter: _KineticPowerPainter(
                          spin: _spin.value,
                          breathe: _breathe.value,
                          on: on,
                          hunt: hunt,
                          progress: _prog.value,
                          dark: dark,
                          hovered: _hovered,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            s == CoreState.connected
                                ? Icons.verified_user_rounded
                                : Icons.power_settings_new_rounded,
                            size: widget.size * 0.24,
                            color: s == CoreState.connected
                                ? Ox.ok
                                : (hunt > 0.25 ? Ox.blue : (dark ? Colors.white : Ox.text)),
                          ),
                          SizedBox(height: widget.size * 0.045),
                          Text(
                            label,
                            style: Ox.body(
                              (widget.size * 0.048).clamp(10.0, 12.5),
                              weight: FontWeight.w700,
                              color: s == CoreState.connected
                                  ? Ox.ok
                                  : (hunt > 0.25 ? Ox.link : Ox.secondary),
                            ).copyWith(letterSpacing: 1.4),
                          ),
                          if (hunt > 0.25 && _prog.value > 0.02) ...[
                            const SizedBox(height: 3),
                            Text(
                              '${(_prog.value * 100).round()}%',
                              style: Ox.code(11, color: accent, weight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KineticPowerPainter extends CustomPainter {
  const _KineticPowerPainter({
    required this.spin,
    required this.breathe,
    required this.on,
    required this.hunt,
    required this.progress,
    required this.dark,
    required this.hovered,
  });

  final double spin;
  final double breathe;
  final double on;
  final double hunt;
  final double progress;
  final bool dark;
  final bool hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.44;
    final accent = Color.lerp(Ox.blue, Ox.ok, on)!;

    // 1. Sculpted outer machined housing (clean rounded-chamfer disc, zero orbital rings)
    final housingPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? [const Color(0xFF171E2E), const Color(0xFF0A0F1A)]
            : [const Color(0xFFFFFFFF), const Color(0xFFE8EEF8)],
      ).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, housingPaint);

    // 2. Crisp precision rim border
    final rimColor = on > 0.5
        ? Ox.ok.withValues(alpha: 0.55 + breathe * 0.25)
        : (hunt > 0.25
            ? Ox.blue.withValues(alpha: 0.45)
            : (hovered
                ? (dark ? const Color(0xFF3B82F6) : const Color(0xFF2563EB))
                : (dark ? const Color(0xFF26324A) : const Color(0xFFCBD5E1))));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = rimColor,
    );

    // 3. Recessed tactile inner core plate
    final innerR = r * 0.80;
    final corePaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.25, -0.30),
        radius: 1.05,
        colors: on > 0.5
            ? (dark
                ? [const Color(0xFF0F2B24), const Color(0xFF071316)]
                : [const Color(0xFFECFDF5), const Color(0xFFD1FAE5)])
            : (dark
                ? [const Color(0xFF111827), const Color(0xFF060911)]
                : [const Color(0xFFF8FAFC), const Color(0xFFE2E8F0)]),
      ).createShader(Rect.fromCircle(center: c, radius: innerR));
    canvas.drawCircle(c, innerR, corePaint);

    // 4. Precision geometric dial ticks inside the bezel (24 crisp ticks)
    final tickPaint = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 24; i++) {
      final a = (i / 24) * math.pi * 2 - math.pi / 2;
      final isMajor = i % 6 == 0;
      final p0 = Offset(c.dx + math.cos(a) * (r * 0.855), c.dy + math.sin(a) * (r * 0.855));
      final p1 = Offset(
        c.dx + math.cos(a) * (r * (isMajor ? 0.935 : 0.905)),
        c.dy + math.sin(a) * (r * (isMajor ? 0.935 : 0.905)),
      );
      final lit = on > 0.5 || (hunt > 0.25 && (i / 24) <= progress);
      tickPaint.color = lit
          ? accent.withValues(alpha: isMajor ? 0.92 : 0.55)
          : (dark ? Colors.white.withValues(alpha: isMajor ? 0.22 : 0.10) : Colors.black.withValues(alpha: isMajor ? 0.20 : 0.08));
      canvas.drawLine(p0, p1, tickPaint);
    }

    // 5. Crisp perimeter progress sweep while connecting/reconnecting
    if (hunt > 0.05) {
      final sweepR = r * 0.99;
      final arcRect = Rect.fromCircle(center: c, radius: sweepR);
      final sweepLen = (progress.clamp(0.12, 0.96)) * math.pi * 2;
      final startAngle = -math.pi / 2 + spin * math.pi * 2 * 0.35;
      canvas.drawArc(
        arcRect,
        startAngle,
        sweepLen,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..color = Ox.blue.withValues(alpha: hunt),
      );
    }

    // 6. Subtle inner hairline ring
    canvas.drawCircle(
      c,
      innerR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = on > 0.5
            ? Ox.ok.withValues(alpha: 0.40)
            : (dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08)),
    );
  }

  @override
  bool shouldRepaint(_KineticPowerPainter old) =>
      old.spin != spin ||
      old.breathe != breathe ||
      old.on != on ||
      old.hunt != hunt ||
      old.progress != progress ||
      old.dark != dark ||
      old.hovered != hovered;
}
