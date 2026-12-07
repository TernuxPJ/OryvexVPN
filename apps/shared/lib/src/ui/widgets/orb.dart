import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'motion.dart';

Color get _kOnBlue => Ox.accent;

enum _ConnAnimState { off, connecting, on }

class _Spring {
  _Spring(double initial, this.k, this.c)
      : x = initial,
        v = 0.0,
        target = initial;

  double x;
  double v;
  double target;
  double k;
  double c;

  void step(double dt) {
    const int n = 4;
    final double h = dt / n;
    for (int i = 0; i < n; i++) {
      final double a = k * (target - x) - c * v;
      v += a * h;
      x += v * h;
    }
  }

  void settle() {
    x = target;
    v = 0.0;
  }
}

class _ButtonFrame {
  const _ButtonFrame({
    required this.scale,
    required this.ringScale,
    required this.gap,
    required this.rot,
    required this.dotDist,
    required this.onT,
    required this.glow,
    required this.ripple,
    required this.ringAlpha,
    required this.progress,
    required this.vel,
  });

  final double scale;
  final double ringScale;
  final double gap;
  final double rot;
  final double dotDist;
  final double onT;
  final double glow;
  final double ripple;
  final double ringAlpha;
  final double progress;
  final double vel;
}

/// Pure spring-physics animation engine matching the Oryvex Oval Pill Switch spec:
/// - press: scale -> 0.95, stiff spring, soft release
/// - connecting: ring spins (1.2s/turn), gap half-closes
/// - connected: ring seals + dot springs into the core (~7% overshoot),
///              one-shot ripple (700ms ease-out), 3s breathing glow
/// - disconnect: smooth reverse; ring glides back to its home angle, dot pops out
/// - every value is a spring => interruptible mid-flight with zero jumps.
class _VpnButtonAnim {
  _VpnButtonAnim({required this.reduceMotion})
      : _progress = _Spring(0.0, 170.0, 17.0),
        _rot = _Spring(0.0, 90.0, 14.0),
        _press = _Spring(1.0, 600.0, 32.0) {
    _applyMotionPrefs();
  }

  static const double _tau = math.pi * 2.0;
  static const double _spinPeriod = 1.2;
  static const double _rippleSecs = 0.7;
  static const double _breathSecs = 3.0;

  _ConnAnimState _state = _ConnAnimState.off;
  final _Spring _progress;
  final _Spring _rot;
  double _rotTarget = 0.0;
  final _Spring _press;
  double _ripple = 1.0;
  double _time = 0.0;
  bool reduceMotion;

  _ConnAnimState get state => _state;

  void setReduceMotion(bool value) {
    if (reduceMotion == value) return;
    reduceMotion = value;
    _applyMotionPrefs();
  }

  void _applyMotionPrefs() {
    double crit(double k) => 2.0 * math.sqrt(k);
    if (reduceMotion) {
      _progress.c = crit(_progress.k);
      _press.c = crit(_press.k);
    } else {
      _progress.c = 17.0;
      _press.c = 32.0;
    }
  }

  void setState(_ConnAnimState next, {bool immediate = false}) {
    if (next == _state && !immediate) return;
    if (_state == _ConnAnimState.connecting) {
      _rotTarget = (_rotTarget / _tau).ceilToDouble() * _tau;
    }
    if (next == _ConnAnimState.on && !reduceMotion && !immediate) {
      _ripple = 0.0;
    }
    _progress.target = switch (next) {
      _ConnAnimState.off => 0.0,
      _ConnAnimState.connecting => 0.4,
      _ConnAnimState.on => 1.0,
    };
    _state = next;
    if (immediate) {
      _progress.settle();
      _rot.target = _rotTarget;
      _rot.settle();
      _press.settle();
      _ripple = 1.0;
    }
  }

  void setPressed(bool down) {
    _press.target = down ? 0.95 : 1.0;
  }

  bool get isAnimating =>
      _state != _ConnAnimState.off ||
      _ripple < 1.0 ||
      (_progress.x - _progress.target).abs() > 1e-3 ||
      _progress.v.abs() > 1e-3 ||
      (_rot.x - _rot.target).abs() > 1e-3 ||
      (_press.x - _press.target).abs() > 1e-3;

