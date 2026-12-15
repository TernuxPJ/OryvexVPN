import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/controller.dart';
import '../../core/flag_codes.dart';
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
    required this.sweepRot,
    required this.dotDist,
    required this.onT,
    required this.connectingT,
    required this.glow,
    required this.ripple,
    required this.ringAlpha,
  });

  final double scale;
  final double ringScale;
  final double gap;
  final double rot;
  final double sweepRot;
  final double dotDist;
  final double onT;
  final double connectingT;
  final double glow;
  final double ripple;
  final double ringAlpha;
}

/// Pure spring-physics animation engine for the Oryvex Machined Obsidian Squircle Core Button:
/// - press: scale -> 0.94, stiff spring, tactile release
/// - connecting: luminous blue rim comet sweeps around the squircle (1.35s/turn),
///               emblem ring rotates (1.4s/turn), gap half-closes, dot pulls inward
/// - connected: full continuous electric-blue inner rim ignites, ring seals shut +
///              core dot springs dead-center (~7% overshoot), one-shot squircle ripple (700ms),
///              3s gentle breathing core glow
/// - disconnect: smooth spring reverse back to unlit anodized obsidian + open ring.
class _VpnButtonAnim {
  _VpnButtonAnim({required this.reduceMotion})
      : _progress = _Spring(0.0, 175.0, 17.5),
        _connWeight = _Spring(0.0, 160.0, 22.0),
        _rot = _Spring(0.0, 90.0, 14.0),
        _press = _Spring(1.0, 620.0, 32.0) {
    _applyMotionPrefs();
  }

  static const double _tau = math.pi * 2.0;
  static const double _spinPeriod = 1.4;
  static const double _sweepPeriod = 1.35;
  static const double _rippleSecs = 0.7;
  static const double _breathSecs = 3.0;

  _ConnAnimState _state = _ConnAnimState.off;
  final _Spring _progress;
  final _Spring _connWeight;
  final _Spring _rot;
  double _rotTarget = 0.0;
  double _sweepRot = 0.0;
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
      _connWeight.c = crit(_connWeight.k);
      _press.c = crit(_press.k);
    } else {
      _progress.c = 17.5;
      _connWeight.c = 22.0;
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
      _ConnAnimState.connecting => 0.44,
      _ConnAnimState.on => 1.0,
    };
    _connWeight.target = next == _ConnAnimState.connecting ? 1.0 : 0.0;
    _state = next;
    if (immediate) {
      _progress.settle();
      _connWeight.settle();
      _rot.target = _rotTarget;
      _rot.settle();
      _press.settle();
      _ripple = 1.0;
    }
  }

  void setPressed(bool down) {
    _press.target = down ? 0.94 : 1.0;
  }

  bool get isAnimating =>
      _state != _ConnAnimState.off ||
      _ripple < 1.0 ||
      (_progress.x - _progress.target).abs() > 1e-3 ||
      _progress.v.abs() > 1e-3 ||
      (_connWeight.x - _connWeight.target).abs() > 1e-3 ||
      (_rot.x - _rot.target).abs() > 1e-3 ||
      (_press.x - _press.target).abs() > 1e-3;

  _ButtonFrame update(double rawDt) {
    final double dt = rawDt.clamp(0.0, 1.0 / 30.0);
    _time += dt;

    if (_state == _ConnAnimState.connecting && !reduceMotion) {
      _rotTarget += (_tau / _spinPeriod) * dt;
      _sweepRot = (_sweepRot + (_tau / _sweepPeriod) * dt) % _tau;
    }
    _rot.target = _rotTarget;
    _rot.step(dt);
    _progress.step(dt);
    _connWeight.step(dt);
    _press.step(dt);
    if (_ripple < 1.0) {
      _ripple = math.min(1.0, _ripple + dt / _rippleSecs);
    }
    if (_state == _ConnAnimState.off && (_rot.x - _rot.target).abs() < 1e-3) {
      _rot.settle();
    }

    final double p = _progress.x;
    final double breath = 0.5 + 0.5 * math.sin(_time * _tau / _breathSecs);
    final double onW = ((p - 0.44) / 0.56).clamp(0.0, 1.0);
    final double glow = switch (_state) {
      _ConnAnimState.on => onW * (0.72 + 0.28 * breath),
      _ConnAnimState.connecting when reduceMotion => 0.35 + 0.25 * breath,
      _ConnAnimState.connecting => 0.38,
      _ConnAnimState.off => onW * 0.4,
    };

    return _ButtonFrame(
      scale: _press.x,
      ringScale: 1.0 + 0.48 * math.max(0.0, p - 1.0),
      gap: (1.0 - p).clamp(0.0, 1.0),
      rot: _rot.x,
      sweepRot: _sweepRot,
      dotDist: (1.0 - p).clamp(0.0, 1.0),
      onT: onW,
      connectingT: _connWeight.x.clamp(0.0, 1.0),
      glow: glow,
      ripple: _ripple,
      ringAlpha: 0.88 + 0.12 * p.clamp(0.0, 1.0),
    );
  }
}

