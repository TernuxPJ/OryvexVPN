import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Anything you can press: gives snappy, fluid tactile scale feedback under pointer/finger,
/// shows a click cursor on desktop, and supports keyboard activation.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.965,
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
    final scale = !enabled || reduce ? 1.0 : (_down ? widget.scale : (_hover ? 1.012 : 1.0));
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
            duration: _down ? const Duration(milliseconds: 75) : const Duration(milliseconds: 185),
            curve: _down ? Curves.easeOutCubic : Ox.easeOut,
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
  const Reveal({super.key, required this.child, this.delay = Duration.zero, this.offset = 10});

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Ox.easeOut);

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
    return FadeTransition(
      opacity: _t,
      child: AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (context, child) {
          final v = _t.value;
          if (v >= 1) return child!;
          return Transform.translate(offset: Offset(0, (1 - v) * widget.offset), child: child);
        },
      ),
    );
  }
}

/// Smooth directional hardware-accelerated IN & OUT transition for headlines,
/// status labels, and dynamic controls: incoming child glides UP into place
/// while outgoing child glides UP and fades cleanly out without colliding.
class BlurSwitcher extends StatelessWidget {
  const BlurSwitcher({super.key, required this.child, this.duration = const Duration(milliseconds: 220)});

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return child;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: Duration(milliseconds: (duration.inMilliseconds * 0.72).round()),
        switchInCurve: Ox.easeOut,
        switchOutCurve: Curves.easeOutCubic,
        transitionBuilder: (child, animation) {
          final isEntering = child.key == this.child.key;
          final rollTween = isEntering
              ? Tween<Offset>(begin: const Offset(0, 0.55), end: Offset.zero)
              : Tween<Offset>(begin: const Offset(0, -0.55), end: Offset.zero);
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: const Interval(0.08, 1.0, curve: Curves.easeOut),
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

/// Keeps every tab alive (scroll positions, text fields) and transitions at full
/// 60–240 Hz GPU framerate using zero-rebuild FadeTransition + SlideTransition +
/// subtle depth ScaleTransition with overlapping fluid cross-glide (zero blank gap).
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
    duration: const Duration(milliseconds: 320),
    value: 1.0,
  );
  late int _to = widget.index;
  int _from = -1;
  bool _animating = false;
  bool _reduceMotion = false;
  int _transitionSeq = 0;
  final Set<int> _warmed = <int>{};

  late final Animation<double> _enterOpacity = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.84, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _enterMove = CurvedAnimation(
    parent: _c,
    curve: Ox.easeOut,
  );
  late final Animation<double> _enterScale = Tween<double>(begin: 0.975, end: 1.0).animate(_enterMove);

