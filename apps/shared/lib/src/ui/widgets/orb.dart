import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Material-3-Expressive 10-lobed scalloped Connect button:
/// - Smooth continuous gentle rotation (slow and calm when idle/connected, faster while connecting).
/// - Live Electric Animation on the circular border ring behind the scalloped silhouette
///   (rotating plasma sweep + crackling harmonic electric lightning arcs).
/// - Carbon-Black & Electric Royal Blue when idle/connecting, transitioning smoothly (420ms)
///   into vibrant Emerald Green when connected with the live session timer (`MM:SS`).
/// - Automatically pauses animations when the app is backgrounded.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.connectedAt,
    this.size = 204,
    this.onTap,
  });

  final CoreState state;
  final double progress;
  final DateTime? connectedAt;
  final double size;
  final VoidCallback? onTap;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _OrbPalette {
  const _OrbPalette({
    required this.c0,
    required this.c1,
    required this.c2,
    required this.glow,
    required this.rim,
    required this.orbit,
    required this.electricCore,
    required this.electricGlow,
  });

  final Color c0;
  final Color c1;
  final Color c2;
  final Color glow;
  final Color rim;
  final Color orbit;
  final Color electricCore;
  final Color electricGlow;

  static _OrbPalette lerp(_OrbPalette a, _OrbPalette b, double t) => _OrbPalette(
        c0: Color.lerp(a.c0, b.c0, t) ?? b.c0,
        c1: Color.lerp(a.c1, b.c1, t) ?? b.c1,
        c2: Color.lerp(a.c2, b.c2, t) ?? b.c2,
        glow: Color.lerp(a.glow, b.glow, t) ?? b.glow,
        rim: Color.lerp(a.rim, b.rim, t) ?? b.rim,
        orbit: Color.lerp(a.orbit, b.orbit, t) ?? b.orbit,
        electricCore: Color.lerp(a.electricCore, b.electricCore, t) ?? b.electricCore,
        electricGlow: Color.lerp(a.electricGlow, b.electricGlow, t) ?? b.electricGlow,
      );

  static _OrbPalette forState(CoreState state, {required bool hovered, required bool darkMode}) {
    switch (state) {
      case CoreState.connected:
        return _OrbPalette(
          c0: const Color(0xFF065F46),
          c1: const Color(0xFF16A34A),
          c2: const Color(0xFF34D399),
          glow: const Color(0xFF22C55E).withValues(alpha: hovered ? 0.44 : 0.34),
          rim: const Color(0xFF86EFAC).withValues(alpha: hovered ? 0.75 : 0.52),
          orbit: const Color(0xFF4ADE80).withValues(alpha: 0.28),
          electricCore: const Color(0xFFDCFCE7),
          electricGlow: const Color(0xFF34D399),
        );
      case CoreState.starting:
      case CoreState.connecting:
      case CoreState.reconnecting:
        return _OrbPalette(
          c0: const Color(0xFF172554),
          c1: const Color(0xFF1D4ED8),
          c2: const Color(0xFF38BDF8),
          glow: const Color(0xFF3B82F6).withValues(alpha: 0.36),
          rim: const Color(0xFF93C5FD).withValues(alpha: 0.56),
          orbit: const Color(0xFF3B82F6).withValues(alpha: 0.28),
          electricCore: const Color(0xFFE0F2FE),
          electricGlow: const Color(0xFF38BDF8),
        );
      case CoreState.stopping:
        return _OrbPalette(
          c0: const Color(0xFF111827),
          c1: const Color(0xFF1E293B),
          c2: const Color(0xFF334155),
          glow: const Color(0xFFF59E0B).withValues(alpha: 0.22),
          rim: const Color(0xFFFBBF24).withValues(alpha: 0.42),
          orbit: const Color(0xFFF59E0B).withValues(alpha: 0.22),
          electricCore: const Color(0xFFFEF3C7),
          electricGlow: const Color(0xFFF59E0B),
        );
      case CoreState.stopped:
        return _OrbPalette(
          c0: darkMode ? const Color(0xFF0A1120) : const Color(0xFF1E3A8A),
          c1: darkMode ? const Color(0xFF102043) : const Color(0xFF2563EB),
          c2: darkMode ? const Color(0xFF1D4ED8) : const Color(0xFF3B82F6),
          glow: const Color(0xFF1D4ED8).withValues(alpha: hovered ? 0.34 : 0.20),
          rim: const Color(0xFF3B82F6).withValues(alpha: hovered ? 0.68 : 0.40),
          orbit: (darkMode ? const Color(0xFF3B82F6) : const Color(0xFF2563EB))
              .withValues(alpha: hovered ? 0.34 : 0.20),
          electricCore: const Color(0xFFDBEAFE),
          electricGlow: const Color(0xFF3B82F6),
        );
    }
  }
}

