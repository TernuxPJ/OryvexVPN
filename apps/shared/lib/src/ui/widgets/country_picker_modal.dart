import 'package:flutter/material.dart';

import '../theme.dart';
import 'tor_exit_picker.dart' show CountryFlag;

/// One selectable country/location item for the unified OryvexVPN Country Picker modal.
class CountryOption {
  const CountryOption({
    required this.code,
    required this.name,
    this.subtitle,
    this.badge,
    this.isSpecial = false,
    this.icon,
  });

  final String code;
  final String name;
  final String? subtitle;
  final String? badge;
  final bool isSpecial;
  final IconData? icon;
}

/// Curated fast egress countries supported by Psynex Core, Astral Core, and tunnel-chained routes.
const List<CountryOption> kPsynexCountries = <CountryOption>[
  CountryOption(code: 'de', name: 'Germany', subtitle: 'Central Europe · Low latency'),
  CountryOption(code: 'nl', name: 'Netherlands', subtitle: 'Western Europe · High bandwidth'),
  CountryOption(code: 'gb', name: 'United Kingdom', subtitle: 'London edge'),
  CountryOption(code: 'us', name: 'United States', subtitle: 'North America'),
  CountryOption(code: 'fr', name: 'France', subtitle: 'Paris edge'),
  CountryOption(code: 'ch', name: 'Switzerland', subtitle: 'Zurich · Privacy friendly'),
  CountryOption(code: 'se', name: 'Sweden', subtitle: 'Nordic edge'),
  CountryOption(code: 'fi', name: 'Finland', subtitle: 'Helsinki edge'),
  CountryOption(code: 'at', name: 'Austria', subtitle: 'Vienna edge'),
  CountryOption(code: 'be', name: 'Belgium', subtitle: 'Brussels edge'),
  CountryOption(code: 'pl', name: 'Poland', subtitle: 'Warsaw edge'),
  CountryOption(code: 'cz', name: 'Czechia', subtitle: 'Prague edge'),
  CountryOption(code: 'it', name: 'Italy', subtitle: 'Milan edge'),
  CountryOption(code: 'es', name: 'Spain', subtitle: 'Madrid edge'),
  CountryOption(code: 'no', name: 'Norway', subtitle: 'Oslo edge'),
  CountryOption(code: 'dk', name: 'Denmark', subtitle: 'Copenhagen edge'),
  CountryOption(code: 'ie', name: 'Ireland', subtitle: 'Dublin edge'),
  CountryOption(code: 'ro', name: 'Romania', subtitle: 'Bucharest edge'),
  CountryOption(code: 'bg', name: 'Bulgaria', subtitle: 'Sofia edge'),
  CountryOption(code: 'hu', name: 'Hungary', subtitle: 'Budapest edge'),
  CountryOption(code: 'ee', name: 'Estonia', subtitle: 'Tallinn edge'),
  CountryOption(code: 'lv', name: 'Latvia', subtitle: 'Riga edge'),
  CountryOption(code: 'sk', name: 'Slovakia', subtitle: 'Bratislava edge'),
  CountryOption(code: 'rs', name: 'Serbia', subtitle: 'Belgrade edge'),
  CountryOption(code: 'ca', name: 'Canada', subtitle: 'Toronto / Montreal'),
  CountryOption(code: 'sg', name: 'Singapore', subtitle: 'Asia-Pacific'),
  CountryOption(code: 'jp', name: 'Japan', subtitle: 'Tokyo edge'),
  CountryOption(code: 'au', name: 'Australia', subtitle: 'Sydney edge'),
  CountryOption(code: 'in', name: 'India', subtitle: 'Mumbai edge'),
];

String psynexCountryName(String code) {
  final lc = code.trim().toLowerCase();
  if (lc.isEmpty || lc == 'auto') return 'Auto (Fastest)';
  for (final item in kPsynexCountries) {
    if (item.code == lc) return item.name;
  }
  return lc.toUpperCase();
}

