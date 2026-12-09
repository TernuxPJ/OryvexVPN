import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/veylo_engine.dart';
import '../theme.dart';
import 'motion.dart';
import 'ox_toast.dart';
import 'section.dart';

/// Interactive controls shown on the Connect screen when the Veylo serverless shield is selected.
class VeyloControls extends StatelessWidget {
  const VeyloControls({super.key, required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;

    return AnimatedBuilder(
      animation: c.veyloMonitor,
      builder: (context, _) {
        final mon = c.veyloMonitor;
        final activeRules = VeyloCatalog.buildEffectiveBlockRules(
          s,
          cachedPackDomains: mon.cachedPacks,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Encrypted DNS protocol', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 10),
            Segmented(
              options: VeyloCatalog.dnsProtocols,
              value: s.veyloDnsProtocol,
              onChanged: (v) => c.updateSettings((x) => x.veyloDnsProtocol = v),
            ),
            const SizedBox(height: 8),
            Text(
              VeyloCatalog.dnsProtocolHints[s.veyloDnsProtocol] ?? '',
              style: Ox.body(12.5, color: Ox.secondary),
            ),
            const SizedBox(height: 16),
            // Live Shield Telemetry & Counters Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Ox.tileHi,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Ox.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.verified_user_outlined, size: 16, color: Ox.link),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Veylo Serverless Shield',
                          style: Ox.body(13.5, weight: FontWeight.w600),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Ox.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${activeRules.length} rules',
                          style: Ox.code(11, color: Ox.link),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _StatPill(
                        label: 'Firewall',
                        value: s.veyloFirewallEnabled
                            ? '${s.veyloBlockedApps.length} blocked · ${s.veyloBypassApps.length} bypass'
                            : 'Off',
                      ),
                      _StatPill(
                        label: 'Allowed',
                        value: '${mon.allowedCount}',
                      ),
                      _StatPill(
                        label: 'Blocked',
                        value: '${mon.blockedCount}',
                      ),
                    ],
                  ),
                  if (mon.lastUpdateNote.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(mon.lastUpdateNote, style: Ox.body(12, color: Ox.secondary)),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => showVeyloFirewallModal(context, c),
                        icon: const Icon(Icons.apps_rounded, size: 16),
                        label: const Text('Per-App Firewall'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showVeyloMonitorModal(context, c),
                        icon: const Icon(Icons.monitor_heart_outlined, size: 16),
                        label: Text('Live Monitor (${mon.totalCount})'),
                      ),
                      OutlinedButton.icon(
                        onPressed: mon.updatingLists
                            ? null
                            : () async {
                                final count = await mon.refreshBlocklists(s.veyloBlocklists);
                                if (context.mounted) {
                                  OxToast.show(
                                    context,
                                    count > 0
                                        ? 'Updated $count fresh Veylo blocklist rules.'
                                        : 'Using built-in offline Veylo blocklists.',
                                  );
                                }
                              },
                        icon: const Icon(Icons.sync_rounded, size: 16),
                        label: Text(mon.updatingLists ? 'Updating…' : 'Update Lists'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('Curated offline blocklists', style: Ox.body(15, weight: FontWeight.w500)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pack in VeyloCatalog.blocklistPacks)
                  FilterChip(
                    selected: s.veyloBlocklists.contains(pack.id),
                    label: Text(pack.name),
                    onSelected: (enabled) => c.updateSettings((x) {
                      final next = List<String>.from(x.veyloBlocklists);
                      if (enabled) {
                        if (!next.contains(pack.id)) next.add(pack.id);
                      } else {
                        next.remove(pack.id);
                      }
                      x.veyloBlocklists = next;
                    }),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label: ', style: Ox.body(12, color: Ox.secondary)),
        Text(value, style: Ox.code(12, color: Ox.primary)),
      ],
    );
  }
}

/// Opens the Per-App Firewall modal for Veylo (global firewall triggers + Android installed app rules).
Future<void> showVeyloFirewallModal(BuildContext context, CoreController controller) async {
  await showOxDialog<void>(
    context: context,
    builder: (ctx) => _VeyloFirewallDialog(controller: controller),
  );
}

class _VeyloFirewallDialog extends StatefulWidget {
  const _VeyloFirewallDialog({required this.controller});

  final CoreController controller;

  @override
  State<_VeyloFirewallDialog> createState() => _VeyloFirewallDialogState();
}

class _VeyloFirewallDialogState extends State<_VeyloFirewallDialog> {
  List<VeyloAppInfo> _apps = const <VeyloAppInfo>[];
  bool _loading = true;
  String _query = '';
  bool _showSystem = false;

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  Future<void> _loadApps() async {
    final apps = await widget.controller.listInstalledApps();
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final q = _query.trim().toLowerCase();
    final filtered = _apps.where((a) {
      if (!_showSystem && a.isSystem) return false;
      if (q.isEmpty) return true;
      return a.label.toLowerCase().contains(q) || a.packageName.toLowerCase().contains(q);
    }).toList();

    return AlertDialog(
      title: const Text('Veylo Per-App Firewall'),
      content: SizedBox(
        width: 520,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilterChip(
                  selected: s.veyloBlockMetered,
                  label: const Text('Block on Metered'),
                  onSelected: (v) {
                    c.updateSettings((x) => x.veyloBlockMetered = v);
                    setState(() {});
                  },
                ),
                FilterChip(
                  selected: s.veyloBlockBackground,
                  label: const Text('Block Background'),
                  onSelected: (v) {
                    c.updateSettings((x) => x.veyloBlockBackground = v);
                    setState(() {});
                  },
                ),
                FilterChip(
                  selected: s.veyloBlockScreenOff,
                  label: const Text('Block Screen-Off'),
                  onSelected: (v) {
                    c.updateSettings((x) => x.veyloBlockScreenOff = v);
                    setState(() {});
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!c.backend.isAndroid)
              Expanded(
                child: Center(
                  child: Text(
                    'Per-app package selection runs natively on Android VpnService.\nOn Windows, Veylo enforces global domain/IP blocklists, encrypted DNS, and live connection monitoring.',
                    textAlign: TextAlign.center,
                    style: Ox.body(13, color: Ox.secondary),
                  ),
                ),
              )
            else ...[
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search installed apps…',
                        isDense: true,
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    selected: _showSystem,
                    label: const Text('System'),
                    onSelected: (v) => setState(() => _showSystem = v),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (_loading)
                const Expanded(child: Center(child: CircularProgressIndicator()))
              else if (filtered.isEmpty)
                Expanded(
                  child: Center(
                    child: Text('No matching apps found.', style: Ox.body(13, color: Ox.secondary)),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: Ox.hairline),
                    itemBuilder: (_, i) {
                      final app = filtered[i];
                      final bypassed = s.veyloBypassApps.contains(app.packageName);
                      final blocked = s.veyloBlockedApps.contains(app.packageName);
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(app.label.isEmpty ? app.packageName : app.label, style: Ox.body(13.5)),
                        subtitle: Text(app.packageName, style: Ox.code(11, color: Ox.secondary)),
                        trailing: Wrap(
                          spacing: 6,
                          children: [
                            ChoiceChip(
                              label: const Text('Bypass'),
                              selected: bypassed,
                              onSelected: (sel) {
                                c.updateSettings((x) {
                                  final b = List<String>.from(x.veyloBypassApps);
                                  final bl = List<String>.from(x.veyloBlockedApps);
                                  if (sel) {
                                    if (!b.contains(app.packageName)) b.add(app.packageName);
                                    bl.remove(app.packageName);
                                  } else {
                                    b.remove(app.packageName);
                                  }
                                  x.veyloBypassApps = b;
                                  x.veyloBlockedApps = bl;
                                });
                                setState(() {});
                              },
                            ),
                            ChoiceChip(
                              label: const Text('Block'),
                              selected: blocked,
                              onSelected: (sel) {
                                c.updateSettings((x) {
                                  final b = List<String>.from(x.veyloBypassApps);
                                  final bl = List<String>.from(x.veyloBlockedApps);
                                  if (sel) {
                                    if (!bl.contains(app.packageName)) bl.add(app.packageName);
                                    b.remove(app.packageName);
                                  } else {
                                    bl.remove(app.packageName);
                                  }
                                  x.veyloBypassApps = b;
                                  x.veyloBlockedApps = bl;
                                });
                                setState(() {});
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// Opens Veylo's Live Network Monitor modal with real-time stream & 1-click domain blocking.
Future<void> showVeyloMonitorModal(BuildContext context, CoreController controller) async {
  await showOxDialog<void>(
    context: context,
    builder: (ctx) => _VeyloMonitorDialog(controller: controller),
  );
}

class _VeyloMonitorDialog extends StatefulWidget {
  const _VeyloMonitorDialog({required this.controller});

  final CoreController controller;

  @override
  State<_VeyloMonitorDialog> createState() => _VeyloMonitorDialogState();
}

class _VeyloMonitorDialogState extends State<_VeyloMonitorDialog> {
  String _query = '';
  bool _blockedOnly = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c.veyloMonitor,
      builder: (context, _) {
        final mon = c.veyloMonitor;
        final denySet = c.settings.veyloCustomDenylist
            .split(RegExp(r'[\s,;]+'))
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet();
        final q = _query.trim().toLowerCase();
        final rows = mon.entries.where((e) {
          if (_blockedOnly && !e.blocked) return false;
          if (q.isEmpty) return true;
          return e.target.toLowerCase().contains(q) || e.protocol.toLowerCase().contains(q);
        }).toList();

        return AlertDialog(
          title: Row(
            children: [
              const Expanded(child: Text('Veylo Live Network Monitor')),
              Text(
                '${mon.allowedCount} ok · ${mon.blockedCount} blocked',
                style: Ox.code(11.5, color: Ox.secondary),
              ),
            ],
          ),
          content: SizedBox(
            width: 560,
            height: 440,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: const InputDecoration(
                          hintText: 'Filter domains or protocol…',
                          isDense: true,
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      selected: _blockedOnly,
                      label: const Text('Blocked only'),
                      onSelected: (v) => setState(() => _blockedOnly = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (rows.isEmpty)
                  Expanded(
                    child: Center(
                      child: Text(
                        'No live events yet. Connect with Veylo to watch real-time DNS and connection logs.',
                        textAlign: TextAlign.center,
                        style: Ox.body(13, color: Ox.secondary),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: Ox.hairline),
                      itemBuilder: (_, i) {
                        final item = rows[i];
                        final isDenied = denySet.contains(item.target.toLowerCase());
                        final ts =
                            '${item.timestamp.hour.toString().padLeft(2, '0')}:${item.timestamp.minute.toString().padLeft(2, '0')}:${item.timestamp.second.toString().padLeft(2, '0')}';
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            item.blocked ? Icons.block_rounded : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: item.blocked ? Ox.danger : Ox.ok,
                          ),
                          title: Text(item.target, style: Ox.code(12.5)),
                          subtitle: Text(
                            '$ts · ${item.protocol} · ${item.reason}',
                            style: Ox.body(11.5, color: Ox.secondary),
                          ),
                          trailing: TextButton(
                            onPressed: () async {
                              await c.toggleVeyloBlockDomain(item.target);
                              if (context.mounted) {
                                OxToast.show(
                                  context,
                                  isDenied
                                      ? 'Unblocked ${item.target} (reconnect to apply).'
                                      : 'Blocked ${item.target} (reconnect to apply).',
                                );
                              }
                            },
                            child: Text(isDenied ? 'Allow' : 'Block'),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: mon.entries.isEmpty ? null : mon.clear,
              child: const Text('Clear'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }
}
