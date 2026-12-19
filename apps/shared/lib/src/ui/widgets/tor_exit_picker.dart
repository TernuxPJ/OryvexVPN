import 'dart:async';
import 'package:flutter/material.dart';


import '../../core/controller.dart';
import '../../core/settings.dart';
import '../../core/tor_exits.dart';
import '../theme.dart';
import 'motion.dart';
import 'section.dart';

/// "Auto exit", "Fastest exit", "Exit in Germany": what the Tor route is set to leave from.
String torExitLabel(CoreController c) {
  final exit = c.settings.torExit;
  return switch (exit) {
    'auto' => 'Automatic exit',
    'fastest' => 'Fastest exit',
    _ => '${c.torExits.nameOf(exit)} · Auto',
  };
}

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

/// "74 countries · 1,312 exit relays · updated 2 h ago" or the bundled-list note.
String torDirectoryNote(TorExitDirectory dir) {
  if (dir.isBundled || dir.updated == null) {
    return 'Using the bundled list of ${dir.countries.length} exit countries. A live directory is '
        'fetched through Towix Core when you connect for the first time.';
  }
  return '${dir.countries.length} countries · ${dir.totalRelays} exit relays · '
      'Directory updated ${_ago(dir.updated!)}';
}

/// Where Tor leaves from: Auto, Fastest, or a country. Country shows the best-served countries
/// as tiles (two or three across, by width) and every other one in a list below.
class TorExitPicker extends StatelessWidget {
  const TorExitPicker({super.key, required this.controller, this.quickCount = 9, this.umbraMode = false});

  final CoreController controller;

  /// How many countries get a tile of their own before the full list.
  final int quickCount;

  /// When true (Umbra route), uses neutral Shadow Exit labels with zero Tor/Onion/Towix wording.
  final bool umbraMode;

  static const Map<String, String> _umbraHints = <String, String>{
    'auto': 'Let Umbra choose the highest-bandwidth shadow exit automatically.',
    'fastest': 'Measure exits in the best-served countries each time you connect, then use the quickest.',
    'country': 'Choose your exit country. Umbra measures shadow exit nodes and picks the fastest one.',
  };

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;
    final dir = c.torExits;
    final mode = Choices.torExitMode(s.torExit);

    void pickMode(String v) {
      c.updateSettings((x) {
        if (v != 'country') {
          x.torExit = v;
          x.torExitCity = '';
          x.torExitNode = '';
          x.torExitIps = '';
        } else if (Choices.torExitMode(x.torExit) != 'country') {
          x.torExit = dir.countries.isEmpty ? 'de' : dir.countries.first.code;
        }
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(umbraMode ? 'Shadow exit country' : 'Towix exit country', style: Ox.body(15, weight: FontWeight.w500))),
            _InUse(controller: c),
          ],
        ),
        const SizedBox(height: 10),
        Segmented(options: Choices.torExitModes, value: mode, onChanged: pickMode),
        const SizedBox(height: 10),
        Text((umbraMode ? _umbraHints[mode] : Choices.torExitHints[mode]) ?? '', style: Ox.body(14, color: Ox.secondary)),
        AnimatedSize(
          duration: Ox.medium,
          curve: Ox.easeOut,
          alignment: Alignment.topCenter,
          child: mode != 'country'
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Countries(controller: c, quickCount: quickCount),
                      const SizedBox(height: 14),
                      _BestNode(controller: c),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 12),
        Text(torDirectoryNote(dir), style: Ox.body(13, color: Ox.tertiary)),
      ],
    );
  }
}

/// The exit the running proxy settled on, as a small capsule. Nothing while disconnected.
class _InUse extends StatelessWidget {
  const _InUse({required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final exit = c.torExitInUse;
    final String? text;
    if (exit == null) {
      text = c.isActive ? 'Choosing…' : null;
    } else if (exit == 'auto') {
      text = 'In use: Towix Auto';
    } else {
      text = 'In use: ${exit.toUpperCase()}${c.torExitMs == null ? '' : ' · ${c.torExitMs} ms'}';
    }
    return AnimatedSwitcher(
      duration: Ox.medium,
      child: text == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : Container(
              key: ValueKey<String>(text),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Ox.blueWash,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(text, style: Ox.body(13, weight: FontWeight.w600, color: Ox.link)),
            ),
    );
  }
}

class _Countries extends StatelessWidget {
  const _Countries({required this.controller, required this.quickCount});

  final CoreController controller;
  final int quickCount;

