import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Modern Obsidian-Sapphire tactile Connect button:
/// - Clean machined double bezel (zero cluttered tick marks or glossy blobs).
/// - Smooth live sweep progress arc with leading comet dot while connecting.
/// - Zero idle 60fps repaint loop (tickers only run during connecting/stopping).
/// - Instant tactile press feedback with HitTestBehavior.opaque.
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

class _ConnectOrbState extends State<ConnectOrb> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _sweep =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1850));

  bool _pressed = false;
  bool _hovered = false;
  bool _appVisible = true;

  bool get _isBusy => widget.state == CoreState.starting || widget.state == CoreState.connecting || widget.state == CoreState.reconnecting || widget.state == CoreState.stopping;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (visible == _appVisible) return;
    _appVisible = visible;
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant ConnectOrb old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _syncTicker();
  }

  void _syncTicker() {
    if (_appVisible && _isBusy) {
      if (!_sweep.isAnimating) _sweep.repeat();
    } else {
      if (_sweep.isAnimating) _sweep.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sweep.dispose();
    super.dispose();
  }

  String _statusLabel() {
    switch (widget.state) {
      case CoreState.connected:
        return 'CONNECTED';
      case CoreState.starting:
      case CoreState.connecting:
        final pct = (widget.progress.clamp(0.0, 1.0) * 100).round();
        return pct > 0 ? '$pct%' : 'CONNECTING';
      case CoreState.reconnecting:
        return 'RECONNECTING';
      case CoreState.stopping:
        return 'STOPPING';
      case CoreState.stopped:
        return 'CONNECT';
    }
  }

  Color _accentColor() {
    switch (widget.state) {
      case CoreState.connected:
        return const Color(0xFF34C759);
      case CoreState.starting:
      case CoreState.connecting:
      case CoreState.reconnecting:
        return const Color(0xFF3B82F6);
      case CoreState.stopping:
        return const Color(0xFFF59E0B);
      case CoreState.stopped:
        return const Color(0xFF2563EB);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final accent = _accentColor();
    final connected = widget.state == CoreState.connected;
    final busy = _isBusy;
    final scale = _pressed ? 0.94 : (_hovered && enabled ? 1.025 : 1.0);
    final label = _statusLabel();

    return Semantics(
      button: true,
      enabled: enabled,
      label: connected ? 'Disconnect VPN' : 'Connect VPN',
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTap: enabled
              ? () {
                  setState(() => _pressed = false);
                  widget.onTap?.call();
                }
              : null,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 95),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: widget.progress.clamp(0.0, 1.0)),
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                builder: (context, smoothProgress, _) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _sweep,
                          builder: (context, _) {
                            return CustomPaint(
                              size: Size.square(widget.size),
                              painter: _ModernOrbPainter(
                                state: widget.state,
                                progress: smoothProgress,
                                sweepPhase: _sweep.value,
                                accent: accent,
                                hovered: _hovered,
                              ),
                            );
                          },
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.85, end: 1.0).animate(anim),
                                child: child,
                              ),
                            ),
                            child: CustomPaint(
                              key: ValueKey<CoreState>(widget.state),
                              size: Size.square(widget.size * 0.23),
                              painter: _PowerGlyphPainter(
                                color: connected
                                    ? const Color(0xFF4ADE80)
                                    : (busy ? const Color(0xFF93C5FD) : const Color(0xFFEFF6FF)),
                              ),
                            ),
                          ),
                          SizedBox(height: widget.size * 0.055),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: connected || busy ? 0.16 : 0.10),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: accent.withValues(alpha: connected || busy ? 0.50 : 0.28),
                                width: 1.0,
                              ),
                            ),
                            child: Text(
                              label,
                              style: Ox.code(
                                11,
                                weight: FontWeight.w600,
                                color: connected
                                    ? const Color(0xFF86EFAC)
                                    : (busy ? const Color(0xFFBFDBFE) : const Color(0xFFCBD5E1)),
                                height: 1.15,
                              ).copyWith(letterSpacing: 1.1),
                            ),
                          ),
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

