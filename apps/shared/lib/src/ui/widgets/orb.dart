import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Signature OryvexVPN flagship power button:
/// - Clean, iconic VPN silhouette (zero cluttered clock ticks) with a machined obsidian-glass core,
///   concentric energy halo rings, and a top-arc specular bevel highlight.
/// - Idle: calm electric-blue breathing halo with a bold centered power glyph.
/// - Connecting: silky liquid-electric SweepGradient comet ring + dual phase-offset outward ripples.
/// - Connected: solid emerald perimeter lock with ambient green shield halo and verified power state.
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

class _ConnectOrbState extends State<ConnectOrb> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2100));
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3000));

  late final Listenable _painterTick = Listenable.merge(<Listenable>[_spin, _pulse, _breath]);
  late final Listenable _iconTick = Listenable.merge(<Listenable>[_pulse, _breath]);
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
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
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
        CoreState.connected => Ox.ok,
        CoreState.stopping => Ox.warn,
        _ => const Color(0xFF0A6CFF),
      };

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final connected = widget.state == CoreState.connected;
    final stopping = widget.state == CoreState.stopping;
    final busy = widget.state.busy || stopping;
    final s = widget.size;
    final coreSize = s * 0.66;

    return RepaintBoundary(
      child: MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.92 : (_hovered ? 1.038 : 1.0),
          duration: _pressed ? const Duration(milliseconds: 110) : const Duration(milliseconds: 260),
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
                    painter: _VpnPowerPainter(
                      repaint: _painterTick,
                      accent: accent,
                      connected: connected,
                      stopping: stopping,
                      busy: busy,
                      hovered: _hovered,
                      spinAnim: _spin,
                      pulseAnim: _pulse,
                      breathAnim: _breath,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  width: coreSize,
                  height: coreSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: const Alignment(0, -0.45),
                      radius: 0.95,
                      colors: connected
                          ? <Color>[
                              accent.withValues(alpha: 0.30),
                              const Color(0xFF061E12),
                              const Color(0xFF020906),
                            ]
                          : stopping
                              ? <Color>[
                                  accent.withValues(alpha: 0.24),
                                  const Color(0xFF1F1607),
                                  const Color(0xFF0A0703),
                                ]
                              : busy
                                  ? const <Color>[
                                      Color(0xFF14387A),
                                      Color(0xFF071734),
                                      Color(0xFF020712),
                                    ]
                                  : (_hovered
                                      ? const <Color>[
                                          Color(0xFF142D5E),
                                          Color(0xFF08142B),
                                          Color(0xFF020610),
                                        ]
                                      : const <Color>[
                                          Color(0xFF0E2042),
                                          Color(0xFF060E1E),
                                          Color(0xFF020409),
                                        ]),
                    ),
                    border: Border.all(
                      color: connected
                          ? accent.withValues(alpha: 0.90)
                          : stopping
                              ? accent.withValues(alpha: 0.80)
                              : (busy
                                  ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
                                  : (_hovered
                                      ? const Color(0xFF3B82F6)
                                      : const Color(0xFF0A6CFF).withValues(alpha: 0.58))),
                      width: (connected || busy) ? 2.2 : 1.8,
                    ),
                  ),
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _iconTick,
                      builder: (_, child) {
                        final wave = math.sin(_pulse.value * math.pi * 2);
                        final scale = busy
                            ? 0.95 + 0.055 * wave
                            : 0.985 + 0.025 * _breath.value;
                        return Transform.scale(scale: scale, child: child);
                      },
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 320),
                        reverseDuration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutQuart,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.78, end: 1.0).animate(anim),
                            child: child,
                          ),
                        ),
                        child: Icon(
                          Icons.power_settings_new_rounded,
                          key: ValueKey<CoreState>(widget.state),
                          size: s * 0.30,
                          color: connected
                              ? accent
                              : stopping
                                  ? accent
                                  : (busy
                                      ? const Color(0xFFBAE6FD)
                                      : (_hovered
                                          ? const Color(0xFFE0F2FE)
                                          : const Color(0xFF60A5FA))),
                        ),
                      ),
                    ),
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

class _VpnPowerPainter extends CustomPainter {
  _VpnPowerPainter({
    required super.repaint,
    required this.accent,
    required this.connected,
    required this.stopping,
    required this.busy,
    required this.hovered,
    required this.spinAnim,
    required this.pulseAnim,
    required this.breathAnim,
  });

  final Color accent;
  final bool connected;
  final bool stopping;
  final bool busy;
  final bool hovered;
  final Animation<double> spinAnim;
  final Animation<double> pulseAnim;
  final Animation<double> breathAnim;

