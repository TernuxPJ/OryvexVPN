import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:window_manager/window_manager.dart';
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

/// Low-overhead quantized phase notifier (~24fps) for the slow 120s cosmic drift,
/// cutting background GPU repaint load by >60% while staying visually silky.
class _ThrottledPhase extends ChangeNotifier {
  double _value = 0.0;
  int _lastEmitUs = 0;
  static const int _minIntervalUs = 41000; // ~24fps

  double get value => _value;

  void update(double next) {
    final nowUs = DateTime.now().microsecondsSinceEpoch;
    if (nowUs - _lastEmitUs < _minIntervalUs) return;
    _lastEmitUs = nowUs;
    _value = next;
    notifyListeners();
  }
}

/// Natural, smoothly animated Solar-System backdrop for OryvexVPN.
/// Splits static deep-space & orbital tracks into a cached RepaintBoundary layer
/// and runs a lightweight, lifecycle-aware dynamic layer with zero per-frame
/// shader allocations so desktop and mobile UI stay locked at 60fps.
class CosmicUniverseBackground extends StatefulWidget {
  const CosmicUniverseBackground({super.key, required this.child});

  final Widget child;

  @override
  State<CosmicUniverseBackground> createState() => _CosmicUniverseBackgroundState();
}

class _CosmicUniverseBackgroundState extends State<CosmicUniverseBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver, WindowListener {
  late final AnimationController _orbit = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 120),
  );
  final _ThrottledPhase _throttledPhase = _ThrottledPhase();
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isWindows) windowManager.addListener(this);
    _orbit.addListener(_onTick);
    _PlanetSpriteCache.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _onTick() {
    _throttledPhase.update(_orbit.value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (_appVisible != visible) {
      _appVisible = visible;
      _sync();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    final active = _appVisible && Ox.darkMode && !context.reduceMotion;
    if (active) {
      if (!_orbit.isAnimating) _orbit.repeat();
    } else {
      if (_orbit.isAnimating) _orbit.stop();
    }
  }

  @override
  void onWindowMinimize() {
    _appVisible = false;
    _sync();
  }

  @override
  void onWindowRestore() {
    _appVisible = true;
    _sync();
  }

  @override
  void dispose() {
    if (Platform.isWindows) windowManager.removeListener(this);
    WidgetsBinding.instance.removeObserver(this);
    _orbit.removeListener(_onTick);
    _orbit.dispose();
    _throttledPhase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    if (!Ox.darkMode) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        // Layer 1: Static deep-space gradient, nebula dust, orbital tracks & Sun corona (paints ONCE)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                willChange: false,
                painter: _StaticSpacePainter(
                  palette: Ox.palette,
                  sunImage: _PlanetSpriteCache.images['sun'],
                ),
              ),
            ),
          ),
        ),
        // Layer 2: Lightweight twinkling stars + orbiting planets (throttled ~24fps, zero shader allocs)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _DynamicSolarPainter(
                  phase: _throttledPhase,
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

const double _kOrbitTilt = -0.22;

