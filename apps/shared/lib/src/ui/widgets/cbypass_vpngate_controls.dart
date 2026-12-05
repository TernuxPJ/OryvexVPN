import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/vpngate_directory.dart';
import '../theme.dart';
import 'motion.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// Compact CBypass (userspace DPI desync) strategy selector on Connect page.
class CbypassControls extends StatelessWidget {
  const CbypassControls({super.key, required this.controller});

  final CoreController controller;

  static const _modes = <String, String>{
    'balanced': 'Balanced (Disorder + TLS)',
    'aggressive': 'Aggressive (Split + Disorder)',
    'deep': 'Deep Fake (TTL 8 + Disorder)',
  };

  @override
  Widget build(BuildContext context) {
    final current = controller.settings.cbypassStrategy;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 17, color: Ox.link),
              const SizedBox(width: 8),
              Expanded(
                child: Text('CBypass DPI Desync Strategy', style: Ox.body(14, weight: FontWeight.w600)),
              ),
              Text('Userspace SOCKS5', style: Ox.code(11, color: Ox.secondary)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _modes.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: current == e.key,
                  onSelected: (_) => controller.updateSettings((x) => x.cbypassStrategy = e.key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact VPNGate volunteer relay country & city/node picker on Connect page.
class VpnGatePicker extends StatefulWidget {
  const VpnGatePicker({super.key, required this.controller});

  final CoreController controller;

  @override
  State<VpnGatePicker> createState() => _VpnGatePickerState();
}

class _VpnGatePickerState extends State<VpnGatePicker> {
  final ScrollController _stripCtrl = ScrollController();
  List<VpnGateCountry> _countries = const <VpnGateCountry>[];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _stripCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      if (!force) {
        final cached = await VpnGateDirectory.loadCached();
        if (cached.isNotEmpty && mounted) setState(() => _countries = cached);
      }
      final s = widget.controller.settings;
      final relay = s.vpngateRelayEnabled ? s.vpngateRelayUrl.trim() : '';
      final fresh = await VpnGateDirectory.refresh(relayUrl: relay);
      if (fresh.isNotEmpty && mounted) setState(() => _countries = fresh);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openNodesModal(BuildContext context, VpnGateCountry country) async {
    final res = await showOxDialog<({String city, String ip})>(
      context: context,
      builder: (_) => _VpnGateNodesModal(
        country: country,
        selectedCity: widget.controller.settings.vpngateCity,
        selectedIp: widget.controller.settings.vpngateNodeIp,
      ),
    );
    if (res == null) return;
    widget.controller.updateSettings((x) {
      x.vpngateCountry = country.code;
      x.vpngateCity = res.city;
      x.vpngateNodeIp = res.ip;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final chosenCc = s.vpngateCountry.trim().toLowerCase();
    final isAuto = chosenCc.isEmpty || chosenCc == 'auto';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.public_rounded, size: 17, color: Ox.link),
              const SizedBox(width: 8),
              Expanded(
                child: Text('VPNGate Exit Relay', style: Ox.body(14, weight: FontWeight.w600)),
              ),
              IconButton(
                tooltip: 'Refresh VPNGate nodes',
                onPressed: _loading ? null : () => _load(force: true),
                icon: Icon(Icons.refresh_rounded, size: 18, color: Ox.secondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent && _stripCtrl.hasClients) {
                  final delta = event.scrollDelta.dy != 0 ? event.scrollDelta.dy : event.scrollDelta.dx;
                  final target = (_stripCtrl.offset + delta).clamp(0.0, _stripCtrl.position.maxScrollExtent);
                  _stripCtrl.jumpTo(target);
                }
              },
              child: ListView(
                controller: _stripCtrl,
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('Auto (Fastest)'),
                      selected: isAuto,
                      onSelected: (_) => widget.controller.updateSettings((x) {
                        x.vpngateCountry = '';
                        x.vpngateCity = '';
                        x.vpngateNodeIp = '';
                      }),
                    ),
                  ),
                  for (final c in _countries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: CountryFlag(code: c.code, size: 16, selected: chosenCc == c.code),
                        label: Text('${c.name} (${c.count})'),
                        selected: chosenCc == c.code,
                        onSelected: (_) => _openNodesModal(context, c),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isAuto
                ? 'Active: Automatic fastest VPNGate relay (${_countries.fold<int>(0, (a, b) => a + b.count)} live nodes)'
                : 'Active: ${chosenCc.toUpperCase()}${s.vpngateCity.isNotEmpty ? " · ${s.vpngateCity}" : ""}${s.vpngateNodeIp.isNotEmpty ? " · ${s.vpngateNodeIp}" : ""}',
            style: Ox.body(11.5, color: Ox.secondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.cloud_done_outlined, size: 15, color: Ox.secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text('Personal VPNGate Relay (Worker)', style: Ox.body(12.5, weight: FontWeight.w500)),
              ),
              Switch(
                value: s.vpngateRelayEnabled,
                onChanged: (v) => widget.controller.updateSettings((x) => x.vpngateRelayEnabled = v),
              ),
            ],
          ),
          if (s.vpngateRelayEnabled) ...[
            const SizedBox(height: 6),
            TextFormField(
              initialValue: s.vpngateRelayUrl,
              style: Ox.code(12, color: Ox.text),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'https://your-vpngate-relay.workers.dev',
                hintStyle: Ox.code(11.5, color: Ox.tertiary),
                filled: true,
                fillColor: Ox.field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Ox.hairlineSoft),
                ),
              ),
              onChanged: (v) => widget.controller.updateSettings((x) => x.vpngateRelayUrl = v.trim()),
            ),
          ],

        ],
      ),
    );
  }
}

