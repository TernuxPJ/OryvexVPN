import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Shared in-memory cache of decoded NASA-style planet textures bundled in
/// `packages/oryvex_shared/assets/planets/*.png`.
class _PlanetSpriteCache {
  static const List<String> _names = <String>[
    'sun',
    'mercury',
    'venus',
    'earth',
    'mars',
    'jupiter',
    'saturn',
    'uranus',
    'neptune',
  ];

  static final Map<String, ui.Image> images = <String, ui.Image>{};
  static Future<void>? _loading;

  static Future<void> ensureLoaded() {
    if (images.length == _names.length) return Future<void>.value();
    return _loading ??= _loadAll();
  }

  static Future<void> _loadAll() async {
    for (final name in _names) {
      if (images.containsKey(name)) continue;
      try {
        final data = await rootBundle.load('packages/oryvex_shared/assets/planets/$name.png');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        images[name] = frame.image;
      } catch (_) {
        // Fallback vector shading handles missing frames gracefully.
      }
    }
  }
}

/// Natural, smoothly animated Solar-System backdrop for OryvexVPN.
/// Renders deep-space nebula dust, multi-temperature twinkling stars, crisp
/// tilted elliptical orbital tracks, and 3D sun-lit planets gliding naturally
/// along their real orbital paths behind the matte obsidian UI.
class CosmicUniverseBackground extends StatefulWidget {
  const CosmicUniverseBackground({super.key, required this.child});

  final Widget child;

  @override
  State<CosmicUniverseBackground> createState() => _CosmicUniverseBackgroundState();
}

