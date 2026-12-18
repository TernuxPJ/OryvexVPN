import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'tor_exit_picker.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../../core/text_direction_util.dart';
import '../../core/xray_engine.dart';
import '../theme.dart';
import 'motion.dart';
import 'ox_toast.dart';

enum _XraySort { fastest, speed, name, protocol }

/// Complete Xray server & subscription manager shown on the Connect page when "Xray" is selected.
/// Supports Clipboard, QR Code, File, Subscription URL, and manual URI/JSON import, live TCP ping,
/// sorting, search, sharing, and one-tap server switching.
class XrayControls extends StatefulWidget {
  const XrayControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<XrayControls> createState() => _XrayControlsState();
}

class _XrayControlsState extends State<XrayControls> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  _XraySort _sort = _XraySort.fastest;
  // 'all' = all servers, 'manual' = manually imported, otherwise a subscriptionId.
  String _selectedGroup = 'all';


  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Color _pingColor(int ms) {
    if (ms <= 0) return const Color(0xFFFF5C72);
    if (ms <= 1000) return Ox.ok;
    if (ms <= 2000) return Ox.warn;
    return const Color(0xFFFF5C72);
  }

  String _formatGb(int bytes) {
    if (bytes <= 0) return '0 B';
    final gb = bytes / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(1)} GB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(0)} MB';
  }


  static const MethodChannel _androidChannel = MethodChannel('oryvexcore/core');

  Future<(String, String)?> _pickNativeConfigFile() async {
    if (Platform.isWindows) {
      const psScript = r'''
Add-Type -AssemblyName System.Windows.Forms
$dlg = New-Object System.Windows.Forms.OpenFileDialog
$dlg.Title = 'Select Xray Config File'
$dlg.Filter = 'Xray Configs (*.txt;*.json;*.conf;*.yaml;*.yml)|*.txt;*.json;*.conf;*.yaml;*.yml|All Files (*.*)|*.*'
$dlg.CheckFileExists = $true
if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  Write-Output $dlg.FileName
}
''';
      final res = await Process.run(
        'powershell',
        <String>['-NoProfile', '-NonInteractive', '-STA', '-WindowStyle', 'Hidden', '-Command', psScript],
        runInShell: false,
      );
      final chosen = (res.stdout is String ? res.stdout as String : '').trim();
      if (chosen.isEmpty) return null;
      final content = await File(chosen).readAsString();
      return (chosen, content);
    }
    if (Platform.isAndroid) {
      final raw = await _androidChannel.invokeMethod<dynamic>('pickConfigFile');
      if (raw is Map) {
        final path = (raw['path'] ?? '').toString();
        final content = (raw['content'] ?? '').toString();
        if (content.isNotEmpty) return (path, content);
      }
      return null;
    }
    return null;
  }

  Future<void> _importFromClipboard(BuildContext context, CoreController c) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (context.mounted) OxToast.show(context, 'Clipboard is empty.', kind: OxToastKind.error);
      return;
    }
    final prevSubIds = c.settings.xraySubscriptions.map((s) => s.id).toSet();
    try {
      final count = await c.importXrayText(text);
      final newSubs = c.settings.xraySubscriptions.where((s) => !prevSubIds.contains(s.id)).toList();
      if (newSubs.isNotEmpty && mounted) {
        setState(() => _selectedGroup = newSubs.last.id);
      }
      if (!context.mounted) return;
      if (count > 0) {
        OxToast.show(context, 'Imported $count Xray server${count == 1 ? '' : 's'} from clipboard.');
      } else {
        OxToast.show(context, 'No valid VLESS, VMess, Trojan, SS, JSON, or subscription link found.', kind: OxToastKind.error);
      }
    } catch (e) {
      if (context.mounted) OxToast.show(context, 'Import failed: $e', kind: OxToastKind.error);
    }
  }

  Future<void> _openAddConfigModal(BuildContext context, CoreController c) async {
    final linkCtrl = TextEditingController();
    final subNameCtrl = TextEditingController();
    final filePathCtrl = TextEditingController();
    var mode = 0; // 0 = quick import, 1 = subscription, 2 = file / QR payload

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Add Xray config',
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (dialogCtx, _, __) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Center(
              child: Material(
                color: Colors.transparent,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF06090F),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Ox.accent.withValues(alpha: 0.45)),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: Ox.accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: Ox.accent.withValues(alpha: 0.45)),
                                ),
                                child: Icon(Icons.add_link_rounded, size: 20, color: Ox.accentHi),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Add Xray Config or Subscription', style: Ox.headline(16.5, weight: FontWeight.w700)),
                                    Text(
                                      'VLESS, VMess, Trojan, SS, SOCKS, JSON or Subscription URL',
                                      style: Ox.body(11.5, color: Ox.secondary),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(dialogCtx).pop(),
                                icon: Icon(Icons.close_rounded, size: 19),
                                color: Ox.secondary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Quick action tiles: Clipboard, Subscription, File, QR Code
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _ModalActionChip(
                                icon: Icons.content_paste_rounded,
                                label: 'From Clipboard',
                                active: false,
                                onTap: () {
                                  Navigator.of(dialogCtx).pop();
                                  unawaited(_importFromClipboard(context, c));
                                },
                              ),
                              _ModalActionChip(
                                icon: Icons.link_rounded,
                                label: 'Paste URI / JSON',
                                active: mode == 0,
                                onTap: () => setModalState(() => mode = 0),
                              ),
                              _ModalActionChip(
                                icon: Icons.rss_feed_rounded,
                                label: 'Subscription URL',
                                active: mode == 1,
                                onTap: () => setModalState(() => mode = 1),
                              ),
                              _ModalActionChip(
                                icon: Icons.qr_code_scanner_rounded,
                                label: 'QR / File Import',
                                active: mode == 2,
                                onTap: () => setModalState(() => mode = 2),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (mode == 0) ...[
                            Text('Paste one or more links, Base64 bundle, or Xray JSON', style: Ox.body(12.5, color: Ox.secondary)),
                            const SizedBox(height: 8),
                            TextField(
                              controller: linkCtrl,
                              maxLines: 4,
                              style: Ox.code(12, color: Ox.text),
                              decoration: InputDecoration(
                                hintText: 'vless://...  vmess://...  trojan://...  ss://...  or  {"outbounds":[...]}',
                                hintStyle: Ox.code(11.5, color: Ox.muted),
                                filled: true,
                                fillColor: Ox.field,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Ox.hairline),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Ox.hairline),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Pressable(
                              onTap: () async {
                                final raw = linkCtrl.text.trim();
                                if (raw.isEmpty) return;
                                Navigator.of(dialogCtx).pop();
                                try {
                                  final n = await c.importXrayText(raw);
                                  if (!context.mounted) return;
                                  if (n > 0) {
                                    OxToast.show(context, 'Imported $n Xray server${n == 1 ? '' : 's'}.');
                                  } else {
                                    OxToast.show(context, 'Could not parse any valid config.', kind: OxToastKind.error);
                                  }
                                } catch (e) {
                                  if (context.mounted) OxToast.show(context, 'Import failed: $e', kind: OxToastKind.error);
                                }
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                height: 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Ox.blueCta,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('Import Config', style: Ox.body(14, weight: FontWeight.w600, color: Colors.white)),
                              ),
                            ),
                          ] else if (mode == 1) ...[
                            Text('Subscription name (optional)', style: Ox.body(12.5, color: Ox.secondary)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: subNameCtrl,
                              style: Ox.body(13, color: Ox.text),
                              decoration: InputDecoration(
                                hintText: 'My Subscription',
                                hintStyle: Ox.body(12.5, color: Ox.muted),
                                filled: true,
                                fillColor: Ox.field,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text('Subscription URL', style: Ox.body(12.5, color: Ox.secondary)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: linkCtrl,
                              style: Ox.code(12, color: Ox.text),
                              decoration: InputDecoration(
                                hintText: 'https://example.com/sub/...',
                                hintStyle: Ox.code(11.5, color: Ox.muted),
                                filled: true,
                                fillColor: Ox.field,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Pressable(
                              onTap: () async {
                                final url = linkCtrl.text.trim();
                                if (url.isEmpty) {
                                  OxToast.show(context, 'Enter a subscription URL first.', kind: OxToastKind.error);
                                  return;
                                }
                                Navigator.of(dialogCtx).pop();
                                try {
                                  final res = await c.addXraySubscription(url, name: subNameCtrl.text.trim());
                                  if (mounted) setState(() => _selectedGroup = res.subscription.id);
                                  if (!context.mounted) return;
                                  OxToast.show(context, 'Added "${res.subscription.name}" (${res.profiles.length} servers).');
                                } catch (e) {
                                  if (context.mounted) OxToast.show(context, 'Subscription error: $e', kind: OxToastKind.error);
                                }
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                height: 42,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Ox.blueCta,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('Fetch & Add Subscription', style: Ox.body(14, weight: FontWeight.w600, color: Colors.white)),
                              ),
                            ),
                          ] else ...[
                            Text(
                              'Import from a local config file (.txt / .json) or paste a scanned QR code payload:',
                              style: Ox.body(12.5, color: Ox.secondary),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: filePathCtrl,
                              style: Ox.code(12, color: Ox.text),
                              decoration: InputDecoration(
                                hintText: 'Click Import File or Browse to pick a .txt / .json file',
                                hintStyle: Ox.code(11.5, color: Ox.muted),
                                filled: true,
                                fillColor: Ox.field,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                suffixIcon: IconButton(
                                  tooltip: 'Browse files',
                                  icon: Icon(Icons.folder_open_rounded, size: 18, color: Ox.secondary),
                                  onPressed: () async {
                                    try {
                                      final picked = await _pickNativeConfigFile();
                                      if (picked == null) return;
                                      filePathCtrl.text = picked.$1;
                                      if (!dialogCtx.mounted) return;
                                      Navigator.of(dialogCtx).pop();
                                      final n = await c.importXrayText(picked.$2);
                                      if (!context.mounted) return;
                                      if (n > 0) {
                                        OxToast.show(context, 'Imported $n server${n == 1 ? '' : 's'} from file.');
                                      } else {
                                        OxToast.show(context, 'No valid configs found in file.', kind: OxToastKind.error);
                                      }
                                    } catch (e) {
                                      if (context.mounted) OxToast.show(context, 'Could not open file: $e', kind: OxToastKind.error);
                                    }
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Pressable(
                                    onTap: () async {
                                      final path = filePathCtrl.text.trim().replaceAll('"', '');
                                      try {
                                        String content;
                                        if (path.isEmpty) {
                                          final picked = await _pickNativeConfigFile();
                                          if (picked == null) return;
                                          filePathCtrl.text = picked.$1;
                                          content = picked.$2;
                                        } else {
                                          content = await File(path).readAsString();
                                        }
                                        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                                        final n = await c.importXrayText(content);
                                        if (!context.mounted) return;
                                        if (n > 0) {
                                          OxToast.show(context, 'Imported $n server${n == 1 ? '' : 's'} from file.');
                                        } else {
                                          OxToast.show(context, 'No valid configs found in file.', kind: OxToastKind.error);
                                        }
                                      } catch (e) {
                                        if (context.mounted) OxToast.show(context, 'Could not read file: $e', kind: OxToastKind.error);
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(color: Ox.blueCta, borderRadius: BorderRadius.circular(12)),
                                      child: Text('Import File', style: Ox.body(13.5, weight: FontWeight.w600, color: Colors.white)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Pressable(
                                    onTap: () {
                                      Navigator.of(dialogCtx).pop();
                                      unawaited(_importFromClipboard(context, c));
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Ox.field,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: Ox.hairline),
                                      ),
                                      child: Text('Paste QR Payload', style: Ox.body(13, weight: FontWeight.w600, color: Ox.text)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    linkCtrl.dispose();
    subNameCtrl.dispose();
    filePathCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final subs = s.xraySubscriptions;
    final manualCount = s.xrayProfiles.where((p) => p.subscriptionId.isEmpty).length;

    // Reset active group if its subscription was deleted.
    var activeGroup = _selectedGroup;
    if (activeGroup != 'all' && activeGroup != 'manual') {
      if (subs.every((sub) => sub.id != activeGroup)) {
        activeGroup = 'all';
      }
    } else if (activeGroup == 'manual' && manualCount == 0 && subs.isNotEmpty) {
      activeGroup = 'all';
    }

    final activeSubIndex = subs.indexWhere((sub) => sub.id == activeGroup);
    final XraySubscription? activeSub = activeSubIndex >= 0 ? subs[activeSubIndex] : null;

    final groupProfiles = s.xrayProfiles.where((p) {
      if (activeGroup == 'all') return true;
      if (activeGroup == 'manual') return p.subscriptionId.isEmpty;
      return p.subscriptionId == activeGroup;
    }).toList();

    final q = _query.trim().toLowerCase();
    final filtered = groupProfiles.where((p) {
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.host.toLowerCase().contains(q) ||
          p.protocol.badge.toLowerCase().contains(q);
    }).toList();

    filtered.sort((a, b) {
      switch (_sort) {
        case _XraySort.speed:
          final sa = c.xraySpeeds[a.id] ?? -1.0;
          final sb = c.xraySpeeds[b.id] ?? -1.0;
          if (sa != sb) return sb.compareTo(sa);
          final pa = c.xrayPings[a.id];
          final pb = c.xrayPings[b.id];
          final va = (pa != null && pa > 0) ? pa : 999999;
          final vb = (pb != null && pb > 0) ? pb : 999999;
          final cmp = va.compareTo(vb);
          return cmp != 0 ? cmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _XraySort.fastest:
          final pa = c.xrayPings[a.id];
          final pb = c.xrayPings[b.id];
          final va = (pa != null && pa > 0) ? pa : 999999;
          final vb = (pb != null && pb > 0) ? pb : 999999;
          final cmp = va.compareTo(vb);
          return cmp != 0 ? cmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _XraySort.name:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case _XraySort.protocol:
          final cmp = a.protocol.badge.compareTo(b.protocol.badge);
          return cmp != 0 ? cmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
    });

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Ox.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header + Action Toolbar (responsive for narrow mobile screens)
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 460;
              final titleRow = Row(
                children: [
                  Icon(Icons.hub_rounded, size: 18, color: Ox.accentHi),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Xray Servers (${s.xrayProfiles.length})',
                          style: Ox.body(14, weight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          c.selectedXrayProfile != null
                              ? 'Active: ${c.selectedXrayProfile!.name}'
                              : 'Auto · picks fastest live server',
                          style: Ox.body(12, color: Ox.secondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final actions = <Widget>[
                if (s.xrayProfiles.length > 1)
                  Pressable(
                    onTap: () async {
                      final res = await c.cleanXrayProfiles();
                      if (!context.mounted) return;
                      final total = res.duplicatesRemoved + res.deadRemoved;
                      if (total == 0) {
                        OxToast.show(context, 'All Xray servers are clean.');
                      } else {
                        final parts = <String>[
                          if (res.duplicatesRemoved > 0) '${res.duplicatesRemoved} duplicate${res.duplicatesRemoved == 1 ? '' : 's'}',
                          if (res.deadRemoved > 0) '${res.deadRemoved} dead',
                        ];
                        OxToast.show(context, 'Removed ${parts.join(' & ')} server${total == 1 ? '' : 's'}.');
                      }
                    },
                    semanticLabel: 'Clean duplicate and dead servers',
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: Ox.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Ox.hairline),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.cleaning_services_outlined, size: 13.5, color: Ox.secondary),
                          const SizedBox(width: 5),
                          Text('Clean', style: Ox.body(12, weight: FontWeight.w600, color: Ox.text)),
                        ],
                      ),
                    ),
                  ),
                Pressable(
                  onTap: () => unawaited(_importFromClipboard(context, c)),
                  semanticLabel: 'Paste from clipboard',
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: Ox.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Ox.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.content_paste_rounded, size: 14, color: Ox.accentHi),
                        const SizedBox(width: 5),
                        Text('Paste', style: Ox.body(12, weight: FontWeight.w600, color: Ox.text)),
                      ],
                    ),
                  ),
                ),
                Pressable(
                  onTap: () => unawaited(_openAddConfigModal(context, c)),
                  semanticLabel: 'Add Xray config',
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Ox.blueCta,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add_rounded, size: 15, color: Colors.white),
                        const SizedBox(width: 4),
                        Text('Add', style: Ox.body(12.5, weight: FontWeight.w600, color: Colors.white)),
                      ],
                    ),
                  ),
                ),
              ];
              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    titleRow,
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: actions),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: titleRow),
                  const SizedBox(width: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: actions),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          // v2rayN-grade test & management toolbar: Real Ping, SpeedTest, Mixed, Ordered, Stop, Sort, Clean Failed
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              if (c.xrayPinging)
                Pressable(
                  onTap: c.stopXrayTests,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF4D67).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFF4D67).withValues(alpha: 0.75)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.stop_circle_rounded, size: 15, color: Color(0xFFFF4D67)),
                        const SizedBox(width: 5),
                        Text(
                          'Stop (${c.xrayTestDone}/${c.xrayTestTotal})',
                          style: Ox.body(11.5, weight: FontWeight.w700, color: const Color(0xFFFF4D67)),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                _SmallActionPill(
                  icon: Icons.network_ping_rounded,
                  label: activeSub != null
                      ? (s.xrayRealPing ? 'Real Ping Sub ${activeSubIndex + 1}' : 'TCP Sub ${activeSubIndex + 1}')
                      : (s.xrayRealPing ? 'Real Ping' : 'TCP Ping'),
                  onTap: groupProfiles.isEmpty
                      ? null
                      : () => unawaited(c.pingAllXrayProfiles(
                            subset: groupProfiles,
                            sequential: s.xrayPingSequential,
                          )),
                ),
                _SmallActionPill(
                  icon: Icons.speed_rounded,
                  label: 'SpeedTest',
                  onTap: groupProfiles.isEmpty
                      ? null
                      : () => unawaited(c.speedTestXrayProfiles(
                            subset: groupProfiles,
                            mixed: false,
                          )),
                ),
                _SmallActionPill(
                  icon: Icons.bolt_rounded,
                  label: 'MixedTest',
                  onTap: groupProfiles.isEmpty
                      ? null
                      : () => unawaited(c.speedTestXrayProfiles(
                            subset: groupProfiles,
                            mixed: true,
                          )),
                ),
              ],
              _SmallActionPill(
                icon: s.xrayPingSequential ? Icons.format_list_numbered_rounded : Icons.layers_rounded,
                label: s.xrayPingSequential ? 'Order: 1-by-1' : 'Order: Batch',
                onTap: c.xrayPinging
                    ? null
                    : () => c.updateSettings((x) => x.xrayPingSequential = !x.xrayPingSequential),
              ),
              _SmallActionPill(
                icon: Icons.sort_rounded,
                label: switch (_sort) {
                  _XraySort.fastest => 'Sort: Ping',
                  _XraySort.speed => 'Sort: Speed',
                  _XraySort.name => 'Sort: Name',
                  _XraySort.protocol => 'Sort: Proto',
                },
                onTap: () => setState(() {
                  _sort = _XraySort.values[(_sort.index + 1) % _XraySort.values.length];
                }),
              ),
              if (!c.xrayPinging && groupProfiles.any((p) => (c.xrayPings[p.id] ?? 0) < 0))
                _SmallActionPill(
                  icon: Icons.cleaning_services_rounded,
                  label: 'Clean Failed',
                  onTap: () async {
                    final removed = await c.cleanFailedXrayProfiles(subset: groupProfiles);
                    if (context.mounted && removed > 0) {
                      OxToast.show(context, 'Removed $removed failed server(s).');
                    }
                  },
                ),
              if (s.xraySubscriptions.isNotEmpty)
                _SmallActionPill(
                  icon: Icons.refresh_rounded,
                  label: c.xraySubBusy ? 'Updating…' : 'Update Subs (${s.xraySubscriptions.length})',
                  onTap: c.xraySubBusy
                      ? null
                      : () async {
                          final n = await c.refreshAllXraySubscriptions();
                          if (context.mounted) OxToast.show(context, 'Updated subscriptions ($n servers).');
                        },
                ),
            ],
          ),
          if (c.xrayPinging && c.xrayTestTotal > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Ox.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Ox.accent.withValues(alpha: 0.32)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          switch (c.xrayTestMode) {
                            XrayTestMode.speedtest => 'SpeedTest (1-by-1) · ${c.xrayTestDone} / ${c.xrayTestTotal}',
                            XrayTestMode.mixedtest => 'MixedTest (Ping + Speed) · ${c.xrayTestDone} / ${c.xrayTestTotal}',
                            _ => '${s.xrayPingSequential ? 'Ordered Real Ping' : 'Batch Real Ping'} · ${c.xrayTestDone} / ${c.xrayTestTotal}',
                          },
                          style: Ox.body(11.5, weight: FontWeight.w600, color: Ox.accentHi),
                        ),
                      ),
                      Text(
                        '${groupProfiles.where((p) => (c.xrayPings[p.id] ?? 0) > 0).length} alive',
                        style: Ox.code(11, weight: FontWeight.w700, color: Ox.ok),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (c.xrayTestDone / c.xrayTestTotal).clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: Ox.field,
                      valueColor: AlwaysStoppedAnimation<Color>(Ox.accent),
                    ),
                  ),
                ],
              ),
            ),
          ],
          // Subscription category tabs (v2rayNG / v2rayN style: All, Manual, Sub 1, Sub 2, ...)
          if (subs.isNotEmpty) ...[
            const SizedBox(height: 10),
            _HorizontalSubBar(
              children: [
                _SubGroupPill(
                  label: 'All',
                  count: s.xrayProfiles.length,
                  selected: activeGroup == 'all',
                  onTap: () => setState(() => _selectedGroup = 'all'),
                ),
                if (manualCount > 0) ...[
                  const SizedBox(width: 6),
                  _SubGroupPill(
                    label: 'Manual',
                    count: manualCount,
                    selected: activeGroup == 'manual',
                    onTap: () => setState(() => _selectedGroup = 'manual'),
                  ),
                ],
                for (var idx = 0; idx < subs.length; idx++) ...[
                  const SizedBox(width: 6),
                  _SubGroupPill(
                    badge: 'SUB ${idx + 1}',
                    label: subs[idx].name,
                    count: s.xrayProfiles.where((p) => p.subscriptionId == subs[idx].id).length,
                    selected: activeGroup == subs[idx].id,
                    onTap: () => setState(() => _selectedGroup = subs[idx].id),
                  ),
                ],
              ],
            ),
            if (activeSub != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: Ox.surface,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: Ox.accent.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Ox.accent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'SUB ${activeSubIndex + 1}',
                            style: Ox.code(10, color: Ox.accentHi),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(activeSub.name, textDirection: textDirectionFor(activeSub.name), style: Ox.body(12.5, weight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                              Text(
                                activeSub.totalBytes > 0
                                    ? '${_formatGb(activeSub.usedBytes)} / ${_formatGb(activeSub.totalBytes)} · ${groupProfiles.length} servers'
                                    : '${groupProfiles.length} server${groupProfiles.length == 1 ? '' : 's'}',
                                style: Ox.code(10.5, color: Ox.secondary),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh subscription',
                          visualDensity: VisualDensity.compact,
                          onPressed: c.xraySubBusy
                              ? null
                              : () async {
                                  final n = await c.refreshXraySubscription(activeSub.id);
                                  if (context.mounted) {
                                    OxToast.show(context, 'Updated "${activeSub.name}" ($n servers).');
                                  }
                                },
                          icon: Icon(Icons.refresh_rounded, size: 16, color: c.xraySubBusy ? Ox.muted : Ox.accentHi),
                        ),
                        IconButton(
                          tooltip: 'Delete subscription',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() => _selectedGroup = 'all');
                            unawaited(c.deleteXraySubscription(activeSub.id));
                          },
                          icon: Icon(Icons.delete_outline_rounded, size: 16, color: Ox.muted),
                        ),
                      ],
                    ),
                    if (activeSub.totalBytes > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          value: (activeSub.usedBytes / activeSub.totalBytes).clamp(0.0, 1.0),
                          backgroundColor: Ox.field,
                          valueColor: AlwaysStoppedAnimation<Color>(Ox.accentHi),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
          // Search bar (shown when 4+ servers)
          if (s.xrayProfiles.length >= 4) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              style: Ox.body(12.5, color: Ox.text),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search_rounded, size: 16, color: Ox.muted),
                hintText: 'Search servers by name, host, or protocol…',
                hintStyle: Ox.body(12, color: Ox.muted),
                filled: true,
                fillColor: Ox.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Ox.hairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Ox.hairline),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          // Auto (Fastest) card
          _ServerRow(
            title: 'Auto · Fastest Live Server',
            subtitle: s.xrayProfiles.isEmpty
                ? 'Tap Add or Paste to import your first server'
                : 'Tests saved nodes and connects to the lowest-latency one',
            badge: 'AUTO',
            selected: s.xraySelectedId == XrayEngine.autoProfileId,
            pingMs: null,
            pingColor: _pingColor,
            onTap: () => c.updateSettings((x) => x.xraySelectedId = XrayEngine.autoProfileId),
          ),
          // Server rows
          if (filtered.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: 6),
                itemCount: filtered.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (ctx, i) {
                  final p = filtered[i];
                  return _ServerRow(
                    title: p.name,
                    subtitle: '${p.transportSummary} · ${p.host}:${p.port}',
                    badge: p.protocol.badge,
                    selected: s.xraySelectedId == p.id,
                    pingMs: c.xrayPings[p.id],
                    speedMbps: c.xraySpeeds[p.id],
                    pingColor: _pingColor,
                    onTap: () => c.updateSettings((x) => x.xraySelectedId = p.id),
                    onCopy: p.rawUri.isNotEmpty
                        ? () {
                            Clipboard.setData(ClipboardData(text: p.rawUri));
                            OxToast.show(context, 'Copied "${p.name}" URI');
                          }
                        : null,
                    onDelete: () => unawaited(c.deleteXrayProfile(p.id)),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _ModalActionChip extends StatelessWidget {
  const _ModalActionChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(11),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: active ? Ox.accent.withValues(alpha: 0.22) : Ox.field,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: active ? Ox.accent : Ox.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: active ? Ox.accentHi : Ox.secondary),
            const SizedBox(width: 6),
            Text(label, style: Ox.body(12.5, weight: FontWeight.w600, color: active ? Ox.text : Ox.secondary)),
          ],
        ),
      ),
    );
  }
}