  late final Animation<double> _exitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
    CurvedAnimation(
      parent: _c,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOutCubic),
    ),
  );
  late final Animation<double> _exitMove = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.88, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _exitScale = Tween<double>(begin: 1.0, end: 0.985).animate(_exitMove);

  @override
  void initState() {
    super.initState();
    _warmed.add(widget.index);
    _c.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
      if (_animating && mounted) {
        setState(() {
          _animating = false;
          _from = -1;
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant PageSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.index != _to) {
      final prev = _to;
      _from = prev;
      _to = widget.index;
      _transitionSeq++;
      final seq = _transitionSeq;
      if (_reduceMotion) {
        _warmed.add(_to);
        _animating = false;
        _from = -1;
        _c.value = 1.0;
      } else {
        final firstOpen = _warmed.add(_to);
        _animating = true;
        if (firstOpen) {
          // Hold at t=0 for one frame while the newly un-offstaged tab lays out and rasterizes
          // its RepaintBoundary; outgoing page remains 100% solid until frame 2 starts gliding.
          _c.stop();
          _c.value = 0.0;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _animating && _transitionSeq == seq) {
              _c.forward(from: 0.0);
            }
          });
        } else {
          _c.forward(from: 0.0);
        }
      }
    }
  }

  @override
  void dispose() {
    _c.removeStatusListener(_onStatus);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _reduceMotion = context.reduceMotion;
    final dir = _to >= _from ? 1.0 : -1.0;
    // Paint incoming page cleanly on top of outgoing page while keeping stable ValueKey identity.
    final order = <int>[
      for (var i = 0; i < widget.children.length; i++)
        if (i != _from && i != _to) i,
      if (_animating && _from >= 0 && _from < widget.children.length && _from != _to) _from,
      if (_to >= 0 && _to < widget.children.length) _to,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite && constraints.maxWidth > 0 ? constraints.maxWidth : 400.0;
        final enterFrac = (w * 0.18).clamp(56.0, 180.0) / w;
        final exitFrac = (w * 0.10).clamp(32.0, 100.0) / w;
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final i in order) _layer(i, dir, enterFrac, exitFrac),
            ],
          ),
        );
      },
    );
  }

  Widget _layer(int i, double dir, double enterFrac, double exitFrac) {
    final isTo = i == _to;
    final isFrom = _animating && i == _from && _from != _to;
    final visible = isTo || isFrom;
    final Widget page = RepaintBoundary(child: widget.children[i]);

    Widget content = page;
    if (isFrom) {
      content = FadeTransition(
        opacity: _exitOpacity,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset.zero,
            end: Offset(-exitFrac * dir, 0),
          ).animate(_exitMove),
          child: ScaleTransition(
            scale: _exitScale,
            alignment: Alignment.center,
            child: page,
          ),
        ),
      );
    } else if (_animating && isTo) {
      content = FadeTransition(
        opacity: _enterOpacity,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset(enterFrac * dir, 0),
            end: Offset.zero,
          ).animate(_enterMove),
          child: ScaleTransition(
            scale: _enterScale,
            alignment: Alignment.center,
            child: page,
          ),
        ),
      );
    }

    return KeyedSubtree(
      key: ValueKey<int>(i),
      child: Offstage(
        offstage: !visible,
        child: TickerMode(
          enabled: visible,
          child: IgnorePointer(
            ignoring: !isTo,
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Smooth dialog presenter with snappy fluid IN (Ox.easeOut) & OUT (easeInCubic)
/// fade + scale + subtle vertical lift transitions.
Future<T?> showOxDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  String barrierLabel = 'Dismiss',
  Color? barrierColor,
}) {
  final reduce = context.reduceMotion;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel,
    barrierColor: barrierColor ?? Colors.black.withValues(alpha: 0.74),
    transitionDuration: reduce ? Duration.zero : const Duration(milliseconds: 230),
    pageBuilder: (ctx, _, __) => builder(ctx),
    transitionBuilder: (ctx, animation, secondaryAnimation, child) {
      if (reduce) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Ox.easeOut,
        reverseCurve: Curves.easeInCubic,
      );
      final slide = Tween<Offset>(
        begin: const Offset(0, 0.036),
        end: Offset.zero,
      ).animate(curved);
      final scale = Tween<double>(begin: 0.955, end: 1.0).animate(curved);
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


/// Smooth slide-open + fade + height expansion for collapsible sections and advanced panels.
class OxExpand extends StatelessWidget {
  const OxExpand({
    super.key,
    required this.expanded,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
  });

  final bool expanded;
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    final dur = reduce ? Duration.zero : duration;
    return ClipRect(
      child: AnimatedSize(
        duration: dur,
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: dur,
          reverseDuration: reduce ? Duration.zero : const Duration(milliseconds: 160),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (c, anim) {
            if (reduce) return c;
            return FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, -0.04),
                  end: Offset.zero,
                ).animate(anim),
                child: c,
              ),
            );
          },
          child: expanded
              ? KeyedSubtree(key: const ValueKey<bool>(true), child: child)
              : const SizedBox.shrink(key: ValueKey<bool>(false)),
        ),
      ),
    );
  }
}

/// Smooth opposing directional slide + fade switcher for inner tabs, sub-views, and tool pages.
class OxSlideSwitcher extends StatelessWidget {
  const OxSlideSwitcher({
    super.key,
    required this.child,
    this.direction = 1.0,
    this.duration = const Duration(milliseconds: 280),
  });

  final Widget child;
  final double direction;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduce = context.reduceMotion;
    if (reduce) return child;
    final targetKey = child.key;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        reverseDuration: const Duration(milliseconds: 160),
        switchInCurve: Curves.easeOutQuart,
        switchOutCurve: Curves.easeOutCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        transitionBuilder: (c, anim) {
          final isEntering = c.key == targetKey;
          final begin = isEntering ? Offset(0.07 * direction, 0) : Offset(-0.045 * direction, 0);
          return FadeTransition(
            opacity: CurvedAnimation(parent: anim, curve: const Interval(0.0, 0.92, curve: Curves.easeOut)),
            child: SlideTransition(
              position: Tween<Offset>(begin: begin, end: Offset.zero).animate(anim),
              child: c,
            ),
          );
        },
        child: child,
      ),
    );
  }
}
