import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/log_line.dart';
import '../core/settings.dart';
import 'theme.dart';
import 'widgets/motion.dart';
import 'widgets/section.dart';

/// Activity & Diagnostics: live core log viewer with Proton-style severity badges,
/// instant keyword search, problem counters, smooth virtualized scrolling, and one-tap
/// diagnostic report copy.
class LogsPage extends StatefulWidget {
  const LogsPage({super.key, required this.controller});

  final CoreController controller;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  final _scroll = ScrollController();
  final _searchCtrl = TextEditingController();
  bool _follow = true;
  String _filter = 'core';
  String _query = '';
  int _seenRevision = -1;
  List<LogLine> _cachedVisible = const <LogLine>[];
  String _cachedFilter = '';
  String _cachedQuery = '';
  int _errCount = 0;
  int _warnCount = 0;

  static const _filters = <String, String>{
    'core': 'Core',
    'problems': 'Problems',
    'all': 'All',
  };

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _levelColor(LogLevel l) => switch (l) {
        LogLevel.error => Ox.danger,
        LogLevel.warn => Ox.warn,
        LogLevel.info => Ox.link,
        LogLevel.plain => Ox.secondary,
        _ => Ox.tertiary,
      };

  List<LogLine> _visible() {
    final rev = widget.controller.logRevision;
    if (rev == _seenRevision && _filter == _cachedFilter && _query == _cachedQuery) {
      return _cachedVisible;
    }
    final all = widget.controller.logs;
    int errs = 0;
    int warns = 0;
    for (final l in all) {
      if (l.level == LogLevel.error) {
        errs++;
      } else if (l.level == LogLevel.warn) {
        warns++;
      }
    }
    _errCount = errs;
    _warnCount = warns;

    final q = _query.trim().toLowerCase();
    Iterable<LogLine> seq = switch (_filter) {
      'problems' => all.where((l) => l.isProblem),
      'all' => all,
      _ => all.where((l) => !l.isNoise),
    };
    if (q.isNotEmpty) {
      seq = seq.where((l) =>
          l.text.toLowerCase().contains(q) ||
          l.levelTag.toLowerCase().contains(q) ||
          l.clock.contains(q));
    }
    final filtered = seq.toList(growable: false);
    _cachedVisible = filtered;
    _cachedFilter = _filter;
    _cachedQuery = _query;
    return filtered;
  }

