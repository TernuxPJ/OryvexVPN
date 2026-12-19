import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/remote_share_controller.dart';
import '../core/remote_share_settings.dart';
import '../core/remote_share_proxy.dart';
import 'remote_share_settings_modal.dart';
import 'theme.dart';
import 'widgets/motion.dart';
import 'widgets/ox_toast.dart';
import 'widgets/section.dart';

/// Standalone, protocol-agnostic Remote Share page (Host / Guest) with AnyDesk-like UX
/// and Smart Connection Flow Custom Modal.
class RemoteSharePage extends StatefulWidget {
  const RemoteSharePage({
    super.key,
    required this.controller,
    required this.onOpenScanner,
  });

  final RemoteShareController controller;

  /// Navigates directly to `Tools -> Cloudflare IP Scanner` while preserving guest code state.
  final VoidCallback onOpenScanner;

  @override
  State<RemoteSharePage> createState() => _RemoteSharePageState();
}

class _RemoteSharePageState extends State<RemoteSharePage> {
  String _mode = 'host';
  late final TextEditingController _codeCtrl;
  int _lastModalTrigger = 0;
  bool _cleanIpModalOpen = false;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: widget.controller.guestInviteCodeInput);
    _lastModalTrigger = widget.controller.cleanIpModalTrigger;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _codeCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_codeCtrl.text != widget.controller.guestInviteCodeInput) {
      _codeCtrl.text = widget.controller.guestInviteCodeInput;
    }
    if (widget.controller.cleanIpModalTrigger > _lastModalTrigger && !_cleanIpModalOpen) {
      _lastModalTrigger = widget.controller.cleanIpModalTrigger;
      _cleanIpModalOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          _cleanIpModalOpen = false;
          return;
        }
        unawaited(_showCleanIpFallbackModal().whenComplete(() {
          _cleanIpModalOpen = false;
        }));
      });
    }
  }

  Future<void> _showCleanIpFallbackModal() async {
    final ipCtrl = TextEditingController(text: widget.controller.settings.guest.defaultCleanIp);
    final portCtrl = TextEditingController(
      text: widget.controller.settings.guest.defaultCleanPort.toString(),
    );

    await showOxDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Clean IP Fallback',
      builder: (dialogCtx) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Material(
                color: Ox.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: Ox.hairline),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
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
                              color: Ox.warn.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Ox.warn.withValues(alpha: 0.35)),
                            ),
                            child: Icon(Icons.wifi_find_rounded, color: Ox.warn, size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Direct Connection Failed',
                                  style: Ox.headline(17, weight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Direct connection failed. Do you have a clean Cloudflare IP?',
                                  style: Ox.body(12.5, color: Ox.secondary),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(dialogCtx).pop(),
                            icon: Icon(Icons.close_rounded, color: Ox.muted, size: 20),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: ipCtrl,
                              style: Ox.code(13.5),
                              decoration: InputDecoration(
                                labelText: 'Cloudflare Clean IP',
                                hintText: 'e.g. 104.16.132.229',
                                filled: true,
                                fillColor: Ox.field,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Ox.hairline),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: portCtrl,
                              keyboardType: TextInputType.number,
                              style: Ox.code(13.5),
                              decoration: InputDecoration(
                                labelText: 'Port',
                                hintText: '443',
                                filled: true,
                                fillColor: Ox.field,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: Ox.hairline),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: () {
                          final ip = ipCtrl.text.trim();
                          final port = int.tryParse(portCtrl.text.trim()) ?? 443;
                          if (ip.isEmpty) {
                            OxToast.show(context, 'Enter a valid Clean IP first.', kind: OxToastKind.warn);
                            return;
                          }
                          Navigator.of(dialogCtx).pop();
                          unawaited(widget.controller.connectGuestWithCleanIp(ip, port: port));
                        },
                        icon: const Icon(Icons.bolt_rounded, size: 18),
                        label: const Text('Connect with Clean IP'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(dialogCtx).pop();
                          widget.onOpenScanner();
                        },
                        icon: const Icon(Icons.radar_rounded, size: 18),
                        label: const Text('Find Clean IP / Open IP Scanner'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    ipCtrl.dispose();
    portCtrl.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final pad = MediaQuery.paddingOf(context);
        return Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageTitle(
                    eyebrow: 'SERVERLESS VPN RELAY',
                    title: 'Remote Share',
                    trailing: Pressable(
                      onTap: () => unawaited(showRemoteShareSettingsModal(context, c)),
                      semanticLabel: 'Remote Share Settings',
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: Ox.tileHi,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Ox.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune_rounded, size: 17, color: Ox.link),
                            const SizedBox(width: 7),
                            Text('Settings', style: Ox.body(13, weight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Segmented(
                    options: const <String, String>{
                      'host': 'Host',
                      'guest': 'Guest',
                    },
                    value: _mode,
                    onChanged: (v) => setState(() => _mode = v),
                  ),
                  const SizedBox(height: 18),
                  OxSlideSwitcher(
                    direction: _mode == 'guest' ? 1.0 : -1.0,
                    child: KeyedSubtree(
                      key: ValueKey<String>('rs-$_mode'),
                      child: _mode == 'host' ? _buildHostView(c) : _buildGuestView(c),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHostView(RemoteShareController c) {
    final canStart = c.isMainVpnConnected && !c.isHostActive;
    final healthColor = switch (c.tunnelHealth) {
      RemoteShareTunnelHealth.healthy => Ox.ok,
      RemoteShareTunnelHealth.degraded => Ox.warn,
      RemoteShareTunnelHealth.down => Ox.danger,
      RemoteShareTunnelHealth.unknown => Ox.muted,
    };
    final healthLabel = switch (c.tunnelHealth) {
      RemoteShareTunnelHealth.healthy => 'Healthy',
      RemoteShareTunnelHealth.degraded => 'Degraded',
      RemoteShareTunnelHealth.down => 'Down',
      RemoteShareTunnelHealth.unknown => 'Standby',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!c.isMainVpnConnected)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Ox.warn.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Ox.warn.withValues(alpha: 0.36)),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, color: Ox.warn, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Connect to any VPN route on the Connect tab first. Remote Share works identically across every protocol.',
                    style: Ox.body(13, color: Ox.text),
                  ),
                ),
              ],
            ),
          ),
        OxSection(
          title: 'Host Session',
          icon: Icons.cell_tower_rounded,
          children: [
            OxBlock(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _StageChip(
                        label: '1. Local Core',
                        active: c.hostStage == RemoteShareHostStage.startingCore,
                        done: c.hostStage == RemoteShareHostStage.openingTunnel ||
                            c.hostStage == RemoteShareHostStage.ready,
                      ),
                      const SizedBox(width: 8),
                      _StageChip(
                        label: '2. Tunnel',
                        active: c.hostStage == RemoteShareHostStage.openingTunnel ||
                            c.hostStage == RemoteShareHostStage.reconnecting,
                        done: c.hostStage == RemoteShareHostStage.ready,
                      ),
                      const SizedBox(width: 8),
                      _StageChip(
                        label: '3. Ready',
                        active: c.hostStage == RemoteShareHostStage.ready,
                        done: c.hostStage == RemoteShareHostStage.ready,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (c.hostInviteCode != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Ox.field,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Ox.blue.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ENCRYPTED INVITE CODE',
                                  style: Ox.code(10, weight: FontWeight.w700, color: Ox.link),
                                ),
                                const SizedBox(height: 5),
                                SelectableText(
                                  c.hostInviteCode!,
                                  style: Ox.code(13.5, weight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.icon(
                            onPressed: () {
                              unawaited(Clipboard.setData(ClipboardData(text: c.hostInviteCode!)));
                              OxToast.show(context, 'Invite code copied!', kind: OxToastKind.success);
                            },
                            icon: const Icon(Icons.copy_rounded, size: 16),
                            label: const Text('Copy'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (c.hostError != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(c.hostError!, style: Ox.body(13, color: Ox.danger)),
                    ),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: c.isHostActive
                              ? () => unawaited(c.stopHostSharing())
                              : (canStart ? () => unawaited(c.startHostSharing()) : null),
                          style: FilledButton.styleFrom(
                            backgroundColor: c.isHostActive ? Ox.danger : Ox.blue,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: Icon(
                            c.isHostActive ? Icons.stop_circle_outlined : Icons.play_arrow_rounded,
                            size: 20,
                          ),
                          label: Text(c.isHostActive ? 'Stop Sharing' : 'Start Sharing'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final tileW = constraints.maxWidth < 520
                ? ((constraints.maxWidth - 12) / 2).clamp(130.0, 260.0)
                : 204.0;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _MetricTile(
                  width: tileW,
                  label: 'Connected Users',
              value: '${c.connectedClients.length}${c.settings.host.maxConnectedUsers > 0 ? ' / ${c.settings.host.maxConnectedUsers}' : ''}',
              icon: Icons.people_outline_rounded,
            ),
            _MetricTile(
                  width: tileW,
                  label: 'Uptime',
              value: _formatDuration(c.hostUptime),
              icon: Icons.timer_outlined,
            ),
            _MetricTile(
                  width: tileW,
                  label: 'Auto-Stop',
              value: c.hostRemainingAutoStop != null
                  ? _formatDuration(c.hostRemainingAutoStop!)
                  : RemoteShareHostSettings.formatAutoStopDuration(c.settings.host.autoStopMinutes),
              valueColor: c.hostRemainingAutoStop != null ? Ox.accentHi : null,
              icon: Icons.hourglass_bottom_rounded,
            ),
            _MetricTile(
                  width: tileW,
                  label: 'Traffic',
              value: '↑ ${_formatBytes(c.hostUpBytes)}  ↓ ${_formatBytes(c.hostDownBytes)}',
              icon: Icons.swap_vert_rounded,
            ),
            _MetricTile(
                  width: tileW,
                  label: 'Tunnel Health',
              value: healthLabel,
              valueColor: healthColor,
              icon: Icons.favorite_outline_rounded,
            ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        OxSection(
          title: 'Auto-Stop Timer (${RemoteShareHostSettings.formatAutoStopDuration(c.settings.host.autoStopMinutes)})',
          icon: Icons.schedule_rounded,
          children: [
            OxBlock(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.hostRemainingAutoStop != null
                        ? 'Remote Share will automatically turn off in ${_formatDuration(c.hostRemainingAutoStop!)}.'
                        : 'Set a timer between 5 minutes and 11h 45m to automatically turn off Remote Share.',
                    style: Ox.body(12.5, color: Ox.secondary),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in RemoteShareHostSettings.autoStopPresets)
                        ChoiceChip(
                          label: Text(
                            RemoteShareHostSettings.formatAutoStopDuration(preset),
                            style: Ox.body(
                              11.5,
                              weight: FontWeight.w600,
                              color: c.settings.host.autoStopMinutes == preset ? Colors.white : Ox.secondary,
                            ),
                          ),
                          selected: c.settings.host.autoStopMinutes == preset,
                          selectedColor: Ox.accent,
                          backgroundColor: Ox.field,
                          side: BorderSide(
                            color: c.settings.host.autoStopMinutes == preset ? Ox.accent : Ox.hairline,
                          ),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) => unawaited(c.setHostAutoStopMinutes(preset)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: RemoteShareHostSettings.normalizeAutoStopMinutes(c.settings.host.autoStopMinutes)
                              .toDouble(),
                          min: 5,
                          max: 705,
                          divisions: 140,
                          label: RemoteShareHostSettings.formatAutoStopDuration(c.settings.host.autoStopMinutes),
                          onChanged: (v) {
                            final rounded = ((v / 5).round() * 5).clamp(5, 705);
                            unawaited(c.setHostAutoStopMinutes(rounded));
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        RemoteShareHostSettings.formatAutoStopDuration(c.settings.host.autoStopMinutes),
                        style: Ox.code(12, weight: FontWeight.w700, color: Ox.accentHi),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        OxSection(
          title: 'Connected Clients (${c.connectedClients.length})',
          icon: Icons.devices_rounded,
          children: [
            if (c.connectedClients.isEmpty)
              OxBlock(
                child: Text(
                  c.isHostActive
                      ? 'Waiting for guests to connect with your invite code…'
                      : 'No active sharing session.',
                  style: Ox.body(13.5, color: Ox.secondary),
                ),
              )
            else
              for (final RemoteShareClientInfo client in c.connectedClients)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.person_outline_rounded, color: Ox.link, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(client.ip, style: Ox.code(13.5, weight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(
                              '${client.activeConnections} stream(s) · ↑ ${_formatBytes(client.bytesUp)} · ↓ ${_formatBytes(client.bytesDown)}',
                              style: Ox.body(12, color: Ox.secondary),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          c.kickClient(client.ip);
                          OxToast.show(context, 'Kicked ${client.ip}', kind: OxToastKind.warn);
                        },
                        icon: Icon(Icons.block_rounded, size: 16, color: Ox.danger),
                        label: Text('Kick', style: Ox.body(13, color: Ox.danger, weight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ],
    );
  }

  Widget _buildGuestView(RemoteShareController c) {
    final connected = c.guestStage == RemoteShareGuestStage.connected;
    final busy = c.guestStage == RemoteShareGuestStage.connectingDirect ||
        c.guestStage == RemoteShareGuestStage.verifying ||
        c.guestStage == RemoteShareGuestStage.connectingCleanIp ||
        c.guestStage == RemoteShareGuestStage.stopping;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OxSection(
          title: 'Connect with Invite Code',
          icon: Icons.vpn_key_outlined,
          children: [
            OxBlock(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _codeCtrl,
                    enabled: !connected && !busy,
                    style: Ox.code(13.5),
                    onChanged: c.setGuestInviteCodeInput,
                    decoration: InputDecoration(
                      labelText: 'Remote Share Code (RS-...)',
                      hintText: 'Paste invite code from Host',
                      filled: true,
                      fillColor: Ox.field,
                      suffixIcon: IconButton(
                        tooltip: 'Paste from Clipboard',
                        onPressed: connected || busy
                            ? null
                            : () async {
                                final data = await Clipboard.getData(Clipboard.kTextPlain);
                                final txt = data?.text?.trim() ?? '';
                                if (txt.isNotEmpty) {
                                  _codeCtrl.text = txt;
                                  c.setGuestInviteCodeInput(txt);
                                }
                              },
                        icon: Icon(Icons.content_paste_rounded, color: Ox.link, size: 18),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Ox.hairline),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (c.guestError != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(c.guestError!, style: Ox.body(13, color: Ox.danger)),
                    ),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: busy
                              ? null
                              : (connected
                                  ? () => unawaited(c.stopGuest())
                                  : () => unawaited(c.connectGuest(codeOverride: _codeCtrl.text))),
                          style: FilledButton.styleFrom(
                            backgroundColor: connected ? Ox.danger : Ox.blue,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          icon: Icon(
                            connected ? Icons.power_settings_new_rounded : Icons.bolt_rounded,
                            size: 20,
                          ),
                          label: Text(
                            busy
                                ? c.guestStage.label
                                : (connected ? 'Disconnect' : 'Connect'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: widget.onOpenScanner,
                        icon: const Icon(Icons.radar_rounded, size: 18),
                        label: const Text('IP Scanner'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final tileW = constraints.maxWidth < 520
                ? ((constraints.maxWidth - 10) / 2).clamp(130.0, 260.0)
                : 204.0;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _MetricTile(
                  width: tileW,
                  label: 'Status',
                  value: c.guestStage.label,
                  valueColor: connected ? Ox.ok : (c.guestStage == RemoteShareGuestStage.error ? Ox.danger : Ox.text),
                  icon: Icons.shield_outlined,
                ),
                _MetricTile(
                  width: tileW,
                  label: 'Real Latency',
                  value: c.guestLatencyMs != null ? '${c.guestLatencyMs} ms' : '—',
                  icon: Icons.speed_rounded,
                ),
                _MetricTile(
                  width: tileW,
                  label: 'Route',
                  value: c.guestActiveCleanIp != null
                      ? 'Clean IP (${c.guestActiveCleanIp}:${c.guestActiveCleanPort})'
                      : (connected ? 'Direct Cloudflare' : '—'),
                  icon: Icons.route_rounded,
                ),
                _MetricTile(
                  width: tileW,
                  label: 'Local Proxy',
                  value: c.guestLocalPort != null ? '127.0.0.1:${c.guestLocalPort}' : '—',
                  icon: Icons.lan_outlined,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _StageChip extends StatelessWidget {
  const _StageChip({required this.label, required this.active, required this.done});

  final String label;
  final bool active;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final color = done ? Ox.ok : (active ? Ox.link : Ox.tertiary);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.36)),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                done ? Icons.check_circle_outline_rounded : Icons.radio_button_unchecked_rounded,
                size: 14,
                color: color,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: Ox.body(12, weight: FontWeight.w600, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
    this.valueColor,
    this.width = 204,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? valueColor;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: OxTile(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: Ox.link),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Ox.body(12, color: Ox.secondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Ox.code(14, weight: FontWeight.w700, color: valueColor ?? Ox.text),
            ),
          ],
        ),
      ),
    );
  }
}
