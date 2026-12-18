import 'dart:async';

import 'package:flutter/material.dart';

import '../core/remote_share_controller.dart';
import '../core/remote_share_settings.dart';
import 'theme.dart';
import 'widgets/motion.dart';
import 'widgets/ox_toast.dart';
import 'widgets/section.dart';

/// Opens the dedicated Pro Remote Share Settings modal (Host + Guest settings with Reset to Defaults).
Future<void> showRemoteShareSettingsModal(
  BuildContext context,
  RemoteShareController controller,
) {
  return showOxDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Remote Share Settings',
    builder: (dialogCtx) => _RemoteShareSettingsDialog(controller: controller),
  );
}

class _RemoteShareSettingsDialog extends StatefulWidget {
  const _RemoteShareSettingsDialog({required this.controller});

  final RemoteShareController controller;

  @override
  State<_RemoteShareSettingsDialog> createState() => _RemoteShareSettingsDialogState();
}

class _RemoteShareSettingsDialogState extends State<_RemoteShareSettingsDialog> {
  String _tab = 'host';
  late RemoteShareSettings _draft;

  late final TextEditingController _hostDnsCtrl;
  late final TextEditingController _bwCtrl;
  late final TextEditingController _quotaCtrl;
  late final TextEditingController _cleanIpCtrl;
  late final TextEditingController _cleanPortCtrl;
  late final TextEditingController _fragLenCtrl;
  late final TextEditingController _fragIntCtrl;
  late final TextEditingController _guestDnsCtrl;
  late final TextEditingController _timeoutCtrl;
  late final TextEditingController _healthUrlCtrl;

  @override
  void initState() {
    super.initState();
    _draft = widget.controller.settings;
    _hostDnsCtrl = TextEditingController(text: _draft.host.customDnsServer);
    _bwCtrl = TextEditingController(text: _draft.host.bandwidthLimitMbps.toString());
    _quotaCtrl = TextEditingController(text: _draft.host.dataQuotaMb.toString());
    _cleanIpCtrl = TextEditingController(text: _draft.guest.defaultCleanIp);
    _cleanPortCtrl = TextEditingController(text: _draft.guest.defaultCleanPort.toString());
    _fragLenCtrl = TextEditingController(text: _draft.guest.fragmentLength);
    _fragIntCtrl = TextEditingController(text: _draft.guest.fragmentInterval);
    _guestDnsCtrl = TextEditingController(text: _draft.guest.customDns);
    _timeoutCtrl = TextEditingController(text: _draft.guest.connectionTimeoutSec.toString());
    _healthUrlCtrl = TextEditingController(text: _draft.guest.healthCheckUrl);
  }

