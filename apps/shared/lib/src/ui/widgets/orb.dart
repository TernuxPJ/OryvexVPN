import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';

/// Modern pure Black & Blue flat-matte circular Connect button with dual-arc connecting animation.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.size = 176,
    this.onTap,
  });

  final CoreState state;
  final double progress;
  final double size;
  final VoidCallback? onTap;

  @override
  State<ConnectOrb> createState() => _ConnectOrbState();
}

class _ConnectOrbState extends State<ConnectOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1250));

  bool _pressed = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _syncAnim();
  }

  @override
  void didUpdateWidget(ConnectOrb old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) _syncAnim();
  }

  void _syncAnim() {
    final busy = widget.state.busy || widget.state == CoreState.stopping;
    if (busy) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
      _spin.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Color _accent() => switch (widget.state) {
        CoreState.connected => Ox.ok,
        CoreState.stopping => Ox.warn,
        _ => const Color(0xFF2563EB),
      };

  String _caption() => switch (widget.state) {
        CoreState.connected => 'PROTECTED',
        CoreState.stopping => 'STOPPING',
        CoreState.stopped => 'CONNECT',
        _ => 'CONNECTING',
      };

  @override
  Widget build(BuildContext context) {
    final accent = _accent();
    final connected = widget.state == CoreState.connected;
    final busy = widget.state.busy || widget.state == CoreState.stopping;
    final s = widget.size;
    final innerSize = s * 0.77;

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : (_hovered ? 1.02 : 1.0),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: SizedBox(
            width: s,
            height: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: _spin,
                  builder: (_, __) => CustomPaint(
                    size: Size(s, s),
                    painter: _ConnectRingPainter(
                      accent: accent,
                      track: const Color(0xFF111C33),
                      connected: connected,
                      busy: busy,
                      progress: widget.progress.clamp(0.10, 1.0),
                      spin: _spin.value,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: innerSize,
                  height: innerSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: connected
                        ? accent.withValues(alpha: 0.14)
                        : (_hovered ? const Color(0xFF0A1120) : const Color(0xFF05080F)),
                    border: Border.all(
                      color: connected
                          ? accent.withValues(alpha: 0.80)
                          : (busy
                              ? accent.withValues(alpha: 0.72)
                              : (_hovered ? accent : const Color(0xFF15223B))),
                      width: (connected || busy) ? 1.8 : 1.3,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _spin,
                        builder: (_, child) {
                          final scale = busy ? 0.94 + 0.08 * math.sin(_spin.value * math.pi * 2) : 1.0;
                          return Transform.scale(scale: scale, child: child);
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          reverseDuration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeOutCubic,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(scale: Tween<double>(begin: 0.85, end: 1.0).animate(anim), child: child),
                          ),
                          child: Icon(
                            Icons.power_settings_new_rounded,
                            key: ValueKey<CoreState>(widget.state),
                            size: s * 0.28,
                            color: connected
                                ? accent
                                : (busy ? const Color(0xFF60A5FA) : const Color(0xFFF4F6FA)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        reverseDuration: const Duration(milliseconds: 160),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeOutCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(begin: const Offset(0, 0.22), end: Offset.zero).animate(anim),
                            child: child,
                          ),
                        ),
                        child: Text(
                          _caption(),
                          key: ValueKey<String>(_caption()),
                          style: Ox.body(
                            10.5,
                            weight: FontWeight.w700,
                            color: connected
                                ? accent
                                : (busy ? const Color(0xFF60A5FA) : Ox.secondary),
                          ).copyWith(letterSpacing: 1.15),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectRingPainter extends CustomPainter {
  const _ConnectRingPainter({
    required this.accent,
    required this.track,
    required this.connected,
    required this.busy,
    required this.progress,
    required this.spin,
  });

  final Color accent;
  final Color track;
  final bool connected;
  final bool busy;
  final double progress;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = (size.width / 2) - 3.5;
    final innerR = outerR - 6.5;

    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0,
    );

    if (connected) {
      canvas.drawCircle(
        center,
        outerR,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2,
      );
    } else if (busy) {
      final start1 = -math.pi / 2 + spin * math.pi * 2;
      final sweep1 = math.max(math.pi * 0.55, progress * math.pi * 1.25);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerR),
        start1,
        sweep1,
        false,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round,
      );
      final start2 = math.pi / 2 - spin * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerR),
        start2,
        math.pi * 0.48,
        false,
        Paint()
          ..color = accent.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ConnectRingPainter old) =>
      old.accent != accent ||
      old.track != track ||
      old.connected != connected ||
      old.busy != busy ||
      old.progress != progress ||
      old.spin != spin;
}
