import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/cloudflare_ip_ranges.dart';
import '../core/cloudflare_scanner.dart';
import 'theme.dart';
import 'widgets/motion.dart';
import 'widgets/ox_toast.dart';
import 'widgets/section.dart';

/// Full Pro Cloudflare IP Scanner view with CIDR/Port customization, real TCP+TLS Handshake,
/// Jitter/Packet Loss/Speed Test, Export/Import, Favorites, and 1-click Remote Share handoff.
class CloudflareScannerView extends StatefulWidget {
  const CloudflareScannerView({
    super.key,
    required this.controller,
    required this.onUseInRemoteShare,
    required this.onBack,
  });

  final CloudflareIpScannerController controller;
  final void Function(String ip, int port) onUseInRemoteShare;
  final VoidCallback onBack;

  @override
  State<CloudflareScannerView> createState() => _CloudflareScannerViewState();
}

class _CloudflareScannerViewState extends State<CloudflareScannerView> {
  late final TextEditingController _customCidrCtrl;
  late final TextEditingController _customPortCtrl;
  late final TextEditingController _sniCtrl;
  late final TextEditingController _speedUrlCtrl;
  bool _showAdvanced = true;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _customCidrCtrl = TextEditingController(text: s.customCidrs.join(', '));
    _customPortCtrl = TextEditingController(text: s.customPorts.join(', '));
    _sniCtrl = TextEditingController(text: s.customSni);
    _speedUrlCtrl = TextEditingController(text: s.speedTestUrl);
  }

  @override
  void dispose() {
    _customCidrCtrl.dispose();
    _customPortCtrl.dispose();
    _sniCtrl.dispose();
    _speedUrlCtrl.dispose();
    super.dispose();
  }

  void _applyTextInputs() {
    final c = widget.controller;
    final customCidrs = _customCidrCtrl.text
        .split(RegExp(r'[\s,]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final customPorts = _customPortCtrl.text
        .split(RegExp(r'[\s,]+'))
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .where((p) => p >= 1 && p <= 65535)
        .toList(growable: false);
    c.updateSettings(
      c.settings.copyWith(
        customCidrs: customCidrs,
        customPorts: customPorts,
        customSni: _sniCtrl.text.trim().isEmpty ? 'speed.cloudflare.com' : _sniCtrl.text.trim(),
        speedTestUrl: _speedUrlCtrl.text.trim(),
      ),
    );
  }

  Future<void> _showImportDialog() async {
    final ctrl = TextEditingController();
    await showOxDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Import IPs / CIDRs',
      builder: (dialogCtx) => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Material(
              color: Ox.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: Ox.hairline),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Import TXT / CSV (IPs or CIDRs)', style: Ox.headline(17, weight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: ctrl,
                      maxLines: 8,
                      style: Ox.code(12.5),
                      decoration: InputDecoration(
                        hintText: '104.16.0.0/13\n172.64.0.0/13\n104.16.132.229',
                        filled: true,
                        fillColor: Ox.field,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () {
                            final (cidrs, ips) = CloudflareScannerEngine.parseImportedText(ctrl.text);
                            widget.controller.updateSettings(
                              widget.controller.settings.copyWith(
                                customCidrs: <String>{...widget.controller.settings.customCidrs, ...cidrs}.toList(),
                                customIps: <String>{...widget.controller.settings.customIps, ...ips}.toList(),
                              ),
                            );
                            _customCidrCtrl.text = widget.controller.settings.customCidrs.join(', ');
                            Navigator.of(dialogCtx).pop();
                            OxToast.show(
                              context,
                              'Imported ${cidrs.length} CIDR(s) and ${ips.length} IP(s).',
                              kind: OxToastKind.success,
                            );
                          },
                          child: const Text('Import'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    ctrl.dispose();
  }

  void _exportAs(String fmt) {
    final res = widget.controller.results;
    if (res.isEmpty) {
      OxToast.show(context, 'No scan results to export yet.', kind: OxToastKind.warn);
      return;
    }
    final text = switch (fmt) {
      'csv' => CloudflareScannerEngine.exportCsv(res),
      'json' => CloudflareScannerEngine.exportJson(res),
      _ => CloudflareScannerEngine.exportTxt(res),
    };
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    OxToast.show(context, 'Copied ${res.length} result(s) as ${fmt.toUpperCase()}.', kind: OxToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final s = c.settings;
        final ranges = CloudflareIpRangesService.current;
        final progress = c.totalPlanned > 0 ? (c.scannedCount / c.totalPlanned).clamp(0.0, 1.0) : 0.0;

        final pad = MediaQuery.paddingOf(context);
        return Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back to Tools',
                        onPressed: widget.onBack,
                        icon: Icon(Icons.arrow_back_rounded, color: Ox.text),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text('Cloudflare IP Scanner', style: Ox.headline(26, weight: FontWeight.w700)),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => _showAdvanced = !_showAdvanced),
                        icon: AnimatedRotation(
                          turns: _showAdvanced ? 0.5 : 0.0,
                          duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: const Icon(Icons.expand_more_rounded, size: 18),
                        ),
                        label: Text(_showAdvanced ? 'Hide Config' : 'Show Config'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OxExpand(
                    expanded: _showAdvanced,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    OxSection(
                      title: 'Ranges & Ports (${CloudflareIpRangesService.source.name.toUpperCase()})',
                      icon: Icons.public_rounded,
                      trailing: TextButton.icon(
                        onPressed: _showImportDialog,
                        icon: const Icon(Icons.upload_file_rounded, size: 16),
                        label: const Text('Import TXT/CSV'),
                      ),
                      children: [
                        OxBlock(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Segmented(
                                options: const <String, String>{
                                  'ipv4': 'IPv4',
                                  'ipv6': 'IPv6',
                                  'both': 'IPv4 + IPv6',
                                },
                                value: s.ipVersion.name,
                                onChanged: (v) {
                                  final mode = ScannerIpVersion.values.firstWhere((e) => e.name == v);
                                  c.updateSettings(s.copyWith(ipVersion: mode));
                                },
                              ),
                              const SizedBox(height: 12),
                              Text('Official Cloudflare CIDRs (empty = scan all)', style: Ox.body(12.5, color: Ox.secondary)),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final cidr in ranges.ipv4Cidrs)
                                    FilterChip(
                                      label: Text(cidr, style: Ox.code(11)),
                                      selected: s.selectedIpv4Cidrs.contains(cidr),
                                      onSelected: (sel) {
                                        final next = List<String>.of(s.selectedIpv4Cidrs);
                                        if (sel) {
                                          next.add(cidr);
                                        } else {
                                          next.remove(cidr);
                                        }
                                        c.updateSettings(s.copyWith(selectedIpv4Cidrs: next));
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text('TLS & HTTP Ports', style: Ox.body(12.5, color: Ox.secondary)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final port in <int>[...ranges.tlsPorts, ...ranges.httpPorts])
                                    FilterChip(
                                      label: Text('$port', style: Ox.code(11.5)),
                                      selected: s.selectedPorts.contains(port),
                                      onSelected: (sel) {
                                        final next = List<int>.of(s.selectedPorts);
                                        if (sel) {
                                          next.add(port);
                                        } else {
                                          next.remove(port);
                                        }
                                        c.updateSettings(s.copyWith(selectedPorts: next));
                                      },
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: TextField(
                                      controller: _customCidrCtrl,
                                      style: Ox.code(12.5),
                                      decoration: InputDecoration(
                                        labelText: 'Custom CIDRs (comma-separated)',
                                        filled: true,
                                        fillColor: Ox.field,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _customPortCtrl,
                                      style: Ox.code(12.5),
                                      decoration: InputDecoration(
                                        labelText: 'Custom Ports',
                                        filled: true,
                                        fillColor: Ox.field,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    OxSection(
                      title: 'Scanner Engine Settings',
                      icon: Icons.speed_rounded,
                      children: [
                        OxBlock(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Segmented(
                                options: const <String, String>{
                                  'targetGoodCount': 'Stop after X Good IPs',
                                  'fixedScanCount': 'Scan Fixed Y IPs',
                                },
                                value: s.stopMode.name,
                                onChanged: (v) {
                                  final m = ScannerStopMode.values.firstWhere((e) => e.name == v);
                                  c.updateSettings(s.copyWith(stopMode: m));
                                },
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Workers (Concurrency): ${s.concurrency}',
                                      style: Ox.body(13, weight: FontWeight.w500),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Slider(
                                      value: s.concurrency.toDouble().clamp(1, 500),
                                      min: 1,
                                      max: 500,
                                      divisions: 50,
                                      onChanged: (v) => c.updateSettings(s.copyWith(concurrency: v.round())),
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Max Latency: ${s.maxLatencyMs} ms · Timeout: ${s.timeoutMs} ms · Rounds: ${s.testCount} · Max Loss: ${s.maxPacketLossPct}%',
                                      style: Ox.code(11.5, color: Ox.secondary),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _sniCtrl,
                                      style: Ox.code(12.5),
                                      decoration: InputDecoration(
                                        labelText: 'Custom SNI / Host (TCP+TLS Handshake)',
                                        filled: true,
                                        fillColor: Ox.field,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text('Enable Real Download Speed Test (Mbps)', style: Ox.body(13.5, weight: FontWeight.w500)),
                                value: s.speedTestEnabled,
                                onChanged: (v) => c.updateSettings(s.copyWith(speedTestEnabled: v)),
                              ),
                              if (s.speedTestEnabled)
                                TextField(
                                  controller: _speedUrlCtrl,
                                  style: Ox.code(12.5),
                                  decoration: InputDecoration(
                                    labelText: 'Speed Test URL (Min ${s.minDownloadMbps.toStringAsFixed(1)} Mbps)',
                                    filled: true,
                                    fillColor: Ox.field,
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                    ),
                  ),
                  // Controls & Live Progress
                  OxTile(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: c.isRunning
                                  ? null
                                  : () {
                                      _applyTextInputs();
                                      unawaited(c.startScan());
                                    },
                              icon: const Icon(Icons.play_arrow_rounded, size: 18),
                              label: const Text('Start Scan'),
                            ),
                            OutlinedButton.icon(
                              onPressed: c.isRunning ? c.togglePause : null,
                              icon: Icon(c.isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                              label: Text(c.isPaused ? 'Resume' : 'Pause'),
                            ),
                            OutlinedButton.icon(
                              onPressed: c.isRunning ? c.stopScan : null,
                              icon: Icon(Icons.stop_rounded, size: 18, color: Ox.danger),
                              label: Text('Stop', style: Ox.body(13, color: Ox.danger)),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Export Results',
                              onSelected: _exportAs,
                              itemBuilder: (_) => const <PopupMenuEntry<String>>[
                                PopupMenuItem<String>(value: 'txt', child: Text('Copy / Export TXT')),
                                PopupMenuItem<String>(value: 'csv', child: Text('Copy / Export CSV')),
                                PopupMenuItem<String>(value: 'json', child: Text('Copy / Export JSON')),
                              ],
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Ox.field,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: Ox.hairline),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.download_rounded, size: 16, color: Ox.link),
                                    const SizedBox(width: 5),
                                    Text('Export', style: Ox.body(12.5, weight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(value: c.isRunning ? (progress > 0 ? progress : null) : progress),
                        const SizedBox(height: 8),
                        Text(
                          'Scanned: ${c.scannedCount} · Found: ${c.results.length} · Speed: ${c.ipsPerSecond.toStringAsFixed(1)} IP/s · Elapsed: ${c.elapsed.inSeconds}s',
                          style: Ox.code(11.5, color: Ox.secondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Results Table
                  OxSection(
                    title: 'Live Clean IPs (${c.results.length})',
                    icon: Icons.verified_rounded,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => c.setSort(ScannerSortColumn.latency),
                          child: Text('Ping', style: Ox.code(11.5, color: c.sortColumn == ScannerSortColumn.latency ? Ox.link : Ox.muted)),
                        ),
                        TextButton(
                          onPressed: () => c.setSort(ScannerSortColumn.jitter),
                          child: Text('Jitter', style: Ox.code(11.5, color: c.sortColumn == ScannerSortColumn.jitter ? Ox.link : Ox.muted)),
                        ),
                        TextButton(
                          onPressed: () => c.setSort(ScannerSortColumn.downloadMbps),
                          child: Text('Speed', style: Ox.code(11.5, color: c.sortColumn == ScannerSortColumn.downloadMbps ? Ox.link : Ox.muted)),
                        ),
                      ],
                    ),
                    children: [
                      if (c.results.isEmpty)
                        OxBlock(
                          child: Text(
                            c.isRunning ? 'Scanning Cloudflare edges with real TCP+TLS handshakes…' : 'Press Start Scan to discover low-latency Cloudflare Clean IPs.',
                            style: Ox.body(13.5, color: Ox.secondary),
                          ),
                        )
                      else
                        for (final item in c.results.take(100))
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final compact = constraints.maxWidth < 540;
                                final info = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.endpoint,
                                      style: Ox.code(13.5, weight: FontWeight.w700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Ping ${item.latencyMs}ms · Jitter ${item.jitterMs.toStringAsFixed(1)}ms · Loss ${item.packetLossPct.toStringAsFixed(0)}%'
                                      '${(item.downloadMbps ?? 0) > 0 ? ' · ${item.downloadMbps!.toStringAsFixed(1)} Mbps' : ''}',
                                      style: Ox.code(11.5, color: Ox.secondary),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                );
                                final actions = Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    IconButton(
                                      tooltip: 'Favorite',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => unawaited(c.toggleFavorite(item)),
                                      icon: Icon(
                                        c.isFavorite(item) ? Icons.star_rounded : Icons.star_outline_rounded,
                                        size: 19,
                                        color: c.isFavorite(item) ? Ox.warn : Ox.muted,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Copy IP:Port',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: item.endpoint));
                                        OxToast.show(context, 'Copied ${item.endpoint}', kind: OxToastKind.success);
                                      },
                                      icon: Icon(Icons.copy_rounded, size: 17, color: Ox.secondary),
                                    ),
                                    FilledButton.tonal(
                                      onPressed: () => widget.onUseInRemoteShare(item.ip, item.port),
                                      child: const Text('Use in Remote Share'),
                                    ),
                                  ],
                                );
                                if (compact) {
                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      info,
                                      const SizedBox(height: 8),
                                      actions,
                                    ],
                                  );
                                }
                                return Row(
                                  children: [
                                    Expanded(child: info),
                                    const SizedBox(width: 10),
                                    actions,
                                  ],
                                );
                              },
                            ),
                          ),
                    ],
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