/// Unified Cosmic Custom Modal used across Towix, Fox, Psynex, Astral, GOOL, MASQUE, MASQUE²,
/// and WireGuard for selecting exit locations with instant search and crisp flags.
Future<String?> showCountryPickerModal(
  BuildContext context, {
  required String title,
  required String selectedCode,
  required List<CountryOption> options,
  String? subtitle,
  Widget? headerExtra,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: Colors.black.withValues(alpha: 0.68),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, _, __) => _CountryPickerDialog(
      title: title,
      subtitle: subtitle,
      selectedCode: selectedCode,
      options: options,
      headerExtra: headerExtra,
    ),
    transitionBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

class _CountryPickerDialog extends StatefulWidget {
  const _CountryPickerDialog({
    required this.title,
    required this.selectedCode,
    required this.options,
    this.subtitle,
    this.headerExtra,
  });

  final String title;
  final String? subtitle;
  final String selectedCode;
  final List<CountryOption> options;
  final Widget? headerExtra;

  @override
  State<_CountryPickerDialog> createState() => _CountryPickerDialogState();
}

class _CountryPickerDialogState extends State<_CountryPickerDialog> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.options
        : widget.options
            .where((o) => o.name.toLowerCase().contains(q) || o.code.toLowerCase().contains(q))
            .toList(growable: false);
    final selectedNorm = widget.selectedCode.toLowerCase();

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
          margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          decoration: BoxDecoration(
            color: Ox.tile,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Ox.darkMode ? Ox.cosmicRim : Ox.hairline),
            boxShadow: [
              BoxShadow(
                color: (Ox.darkMode ? Ox.cosmicViolet : Colors.black).withValues(alpha: Ox.darkMode ? 0.24 : 0.28),
                blurRadius: 48,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Ox.blue.withValues(alpha: 0.24), Ox.cosmicViolet.withValues(alpha: 0.24)],
                        ),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                      ),
                      child: Icon(Icons.public_rounded, size: 19, color: Ox.link),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.title, style: Ox.headline(19, weight: FontWeight.w700)),
                          if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                            Text(widget.subtitle!, style: Ox.body(12.5, color: Ox.secondary)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, size: 20, color: Ox.secondary),
                    ),
                  ],
                ),
              ),
              if (widget.headerExtra != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: widget.headerExtra!,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  style: Ox.body(14),
                  decoration: InputDecoration(
                    hintText: 'Search country or code…',
                    hintStyle: Ox.body(14, color: Ox.tertiary),
                    prefixIcon: Icon(Icons.search_rounded, size: 19, color: Ox.tertiary),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(Icons.clear_rounded, size: 18, color: Ox.tertiary),
                          ),
                    filled: true,
                    fillColor: Ox.field,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Ox.hairlineSoft),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Ox.hairlineSoft),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Ox.blue, width: 1.4),
                    ),
                  ),
                ),
              ),
              Flexible(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          'No matching countries.',
                          textAlign: TextAlign.center,
                          style: Ox.body(14, color: Ox.secondary),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final active = item.code.toLowerCase() == selectedNorm;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.of(context).pop(item.code),
                            child: AnimatedContainer(
                              duration: Ox.fast,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                color: active ? Ox.blueWash : Ox.field.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: active ? Ox.blue.withValues(alpha: 0.65) : Ox.hairlineSoft,
                                ),
                              ),
                              child: Row(
                                children: [
                                  if (item.isSpecial)
                                    Container(
                                      width: 28,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        color: Ox.blue.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Icon(item.icon ?? Icons.auto_awesome_rounded, size: 15, color: Ox.link),
                                    )
                                  else
                                    CountryFlag(code: item.code.toLowerCase(), size: 28),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Ox.body(14.5, weight: active ? FontWeight.w700 : FontWeight.w600),
                                        ),
                                        if (item.subtitle != null && item.subtitle!.isNotEmpty)
                                          Text(
                                            item.subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Ox.body(12, color: Ox.tertiary),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (item.badge != null && item.badge!.isNotEmpty) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Ox.tileHi,
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(item.badge!, style: Ox.code(11, color: Ox.secondary)),
                                    ),
                                  ],
                                  if (active) ...[
                                    const SizedBox(width: 8),
                                    const Icon(Icons.check_circle_rounded, size: 19, color: Ox.blue),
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