List<_OrbitSpec> _kPlanets = <_OrbitSpec>[
  _OrbitSpec(key: 'mercury', rxFactor: 0.19, ryFactor: 0.13, radius: 5.2, speed: 6.0, startAngle: 0.45, fallbackColor: Color(0xFF9CA3AF), opacity: 0.72),
  _OrbitSpec(key: 'venus',   rxFactor: 0.29, ryFactor: 0.20, radius: 8.8, speed: 4.0, startAngle: 5.55, fallbackColor: Color(0xFFE0A958), opacity: 0.78),
  _OrbitSpec(key: 'earth',   rxFactor: 0.41, ryFactor: 0.28, radius: 11.5, speed: 3.0, startAngle: 0.88, fallbackColor: Ox.accent, opacity: 0.84, hasMoon: true),
  _OrbitSpec(key: 'mars',    rxFactor: 0.53, ryFactor: 0.36, radius: 8.2, speed: 2.0, startAngle: 5.88, fallbackColor: Color(0xFFD96443), opacity: 0.78),
  _OrbitSpec(key: 'jupiter', rxFactor: 0.69, ryFactor: 0.47, radius: 19.5, speed: 1.0, startAngle: 0.32, fallbackColor: Color(0xFFC89162), opacity: 0.80),
  _OrbitSpec(key: 'saturn',  rxFactor: 0.84, ryFactor: 0.57, radius: 15.5, speed: 1.0, startAngle: 1.18, fallbackColor: Color(0xFFD8B071), sizeScale: 1.78, opacity: 0.82),
  _OrbitSpec(key: 'uranus',  rxFactor: 0.98, ryFactor: 0.66, radius: 11.8, speed: 1.0, startAngle: 5.38, fallbackColor: Color(0xFF69BDD0), sizeScale: 1.36, opacity: 0.74),
  _OrbitSpec(key: 'neptune', rxFactor: 1.12, ryFactor: 0.75, radius: 12.6, speed: 1.0, startAngle: 0.64, fallbackColor: Color(0xFF3B6FD8), opacity: 0.76),
];

/// Cached static background layer: paints ONCE per window resize.
class _StaticSpacePainter extends CustomPainter {
  const _StaticSpacePainter({required this.palette, required this.sunImage});

  final int palette;
  final ui.Image? sunImage;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final scale = (math.min(w, h) / 420.0).clamp(0.76, 1.32);
    final diag = math.sqrt(w * w + h * h);

    // 1. Deep natural space obsidian-indigo backdrop
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Ox.canvas,
            Ox.surfaceTop,
            Ox.surfaceBottom,
            Ox.canvas,
          ],
          stops: const <double>[0.0, 0.42, 0.78, 1.0],
        ).createShader(Offset.zero & size),
    );

    // 2. Subtle diagonal Milky Way cosmic dust band
    canvas.save();
    canvas.translate(w * 0.55, h * 0.48);
    canvas.rotate(-0.46);
    final bandRect = Rect.fromCenter(center: Offset.zero, width: diag * 1.25, height: h * 0.34);
    canvas.drawOval(
      bandRect,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            Ox.accent.withValues(alpha: 0.06),
            Ox.accentDeep.withValues(alpha: 0.03),
            const Color(0x00000000),
          ],
          stops: const <double>[0.0, 0.52, 1.0],
        ).createShader(bandRect),
    );
    canvas.restore();

    // 3. Static tilted elliptical solar-system orbits
    final sunAnchor = Offset(-w * 0.04, h * 0.42);
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..color = Ox.accentHi.withValues(alpha: Ox.activeAccentId == 'steel' ? 0.04 : 0.065);

    canvas.save();
    canvas.translate(sunAnchor.dx, sunAnchor.dy);
    canvas.rotate(_kOrbitTilt);
    for (final spec in _kPlanets) {
      final rx = diag * spec.rxFactor;
      final ry = diag * spec.ryFactor;
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), orbitPaint);
    }
    canvas.restore();

    // 4. Static Sun corona + Sun sprite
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
    final sunR = 27.0 * scale;
    final img = sunImage;
    if (img != null) {
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCircle(center: sunAnchor, radius: sunR),
        Paint()
          ..filterQuality = FilterQuality.low
          ..color = const Color.fromRGBO(255, 255, 255, 0.86),
      );
    } else {
      canvas.drawCircle(sunAnchor, sunR, Paint()..color = const Color(0xDBF59E0B));
    }
  }

  @override
  bool shouldRepaint(covariant _StaticSpacePainter old) =>
      old.palette != palette || old.sunImage != sunImage;
}

/// Ultra-lightweight dynamic layer: pre-allocated Paints, 68 stars, zero per-frame shader allocations.
class _DynamicSolarPainter extends CustomPainter {
  _DynamicSolarPainter({
    required this.phase,
    required this.sprites,
  }) : super(repaint: phase);

  final _ThrottledPhase phase;
  final Map<String, ui.Image> sprites;

