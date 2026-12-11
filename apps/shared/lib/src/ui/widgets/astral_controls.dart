import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/astral_engine.dart';
import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'section.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// Inline Astral connection controls shown inside the Home connection card when Astral is active.
/// Includes carrier picker (MASQUE / WireGuard / Gool / MIM), Astral Core country picker with flags,
/// transport / fragment / scan / CDN quick controls, and live mirror server sync.
class AstralControls extends StatefulWidget {
  const AstralControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<AstralControls> createState() => _AstralControlsState();
}

class _AstralControlsState extends State<AstralControls> {
  List<AstralCountry> _countries = AstralCatalog.fallbackCountries;
  bool _syncing = false;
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
    // Silently refresh from mirror in background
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
                          hintText: 'Search country or code (e.g. DE, US, Germany)…',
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
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Icon(Icons.public_rounded, size: 15, color: Ox.blue),
                              ),
                              title: Text('Auto (Best Available Country)', style: Ox.body(14, weight: FontWeight.w600)),
                              subtitle: Text('Astral Core selects the fastest route', style: Ox.body(12, color: Ox.secondary)),
                              trailing: selected.isEmpty ? Icon(Icons.check_circle_rounded, color: Ox.blue, size: 18) : null,
                              onTap: () => Navigator.of(ctx).pop(''),
                            ),
                            const SizedBox(height: 4),
                            for (final item in filtered)
                              ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                tileColor: selected == item.code ? Ox.blueWash : Colors.transparent,
                                leading: CountryFlag(code: item.code.toLowerCase(), size: 24),
                                title: Text(item.name, style: Ox.body(14, weight: FontWeight.w600)),
                                subtitle: Text(
                                  item.servers > 0 ? '${item.code} · ${item.servers} Astral nodes' : item.code,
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
    final isMasqueCarrier = s.astralCarrier == 'auto' || s.astralCarrier == 'masque' || s.astralCarrier == 'gool' || s.astralCarrier == 'mim';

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
          if (isMasqueCarrier) ...[
            const SizedBox(height: 12),
            Text('MASQUE Transport', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
            const SizedBox(height: 8),
            Segmented(
              options: Choices.transports,
              value: s.astralTransport,
              onChanged: (v) => c.updateSettings((x) => x.astralTransport = v),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'TLS ClientHello Fragment (${s.astralFragmentSize})',
                  style: Ox.body(13, weight: FontWeight.w500),
                ),
              ),
              Switch.adaptive(
                value: s.astralFragment,
                onChanged: (v) => c.updateSettings((x) => x.astralFragment = v),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
