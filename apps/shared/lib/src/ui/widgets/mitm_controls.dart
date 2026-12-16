import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../../core/mitm_engine.dart';
import '../theme.dart';
import 'mitm_cert_modal.dart';
import 'ox_toast.dart';

/// Home screen control card for the MITM Domain Fronting connection.
class MitmHomeCard extends StatefulWidget {
  const MitmHomeCard({super.key, required this.controller});

  final CoreController controller;

  @override
  State<MitmHomeCard> createState() => _MitmHomeCardState();
}

class _MitmHomeCardState extends State<MitmHomeCard> {
  static bool _autoPromptedCertThisSession = false;
  MitmCertStatus? _certStatus;
  bool _busyCert = false;
  bool _scanningIps = false;
  bool _syncing = false;
  List<MitmIpProbeResult> _ipResults = const <MitmIpProbeResult>[];

  @override
  void initState() {
    super.initState();
    _refreshStatus(allowAutoPrompt: true);
  }

  Future<String> _resolveDataDir() => MitmCertService.resolveDefaultDataDir();

  Future<void> _refreshStatus({bool allowAutoPrompt = false}) async {
    final dir = await _resolveDataDir();
    await MitmCertService.ensureCaReady(dataDir: dir);
    final st = await MitmCertService.inspect(dataDir: dir);
    if (!mounted) return;
    setState(() => _certStatus = st);
    if (allowAutoPrompt && !st.readyForPlatform && !_autoPromptedCertThisSession) {
      _autoPromptedCertThisSession = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showMitmCertModal(
          context,
          initialStatus: st,
          onStatusChanged: () => _refreshStatus(allowAutoPrompt: false),
        );
      });
    }
  }

  Future<void> _installCert() async {
    if (_busyCert) return;
    setState(() => _busyCert = true);
    try {
      final dir = await _resolveDataDir();
      final err = Platform.isWindows
          ? await MitmCertService.installWindowsCa(dataDir: dir)
          : await MitmCertService.installAndroidCa(dataDir: dir);
      await _refreshStatus();
      if (!mounted) return;
      if (err == null) {
        OxToast.show(
          context,
          Platform.isWindows
              ? 'MITM Root CA installed in Windows Trusted Root Store'
              : 'Android CA installer opened — confirm to trust OryvexVPN MITM CA',
          kind: OxToastKind.success,
        );
      } else {
        OxToast.show(context, err, kind: OxToastKind.warn);
      }
    } finally {
      if (mounted) setState(() => _busyCert = false);
    }
  }

  Future<void> _exportCert() async {
    if (_busyCert) return;
    setState(() => _busyCert = true);
    try {
      final dir = await _resolveDataDir();
      final exported = await MitmCertService.exportCertificate(dataDir: dir);
      await _refreshStatus();
      if (!mounted) return;
      if (exported != null) {
        await Clipboard.setData(ClipboardData(text: exported));
        if (!mounted) return;
        OxToast.show(
          context,
          'Exported CA to $exported',
          kind: OxToastKind.success,
        );
      } else {
        OxToast.show(
          context,
          'Could not export CA certificate',
          kind: OxToastKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busyCert = false);
    }
  }

  Future<void> _scanIps() async {
    if (_scanningIps) return;
    setState(() => _scanningIps = true);
    try {
      final results = await MitmEngine.scanGoogleIpPool();
      if (!mounted) return;
      setState(() => _ipResults = results);
      final best = results.where((r) => r.ok).firstOrNull;
      if (best != null) {
        widget.controller.updateSettings((x) => x.mitmGoogleIp = best.host);
        OxToast.show(
          context,
          'Fastest Google IP: ${best.host} (${best.rttMs} ms)',
          kind: OxToastKind.success,
        );
      } else {
        OxToast.show(
          context,
          'No clean Google IP answered TLS 443 right now',
          kind: OxToastKind.warn,
        );
      }
    } finally {
      if (mounted) setState(() => _scanningIps = false);
    }
  }

  Future<void> _syncMirror() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final dir = await _resolveDataDir();
      final info = await MitmEngine.syncMirrorConfig(cacheDir: dir, force: true);
      if (!mounted) return;
      OxToast.show(
        context,
        'Synced MITM mirror: ${info.googleIpCount} Google IPs · ${info.dohCount} DoH servers',
        kind: OxToastKind.success,
      );
      setState(() {});
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final doh = MitmEngine.resolveDohServer(s.mitmDohUrl);
    final certOk = _certStatus?.readyForPlatform ?? false;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.surfaceTop,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Ox.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.shield_rounded, size: 17, color: Ox.accentHi),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MITM Domain Fronting',
                      style: Ox.body(13.5, color: Ox.text, weight: FontWeight.w700),
                    ),
                    Text(
                      'Local TLS-repack engine · Xray v26 · ${MitmEngine.googleIps.length} Google IPs',
                      style: Ox.body(11, color: Ox.secondary),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _syncing ? null : _syncMirror,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: Ox.field,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Ox.hairlineSoft),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_syncing)
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.6, color: Ox.accentHi),
                        )
                      else
                        Icon(Icons.sync_rounded, size: 13, color: Ox.accentHi),
                      const SizedBox(width: 5),
                      Text(
                        'Sync Mirror',
                        style: Ox.body(11, color: Ox.text, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Certificate status banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: certOk
                  ? Ox.success.withValues(alpha: 0.10)
                  : Ox.warn.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: certOk
                    ? Ox.success.withValues(alpha: 0.35)
                    : Ox.warn.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      certOk ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                      size: 15,
                      color: certOk ? Ox.success : Ox.warn,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        _certStatus?.summary ?? 'Checking MITM Root CA certificate…',
                        style: Ox.body(11.5, color: Ox.text, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MiniActionChip(
                      icon: Platform.isWindows ? Icons.install_desktop_rounded : Icons.security_rounded,
                      label: Platform.isWindows
                          ? (certOk ? 'Re-verify Windows CA' : 'Install Windows CA')
                          : 'Install Android CA',
                      busy: _busyCert,
                      accent: !certOk,
                      onTap: _installCert,
                    ),
                    _MiniActionChip(
                      icon: Icons.help_outline_rounded,
                      label: 'How to install CA',
                      busy: false,
                      accent: false,
                      onTap: () => showMitmCertModal(
                        context,
                        initialStatus: _certStatus,
                        onStatusChanged: () => _refreshStatus(allowAutoPrompt: false),
                      ),
                    ),
                    _MiniActionChip(
                      icon: Icons.download_rounded,
                      label: 'Export .crt',
                      busy: false,
                      accent: false,
                      onTap: _exportCert,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // DoH Server selector
          Text('DoH Server', style: Ox.body(11.5, color: Ox.secondary, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final srv in MitmEngine.dohServers.take(6))
                _SelectablePill(
                  label: srv.name,
                  selected: doh.url == srv.url,
                  onTap: () => c.updateSettings((x) => x.mitmDohUrl = srv.url),
                ),
            ],
          ),

          const SizedBox(height: 12),

          // Google Clean IP selector + scanner
          Row(
            children: [
              Expanded(
                child: Text(
                  'Clean Google IP (${s.mitmGoogleIp.isEmpty ? 'Auto' : s.mitmGoogleIp})',
                  style: Ox.body(11.5, color: Ox.secondary, weight: FontWeight.w600),
                ),
              ),
              _MiniActionChip(
                icon: Icons.radar_rounded,
                label: _scanningIps ? 'Scanning…' : 'Scan Fastest IP',
                busy: _scanningIps,
                accent: true,
                onTap: _scanIps,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _SelectablePill(
                label: 'Auto',
                selected: s.mitmGoogleIp.trim().isEmpty || s.mitmGoogleIp.trim().toLowerCase() == 'auto',
                onTap: () => c.updateSettings((x) => x.mitmGoogleIp = ''),
              ),
              for (final ip in MitmEngine.googleIps.take(6))
                _SelectablePill(
                  label: _labelForIp(ip),
                  selected: s.mitmGoogleIp.trim() == ip,
                  onTap: () => c.updateSettings((x) => x.mitmGoogleIp = ip),
                ),
            ],
          ),

          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TogglePill(
                  label: 'Ad-Block',
                  value: s.mitmAdBlock,
                  onChanged: (v) => c.updateSettings((x) => x.mitmAdBlock = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TogglePill(
                  label: 'TLS Fragment',
                  value: s.mitmFragmentEnabled,
                  onChanged: (v) => c.updateSettings((x) => x.mitmFragmentEnabled = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _labelForIp(String ip) {
    final hit = _ipResults.where((r) => r.host == ip && r.ok).firstOrNull;
    if (hit != null) return '$ip · ${hit.rttMs}ms';
    return ip;
  }
}

/// Full Settings panel widget for the MITM category in `settings_page.dart`.
class MitmCertManagerPanel extends StatefulWidget {
  const MitmCertManagerPanel({super.key, required this.controller});

  final CoreController controller;

  @override
  State<MitmCertManagerPanel> createState() => _MitmCertManagerPanelState();
}

class _MitmCertManagerPanelState extends State<MitmCertManagerPanel> {
  MitmCertStatus? _status;
  bool _busy = false;
  List<MitmIpProbeResult> _probes = const <MitmIpProbeResult>[];
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<String> _dir() => MitmCertService.resolveDefaultDataDir();

  Future<void> _load() async {
    final st = await MitmCertService.inspect(dataDir: await _dir());
    if (mounted) setState(() => _status = st);
  }

  Future<void> _runCertAction(Future<String?> Function(String dir) action, String okMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final dir = await _dir();
      final err = await action(dir);
      await _load();
      if (!mounted) return;
      if (err == null) {
        OxToast.show(context, okMsg, kind: OxToastKind.success);
      } else {
        OxToast.show(context, err, kind: OxToastKind.warn);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    final ok = st?.readyForPlatform ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                size: 16,
                color: ok ? Ox.success : Ox.warn,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  st?.summary ?? 'Checking MITM Root CA certificate…',
                  style: Ox.body(12.5, color: Ox.text, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            Platform.isWindows
                ? 'Windows requires the OryvexVPN MITM Root CA in Current User → Trusted Root Certification Authorities so browsers trust locally repacked HTTPS.'
                : 'Android requires installing OryvexVPN-MITM-CA.crt as a User CA certificate (Settings → Security → Encryption & credentials → Install a certificate → CA certificate).',
            style: Ox.body(11.5, color: Ox.secondary),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MiniActionChip(
                icon: Icons.verified_user_outlined,
                label: Platform.isWindows ? 'Install / Trust Windows CA' : 'Install Android CA',
                busy: _busy,
                accent: !ok,
                onTap: () => _runCertAction(
                  (d) => Platform.isWindows
                      ? MitmCertService.installWindowsCa(dataDir: d)
                      : MitmCertService.installAndroidCa(dataDir: d),
                  Platform.isWindows
                      ? 'MITM Root CA installed in Windows Trusted Root Store'
                      : 'Android CA installer launched',
                ),
              ),
              _MiniActionChip(
                icon: Icons.autorenew_rounded,
                label: 'Regenerate 10-Year CA',
                busy: false,
                accent: false,
                onTap: () => _runCertAction(
                  (d) async {
                    final err = await MitmCertService.generateCa(dataDir: d, forceRegenerate: true);
                    if (err != null) return err;
                    if (Platform.isWindows) {
                      return MitmCertService.installWindowsCa(dataDir: d);
                    }
                    return null;
                  },
                  'Generated fresh 10-year MITM Root CA',
                ),
              ),
              _MiniActionChip(
                icon: Icons.download_rounded,
                label: 'Export .crt',
                busy: false,
                accent: false,
                onTap: () async {
                  final dir = await _dir();
                  final path = await MitmCertService.exportCertificate(dataDir: dir);
                  if (!context.mounted) return;
                  if (path != null) {
                    await Clipboard.setData(ClipboardData(text: path));
                    if (!context.mounted) return;
                    OxToast.show(context, 'Exported CA to $path', kind: OxToastKind.success);
                  }
                },
              ),
              _MiniActionChip(
                icon: Icons.delete_outline_rounded,
                label: Platform.isWindows ? 'Remove Windows CA' : 'Delete Local CA',
                busy: false,
                accent: false,
                onTap: () => _runCertAction(
                  (d) => MitmCertService.uninstallWindowsCa(dataDir: d),
                  'Removed MITM Root CA',
                ),
              ),
              _MiniActionChip(
                icon: Icons.radar_rounded,
                label: _scanning ? 'Testing Pool…' : 'Test All Google IPs',
                busy: _scanning,
                accent: false,
                onTap: () async {
                  if (_scanning) return;
                  setState(() => _scanning = true);
                  try {
                    final res = await MitmEngine.scanGoogleIpPool();
                    if (mounted) setState(() => _probes = res);
                  } finally {
                    if (mounted) setState(() => _scanning = false);
                  }
                },
              ),
            ],
          ),
          if (_probes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in _probes.take(12))
                  _SelectablePill(
                    label: p.ok ? '${p.host} · ${p.rttMs}ms' : '${p.host} · fail',
                    selected: widget.controller.settings.mitmGoogleIp.trim() == p.host,
                    onTap: () {
                      if (p.ok) {
                        widget.controller.updateSettings((x) => x.mitmGoogleIp = p.host);
                      }
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniActionChip extends StatelessWidget {
  const _MiniActionChip({
    required this.icon,
    required this.label,
    required this.busy,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool busy;
  final bool accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: busy ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: accent ? Ox.accent.withValues(alpha: 0.18) : Ox.field,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: accent ? Ox.accent : Ox.hairlineSoft),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.6, color: Ox.accentHi),
              )
            else
              Icon(icon, size: 13, color: accent ? Ox.accentHi : Ox.secondary),
            const SizedBox(width: 5),
            Text(label, style: Ox.body(11.5, color: Ox.text, weight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _SelectablePill extends StatelessWidget {
  const _SelectablePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? Ox.accent.withValues(alpha: 0.20) : Ox.field,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? Ox.accent : Ox.hairlineSoft),
        ),
        child: Text(
          label,
          style: Ox.code(11, color: selected ? Ox.accentHi : Ox.text),
        ),
      ),
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () => onChanged(!value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: value ? Ox.accent.withValues(alpha: 0.16) : Ox.field,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: value ? Ox.accent : Ox.hairlineSoft),
        ),
        child: Row(
          children: [
            Icon(
              value ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 14,
              color: value ? Ox.accentHi : Ox.secondary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label, style: Ox.body(11.5, color: Ox.text, weight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}
