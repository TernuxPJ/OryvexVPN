import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Anything you can press: gives tactile scale feedback under pointer/finger,
/// shows a click cursor on desktop, and supports keyboard activation.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.96,
    this.semanticLabel,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final String? semanticLabel;
  final BorderRadius borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focused = false;
  bool _hover = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final reduce = context.reduceMotion;
    final scale = !enabled || reduce ? 1.0 : (_down ? widget.scale : (_hover ? 1.01 : 1.0));
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap?.call();
            return null;
          }),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: enabled ? (_) => _set(false) : null,
          onTapCancel: enabled ? () => _set(false) : null,
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  widget.onTap!();
                }
              : null,
          child: AnimatedScale(
            scale: scale,
            duration: _down ? const Duration(milliseconds: 100) : const Duration(milliseconds: 240),
            curve: _down ? Curves.easeOutCubic : Curves.easeOutBack,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: widget.borderRadius,
                border: Border.all(
                  color: _focused ? Ox.blue.withValues(alpha: 0.9) : Colors.transparent,
                  width: 2,
                ),
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Smoothly fades and lifts its child into place once, after [delay].
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.delay = Duration.zero, this.offset = 14});

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return widget.child;
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) {
        final v = _t.value;
        if (v >= 1) return child!;
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, (1 - v) * widget.offset), child: child),
        );
      },
    );
  }
}

/// Smooth directional hardware-accelerated IN & OUT transition for headlines,
/// status labels, and dynamic controls: incoming child glides UP into place
/// while outgoing child glides UP and fades cleanly out without colliding.
class BlurSwitcher extends StatelessWidget {
  const BlurSwitcher({super.key, required this.child, this.duration = const Duration(milliseconds: 340)});

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: Duration(milliseconds: (duration.inMilliseconds * 0.76).round()),
        switchInCurve: Curves.easeOutQuart,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          final isEntering = child.key == this.child.key;
          final rollTween = isEntering
              ? Tween<Offset>(begin: const Offset(0, 0.82), end: Offset.zero)
              : Tween<Offset>(begin: const Offset(0, -0.82), end: Offset.zero);
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: const Interval(0.12, 1.0, curve: Curves.easeOut),
            ),
            child: SlideTransition(
              position: rollTween.animate(animation),
              child: child,
            ),
          );
        },
        child: child,
      ),
    );
  }
}

/// Keeps every tab alive (scroll positions, text fields) and transitions cleanly
/// with symmetric shared-axis IN (easeOutCubic) & OUT (easeInCubic) motion.
class PageSwitcher extends StatefulWidget {
  const PageSwitcher({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<PageSwitcher> createState() => _PageSwitcherState();
}

class _PageSwitcherState extends State<PageSwitcher> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1,
  );
  late int _to = widget.index;
  int _from = -1;

  @override
  void didUpdateWidget(covariant PageSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.index != _to) {
      _from = _to;
      _to = widget.index;
      if (context.reduceMotion) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final raw = _c.value;
        final animating = raw < 1 && _from >= 0;
        final dir = _to >= _from ? 1.0 : -1.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              _layer(i, raw, animating, dir),
          ],
        );
      },
    );
  }

  Widget _layer(int i, double raw, bool animating, double dir) {
    const double split = 0.36;
    final isTo = i == _to;
    final isFrom = animating && i == _from;

    // Two-phase sequential transition: outgoing page finishes fading out cleanly
    // before incoming page fades/glides in — never mixes OUT and IN frames together.
    final bool showFrom = isFrom && raw < split;
    final bool showTo = isTo && (!animating || raw >= split);
    final bool visible = showFrom || showTo;

    final Widget child = RepaintBoundary(
      key: ValueKey<int>(i),
      child: widget.children[i],
    );

    Widget content = child;
    if (animating && showFrom) {
      final exitT = Curves.easeInCubic.transform((raw / split).clamp(0.0, 1.0));
      final opacity = (1.0 - exitT).clamp(0.0, 1.0);
      final dx = -dir * exitT * 10.0;
      content = Opacity(
        opacity: opacity,
        child: Transform.translate(offset: Offset(dx, 0), child: child),
      );
    } else if (animating && showTo) {
      final enterT = Curves.easeOutCubic.transform(((raw - split) / (1.0 - split)).clamp(0.0, 1.0));
      final opacity = enterT.clamp(0.0, 1.0);
      final dx = dir * (1.0 - enterT) * 12.0;
      content = Opacity(
        opacity: opacity,
        child: Transform.translate(offset: Offset(dx, 0), child: child),
      );
    }

    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: isTo,
        child: IgnorePointer(
          ignoring: !isTo || (animating && raw < split),
          child: content,
        ),
      ),
    );
  }
}

/// Smooth dialog presenter with symmetric IN (easeOutCubic) & OUT (easeInCubic)
/// fade + scale + subtle vertical lift transitions.
Future<T?> showOxDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String barrierLabel = 'Dismiss',
}) {
  final reduce = context.reduceMotion;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: Colors.black.withValues(alpha: 0.74),
    transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 240),
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      if (reduce) return child;
      final isReversing = animation.status == AnimationStatus.reverse;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final slide = Tween<Offset>(
        begin: isReversing ? const Offset(0, 0.025) : const Offset(0, 0.045),
        end: Offset.zero,
      ).animate(curved);
      final scale = Tween<double>(begin: 0.94, end: 1.0).animate(curved);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: slide,
          child: ScaleTransition(scale: scale, child: child),
        ),
      );
    },
  );
}

/// Rebuilds [builder] once a second, for clocks (uptime, time on a stage).
class Ticking extends StatefulWidget {
  const Ticking({super.key, required this.builder, this.enabled = true});

  final WidgetBuilder builder;
  final bool enabled;

  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> {
  Stream<int>? _ticks;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant Ticking oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) _sync();
  }

  void _sync() {
    _ticks = widget.enabled ? Stream<int>.periodic(const Duration(seconds: 1), (i) => i) : null;
  }

  @override
  Widget build(BuildContext context) {
    final ticks = _ticks;
    if (ticks == null) return widget.builder(context);
    return StreamBuilder<int>(stream: ticks, builder: (context, _) => widget.builder(context));
  }
}
