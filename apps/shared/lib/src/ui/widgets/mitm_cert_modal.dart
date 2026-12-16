import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/mitm_engine.dart';
import '../theme.dart';
import 'ox_toast.dart';

/// Shows the custom MITM Root CA auto-check & step-by-step installation guide modal.
Future<void> showMitmCertModal(
  BuildContext context, {
  MitmCertStatus? initialStatus,
  VoidCallback? onStatusChanged,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'MITM Root CA Setup',
    barrierColor: const Color(0xCC060910),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) => _MitmCertModal(
      initialStatus: initialStatus,
      onStatusChanged: onStatusChanged,
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _MitmCertModal extends StatefulWidget {
  const _MitmCertModal({
    this.initialStatus,
    this.onStatusChanged,
  });

  final MitmCertStatus? initialStatus;
  final VoidCallback? onStatusChanged;

  @override
  State<_MitmCertModal> createState() => _MitmCertModalState();
}

class _MitmCertModalState extends State<_MitmCertModal> {
  MitmCertStatus? _status;
  bool _checking = false;
  bool _installing = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _recheck();
  }

  Future<void> _recheck() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final dir = await MitmCertService.resolveDefaultDataDir();
      await MitmCertService.ensureCaReady(dataDir: dir);
      final st = await MitmCertService.inspect(dataDir: dir);
      if (!mounted) return;
      setState(() => _status = st);
      widget.onStatusChanged?.call();
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _installAuto() async {
    if (_installing) return;
    setState(() => _installing = true);
    try {
      final dir = await MitmCertService.resolveDefaultDataDir();
      final err = Platform.isWindows
          ? await MitmCertService.installWindowsCa(dataDir: dir)
          : await MitmCertService.installAndroidCa(dataDir: dir);
      await _recheck();
      if (!mounted) return;
      if (err == null) {
        OxToast.show(
          context,
          Platform.isWindows
              ? 'MITM Root CA installed in Windows Trusted Root Store'
              : 'Android CA installer opened — confirm to trust OryvexVPN CA',
          kind: OxToastKind.success,
        );
      } else {
        OxToast.show(context, err, kind: OxToastKind.warn);
      }
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  Future<void> _exportCert() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final dir = await MitmCertService.resolveDefaultDataDir();
      final exported = await MitmCertService.exportCertificate(dataDir: dir);
      if (!mounted) return;
      if (exported != null) {
        await Clipboard.setData(ClipboardData(text: exported));
        if (!mounted) return;
        OxToast.show(
          context,
          'Certificate exported & path copied: $exported',
          kind: OxToastKind.success,
        );
      } else {
        OxToast.show(
          context,
          'Could not export CA certificate file',
          kind: OxToastKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    final trusted = st?.readyForPlatform ?? false;
    final isWin = Platform.isWindows;
    final certPath = st?.certPath ?? '';

    final steps = isWin
        ? const <String>[
            'Tap "Install Windows CA" below — Windows will prompt UAC and add the OryvexVPN Root CA directly into Trusted Root Certification Authorities.',
            'Manual fallback: Export the .crt file, double-click it, choose "Install Certificate" -> "Local Machine" -> "Place all certificates in the following store" -> "Trusted Root Certification Authorities".',
            'Firefox users: open about:config and set security.enterprise_roots.enabled = true (or import the exported .crt under Privacy & Security -> Certificates).',
          ]
        : const <String>[
            'Tap "Open Android CA Installer" below, or tap "Export .crt" to save the certificate file to storage.',
            'If Android does not open the installer automatically, go to Settings -> Security -> Encryption & credentials -> Install a certificate -> CA certificate -> Install anyway.',
            'Select the exported OryvexVPN MITM CA certificate (.crt) and confirm with your screen lock.',
          ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Material(
          color: Colors.transparent,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Ox.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Ox.border),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: (trusted ? Ox.success : Ox.warn)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (trusted ? Ox.success : Ox.warn)
                                .withValues(alpha: 0.4),
                          ),
                        ),
                        child: Icon(
                          trusted
                              ? Icons.verified_user_rounded
                              : Icons.gpp_maybe_rounded,
                          size: 19,
                          color: trusted ? Ox.success : Ox.warn,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MITM Root CA Certificate',
                              style: Ox.body(15,
                                  color: Ox.text, weight: FontWeight.w700),
                            ),
                            Text(
                              trusted
                                  ? 'Certificate is ready and verified for HTTPS'
                                  : 'Install this local Root CA once to avoid HTTPS browser warnings',
                              style: Ox.body(11.5, color: Ox.secondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded,
                            size: 18, color: Ox.secondary),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Live auto-check status box
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Ox.field,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Ox.hairlineSoft),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (_checking)
                              SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                    strokeWidth: 1.8, color: Ox.accentHi),
                              )
                            else
                              Icon(
                                trusted
                                    ? Icons.check_circle_rounded
                                    : Icons.info_outline_rounded,
                                size: 15,
                                color: trusted ? Ox.success : Ox.warn,
                              ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _checking
                                    ? 'Checking system certificate store…'
                                    : (st?.summary ??
                                        'Local Root CA not checked yet'),
                                style: Ox.body(12,
                                    color: Ox.text, weight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        if (certPath.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  certPath,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Ox.code(10.5, color: Ox.secondary),
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: certPath));
                                  if (!context.mounted) return;
                                  OxToast.show(context, 'CA path copied',
                                      kind: OxToastKind.info);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(Icons.copy_rounded,
                                      size: 14, color: Ox.accentHi),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  Text(
                    isWin ? 'How to install on Windows' : 'How to install on Android',
                    style: Ox.body(12.5, color: Ox.text, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < steps.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Ox.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: Ox.body(11,
                                  color: Ox.accentHi, weight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              steps[i],
                              style: Ox.body(12, color: Ox.secondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),

                  // Action buttons
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _installing ? null : _installAuto,
                        style: FilledButton.styleFrom(
                          backgroundColor: Ox.accent,
                          foregroundColor: Ox.text,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: _installing
                            ? SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 1.8, color: Ox.text),
                              )
                            : Icon(
                                isWin
                                    ? Icons.install_desktop_rounded
                                    : Icons.security_rounded,
                                size: 16,
                              ),
                        label: Text(
                          isWin
                              ? (trusted
                                  ? 'Re-install Windows CA'
                                  : 'Install Windows CA')
                              : 'Open Android CA Installer',
                          style: Ox.body(12,
                              color: Ox.text, weight: FontWeight.w600),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _exporting ? null : _exportCert,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Ox.text,
                          side: BorderSide(color: Ox.border),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.download_rounded, size: 15),
                        label: Text(
                          'Export .crt',
                          style: Ox.body(12,
                              color: Ox.text, weight: FontWeight.w600),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _checking ? null : _recheck,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Ox.accentHi,
                          side: BorderSide(color: Ox.border),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 15),
                        label: Text(
                          'Re-check',
                          style: Ox.body(12,
                              color: Ox.accentHi, weight: FontWeight.w600),
                        ),
                      ),
                    ],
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
