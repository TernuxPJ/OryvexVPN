import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme.dart';

enum OxToastKind { success, info, warn, error }

class _OxToastItem {
  _OxToastItem({
    required this.id,
    required this.message,
    required this.kind,
    required this.duration,
  });

  final int id;
  final String message;
  final OxToastKind kind;
  final Duration duration;
  final GlobalKey<_OxToastCardState> cardKey = GlobalKey<_OxToastCardState>();
}

/// Stacked SweetAlert / Sonner-style floating toast manager (up to 5 visible).
class OxToast {
  OxToast._();

  static const int maxVisible = 5;

  static int _nextId = 0;
  static OverlayEntry? _hostEntry;
  static OverlayState? _hostOverlay;
  static final GlobalKey<_OxToastHostState> _hostKey = GlobalKey<_OxToastHostState>();
  static final List<_OxToastItem> _items = <_OxToastItem>[];

  static void show(
    BuildContext context,
    String message, {
    OxToastKind kind = OxToastKind.success,
    Duration duration = const Duration(milliseconds: 3000),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    // Re-attach host if the root overlay changed (e.g. hot restart / new navigator).
    if (_hostEntry == null || _hostOverlay != overlay) {
      _hostEntry?.remove();
      _hostEntry = null;
      _hostOverlay = overlay;
      _hostEntry = OverlayEntry(
        builder: (_) => _OxToastHost(key: _hostKey),
      );
      overlay.insert(_hostEntry!);
    }

    final item = _OxToastItem(
      id: ++_nextId,
      message: message,
      kind: kind,
      duration: duration,
    );

    _items.add(item);

    // Cap visible stack to maxVisible (5): smoothly dismiss oldest overflow.
    while (_items.length > maxVisible) {
      final oldest = _items.removeAt(0);
      oldest.cardKey.currentState?.dismissSilently();
    }

    _hostKey.currentState?.refresh();
  }

  static void _removeItem(int id) {
    _items.removeWhere((e) => e.id == id);
    _hostKey.currentState?.refresh();
    if (_items.isEmpty) {
      _hostEntry?.remove();
      _hostEntry = null;
      _hostOverlay = null;
    }
  }
}

class _OxToastHost extends StatefulWidget {
  const _OxToastHost({super.key});

  @override
  State<_OxToastHost> createState() => _OxToastHostState();
}

class _OxToastHostState extends State<_OxToastHost> {
  void refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final isWide = mq.size.width >= 720;
    final items = List<_OxToastItem>.of(OxToast._items);

    return Positioned(
      bottom: mq.padding.bottom + 20,
      right: isWide ? 22 : 16,
      left: isWide ? null : 16,
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isWide ? 372 : (mq.size.width - 32).clamp(240.0, 420.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: isWide ? CrossAxisAlignment.end : CrossAxisAlignment.center,
            children: [
              for (final item in items)
                _OxToastCard(
                  key: item.cardKey,
                  item: item,
                  isWide: isWide,
                  onRemoved: () => OxToast._removeItem(item.id),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OxToastCard extends StatefulWidget {
  const _OxToastCard({
    super.key,
    required this.item,
    required this.isWide,
    required this.onRemoved,
  });

  final _OxToastItem item;
  final bool isWide;
  final VoidCallback onRemoved;

  @override
  State<_OxToastCard> createState() => _OxToastCardState();
}

class _OxToastCardState extends State<_OxToastCard> with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
    reverseDuration: const Duration(milliseconds: 220),
  );

  late final AnimationController _iconPop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  late final AnimationController _bar = AnimationController(
    vsync: this,
    duration: widget.item.duration,
  );

  bool _closing = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _enter.forward();
    _iconPop.forward();
    _bar.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _close();
      }
    });
    _bar.forward();
  }

  void dismissSilently() {
    if (_closing || !mounted) return;
    _closing = true;
    _bar.stop();
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _bar.stop();
    await _enter.reverse();
    if (mounted) widget.onRemoved();
  }

  void _onHoverChanged(bool hovered) {
    if (_closing || _hovered == hovered) return;
    setState(() => _hovered = hovered);
    if (hovered) {
      _bar.stop();
    } else if (_bar.value < 1.0) {
      _bar.forward();
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _iconPop.dispose();
    _bar.dispose();
    super.dispose();
  }

  (Color, IconData, String) _style() => switch (widget.item.kind) {
        OxToastKind.success => (Ox.ok, Icons.check_rounded, 'Success'),
        OxToastKind.info => (Ox.blue, Icons.info_outline_rounded, 'Notice'),
        OxToastKind.warn => (Ox.warn, Icons.warning_amber_rounded, 'Warning'),
        OxToastKind.error => (Ox.danger, Icons.error_outline_rounded, 'Error'),
      };

  @override
  Widget build(BuildContext context) {
    final (accent, icon, title) = _style();
    final dark = Ox.darkMode;

    final sizeAnim = CurvedAnimation(
      parent: _enter,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final fadeAnim = CurvedAnimation(
      parent: _enter,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
      reverseCurve: Curves.easeIn,
    );
    final slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.42),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _enter,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInCubic,
    ));
    final scaleAnim = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(
        parent: _enter,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    final iconScale = Tween<double>(begin: 0.55, end: 1.0).animate(
      CurvedAnimation(parent: _iconPop, curve: Curves.elasticOut),
    );

    final bgColor = dark
        ? const Color(0xFF0A0E17).withValues(alpha: 0.94)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.96);
    final borderColor = _hovered
        ? accent.withValues(alpha: 0.52)
        : (dark ? const Color(0xFF1E2B44) : const Color(0xFFD5DCE8));

    return SizeTransition(
      sizeFactor: sizeAnim,
      axisAlignment: 1.0,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Dismissible(
          key: ValueKey<int>(widget.item.id),
          direction: DismissDirection.horizontal,
          onDismissed: (_) {
            _closing = true;
            _bar.stop();
            widget.onRemoved();
          },
          child: MouseRegion(
            onEnter: (_) => _onHoverChanged(true),
            onExit: (_) => _onHoverChanged(false),
            child: FadeTransition(
              opacity: fadeAnim,
              child: SlideTransition(
                position: slideAnim,
                child: ScaleTransition(
                  scale: scaleAnim,
                  alignment: widget.isWide ? Alignment.bottomRight : Alignment.bottomCenter,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor, width: 1.1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: dark ? 0.42 : 0.12),
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                            BoxShadow(
                              color: accent.withValues(alpha: dark ? 0.10 : 0.06),
                              blurRadius: 14,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(13, 12, 10, 12),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  ScaleTransition(
                                    scale: iconScale,
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            accent.withValues(alpha: 0.24),
                                            accent.withValues(alpha: 0.08),
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: accent.withValues(alpha: 0.38)),
                                      ),
                                      child: Icon(icon, size: 18, color: accent),
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: Ox.body(
                                            11.5,
                                            weight: FontWeight.w700,
                                            color: accent,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          widget.item.message,
                                          style: Ox.body(13, weight: FontWeight.w500),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: _close,
                                    child: Padding(
                                      padding: const EdgeInsets.all(5),
                                      child: Icon(Icons.close_rounded, size: 16, color: Ox.tertiary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AnimatedBuilder(
                              animation: _bar,
                              builder: (_, __) => Align(
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: (1.0 - _bar.value).clamp(0.0, 1.0),
                                  child: Container(
                                    height: 2.5,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          accent.withValues(alpha: 0.65),
                                          accent,
                                        ],
                                      ),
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
              ),
            ),
          ),
        ),
      ),
    );
  }
}
