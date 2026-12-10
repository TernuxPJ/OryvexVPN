import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'motion.dart';
import 'ox_toast.dart';

/// Opens a flat-matte modal to share OryvexVPN's local HTTP/SOCKS5 proxy over LAN
/// (for phones, consoles, or other laptops on the same Wi-Fi).
Future<void> showLanShareModal(BuildContext context, CoreController controller) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Share over LAN',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
    pageBuilder: (dialogCtx, _, __) => _LanShareDialog(controller: controller),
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

class _LanShareDialog extends StatefulWidget {
  const _LanShareDialog({required this.controller});

  final CoreController controller;

  @override
  State<_LanShareDialog> createState() => _LanShareDialogState();
}

class _LanShareDialogState extends State<_LanShareDialog> {
  List<String> _lanIps = const <String>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadIps());
  }

  Future<void> _loadIps() async {
    final ips = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (ip.startsWith('169.254.') || ip.startsWith('127.')) continue;
          if (!ips.contains(ip)) ips.add(ip);
        }
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _lanIps = ips;
      _loading = false;
    });
  }

  void _copy(String value, String label) {
    unawaited(Clipboard.setData(ClipboardData(text: value)));
    OxToast.show(context, '$label copied: $value');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final s = c.settings;
        final primaryIp = _lanIps.isNotEmpty ? _lanIps.first : '192.168.1.x';
        final httpAddr = '$primaryIp:${s.httpPort}';
        final socksAddr = '$primaryIp:${s.socksPort}';

        return Center(
          child: Material(
            color: Colors.transparent,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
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
                          child: Icon(Icons.devices_rounded, size: 20, color: Ox.link),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Share VPN on LAN', style: Ox.headline(18, weight: FontWeight.w700)),
                              Text(
                                'Connect phones, consoles, or laptops on the same Wi-Fi',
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
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                                Text('Allow LAN Connections', style: Ox.body(13.5, weight: FontWeight.w600)),
                                Text(
                                  s.shareLan
                                      ? 'Listening on 0.0.0.0 (visible on your local Wi-Fi)'
                                      : 'Currently loopback-only (127.0.0.1)',
                                  style: Ox.body(12, color: Ox.secondary),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: s.shareLan,
                            onChanged: (v) => unawaited(c.updateSettings((cfg) => cfg.shareLan = v)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Ox.blue),
                          ),
                        ),
                      )
                    else ...[
                      _EndpointTile(
                        title: 'HTTP Proxy (Phones, PlayStation, Browsers)',
                        value: httpAddr,
                        onCopy: () => _copy(httpAddr, 'HTTP Proxy'),
                      ),
                      const SizedBox(height: 8),
                      _EndpointTile(
                        title: 'SOCKS5 Proxy (Telegram, Desktop Apps)',
                        value: socksAddr,
                        onCopy: () => _copy(socksAddr, 'SOCKS5 Proxy'),
                      ),
                      if (_lanIps.length > 1) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Other detected adapters: ${_lanIps.skip(1).join(', ')}',
                          style: Ox.code(11, color: Ox.tertiary),
                        ),
                      ],
                    ],
                    if (c.settingsDirty && c.isActive) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            unawaited(c.reconnect());
                          },
                          child: const Text('Reconnect to Apply LAN Sharing'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'On your other device, open Wi-Fi Proxy settings, choose Manual, and enter the IP and port above.',
                      style: Ox.body(12, color: Ox.tertiary, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EndpointTile extends StatelessWidget {
  const _EndpointTile({required this.title, required this.value, required this.onCopy});

  final String title;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 8, 10),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Ox.body(12, color: Ox.secondary)),
                const SizedBox(height: 3),
                SelectableText(value, style: Ox.code(14, weight: FontWeight.w700, color: Ox.text)),
              ],
            ),
          ),
          Pressable(
            onTap: onCopy,
            borderRadius: BorderRadius.circular(9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Ox.tileHi,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: Ox.hairline),
              ),
              child: Text('Copy', style: Ox.body(12, weight: FontWeight.w600, color: Ox.text)),
            ),
          ),
        ],
      ),
    );
  }
}
