import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/controller.dart';
import '../core/log_line.dart';
import '../core/settings.dart';
import 'theme.dart';
import 'widgets/ox_toast.dart';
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
  String _source = 'all';
  String _query = '';
  int _seenRevision = -1;
  List<LogLine> _cachedVisible = const <LogLine>[];
  String _cachedFilter = '';
  String _cachedSource = '';
  String _cachedQuery = '';
  int _errCount = 0;
  int _warnCount = 0;

  static const _filters = <String, String>{
    'core': 'Live',
    'problems': 'Problems',
    'all': 'All',
  };

  static const _sources = <String, String>{
    'all': 'All Sections',
    'vpn': 'VPN Core',
    'remote-share': 'Remote Share',
    'ip-scanner': 'IP Scanner',
    'xray': 'Xray',
    'doctor': 'Doctor',
    'ping': 'Ping',
    'settings': 'Settings',
  };

  static const _appModules = <String>{
    'remote-share',
    'ip-scanner',
    'xray',
    'doctor',
    'ping',
    'settings',
    'updates',
    'app',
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

  Color _moduleColor(String mod) => switch (mod.trim().toLowerCase()) {
        'remote-share' => Ox.blue,
        'ip-scanner' => Ox.ok,
        'xray' => Ox.link,
        'doctor' => Ox.warn,
        'ping' => Ox.ok,
        'settings' => Ox.secondary,
        _ => Ox.link,
      };

  List<LogLine> _visible() {
    final rev = widget.controller.logRevision;
    if (rev == _seenRevision &&
        _filter == _cachedFilter &&
        _source == _cachedSource &&
        _query == _cachedQuery) {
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
    if (_source == 'vpn') {
      seq = seq.where((l) => !_appModules.contains(l.module.trim().toLowerCase()));
    } else if (_source != 'all') {
      seq = seq.where((l) => l.module.trim().toLowerCase() == _source);
    }
    if (q.isNotEmpty) {
      seq = seq.where((l) =>
          l.text.toLowerCase().contains(q) ||
          l.levelTag.toLowerCase().contains(q) ||
          l.module.toLowerCase().contains(q) ||
          l.moduleLabel.toLowerCase().contains(q) ||
          l.clock.contains(q));
    }
    final filtered = seq.toList(growable: false);
    _cachedVisible = filtered;
    _cachedFilter = _filter;
    _cachedSource = _source;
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
    OxToast.show(context, text);
  }

  void _copyDiagnostics() {
    final c = widget.controller;
    final route = Choices.protocols[c.activeProtocol ?? c.settings.protocol] ?? c.settings.protocol;
    final header = StringBuffer()
      ..writeln('=== OryvexVPN Diagnostics ===')
      ..writeln('State: ${c.state.name}')
      ..writeln('Route: $route')
      ..writeln('Ping: ${c.pingMs != null ? "${c.pingMs} ms" : "n/a"}')
      ..writeln('Discord RPC: ${c.discordRpc.statusText}')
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
      padding: EdgeInsets.fromLTRB(hPad, pad.top + 8, hPad, pad.bottom + 24),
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
                          accent: Ox.blue,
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
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final entry in _sources.entries) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Pressable(
                              onTap: () => setState(() {
                                _source = entry.key;
                                _follow = true;
                                _seenRevision = -1;
                              }),
                              semanticLabel: entry.value,
                              borderRadius: BorderRadius.circular(99),
                              child: AnimatedContainer(
                                duration: Ox.fast,
                                curve: Ox.easeOut,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _source == entry.key
                                      ? Ox.blue.withValues(alpha: 0.16)
                                      : Ox.field,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: _source == entry.key
                                        ? Ox.blue.withValues(alpha: 0.55)
                                        : Ox.hairline,
                                  ),
                                ),
                                child: Text(
                                  entry.value,
                                  style: Ox.body(
                                    12,
                                    weight: _source == entry.key ? FontWeight.w600 : FontWeight.w500,
                                    color: _source == entry.key ? Ox.link : Ox.secondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: RepaintBoundary(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Ox.darkMode ? Ox.surfaceBottom.withValues(alpha: 0.94) : Ox.tile,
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
                  color: (_filter == 'problems' ? Ox.ok : Ox.blue).withValues(alpha: 0.14),
                  border: Border.all(
                    color: (_filter == 'problems' ? Ox.ok : Ox.blue).withValues(alpha: 0.35),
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
            duration: const Duration(milliseconds: 240),
            reverseDuration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(anim),
                child: child,
              ),
            ),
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
                      color: Ox.blueCta,
                      borderRadius: BorderRadius.circular(99),
                      boxShadow: const <BoxShadow>[],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_downward_rounded, size: 15, color: Colors.white),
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
            if (l.moduleLabel.isNotEmpty) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: _moduleColor(l.module).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: _moduleColor(l.module).withValues(alpha: 0.30), width: 0.7),
                ),
                child: Text(
                  l.moduleLabel,
                  style: Ox.code(
                    10,
                    weight: FontWeight.w700,
                    color: _moduleColor(l.module),
                    height: 1.25,
                  ),
                ),
              ),
            ],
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
    final statusWord = connected ? 'Live' : (busy ? 'Syncing' : 'Idle');

    final cards = <Widget>[
      _TelemetryKpiCard(
        icon: connected ? Icons.shield_rounded : Icons.shield_outlined,
        value: statusWord,
        caption: routeName,
        color: statusColor,
        liveDot: connected,
      ),
      _TelemetryKpiCard(
        icon: Icons.error_outline_rounded,
        value: '$errorCount',
        caption: errorCount == 1 ? 'Error' : 'Errors',
        color: errorCount > 0 ? Ox.danger : Ox.secondary,
        highlight: errorCount > 0,
        onTap: errorCount > 0 ? onTapProblems : null,
      ),
      _TelemetryKpiCard(
        icon: Icons.warning_amber_rounded,
        value: '$warnCount',
        caption: warnCount == 1 ? 'Warning' : 'Warnings',
        color: warnCount > 0 ? Ox.warn : Ox.secondary,
        highlight: warnCount > 0,
        onTap: warnCount > 0 ? onTapProblems : null,
      ),
      _TelemetryKpiCard(
        icon: Icons.list_alt_rounded,
        value: '$visibleCount',
        caption: 'Lines shown',
        color: Ox.link,
        highlight: true,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 520) {
          return Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: cards[i]),
              ],
            ],
          );
        }
        return Column(
          children: [
            Row(
              children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 10),
                Expanded(child: cards[1]),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: cards[2]),
                const SizedBox(width: 10),
                Expanded(child: cards[3]),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TelemetryKpiCard extends StatelessWidget {
  const _TelemetryKpiCard({
    required this.icon,
    required this.value,
    required this.caption,
    required this.color,
    this.highlight = false,
    this.liveDot = false,
    this.onTap,
  });

  final IconData icon;
  final String value;
  final String caption;
  final Color color;
  final bool highlight;
  final bool liveDot;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final active = highlight || liveDot;
    final card = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.08) : Ox.field,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: active ? color.withValues(alpha: 0.34) : Ox.hairline,
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: active ? 0.16 : 0.09),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: color.withValues(alpha: active ? 0.36 : 0.18)),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (liveDot) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ox.code(
                          14,
                          weight: FontWeight.w700,
                          color: active ? color : Ox.text,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(11, weight: FontWeight.w500, color: Ox.tertiary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Pressable(onTap: onTap, borderRadius: BorderRadius.circular(13), child: card);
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
          hintText: 'Filter logs (e.g. remote-share, ip-scanner, xray, doctor, ping)…',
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
