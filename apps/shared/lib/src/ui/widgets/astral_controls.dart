import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// Bundled Astral exit regions (25 core countries + Automatic fastest nearby).
const Map<String, String> astralCountries = <String, String>{
  'at': 'Austria',
  'au': 'Australia',
  'be': 'Belgium',
  'ca': 'Canada',
  'ch': 'Switzerland',
  'cz': 'Czechia',
  'de': 'Germany',
  'dk': 'Denmark',
  'es': 'Spain',
  'fi': 'Finland',
  'fr': 'France',
  'gb': 'United Kingdom',
  'id': 'Indonesia',
  'ie': 'Ireland',
  'in': 'India',
  'it': 'Italy',
  'jp': 'Japan',
  'nl': 'Netherlands',
  'no': 'Norway',
  'pl': 'Poland',
  'ro': 'Romania',
  'rs': 'Serbia',
  'se': 'Sweden',
  'sg': 'Singapore',
  'us': 'United States',
};

const List<String> astralRecommended = <String>[
  'de', 'nl', 'us', 'fr', 'gb', 'ca', 'se', 'sg', 'jp', 'au',
];

String astralCountryLabel(String code) {
  final c = code.trim().toLowerCase();
  if (c.isEmpty || c == 'auto') return 'Automatic (Fastest)';
  return astralCountries[c] ?? c.toUpperCase();
}

/// Compact Astral exit country picker shown on the Main Connect screen.
class AstralExitPicker extends StatefulWidget {
  const AstralExitPicker({super.key, required this.controller});

  final CoreController controller;

  @override
  State<AstralExitPicker> createState() => _AstralExitPickerState();
}

class _AstralExitPickerState extends State<AstralExitPicker> {
  final ScrollController _stripCtrl = ScrollController();

  @override
  void dispose() {
    _stripCtrl.dispose();
    super.dispose();
  }

  void _nudge(double delta) {
    if (!_stripCtrl.hasClients) return;
    final next = (_stripCtrl.offset + delta).clamp(0.0, _stripCtrl.position.maxScrollExtent);
    _stripCtrl.animateTo(next, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  void _pickCountry(String code) {
    widget.controller.updateSettings((x) {
      x.astralExitCountry = code;
      if (code.trim().length == 2 && x.astralExitMode == 'carrier') {
        x.astralExitMode = 'chain';
      }
    });
  }

  Future<void> _openAllCountries(BuildContext context) async {
    final current = widget.controller.settings.astralExitCountry;
    final chosen = await showOxDialog<String>(
      context: context,
      builder: (_) => _AstralCountryModal(selected: current),
    );
    if (chosen != null) {
      _pickCountry(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final chosen = s.astralExitCountry.trim().toLowerCase();
    final isAuto = chosen.isEmpty || chosen == 'auto';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.public_rounded, size: 16, color: Ox.link),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Astral Exit Region',
                  style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.text),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _openAllCountries(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Ox.blueWash,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Ox.blue.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    'All ${astralCountries.length} Countries',
                    style: Ox.body(11.5, weight: FontWeight.w600, color: Ox.link),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: Row(
              children: [
                _MiniArrow(icon: Icons.chevron_left_rounded, onTap: () => _nudge(-200)),
                const SizedBox(width: 6),
                Expanded(
                  child: Listener(
                    onPointerSignal: (event) {
                      if (event is PointerScrollEvent && _stripCtrl.hasClients) {
                        final delta = event.scrollDelta.dy != 0 ? event.scrollDelta.dy : event.scrollDelta.dx;
                        final target = (_stripCtrl.offset + delta).clamp(0.0, _stripCtrl.position.maxScrollExtent);
                        _stripCtrl.jumpTo(target);
                      }
                    },
                    child: SingleChildScrollView(
                      controller: _stripCtrl,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _AstralRegionChip(
                            label: 'Auto',
                            selected: isAuto,
                            icon: Icons.auto_awesome_rounded,
                            onTap: () => _pickCountry(''),
                          ),
                          for (final cc in astralRecommended) ...[
                            const SizedBox(width: 6),
                            _AstralRegionChip(
                              code: cc,
                              label: astralCountries[cc] ?? cc.toUpperCase(),
                              selected: chosen == cc,
                              onTap: () => _pickCountry(cc),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _MiniArrow(icon: Icons.chevron_right_rounded, onTap: () => _nudge(200)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Active exit: ${astralCountryLabel(chosen)} · Mode: ${_exitModeLabel(s.astralExitMode)}',
            style: Ox.body(11.5, color: Ox.secondary),
          ),
        ],
      ),
    );
  }
}

String _exitModeLabel(String mode) => switch (mode) {
      'direct' => 'Astral Direct',
      'carrier' => 'Carrier Only',
      _ => 'Chained over Carrier',
    };

class _MiniArrow extends StatelessWidget {
  const _MiniArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: Ox.tile,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Ox.hairline),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 16, color: Ox.secondary),
      ),
    );
  }
}

class _AstralRegionChip extends StatelessWidget {
  const _AstralRegionChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.code,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? code;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: AnimatedContainer(
        duration: Ox.fast,
        curve: Ox.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? Ox.blue : Ox.tile,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? Ox.blueSoft : Ox.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: selected ? Colors.white : Ox.link),
              const SizedBox(width: 5),
            ] else if (code != null) ...[
              CountryFlag(code: code!, size: 15),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: Ox.body(12, weight: FontWeight.w600, color: selected ? Colors.white : Ox.text),
            ),
          ],
        ),
      ),
    );
  }
}

