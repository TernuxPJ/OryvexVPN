import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Material-3-Expressive 10-lobed scalloped Connect button styled in OryvexVPN's
/// Carbon-Black & Electric Royal Blue palette:
/// - Smooth 10-petal organic scalloped silhouette with subtle orbital ring behind it.
/// - Displays the live connection timer (`MM:SS` / `H:MM:SS`) in crisp bold white
///   center typography when connected.
/// - Smooth rotation + orbital progress arc while connecting; zero idle 60fps loops
///   (uses a lightweight 1-second timer for the connected clock).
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

class _ConnectOrbState extends State<ConnectOrb>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 5200));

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
    _syncTimers();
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
      _syncTimers();
    }
  }

  void _syncTimers() {
    if (_appVisible && _isBusy) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      if (_spin.isAnimating) _spin.stop();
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
    final scale = _pressed ? 0.93 : (_hovered && enabled ? 1.03 : 1.0);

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
                          animation: _spin,
                          builder: (context, _) {
                            return CustomPaint(
                              size: Size.square(widget.size),
                              painter: _ScallopedOrbPainter(
                                state: widget.state,
                                progress: smoothProgress,
                                spinPhase: _spin.value,
                                hovered: _hovered,
                                darkMode: Ox.darkMode,
                              ),
                            );
                          },
                        ),
                      ),
                      _buildCenterContent(connected: connected, busy: busy, progress: smoothProgress),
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
            Shadow(color: Color(0x40050A18), blurRadius: 8, offset: Offset(0, 2)),
          ],
        ),
      );
    }

    if (busy) {
      final pct = (progress * 100).round();
      final isStopping = widget.state == CoreState.stopping;
      final text = isStopping
          ? '...'
          : (pct > 0 ? '$pct%' : '...');
      return Column(
        key: ValueKey<CoreState>(widget.state),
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

    // Stopped (idle): crisp white power icon + CONNECT caption inside carbon-blue scallop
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

class _ScallopedOrbPainter extends CustomPainter {
  const _ScallopedOrbPainter({
    required this.state,
    required this.progress,
    required this.spinPhase,
    required this.hovered,
    required this.darkMode,
  });

  final CoreState state;
  final double progress;
  final double spinPhase;
  final bool hovered;
  final bool darkMode;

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

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 4;
    final orbitR = outerR * 0.87;
    final baseR = outerR * 0.82;
    const amp = 0.125;

    final connected = state == CoreState.connected;
    final busy = state == CoreState.starting ||
        state == CoreState.connecting ||
        state == CoreState.reconnecting ||
        state == CoreState.stopping;
    final stopping = state == CoreState.stopping;

    // 1. Subtle thin orbital ring behind the scalloped badge (matches reference aesthetic)
    final orbitColor = connected
        ? const Color(0xFF60A5FA).withValues(alpha: 0.34)
        : (busy
            ? const Color(0xFF3B82F6).withValues(alpha: 0.28)
            : (darkMode
                ? const Color(0xFF3B82F6).withValues(alpha: hovered ? 0.36 : 0.20)
                : const Color(0xFF2563EB).withValues(alpha: hovered ? 0.34 : 0.18)));
    canvas.drawCircle(
      center,
      orbitR,
      Paint()
        ..color = orbitColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    // 2. Animated progress sweep on the orbital ring while connecting
    if (busy) {
      final rect = Rect.fromCircle(center: center, radius: orbitR);
      final sweepAngle = progress > 0.04
          ? (math.pi * 2 * progress.clamp(0.10, 0.96))
          : (math.pi * 0.65);
      final startAngle = progress > 0.04
          ? (-math.pi / 2)
          : (-math.pi / 2 + spinPhase * math.pi * 2);

      canvas.drawArc(
        rect,
        startAngle,
        sweepAngle,
        false,
        Paint()
          ..color = stopping ? const Color(0xFFF59E0B) : const Color(0xFF38BDF8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. 10-lobed scalloped path (gently rotates while busy, sits cleanly upright when idle/connected)
    final rotation = busy ? (spinPhase * math.pi * 2 * 0.5) : 0.0;
    final shapePath = _buildScallopedPath(center, baseR, amp, rotation);

    // Soft outer ambient shadow / glow
    final glowColor = connected
        ? const Color(0xFF2563EB).withValues(alpha: hovered ? 0.44 : 0.34)
        : (busy
            ? const Color(0xFF3B82F6).withValues(alpha: 0.30)
            : const Color(0xFF1D4ED8).withValues(alpha: hovered ? 0.28 : 0.16));
    canvas.drawPath(
      shapePath,
      Paint()
        ..color = glowColor
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // 4. Diagonal gradient fill fully matched to OryvexVPN's Black & Blue theme
    final bounds = Rect.fromCircle(center: center, radius: outerR);
    final List<Color> gradColors;
    if (connected) {
      gradColors = const <Color>[
        Color(0xFF1E3A8A),
        Color(0xFF2563EB),
        Color(0xFF38BDF8),
      ];
    } else if (stopping) {
      gradColors = const <Color>[
        Color(0xFF111827),
        Color(0xFF1E293B),
        Color(0xFF334155),
      ];
    } else if (busy) {
      gradColors = const <Color>[
        Color(0xFF172554),
        Color(0xFF1D4ED8),
        Color(0xFF3B82F6),
      ];
    } else {
      gradColors = darkMode
          ? const <Color>[
              Color(0xFF0A1120),
              Color(0xFF102043),
              Color(0xFF1D4ED8),
            ]
          : const <Color>[
              Color(0xFF1E3A8A),
              Color(0xFF2563EB),
              Color(0xFF3B82F6),
            ];
    }

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradColors,
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(bounds)
      ..style = PaintingStyle.fill;
    canvas.drawPath(shapePath, fillPaint);

    // 5. Crisp inner rim highlight along the scalloped edge
    final rimPaint = Paint()
      ..color = connected
          ? const Color(0xFF93C5FD).withValues(alpha: hovered ? 0.65 : 0.45)
          : (busy
              ? const Color(0xFF60A5FA).withValues(alpha: 0.45)
              : const Color(0xFF3B82F6).withValues(alpha: hovered ? 0.62 : 0.36))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawPath(shapePath, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _ScallopedOrbPainter old) {
    return old.state != state ||
        old.progress != progress ||
        old.spinPhase != spinPhase ||
        old.hovered != hovered ||
        old.darkMode != darkMode;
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
