import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/port_conflict.dart';
import '../theme.dart';
import 'motion.dart';

/// Shows a custom modal when a local port (e.g. 127.0.0.1:1819) is already in use,
/// inspecting which process occupies the port and letting the user close it or switch ports.
Future<void> showPortConflictModal(
  BuildContext context, {
  required CoreController controller,
  required int port,
  required String address,
  required String rawError,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Port $port conflict',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) => _PortConflictDialog(
      controller: controller,
      port: port,
      address: address,
      rawError: rawError,
    ),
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

class _PortConflictDialog extends StatefulWidget {
  const _PortConflictDialog({
    required this.controller,
    required this.port,
    required this.address,
    required this.rawError,
  });

  final CoreController controller;
  final int port;
  final String address;
  final String rawError;

  @override
  State<_PortConflictDialog> createState() => _PortConflictDialogState();
}

class _PortConflictDialogState extends State<_PortConflictDialog> {
  PortConflictInfo? _info;
  bool _loading = true;
  bool _working = false;
  int? _closingPid;
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_scan());
  }

  Future<void> _scan() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _feedback = null;
      _feedbackIsError = false;
    });
    final info = await PortConflictInspector.inspect(
      port: widget.port,
      address: widget.address,
      rawError: widget.rawError,
    );
    if (!mounted) return;
    setState(() {
      _info = info;
      _loading = false;
    });
  }

  Future<void> _closeAndRetry(PortOccupant occupant) async {
    if (_working) return;
    setState(() {
      _working = true;
      _closingPid = occupant.pid;
      _feedback = null;
      _feedbackIsError = false;
    });

    final result = await PortConflictInspector.terminateOccupant(occupant);
    if (!mounted) return;

    if (result.success) {
      widget.controller.dismissError();
      Navigator.of(context).pop();
      unawaited(widget.controller.start());
      return;
    }

    // Re-scan so the user sees the latest port state alongside the error message.
    final refreshed = await PortConflictInspector.inspect(
      port: widget.port,
      address: widget.address,
      rawError: widget.rawError,
    );
    if (!mounted) return;
    setState(() {
      _info = refreshed;
      _working = false;
      _closingPid = null;
      _feedback = result.message;
      _feedbackIsError = true;
    });
  }

  Future<void> _switchToFreePortAndRetry() async {
    if (_working) return;
    setState(() {
      _working = true;
      _feedback = null;
      _feedbackIsError = false;
    });

    // Always kill conflicting port occupants and any leftover engine processes first.
    try {
      await widget.controller.stop().timeout(const Duration(seconds: 3));
    } catch (_) {}
    await PortConflictInspector.killAllConflicts(
      port: widget.port,
      occupants: _info?.occupants ?? const <PortOccupant>[],
    );
    if (!mounted) return;

    final s = widget.controller.settings;
    final avoid = <int>{s.socksPort, s.httpPort, s.torPort, widget.port};
    final freePort = await PortConflictInspector.findAvailablePort(
      startingFrom: widget.port,
      avoid: avoid,
      shareLan: s.shareLan,
    );
    if (!mounted) return;

    if (freePort == null) {
      setState(() {
        _working = false;
        _feedback = 'Could not find a free local port nearby. Change the port manually in Settings.';
        _feedbackIsError = true;
      });
      return;
    }

    await widget.controller.updateSettings((cfg) {
      if (widget.port == cfg.httpPort && widget.port != cfg.socksPort) {
        cfg.httpPort = freePort;
      } else if (widget.port == cfg.torPort && widget.port != cfg.socksPort) {
        cfg.torPort = freePort;
      } else {
        cfg.socksPort = freePort;
      }
    });
    if (!mounted) return;
    widget.controller.dismissError();
    Navigator.of(context).pop();
    unawaited(widget.controller.start());
  }

  Future<void> _retryNow() async {
    if (_working) return;
    setState(() {
      _working = true;
      _feedback = null;
      _feedbackIsError = false;
    });
    try {
      await widget.controller.stop().timeout(const Duration(seconds: 3));
    } catch (_) {}
    await PortConflictInspector.killAllConflicts(
      port: widget.port,
      occupants: _info?.occupants ?? const <PortOccupant>[],
    );
    if (!mounted) return;
    widget.controller.dismissError();
    Navigator.of(context).pop();
    unawaited(widget.controller.start());
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final size = MediaQuery.sizeOf(context);
    PortOccupant? primaryKillable;
    if (info != null) {
      for (final o in info.occupants) {
        if (o.canTerminate) {
          primaryKillable = o;
          break;
        }
      }
    }
    final hasAnyOccupant = info != null && info.hasOccupants;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 468,
            maxHeight: size.height - 48,
          ),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Ox.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Ox.danger.withValues(alpha: 0.42), width: 1.2),
              boxShadow: const <BoxShadow>[],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Ox.danger.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Ox.danger.withValues(alpha: 0.36)),
                        ),
                        child: const Icon(Icons.lan_outlined, size: 21, color: Ox.danger),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Port ${widget.port} Is Already In Use',
                              style: Ox.headline(18, weight: FontWeight.w700),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.address,
                              style: Ox.code(11.5, weight: FontWeight.w600, color: Ox.danger),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh port check',
                        visualDensity: VisualDensity.compact,
                        onPressed: (_loading || _working) ? null : _scan,
                        icon: Icon(Icons.refresh_rounded, size: 19, color: Ox.secondary),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: _working ? null : () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded, size: 19, color: Ox.secondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'OryvexVPN could not start the engine because another process is listening on ${widget.address}.',
                    style: Ox.body(13.5, color: Ox.secondary, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  if (_loading)
                    _StatusBox(
                      child: Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Ox.blue),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Checking which application is using port ${widget.port}…',
                              style: Ox.body(13, color: Ox.secondary),
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (hasAnyOccupant)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < info.occupants.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          _OccupantCard(
                            occupant: info.occupants[i],
                            closing: _closingPid == info.occupants[i].pid,
                            showIndividualClose: info.occupants.length > 1 && info.occupants[i].canTerminate,
                            onClose: _working ? null : () => unawaited(_closeAndRetry(info.occupants[i])),
                          ),
                        ],
                      ],
                    )
                  else if (info?.isWindowsExcludedPort == true)
                    _StatusBox(
                      borderColor: Ox.warn.withValues(alpha: 0.40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.shield_outlined, size: 16, color: Ox.warn),
                              const SizedBox(width: 8),
                              Text(
                                'Reserved by Windows (Hyper-V / WSL)',
                                style: Ox.body(13, weight: FontWeight.w600, color: Ox.warn),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'No user application is holding port ${widget.port}. Windows has reserved this port range dynamically. Switch to a free port to connect immediately.',
                            style: Ox.body(12.5, color: Ox.secondary, height: 1.45),
                          ),
                        ],
                      ),
                    )
                  else
                    _StatusBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            info?.lookupError ?? 'No active process is currently listening on port ${widget.port}.',
                            style: Ox.body(13, weight: FontWeight.w600, color: Ox.text),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'The previous process may have just exited, or it may be running under another account. You can retry now or switch to a free port.',
                            style: Ox.body(12.5, color: Ox.secondary, height: 1.45),
                          ),
                        ],
                      ),
                    ),
                  if (_feedback != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: (_feedbackIsError ? Ox.danger : Ox.success).withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: (_feedbackIsError ? Ox.danger : Ox.success).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        _feedback!,
                        style: Ox.body(
                          12.5,
                          color: _feedbackIsError ? Ox.danger : Ox.success,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _ModalButton(
                          label: 'Cancel',
                          onTap: _working ? null : () => Navigator.of(context).pop(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ModalButton(
                          label: 'Use Free Port',
                          onTap: (_loading || _working) ? null : () => unawaited(_switchToFreePortAndRetry()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (primaryKillable != null)
                    SizedBox(
                      width: double.infinity,
                      child: _ModalButton(
                        label: _working && _closingPid == primaryKillable.pid
                            ? 'Closing ${primaryKillable.processName}…'
                            : 'Close ${primaryKillable.processName} & Retry',
                        primary: true,
                        danger: true,
                        busy: _working && _closingPid == primaryKillable.pid,
                        onTap: (_loading || _working) ? null : () => unawaited(_closeAndRetry(primaryKillable!)),
                      ),
                    )
                  else
                    SizedBox(
                      width: double.infinity,
                      child: _ModalButton(
                        label: 'Retry Connection',
                        primary: true,
                        onTap: (_loading || _working) ? null : () => unawaited(_retryNow()),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBox extends StatelessWidget {
  const _StatusBox({required this.child, this.borderColor});

  final Widget child;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: borderColor ?? Ox.hairline),
      ),
      child: child,
    );
  }
}

class _OccupantCard extends StatelessWidget {
  const _OccupantCard({
    required this.occupant,
    required this.closing,
    required this.showIndividualClose,
    this.onClose,
  });

  final PortOccupant occupant;
  final bool closing;
  final bool showIndividualClose;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final (String badgeText, Color badgeColor, Color badgeBg) = occupant.isSystemProcess
        ? ('System Process', Ox.warn, Ox.warn.withValues(alpha: 0.14))
        : occupant.isOryvexRelated
            ? ('Oryvex Process', Ox.link, Ox.blueWash)
            : ('External App', Ox.secondary, Ox.tileHi);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Ox.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  occupant.processName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(14.5, weight: FontWeight.w700, color: Ox.text),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: badgeColor.withValues(alpha: 0.32)),
                ),
                child: Text(
                  badgeText,
                  style: Ox.body(11, weight: FontWeight.w600, color: badgeColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _MetaPill(label: 'PID ${occupant.pid}'),
              _MetaPill(label: occupant.localAddress),
            ],
          ),
          if (occupant.executablePath != null && occupant.executablePath!.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              occupant.executablePath!,
              style: Ox.code(11.5, color: Ox.tertiary, height: 1.35),
            ),
          ],
          if (occupant.isSystemProcess) ...[
            const SizedBox(height: 8),
            Text(
              'Closing a system process is blocked for stability. Use "Use Free Port" instead.',
              style: Ox.body(12, color: Ox.warn, height: 1.4),
            ),
          ] else if (occupant.isOryvexRelated) ...[
            const SizedBox(height: 8),
            Text(
              'This looks like a leftover background engine from an earlier session. Closing it is safe.',
              style: Ox.body(12, color: Ox.secondary, height: 1.4),
            ),
          ],
          if (showIndividualClose) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onClose,
                style: TextButton.styleFrom(
                  foregroundColor: Ox.danger,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  closing ? 'Closing…' : 'Close this process',
                  style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.danger),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Ox.tile,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Text(
        label,
        style: Ox.code(11.5, weight: FontWeight.w600, color: Ox.secondary),
      ),
    );
  }
}

class _ModalButton extends StatelessWidget {
  const _ModalButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.danger = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    final bg = primary
        ? (danger ? Ox.danger : Ox.blueCta)
        : Ox.field;
    final border = primary
        ? (danger ? Ox.danger : Ox.blueCta)
        : Ox.hairline;
    final fg = primary ? Colors.white : Ox.text;

    return Opacity(
      opacity: disabled ? 0.55 : 1.0,
      child: Pressable(
        onTap: onTap,
        semanticLabel: label,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Ox.body(13.5, weight: FontWeight.w600, color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
