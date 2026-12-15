import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/controller.dart';
import '../../core/notice_service.dart';
import '../../core/text_direction_util.dart';
import '../theme.dart';
import 'rich_markdown_text.dart';

/// Displays live announcements fetched from `/notice/<type>.txt` at the top of the Connect page
/// with automatic background polling and smooth GPU-accelerated IN/OUT animations.
class NoticeBanners extends StatefulWidget {
  const NoticeBanners({super.key, required this.controller});

  final CoreController controller;

  /// How often to silently check GitHub for updated, added, or removed notices.
  static const pollInterval = Duration(hours: 1);

  @override
  State<NoticeBanners> createState() => _NoticeBannersState();
}

class _NoticeBannersState extends State<NoticeBanners> {
  static final Set<String> _sessionDismissed = <String>{};
  static DateTime? _lastPollAt;

  List<NoticeEntry> _notices = const <NoticeEntry>[];
  final Set<String> _exiting = <String>{};
  bool _loaded = false;
  bool _fetching = false;
  bool _pendingRefresh = false;
  CoreState? _lastState;
  Timer? _pollTimer;
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    _lastState = widget.controller.state;
    final cached = cachedNotices;
    if (cached.isNotEmpty) {
      _notices = cached;
      _loaded = true;
    }
    widget.controller.addListener(_onController);
    final stale = _lastPollAt == null ||
        DateTime.now().difference(_lastPollAt!) >= NoticeBanners.pollInterval;
    if (!_loaded || stale) {
      unawaited(_load(forceRefresh: true));
    }
    _pollTimer = Timer.periodic(
      NoticeBanners.pollInterval,
      (_) => unawaited(_load(forceRefresh: true)),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _retryTimer?.cancel();
    widget.controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    final now = widget.controller.state;
    final becameConnected = now == CoreState.connected && _lastState != CoreState.connected;
    _lastState = now;
    // Only re-fetch on connect if no notices have been loaded yet (e.g. offline at launch).
    if (becameConnected && _notices.isEmpty) {
      unawaited(_load(forceRefresh: true));
    }
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_fetching) {
      if (forceRefresh) _pendingRefresh = true;
      return;
    }
    _fetching = true;
    _pendingRefresh = false;
    try {
      final port = widget.controller.state == CoreState.connected
          ? widget.controller.settings.socksPort
          : null;
      final items = await fetchNotices(socksPort: port, forceRefresh: forceRefresh);
      if (!mounted) return;
      if (items == null) {
        // Transient network error: keep existing notices and retry shortly.
        _retryTimer?.cancel();
        _retryTimer = Timer(const Duration(minutes: 2), () {
          if (mounted) unawaited(_load(forceRefresh: true));
        });
        return;
      }
      _retryTimer?.cancel();
      _lastPollAt = DateTime.now();
      final incomingIds = items.map((e) => e.id).toSet();
      final currentIds = _notices.map((e) => e.id).toSet();
      final changed = !_loaded ||
          incomingIds.length != currentIds.length ||
          !incomingIds.containsAll(currentIds);
      if (changed) {
        unawaited(_notifyNewNotices(items));
        setState(() {
          _notices = items;
          _exiting.removeWhere((id) => !incomingIds.contains(id));
          _loaded = true;
        });
      }
    } finally {
      _fetching = false;
      if (_pendingRefresh && mounted) {
        _pendingRefresh = false;
        unawaited(_load(forceRefresh: true));
      }
    }
  }


  static bool _isPersianText(String text) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(text);

  static (String, String?) _formatNoticeForNotification(String raw) {
    String? url;
    final mdLink = RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)');
    var cleaned = raw.replaceAllMapped(mdLink, (m) {
      url ??= m.group(2);
      return m.group(1) ?? '';
    });
    if (url == null) {
      final bare = RegExp(r'https?://[^\s)\]>]+').firstMatch(cleaned);
      if (bare != null) url = bare.group(0);
    }
    cleaned = cleaned
        .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'$1')
        .replaceAll(RegExp(r'__([^_]+)__'), r'$1')
        .replaceAll(RegExp(r'`([^`]+)`'), r'$1')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return (cleaned, url);
  }

  Future<void> _notifyNewNotices(List<NoticeEntry> entries) async {
    if (!widget.controller.backend.isAndroid || entries.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = (prefs.getStringList('oryvex.notified_notices') ?? <String>[]).toSet();
      final lang = WidgetsBinding.instance.platformDispatcher.locale.languageCode.toLowerCase();
      final preferFa = lang == 'fa' || lang == 'prs';
      final hasFa = entries.any((e) => _isPersianText('${e.title} ${e.description}'));
      final hasEn = entries.any((e) => !_isPersianText('${e.title} ${e.description}'));

      final filtered = (hasFa && hasEn)
          ? entries.where((e) => _isPersianText('${e.title} ${e.description}') == preferFa).toList()
          : entries;

      var changed = false;
      final postedUrls = <String>{};
      for (final n in entries) {
        if (!filtered.contains(n) && !seen.contains(n.id)) {
          seen.add(n.id);
          changed = true;
        }
      }
      for (final n in filtered) {
        if (seen.contains(n.id)) continue;
        seen.add(n.id);
        changed = true;
        final (cleanTitle, titleUrl) = _formatNoticeForNotification(n.title);
        final (cleanBody, bodyUrl) = _formatNoticeForNotification(
          n.description.isNotEmpty ? n.description : n.title,
        );
        final actionUrl = bodyUrl ?? titleUrl;
        if (actionUrl != null && !postedUrls.add(actionUrl)) continue;
        final id = 3000 + ((actionUrl ?? n.id).hashCode.abs() % 50000);
        await widget.controller.backend.showNotification(
          id: id,
          title: cleanTitle.isNotEmpty ? cleanTitle : 'OryvexVPN Notice',
          body: cleanBody.isNotEmpty ? cleanBody : cleanTitle,
          url: actionUrl,
        );
      }
      if (changed) {
        await prefs.setStringList('oryvex.notified_notices', seen.take(60).toList());
      }
    } catch (_) {}
  }

  void _dismiss(String id) {
    if (_exiting.contains(id)) return;
    setState(() => _exiting.add(id));
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() {
        _exiting.remove(id);
        _sessionDismissed.add(id);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    final visible = _notices.where((n) => !_sessionDismissed.contains(n.id)).toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();

    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < visible.length; i++)
              _AnimatedNoticeCard(
                key: ValueKey<String>(visible[i].id),
                entry: visible[i],
                exiting: _exiting.contains(visible[i].id),
                bottomGap: i < visible.length - 1 ? 10 : 0,
                onDismiss: () => _dismiss(visible[i].id),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedNoticeCard extends StatefulWidget {
  const _AnimatedNoticeCard({
    super.key,
    required this.entry,
    required this.exiting,
    required this.bottomGap,
    required this.onDismiss,
  });

  final NoticeEntry entry;
  final bool exiting;
  final double bottomGap;
  final VoidCallback onDismiss;

  @override
  State<_AnimatedNoticeCard> createState() => _AnimatedNoticeCardState();
}

class _AnimatedNoticeCardState extends State<_AnimatedNoticeCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      reverseDuration: const Duration(milliseconds: 200),
    );
    final curved = CurvedAnimation(
      parent: _anim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _fade = curved;
    _slide = Tween<Offset>(begin: const Offset(0, -0.06), end: Offset.zero).animate(curved);
    _scale = Tween<double>(begin: 0.98, end: 1.0).animate(curved);
    _anim.forward();
  }

  @override
  void didUpdateWidget(covariant _AnimatedNoticeCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.exiting && !oldWidget.exiting) {
      _anim.reverse();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _fade,
      axisAlignment: -1,
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: ScaleTransition(
            scale: _scale,
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.bottomGap),
              child: _NoticeCard(entry: widget.entry, onDismiss: widget.onDismiss),
            ),
          ),
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.entry, required this.onDismiss});

  final NoticeEntry entry;
  final VoidCallback onDismiss;

  Color get _accent => switch (entry.type) {
        'error' => Ox.danger,
        'warn' => Ox.warn,
        'success' => Ox.success,
        _ => Ox.blue,
      };

  String _badgeLabel(bool rtl) => rtl
      ? switch (entry.type) {
          'error' => 'خطا',
          'warn' => 'هشدار',
          'success' => 'موفقیت',
          _ => 'اطلاعیه',
        }
      : switch (entry.type) {
          'error' => 'Alert',
          'warn' => 'Warning',
          'success' => 'Update',
          _ => 'Notice',
        };

  IconData get _fallbackIcon => switch (entry.type) {
        'error' => Icons.error_outline_rounded,
        'warn' => Icons.warning_amber_rounded,
        'success' => Icons.check_circle_outline_rounded,
        _ => Icons.info_outline_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final color = _accent;
    final rtl = isRtlText('${entry.title} ${entry.description}');
    final dir = rtl ? TextDirection.rtl : TextDirection.ltr;

    return Directionality(
      textDirection: dir,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: Ox.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: Ox.darkMode ? 0.28 : 0.24)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _NoticeIcon(entry: entry, color: color, fallback: _fallbackIcon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: RichMarkdownText(
                          entry.title,
                          textDirection: textDirectionFor(entry.title),
                          style: Ox.body(14.5, weight: FontWeight.w600, color: Ox.text),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          _badgeLabel(rtl),
                          style: Ox.body(11, weight: FontWeight.w600, color: color),
                        ),
                      ),
                    ],
                  ),
                  if (entry.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    RichMarkdownText(
                      entry.description,
                      textDirection: textDirectionFor(entry.description),
                      style: Ox.body(13.5, color: Ox.secondary, height: 1.45),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: rtl ? 'بستن' : 'Dismiss',
              onPressed: onDismiss,
              icon: Icon(Icons.close_rounded, size: 18, color: Ox.tertiary),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeIcon extends StatelessWidget {
  const _NoticeIcon({
    required this.entry,
    required this.color,
    required this.fallback,
  });

  final NoticeEntry entry;
  final Color color;
  final IconData fallback;

  @override
  Widget build(BuildContext context) {
    if (entry.svgIcon != null) {
      return SvgPicture.string(
        entry.svgIcon!,
        width: 30,
        height: 30,
        fit: BoxFit.contain,
      );
    }
    if (entry.pngIcon != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Image.memory(
          entry.pngIcon!,
          width: 30,
          height: 30,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(9),
      ),
      alignment: Alignment.center,
      child: Icon(fallback, size: 18, color: color),
    );
  }
}