double _easeOutQuad4(double t) {
  final double inv = 1.0 - t.clamp(0.0, 1.0);
  return 1.0 - inv * inv * inv * inv;
}

/// Spring-physics Machined Obsidian Squircle VPN Connect Button with
/// illuminated inner orbital rim, animated Oryvex ring+dot emblem,
/// live rolling connecting percentage, and clean status label.
class ConnectOrb extends StatefulWidget {
  const ConnectOrb({
    super.key,
    required this.state,
    required this.progress,
    this.connectedAt,
    this.countryCode,
    this.size = 220,
    this.onTap,
  });

  final CoreState state;
  final double progress;
  final DateTime? connectedAt;
  final String? countryCode;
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
    final double btnSize = (widget.size * 0.72).clamp(132.0, 168.0);
    final double pad = btnSize * 0.22;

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
                  width: btnSize + pad * 2,
                  height: btnSize + pad * 2,
                  child: Builder(
                    builder: (context) {
                      final cc = widget.countryCode?.trim();
                      final bool showFlag =
                          cc != null && cc.isNotEmpty && hasFlagAsset(cc) && _frame.onT > 0.01;
                      final double discDiameter = btnSize * _frame.scale * 0.82;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _CircularGlassBasePainter(
                                btnSize: btnSize,
                                frame: _frame,
                              ),
                            ),
                          ),
                          if (showFlag)
                            SizedBox(
                              width: discDiameter,
                              height: discDiameter,
                              child: ClipOval(
                                child: Opacity(
                                  opacity: (_frame.onT * 0.86).clamp(0.0, 0.86),
                                  child: ImageFiltered(
                                    imageFilter: ui.ImageFilter.blur(sigmaX: 1.6, sigmaY: 1.6),
                                    child: Image.asset(
                                      flagAsset(cc),
                                      package: 'oryvex_shared',
                                      fit: BoxFit.cover,
                                      filterQuality: FilterQuality.medium,
                                      errorBuilder: (context, error, stack) => const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _CircularGlassOverlayPainter(
                                btnSize: btnSize,
                                frame: _frame,
                                hasFlag: showFlag,
                              ),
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
        ),
        const SizedBox(height: 4),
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
              color: const Color(0xFFE4E4E7),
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

class _CircularGlassBasePainter extends CustomPainter {
  const _CircularGlassBasePainter({
    required this.btnSize,
    required this.frame,
  });

  final double btnSize;
  final _ButtonFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2.0, size.height / 2.0);
    final double s = btnSize * frame.scale;
    final double rTrack = s * 0.50;
    final double rDisc = s * 0.415;

    // 1) Clean subtle one-shot ripple on connect lock-in (no blur/neon)
    if (frame.ripple < 1.0) {
      final double t = _easeOutQuad4(frame.ripple);
      final double expand = s * 0.18 * t;
      canvas.drawCircle(
        c,
        rTrack + expand,
        Paint()
          ..color = Ox.accent.withValues(alpha: (0.42 * (1.0 - t)).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    // 2) Clean solid outer track ring (no gradient, no glow)
    canvas.drawCircle(
      c,
      rTrack,
      Paint()
        ..color = const Color(0xFF0A1120)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      c,
      rTrack,
      Paint()
        ..color = const Color(0xFF263552)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    // 3) Clean solid inner dark disc base
    canvas.drawCircle(
      c,
      rDisc,
      Paint()
        ..color = const Color(0xFF101829)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _CircularGlassBasePainter old) =>
      old.btnSize != btnSize || old.frame != frame;
}

class _CircularGlassOverlayPainter extends CustomPainter {
  const _CircularGlassOverlayPainter({
    required this.btnSize,
    required this.frame,
    required this.hasFlag,
  });

  final double btnSize;
  final _ButtonFrame frame;
  final bool hasFlag;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2.0, size.height / 2.0);
    final double s = btnSize * frame.scale;
    final double rTrack = s * 0.50;
    final double rDisc = s * 0.415;
    final Rect trackRect = Rect.fromCircle(center: c, radius: rTrack);
    final Rect discRect = Rect.fromCircle(center: c, radius: rDisc);

    // 1) Inside the circular disc: subtle uniform dark scrim over flag for emblem readability
    canvas.save();
    canvas.clipPath(Path()..addOval(discRect));

    if (hasFlag && frame.onT > 0.01) {
      canvas.drawCircle(
        c,
        rDisc,
        Paint()
          ..color = const Color(0xFF060B17).withValues(alpha: 0.34 * frame.onT)
          ..style = PaintingStyle.fill,
      );
    }
    canvas.restore();

    // 2) Clean solid inner disc border (no gradient, no glow)
    final Color innerBorderColor = Color.lerp(
      const Color(0xFF2A3A58),
      Ox.accent.withValues(alpha: 0.55),
      frame.onT,
    )!;
    canvas.drawCircle(
      c,
      rDisc,
      Paint()
        ..color = innerBorderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25,
    );

    // 3a) Connecting: clean solid-color sweeping progress arc (no blur/neon)
    if (frame.connectingT > 0.01) {
      final double a = frame.connectingT;
      final Shader sweepShader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: math.pi * 2.0,
        colors: <Color>[
          Colors.transparent,
          Colors.transparent,
          Ox.accent.withValues(alpha: 0.35 * a),
          Ox.accent.withValues(alpha: 0.95 * a),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.35, 0.60, 0.95, 1.0],
        transform: GradientRotation(frame.sweepRot),
      ).createShader(trackRect);

      canvas.drawCircle(
        c,
        rTrack,
        Paint()
          ..shader = sweepShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
    }

    // 3b) Connected: clean solid single-color border ring (no gradient, no glow/neon)
    if (frame.onT > 0.01) {
      canvas.drawCircle(
        c,
        rTrack,
        Paint()
          ..color = Ox.accent.withValues(alpha: 0.95 * frame.onT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    // 4) Centered Oryvex Emblem (crisp solid white ring + dot, zero neon)
    Offset polar(double ang, double dist) =>
        c + Offset(math.cos(ang) * dist, math.sin(ang) * dist);

    final Color ink = const Color(0xFFF8FAFC).withValues(alpha: frame.ringAlpha.clamp(0.0, 1.0));
    final double r = s * 0.178 * frame.ringScale;
    final double sw = s * 0.052;
    const double gapCenter = -math.pi / 4.0;
    final double half = frame.gap * (38.0 * math.pi / 180.0);

    final Paint ringPaint = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round;

    if (frame.gap < 0.01) {
      canvas.drawCircle(c, r, ringPaint);
    } else {
      final double startAngle = gapCenter + half + frame.rot;
      final double sweepAngle = (math.pi * 2.0) - (2.0 * half);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        startAngle,
        sweepAngle,
        false,
        ringPaint,
      );
    }

    final double dotR = s * (0.040 + 0.010 * (1.0 - frame.dotDist));
    final double dotOffset = frame.dotDist * r * 1.32 / frame.ringScale;
    final Offset dotPos = polar(gapCenter + frame.rot, dotOffset);
    canvas.drawCircle(
      dotPos,
      dotR,
      Paint()
        ..color = ink
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _CircularGlassOverlayPainter old) =>
      old.btnSize != btnSize || old.frame != frame || old.hasFlag != hasFlag;
}
