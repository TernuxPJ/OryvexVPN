import 'dart:async';

import 'package:flutter/material.dart';

import '../core/changelog_service.dart';
import '../core/controller.dart';
import '../core/text_direction_util.dart';
import 'theme.dart';
import 'widgets/rich_markdown_text.dart';
import 'widgets/section.dart';

/// Top-level Changelog page showing live release notes fetched from `/changelogs/changelog.txt`.
class ChangelogPage extends StatefulWidget {
  const ChangelogPage({super.key, required this.controller});

  final CoreController controller;

  @override
  State<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends State<ChangelogPage> {
  late Future<ChangelogResult> _future;
  CoreState? _lastState;

  @override
  void initState() {
    super.initState();
    _lastState = widget.controller.state;
    widget.controller.addListener(_onController);
    _future = _load(forceRefresh: true);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    final now = widget.controller.state;
    final becameConnected = now == CoreState.connected && _lastState != CoreState.connected;
    _lastState = now;
    if (becameConnected && mounted) {
      setState(() => _future = _load(forceRefresh: true));
    }
  }

  Future<ChangelogResult> _load({bool forceRefresh = false}) {
    final port = widget.controller.state == CoreState.connected
        ? widget.controller.settings.socksPort
        : null;
    return fetchChangelogs(socksPort: port, forceRefresh: forceRefresh);
  }

  void _reload() {
    setState(() => _future = _load(forceRefresh: true));
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth < 380 ? 12.0 : (box.maxWidth < 600 ? 16.0 : 24.0);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(side, pad.top + 20, side, pad.bottom + 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Ox.contentMax),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageTitle(
                    eyebrow: 'Release Notes',
                    title: 'Changelog',
                    trailing: OutlinedButton.icon(
                      onPressed: _reload,
                      icon: Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Refresh'),
                    ),
                  ),
                  FutureBuilder<ChangelogResult>(
                    future: _future,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                          decoration: BoxDecoration(
                            color: Ox.card,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: Ox.darkMode ? const Color(0xFF233252) : Ox.hairline, width: 1.1),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(strokeWidth: 2.5),
                                ),
                                const SizedBox(height: 14),
                                Text('Loading changelog…', style: Ox.body(14, color: Ox.secondary)),
                              ],
                            ),
                          ),
                        );
                      }

                      final result = snap.data;
                      if (result == null || result.status == ChangelogStatus.error) {
                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
                          decoration: BoxDecoration(
                            color: Ox.card,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: Ox.darkMode ? const Color(0xFF233252) : Ox.hairline, width: 1.1),
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.cloud_off_rounded, size: 34, color: Ox.warn),
                                const SizedBox(height: 12),
                                Text(
                                  result?.errorMessage ?? 'Could not load changelog.',
                                  textAlign: TextAlign.center,
                                  style: Ox.body(14, color: Ox.secondary),
                                ),
                                const SizedBox(height: 16),
                                FilledButton.icon(
                                  onPressed: _reload,
                                  icon: Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Try again'),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      if (result.status == ChangelogStatus.empty || result.releases.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
                          decoration: BoxDecoration(
                            color: Ox.card,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: Ox.darkMode ? const Color(0xFF233252) : Ox.hairline, width: 1.1),
                          ),
                          child: Center(
                            child: Text(
                              'No changelog entries have been published yet.',
                              textAlign: TextAlign.center,
                              style: Ox.body(14, color: Ox.secondary),
                            ),
                          ),
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < result.releases.length; i++) ...[
                            if (i > 0) const SizedBox(height: 14),
                            _ReleaseBlock(release: result.releases[i]),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReleaseBlock extends StatelessWidget {
  const _ReleaseBlock({required this.release});

  final ChangelogRelease release;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: Ox.blueWash,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  release.version,
                  style: Ox.code(12.5, weight: FontWeight.w600, color: Ox.link),
                ),
              ),
              if (release.date.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(release.date, style: Ox.body(13, color: Ox.tertiary)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < release.items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _ChangeItemRow(item: release.items[i]),
          ],
        ],
      ),
    );
  }
}

class _ChangeItemRow extends StatelessWidget {
  const _ChangeItemRow({required this.item});

  final ChangelogItem item;

  (String, Color) _badge(bool rtl) => switch (item.kind) {
        ChangelogItemKind.added => (rtl ? 'جدید' : 'New', Ox.success),
        ChangelogItemKind.improved => (rtl ? 'بهبود' : 'Improved', Ox.blue),
        ChangelogItemKind.fixed => (rtl ? 'رفع خطا' : 'Fixed', Ox.warn),
        ChangelogItemKind.note => (rtl ? 'نکته' : 'Note', Ox.tertiary),
      };

  @override
  Widget build(BuildContext context) {
    final rtl = isRtlText(item.text);
    final dir = rtl ? TextDirection.rtl : TextDirection.ltr;
    final (label, color) = _badge(rtl);
    return Directionality(
      textDirection: dir,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: Ox.body(11, weight: FontWeight.w600, color: color),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichMarkdownText(
              item.text,
              textDirection: dir,
              style: Ox.body(14, color: Ox.text, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
