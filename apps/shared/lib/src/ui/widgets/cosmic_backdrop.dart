import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'motion.dart';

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
        // Fallback vector rendering handles missing frames gracefully.
      }
    }
  }
}

/// Full-screen living Multi-Planet Solar-System background for OryvexVPN.
/// Renders crisp 1px orbital arcs, subtle stars, and real high-resolution NASA
/// planet textures (Sun + Mercury, Venus, Earth+Moon, Mars, Jupiter, Saturn,
/// Uranus, Neptune) drifting smoothly behind the UI.
class CosmicUniverseBackground extends StatefulWidget {
  const CosmicUniverseBackground({super.key, required this.child});

  final Widget child;

  @override
  State<CosmicUniverseBackground> createState() => _CosmicUniverseBackgroundState();
}

class _CosmicUniverseBackgroundState extends State<CosmicUniverseBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 56),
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
  const _Star(this.x, this.y, this.r, this.twinkleOffset, this.alpha);
  final double x;
  final double y;
  final double r;
  final double twinkleOffset;
  final double alpha;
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

  static List<_Star> _generateStars() {
    final rng = math.Random(20261130);
    return List<_Star>.generate(110, (_) {
      return _Star(
        rng.nextDouble(),
        rng.nextDouble(),
        0.65 + rng.nextDouble() * 1.15,
        rng.nextDouble() * math.pi * 2,
        0.18 + rng.nextDouble() * 0.42,
      );
    });
  }

  void _drawTexturedPlanet(
    Canvas canvas,
    String key,
    Offset center,
    double radius,
    Color fallbackColor, {
    double sizeScale = 1.0,
    double opacity = 0.92,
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
      return;
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = fallbackColor.withValues(alpha: opacity),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = phase.value * math.pi * 2;
    final scale = (math.min(w, h) / 420.0).clamp(0.75, 1.35);
    final diag = math.sqrt(w * w + h * h);

    // 1. Clean deep-space matte backdrop (no harsh neon fog).
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF060911),
    );

    // 2. Crisp 1px concentric solar-system orbital arcs.
    final sunAnchor = Offset(-w * 0.06, -h * 0.04);
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = const Color(0xFF94A3B8).withValues(alpha: 0.075);
    for (final factor in const <double>[0.22, 0.34, 0.48, 0.62, 0.78, 0.94, 1.10]) {
      canvas.drawCircle(sunAnchor, diag * factor, orbitPaint);
    }

    // 3. Subtle matte stars.
    final starPaint = Paint()..style = PaintingStyle.fill;
    for (final s in _stars) {
      final tw = 0.65 + 0.35 * math.sin(t * 2.0 + s.twinkleOffset);
      starPaint.color = const Color(0xFFCBD5E1).withValues(alpha: s.alpha * tw);
      canvas.drawCircle(Offset(s.x * w, s.y * h), s.r, starPaint);
    }

    Offset drift(double ax, double ay, double amp, double speed, double off) => Offset(
          w * ax + math.cos(t * speed + off) * amp * scale,
          h * ay + math.sin(t * speed + off) * amp * 0.65 * scale,
        );

    // 4. Sun + All 8 Textured Solar System Planets.
    _drawTexturedPlanet(canvas, 'sun', Offset(w * 0.02, h * 0.02), 26 * scale, const Color(0xFFF59E0B), opacity: 0.92);

    _drawTexturedPlanet(canvas, 'mercury', drift(0.16, 0.13, 6, 3.0, 0.4), 6.5 * scale, const Color(0xFF94A3B8));
    _drawTexturedPlanet(canvas, 'venus', drift(0.31, 0.09, 8, 2.0, 1.3), 10.5 * scale, const Color(0xFFD99B43));

    final earthPos = drift(0.07, 0.46, 9, 2.0, 2.1);
    _drawTexturedPlanet(canvas, 'earth', earthPos, 13.0 * scale, const Color(0xFF3B82F6));
    // Earth's Moon
    final moonPos = earthPos + Offset(math.cos(t * 6.0) * 20 * scale, math.sin(t * 6.0) * 11 * scale);
    canvas.drawCircle(moonPos, 2.6 * scale, Paint()..color = const Color(0xFFCBD5E1));

    _drawTexturedPlanet(canvas, 'mars', drift(0.88, 0.24, 8, 2.0, 0.8), 10.0 * scale, const Color(0xFFDC5A3C));
    _drawTexturedPlanet(canvas, 'jupiter', drift(0.92, 0.58, 10, 1.0, 2.9), 22.0 * scale, const Color(0xFFC88B5B));
    _drawTexturedPlanet(canvas, 'saturn', drift(0.76, 0.11, 10, 1.0, 1.7), 18.0 * scale, const Color(0xFFD6AC6A), sizeScale: 1.75);
    _drawTexturedPlanet(canvas, 'uranus', drift(0.11, 0.83, 9, 1.0, 4.1), 13.5 * scale, const Color(0xFF67B7C9), sizeScale: 1.38);
    _drawTexturedPlanet(canvas, 'neptune', drift(0.85, 0.86, 10, 1.0, 5.2), 14.5 * scale, const Color(0xFF3B6FD8));
  }

  @override
  bool shouldRepaint(covariant _SolarGalaxyPainter old) =>
      old.palette != palette || old.sprites.length != sprites.length;
}
