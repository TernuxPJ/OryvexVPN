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

/// Opens the flat-matte Network Doctor & Service Reachability modal.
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
  int _tab = 0; // 0 = Diagnostics, 1 = Services, 2 = Stability
  bool _runningDiag = true;
  bool _runningServices = false;
  List<DoctorCheckItem> _checks = const <DoctorCheckItem>[];
  List<ServiceProbeResult> _services = const <ServiceProbeResult>[];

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

  Future<void> _runServices() async {
    if (!mounted || _runningServices) return;
    setState(() => _runningServices = true);
    final items = await NetworkDoctor.probeServices(widget.controller);
    if (!mounted) return;
    setState(() {
      _services = items;
      _runningServices = false;
    });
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
                      label: 'Service Check',
                      selected: _tab == 1,
                      onTap: () {
                        setState(() => _tab = 1);
                        if (_services.isEmpty && !_runningServices) unawaited(_runServices());
                      },
                    ),
                    const SizedBox(width: 8),
                    _TabChip(
                      label: 'Stability',
                      selected: _tab == 2,
                      onTap: () => setState(() => _tab = 2),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(
                  child: SingleChildScrollView(
                    child: switch (_tab) {
                      0 => _buildDiagnostics(),
                      1 => _buildServices(c),
                      _ => _buildStability(stats),
                    },
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_tab == 0)
                      FilledButton.icon(
                        onPressed: _runningDiag ? null : _runDiag,
                        icon: _runningDiag
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.refresh_rounded, size: 17),
                        label: Text(_runningDiag ? 'Checking…' : 'Run Check Again'),
                      )
                    else if (_tab == 1)
                      FilledButton.icon(
                        onPressed: _runningServices ? null : _runServices,
                        icon: _runningServices
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.speed_rounded, size: 17),
                        label: Text(_runningServices ? 'Testing…' : 'Test Services'),
                      )
                    else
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

  Widget _buildServices(CoreController c) {
    if (_runningServices && _services.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.2, color: Ox.blue)),
              const SizedBox(height: 12),
              Text(
                c.state == CoreState.connected
                    ? 'Probing Google, YouTube, Telegram, Discord through tunnel…'
                    : 'Probing services directly (connect VPN to test through tunnel)…',
                textAlign: TextAlign.center,
                style: Ox.body(13, color: Ox.secondary),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: Ox.field,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Ox.hairlineSoft),
          ),
          child: Text(
            c.state == CoreState.connected
                ? 'Testing via active tunnel (${c.routeLabel}).'
                : 'VPN is currently off — results reflect your direct ISP connection.',
            style: Ox.body(12.5, color: Ox.secondary),
          ),
        ),
        for (var i = 0; i < _services.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ServiceRow(result: _services[i]),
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
    final (IconData icon, Color color) = switch (item.status) {
      DoctorCheckStatus.ok => (Icons.check_circle_outline_rounded, Ox.success),
      DoctorCheckStatus.warn => (Icons.warning_amber_rounded, Ox.warn),
      DoctorCheckStatus.error => (Icons.error_outline_rounded, Ox.danger),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: item.status == DoctorCheckStatus.ok ? Ox.hairlineSoft : color.withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: Ox.body(13.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(item.detail, style: Ox.body(12, color: Ox.secondary, height: 1.4)),
              ],
            ),
          ),
          if (item.fixAction != DoctorFixAction.none && item.fixLabel != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onFix,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(item.fixLabel!, style: Ox.body(12, weight: FontWeight.w700, color: Ox.link)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({required this.result});

  final ServiceProbeResult result;

  @override
  Widget build(BuildContext context) {
    final color = result.reachable ? Ox.success : Ox.danger;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        children: [
          Icon(
            result.reachable ? Icons.check_circle_rounded : Icons.cancel_outlined,
            size: 17,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(result.name, style: Ox.body(13.5, weight: FontWeight.w600)),
                Text(result.host, style: Ox.code(11, color: Ox.tertiary)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              result.reachable ? '${result.latencyMs ?? 0} ms' : 'Blocked',
              style: Ox.code(11.5, weight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
