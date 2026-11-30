import 'package:flutter/material.dart';

import '../../core/changelog_service.dart';
import '../../core/text_direction_util.dart';
import '../theme.dart';

/// Opens the live Changelogs modal, fetching `/changelogs/changelog.txt` directly from GitHub.
Future<void> showChangelogs(BuildContext context, {int? socksPort}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Changelogs',
    barrierColor: Colors.black.withValues(alpha: 0.58),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, animation, secondaryAnimation) => _ChangelogsDialog(socksPort: socksPort),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _ChangelogsDialog extends StatefulWidget {
  const _ChangelogsDialog({this.socksPort});

  final int? socksPort;

  @override
  State<_ChangelogsDialog> createState() => _ChangelogsDialogState();
}

class _ChangelogsDialogState extends State<_ChangelogsDialog> {
  late Future<ChangelogResult> _future;

  @override
  void initState() {
    super.initState();
    _future = fetchChangelogs(socksPort: widget.socksPort, forceRefresh: true);
  }

  void _reload() {
    setState(() {
      _future = fetchChangelogs(socksPort: widget.socksPort, forceRefresh: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 500,
          constraints: BoxConstraints(maxHeight: size.height - 48),
          margin: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Ox.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Ox.hairlineSoft),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 48,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 12, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Text('Changelogs', style: Ox.headline(22)),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Ox.blueWash,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: Ox.blue.withValues(alpha: 0.28)),
                            ),
                            child: Text(
                              'Live',
                              style: Ox.body(12, weight: FontWeight.w600, color: Ox.link),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh changelogs',
                      onPressed: _reload,
                      icon: Icon(Icons.refresh_rounded, color: Ox.secondary),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: Ox.secondary),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: FutureBuilder<ChangelogResult>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(24, 32, 24, 36),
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
                              Text('Loading changelogs…', style: Ox.body(14, color: Ox.secondary)),
                            ],
                          ),
                        ),
                      );
                    }

                    final result = snap.data;
                    if (result == null || result.status == ChangelogStatus.error) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.cloud_off_rounded, size: 36, color: Ox.warn),
                              const SizedBox(height: 12),
                              Text(
                                result?.errorMessage ?? 'Could not load changelogs.',
                                textAlign: TextAlign.center,
                                style: Ox.body(14, color: Ox.secondary),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: _reload,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Try again'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    if (result.status == ChangelogStatus.empty || result.releases.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
                        child: Center(
                          child: Text(
                            'No changelog entries have been published yet.',
                            textAlign: TextAlign.center,
                            style: Ox.body(14, color: Ox.secondary),
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      itemCount: result.releases.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) => _ReleaseCard(release: result.releases[i]),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard({required this.release});

  final ChangelogRelease release;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.nav,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: Ox.blueWash,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Ox.blue.withValues(alpha: 0.3)),
                ),
                child: Text(
                  release.version,
                  style: Ox.code(12.5, weight: FontWeight.w600, color: Ox.link),
                ),
              ),
              if (release.date.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(release.date, style: Ox.body(12.5, color: Ox.tertiary)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < release.items.length; i++) ...[
            if (i > 0) const SizedBox(height: 7),
            _ChangeRow(item: release.items[i]),
          ],
        ],
      ),
    );
  }
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.item});

  final ChangelogItem item;

  (String, Color) get _badge => switch (item.kind) {
        ChangelogItemKind.added => ('NEW', Ox.success),
        ChangelogItemKind.improved => ('IMPROVED', Ox.blue),
        ChangelogItemKind.fixed => ('FIXED', Ox.warn),
        ChangelogItemKind.note => ('NOTE', Ox.tertiary),
      };

  @override
  Widget build(BuildContext context) {
    final (label, color) = _badge;
    final dir = textDirectionFor(item.text);
    return Directionality(
      textDirection: dir,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Text(
              label,
              style: Ox.body(10, weight: FontWeight.w700, color: color),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.text,
              textDirection: dir,
              style: Ox.body(13.5, color: Ox.text),
            ),
          ),
        ],
      ),
    );
  }
}
