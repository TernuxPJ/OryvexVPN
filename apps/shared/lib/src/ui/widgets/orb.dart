import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'motion.dart';

/// Hero 3D Earth Globe Orb Connect button:
/// A sculpted 3D-shaded rotating planet Earth with orthographic-projected continents,
/// subtle latitude/meridian wireframe, atmospheric Fresnel rim glow, connecting
/// progress arc, and crisp center power/shield emblem.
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
      AnimationController(vsync: this, duration: const Duration(seconds: 22));
  late final AnimationController _arcSpin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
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
  void didUpdateWidget(ConnectOrb old) {
    super.didUpdateWidget(old);
    final toOn = widget.state == CoreState.connected ? 1.0 : 0.0;
    final toHunt = _isHunting(widget.state) ? 1.0 : 0.0;
    if (_reduce) {
      _on.value = toOn;
      _hunt.value = toHunt;
    } else {
      if (toOn != _on.value) _on.animateTo(toOn, curve: Ox.easeOut);
      if (toHunt != _hunt.value) _hunt.animateTo(toHunt, curve: Ox.easeInOut);
    }

    final nextProg = _targetProgress();
    if ((nextProg - _progTarget).abs() > 0.001) {
      _progTarget = nextProg;
      if (_reduce || nextProg < _prog.value) {
        _prog.value = nextProg;
      } else {
        _prog.animateTo(nextProg, curve: Ox.easeOut);
      }
    }
    _syncLoops();
  }

  void _syncLoops() {
    if (_reduce) {
      _spin.stop();
      _arcSpin.stop();
      _breathe.stop();
      return;
    }
    if (!_spin.isAnimating) _spin.repeat();
    if (!_breathe.isAnimating) _breathe.repeat(reverse: true);
    if (_isHunting(widget.state)) {
      if (!_arcSpin.isAnimating) _arcSpin.repeat();
    } else {
      _arcSpin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _arcSpin.dispose();
    _breathe.dispose();
    _on.dispose();
    _hunt.dispose();
    _prog.dispose();
    super.dispose();
  }

  String _semanticsLabel() {
    return switch (widget.state) {
      CoreState.stopped => 'Connect to VPN',
      CoreState.starting || CoreState.connecting || CoreState.reconnecting => 'Cancel connection',
      CoreState.connected => 'Disconnect from VPN',
      CoreState.stopping => 'Disconnecting',
    };
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final dark = Ox.darkMode;
    final scale = _pressed ? 0.94 : (_hovered && enabled ? 1.03 : 1.0);

    return Semantics(
      button: true,
      enabled: enabled,
      label: _semanticsLabel(),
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
          onTapCancel: () => setState(() => _pressed = false),
          onTap: enabled
              ? () {
                  HapticFeedback.mediumImpact();
                  widget.onTap?.call();
                }
              : null,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: AnimatedBuilder(
                animation: Listenable.merge([_spin, _arcSpin, _breathe, _on, _hunt, _prog]),
                builder: (context, _) {
                  final on = _on.value;
                  final hunt = _hunt.value;
                  return CustomPaint(
                    size: Size.square(widget.size),
                    painter: _EarthGlobeOrbPainter(
                      globeSpin: _spin.value,
                      arcSpin: _arcSpin.value,
                      breathe: _breathe.value,
                      on: on,
                      hunt: hunt,
                      progress: _prog.value,
                      dark: dark,
                      hovered: _hovered,
                    ),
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

class _EarthGlobeOrbPainter extends CustomPainter {
  const _EarthGlobeOrbPainter({
    required this.globeSpin,
    required this.arcSpin,
    required this.breathe,
    required this.on,
    required this.hunt,
    required this.progress,
    required this.dark,
    required this.hovered,
  });

  final double globeSpin;
  final double arcSpin;
  final double breathe;
  final double on;
  final double hunt;
  final double progress;
  final bool dark;
  final bool hovered;

  // Stylized continent outlines in (latDeg, lonDeg) for 3D orthographic projection
  static const List<List<(double, double)>> _continents = <List<(double, double)>>[
    // North America
    [(66, -155), (68, -110), (55, -60), (42, -70), (26, -80), (19, -96), (12, -85), (24, -108), (38, -123), (56, -135)],
    // Greenland
    [(80, -38), (74, -20), (61, -44), (72, -58)],
    // South America
    [(10, -74), (8, -58), (-6, -36), (-22, -42), (-40, -62), (-54, -69), (-36, -72), (-6, -81)],
    // Europe
    [(68, 22), (58, 28), (47, 36), (40, 24), (44, 8), (37, -8), (48, -4), (56, 8), (62, 6)],
    // Africa
    [(35, -5), (34, 12), (30, 32), (12, 46), (-8, 40), (-33, 22), (-33, 18), (-12, 12), (5, 8), (6, -8), (16, -16)],
    // Asia
    [(70, 62), (72, 130), (60, 162), (42, 132), (24, 118), (12, 106), (20, 92), (10, 78), (24, 66), (34, 46), (52, 42)],
    // Australia
    [(-14, 130), (-14, 144), (-28, 152), (-37, 146), (-34, 116), (-22, 114)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide * 0.39;

    final idleAccent = dark ? const Color(0xFF4B6B9B) : const Color(0xFF476996);
    final huntingAccent = Ox.blue;
    final connectedAccent = Ox.ok;
    final accent = Color.lerp(Color.lerp(idleAccent, huntingAccent, hunt)!, connectedAccent, on)!;

    // 1. Soft atmospheric outer halo (subtle breathing)
    final haloRadius = r * (1.28 + breathe * 0.06 + (hovered ? 0.04 : 0.0));
    canvas.drawCircle(
      center,
      haloRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: 0.28 + on * 0.14 + hunt * 0.12),
            accent.withValues(alpha: 0.06),
            Colors.transparent,
          ],
          stops: const [0.45, 0.78, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: haloRadius)),
    );

    // 2. Sculpted 3D Earth ocean sphere
    final oceanLight = Color.lerp(
      Color.lerp(const Color(0xFF1A2D4F), const Color(0xFF1152C4), hunt)!,
      const Color(0xFF0E7A5F),
      on,
    )!;
    final oceanMid = Color.lerp(
      Color.lerp(const Color(0xFF0D182D), const Color(0xFF0A2E75), hunt)!,
      const Color(0xFF084B47),
      on,
    )!;
    final oceanDark = Color.lerp(
      Color.lerp(const Color(0xFF050A14), const Color(0xFF041333), hunt)!,
      const Color(0xFF032322),
      on,
    )!;

    final sphereRect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.38),
          radius: 1.05,
          colors: [oceanLight, oceanMid, oceanDark],
          stops: const [0.0, 0.56, 1.0],
        ).createShader(sphereRect),
    );

    // 3. Clip inside the 3D sphere for latitude/longitude wireframe + rotating continents
    canvas.save();
    canvas.clipPath(Path()..addOval(sphereRect));

    final rotLon = globeSpin * math.pi * 2.0;
    const tiltLat = 0.22; // ~12.5° axial tilt for realistic 3D perspective
    final cosTilt = math.cos(tiltLat);
    final sinTilt = math.sin(tiltLat);

    Offset? proj(double latDeg, double lonDeg) {
      final lat = latDeg * math.pi / 180.0;
      final lon = lonDeg * math.pi / 180.0 + rotLon;
      final cosLat = math.cos(lat);
      final sinLat = math.sin(lat);
      final x = cosLat * math.sin(lon);
      final y0 = sinLat;
      final z0 = cosLat * math.cos(lon);
      final y = y0 * cosTilt - z0 * sinTilt;
      final z = y0 * sinTilt + z0 * cosTilt;
      if (z < -0.08) return null;
      return Offset(center.dx + x * r, center.dy - y * r);
    }

    // 3a. Subtle 3D latitude & meridian lines
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08 + on * 0.04)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    for (var lat = -60.0; lat <= 60.0; lat += 30.0) {
      final p = Path();
      var started = false;
      for (var lon = -180.0; lon <= 180.0; lon += 10.0) {
        final pt = proj(lat, lon);
        if (pt != null) {
          if (!started) {
            p.moveTo(pt.dx, pt.dy);
            started = true;
          } else {
            p.lineTo(pt.dx, pt.dy);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(p, gridPaint);
    }

    for (var lon = 0.0; lon < 360.0; lon += 45.0) {
      final p = Path();
      var started = false;
      for (var lat = -85.0; lat <= 85.0; lat += 10.0) {
        final pt = proj(lat, lon);
        if (pt != null) {
          if (!started) {
            p.moveTo(pt.dx, pt.dy);
            started = true;
          } else {
            p.lineTo(pt.dx, pt.dy);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(p, gridPaint);
    }

    // 3b. 3D-projected rotating continents
    final landColor = Color.lerp(
      Color.lerp(const Color(0xFF3E6196), const Color(0xFF4CA2FF), hunt)!,
      const Color(0xFF4AE38A),
      on,
    )!;
    final landFill = Paint()
      ..color = landColor.withValues(alpha: 0.56)
      ..style = PaintingStyle.fill;
    final landEdge = Paint()
      ..color = landColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05;

    for (final poly in _continents) {
      final path = Path();
      var visibleCount = 0;
      for (final (lat, lon) in poly) {
        final pt = proj(lat, lon);
        if (pt != null) {
          if (visibleCount == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
          visibleCount++;
        }
      }
      if (visibleCount >= 3) {
        path.close();
        canvas.drawPath(path, landFill);
        canvas.drawPath(path, landEdge);
      }
    }

    // 3c. Top-left glass specular highlight & atmospheric inner limb darkening
    canvas.drawCircle(
      Offset(center.dx - r * 0.32, center.dy - r * 0.34),
      r * 0.52,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withValues(alpha: 0.20), Colors.transparent],
        ).createShader(
          Rect.fromCircle(center: Offset(center.dx - r * 0.32, center.dy - r * 0.34), radius: r * 0.52),
        ),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            Colors.transparent,
            accent.withValues(alpha: 0.36 + on * 0.16),
          ],
          stops: const [0.0, 0.78, 1.0],
        ).createShader(sphereRect),
    );

    canvas.restore();

    // 4. Crisp machined atmospheric rim border
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = accent.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 5. Perimeter progress / hunting arc around the Earth globe
    final trackR = r + 7.5;
    if (hunt > 0.01) {
      final sweep = math.max(0.45, progress * math.pi * 1.85);
      final start = -math.pi / 2 + arcSpin * math.pi * 2.0;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: trackR),
        start,
        sweep,
        false,
        Paint()
          ..color = Ox.blue.withValues(alpha: 0.92 * hunt)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );
    } else if (on > 0.01) {
      canvas.drawCircle(
        center,
        trackR,
        Paint()
          ..color = Ox.ok.withValues(alpha: 0.42 * on)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // 6. Center translucent frosted badge + crisp Power / Connected Shield glyph
    final badgeR = r * 0.35;
    canvas.drawCircle(
      center,
      badgeR,
      Paint()..color = const Color(0xB8060B15),
    );
    canvas.drawCircle(
      center,
      badgeR,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final glyphPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.96)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.1
      ..strokeCap = StrokeCap.round;

    final gr = badgeR * 0.48;
    // Iconic power symbol (glows emerald when connected)
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: gr),
      -math.pi / 2 + 0.56,
      math.pi * 2 - 1.12,
      false,
      glyphPaint..color = Color.lerp(Colors.white, const Color(0xFF7CFFB2), on)!,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - gr * 1.15),
      Offset(center.dx, center.dy - gr * 0.10),
      glyphPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _EarthGlobeOrbPainter old) =>
      old.globeSpin != globeSpin ||
      old.arcSpin != arcSpin ||
      old.breathe != breathe ||
      old.on != on ||
      old.hunt != hunt ||
      old.progress != progress ||
      old.dark != dark ||
      old.hovered != hovered;
}