  @override
  void paint(Canvas canvas, Size size) {
    final spin = spinAnim.value;
    final pulse = pulseAnim.value;
    final breath = Curves.easeInOutSine.transform(breathAnim.value);
    final c = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 4.0;
    final ringR = outerR - 11.0;
    final coreR = size.width * 0.33;

    // 1. Soft radial ambient aura behind the power button (zero BoxShadow)
    final auraAlpha = connected
        ? 0.16 + 0.06 * breath
        : (busy ? 0.20 : (hovered ? 0.18 : 0.08 + 0.07 * breath));
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          accent.withValues(alpha: auraAlpha),
          accent.withValues(alpha: auraAlpha * 0.35),
          accent.withValues(alpha: 0.0),
        ],
        stops: const <double>[0.45, 0.78, 1.0],
      ).createShader(Rect.fromCircle(center: c, radius: outerR + 2));
    canvas.drawCircle(c, outerR + 2, auraPaint);

    // 2. Machined outer bezel well ring
    canvas.drawCircle(
      c,
      ringR,
      Paint()
        ..color = connected
            ? accent.withValues(alpha: 0.14)
            : const Color(0xFF0A1428).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10.0,
    );

    // Crisp outer hairline ring
    canvas.drawCircle(
      c,
      ringR + 5.0,
      Paint()
        ..color = connected
            ? accent.withValues(alpha: 0.36)
            : (busy
                ? const Color(0xFF38BDF8).withValues(alpha: 0.30)
                : const Color(0xFF1A2D52).withValues(alpha: hovered ? 0.85 : 0.55))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final rect = Rect.fromCircle(center: c, radius: ringR);

    if (connected) {
      // Solid emerald lock ring + gentle breathing outer halo wave
      canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..color = accent.withValues(alpha: 0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );
      final haloR = ringR + 5.0 + breath * 6.0;
      canvas.drawCircle(
        c,
        haloR,
        Paint()
          ..color = accent.withValues(alpha: (1.0 - breath) * 0.28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    } else if (busy) {
      // Dual phase-offset smooth expanding energy ripples (zero loop snap)
      for (final offset in const <double>[0.0, 0.5]) {
        final phase = (pulse + offset) % 1.0;
        final eased = Curves.easeOutCubic.transform(phase);
        final waveAlpha = math.sin(phase * math.pi) * 0.34;
        final waveR = coreR + 4.0 + eased * (outerR - coreR);
        canvas.drawCircle(
          c,
          waveR,
          Paint()
            ..color = (stopping ? accent : const Color(0xFF38BDF8)).withValues(alpha: waveAlpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }

      // Silky liquid-electric SweepGradient comet arc gliding around the button rim
      final headAngle = -math.pi / 2 + spin * math.pi * 2;
      const sweep = math.pi * 1.25;
      final start = headAngle - sweep;
      final sweepColors = stopping
          ? <Color>[
              accent.withValues(alpha: 0.0),
              accent.withValues(alpha: 0.55),
              accent,
              const Color(0xFFFFFBEB),
            ]
          : const <Color>[
              Color(0x000A6CFF),
              Color(0x880A6CFF),
              Color(0xFF38BDF8),
              Color(0xFFF0F9FF),
            ];
      final shader = SweepGradient(
        startAngle: 0.0,
        endAngle: sweep,
        colors: sweepColors,
        stops: const <double>[0.0, 0.42, 0.86, 1.0],
        transform: GradientRotation(start),
      ).createShader(rect);

      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round,
      );

      // Luminous leading energy orb at comet head
      final tip = Offset(c.dx + math.cos(headAngle) * ringR, c.dy + math.sin(headAngle) * ringR);
      final headColor = stopping ? accent : const Color(0xFF38BDF8);
      canvas.drawCircle(tip, 6.2, Paint()..color = headColor.withValues(alpha: 0.22));
      canvas.drawCircle(tip, 3.6, Paint()..color = headColor.withValues(alpha: 0.55));
      canvas.drawCircle(tip, 2.1, Paint()..color = const Color(0xFFF8FAFC));
    } else {
      // Idle: iconic clean VPN ring with subtle electric-blue breathing highlight
      canvas.drawCircle(
        c,
        ringR,
        Paint()
          ..color = const Color(0xFF0A6CFF).withValues(alpha: hovered ? 0.65 : 0.28 + 0.22 * breath)
          ..style = PaintingStyle.stroke
          ..strokeWidth = hovered ? 2.6 : 2.0,
      );

      // Subtle top-arc specular glass crescent (unique OryvexVPN signature)
      final specRect = Rect.fromCircle(center: c, radius: coreR + 3.5);
      canvas.drawArc(
        specRect,
        -math.pi * 0.78,
        math.pi * 0.56,
        false,
        Paint()
          ..color = const Color(0xFF93C5FD).withValues(alpha: hovered ? 0.45 : 0.22 + 0.14 * breath)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_VpnPowerPainter old) =>
      old.accent != accent ||
      old.connected != connected ||
      old.stopping != stopping ||
      old.busy != busy ||
      old.hovered != hovered;
}