  _ButtonFrame update(double rawDt) {
    final double dt = rawDt.clamp(0.0, 1.0 / 30.0);
    _time += dt;

    if (_state == _ConnAnimState.connecting && !reduceMotion) {
      _rotTarget += (_tau / _spinPeriod) * dt;
    }
    _rot.target = _rotTarget;
    _rot.step(dt);
    _progress.step(dt);
    _press.step(dt);
    if (_ripple < 1.0) {
      _ripple = math.min(1.0, _ripple + dt / _rippleSecs);
    }
    if (_state == _ConnAnimState.off && (_rot.x - _rot.target).abs() < 1e-3) {
      _rot.settle();
    }

    final double p = _progress.x;
    final double breath = 0.5 + 0.5 * math.sin(_time * _tau / _breathSecs);
    final double onW = ((p - 0.4) / 0.6).clamp(0.0, 1.0);
    final double glow = switch (_state) {
      _ConnAnimState.on => onW * (0.55 + 0.25 * breath),
      _ConnAnimState.connecting when reduceMotion => 0.25 + 0.25 * breath,
      _ConnAnimState.connecting => 0.2,
      _ConnAnimState.off => onW * 0.5,
    };

    return _ButtonFrame(
      scale: _press.x,
      ringScale: 1.0 + 0.5 * math.max(0.0, p - 1.0),
      gap: (1.0 - p).clamp(0.0, 1.0),
      rot: _rot.x,
      dotDist: (1.0 - p).clamp(0.0, 1.0),
      onT: p.clamp(0.0, 1.0),
      glow: glow,
      ripple: _ripple,
      ringAlpha: 0.78 + 0.22 * p.clamp(0.0, 1.0),
      progress: p,
      vel: _progress.v,
    );
  }
}

double _easeOutQuad4(double t) {
  final double inv = 1.0 - t.clamp(0.0, 1.0);
  return 1.0 - inv * inv * inv * inv;
}

/// Spring-physics Oval (Pill) VPN Connect Switch with the Oryvex ring+dot icon
/// inside the sliding knob, live rolling connecting percentage, and clean status label.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.connectedAt,
    this.size = 220,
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
  late final _VpnButtonAnim _anim;
  late _ButtonFrame _frame;
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  bool _appVisible = true;
  bool _initialized = false;

  static _ConnAnimState _mapState(CoreState state) {
    return switch (state) {
      CoreState.connected => _ConnAnimState.on,
      CoreState.starting ||
      CoreState.connecting ||
      CoreState.reconnecting =>
        _ConnAnimState.connecting,
      CoreState.stopped || CoreState.stopping => _ConnAnimState.off,
    };
  }

  bool get _isConnecting =>
      widget.state == CoreState.starting ||
      widget.state == CoreState.connecting ||
      widget.state == CoreState.reconnecting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _anim = _VpnButtonAnim(reduceMotion: false);
    _anim.setState(_mapState(widget.state), immediate: true);
    _frame = _anim.update(0.0);
    _ticker = createTicker(_onTick);
    _ensureTicking();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    _anim.setReduceMotion(reduce);
    if (!_initialized) {
      _initialized = true;
      _frame = _anim.update(0.0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (visible == _appVisible) return;
    _appVisible = visible;
    if (!_appVisible && _ticker.isActive) {
      _ticker.stop();
      _lastTick = Duration.zero;
    } else if (_appVisible) {
      _ensureTicking();
    }
  }

  @override
  void didUpdateWidget(covariant ConnectOrb old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      _anim.setState(_mapState(widget.state));
      _ensureTicking();
    }
  }

  void _ensureTicking() {
    if (!_appVisible) return;
    if (_anim.isAnimating && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final double dt = _lastTick == Duration.zero
        ? (1.0 / 60.0)
        : (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;

    final next = _anim.update(dt);
    if (mounted) {
      setState(() => _frame = next);
    }
    if (!_anim.isAnimating && _ticker.isActive) {
      _ticker.stop();
      _lastTick = Duration.zero;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.onTap != null;
    final bool connected = widget.state == CoreState.connected;
    final double pillW = (widget.size * 0.96).clamp(176.0, 224.0);
    final double pillH = pillW * (100.0 / 220.0);
    final double padV = pillH * 0.48;
    final double padH = pillH * 0.48;

    final int pct = (widget.progress.clamp(0.0, 1.0) * 100).round();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          enabled: enabled,
          label: connected ? 'Disconnect VPN' : 'Connect VPN',
          child: MouseRegion(
            cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled
                  ? (_) {
                      _anim.setPressed(true);
                      _ensureTicking();
                    }
                  : null,
              onTapUp: enabled
                  ? (_) {
                      _anim.setPressed(false);
                      _ensureTicking();
                    }
                  : null,
              onTapCancel: enabled
                  ? () {
                      _anim.setPressed(false);
                      _ensureTicking();
                    }
                  : null,
              onTap: enabled
                  ? () {
                      _anim.setPressed(false);
                      _ensureTicking();
                      widget.onTap?.call();
                    }
                  : null,
              child: RepaintBoundary(
                child: SizedBox(
                  width: pillW + padH * 2,
                  height: pillH + padV * 2,
                  child: CustomPaint(
                    painter: _VpnPillSwitchPainter(
                      pillW: pillW,
                      pillH: pillH,
                      frame: _frame,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 26,
          child: _buildStatusRow(pct: pct),
        ),
      ],
    );
  }

  Widget _buildStatusRow({required int pct}) {
    if (_isConnecting) {
      final label = widget.state == CoreState.reconnecting
          ? 'Reconnecting'
          : 'Connecting';
      return Row(
        key: const ValueKey<String>('status-connecting'),
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: Ox.display,
              fontFamilyFallback: Ox.fallback,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFFE4E4E7),
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: _kOnBlue.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _kOnBlue.withValues(alpha: 0.36)),
            ),
            child: _ScrollingPercent(
              value: pct,
              style: Ox.code(
                13,
                weight: FontWeight.w700,
                color: Ox.accentHi,
              ).copyWith(
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      );
    }

    final (String label, Color color) = switch (widget.state) {
      CoreState.connected => ('Connected', _kOnBlue),
      CoreState.stopping => ('Disconnecting…', Ox.secondary),
      _ => ('Disconnected', const Color(0xFFA1A1AA)),
    };

    return BlurSwitcher(
      duration: const Duration(milliseconds: 240),
      child: Text(
        label,
        key: ValueKey<String>('status-$label'),
        style: TextStyle(
          fontFamily: Ox.display,
          fontFamilyFallback: Ox.fallback,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.15,
        ),
      ),
    );
  }
}

/// Smooth vertical-scrolling odometer counter for connecting percentage (0%–100%).
class _ScrollingPercent extends StatelessWidget {
  const _ScrollingPercent({required this.value, required this.style});

  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0, 100);
    final digits = clamped.toString().split('');
    final reduce = MediaQuery.disableAnimationsOf(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < digits.length; i++)
          _RollingDigit(
            digit: digits[i],
            style: style,
            reduceMotion: reduce,
          ),
        Text('%', style: style),
      ],
    );
  }
}

