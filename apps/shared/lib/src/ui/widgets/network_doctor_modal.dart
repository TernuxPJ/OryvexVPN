import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/network_doctor.dart';
import '../../core/win_dns_backup.dart';
import '../../core/win_proxy.dart';
import '../theme.dart';
import 'motion.dart';
import 'ox_toast.dart';
import 'port_conflict_modal.dart';

/// Opens the flat-matte Network Doctor modal.
Future<void> showNetworkDoctorModal(BuildContext context, CoreController controller) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Network Doctor',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) => _NetworkDoctorDialog(controller: controller),
    transitionBuilder: (ctx, animation, _, child) {
      if (ctx.reduceMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _NetworkDoctorDialog extends StatefulWidget {
  const _NetworkDoctorDialog({required this.controller});

  final CoreController controller;

  @override
  State<_NetworkDoctorDialog> createState() => _NetworkDoctorDialogState();
}

class _NetworkDoctorDialogState extends State<_NetworkDoctorDialog> {
  int _tab = 0; // 0 = Diagnostics, 1 = Stability
  bool _runningDiag = true;
  bool _fixingAll = false;
  List<DoctorCheckItem> _checks = const <DoctorCheckItem>[];

  @override
  void initState() {
    super.initState();
    unawaited(_runDiag());
  }

  Future<void> _runDiag() async {
    if (!mounted) return;
    setState(() => _runningDiag = true);
    final items = await NetworkDoctor.runDiagnostics(widget.controller);
    if (!mounted) return;
    setState(() {
      _checks = items;
      _runningDiag = false;
    });
  }

  Future<void> _runAutoFixAll() async {
    if (!mounted || _fixingAll || _runningDiag) return;
    setState(() => _fixingAll = true);
    final report = await NetworkDoctor.autoFixAll(widget.controller, _checks);
    final refreshed = await NetworkDoctor.runDiagnostics(widget.controller);
    if (!mounted) return;
    setState(() {
      _checks = refreshed;
      _fixingAll = false;
    });
    final remaining = refreshed.where((c) => c.status != DoctorCheckStatus.ok).length;
    OxToast.show(
      context,
      remaining == 0 ? 'All issues resolved — system is healthy!' : report.summary,
      kind: remaining == 0 || report.fixed > 0 ? OxToastKind.info : OxToastKind.error,
    );
  }

  Future<void> _applyFix(DoctorCheckItem item) async {
    switch (item.fixAction) {
      case DoctorFixAction.none:
        return;
      case DoctorFixAction.restoreProxy:
        final ok = WinProxy.restore();
        if (mounted) {
          OxToast.show(
            context,
            ok ? 'Windows system proxy restored.' : 'Could not restore system proxy.',
            kind: ok ? OxToastKind.info : OxToastKind.error,
          );
        }
        await _runDiag();
      case DoctorFixAction.restoreDns:
        final ok = await WinDnsBackup.restore();
        if (mounted) {
          OxToast.show(
            context,
            ok ? 'Windows adapter DNS restored.' : 'Could not restore adapter DNS.',
            kind: ok ? OxToastKind.info : OxToastKind.error,
          );
        }
        await _runDiag();
      case DoctorFixAction.syncClock:
        if (!mounted) return;
        setState(() => _runningDiag = true);
        final ok = await NetworkDoctor.syncSystemClock();
        if (mounted) {
          OxToast.show(
            context,
            ok
                ? 'System clock verified & synchronized.'
                : 'Could not sync clock automatically. Enable "Set time automatically" in system settings.',
            kind: ok ? OxToastKind.info : OxToastKind.error,
          );
        }
        await _runDiag();
      case DoctorFixAction.fixInternet:
        if (!mounted) return;
        setState(() => _runningDiag = true);
        final ok = await NetworkDoctor.repairDirectNetwork();
        if (mounted) {
          OxToast.show(
            context,
            ok
                ? 'Network cache, proxy & DNS refreshed.'
                : 'Base internet still unreachable — check Wi-Fi or router.',
            kind: ok ? OxToastKind.info : OxToastKind.error,
          );
        }
        await _runDiag();
      case DoctorFixAction.fixPort:
        final p = item.conflictPort ?? widget.controller.settings.socksPort;
        if (!mounted) return;
        await showPortConflictModal(
          context,
          controller: widget.controller,
          port: p,
          address: '127.0.0.1:$p',
          rawError: item.detail,
        );
        if (mounted) await _runDiag();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final c = widget.controller;
    final stats = NetworkDoctor.summarizeProtocolStats(c.history);
    final issueCount = _checks.where((x) => x.status != DoctorCheckStatus.ok).length;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 520, maxHeight: size.height - 48),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Ox.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Ox.hairline),
              boxShadow: const <BoxShadow>[],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Ox.blueWash,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Ox.blue.withValues(alpha: 0.32)),
                      ),
                      child: Icon(Icons.health_and_safety_outlined, size: 21, color: Ox.link),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Network Doctor', style: Ox.headline(18.5, weight: FontWeight.w700)),
                          Text(
                            c.state == CoreState.connected
                                ? 'Tunnel active · ${c.routeLabel}'
                                : 'System & connection diagnostics',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(12.5, color: Ox.secondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, size: 19, color: Ox.secondary),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _TabChip(
                      label: 'Diagnostics',
                      selected: _tab == 0,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    const SizedBox(width: 8),
                    _TabChip(
                      label: 'Stability',
                      selected: _tab == 1,
                      onTap: () => setState(() => _tab = 1),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: _tab == 0 ? _buildDiagnostics() : _buildStability(stats),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_tab == 0) ...[
                      if (issueCount > 0) ...[
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Ox.warn,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: (_runningDiag || _fixingAll) ? null : _runAutoFixAll,
                          icon: _fixingAll
                              ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                )
                              : const Icon(Icons.auto_fix_high_rounded, size: 17),
                          label: Text(_fixingAll ? 'Repairing…' : 'Diagnose & Fix ($issueCount)'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      FilledButton.icon(
                        onPressed: (_runningDiag || _fixingAll) ? null : _runDiag,
                        icon: _runningDiag
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.refresh_rounded, size: 17),
                        label: Text(_runningDiag ? 'Checking…' : 'Run Check Again'),
                      ),
                    ] else
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Done'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDiagnostics() {
    if (_runningDiag && _checks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2, color: Ox.blue)),
              const SizedBox(height: 12),
              Text('Running 6-point system check…', style: Ox.body(13.5, color: Ox.secondary)),
            ],
          ),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < _checks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _DoctorRow(item: _checks[i], onFix: () => unawaited(_applyFix(_checks[i]))),
        ],
      ],
    );
  }

  Widget _buildStability(List<ProtocolStabilityStat> stats) {
    if (stats.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Ox.field,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Ox.hairlineSoft),
        ),
        child: Text(
          'No completed sessions recorded yet. Connect and use OryvexVPN to see per-protocol stability and data metrics here.',
          style: Ox.body(13, color: Ox.secondary, height: 1.45),
        ),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < stats.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: Ox.field,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: Ox.hairlineSoft),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(stats[i].route, style: Ox.body(14, weight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(
                        '${stats[i].sessions} sessions · ${CoreController.formatBytes(stats[i].totalBytes)} · ${stats[i].dropped} dropped',
                        style: Ox.body(12, color: Ox.secondary),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (stats[i].stabilityPercent >= 80 ? Ox.success : Ox.warn).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${stats[i].stabilityPercent}% stable',
                    style: Ox.code(
                      11.5,
                      weight: FontWeight.w700,
                      color: stats[i].stabilityPercent >= 80 ? Ox.success : Ox.warn,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Ox.blueCta : Ox.field,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? Ox.blueCta : Ox.hairline),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Ox.body(12.5, weight: FontWeight.w600, color: selected ? Colors.white : Ox.secondary),
          ),
        ),
      ),
    );
  }
}

class _DoctorRow extends StatelessWidget {
  const _DoctorRow({required this.item, required this.onFix});

  final DoctorCheckItem item;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (item.status) {
      DoctorCheckStatus.ok => (Ox.success, Icons.check_circle_outline_rounded),
      DoctorCheckStatus.warn => (Ox.warn, Icons.warning_amber_rounded),
      DoctorCheckStatus.error => (Ox.danger, Icons.error_outline_rounded),
    };

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: item.status == DoctorCheckStatus.ok ? Ox.hairlineSoft : color.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: Ox.body(13.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(item.detail, style: Ox.body(12.2, color: Ox.secondary, height: 1.38)),
              ],
            ),
          ),
          if (item.fixAction != DoctorFixAction.none && item.fixLabel != null) ...[
            const SizedBox(width: 8),
            TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onFix,
              child: Text(item.fixLabel!, style: Ox.body(12, weight: FontWeight.w600, color: Ox.link)),
            ),
          ],
        ],
      ),
    );
  }
}