  void _toBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      final gap = max - _scroll.offset;
      if (gap <= 0.5) return;
      if (!animate || gap > 1400 || context.reduceMotion) {
        _scroll.jumpTo(max);
      } else {
        _scroll.animateTo(
          max,
          duration: const Duration(milliseconds: 200),
          curve: Ox.easeOut,
        );
      }
    });
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollUpdateNotification && n.dragDetails != null) {
      final atBottom = n.metrics.pixels >= n.metrics.maxScrollExtent - 28;
      if (_follow && !atBottom && (n.scrollDelta ?? 0) < 0) {
        setState(() => _follow = false);
      } else if (!_follow && atBottom) {
        setState(() => _follow = true);
      }
    }
    return false;
  }

  void _snack(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _copyDiagnostics() {
    final c = widget.controller;
    final route = Choices.protocols[c.activeProtocol ?? c.settings.protocol] ?? c.settings.protocol;
    final header = StringBuffer()
      ..writeln('=== OryvexVPN Diagnostics ===')
      ..writeln('State: ${c.state.name}')
      ..writeln('Route: $route')
      ..writeln('Ping: ${c.pingMs != null ? "${c.pingMs} ms" : "n/a"}')
      ..writeln('Errors: $_errCount | Warnings: $_warnCount')
      ..writeln('=============================');
    Clipboard.setData(ClipboardData(text: '${header.toString()}\n${c.exportLogs()}'));
    _snack('Diagnostics & activity logs copied.');
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final compact = context.oxSize == OxSize.compact;
    final hPad = compact ? 14.0 : 22.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, pad.top + 8, hPad, pad.bottom + 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final lines = _visible();
              final rev = widget.controller.logRevision;
              if (rev != _seenRevision) {
                _seenRevision = rev;
                if (_follow) {
                  _toBottom(animate: lines.length > 1);
                }
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageTitle(
                    eyebrow: 'Live diagnostics & logs',
                    title: 'Activity',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _ToolButton(
                          icon: Icons.bug_report_rounded,
                          tooltip: 'Copy diagnostic report',
                          accent: Ox.cosmicViolet,
                          onTap: _copyDiagnostics,
                        ),
                        const SizedBox(width: 8),
                        _ToolButton(
                          icon: Icons.copy_all_rounded,
                          tooltip: 'Copy activity logs',
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: widget.controller.exportLogs()));
                            _snack('Activity copied to clipboard.');
                          },
                        ),
                        const SizedBox(width: 8),
                        _ToolButton(
                          icon: Icons.delete_sweep_rounded,
                          tooltip: 'Clear activity',
                          accent: Ox.danger,
                          onTap: () {
                            widget.controller.clearLogs();
                            _snack('Activity cleared.');
                          },
                        ),
                      ],
                    ),
                  ),
                  _DiagnosticSummaryBar(
                    controller: widget.controller,
                    errorCount: _errCount,
                    warnCount: _warnCount,
                    visibleCount: lines.length,
                    onTapProblems: () => setState(() {
                      _filter = 'problems';
                      _follow = true;
                      _seenRevision = -1;
                    }),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 680;
                      final seg = ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 360 : double.infinity),
                        child: Segmented(
                          options: _filters,
                          value: _filter,
                          onChanged: (v) => setState(() {
                            _filter = v;
                            _follow = true;
                            _seenRevision = -1;
                          }),
                        ),
                      );
                      final search = _SearchBox(
                        controller: _searchCtrl,
                        query: _query,
                        onChanged: (v) => setState(() {
                          _query = v;
                          _seenRevision = -1;
                        }),
                        onClear: () {
                          _searchCtrl.clear();
                          setState(() {
                            _query = '';
                            _seenRevision = -1;
                          });
                        },
                      );
                      if (wide) {
                        return Row(
                          children: [
                            Expanded(flex: 5, child: seg),
                            const SizedBox(width: 12),
                            Expanded(flex: 6, child: search),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          seg,
                          const SizedBox(height: 10),
                          search,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: RepaintBoundary(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Ox.darkMode ? const Color(0xF00E1220) : Ox.tile,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Ox.darkMode ? Ox.hairline : Ox.hairline,
                            width: 1.0,
                          ),
                          boxShadow: Ox.tileShadow,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(19),
                          child: _listBody(context, lines),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _listBody(BuildContext context, List<LogLine> lines) {
    final Widget body;
    if (lines.isEmpty) {
      final isSearch = _query.trim().isNotEmpty;
      body = Center(
        key: ValueKey('empty_${_filter}_$isSearch'),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (_filter == 'problems' ? Ox.ok : Ox.cosmicViolet).withValues(alpha: 0.14),
                  border: Border.all(
                    color: (_filter == 'problems' ? Ox.ok : Ox.cosmicViolet).withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  isSearch
                      ? Icons.search_off_rounded
                      : (_filter == 'problems' ? Icons.verified_rounded : Icons.terminal_rounded),
                  size: 28,
                  color: _filter == 'problems' && !isSearch ? Ox.ok : Ox.link,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isSearch
                    ? 'No matching entries'
                    : (_filter == 'problems' ? 'All clear — no issues found' : 'Waiting for activity'),
                style: Ox.headline(20, weight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                isSearch
                    ? 'Try another search keyword or clear the filter.'
                    : (_filter == 'problems'
                        ? 'Warnings and errors will appear here automatically if anything needs attention.'
                        : 'Connect OryvexVPN to inspect live tunnel handshakes, bridges, and DNS routing.'),
                textAlign: TextAlign.center,
                style: Ox.body(14, color: Ox.secondary),
              ),
            ],
          ),
        ),
      );
    } else {
      body = NotificationListener<ScrollNotification>(
        key: const ValueKey('list'),
        onNotification: _onScroll,
        child: Scrollbar(
          controller: _scroll,
          interactive: true,
          radius: const Radius.circular(8),
          child: ListView.builder(
            controller: _scroll,
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 56),
            itemCount: lines.length,
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            itemBuilder: (context, i) => _line(lines[i], i),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: Ox.fast,
            child: body,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 14,
          child: Center(
            child: AnimatedSlide(
              offset: _follow || lines.isEmpty ? const Offset(0, 1.8) : Offset.zero,
              duration: Ox.medium,
              curve: Ox.easeOut,
              child: AnimatedOpacity(
                opacity: _follow || lines.isEmpty ? 0 : 1,
                duration: Ox.fast,
                child: Pressable(
                  onTap: _follow
                      ? null
                      : () {
                          setState(() => _follow = true);
                          _toBottom();
                        },
                  semanticLabel: 'Jump to latest',
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Ox.cosmicViolet, Ox.blueCta],
                      ),
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: [
                        BoxShadow(
                          color: Ox.cosmicViolet.withValues(alpha: 0.40),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_downward_rounded, size: 15, color: Colors.white),
                        const SizedBox(width: 6),
                        Text('Jump to latest', style: Ox.body(13.5, weight: FontWeight.w600, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _line(LogLine l, int index) {
    final isErr = l.level == LogLevel.error;
    final isWarn = l.level == LogLevel.warn;
    final isOk = l.kind == LogKind.success;
    final badgeColor = isOk ? Ox.ok : _levelColor(l.level);
    final rowBg = isErr
        ? Ox.danger.withValues(alpha: 0.08)
        : isWarn
            ? Ox.warn.withValues(alpha: 0.07)
            : (index.isOdd ? Ox.overlay.withValues(alpha: 0.03) : Colors.transparent);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: l.toString()));
        _snack('Log entry copied.');
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: rowBg,
          borderRadius: BorderRadius.circular(10),
          border: (isErr || isWarn)
              ? Border(left: BorderSide(color: badgeColor, width: 2.5))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.clock,
              style: Ox.code(11.5, color: Ox.tertiary, height: 1.45),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: badgeColor.withValues(alpha: 0.32), width: 0.7),
              ),
              child: Text(
                l.levelTag,
                style: Ox.code(10.5, weight: FontWeight.w700, color: badgeColor, height: 1.25),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l.text,
                style: Ox.code(
                  12.5,
                  height: 1.42,
                  color: isOk
                      ? Ox.ok
                      : isErr
                          ? Ox.danger
                          : isWarn
                              ? Ox.warn
                              : Ox.text,
                ),
              ),
            ),
            if (l.repeat > 1) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: Ox.field,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Ox.hairline),
                ),
                child: Text(
                  '×${l.repeat}',
                  style: Ox.code(10.5, weight: FontWeight.w600, color: Ox.secondary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DiagnosticSummaryBar extends StatelessWidget {
  const _DiagnosticSummaryBar({
    required this.controller,
    required this.errorCount,
    required this.warnCount,
    required this.visibleCount,
    required this.onTapProblems,
  });

  final CoreController controller;
  final int errorCount;
  final int warnCount;
  final int visibleCount;
  final VoidCallback onTapProblems;

  @override
  Widget build(BuildContext context) {
    final connected = controller.state == CoreState.connected;
    final busy = controller.state == CoreState.connecting || controller.state == CoreState.stopping;
    final statusColor = connected ? Ox.ok : (busy ? Ox.warn : Ox.tertiary);
    final routeName = Choices.protocols[controller.activeProtocol ?? controller.settings.protocol] ?? 'Auto';

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _StatPill(
          icon: connected ? Icons.shield_rounded : Icons.shield_outlined,
          label: connected ? '$routeName · Live' : (busy ? '$routeName · Connecting' : '$routeName · Idle'),
          color: statusColor,
        ),
        _StatPill(
          icon: Icons.error_outline_rounded,
          label: '$errorCount errors',
          color: errorCount > 0 ? Ox.danger : Ox.tertiary,
          onTap: errorCount > 0 ? onTapProblems : null,
        ),
        _StatPill(
          icon: Icons.warning_amber_rounded,
          label: '$warnCount warnings',
          color: warnCount > 0 ? Ox.warn : Ox.tertiary,
          onTap: warnCount > 0 ? onTapProblems : null,
        ),
        _StatPill(
          icon: Icons.list_alt_rounded,
          label: '$visibleCount shown',
          color: Ox.link,
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.icon,
    required this.label,
    required this.color,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.34), width: 0.9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(label, style: Ox.body(12, weight: FontWeight.w600, color: color)),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Pressable(onTap: onTap, borderRadius: BorderRadius.circular(999), child: pill);
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Ox.hairline),
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: Ox.body(14, color: Ox.text),
        decoration: InputDecoration(
          hintText: 'Filter logs (e.g. towix, bypass, error, ping)…',
          hintStyle: Ox.body(13.5, color: Ox.tertiary),
          prefixIcon: Icon(Icons.search_rounded, size: 18, color: Ox.secondary),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded, size: 17, color: Ox.secondary),
                  onPressed: onClear,
                  tooltip: 'Clear search',
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.accent,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final c = accent ?? Ox.link;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: Ox.tile,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.withValues(alpha: 0.30)),
          ),
          child: Icon(icon, size: 19, color: c),
        ),
      ),
    );
  }
}