class _ConnectOrbState extends State<ConnectOrb>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // Smooth continuous slow rotation of the 10-lobed scalloped button
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 22));
  // Smooth electric pulse/crackle phase for the circular border ring behind the button
  late final AnimationController _electric =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  // Smooth 420ms color/glow/rim interpolation across state & hover transitions
  late final AnimationController _colorAnim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1.0);

  late _OrbPalette _fromPalette;
  late _OrbPalette _toPalette;
  Timer? _clockTimer;
  DateTime? _fallbackConnectedAt;
  bool _pressed = false;
  bool _hovered = false;
  bool _appVisible = true;

  bool get _isBusy =>
      widget.state == CoreState.starting ||
      widget.state == CoreState.connecting ||
      widget.state == CoreState.reconnecting ||
      widget.state == CoreState.stopping;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _toPalette = _OrbPalette.forState(widget.state, hovered: false, darkMode: Ox.darkMode);
    _fromPalette = _toPalette;
    _syncTimers();
  }

  void _animatePaletteToTarget() {
    final current = _OrbPalette.lerp(
      _fromPalette,
      _toPalette,
      Curves.easeOutCubic.transform(_colorAnim.value),
    );
    _fromPalette = current;
    _toPalette = _OrbPalette.forState(widget.state, hovered: _hovered, darkMode: Ox.darkMode);
    _colorAnim.forward(from: 0.0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (visible == _appVisible) return;
    _appVisible = visible;
    _syncTimers();
  }

  @override
  void didUpdateWidget(covariant ConnectOrb old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state || old.connectedAt != widget.connectedAt) {
      if (widget.state == CoreState.connected && old.state != CoreState.connected) {
        _fallbackConnectedAt = widget.connectedAt ?? DateTime.now();
      } else if (widget.state != CoreState.connected) {
        _fallbackConnectedAt = null;
      }
      if (old.state != widget.state) {
        _animatePaletteToTarget();
      }
      _syncTimers();
    }
  }

  void _syncTimers() {
    if (_appVisible) {
      final targetSpin = _isBusy ? const Duration(milliseconds: 6200) : const Duration(seconds: 22);
      if (_spin.duration != targetSpin) {
        final cur = _spin.value;
        _spin.duration = targetSpin;
        _spin.forward(from: cur);
        _spin.repeat();
      } else if (!_spin.isAnimating) {
        _spin.repeat();
      }

      final targetElec = _isBusy
          ? const Duration(milliseconds: 1650)
          : const Duration(milliseconds: 2800);
      if (_electric.duration != targetElec) {
        final cur = _electric.value;
        _electric.duration = targetElec;
        _electric.forward(from: cur);
        _electric.repeat();
      } else if (!_electric.isAnimating) {
        _electric.repeat();
      }
    } else {
      if (_spin.isAnimating) _spin.stop();
      if (_electric.isAnimating) _electric.stop();
    }

    _clockTimer?.cancel();
    _clockTimer = null;
    if (_appVisible && widget.state == CoreState.connected) {
      _fallbackConnectedAt ??= widget.connectedAt ?? DateTime.now();
      _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _spin.dispose();
    _electric.dispose();
    _colorAnim.dispose();
    super.dispose();
  }

  String _formattedDuration() {
    final since = widget.connectedAt ?? _fallbackConnectedAt;
    if (since == null) return '00:00';
    final totalSecs = DateTime.now().difference(since).inSeconds.clamp(0, 359999);
    final h = totalSecs ~/ 3600;
    final m = (totalSecs % 3600) ~/ 60;
    final s = totalSecs % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) return '$h:$mm:$ss';
    return '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final connected = widget.state == CoreState.connected;
    final busy = _isBusy;
    final scale = _pressed ? 0.935 : (_hovered && enabled ? 1.03 : 1.0);

    return Semantics(
      button: true,
      enabled: enabled,
      label: connected ? 'Disconnect VPN' : 'Connect VPN',
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) {
          setState(() => _hovered = true);
          _animatePaletteToTarget();
        },
        onExit: (_) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
          _animatePaletteToTarget();
        },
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
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: widget.progress.clamp(0.0, 1.0)),
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
                builder: (context, smoothProgress, _) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: Listenable.merge(<Listenable>[_spin, _electric, _colorAnim]),
                          builder: (context, _) {
                            final palette = _OrbPalette.lerp(
                              _fromPalette,
                              _toPalette,
                              Curves.easeOutCubic.transform(_colorAnim.value),
                            );
                            return CustomPaint(
                              size: Size.square(widget.size),
                              painter: _ScallopedElectricOrbPainter(
                                busy: busy,
                                connected: connected,
                                progress: smoothProgress,
                                spinPhase: _spin.value,
                                electricPhase: _electric.value,
                                palette: palette,
                              ),
                            );
                          },
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.88, end: 1.0).animate(anim),
                            child: child,
                          ),
                        ),
                        child: _buildCenterContent(
                          connected: connected,
                          busy: busy,
                          progress: smoothProgress,
                        ),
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

  Widget _buildCenterContent({
    required bool connected,
    required bool busy,
    required double progress,
  }) {
    if (connected) {
      return Text(
        _formattedDuration(),
        key: const ValueKey<String>('orb-timer'),
        style: TextStyle(
          fontFamily: Ox.display,
          fontFamilyFallback: Ox.fallback,
          fontSize: widget.size * 0.215,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: 0.6,
          height: 1.0,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          shadows: const <Shadow>[
            Shadow(color: Color(0x40042214), blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
      );
    }

    if (busy) {
      final pct = (progress * 100).round();
      final isStopping = widget.state == CoreState.stopping;
      final text = isStopping ? '...' : (pct > 0 ? '$pct%' : '...');
      return Column(
        key: ValueKey<String>('orb-busy-${isStopping ? 'stop' : 'go'}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: TextStyle(
              fontFamily: Ox.display,
              fontFamilyFallback: Ox.fallback,
              fontSize: widget.size * 0.19,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.4,
              height: 1.0,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            isStopping
                ? 'STOPPING'
                : (widget.state == CoreState.reconnecting ? 'RECONNECTING' : 'CONNECTING'),
            style: Ox.code(
              10,
              weight: FontWeight.w600,
              color: const Color(0xFFE0F2FE),
              height: 1.1,
            ).copyWith(letterSpacing: 1.2),
          ),
        ],
      );
    }

    return Column(
      key: const ValueKey<String>('orb-idle'),
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: Size.square(widget.size * 0.23),
          painter: const _PowerGlyphPainter(color: Colors.white),
        ),
        SizedBox(height: widget.size * 0.05),
        Text(
          'CONNECT',
          style: Ox.code(
            11,
            weight: FontWeight.w700,
            color: const Color(0xFFDBEAFE),
            height: 1.1,
          ).copyWith(letterSpacing: 1.4),
        ),
      ],
    );
  }
}