class _VpnGateNodesModal extends StatefulWidget {
  const _VpnGateNodesModal({
    required this.country,
    required this.selectedCity,
    required this.selectedIp,
  });

  final VpnGateCountry country;
  final String selectedCity;
  final String selectedIp;

  @override
  State<_VpnGateNodesModal> createState() => _VpnGateNodesModalState();
}

class _VpnGateNodesModalState extends State<_VpnGateNodesModal> {
  String _cityFilter = '';

  @override
  void initState() {
    super.initState();
    _cityFilter = widget.selectedCity;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final country = widget.country;
    final nodes = _cityFilter.isEmpty
        ? country.nodes
        : country.nodes.where((n) => (n.city.isNotEmpty ? n.city : n.region) == _cityFilter).toList();

    return Dialog(
      backgroundColor: Ox.card,
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Ox.hairlineSoft),
      ),
      child: SizedBox(
        width: size.width < 580 ? size.width - 36 : 520,
        height: size.height < 720 ? size.height - 60 : 600,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 10),
              child: Row(
                children: [
                  CountryFlag(code: country.code, size: 28, selected: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(country.name, style: Ox.headline(19, weight: FontWeight.w600)),
                        Text(
                          '${country.count} live VPNGate relays · max ${country.maxMbps} Mbps',
                          style: Ox.body(12.5, color: Ox.secondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: Ox.secondary),
                  ),
                ],
              ),
            ),
            if (country.cities.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('All (${country.nodes.length})'),
                        selected: _cityFilter.isEmpty,
                        onSelected: (_) => setState(() => _cityFilter = ''),
                      ),
                    ),
                    for (final city in country.cities)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(city),
                          selected: _cityFilter == city,
                          onSelected: (_) => setState(() => _cityFilter = city),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: nodes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, i) {
                  final n = nodes[i];
                  final isSel = widget.selectedIp == n.ip;
                  return Material(
                    color: isSel ? Ox.blue.withValues(alpha: 0.14) : Ox.field,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop((
                        city: n.city.isNotEmpty ? n.city : n.region,
                        ip: n.ip,
                      )),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isSel ? Ox.blueCta : Ox.hairlineSoft),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(n.locationLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Ox.body(13.5, weight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${n.ip}:${n.port} · ${n.proto.toUpperCase()} · ${n.ping} ms',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Ox.code(11.5, color: Ox.secondary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${n.speedMbps} Mbps', style: Ox.code(11.5, color: Ox.link)),
                                if (isSel) const Icon(Icons.check_circle_rounded, size: 16, color: Ox.blue),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