class _AstralCountryModal extends StatefulWidget {
  const _AstralCountryModal({required this.selected});

  final String selected;

  @override
  State<_AstralCountryModal> createState() => _AstralCountryModalState();
}

class _AstralCountryModalState extends State<_AstralCountryModal> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final entries = astralCountries.entries.where((e) {
      if (q.isEmpty) return true;
      return e.key.contains(q) || e.value.toLowerCase().contains(q);
    }).toList();

    return Dialog(
      backgroundColor: Ox.tile,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Ox.hairline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 18, color: Ox.link),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Astral Exit Countries', style: Ox.headline(18)),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: Ox.secondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                style: Ox.body(13.5, color: Ox.text),
                decoration: InputDecoration(
                  hintText: 'Search country or code (e.g. Germany, US)…',
                  prefixIcon: Icon(Icons.search_rounded, size: 18, color: Ox.secondary),
                  filled: true,
                  fillColor: Ox.field,
                  isDense: true,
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
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).pop(''),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: widget.selected.isEmpty ? Ox.blueWash : Ox.field,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: widget.selected.isEmpty ? Ox.blue : Ox.hairline,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 18, color: Ox.link),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Automatic (Fastest Nearby)', style: Ox.body(13.5, weight: FontWeight.w600)),
                            Text('Picks the quickest available Astral region automatically', style: Ox.body(11.5, color: Ox.secondary)),
                          ],
                        ),
                      ),
                      if (widget.selected.isEmpty) const Icon(Icons.check_circle_rounded, size: 18, color: Ox.blue),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final e = entries[i];
                    final sel = widget.selected == e.key;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop(e.key),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: sel ? Ox.blueWash : Ox.field,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: sel ? Ox.blue : Ox.hairlineSoft),
                        ),
                        child: Row(
                          children: [
                            CountryFlag(code: e.key, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(e.value, style: Ox.body(13.5, weight: FontWeight.w600)),
                            ),
                            Text(e.key.toUpperCase(), style: Ox.code(11.5, color: Ox.secondary)),
                            if (sel) ...[
                              const SizedBox(width: 8),
                              const Icon(Icons.check_circle_rounded, size: 17, color: Ox.blue),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Complete Astral settings section mirroring every tuning option from the adaptive stealth core.
class AstralSettingsSection extends StatelessWidget {
  const AstralSettingsSection({super.key, required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final s = controller.settings;
    void set(void Function(CoreSettings x) edit) => controller.updateSettings(edit);

    return OxSection(
      title: 'Astral Core & Exit Routing',
      icon: Icons.auto_awesome_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: AstralExitPicker(controller: controller),
        ),
        _SettingPillRow(
          title: 'Routing Mode',
          subtitle: 'Chain Astral over outer carrier for censored networks, run direct, or carrier only.',
          value: s.astralExitMode,
          options: const <String, String>{
            'chain': 'Chained',
            'direct': 'Direct',
            'carrier': 'Carrier Only',
          },
          onChanged: (v) => set((x) => x.astralExitMode = v),
        ),
        _SettingPillRow(
          title: 'Outer Carrier Transport',
          subtitle: 'Outer tunnel carrying Astral traffic when Chained mode is active.',
          value: s.astralOuterTransport,
          options: const <String, String>{
            'auto': 'Auto',
            'masque-h2': 'MASQUE H2',
            'masque-h3': 'MASQUE H3',
            'wg': 'WireGuard',
          },
          onChanged: (v) => set((x) => x.astralOuterTransport = v),
        ),
        _SettingPillRow(
          title: 'Protocol Ladder Strategy',
          subtitle: 'Controls domain-fronted CDN fallback vs fast direct TLS/SSH handshakes.',
          value: s.astralStrategy,
          options: const <String, String>{
            'auto': 'Auto Ladder',
            'fronted': 'CDN Fronted',
            'fast_direct': 'Fast Direct',
            'chainable': 'Chainable',
          },
          onChanged: (v) => set((x) => x.astralStrategy = v),
        ),
        _SettingPillRow(
          title: 'Obfuscation Profile',
          subtitle: 'Reshapes initial handshake packets to evade deep packet inspection.',
          value: s.astralObfuscation,
          options: const <String, String>{
            'off': 'Off',
            'light': 'Light',
            'balanced': 'Balanced',
            'aggressive': 'Aggressive',
          },
          onChanged: (v) => set((x) => x.astralObfuscation = v),
        ),
        _SettingPillRow(
          title: 'HTTP/2 Fragmentation',
          subtitle: 'Splits TLS ClientHello across frames when carrier runs on HTTP/2.',
          value: s.astralH2Fragment,
          options: const <String, String>{
            'auto': 'Auto',
            'on': 'On',
            'off': 'Off',
          },
          onChanged: (v) => set((x) => x.astralH2Fragment = v),
        ),
        _SettingPillRow(
          title: 'TLS ClientHello Fingerprint',
          subtitle: 'Selects browser or mobile TLS ClientHello signature.',
          value: s.astralH2Fingerprint,
          options: const <String, String>{
            'default': 'Default',
            'chrome': 'Chrome',
            'firefox': 'Firefox',
            'safari': 'Safari',
            'android': 'Android',
            'random': 'Random',
          },
          onChanged: (v) => set((x) => x.astralH2Fingerprint = v),
        ),
        _SettingPillRow(
          title: 'Carrier IP Family',
          subtitle: 'Preferred IP version for outer carrier endpoints.',
          value: s.astralIpVersion,
          options: const <String, String>{
            'auto': 'Auto',
            'v4': 'IPv4',
            'v6': 'IPv6',
            'both': 'Dual',
          },
          onChanged: (v) => set((x) => x.astralIpVersion = v),
        ),
        _SettingPillRow(
          title: 'TUN MTU Size',
          subtitle: 'Lower MTU improves stability on high-overhead mobile & residential links.',
          value: '${s.astralTunMtu}',
          options: const <String, String>{
            '1280': '1280',
            '1350': '1350',
            '1400': '1400',
          },
          onChanged: (v) => set((x) => x.astralTunMtu = int.tryParse(v) ?? 1400),
        ),
        _SettingToggleRow(
          title: 'Dual Parallel Tunnels',
          subtitle: 'Runs an independent sidecar tunnel alongside the primary tunnel for higher throughput.',
          value: s.astralTunnelPool,
          onChanged: (v) => set((x) => x.astralTunnelPool = v),
        ),
        _SettingToggleRow(
          title: 'Seamless Ghost Handover',
          subtitle: 'Keeps active traffic alive while switching to a fresher tunnel in the background.',
          value: s.astralGhostHandover,
          onChanged: (v) => set((x) => x.astralGhostHandover = v),
        ),
        _SettingToggleRow(
          title: 'Pre-Connect Speed Test',
          subtitle: 'Compares candidate endpoints before completing connection.',
          value: s.astralStartupSpeedTest,
          onChanged: (v) => set((x) => x.astralStartupSpeedTest = v),
        ),
      ],
    );
  }
}

class _SettingPillRow extends StatelessWidget {
  const _SettingPillRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.text)),
          const SizedBox(height: 2),
          Text(subtitle, style: Ox.body(12, color: Ox.secondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in options.entries)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onChanged(e.key),
                  child: AnimatedContainer(
                    duration: Ox.fast,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: value == e.key ? Ox.blue : Ox.field,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: value == e.key ? Ox.blueSoft : Ox.hairline),
                    ),
                    child: Text(
                      e.value,
                      style: Ox.body(
                        12,
                        weight: FontWeight.w600,
                        color: value == e.key ? Colors.white : Ox.text,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettingToggleRow extends StatelessWidget {
  const _SettingToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.text)),
                const SizedBox(height: 2),
                Text(subtitle, style: Ox.body(12, color: Ox.secondary)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