class _SmallActionPill extends StatelessWidget {
  const _SmallActionPill({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
        decoration: BoxDecoration(
          color: Ox.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Ox.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: onTap != null ? Ox.accentHi : Ox.muted),
            const SizedBox(width: 5),
            Text(label, style: Ox.body(12, weight: FontWeight.w500, color: onTap != null ? Ox.text : Ox.muted)),
          ],
        ),
      ),
    );
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.selected,
    required this.pingMs,
    this.speedMbps,
    required this.pingColor,
    required this.onTap,
    this.onCopy,
    this.onDelete,
  });

  final String title;
  final String subtitle;
  final String badge;
  final bool selected;
  final int? pingMs;
  final double? speedMbps;
  final Color Function(int ms) pingColor;
  final VoidCallback onTap;
  final VoidCallback? onCopy;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Ox.accent.withValues(alpha: 0.16) : Ox.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? Ox.accent : Ox.hairline),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: selected ? Ox.accent : Ox.field,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: selected ? Ox.accent : Ox.hairline),
              ),
              child: Text(
                badge,
                style: Ox.code(10, weight: FontWeight.w700, color: selected ? Colors.white : Ox.accentHi),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FlagText(
                    title,
                    style: Ox.body(13, weight: selected ? FontWeight.w600 : FontWeight.w500, color: Ox.text),
                    flagSize: 15,
                  ),
                  Text(
                    subtitle,
                    style: Ox.code(10.5, color: Ox.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (speedMbps != null && speedMbps! > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Ox.accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${speedMbps!.toStringAsFixed(1)} MB/s',
                  style: Ox.code(10.5, weight: FontWeight.w700, color: Ox.accentHi),
                ),
              ),
            ],
            if (pingMs != null) ...[
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: pingColor(pingMs!).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  pingMs! > 0 ? '${pingMs!} ms' : 'Fail',
                  style: Ox.code(11, weight: FontWeight.w700, color: pingColor(pingMs!)),
                ),
              ),
            ],
            if (onCopy != null)
              IconButton(
                tooltip: 'Copy URI',
                visualDensity: VisualDensity.compact,
                onPressed: onCopy,
                icon: Icon(Icons.copy_rounded, size: 15, color: Ox.secondary),
              ),
            if (onDelete != null)
              IconButton(
                tooltip: 'Delete server',
                visualDensity: VisualDensity.compact,
                onPressed: onDelete,
                icon: Icon(Icons.delete_outline_rounded, size: 16, color: Ox.muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _SubGroupPill extends StatelessWidget {
  const _SubGroupPill({
    this.badge,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String? badge;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Ox.accent.withValues(alpha: 0.22) : Ox.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? Ox.accent : Ox.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: selected
                      ? Ox.accent.withValues(alpha: 0.3)
                      : Ox.field,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge!,
                  style: Ox.code(
                    9.5,
                    color: selected ? Colors.white : Ox.accentHi,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 130),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Ox.body(
                  12,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? Ox.text : Ox.secondary,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: Ox.code(
                10.5,
                color: selected ? Ox.link : Ox.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Desktop & mobile horizontal scroller for subscription tabs:
/// - Translates mouse wheel vertical scrolls into smooth horizontal scrolling.
/// - Enables mouse click-and-drag scrolling alongside touch & trackpad swipes.
/// - Shows crisp Left / Right chevron buttons automatically whenever tabs overflow.
class _HorizontalSubBar extends StatefulWidget {
  const _HorizontalSubBar({required this.children});

  final List<Widget> children;

  @override
  State<_HorizontalSubBar> createState() => _HorizontalSubBarState();
}

class _HorizontalSubBarState extends State<_HorizontalSubBar> {
  final ScrollController _ctrl = ScrollController();
  bool _canLeft = false;
  bool _canRight = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_updateArrows);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());
  }

  @override
  void didUpdateWidget(covariant _HorizontalSubBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());
  }

  @override
  void dispose() {
    _ctrl.removeListener(_updateArrows);
    _ctrl.dispose();
    super.dispose();
  }

  void _updateArrows() {
    if (!mounted || !_ctrl.hasClients) return;
    final pos = _ctrl.position;
    final left = pos.pixels > 2;
    final right = pos.maxScrollExtent > 2 && pos.pixels < pos.maxScrollExtent - 2;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  void _scrollBy(double delta) {
    if (!_ctrl.hasClients) return;
    final target = (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
    unawaited(_ctrl.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (_canLeft) ...[
          _SubScrollArrow(
            icon: Icons.chevron_left_rounded,
            tooltip: 'Scroll left',
            onTap: () => _scrollBy(-180),
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Listener(
            onPointerSignal: (signal) {
              if (signal is PointerScrollEvent && _ctrl.hasClients && _ctrl.position.maxScrollExtent > 0) {
                final delta = signal.scrollDelta.dx != 0 ? signal.scrollDelta.dx : signal.scrollDelta.dy;
                final next = (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
                _ctrl.jumpTo(next);
              }
            },
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                _updateArrows();
                return false;
              },
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  scrollbars: false,
                  dragDevices: const <PointerDeviceKind>{
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                    PointerDeviceKind.stylus,
                  },
                ),
                child: SingleChildScrollView(
                  controller: _ctrl,
                  scrollDirection: Axis.horizontal,
                  child: Row(children: widget.children),
                ),
              ),
            ),
          ),
        ),
        if (_canRight) ...[
          const SizedBox(width: 4),
          _SubScrollArrow(
            icon: Icons.chevron_right_rounded,
            tooltip: 'Scroll right',
            onTap: () => _scrollBy(180),
          ),
        ],
      ],
    );
  }
}

class _SubScrollArrow extends StatelessWidget {
  const _SubScrollArrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Ox.tileHi,
            shape: BoxShape.circle,
            border: Border.all(color: Ox.blue.withValues(alpha: 0.4)),
          ),
          child: Icon(icon, size: 17, color: Ox.link),
        ),
      ),
    );
  }
}