class _ScallopedElectricOrbPainter extends CustomPainter {
  const _ScallopedElectricOrbPainter({
    required this.busy,
    required this.connected,
    required this.progress,
    required this.spinPhase,
    required this.electricPhase,
    required this.palette,
  });

  final bool busy;
  final bool connected;
  final double progress;
  final double spinPhase;
  final double electricPhase;
  final _OrbPalette palette;

  static const int _lobes = 10;
  static const int _samples = 140;

  Path _buildScallopedPath(Offset center, double baseR, double amp, double angleOffset) {
    final path = Path();
    for (var i = 0; i <= _samples; i++) {
      final t = (i / _samples) * math.pi * 2;
      final r = baseR * (1.0 + amp * math.cos(_lobes * t));
      final a = t - math.pi / 2 + angleOffset;
      final x = center.dx + r * math.cos(a);
      final y = center.dy + r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  /// Draws a live crackling harmonic electric lightning arc along the circular border ring.
  void _drawElectricBorder(Canvas canvas, Offset center, double orbitR) {
    final rect = Rect.fromCircle(center: center, radius: orbitR);
    final phaseRad = electricPhase * math.pi * 2;

    // 1. Base hairline circular ring
    canvas.drawCircle(
      center,
      orbitR,
      Paint()
        ..color = palette.orbit
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    // 2. Rotating electric plasma SweepGradient energy ring
    final plasmaShader = SweepGradient(
      startAngle: 0,
      endAngle: math.pi * 2,
      transform: GradientRotation(phaseRad),
      colors: <Color>[
        palette.electricGlow.withValues(alpha: 0.0),
        palette.electricGlow.withValues(alpha: 0.65),
        palette.electricCore.withValues(alpha: 0.95),
        palette.electricGlow.withValues(alpha: 0.45),
        palette.electricGlow.withValues(alpha: 0.0),
        palette.electricGlow.withValues(alpha: 0.55),
        palette.electricCore.withValues(alpha: 0.85),
        palette.electricGlow.withValues(alpha: 0.0),
      ],
      stops: const <double>[0.0, 0.14, 0.22, 0.30, 0.50, 0.66, 0.74, 1.0],
    ).createShader(rect);

    canvas.drawCircle(
      center,
      orbitR,
      Paint()
        ..shader = plasmaShader
        ..style = PaintingStyle.stroke
        ..strokeWidth = busy ? 3.2 : 2.4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // 3. Three crackling harmonic lightning bolts dancing along the circular border
    final boltAmp = busy ? 3.6 : (connected ? 2.8 : 2.1);
    const arcCount = 3;
    for (var k = 0; k < arcCount; k++) {
      final baseStart = phaseRad + (k * math.pi * 2 / arcCount);
      final arcSpan = busy ? 0.85 : 0.68;
      const steps = 18;
      final boltPath = Path();
      for (var i = 0; i <= steps; i++) {
        final f = i / steps;
        final angle = baseStart + f * arcSpan;
        // Taper jitter cleanly to 0 at endpoints so arcs merge smoothly into the ring
        final env = math.sin(f * math.pi);
        final jitter = env *
            boltAmp *
            (0.62 * math.sin(angle * 19.0 + phaseRad * 7.0 + k * 2.1) +
                0.38 * math.cos(angle * 31.0 - phaseRad * 11.0 + k * 4.3));
        final r = orbitR + jitter;
        final x = center.dx + r * math.cos(angle);
        final y = center.dy + r * math.sin(angle);
        if (i == 0) {
          boltPath.moveTo(x, y);
        } else {
          boltPath.lineTo(x, y);
        }
      }

      // Outer electric halo stroke
      canvas.drawPath(
        boltPath,
        Paint()
          ..color = palette.electricGlow.withValues(alpha: busy ? 0.80 : 0.60)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
      );
      // Crisp bright white-cyan/mint inner lightning core
      canvas.drawPath(
        boltPath,
        Paint()
          ..color = palette.electricCore.withValues(alpha: busy ? 0.95 : 0.82)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 4. Progress sweep overlay while connecting
    if (busy && progress > 0.04) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.08, 0.96),
        false,
        Paint()
          ..color = palette.electricCore.withValues(alpha: 0.90)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 5;
    final orbitR = outerR * 0.89;
    final baseR = outerR * 0.81;
    const amp = 0.125;

    // 1. Live Electric circular border behind the scalloped button
    _drawElectricBorder(canvas, center, orbitR);

    // 2. Smoothly rotating 10-lobed scalloped path
    final rotation = spinPhase * math.pi * 2;
    final shapePath = _buildScallopedPath(center, baseR, amp, rotation);

    // Soft outer ambient glow
    canvas.drawPath(
      shapePath,
      Paint()
        ..color = palette.glow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // 3. Smoothly interpolated diagonal gradient fill
    final bounds = Rect.fromCircle(center: center, radius: outerR);
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[palette.c0, palette.c1, palette.c2],
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(bounds)
      ..style = PaintingStyle.fill;
    canvas.drawPath(shapePath, fillPaint);

    // 4. Crisp inner rim highlight along the scalloped edge
    canvas.drawPath(
      shapePath,
      Paint()
        ..color = palette.rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _ScallopedElectricOrbPainter old) {
    return old.busy != busy ||
        old.connected != connected ||
        old.progress != progress ||
        old.spinPhase != spinPhase ||
        old.electricPhase != electricPhase ||
        old.palette.c0 != palette.c0 ||
        old.palette.c1 != palette.c1 ||
        old.palette.c2 != palette.c2 ||
        old.palette.glow != palette.glow ||
        old.palette.rim != palette.rim;
  }
}

class _PowerGlyphPainter extends CustomPainter {
  const _PowerGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + size.height * 0.04);
    final radius = size.width * 0.37;
    final stroke = (size.width * 0.092).clamp(2.4, 4.2);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    const gap = 0.64;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2 + gap,
      math.pi * 2 - gap * 2,
      false,
      paint,
    );

    canvas.drawLine(
      Offset(center.dx, center.dy - radius * 1.06),
      Offset(center.dx, center.dy - radius * 0.14),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _PowerGlyphPainter old) => old.color != color;
}