class _RollingDigit extends StatelessWidget {
  const _RollingDigit({
    required this.digit,
    required this.style,
    required this.reduceMotion,
  });

  final String digit;
  final TextStyle style;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion) {
      return Text(digit, style: style);
    }
    return ClipRect(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.center,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        transitionBuilder: (child, animation) {
          final isIncoming = child.key == ValueKey<String>(digit);
          final beginOffset =
              isIncoming ? const Offset(0, 0.75) : const Offset(0, -0.75);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(begin: beginOffset, end: Offset.zero)
                  .animate(animation),
              child: child,
            ),
          );
        },
        child: Text(
          digit,
          key: ValueKey<String>(digit),
          style: style,
        ),
      ),
    );
  }
}

class _VpnPillSwitchPainter extends CustomPainter {
  const _VpnPillSwitchPainter({
    required this.pillW,
    required this.pillH,
    required this.frame,
  });

  final double pillW;
  final double pillH;
  final _ButtonFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2.0, size.height / 2.0);
    final double w = pillW * frame.scale;
    final double h = pillH * frame.scale;
    final Rect track = Rect.fromCenter(center: c, width: w, height: h);
    final double rTrack = h / 2.0;
    final RRect trackRR = RRect.fromRectAndRadius(track, Radius.circular(rTrack));

    // 1) Refined concentric architectural radar halo when active/connecting
    if (frame.glow > 0.01) {
      for (int i = 0; i < 4; i++) {
        final double k = i / 3.0;
        final double e = h * (0.06 + 0.24 * k);
        final RRect halo = RRect.fromRectAndRadius(
          track.inflate(e),
          Radius.circular(rTrack + e),
        );
        canvas.drawRRect(
          halo,
          Paint()
            ..color = Ox.accent.withValues(
              alpha: (frame.glow * 0.11 * (1.0 - k * 0.72)).clamp(0.0, 1.0),
            )
            ..style = PaintingStyle.fill,
        );
      }
    }

    // 2) Crisp one-shot expanding pulse outline on connect lock-in
    if (frame.ripple < 1.0) {
      final double t = _easeOutQuad4(frame.ripple);
      final double e = h * 0.42 * t;
      final RRect rippleRect = RRect.fromRectAndRadius(
        track.inflate(e),
        Radius.circular(rTrack + e),
      );
      canvas.drawRRect(
        rippleRect,
        Paint()
          ..color = Ox.accentHi.withValues(alpha: (0.72 * (1.0 - t)).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.036 * (1.0 - t) + 0.8,
      );
    }

    // 3) Modern machined gradient track (Obsidian Slate -> Electric Royal Blue)
    final Color leftC = Color.lerp(const Color(0xFF111115), Ox.accentDeep, frame.onT)!;
    final Color midC = Color.lerp(const Color(0xFF18181D), Ox.accent, frame.onT)!;
    final Color rightC = Color.lerp(const Color(0xFF222228), Ox.accentHi, frame.onT)!;
    canvas.drawRRect(
      trackRR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [leftC, midC, rightC],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(track)
        ..style = PaintingStyle.fill,
    );

    // 3b) Subtle top glass sheen inside track
    canvas.save();
    canvas.clipRRect(trackRR);
    final Rect sheenRect = Rect.fromLTWH(track.left, track.top, track.width, track.height * 0.48);
    canvas.drawRect(
      sheenRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.14 + 0.08 * frame.onT),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(sheenRect),
    );

    // 3c) Minimal directional slide cues (>>) when disconnected, subtle power bar when connected
    final double cueAlpha = ((1.0 - frame.onT) * 0.36).clamp(0.0, 1.0);
    if (cueAlpha > 0.02) {
      final Paint cuePaint = Paint()
        ..color = Ox.accentHi.withValues(alpha: cueAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (int idx = 0; idx < 2; idx++) {
        final double cx = track.right - h * (0.48 - idx * 0.14);
        final double cy = c.dy;
        final double arm = h * 0.085;
        final Path chev = Path()
          ..moveTo(cx - arm * 0.5, cy - arm)
          ..lineTo(cx + arm * 0.5, cy)
          ..lineTo(cx - arm * 0.5, cy + arm);
        canvas.drawPath(chev, cuePaint);
      }
    }
    canvas.restore();

    // 3d) Architectural 1.5px precision bezel rim
    final Color rimColor = Color.lerp(
      const Color(0xFF303038),
      Ox.accentHi.withValues(alpha: 0.72),
      frame.onT,
    )!;
    canvas.drawRRect(
      RRect.fromRectAndRadius(track.deflate(0.75), Radius.circular(rTrack - 0.75)),
      Paint()
        ..color = rimColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // 4) Sliding ceramic-metallic knob with spring overshoot & subtle squash-and-stretch
    final double pad = h * 0.085;
    final double d = h - 2.0 * pad;
    final double xLeft = track.left + pad + d / 2.0;
    final double xRight = track.right - pad - d / 2.0;
    final double kx = xLeft + (xRight - xLeft) * frame.progress;
    final double stretch = math.min(0.20, frame.vel.abs() * 0.042);
    final double kw = d * (1.0 + stretch);
    final double kh = d * (1.0 - stretch * 0.32);
    final Rect knob = Rect.fromCenter(center: Offset(kx, c.dy), width: kw, height: kh);
    final RRect knobRR = RRect.fromRectAndRadius(knob, Radius.circular(kh / 2.0));

    final Color knobTop = Color.lerp(const Color(0xFF36363F), const Color(0xFFFFFFFF), frame.onT)!;
    final Color knobBot = Color.lerp(const Color(0xFF1D1D23), const Color(0xFFE0ECFF), frame.onT)!;
    canvas.drawRRect(
      knobRR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [knobTop, knobBot],
        ).createShader(knob)
        ..style = PaintingStyle.fill,
    );

    // Crisp inner rim on knob
    canvas.drawRRect(
      RRect.fromRectAndRadius(knob.deflate(0.7), Radius.circular((kh / 2.0) - 0.7)),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.28 + 0.42 * frame.onT)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // 5) Oryvex Emblem inside the knob (animated open ring + locking core dot)
    final Offset ic = Offset(kx, c.dy);
    final double s = d * 0.88;
    Offset polar(double ang, double dist) =>
        ic + Offset(math.cos(ang) * dist, math.sin(ang) * dist);

    final Color baseInk = Color.lerp(const Color(0xFFE2ECFF), Ox.accentDeep, frame.onT)!;
    final Color ink = baseInk.withValues(alpha: frame.ringAlpha.clamp(0.0, 1.0));
    final double r = s * 0.255 * frame.ringScale;
    final double sw = s * 0.108;
    const double gapCenter = -math.pi / 4.0;
    final double half = frame.gap * (38.0 * math.pi / 180.0);

    final Paint ringPaint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round;

    if (frame.gap < 0.01) {
      canvas.drawCircle(ic, r, ringPaint);
    } else {
      final double startAngle = gapCenter + half + frame.rot;
      final double sweepAngle = (math.pi * 2.0) - (2.0 * half);
      canvas.drawArc(
        Rect.fromCircle(center: ic, radius: r),
        startAngle,
        sweepAngle,
        false,
        ringPaint,
      );
    }

    final double dotR = s * (0.058 + 0.022 * (1.0 - frame.dotDist));
    final double dotOffset = frame.dotDist * r * 1.25 / frame.ringScale;
    canvas.drawCircle(
      polar(gapCenter + frame.rot, dotOffset),
      dotR,
      Paint()
        ..color = ink
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _VpnPillSwitchPainter old) =>
      old.pillW != pillW || old.pillH != pillH || old.frame != frame;
}