class _ModernOrbPainter extends CustomPainter {
  const _ModernOrbPainter({
    required this.state,
    required this.progress,
    required this.sweepPhase,
    required this.accent,
    required this.hovered,
  });

  final CoreState state;
  final double progress;
  final double sweepPhase;
  final Color accent;
  final bool hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 4;
    final ringR = outerR - 8;
    final coreR = ringR - 10;

    final connected = state == CoreState.connected;
    final busy = state == CoreState.starting || state == CoreState.connecting || state == CoreState.reconnecting || state == CoreState.stopping;

    // 1. Subtle outer ambient ring (no heavy blur)
    final outerBg = Paint()
      ..color = const Color(0xFF0A1224)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, outerR, outerBg);

    final outerBorder = Paint()
      ..color = accent.withValues(alpha: connected ? 0.42 : (hovered ? 0.36 : 0.20))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    canvas.drawCircle(center, outerR, outerBorder);

    // 2. Track groove for progress ring
    final trackPaint = Paint()
      ..color = const Color(0xFF162442)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    canvas.drawCircle(center, ringR, trackPaint);

    // 3. Active progress / status ring
    if (connected) {
      final fullRing = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4;
      canvas.drawCircle(center, ringR, fullRing);
    } else if (busy) {
      final rect = Rect.fromCircle(center: center, radius: ringR);
      final sweepAngle = progress > 0.04
          ? (math.pi * 2 * progress.clamp(0.08, 0.96))
          : (math.pi * 0.65);
      final startAngle = progress > 0.04
          ? (-math.pi / 2)
          : (-math.pi / 2 + sweepPhase * math.pi * 2);

      final arcPaint = Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.6
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);

      // Subtle orbiting highlight arc
      final orbitStart = -math.pi / 2 + sweepPhase * math.pi * 2;
      final orbitPaint = Paint()
        ..color = const Color(0xFF93C5FD).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, orbitStart, math.pi * 0.26, false, orbitPaint);

      // Leading tip dot
      final tipAngle = startAngle + sweepAngle;
      final tip = Offset(
        center.dx + ringR * math.cos(tipAngle),
        center.dy + ringR * math.sin(tipAngle),
      );
      canvas.drawCircle(tip, 3.2, Paint()..color = const Color(0xFFDBEAFE));
    }

    // 4. Inner brushed obsidian-sapphire core medallion
    final coreGradient = RadialGradient(
      center: const Alignment(-0.25, -0.35),
      radius: 1.05,
      colors: connected
          ? const <Color>[Color(0xFF0E3426), Color(0xFF071B14)]
          : (busy
              ? const <Color>[Color(0xFF1D4ED8), Color(0xFF0F2557)]
              : (hovered
                  ? const <Color>[Color(0xFF162C56), Color(0xFF0B162C)]
                  : const <Color>[Color(0xFF122344), Color(0xFF091224)])),
    );
    final coreRect = Rect.fromCircle(center: center, radius: coreR);
    canvas.drawCircle(
      center,
      coreR,
      Paint()..shader = coreGradient.createShader(coreRect),
    );

    final innerRim = Paint()
      ..color = accent.withValues(alpha: connected ? 0.58 : (busy ? 0.62 : 0.30))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, coreR, innerRim);
  }

  @override
  bool shouldRepaint(covariant _ModernOrbPainter old) =>
      old.state != state ||
      old.progress != progress ||
      old.sweepPhase != sweepPhase ||
      old.accent != accent ||
      old.hovered != hovered;
}

class _PowerGlyphPainter extends CustomPainter {
  const _PowerGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.40;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.095
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    // Open circle arc (gap at top)
    final rect = Rect.fromCircle(center: Offset(cx, cy + size.height * 0.04), radius: r);
    canvas.drawArc(rect, -math.pi * 0.28, math.pi * 1.56, false, p);

    // Top vertical power stem
    canvas.drawLine(
      Offset(cx, cy - r * 1.08),
      Offset(cx, cy - r * 0.14),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _PowerGlyphPainter old) => old.color != color;
}