class _CosmicUniverseBackgroundState extends State<CosmicUniverseBackground>
    with SingleTickerProviderStateMixin {
  // Smooth continuous 120-second master orbital cycle (seamless wrap for integer speeds).
  late final AnimationController _orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 120),
  );

  @override
  void initState() {
    super.initState();
    _PlanetSpriteCache.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final active = Ox.darkMode && !context.reduceMotion;
    if (active) {
      if (!_orbit.isAnimating) _orbit.repeat();
    } else {
      _orbit.stop();
    }
  }

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    if (!Ox.darkMode) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SolarGalaxyPainter(
                  phase: _orbit,
                  palette: Ox.palette,
                  sprites: _PlanetSpriteCache.images,
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _Star {
  const _Star(this.x, this.y, this.r, this.twinkleOffset, this.twinkleSpeed, this.alpha, this.tint);
  final double x;
  final double y;
  final double r;
  final double twinkleOffset;
  final double twinkleSpeed;
  final double alpha;
  final Color tint;
}

class _OrbitSpec {
  const _OrbitSpec({
    required this.key,
    required this.rxFactor,
    required this.ryFactor,
    required this.radius,
    required this.speed,
    required this.startAngle,
    required this.fallbackColor,
    this.sizeScale = 1.0,
    this.opacity = 0.88,
    this.hasMoon = false,
  });

  final String key;
  final double rxFactor;
  final double ryFactor;
  final double radius;
  final double speed;
  final double startAngle;
  final Color fallbackColor;
  final double sizeScale;
  final double opacity;
  final bool hasMoon;
}

class _SolarGalaxyPainter extends CustomPainter {
  _SolarGalaxyPainter({
    required this.phase,
    required this.palette,
    required this.sprites,
  }) : super(repaint: phase);

  final Animation<double> phase;
  final int palette;
  final Map<String, ui.Image> sprites;

  static final List<_Star> _stars = _generateStars();

  static const List<_OrbitSpec> _planets = <_OrbitSpec>[
    _OrbitSpec(key: 'mercury', rxFactor: 0.19, ryFactor: 0.13, radius: 5.2, speed: 6.0, startAngle: 0.45, fallbackColor: Color(0xFF9CA3AF), opacity: 0.72),
    _OrbitSpec(key: 'venus',   rxFactor: 0.29, ryFactor: 0.20, radius: 8.8, speed: 4.0, startAngle: 5.55, fallbackColor: Color(0xFFE0A958), opacity: 0.78),
    _OrbitSpec(key: 'earth',   rxFactor: 0.41, ryFactor: 0.28, radius: 11.5, speed: 3.0, startAngle: 0.88, fallbackColor: Color(0xFF3B82F6), opacity: 0.84, hasMoon: true),
    _OrbitSpec(key: 'mars',    rxFactor: 0.53, ryFactor: 0.36, radius: 8.2, speed: 2.0, startAngle: 5.88, fallbackColor: Color(0xFFD96443), opacity: 0.78),
    _OrbitSpec(key: 'jupiter', rxFactor: 0.69, ryFactor: 0.47, radius: 19.5, speed: 1.0, startAngle: 0.32, fallbackColor: Color(0xFFC89162), opacity: 0.80),
    _OrbitSpec(key: 'saturn',  rxFactor: 0.84, ryFactor: 0.57, radius: 15.5, speed: 1.0, startAngle: 1.18, fallbackColor: Color(0xFFD8B071), sizeScale: 1.78, opacity: 0.82),
    _OrbitSpec(key: 'uranus',  rxFactor: 0.98, ryFactor: 0.66, radius: 11.8, speed: 1.0, startAngle: 5.38, fallbackColor: Color(0xFF69BDD0), sizeScale: 1.36, opacity: 0.74),
    _OrbitSpec(key: 'neptune', rxFactor: 1.12, ryFactor: 0.75, radius: 12.6, speed: 1.0, startAngle: 0.64, fallbackColor: Color(0xFF3B6FD8), opacity: 0.76),
  ];

  static List<_Star> _generateStars() {
    final rng = math.Random(20261202);
    const tints = <Color>[
      Color(0xFFF8FAFC), // crisp white
      Color(0xFFDBEAFE), // cool blue-white
      Color(0xFFCBD5E1), // soft slate
      Color(0xFFFEF3C7), // warm pale gold
    ];
    return List<_Star>.generate(145, (i) {
      final bright = i % 11 == 0;
      return _Star(
        rng.nextDouble(),
        rng.nextDouble(),
        bright ? (1.15 + rng.nextDouble() * 0.75) : (0.55 + rng.nextDouble() * 0.85),
        rng.nextDouble() * math.pi * 2,
        1.0 + (rng.nextInt(4)).toDouble(),
        bright ? (0.34 + rng.nextDouble() * 0.36) : (0.12 + rng.nextDouble() * 0.28),
        tints[rng.nextInt(tints.length)],
      );
    });
  }

  /// Evaluates a point on a tilted ellipse around [center].
  Offset _orbitPoint(Offset center, double rx, double ry, double angle, double tiltRad) {
    final lx = math.cos(angle) * rx;
    final ly = math.sin(angle) * ry;
    final c = math.cos(tiltRad);
    final s = math.sin(tiltRad);
    return Offset(
      center.dx + lx * c - ly * s,
      center.dy + lx * s + ly * c,
    );
  }

  void _drawNaturalPlanet(
    Canvas canvas,
    String key,
    Offset center,
    Offset sunCenter,
    double radius,
    Color fallbackColor, {
    double sizeScale = 1.0,
    double opacity = 0.84,
  }) {
    final img = sprites[key];
    final drawR = radius * sizeScale;

    if (img != null) {
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final dst = Rect.fromCircle(center: center, radius: drawR);
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, opacity);
      canvas.drawImageRect(img, src, dst, paint);
    } else {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = fallbackColor.withValues(alpha: opacity),
      );
    }

    // Natural directional sun-side shading (soft dark crescent away from the Sun)
    if (key != 'sun' && sizeScale <= 1.1) {
      final sunDir = sunCenter - center;
      final dist = sunDir.distance;
      if (dist > 1.0) {
        final nx = sunDir.dx / dist;
        final ny = sunDir.dy / dist;
        final shadowRect = Rect.fromCircle(center: center, radius: radius);
        final shadePaint = Paint()
          ..shader = LinearGradient(
            begin: Alignment(nx, ny),
            end: Alignment(-nx, -ny),
            colors: <Color>[
              const Color(0x18FFFFFF),
              const Color(0x00000000),
              const Color(0x7004070E),
            ],
            stops: const <double>[0.0, 0.48, 1.0],
          ).createShader(shadowRect);
        canvas.drawCircle(center, radius, shadePaint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = phase.value * math.pi * 2;
    final scale = (math.min(w, h) / 420.0).clamp(0.76, 1.32);
    final diag = math.sqrt(w * w + h * h);

    // 1. Deep natural space obsidian-indigo backdrop
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF06080D),
            Color(0xFF0A101D),
            Color(0xFF070B14),
            Color(0xFF05070B),
          ],
          stops: <double>[0.0, 0.42, 0.78, 1.0],
        ).createShader(Offset.zero & size),
    );

    // 2. Ultra-subtle diagonal Milky Way cosmic dust band (natural depth, zero neon)
    canvas.save();
    canvas.translate(w * 0.55, h * 0.48);
    canvas.rotate(-0.46);
    final bandRect = Rect.fromCenter(center: Offset.zero, width: diag * 1.25, height: h * 0.34);
    canvas.drawOval(
      bandRect,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[
            Color(0x104B6CB7),
            Color(0x07263A63),
            Color(0x00000000),
          ],
          stops: <double>[0.0, 0.52, 1.0],
        ).createShader(bandRect),
    );
    canvas.restore();

    // 3. Multi-temperature gently twinkling starfield with subtle cosmic drift
    final starPaint = Paint()..style = PaintingStyle.fill;
    for (final s in _stars) {
      final tw = 0.58 + 0.42 * math.sin(t * s.twinkleSpeed + s.twinkleOffset);
      final sx = ((s.x + phase.value * 0.015 * (s.r * 0.5)) % 1.0) * w;
      final sy = s.y * h;
      starPaint.color = s.tint.withValues(alpha: (s.alpha * tw).clamp(0.04, 0.80));
      canvas.drawCircle(Offset(sx, sy), s.r, starPaint);
    }

    // 4. Occasional, ultra-subtle distant shooting star (1 brief streak per ~15s)
    final meteorCycle = (phase.value * 8.0) % 1.0;
    if (meteorCycle < 0.065) {
      final p = meteorCycle / 0.065;
      final alpha = math.sin(p * math.pi) * 0.38;
      final start = Offset(w * (0.68 - p * 0.24), h * (0.14 + p * 0.14));
      final tail = Offset(start.dx + 44 * scale, start.dy - 26 * scale);
      final streakPaint = Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: <Color>[
            Color.fromRGBO(226, 232, 240, alpha),
            const Color(0x00E2E8F0),
          ],
        ).createShader(Rect.fromPoints(start, tail));
      canvas.drawLine(start, tail, streakPaint);
    }

    // 5. Tilted Elliptical Solar-System Orbits anchored gracefully off the mid-left edge
    final sunAnchor = Offset(-w * 0.04, h * 0.42);
    const orbitTilt = -0.22; // gentle natural inclination

    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = const Color(0xFF93C5FD).withValues(alpha: 0.075);

    for (final spec in _planets) {
      final rx = diag * spec.rxFactor;
      final ry = diag * spec.ryFactor;
      canvas.save();
      canvas.translate(sunAnchor.dx, sunAnchor.dy);
      canvas.rotate(orbitTilt);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), orbitPaint);
      canvas.restore();
    }

    // 6. Warm natural Sun with soft atmospheric corona
    final coronaR = 72.0 * scale;
    canvas.drawCircle(
      sunAnchor,
      coronaR,
      Paint()
        ..shader = const RadialGradient(
          colors: <Color>[
            Color(0x28F59E0B),
            Color(0x10EA580C),
            Color(0x00000000),
          ],
          stops: <double>[0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: sunAnchor, radius: coronaR)),
    );
    _drawNaturalPlanet(
      canvas,
      'sun',
      sunAnchor,
      sunAnchor,
      27.0 * scale,
      const Color(0xFFF59E0B),
      opacity: 0.86,
    );

    // 7. All 8 Planets smoothly orbiting along their exact elliptical tracks
    for (final spec in _planets) {
      final rx = diag * spec.rxFactor;
      final ry = diag * spec.ryFactor;
      final angle = spec.startAngle + t * spec.speed;
      final pos = _orbitPoint(sunAnchor, rx, ry, angle, orbitTilt);

      // Skip drawing planets currently far outside the viewport for performance
      if (pos.dx < -90 || pos.dx > w + 90 || pos.dy < -90 || pos.dy > h + 90) {
        continue;
      }

      final r = spec.radius * scale;
      _drawNaturalPlanet(
        canvas,
        spec.key,
        pos,
        sunAnchor,
        r,
        spec.fallbackColor,
        sizeScale: spec.sizeScale,
        opacity: spec.opacity,
      );

      // Earth's orbiting Moon on its own subtle ellipse
      if (spec.hasMoon) {
        final moonOrbit = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6
          ..color = const Color(0x22CBD5E1);
        canvas.drawOval(
          Rect.fromCenter(center: pos, width: 38 * scale, height: 22 * scale),
          moonOrbit,
        );
        final moonAngle = t * 14.0;
        final moonPos = pos + Offset(math.cos(moonAngle) * 19 * scale, math.sin(moonAngle) * 11 * scale);
        canvas.drawCircle(moonPos, 2.3 * scale, Paint()..color = const Color(0xCCE2E8F0));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SolarGalaxyPainter old) =>
      old.palette != palette || old.sprites.length != sprites.length;
}
