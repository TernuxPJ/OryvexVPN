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
                  child: CustomPaint(
                    painter: _SquircleCoreButtonPainter(
                      btnSize: btnSize,
                      frame: _frame,
                    ),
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

class _SquircleCoreButtonPainter extends CustomPainter {
  const _SquircleCoreButtonPainter({
    required this.btnSize,
    required this.frame,
  });

  final double btnSize;
  final _ButtonFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2.0, size.height / 2.0);
    final double s = btnSize * frame.scale;
    final double rOuter = s * 0.265;
    final Rect outerRect = Rect.fromCenter(center: c, width: s, height: s);
    final RRect outerRR = RRect.fromRectAndRadius(outerRect, Radius.circular(rOuter));

    // 1) Subtle breathing ambient aura behind the squircle when connecting/connected
    if (frame.glow > 0.01) {
      final double auraAlpha = (frame.glow * 0.18).clamp(0.0, 0.24);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          outerRect.inflate(s * 0.03),
          Radius.circular(rOuter + s * 0.03),
        ),
        Paint()
          ..color = Ox.accent.withValues(alpha: auraAlpha)
          ..style = PaintingStyle.fill
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.14),
      );
    }

    // 2) Crisp one-shot expanding squircle ripple on connect lock-in
    if (frame.ripple < 1.0) {
      final double t = _easeOutQuad4(frame.ripple);
      final double expand = s * 0.22 * t;
      final RRect rippleRR = RRect.fromRectAndRadius(
        outerRect.inflate(expand),
        Radius.circular(rOuter + expand * 0.85),
      );
      canvas.drawRRect(
        rippleRR,
        Paint()
          ..color = Ox.accentHi.withValues(alpha: (0.68 * (1.0 - t)).clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.022 * (1.0 - t) + 0.9,
      );
    }

    // 3) Machined anodized obsidian outer chassis
    canvas.drawRRect(
      outerRR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF282830),
            Color(0xFF141419),
            Color(0xFF1E1E25),
          ],
          stops: <double>[0.0, 0.55, 1.0],
        ).createShader(outerRect)
        ..style = PaintingStyle.fill,
    );

    // Outer precision chamfer hairline
    canvas.drawRRect(
      RRect.fromRectAndRadius(outerRect.deflate(0.75), Radius.circular(rOuter - 0.75)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.lerp(const Color(0xFF42424E), Ox.accentHi.withValues(alpha: 0.55), frame.onT)!,
            const Color(0xFF22222A),
            const Color(0xFF32323D),
          ],
        ).createShader(outerRect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    // 4) Recessed obsidian inner face
    final double inset = s * 0.048;
    final Rect faceRect = outerRect.deflate(inset);
    final double rFace = math.max(8.0, rOuter - inset * 0.92);
    final RRect faceRR = RRect.fromRectAndRadius(faceRect, Radius.circular(rFace));

    canvas.drawRRect(
      faceRR,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF16161C),
            Color(0xFF0E0E13),
            Color(0xFF121218),
          ],
          stops: <double>[0.0, 0.6, 1.0],
        ).createShader(faceRect)
        ..style = PaintingStyle.fill,
    );

    // 4b) Clipped diagonal glass sheen + subtle deep-blue core tint when connected
    canvas.save();
    canvas.clipRRect(faceRR);

    if (frame.onT > 0.01) {
      canvas.drawCircle(
        c,
        s * 0.44,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              Ox.accent.withValues(alpha: 0.24 * frame.onT),
              Ox.accentDeep.withValues(alpha: 0.10 * frame.onT),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.55, 1.0],
          ).createShader(faceRect),
      );
    }

    // Subtle Apple-style diagonal glass reflection across top-left half
    final Path sheenPath = Path()
      ..moveTo(faceRect.left, faceRect.top)
      ..lineTo(faceRect.left + faceRect.width * 0.64, faceRect.top)
      ..lineTo(faceRect.left + faceRect.width * 0.24, faceRect.bottom)
      ..lineTo(faceRect.left, faceRect.bottom)
      ..close();
    canvas.drawPath(
      sheenPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Colors.white.withValues(alpha: 0.085),
            Colors.white.withValues(alpha: 0.025),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ).createShader(faceRect),
    );
    canvas.restore();

    // 5) Inner orbital light rim channel (unlit metallic -> sweeping comet -> full electric blue)
    final double rimInset = s * 0.072;
    final Rect rimRect = outerRect.deflate(rimInset);
    final double rRim = math.max(6.0, rOuter - rimInset * 0.92);
    final RRect rimRR = RRect.fromRectAndRadius(rimRect, Radius.circular(rRim));

    // Base recessed metallic groove
    canvas.drawRRect(
      rimRR,
      Paint()
        ..color = const Color(0xFF2C2C36)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // 5a) Connecting comet sweep along the squircle inner rim
    if (frame.connectingT > 0.01) {
      final double a = frame.connectingT;
      final Shader sweepShader = SweepGradient(
        center: Alignment.center,
        startAngle: 0.0,
        endAngle: math.pi * 2.0,
        colors: <Color>[
          Colors.transparent,
          Colors.transparent,
          Ox.accentDeep.withValues(alpha: 0.45 * a),
          Ox.accent.withValues(alpha: 0.92 * a),
          Ox.accentHi.withValues(alpha: 1.0 * a),
          Colors.white.withValues(alpha: 0.92 * a),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.34, 0.52, 0.72, 0.88, 0.96, 1.0],
        transform: GradientRotation(frame.sweepRot),
      ).createShader(rimRect);

      // Soft bloom pass
      canvas.drawRRect(
        rimRR,
        Paint()
          ..shader = sweepShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0),
      );
      // Crisp bright core rim pass
      canvas.drawRRect(
        rimRR,
        Paint()
          ..shader = sweepShader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2,
      );
    }

    // 5b) Connected full continuous illuminated royal-blue inner rim
    if (frame.onT > 0.01) {
      final double a = frame.onT;
      final double pulse = 0.84 + 0.16 * frame.glow;
      // Soft outer glow on the rim
      canvas.drawRRect(
        rimRR,
        Paint()
          ..color = Ox.accent.withValues(alpha: 0.62 * a * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5),
      );
      // Mid royal-blue luminous stroke
      canvas.drawRRect(
        rimRR,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              Ox.accentHi.withValues(alpha: 0.98 * a),
              Ox.accent.withValues(alpha: 0.96 * a),
              Ox.accentHi.withValues(alpha: 0.95 * a),
            ],
          ).createShader(rimRect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      // Razor-thin specular highlight along the inner blue filament
      canvas.drawRRect(
        rimRR,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.42 * a * pulse)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.85,
      );
    }

    // 6) Centered Oryvex Emblem (open ring + floating dot -> sealed ring + locked center dot)
    Offset polar(double ang, double dist) =>
        c + Offset(math.cos(ang) * dist, math.sin(ang) * dist);

    final Color ink = const Color(0xFFF8FAFC).withValues(alpha: frame.ringAlpha.clamp(0.0, 1.0));
    final double r = s * 0.195 * frame.ringScale;
    final double sw = s * 0.056;
    const double gapCenter = -math.pi / 4.0;
    final double half = frame.gap * (38.0 * math.pi / 180.0);

    // Subtle luminous blue halo behind emblem when connected
    if (frame.onT > 0.05) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = Ox.accentHi.withValues(alpha: 0.34 * frame.onT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = sw * 1.9
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0),
      );
    }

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

    final double dotR = s * (0.042 + 0.010 * (1.0 - frame.dotDist));
    final double dotOffset = frame.dotDist * r * 1.32 / frame.ringScale;
    canvas.drawCircle(
      polar(gapCenter + frame.rot, dotOffset),
      dotR,
      Paint()
        ..color = ink
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _SquircleCoreButtonPainter old) =>
      old.btnSize != btnSize || old.frame != frame;
}
