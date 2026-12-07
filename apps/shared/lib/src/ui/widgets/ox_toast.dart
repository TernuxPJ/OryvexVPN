import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

enum OxToastKind { success, info, warn, error }

/// Compact flat-matte floating Toast notification (replaces full-width raw SnackBars).
class OxToast {
  OxToast._();

  static OverlayEntry? _activeEntry;

  static void show(
    BuildContext context,
    String message, {
    OxToastKind kind = OxToastKind.success,
    Duration duration = const Duration(milliseconds: 2800),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _activeEntry?.remove();
    _activeEntry = null;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _OxToastView(
        message: message,
        kind: kind,
        duration: duration,
        onDismissed: () {
          if (_activeEntry == entry) {
            _activeEntry = null;
          }
          entry.remove();
        },
      ),
    );
    _activeEntry = entry;
    overlay.insert(entry);
  }
}

class _OxToastView extends StatefulWidget {
  const _OxToastView({
    required this.message,
    required this.kind,
    required this.duration,
    required this.onDismissed,
  });

  final String message;
  final OxToastKind kind;
  final Duration duration;
  final VoidCallback onDismissed;

  @override
  State<_OxToastView> createState() => _OxToastViewState();
}

class _OxToastViewState extends State<_OxToastView> with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    reverseDuration: const Duration(milliseconds: 180),
  )..forward();

  late final AnimationController _bar = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();

  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, _close);
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    await _enter.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _enter.dispose();
    _bar.dispose();
    super.dispose();
  }

  (Color, IconData) _style() => switch (widget.kind) {
        OxToastKind.success => (Ox.ok, Icons.check_rounded),
        OxToastKind.info => (Ox.blue, Icons.info_outline_rounded),
        OxToastKind.warn => (Ox.warn, Icons.warning_amber_rounded),
        OxToastKind.error => (Ox.danger, Icons.close_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final (accent, icon) = _style();
    final dark = Ox.darkMode;
    final mq = MediaQuery.of(context);
    final isWide = mq.size.width >= 720;

    return Positioned(
      bottom: mq.padding.bottom + 22,
      right: isWide ? 22 : 16,
      left: isWide ? null : 16,
      child: IgnorePointer(
        ignoring: _closing,
        child: Material(
          color: Colors.transparent,
          child: Align(
            alignment: isWide ? Alignment.bottomRight : Alignment.bottomCenter,
            child: FadeTransition(
              opacity: CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic),
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: isWide ? const Offset(0.28, 0.14) : const Offset(0.18, 0.24),
                  end: Offset.zero,
                ).animate(CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic)),
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.95, end: 1.0).animate(
                    CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360, minWidth: 210),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: Container(
                        decoration: BoxDecoration(
                          color: dark ? const Color(0xFF06090F) : const Color(0xFFFFFFFF),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: dark ? const Color(0xFF1A2D54) : const Color(0xFFD7DEE9),
                          ),
                        ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                                  ),
                                  child: Icon(icon, size: 15, color: accent),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    widget.message,
                                    style: Ox.body(13, weight: FontWeight.w500),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: _close,
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(Icons.close_rounded, size: 15, color: Ox.tertiary),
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
                                child: Container(height: 2.2, color: accent),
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