  static final List<_Star> _stars = _generateStars();
  static final double _cosTilt = math.cos(_kOrbitTilt);
  static final double _sinTilt = math.sin(_kOrbitTilt);

  final Paint _starPaint = Paint()..style = PaintingStyle.fill;
  final Paint _spritePaint = Paint()..filterQuality = FilterQuality.low;
  final Paint _fallbackPaint = Paint()..style = PaintingStyle.fill;
  final Paint _moonOrbitPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.6
    ..color = const Color(0x22CBD5E1);
  final Paint _moonPaint = Paint()..color = const Color(0xCCE2E8F0);

  static List<_Star> _generateStars() {
    final rng = math.Random(20261202);
    const tints = <Color>[
      Color(0xFFF8FAFC),
      Color(0xFFDBEAFE),
      Color(0xFFCBD5E1),
      Color(0xFFFEF3C7),
    ];
    return List<_Star>.generate(68, (i) {
      final bright = i % 9 == 0;
      return _Star(
        rng.nextDouble(),
        rng.nextDouble(),
        bright ? (1.15 + rng.nextDouble() * 0.70) : (0.60 + rng.nextDouble() * 0.80),
        rng.nextDouble() * math.pi * 2,
        1.0 + (rng.nextInt(3)).toDouble(),
        bright ? (0.34 + rng.nextDouble() * 0.34) : (0.14 + rng.nextDouble() * 0.26),
        tints[rng.nextInt(tints.length)],
      );
    });
  }

  Offset _orbitPoint(Offset center, double rx, double ry, double angle) {
    final lx = math.cos(angle) * rx;
    final ly = math.sin(angle) * ry;
    return Offset(
      center.dx + lx * _cosTilt - ly * _sinTilt,
      center.dy + lx * _sinTilt + ly * _cosTilt,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final pv = phase.value;
    final t = pv * math.pi * 2;
    final scale = (math.min(w, h) / 420.0).clamp(0.76, 1.32);
    final diag = math.sqrt(w * w + h * h);

    // 1. Gently twinkling starfield
    for (final s in _stars) {
      final tw = 0.58 + 0.42 * math.sin(t * s.twinkleSpeed + s.twinkleOffset);
      final sx = ((s.x + pv * 0.015 * (s.r * 0.5)) % 1.0) * w;
      final sy = s.y * h;
      _starPaint.color = s.tint.withValues(alpha: (s.alpha * tw).clamp(0.04, 0.80));
      canvas.drawCircle(Offset(sx, sy), s.r, _starPaint);
    }

    // 2. Orbiting planets (zero shader allocation per frame)
    final sunAnchor = Offset(-w * 0.04, h * 0.42);
    for (final spec in _kPlanets) {
      final rx = diag * spec.rxFactor;
      final ry = diag * spec.ryFactor;
      final angle = spec.startAngle + t * spec.speed;
      final pos = _orbitPoint(sunAnchor, rx, ry, angle);

      if (pos.dx < -90 || pos.dx > w + 90 || pos.dy < -90 || pos.dy > h + 90) {
        continue;
      }

      final r = spec.radius * scale;
      final img = sprites[spec.key];
      if (img != null) {
        final drawR = r * spec.sizeScale;
        _spritePaint.color = Color.fromRGBO(255, 255, 255, spec.opacity);
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCircle(center: pos, radius: drawR),
          _spritePaint,
        );
      } else {
        _fallbackPaint.color = spec.fallbackColor.withValues(alpha: spec.opacity);
        canvas.drawCircle(pos, r, _fallbackPaint);
      }

      if (spec.hasMoon) {
        canvas.drawOval(
          Rect.fromCenter(center: pos, width: 38 * scale, height: 22 * scale),
          _moonOrbitPaint,
        );
        final moonAngle = t * 14.0;
        final moonPos = pos + Offset(math.cos(moonAngle) * 19 * scale, math.sin(moonAngle) * 11 * scale);
        canvas.drawCircle(moonPos, 2.3 * scale, _moonPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DynamicSolarPainter old) =>
      old.sprites.length != sprites.length;
}