  Future<void> _openCountryPicker(BuildContext context, CoreController c) async {
    final umbraMode = c.settings.umbraOnly;
    final all = c.torExits.countries;
    final selected = c.settings.torExit.trim().toLowerCase();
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
            final filtered = all.where((item) {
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
                              umbraMode ? 'Shadow Exit Country' : 'Towix Exit Country',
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
                            if (q.isEmpty) ...[
                              ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                tileColor: selected == 'auto' ? Ox.blueWash : Colors.transparent,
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
                                title: Text('Auto (Automatic Exit)', style: Ox.body(14, weight: FontWeight.w600)),
                                subtitle: Text(umbraMode ? 'Umbra selects the best available exit' : 'Towix selects the best available exit', style: Ox.body(12, color: Ox.secondary)),
                                trailing: selected == 'auto'
                                    ? Icon(Icons.check_circle_rounded, color: Ox.blue, size: 18)
                                    : null,
                                onTap: () => Navigator.of(ctx).pop('auto'),
                              ),
                              const SizedBox(height: 2),
                              ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                tileColor: selected == 'fastest' ? Ox.blueWash : Colors.transparent,
                                leading: Container(
                                  width: 28,
                                  height: 20,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Ox.blueWash,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Icon(Icons.bolt_rounded, size: 15, color: Ox.blue),
                                ),
                                title: Text('Fastest Exit', style: Ox.body(14, weight: FontWeight.w600)),
                                subtitle: Text('Probe circuits for the lowest latency exit', style: Ox.body(12, color: Ox.secondary)),
                                trailing: selected == 'fastest'
                                    ? Icon(Icons.check_circle_rounded, color: Ox.blue, size: 18)
                                    : null,
                                onTap: () => Navigator.of(ctx).pop('fastest'),
                              ),
                              const SizedBox(height: 4),
                            ],
                            for (final item in filtered)
                              ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                tileColor: selected == item.code.toLowerCase() ? Ox.blueWash : Colors.transparent,
                                leading: CountryFlag(code: item.code.toLowerCase(), size: 24),
                                title: Text(item.name, style: Ox.body(14, weight: FontWeight.w600)),
                                subtitle: Text(
                                  item.relays > 0
                                      ? '${item.code.toUpperCase()} · ${item.relays} Towix nodes'
                                      : item.code.toUpperCase(),
                                  style: Ox.body(12, color: Ox.secondary),
                                ),
                                trailing: selected == item.code.toLowerCase()
                                    ? Icon(Icons.check_circle_rounded, color: Ox.blue, size: 18)
                                    : null,
                                onTap: () => Navigator.of(ctx).pop(item.code.toLowerCase()),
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
    if (picked != null && picked.isNotEmpty) {
      unawaited(c.updateSettings((x) {
        x.torExit = picked;
        x.torExitCity = '';
        x.torExitNode = '';
        x.torExitIps = '';
      }));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final chosen = c.settings.torExit;
    final all = c.torExits.countries;
    final quick = all.take(quickCount).toList();
    final inQuick = quick.any((x) => x.code == chosen);

    void pick(String code) {
      c.updateSettings((x) {
        x.torExit = code;
        x.torExitCity = '';
        x.torExitNode = '';
        x.torExitIps = '';
      });
    }

    return LayoutBuilder(
      builder: (context, box) {
        const gap = 8.0;
        final cols = box.maxWidth >= 600 ? 3 : (box.maxWidth >= 300 ? 2 : 1);
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    CountryFlag(code: chosen.toLowerCase(), size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        c.torExits.nameOf(chosen),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ox.body(13.5, weight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      '${all.length} countries',
                      style: Ox.body(11.5, color: Ox.secondary),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, size: 18, color: Ox.secondary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final x in quick)
                  SizedBox(
                    width: w,
                    child: _CountryTile(country: x, selected: x.code == chosen, onTap: () => pick(x.code)),
                  ),
              ],
            ),
            if (all.length > quick.length) ...[
              const SizedBox(height: 10),
              _AllCountries(
                countries: all,
                value: inQuick ? null : (all.any((x) => x.code == chosen) ? chosen : null),
                onChanged: pick,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A country's flag picture (assets/flags), on every platform: Windows draws no flag emoji.
/// Codes without a picture fall back to the two-letter badge.
class CountryFlag extends StatelessWidget {
  const CountryFlag({super.key, required this.code, this.size = 34, this.selected = false});

  final String code;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    if (!hasFlagAsset(code)) return CountryCodeBadge(code: code, selected: selected, size: size);
    return SizedBox(
      width: size * 1.34,
      height: size,
      child: Image.asset(
        flagAsset(code),
        package: 'oryvex_shared',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        semanticLabel: code.toUpperCase(),
        errorBuilder: (context, error, stack) => CountryCodeBadge(code: code, selected: selected, size: size),
      ),
    );
  }
}

/// A two-letter badge, for codes without a flag picture.
class CountryCodeBadge extends StatelessWidget {
  const CountryCodeBadge({super.key, required this.code, this.selected = false, this.size = 34});

  final String code;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Ox.medium,
      curve: Ox.easeOut,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? Ox.blueCta : Ox.tileHi,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Text(
        code.toUpperCase(),
        style: Ox.code(size * 0.38, weight: FontWeight.w700, height: 1.0, color: selected ? Colors.white : Ox.text),
      ),
    );
  }
}

class _CountryTile extends StatelessWidget {
  const _CountryTile({required this.country, required this.selected, required this.onTap});

  final TorExitCountry country;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = country.detail;
    return Pressable(
      onTap: onTap,
      scale: 0.97,
      semanticLabel: 'Leave Tor from ${country.name}',
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: Ox.medium,
        curve: Ox.easeOut,
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        decoration: BoxDecoration(
          color: selected ? Ox.blue.withValues(alpha: 0.12) : Ox.field,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? Ox.blueCta : Ox.hairlineSoft, width: selected ? 1.5 : 1),
        ),
        child: Row(
          children: [
            CountryFlag(code: country.code, selected: selected),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(country.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Ox.body(14, weight: FontWeight.w600)),
                  if (detail.isNotEmpty)
                    Text(detail,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: Ox.body(12.5, color: Ox.secondary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllCountries extends StatelessWidget {
  const _AllCountries({required this.countries, required this.value, required this.onChanged});

  final List<TorExitCountry> countries;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final sorted = List<TorExitCountry>.of(countries)..sort((a, b) => a.name.compareTo(b.name));
    final selected = sorted.where((x) => x.code == value).firstOrNull;
    return Pressable(
      onTap: () async {
        final code = await showOxDialog<String>(
          context: context,
          builder: (_) => _TorCountryPickerDialog(countries: sorted, value: value),
        );
        if (code != null) onChanged(code);
      },
      borderRadius: BorderRadius.circular(14),
      semanticLabel: 'Browse all ${countries.length} Tor exit countries',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Ox.field,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Ox.hairlineSoft),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: Ox.link),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(selected == null ? 'Browse all countries' : selected.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Ox.body(15, weight: FontWeight.w600)),
                  Text('${countries.length} available Tor exit countries',
                      style: Ox.body(12.5, color: Ox.secondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Ox.secondary),
          ],
        ),
      ),
    );
  }
}

class _TorCountryPickerDialog extends StatefulWidget {
  const _TorCountryPickerDialog({required this.countries, required this.value});

  final List<TorExitCountry> countries;
  final String? value;

  @override
  State<_TorCountryPickerDialog> createState() => _TorCountryPickerDialogState();
}

class _TorCountryPickerDialogState extends State<_TorCountryPickerDialog> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final matches = widget.countries.where((country) {
      final query = _query.trim().toLowerCase();
      return query.isEmpty || country.name.toLowerCase().contains(query) || country.code.toLowerCase().contains(query);
    }).toList();
    return Dialog(
      backgroundColor: Ox.card,
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Ox.hairlineSoft),
      ),
      child: SizedBox(
        width: size.width < 560 ? size.width - 44 : 500,
        height: size.height < 700 ? size.height - 60 : 620,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 10, 12),
              child: Row(
                children: [
                  Expanded(child: Text('Choose a Tor exit country', style: Ox.headline(20, weight: FontWeight.w600))),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: Ox.secondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (text) => setState(() => _query = text),
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Search country or code',
                  filled: true,
                  fillColor: Ox.field,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            Expanded(
              child: matches.isEmpty
                  ? Center(child: Text('No matching countries', style: Ox.body(14, color: Ox.secondary)))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final country = matches[index];
                        final selected = country.code == widget.value;
                        return Material(
                          color: selected ? Ox.blue.withValues(alpha: 0.12) : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          child: ListTile(
                            leading: CountryFlag(code: country.code, size: 26, selected: selected),
                            title: Text(country.name, style: Ox.body(14, weight: selected ? FontWeight.w600 : FontWeight.w500)),
                            subtitle: country.detail.isEmpty ? null : Text(country.detail, style: Ox.body(12, color: Ox.secondary)),
                            trailing: selected ? Icon(Icons.check_circle_rounded, color: Ox.link) : null,
                            onTap: () => Navigator.of(context).pop(country.code),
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

/// "Best exit node": measure several exits in the chosen country and keep the quickest
/// circuit, with the country's strongest relays from the Tor directory below.
class _BestNode extends StatelessWidget {
  const _BestNode({required this.controller});

  final CoreController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = c.settings;
    final country = c.torExits.find(s.torExit);
    final name = c.torExits.nameOf(s.torExit);
    final top = country?.top ?? const <TorExitRelay>[];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: s.torExitBest ? Ox.blueCta.withValues(alpha: 0.55) : Ox.hairlineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.speed_rounded, size: 20, color: Ox.link),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Find the best exit in $name', style: Ox.body(15, weight: FontWeight.w600)),
                    Text(
                      'Compare ${Choices.torExitBestProbes} relays in parallel and use the fastest circuit.',
                      style: Ox.body(13, color: Ox.secondary),
                    ),
                  ],
                ),
              ),
              Switch(value: s.torExitBest, onChanged: (v) => c.updateSettings((x) => x.torExitBest = v)),
            ],
          ),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Top relays in $name', style: Ox.body(13, weight: FontWeight.w600, color: Ox.tertiary)),
            const SizedBox(height: 4),
            for (var i = 0; i < (top.length > 20 ? 20 : top.length); i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(width: 38, child: Text('#${i + 1}', maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: Ox.code(12.5, color: Ox.tertiary))),
                    Expanded(
                      flex: 2,
                      child: Text(
                        top[i].nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Ox.body(13.5, weight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text(
                        top[i].ip.isNotEmpty
                            ? '${top[i].city.isNotEmpty ? '${top[i].city} · ' : ''}${top[i].ip}'
                            : (top[i].city.isNotEmpty ? top[i].city : top[i].shortFingerprint),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: Ox.code(11, color: Ox.tertiary),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 76,
                      child: Text(
                        formatBandwidth(top[i].bandwidth),
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.right,
                        style: Ox.code(11.5, color: Ox.secondary),
                      ),
                    ),
                  ],
                ),
              ),
            if (top.length > 20) ...[
              const SizedBox(height: 6),
              Text(
                '+${top.length - 20} more exit relays available in $name',
                style: Ox.body(12, color: Ox.tertiary),
              ),
            ],
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Relay names appear after OryvexVPN loads the live directory on your first Towix connection.',
                  style: Ox.body(13, color: Ox.tertiary)),
            ),
        ],
      ),
    );
  }
}