  @override
  void dispose() {
    _hostDnsCtrl.dispose();
    _bwCtrl.dispose();
    _quotaCtrl.dispose();
    _cleanIpCtrl.dispose();
    _cleanPortCtrl.dispose();
    _fragLenCtrl.dispose();
    _fragIntCtrl.dispose();
    _guestDnsCtrl.dispose();
    _timeoutCtrl.dispose();
    _healthUrlCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromDraft() {
    _hostDnsCtrl.text = _draft.host.customDnsServer;
    _bwCtrl.text = _draft.host.bandwidthLimitMbps.toString();
    _quotaCtrl.text = _draft.host.dataQuotaMb.toString();
    _cleanIpCtrl.text = _draft.guest.defaultCleanIp;
    _cleanPortCtrl.text = _draft.guest.defaultCleanPort.toString();
    _fragLenCtrl.text = _draft.guest.fragmentLength;
    _fragIntCtrl.text = _draft.guest.fragmentInterval;
    _guestDnsCtrl.text = _draft.guest.customDns;
    _timeoutCtrl.text = _draft.guest.connectionTimeoutSec.toString();
    _healthUrlCtrl.text = _draft.guest.healthCheckUrl;
  }

  Future<void> _save() async {
    final next = _draft.copyWith(
      host: _draft.host.copyWith(
        customDnsServer: _hostDnsCtrl.text.trim(),
        bandwidthLimitMbps: int.tryParse(_bwCtrl.text.trim()) ?? _draft.host.bandwidthLimitMbps,
        dataQuotaMb: int.tryParse(_quotaCtrl.text.trim()) ?? _draft.host.dataQuotaMb,
      ),
      guest: _draft.guest.copyWith(
        defaultCleanIp: _cleanIpCtrl.text.trim(),
        defaultCleanPort: int.tryParse(_cleanPortCtrl.text.trim()) ?? _draft.guest.defaultCleanPort,
        fragmentLength: _fragLenCtrl.text.trim(),
        fragmentInterval: _fragIntCtrl.text.trim(),
        customDns: _guestDnsCtrl.text.trim(),
        connectionTimeoutSec: int.tryParse(_timeoutCtrl.text.trim()) ?? _draft.guest.connectionTimeoutSec,
        healthCheckUrl: _healthUrlCtrl.text.trim(),
      ),
    );
    await widget.controller.updateSettings(next);
    if (!mounted) return;
    OxToast.show(context, 'Remote Share settings saved.', kind: OxToastKind.success);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620, maxHeight: 700),
            child: Material(
              color: Ox.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: Ox.hairline),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, color: Ox.link, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Remote Share Settings',
                            style: Ox.headline(18, weight: FontWeight.w700),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _draft = RemoteShareSettings.defaults();
                              _syncControllersFromDraft();
                            });
                            OxToast.show(context, 'Reset to defaults (tap Save to apply).', kind: OxToastKind.info);
                          },
                          child: Text('Reset to Defaults', style: Ox.body(12.5, color: Ox.warn)),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(Icons.close_rounded, color: Ox.muted, size: 20),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Segmented(
                      options: const <String, String>{
                        'host': 'Host Settings',
                        'guest': 'Guest Settings',
                      },
                      value: _tab,
                      onChanged: (v) => setState(() => _tab = v),
                    ),
                  ),
                  Divider(height: 1, color: Ox.hairlineSoft),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: _tab == 'host' ? _buildHostForm() : _buildGuestForm(),
                    ),
                  ),
                  Divider(height: 1, color: Ox.hairlineSoft),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: () => unawaited(_save()),
                          icon: const Icon(Icons.check_rounded, size: 17),
                          label: const Text('Save Settings'),
                        ),
                      ],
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

  Widget _buildHostForm() {
    final h = _draft.host;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rowSlider(
          label: 'Max Connected Users (0 = Unlimited)',
          valueLabel: h.maxConnectedUsers == 0 ? 'Unlimited' : '${h.maxConnectedUsers}',
          value: h.maxConnectedUsers.toDouble().clamp(0, 20),
          min: 0,
          max: 20,
          divisions: 20,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(host: h.copyWith(maxConnectedUsers: v.round()))),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Ox.field,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Ox.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Auto-Stop Timer (5m – 11h 45m)',
                      style: Ox.body(13.5, weight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    RemoteShareHostSettings.formatAutoStopDuration(h.autoStopMinutes),
                    style: Ox.code(12.5, weight: FontWeight.w700, color: h.autoStopMinutes > 0 ? Ox.accentHi : Ox.secondary),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in RemoteShareHostSettings.autoStopPresets)
                    ChoiceChip(
                      label: Text(
                        RemoteShareHostSettings.formatAutoStopDuration(preset),
                        style: Ox.body(11.5, weight: FontWeight.w600, color: h.autoStopMinutes == preset ? Colors.white : Ox.secondary),
                      ),
                      selected: h.autoStopMinutes == preset,
                      selectedColor: Ox.accent,
                      backgroundColor: Ox.surface,
                      side: BorderSide(color: h.autoStopMinutes == preset ? Ox.accent : Ox.hairline),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _draft = _draft.copyWith(host: h.copyWith(autoStopMinutes: preset))),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Slider(
                value: RemoteShareHostSettings.normalizeAutoStopMinutes(h.autoStopMinutes).toDouble(),
                min: 5,
                max: 705,
                divisions: 140,
                label: RemoteShareHostSettings.formatAutoStopDuration(h.autoStopMinutes),
                onChanged: (v) {
                  final rounded = ((v / 5).round() * 5).clamp(5, 705);
                  setState(() => _draft = _draft.copyWith(host: h.copyWith(autoStopMinutes: rounded)));
                },
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Min 5m · Max 11h 45m', style: Ox.body(11, color: Ox.muted)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: RemoteShareHostSettings.normalizeAutoStopMinutes(h.autoStopMinutes) <= 5
                            ? null
                            : () {
                                final cur = RemoteShareHostSettings.normalizeAutoStopMinutes(h.autoStopMinutes);
                                final next = (cur - 5).clamp(5, 705);
                                setState(() => _draft = _draft.copyWith(host: h.copyWith(autoStopMinutes: next)));
                              },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text('-5m', style: Ox.code(11)),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: RemoteShareHostSettings.normalizeAutoStopMinutes(h.autoStopMinutes) >= 705
                            ? null
                            : () {
                                final cur = RemoteShareHostSettings.normalizeAutoStopMinutes(h.autoStopMinutes);
                                final next = (cur + 5).clamp(5, 705);
                                setState(() => _draft = _draft.copyWith(host: h.copyWith(autoStopMinutes: next)));
                              },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text('+5m', style: Ox.code(11)),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('UDP Forwarding', style: Ox.body(14, weight: FontWeight.w500)),
          value: h.udpForwarding,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(host: h.copyWith(udpForwarding: v))),
        ),
        _dropdownRow<RemoteShareHostDnsStrategy>(
          label: 'Host DNS Strategy',
          value: h.dnsStrategy,
          items: {for (final e in RemoteShareHostDnsStrategy.values) e: e.label},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(host: h.copyWith(dnsStrategy: v))),
        ),
        const SizedBox(height: 10),
        _textField('Custom Host DNS Server', _hostDnsCtrl, hint: 'https://1.1.1.1/dns-query'),
        const SizedBox(height: 12),
        _dropdownRow<RemoteShareTunnelProtocol>(
          label: 'Cloudflared Protocol',
          value: h.tunnelProtocol,
          items: {for (final e in RemoteShareTunnelProtocol.values) e: e.label},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(host: h.copyWith(tunnelProtocol: v))),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Auto-Reconnect Tunnel', style: Ox.body(14, weight: FontWeight.w500)),
          value: h.autoReconnectTunnel,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(host: h.copyWith(autoReconnectTunnel: v))),
        ),
        Row(
          children: [
            Expanded(child: _textField('Bandwidth Limit (Mbps, 0=Off)', _bwCtrl, numeric: true)),
            const SizedBox(width: 10),
            Expanded(child: _textField('Session Quota (MB, 0=Off)', _quotaCtrl, numeric: true)),
          ],
        ),
        const SizedBox(height: 12),
        _dropdownRow<String>(
          label: 'Log Level',
          value: h.logLevel,
          items: {for (final l in RemoteShareHostSettings.logLevels) l: l.toUpperCase()},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(host: h.copyWith(logLevel: v))),
        ),
      ],
    );
  }

  Widget _buildGuestForm() {
    final g = _draft.guest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Always Use Clean IP (Skip Direct Attempt)', style: Ox.body(14, weight: FontWeight.w500)),
          value: g.alwaysUseCleanIp,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(alwaysUseCleanIp: v))),
        ),
        Row(
          children: [
            Expanded(flex: 3, child: _textField('Default Clean IP', _cleanIpCtrl, hint: '104.16.132.229')),
            const SizedBox(width: 10),
            Expanded(child: _textField('Port', _cleanPortCtrl, numeric: true)),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Show Clean IP Modal on Direct Fail', style: Ox.body(14, weight: FontWeight.w500)),
          value: g.showCleanIpModalOnFail,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(showCleanIpModalOnFail: v))),
        ),
        Divider(height: 22, color: Ox.hairlineSoft),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Anti-DPI Fragment', style: Ox.body(14, weight: FontWeight.w600)),
          value: g.fragmentEnabled,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(fragmentEnabled: v))),
        ),
        if (g.fragmentEnabled) ...[
          _dropdownRow<String>(
            label: 'Fragment Packets',
            value: RemoteShareGuestSettings.fragmentPacketChoices.contains(g.fragmentPackets)
                ? g.fragmentPackets
                : 'tlshello',
            items: {for (final p in RemoteShareGuestSettings.fragmentPacketChoices) p: p},
            onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(fragmentPackets: v))),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _textField('Length (e.g. 10-20)', _fragLenCtrl)),
              const SizedBox(width: 10),
              Expanded(child: _textField('Interval ms (e.g. 10-20)', _fragIntCtrl)),
            ],
          ),
        ],
        Divider(height: 22, color: Ox.hairlineSoft),
        _dropdownRow<String>(
          label: 'uTLS Fingerprint',
          value: g.utlsFingerprint,
          items: {for (final f in RemoteShareGuestSettings.utlsChoices) f: f},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(utlsFingerprint: v))),
        ),
        const SizedBox(height: 10),
        _dropdownRow<String>(
          label: 'ALPN',
          value: g.alpn,
          items: {for (final a in RemoteShareGuestSettings.alpnChoices) a: a},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(alpn: v))),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Allow Insecure TLS (Not Recommended)', style: Ox.body(14, color: Ox.warn)),
          value: g.allowInsecure,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(allowInsecure: v))),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Enable Multiplexing (Mux)', style: Ox.body(14, weight: FontWeight.w500)),
          value: g.muxEnabled,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(muxEnabled: v))),
        ),
        if (g.muxEnabled)
          _rowSlider(
            label: 'Mux Concurrency',
            valueLabel: '${g.muxConcurrency}',
            value: g.muxConcurrency.toDouble().clamp(1, 32),
            min: 1,
            max: 32,
            divisions: 31,
            onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(muxConcurrency: v.round()))),
          ),
        Divider(height: 22, color: Ox.hairlineSoft),
        _dropdownRow<RemoteShareGuestConnectionMode>(
          label: 'Connection Mode',
          value: g.connectionMode,
          items: {for (final m in RemoteShareGuestConnectionMode.values) m: m.label},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(connectionMode: v))),
        ),
        const SizedBox(height: 10),
        _dropdownRow<RemoteShareGuestDnsMode>(
          label: 'Guest DNS Mode',
          value: g.dnsMode,
          items: {for (final m in RemoteShareGuestDnsMode.values) m: m.label},
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(dnsMode: v))),
        ),
        const SizedBox(height: 10),
        _textField('Custom Guest DNS', _guestDnsCtrl, hint: 'https://1.1.1.1/dns-query'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Bypass LAN & Local IPs', style: Ox.body(14, weight: FontWeight.w500)),
          value: g.bypassLan,
          onChanged: (v) => setState(() => _draft = _draft.copyWith(guest: g.copyWith(bypassLan: v))),
        ),
        Row(
          children: [
            Expanded(child: _textField('Timeout (sec)', _timeoutCtrl, numeric: true)),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: _textField('Health Check URL', _healthUrlCtrl)),
          ],
        ),
      ],
    );
  }

  Widget _textField(String label, TextEditingController ctrl, {String? hint, bool numeric = false}) {
    return TextField(
      controller: ctrl,
      keyboardType: numeric ? TextInputType.number : TextInputType.text,
      style: Ox.code(13),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: Ox.field,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: Ox.hairline),
        ),
      ),
    );
  }

  Widget _dropdownRow<T>({
    required String label,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) {
    return Row(
      children: [
        Expanded(child: Text(label, style: Ox.body(13.5, weight: FontWeight.w500))),
        DropdownButton<T>(
          value: value,
          dropdownColor: Ox.tileHi,
          items: items.entries
              .map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value, style: Ox.body(13))))
              .toList(growable: false),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _rowSlider({
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: Ox.body(13.5, weight: FontWeight.w500))),
            Text(valueLabel, style: Ox.code(13, color: Ox.link, weight: FontWeight.w700)),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
