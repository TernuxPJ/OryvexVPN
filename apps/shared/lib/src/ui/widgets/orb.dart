import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'motion.dart';

/// Hero Connect control designed as a realistic 3D orthographic rotating Earth
/// globe with high-detail horizon-wrapped continents, atmospheric Fresnel rim,
/// ocean specular lighting, subtle drifting cloud bands, tilted 3D orbital ring,
/// and a crisp center status medallion.
///
///  * Stopped: rests at a balanced 3D angle (zero idle ticker wakeups).
///  * Connecting / Reconnecting: spins briskly with an orbiting satellite node
///    and a glowing progress arc filling around the orbital track.
///  * Connected: rotates smoothly with illuminated emerald-cyan continents,
///    atmospheric limb glow, and a single confirmation shock ring.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    required this.onTap,
    this.size = 260,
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
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final AnimationController _earth =
      AnimationController(vsync: this, duration: const Duration(seconds: 22));
  late final AnimationController _on =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  late final AnimationController _hunt =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final AnimationController _burst =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final AnimationController _prog =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  bool _reduce = false;
  double _progTarget = 0;

  double _targetProgress() {
    final s = widget.state;
    if (s == CoreState.connected) return 1.0;
    if (s == CoreState.stopped || s == CoreState.stopping) return 0.0;
    return widget.progress.clamp(0.0, 1.0);
  }

  static bool _isHunting(CoreState s) =>
      s == CoreState.starting || s == CoreState.connecting || s == CoreState.reconnecting;

  @override
  void initState() {
    super.initState();
    final s = widget.state;
    _on.value = s == CoreState.connected ? 1 : 0;
    _hunt.value = _isHunting(s) ? 1 : 0;
    _progTarget = _targetProgress();
    _prog.value = _progTarget;
    _burst.value = 1;
    // Start centered over Europe, Africa, and the Atlantic for an immediately recognizable Earth view.
    _earth.value = 0.96;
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
    final wasHunting = _isHunting(old.state);
    final isHunting = _isHunting(s);
    if (isHunting && !wasHunting && !_reduce) {
      _burst.forward(from: 0);
    }
    if (s != old.state) {
      final nowOn = s == CoreState.connected;
      final wasOn = old.state == CoreState.connected;
      if (nowOn && !wasOn) {
        _on.animateTo(1, duration: _reduce ? Duration.zero : null, curve: Ox.easeOut);
        if (!_reduce) _burst.forward(from: 0);
        HapticFeedback.mediumImpact();
      } else if (!nowOn && wasOn) {
        _on.animateTo(0, duration: _reduce ? Duration.zero : const Duration(milliseconds: 550), curve: Ox.easeInOut);
      }
      if (wasHunting != isHunting) {
        _hunt.animateTo(
          isHunting ? 1 : 0,
          duration: _reduce ? Duration.zero : const Duration(milliseconds: 600),
          curve: Ox.easeInOut,
        );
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
    final s = widget.state;
    if (_reduce) {
      _spin.stop();
      _earth.stop();
      return;
    }
    final hunting = _isHunting(s);
    if (hunting) {
      if (!_spin.isAnimating) _spin.repeat();
      _earth.duration = const Duration(seconds: 7);
      if (!_earth.isAnimating) _earth.repeat();
    } else if (s == CoreState.connected) {
      _spin.stop();
      _earth.duration = const Duration(seconds: 22);
      if (!_earth.isAnimating) _earth.repeat();
    } else {
      // Stopped / stopping: zero idle animation ticks (keeps battery & pumpAndSettle happy).
      _spin.stop();
      _earth.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _earth.dispose();
    _on.dispose();
    _hunt.dispose();
    _burst.dispose();
    _prog.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final size = widget.size;
    final on = s == CoreState.connected;
    final hunting = _isHunting(s);

    final IconData icon = switch (s) {
      CoreState.stopped => Icons.power_settings_new_rounded,
      CoreState.starting || CoreState.connecting => Icons.public_rounded,
      CoreState.reconnecting => Icons.autorenew_rounded,
      CoreState.connected => Icons.verified_user_rounded,
      CoreState.stopping => Icons.hourglass_top_rounded,
    };
    final Color iconColor = on
        ? Colors.white
        : (s == CoreState.reconnecting ? Ox.warn : (hunting ? Ox.blueIce : Colors.white.withValues(alpha: 0.94)));
    final label = switch (s) {
      CoreState.stopped => 'Connect',
      CoreState.connected => 'Disconnect',
      CoreState.stopping => 'Disconnecting',
      _ => 'Cancel connection',
    };

    return Pressable(
      onTap: widget.onTap,
      scale: 0.95,
      semanticLabel: label,
      borderRadius: BorderRadius.circular(size),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            RepaintBoundary(
              child: CustomPaint(
                size: Size.square(size),
                painter: _EarthOrbPainter(
                  spin: _spin,
                  earth: _earth,
                  on: _on,
                  hunt: _hunt,
                  burst: _burst,
                  progress: _prog,
                  retrying: s == CoreState.reconnecting,
                ),
              ),
            ),
            // Luminous translucent sapphire-glass center medallion harmonizing with the 3D Earth core.
            RepaintBoundary(
              child: Container(
                width: size * 0.23,
                height: size * 0.23,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.32, -0.36),
                    radius: 1.05,
                    colors: on
                        ? [
                            const Color(0xFF2DD4BF).withValues(alpha: 0.42),
                            const Color(0xFF0E4A7B).withValues(alpha: 0.68),
                          ]
                        : (hunting
                            ? [
                                const Color(0xFF3B82F6).withValues(alpha: 0.44),
                                const Color(0xFF13366E).withValues(alpha: 0.70),
                              ]
                            : [
                                const Color(0xFF2563EB).withValues(alpha: 0.38),
                                const Color(0xFF102A54).withValues(alpha: 0.64),
                              ]),
                  ),
                  border: Border.all(
                    color: on
                        ? const Color(0xFF5EEAD4).withValues(alpha: 0.80)
                        : (hunting
                            ? const Color(0xFF93C5FD).withValues(alpha: 0.78)
                            : const Color(0xFF60A5FA).withValues(alpha: 0.55)),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (on ? const Color(0xFF2DD4BF) : Ox.blue).withValues(alpha: on ? 0.32 : 0.24),
                      blurRadius: 14,
                      spreadRadius: 0.5,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Ox.easeOut,
                  switchOutCurve: Ox.easeIn,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: Tween<double>(begin: 0.72, end: 1).animate(a), child: child),
                  ),
                  child: Icon(
                    icon,
                    key: ValueKey<IconData>(icon),
                    size: size * 0.112,
                    color: iconColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EarthOrbPainter extends CustomPainter {
  _EarthOrbPainter({
    required this.spin,
    required this.earth,
    required this.on,
    required this.hunt,
    required this.burst,
    required this.progress,
    required this.retrying,
  }) : super(repaint: Listenable.merge([spin, earth, on, hunt, burst, progress]));

  final Animation<double> spin;
  final Animation<double> earth;
  final Animation<double> on;
  final Animation<double> hunt;
  final Animation<double> burst;
  final Animation<double> progress;
  final bool retrying;

  // Axial tilt (~16 deg) for natural 3D planetary perspective.
  static const double _tilt = 0.28;
  static final double _cosTilt = math.cos(_tilt);
  static final double _sinTilt = math.sin(_tilt);

  // Detailed world continent outlines in (latDeg, lonDeg) for crisp 3D orthographic projection.
  static const List<List<(double, double)>> _continents = [
    // North & Central America
    [
      (70, -162), (71, -140), (68, -125), (69, -106), (63, -92), (55, -82),
      (59, -78), (61, -65), (52, -55), (46, -60), (41, -70), (35, -75),
      (25, -80), (29, -85), (29, -95), (21, -97), (21, -87), (15, -84),
      (9, -79), (8, -83), (14, -92), (18, -104), (24, -109), (31, -115),
      (38, -123), (48, -125), (56, -135), (60, -148), (58, -160), (65, -166),
    ],
    // Greenland
    [
      (60, -44), (66, -37), (73, -22), (81, -18), (83, -34), (79, -56),
      (73, -57), (66, -54),
    ],
    // South America
    [
      (11, -74), (10, -62), (5, -52), (0, -49), (-6, -35), (-15, -39),
      (-23, -43), (-33, -52), (-42, -64), (-52, -68), (-55, -67), (-52, -74),
      (-41, -74), (-29, -71), (-18, -71), (-12, -77), (-5, -81), (3, -78),
    ],
    // Europe (Mainland + Iberia + Italy + Greece)
    [
      (36, -9), (43, -9), (44, -2), (48, -4), (51, 2), (54, 8), (55, 14),
      (59, 24), (60, 30), (66, 38), (68, 44), (58, 46), (47, 40), (45, 34),
      (42, 28), (38, 24), (40, 19), (45, 13), (40, 17), (38, 15), (44, 8),
      (42, 3), (36, -5),
    ],
    // Scandinavia
    [
      (56, 13), (59, 10), (62, 5), (68, 14), (71, 26), (70, 31), (65, 25),
      (60, 20), (56, 16),
    ],
    // Great Britain & Ireland
    [
      (50, -5), (52, 1), (55, -1), (58, -3), (57, -6), (53, -4),
    ],
    // Africa
    [
      (35, -6), (37, 10), (32, 15), (31, 32), (22, 37), (12, 44), (11, 51),
      (2, 45), (-6, 39), (-15, 40), (-25, 33), (-34, 25), (-34, 18), (-24, 14),
      (-12, 13), (-2, 9), (4, 9), (5, -4), (7, -12), (15, -17), (24, -15),
      (31, -10),
    ],
    // Madagascar
    [
      (-12, 49), (-16, 50), (-25, 47), (-25, 44), (-17, 44),
    ],
    // Arabia & Middle East
    [
      (31, 35), (36, 36), (34, 45), (29, 49), (24, 56), (22, 59), (16, 53),
      (13, 44), (21, 39), (28, 35),
    ],
    // Eurasia / Asia
    [
      (68, 44), (70, 68), (74, 88), (76, 108), (72, 132), (69, 162), (65, 178),
      (60, 164), (54, 156), (52, 141), (43, 134), (39, 127), (35, 129),
      (38, 121), (31, 122), (22, 114), (16, 108), (10, 106), (13, 101),
      (7, 101), (16, 96), (22, 90), (16, 81), (8, 77), (20, 72), (25, 66),
      (25, 57), (30, 49), (37, 44), (41, 41), (45, 48), (55, 52),
    ],
    // Japan
    [
      (31, 130), (35, 136), (39, 141), (43, 145), (44, 141), (37, 137), (33, 130),
    ],
    // Indonesia / Maritime SE Asia
    [
      (5, 95), (1, 104), (-6, 106), (-8, 115), (-5, 119), (2, 117), (4, 103),
    ],
    // Australia
    [
      (-12, 131), (-12, 136), (-15, 136), (-11, 142), (-19, 147), (-27, 153),
      (-37, 150), (-38, 141), (-33, 134), (-35, 118), (-27, 114), (-21, 115),
      (-16, 123),
    ],
    // New Zealand
    [
      (-35, 173), (-38, 178), (-42, 174), (-46, 168), (-42, 171),
    ],
    // Antarctica
    [
      (-70, -60), (-73, -15), (-70, 35), (-68, 80), (-67, 135), (-72, 175),
      (-76, -145), (-74, -100),
    ],
  ];

  static Color _a(Color c, double alpha) => c.withValues(alpha: (c.a * alpha).clamp(0.0, 1.0));

  /// Orthographic 3D unit-sphere projection: returns (nx, ny, nz) in [-1, 1].
  /// Screen coordinates are (c.dx + nx * r, c.dy - ny * r); nz > 0 faces the viewer.
  (double, double, double) _projectUnit(double latDeg, double lonDeg, double rotRad) {
    final lat = latDeg * math.pi / 180.0;
    final lon = lonDeg * math.pi / 180.0 + rotRad;
    final cosLat = math.cos(lat);
    final x0 = cosLat * math.sin(lon);
    final y0 = math.sin(lat);
    final z0 = cosLat * math.cos(lon);
    // Tilt around X axis
    final y1 = y0 * _cosTilt - z0 * _sinTilt;
    final z1 = y0 * _sinTilt + z0 * _cosTilt;
    return (x0, y1, z1);
  }

  /// Projects a closed (lat, lon) polygon onto the visible front hemisphere (z >= 0),
  /// interpolating horizon crossings cleanly onto the sphere limb so coastlines
  /// never snap or cut straight chords across the globe.
  Path? _buildContinentPath(List<(double, double)> poly, double rotRad, Offset c, double r) {
    final n = poly.length;
    if (n < 3) return null;

    final proj = List<(double, double, double)>.generate(
      n,
      (i) => _projectUnit(poly[i].$1, poly[i].$2, rotRad),
      growable: false,
    );

    var anyVisible = false;
    for (final p in proj) {
      if (p.$3 > 0.0) {
        anyVisible = true;
        break;
      }
    }
    if (!anyVisible) return null;

    // Build clipped vertex ring on the front hemisphere, snapping horizon crossings to the unit circle.
    final clipped = <(double, double, bool)>[];
    for (var i = 0; i < n; i++) {
      final a = proj[i];
      final b = proj[(i + 1) % n];
      final aIn = a.$3 >= 0.0;
      final bIn = b.$3 >= 0.0;

      if (aIn) {
        clipped.add((a.$1, a.$2, false));
      }
      if (aIn != bIn) {
        final denom = (a.$3 - b.$3).abs() < 1e-6 ? 1e-6 : (a.$3 - b.$3);
        final t = (a.$3 / denom).clamp(0.0, 1.0);
        var hx = a.$1 + (b.$1 - a.$1) * t;
        var hy = a.$2 + (b.$2 - a.$2) * t;
        final len = math.sqrt(hx * hx + hy * hy);
        if (len > 1e-5) {
          hx /= len;
          hy /= len;
        }
        clipped.add((hx, hy, true));
      }
    }

    if (clipped.length < 3) return null;

    final path = Path();
    Offset toScreen(double nx, double ny) => Offset(c.dx + nx * r, c.dy - ny * r);

    final first = toScreen(clipped.first.$1, clipped.first.$2);
    path.moveTo(first.dx, first.dy);

    for (var i = 0; i < clipped.length; i++) {
      final cur = clipped[i];
      final next = clipped[(i + 1) % clipped.length];
      // When two consecutive points lie on the horizon rim, trace the circular limb arc between them.
      if (cur.$3 && next.$3) {
        final a1 = math.atan2(-cur.$2, cur.$1);
        final a2 = math.atan2(-next.$2, next.$1);
        var dAngle = a2 - a1;
        while (dAngle > math.pi) {
          dAngle -= math.pi * 2;
        }
        while (dAngle < -math.pi) {
          dAngle += math.pi * 2;
        }
        final steps = math.max(2, (dAngle.abs() * 14).ceil());
        for (var s = 1; s <= steps; s++) {
          final ang = a1 + dAngle * (s / steps);
          path.lineTo(c.dx + math.cos(ang) * r, c.dy + math.sin(ang) * r);
        }
      } else {
        final pt = toScreen(next.$1, next.$2);
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    final globeR = s * 0.31;
    final ringR = s * 0.405;
    final outer = s * 0.49;

    final vOn = Ox.easeInOut.transform(on.value.clamp(0.0, 1.0));
    final vHunt = hunt.value.clamp(0.0, 1.0);
    final vProg = progress.value.clamp(0.0, 1.0);
    final vBurst = burst.value;
    final rotRad = earth.value * math.pi * 2;
    final activeMix = math.max(vOn, vHunt * 0.72);

    // Balanced Dual-Ecliptic Solar System Orbital System centered around the 3D Earth.
    if (Ox.darkMode) {
      final coronaR = outer * 1.04;
      final coronaPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            (vOn > 0.5 ? const Color(0xFF14B8A6) : Ox.blue).withValues(alpha: 0.16 + 0.14 * activeMix),
            const Color(0xFF1D4ED8).withValues(alpha: 0.08 + 0.08 * activeMix),
            Colors.transparent,
          ],
          stops: const [0.30, 0.66, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: coronaR));
      canvas.drawCircle(c, coronaR, coronaPaint);

      final phaseBase = rotRad * 1.1 + spin.value * math.pi * 2;

      // Inner Ecliptic Orbit (tilt -0.28 rad): Mercury & Venus on symmetrical opposite phases.
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-0.28);
      final innerRx = ringR * 0.98;
      final innerRy = ringR * 0.36;
      final innerRect = Rect.fromCenter(center: Offset.zero, width: innerRx * 2, height: innerRy * 2);
      canvas.drawOval(
        innerRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = const Color(0xFF93C5FD).withValues(alpha: 0.24 + 0.18 * activeMix),
      );
      final innerA = phaseBase * 1.35 + 0.55;
      final venusPos = Offset(math.cos(innerA) * innerRx, math.sin(innerA) * innerRy);
      final mercuryPos = Offset(math.cos(innerA + math.pi) * innerRx, math.sin(innerA + math.pi) * innerRy);
      canvas.drawCircle(venusPos, 3.0, Paint()..color = const Color(0xFFEAB308));
      canvas.drawCircle(mercuryPos, 2.2, Paint()..color = const Color(0xFFCBD5E1));
      canvas.restore();

      // Outer Ecliptic Orbit (tilt +0.26 rad): Ringed Saturn & Mars on symmetrical opposite phases.
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(0.26);
      final outerRx = ringR * 1.14;
      final outerRy = ringR * 0.42;
      final outerRect = Rect.fromCenter(center: Offset.zero, width: outerRx * 2, height: outerRy * 2);
      canvas.drawOval(
        outerRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.15
          ..shader = SweepGradient(
            colors: [
              const Color(0xFF60A5FA).withValues(alpha: 0.14),
              const Color(0xFF38BDF8).withValues(alpha: 0.44 + 0.24 * activeMix),
              const Color(0xFFF5D08A).withValues(alpha: 0.34 + 0.20 * activeMix),
              const Color(0xFF60A5FA).withValues(alpha: 0.14),
            ],
          ).createShader(outerRect),
      );

      final outerA = phaseBase + 2.35;
      final satPos = Offset(math.cos(outerA) * outerRx, math.sin(outerA) * outerRy);
      canvas.save();
      canvas.translate(satPos.dx, satPos.dy);
      canvas.rotate(-0.32);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 13.5, height: 4.0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xDDF3D8A0),
      );
      canvas.drawCircle(Offset.zero, 3.2, Paint()..color = const Color(0xFFFCE7B2));
      canvas.restore();

      final marsPos = Offset(math.cos(outerA + math.pi) * outerRx, math.sin(outerA + math.pi) * outerRy);
      canvas.drawCircle(marsPos, 2.7, Paint()..color = const Color(0xFFEA580C));
      canvas.restore();
    }
    final accent = retrying ? Ox.warn : (vOn > 0.5 ? Ox.blue : Ox.blueSoft);
    final statusAccent = retrying ? Ox.warn : (vOn > 0.5 ? const Color(0xFF2DD4BF) : Ox.blue);

    // 0. Soft atmospheric halo behind Earth sphere.
    final haloRect = Rect.fromCircle(center: c, radius: globeR * 1.38);
    canvas.drawCircle(
      c,
      globeR * 1.38,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _a(accent, 0.0),
            _a(accent, 0.14 + 0.18 * activeMix),
            _a(accent, 0.0),
          ],
          stops: const [0.58, 0.74, 1.0],
        ).createShader(haloRect),
    );

    // 1. Confirmation shock ring when transitioning to connected.
    if (vBurst > 0 && vBurst < 1) {
      final e = Ox.easeOut.transform(vBurst);
      canvas.drawCircle(
        c,
        globeR + (outer - globeR) * e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 * (1 - e) + 0.6
          ..color = _a(statusAccent, (1 - e) * 0.65),
      );
    }

    // 2. Outer track & Electric Lightning Ring while connecting.
    final ringRect = Rect.fromCircle(center: c, radius: ringR);
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.012
        ..color = Color.lerp(Ox.hairlineSoft, _a(accent, 0.24), math.max(vOn, vHunt))!,
    );
    if (vHunt > 0.02) {
      // Live crackling high-voltage electric arc rotating around the orb while connecting.
      final boltStart = -math.pi / 2 + spin.value * math.pi * 2;
      final boltSweep = math.pi * (0.95 + 0.95 * vProg);
      _drawElectricRing(
        canvas,
        c,
        ringR,
        boltStart,
        boltSweep,
        spin.value,
        accent,
        retrying ? const Color(0xFFFFE4B5) : Ox.blueIce,
        vHunt,
        s,
      );
    } else if (vProg > 0.01) {
      canvas.drawArc(
        ringRect,
        -math.pi / 2,
        math.pi * 2 * vProg,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.022
          ..strokeCap = StrokeCap.round
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.014)
          ..color = _a(statusAccent, 0.42),
      );
      canvas.drawArc(
        ringRect,
        -math.pi / 2,
        math.pi * 2 * vProg,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.016
          ..strokeCap = StrokeCap.round
          ..color = _a(statusAccent, 0.94),
      );
      if (vOn > 0.5) {
        final glintStart = -math.pi / 2 + earth.value * math.pi * 2;
        canvas.drawArc(
          ringRect,
          glintStart,
          math.pi * 0.32,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.014
            ..strokeCap = StrokeCap.round
            ..color = Colors.white.withValues(alpha: 0.72 * vOn),
        );
      }
    }

    // Clean unobstructed 3D Earth sphere (orbital ring removed).

    // 4. 3D Earth Sphere (clipped to exact circle).
    canvas.save();
    final globeRect = Rect.fromCircle(center: c, radius: globeR);
    canvas.clipPath(Path()..addOval(globeRect));

    // 4a. Deep 3D Ocean spherical lighting.
    final oceanHi = Color.lerp(
      const Color(0xFF1E3E68),
      retrying ? const Color(0xFF755218) : const Color(0xFF2186FF),
      activeMix,
    )!;
    final oceanMid = Color.lerp(
      const Color(0xFF0E2038),
      retrying ? const Color(0xFF3E2A0B) : const Color(0xFF0A4AB0),
      activeMix,
    )!;
    final oceanDeep = Color.lerp(
      const Color(0xFF060C16),
      retrying ? const Color(0xFF191005) : const Color(0xFF04142E),
      activeMix,
    )!;
    canvas.drawCircle(
      c,
      globeR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.38, -0.40),
          radius: 1.12,
          colors: [oceanHi, oceanMid, oceanDeep],
          stops: const [0.0, 0.54, 1.0],
        ).createShader(globeRect),
    );

    // 4b. Subtle 3D Latitude parallels & Longitude meridians (front hemisphere only).
    final gridPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = Colors.white.withValues(alpha: 0.08 + 0.06 * vOn);

    for (final lat in const [-60.0, -30.0, 0.0, 30.0, 60.0]) {
      final path = Path();
      var started = false;
      for (var deg = -180; deg <= 180; deg += 5) {
        final (nx, ny, nz) = _projectUnit(lat, deg.toDouble(), rotRad);
        if (nz >= 0) {
          final px = c.dx + nx * globeR;
          final py = c.dy - ny * globeR;
          if (!started) {
            path.moveTo(px, py);
            started = true;
          } else {
            path.lineTo(px, py);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(path, gridPaint);
    }

    for (var m = 0; m < 12; m++) {
      final lon = m * 30.0;
      final path = Path();
      var started = false;
      for (var lat = -84; lat <= 84; lat += 6) {
        final (nx, ny, nz) = _projectUnit(lat.toDouble(), lon, rotRad);
        if (nz >= 0) {
          final px = c.dx + nx * globeR;
          final py = c.dy - ny * globeR;
          if (!started) {
            path.moveTo(px, py);
            started = true;
          } else {
            path.lineTo(px, py);
          }
        } else {
          started = false;
        }
      }
      canvas.drawPath(path, gridPaint);
    }

    // 4c. High-resolution 3D Horizon-Wrapped Continents.
    final landHi = Color.lerp(
      const Color(0xFF3E5F82),
      retrying ? const Color(0xFFE9AD52) : const Color(0xFF34D399),
      vOn,
    )!;
    final landLo = Color.lerp(
      const Color(0xFF233850),
      retrying ? const Color(0xFFA86F20) : const Color(0xFF148A78),
      vOn,
    )!;
    final landTop = Color.lerp(landHi, const Color(0xFF5CB0FF), vHunt * (1 - vOn))!;
    final landBot = Color.lerp(landLo, const Color(0xFF2162B8), vHunt * (1 - vOn))!;

    final landPaint = Paint()
      ..style = PaintingStyle.fill
      ..shader = RadialGradient(
        center: const Alignment(-0.35, -0.35),
        radius: 1.05,
        colors: [landTop.withValues(alpha: 0.94), landBot.withValues(alpha: 0.88)],
      ).createShader(globeRect);

    final coastPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: 0.20 + 0.18 * vOn);

    for (final poly in _continents) {
      final path = _buildContinentPath(poly, rotRad, c, globeR);
      if (path == null) continue;
      canvas.drawPath(path, landPaint);
      canvas.drawPath(path, coastPaint);
    }

    // 4d. Subtle atmospheric cloud wisps drifting slightly faster than Earth rotation.
    if (activeMix > 0.1) {
      final cloudPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = globeR * 0.055
        ..color = Colors.white.withValues(alpha: 0.09 * activeMix);
      final cloudRot = rotRad * 1.15;
      for (final band in const [(26.0, -40.0, 22.0), (-18.0, 65.0, 128.0), (48.0, 110.0, 165.0)]) {
        final path = Path();
        var started = false;
        for (var lon = band.$2; lon <= band.$3; lon += 4) {
          final (nx, ny, nz) = _projectUnit(band.$1, lon, cloudRot);
          if (nz > 0.08) {
            final px = c.dx + nx * globeR;
            final py = c.dy - ny * globeR;
            if (!started) {
              path.moveTo(px, py);
              started = true;
            } else {
              path.lineTo(px, py);
            }
          } else {
            started = false;
          }
        }
        canvas.drawPath(path, cloudPaint);
      }
    }

    // 4e. Spherical terminator shadow, sunlit specular reflection & Fresnel atmospheric inner rim.
    canvas.drawCircle(
      c,
      globeR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.44, -0.46),
          radius: 0.98,
          colors: [
            Colors.white.withValues(alpha: 0.22 + 0.10 * vOn),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.48),
          ],
          stops: const [0.0, 0.46, 1.0],
        ).createShader(globeRect),
    );
    canvas.drawCircle(
      c,
      globeR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            _a(Ox.blueIce, 0.14 + 0.16 * activeMix),
            _a(statusAccent, 0.36 + 0.24 * activeMix),
          ],
          stops: const [0.76, 0.91, 1.0],
        ).createShader(globeRect),
    );
    // 4e. Subtle glowing city-light hubs rotating with the globe when connected.
    if (vOn > 0.15) {
      const hubs = <(double, double)>[
        (50.1, 8.7),   // Frankfurt
        (52.4, 4.9),   // Amsterdam
        (51.5, -0.1),  // London
        (40.7, -74.0), // New York
        (37.7, -122.4),// San Francisco
        (35.7, 139.7), // Tokyo
        (1.35, 103.8), // Singapore
        (48.8, 2.35),  // Paris
        (59.3, 18.1),  // Stockholm
        (47.4, 8.5),   // Zurich
      ];
      final hubGlow = Paint()
        ..color = _a(statusAccent, 0.55 * vOn)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.012);
      final hubCore = Paint()..color = Colors.white.withValues(alpha: 0.9 * vOn);
      for (final (latDeg, lonDeg) in hubs) {
        final lat = latDeg * math.pi / 180.0;
        final lon = lonDeg * math.pi / 180.0 + rotRad;
        final z = math.cos(lat) * math.cos(lon);
        if (z > 0.12) {
          final px = c.dx + globeR * math.cos(lat) * math.sin(lon);
          final py = c.dy - globeR * math.sin(lat);
          final pos = Offset(px, py);
          final fade = ((z - 0.12) / 0.88).clamp(0.0, 1.0);
          canvas.drawCircle(pos, s * (0.012 + 0.008 * fade), hubGlow);
          canvas.drawCircle(pos, s * 0.0045 * (0.6 + 0.4 * fade), hubCore);
        }
      }
    }

    // 4f. Specular solar highlight & deep 3D terminator crescent shadow.
    canvas.drawCircle(
      c,
      globeR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.46, -0.48),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: 0.22 + 0.12 * activeMix),
            Colors.white.withValues(alpha: 0.04),
            Colors.transparent,
          ],
          stops: const [0.0, 0.34, 0.72],
        ).createShader(globeRect),
    );
    canvas.drawCircle(
      c,
      globeR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.34),
          radius: 1.12,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.18),
            Colors.black.withValues(alpha: 0.58),
          ],
          stops: const [0.46, 0.78, 1.0],
        ).createShader(globeRect),
    );

    canvas.restore();

    // 4g. Crisp outer atmospheric Fresnel rim glow around the Earth sphere.
    canvas.drawCircle(
      c,
      globeR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.013
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.016)
        ..color = _a(statusAccent, 0.35 + 0.38 * activeMix),
    );

    // 5. Electric spark head when connecting, or subtle glowing node when connected.
    final satAngle = vHunt > 0.02 ? (-math.pi / 2 + spin.value * math.pi * 2 + math.pi * (0.95 + 0.95 * vProg)) : (-math.pi / 4);
    final satPos = Offset(c.dx + math.cos(satAngle) * ringR, c.dy + math.sin(satAngle) * ringR);
    if (vOn > 0.3 || vHunt > 0.05) {
      canvas.drawCircle(
        satPos,
        s * (vHunt > 0.05 ? 0.068 : 0.048),
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: vHunt > 0.05 ? 0.85 : 0.55),
              _a(Ox.blueIce, 0.55),
              _a(accent, 0.0),
            ],
            stops: const [0.0, 0.42, 1.0],
          ).createShader(Rect.fromCircle(center: satPos, radius: s * 0.068)),
      );
    }
    canvas.drawCircle(
      satPos,
      s * 0.022,
      Paint()..color = vOn > 0.5 || vHunt > 0.05 ? Colors.white : const Color(0xFF98A2B3),
    );
  }

  /// Draws a sleek, simple electric border loader arc riding tightly along [radius].
  void _drawElectricRing(
    Canvas canvas,
    Offset center,
    double radius,
    double startAngle,
    double sweepAngle,
    double phase,
    Color outerColor,
    Color midColor,
    double intensity,
    double size,
  ) {
    final segments = math.max(36, (sweepAngle * 26).round());
    final t = phase * math.pi * 16.0;
    final amp = size * 0.011 * intensity;

    final path = Path();
    for (var i = 0; i <= segments; i++) {
      final u = i / segments;
      final ang = startAngle + sweepAngle * u;
      final env = math.sin(u * math.pi);
      final ripple = (math.sin(ang * 14.0 + t) * 0.65 +
              math.sin(ang * 29.0 - t * 1.4) * 0.35) *
          amp *
          env;
      final r = radius + ripple;
      final px = center.dx + math.cos(ang) * r;
      final py = center.dy + math.sin(ang) * r;
      if (i == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }

    // Soft electric border bloom
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.028
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.014)
        ..color = _a(outerColor, 0.38 * intensity),
    );
    // Clean electric border filament
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.014
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _a(midColor, 0.85 * intensity),
    );
    // Crisp white inner core
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = size * 0.006
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.94 * intensity),
    );
  }

  @override
  bool shouldRepaint(covariant _EarthOrbPainter old) => old.retrying != retrying;
}