/// Renders text containing Unicode flag emojis (🇺🇸, 🇩🇪, 🇳🇱, etc.) or bracketed/pipe
/// ISO country codes (`| US |`, `[DE]`) using OryvexVPN's bundled 255+ crisp color PNG
/// flags so flags display identically in full color on Windows Desktop and Android.
class FlagText extends StatelessWidget {
  const FlagText(
    this.text, {
    super.key,
    required this.style,
    this.flagSize = 15,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
  });

  final String text;
  final TextStyle style;
  final double flagSize;
  final int maxLines;
  final TextOverflow overflow;

  static const int _riStart = 0x1F1E6;
  static const int _riEnd = 0x1F1FF;
  static final RegExp _tokenRe = RegExp(r'(?<=\|\s*|\[\s*|\(\s*)([A-Za-z]{2})(?=\s*\||\s*\]|\s*\))');

  static List<InlineSpan> _buildSpans(String input, TextStyle style, double flagSize) {
    final spans = <InlineSpan>[];
    final runes = input.runes.toList(growable: false);
    final buf = StringBuffer();

    void flushText() {
      if (buf.isEmpty) return;
      final chunk = buf.toString();
      buf.clear();
      var cursor = 0;
      for (final m in _tokenRe.allMatches(chunk)) {
        final code = m.group(1)!.toLowerCase();
        if (!hasFlagAsset(code)) continue;
        if (m.start > cursor) {
          spans.add(TextSpan(text: chunk.substring(cursor, m.start), style: style));
        }
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: CountryFlag(code: code, size: flagSize),
          ),
        ));
        cursor = m.end;
      }
      if (cursor < chunk.length) {
        spans.add(TextSpan(text: chunk.substring(cursor), style: style));
      }
    }

    var i = 0;
    while (i < runes.length) {
      final r1 = runes[i];
      if (r1 >= _riStart && r1 <= _riEnd && i + 1 < runes.length) {
        final r2 = runes[i + 1];
        if (r2 >= _riStart && r2 <= _riEnd) {
          final c1 = String.fromCharCode(97 + (r1 - _riStart));
          final c2 = String.fromCharCode(97 + (r2 - _riStart));
          final code = '$c1$c2';
          if (hasFlagAsset(code)) {
            flushText();
            spans.add(WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: CountryFlag(code: code, size: flagSize),
              ),
            ));
            i += 2;
            continue;
          }
        }
      }
      buf.writeCharCode(r1);
      i++;
    }
    flushText();
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(children: _buildSpans(text, style, flagSize)),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}


