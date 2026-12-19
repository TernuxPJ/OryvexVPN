import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/astral_engine.dart';
import '../../core/controller.dart';
import '../../core/network_config_service.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// Inline Astral connection controls shown inside the Home connection card when Astral is active.
/// Full parity with OryvexPulse: carrier protocol, 25 live exit countries with flags,
/// Astral Core mode (Chain/Reverse/Only), transport (Auto/CDN/Direct), CDN fronting sets,
/// MASQUE transport (H2/H3), MASQUE SNI, TLS ClientHello fragmentation, scan mode, obfuscation, and IP stack.
class AstralControls extends StatefulWidget {
  const AstralControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<AstralControls> createState() => _AstralControlsState();
}

class _AstralControlsState extends State<AstralControls> {
  List<AstralCountry> _countries = AstralCatalog.fallbackCountries;
  bool _syncing = false;
  bool _showAdvanced = false;
  String? _syncStatus;

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitial());
  }

  Future<void> _loadInitial() async {
    final cached = await AstralCatalog.loadCachedCountries();
    if (!mounted) return;
    setState(() => _countries = cached);
    final live = await AstralCatalog.fetchLiveCountries();
    if (!mounted) return;
    setState(() => _countries = live);
  }

  Future<void> _refreshNow() async {
    if (_syncing) return;
    setState(() {
      _syncing = true;
      _syncStatus = null;
    });
    final socks = widget.controller.state == CoreState.connected
        ? widget.controller.settings.socksPort
        : null;
    final live = await AstralCatalog.fetchLiveCountries(socksPort: socks);
    if (!mounted) return;
    final total = live.fold<int>(0, (sum, c) => sum + c.servers);
    setState(() {
      _countries = live;
      _syncing = false;
      _syncStatus = 'Synced ${live.length} countries ($total Astral nodes)';
    });
  }

  Future<void> _openCountryPicker(BuildContext context, CoreController c) async {
    final selected = c.settings.astralRegion.toUpperCase();
    final queryCtrl = TextEditingController();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Ox.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final q = queryCtrl.text.trim().toLowerCase();
            final filtered = _countries.where((item) {
              if (q.isEmpty) return true;
              return item.name.toLowerCase().contains(q) ||
                  item.code.toLowerCase().contains(q);
            }).toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  MediaQuery.viewInsetsOf(ctx).bottom + 16,
                ),
                child: SizedBox(
                  height: MediaQuery.sizeOf(ctx).height * 0.68,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Astral Core Exit Country',
                              style: Ox.body(17, weight: FontWeight.w700),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: Icon(Icons.close_rounded, color: Ox.secondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: queryCtrl,
                        onChanged: (_) => setModalState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search country or code (e.g. DE, US, GB, Germany)…',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          isDense: true,
                          filled: true,
                          fillColor: Ox.field,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: Ox.hairlineSoft),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView(
                          children: [
                            ListTile(
                              dense: true,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              tileColor: selected.isEmpty ? Ox.blueWash : Colors.transparent,
                              leading: Container(
                                width: 28,
                                height: 20,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Ox.blueWash,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Icon(Icons.public_rounded, size: 15, color: Ox.blue),
                              ),
                              title: Text(
                                'Auto (Best Country)',
                                style: Ox.body(14, weight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                'Automatically pick fastest available Astral exit',
                                style: Ox.body(12, color: Ox.secondary),
                              ),
                              trailing: selected.isEmpty
                                  ? Icon(Icons.check_circle_rounded, color: Ox.blue, size: 18)
                                  : null,
                              onTap: () => Navigator.of(ctx).pop(''),
                            ),
                            const SizedBox(height: 4),
                            for (final item in filtered)
                              ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                tileColor: selected == item.code ? Ox.blueWash : Colors.transparent,
                                leading: CountryFlag(code: item.code.toLowerCase(), size: 22),
                                title: Text(
                                  item.name,
                                  style: Ox.body(14, weight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  item.servers > 0
                                      ? '${item.code} · ${item.servers} active nodes'
                                      : item.code,
                                  style: Ox.body(12, color: Ox.secondary),
                                ),
                                trailing: selected == item.code
                                    ? Icon(Icons.check_circle_rounded, color: Ox.blue, size: 18)
                                    : null,
                                onTap: () => Navigator.of(ctx).pop(item.code),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    queryCtrl.dispose();
    if (picked != null) {
      unawaited(c.updateSettings((x) => x.astralRegion = picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final regionCode = s.astralRegion.trim().toUpperCase();
    final isMasqueCarrier = s.astralCarrier == 'auto' ||
        s.astralCarrier == 'masque' ||
        s.astralCarrier == 'gool' ||
        s.astralCarrier == 'mim';
    final sniPresets = NetworkConfigService.current.masqueSniList;
    final sniOptions = <String, String>{
      for (final h in sniPresets) h: h,
      if (s.astralMasqueSni.trim().isNotEmpty && !sniPresets.contains(s.astralMasqueSni.trim()))
        s.astralMasqueSni.trim(): s.astralMasqueSni.trim(),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 17, color: Ox.blue),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Astral Core · Carrier & Country',
                  style: Ox.body(14, weight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: _syncing ? null : _refreshNow,
                icon: _syncing
                    ? SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Ox.blue),
                      )
                    : const Icon(Icons.sync_rounded, size: 15),
                label: Text(_syncing ? 'Syncing…' : 'Sync List'),
              ),
            ],
          ),
          if (_syncStatus != null) ...[
            Text(_syncStatus!, style: Ox.body(11.5, color: Ox.blue)),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 8),
          Text('Carrier Protocol', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
          const SizedBox(height: 8),
          ChoicePills(
            options: AstralCatalog.carriers,
            value: s.astralCarrier,
            onChanged: (v) => c.updateSettings((x) => x.astralCarrier = v),
          ),
          const SizedBox(height: 12),
          Text('Exit Country (Astral Core)', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => unawaited(_openCountryPicker(context, c)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Ox.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Ox.hairlineSoft),
              ),
              child: Row(
                children: [
                  if (regionCode.isNotEmpty)
                    CountryFlag(code: regionCode.toLowerCase(), size: 22)
                  else
                    Icon(Icons.public_rounded, size: 20, color: Ox.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AstralCatalog.regionLabel(regionCode, _countries),
                      style: Ox.body(13.5, weight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${_countries.length} countries',
                    style: Ox.body(11.5, color: Ox.secondary),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 18, color: Ox.secondary),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Astral Core Mode', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
          const SizedBox(height: 8),
          ChoicePills(
            options: AstralCatalog.coreModes,
            value: s.astralCoreMode,
            onChanged: (v) => c.updateSettings((x) => x.astralCoreMode = v),
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _showAdvanced = !_showAdvanced),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, size: 15, color: Ox.blue),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Advanced Astral Settings (Transport, CDN, SNI, Scan)',
                      style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.blue),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _showAdvanced ? 0.5 : 0.0,
                    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: Ox.blue,
                    ),
                  ),
                ],
              ),
            ),
          ),
          OxExpand(
            expanded: _showAdvanced,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            const SizedBox(height: 8),
            Text('Astral Transport', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
            const SizedBox(height: 8),
            Segmented(
              options: AstralCatalog.coreTransports,
              value: s.astralCoreTransport,
              onChanged: (v) => c.updateSettings((x) => x.astralCoreTransport = v),
            ),
            if (s.astralCoreTransport != 'direct') ...[
              const SizedBox(height: 12),
              Text('CDN Fronting Sets', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in AstralCatalog.cdnSets.entries)
                    FilterChip(
                      label: Text(entry.value, style: Ox.body(12)),
                      selected: s.astralCdnSets.contains(entry.key),
                      onSelected: (on) {
                        c.updateSettings((x) {
                          final next = List<String>.from(x.astralCdnSets);
                          if (on) {
                            if (!next.contains(entry.key)) next.add(entry.key);
                          } else if (next.length > 1) {
                            next.remove(entry.key);
                          }
                          x.astralCdnSets = next;
                        });
                      },
                    ),
                ],
              ),
            ],
            if (isMasqueCarrier && s.astralCoreMode != 'only') ...[
              const SizedBox(height: 12),
              Text('MASQUE Transport', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 8),
              Segmented(
                options: Choices.transports,
                value: s.astralTransport,
                onChanged: (v) => c.updateSettings((x) => x.astralTransport = v),
              ),
              const SizedBox(height: 12),
              Text('MASQUE SNI Hostname', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 8),
              ChoicePills(
                options: sniOptions,
                value: s.astralMasqueSni.trim().isEmpty ? 'chatgpt.com' : s.astralMasqueSni.trim(),
                onChanged: (v) => c.updateSettings((x) => x.astralMasqueSni = v),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TLS ClientHello Fragment (${s.astralFragmentSize.trim().isEmpty ? '8-16' : s.astralFragmentSize.trim()}, ${s.astralFragmentDelay.trim().isEmpty ? '2-10' : s.astralFragmentDelay.trim()}ms)',
                          style: Ox.body(13, weight: FontWeight.w600),
                        ),
                        if (s.astralFragment)
                          Text(
                            'Auto-uses HTTP/2 (TCP) carrier + SNI split for DPI bypass',
                            style: Ox.body(11, color: Ox.blue),
                          ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    value: s.astralFragment,
                    onChanged: (v) => c.updateSettings((x) {
                      x.astralFragment = v;
                      if (v && x.astralTransport != 'h2') x.astralTransport = 'h2';
                    }),
                  ),
                ],
              ),
              if (s.astralFragment) ...[
                const SizedBox(height: 8),
                Text('Fragment Chunk Size (bytes)', style: Ox.body(12, weight: FontWeight.w600, color: Ox.secondary)),
                const SizedBox(height: 6),
                ChoicePills(
                  options: const <String, String>{
                    '4-8': '4-8 B',
                    '8-16': '8-16 B',
                    '10-30': '10-30 B',
                    '20-40': '20-40 B',
                  },
                  value: s.astralFragmentSize.trim().isEmpty ? '8-16' : s.astralFragmentSize.trim(),
                  onChanged: (v) => c.updateSettings((x) => x.astralFragmentSize = v),
                ),
                const SizedBox(height: 8),
                Text('Fragment Delay (ms)', style: Ox.body(12, weight: FontWeight.w600, color: Ox.secondary)),
                const SizedBox(height: 6),
                ChoicePills(
                  options: const <String, String>{
                    '1-5': '1-5 ms',
                    '2-10': '2-10 ms',
                    '5-15': '5-15 ms',
                    '10-20': '10-20 ms',
                  },
                  value: s.astralFragmentDelay.trim().isEmpty ? '2-10' : s.astralFragmentDelay.trim(),
                  onChanged: (v) => c.updateSettings((x) => x.astralFragmentDelay = v),
                ),
              ],
            ],
            if (s.astralCoreMode != 'only') ...[
              const SizedBox(height: 10),
              Text('Endpoint Scan Mode', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 8),
              ChoicePills(
                options: Choices.scans,
                value: s.astralScan,
                onChanged: (v) => c.updateSettings((x) => x.astralScan = v),
              ),
              const SizedBox(height: 12),
              Text('Obfuscation Profile', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 8),
              ChoicePills(
                options: Choices.noizes,
                value: s.astralNoize,
                onChanged: (v) => c.updateSettings((x) => x.astralNoize = v),
              ),
              const SizedBox(height: 12),
              Text('IP Stack', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
              const SizedBox(height: 8),
              Segmented(
                options: Choices.ips,
                value: s.astralIp,
                onChanged: (v) => c.updateSettings((x) => x.astralIp = v),
              ),
            ],
          ],
            ),
          ),
        ],
      ),
    );
  }
}
