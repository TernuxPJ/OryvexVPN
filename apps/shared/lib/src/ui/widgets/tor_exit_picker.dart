import 'dart:convert';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';


import '../../core/controller.dart';
import '../../core/https_client.dart';
import '../../core/settings.dart';
import '../../core/tor_exits.dart';
import '../theme.dart';
import 'motion.dart';
import 'country_picker_modal.dart';
import 'section.dart';

/// "Auto exit", "Fastest exit", "Exit in Germany": what the Tor route is set to leave from.
String torExitLabel(CoreController c) {
  final exit = c.settings.torExit;
  final city = c.settings.torExitCity.trim();
  return switch (exit) {
    'auto' => 'Automatic exit',
    'fastest' => 'Fastest exit',
    _ => city.isNotEmpty ? 'Exit in ${c.torExits.nameOf(exit)} · $city' : 'Exit in ${c.torExits.nameOf(exit)}',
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
  const TorExitPicker({super.key, required this.controller, this.quickCount = 9});

  final CoreController controller;

  /// How many countries get a tile of their own before the full list.
  final int quickCount;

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
            Expanded(child: Text('Towix exit country', style: Ox.body(15, weight: FontWeight.w500))),
            _InUse(controller: c),
          ],
        ),
        const SizedBox(height: 10),
        Segmented(options: Choices.torExitModes, value: mode, onChanged: pickMode),
        const SizedBox(height: 10),
        Text(Choices.torExitHints[mode] ?? '', style: Ox.body(14, color: Ox.secondary)),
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

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final chosen = c.settings.torExit;
    final all = c.torExits.countries;
    final quick = all.take(quickCount).toList();
    final inQuick = quick.any((x) => x.code == chosen);

    Future<void> pick(String code) async {
      final country = c.torExits.find(code);
      if (country == null || country.top.isEmpty) {
        c.updateSettings((x) {
          x.torExit = code;
          x.torExitCity = '';
          x.torExitNode = '';
          x.torExitIps = '';
        });
        return;
      }
      final result = await showOxDialog<({String city, String node})>(
        context: context,
        builder: (_) => _CountryNodesModal(
          country: country,
          selectedCity: chosen == code ? c.settings.torExitCity : '',
          selectedNode: chosen == code ? c.settings.torExitNode : '',
        ),
      );
      if (result == null) return;
      c.updateSettings((x) {
        x.torExit = code;
        x.torExitCity = result.city;
        x.torExitNode = result.node;
        x.torExitIps = _buildTorExitIpsTarget(country, result.city, result.node);
        if (x.torExitIps.isNotEmpty) x.torExitBest = true;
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
              borderRadius: BorderRadius.circular(14),
              onTap: () async {
                final picked = await showCountryPickerModal(
                  context,
                  title: 'Towix Exit Country',
                  subtitle: '${all.length} countries available · Exit-node ping enabled',
                  selectedCode: chosen,
                  options: [
                    for (final item in all)
                      CountryOption(
                        code: item.code,
                        name: item.name,
                        badge: item.relays > 0 ? '${item.relays} nodes' : item.code.toUpperCase(),
                      ),
                  ],
                );
                if (picked != null && picked.isNotEmpty) pick(picked);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: Ox.field,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Ox.blue.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    CountryFlag(code: chosen, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.settings.torExitCity.isNotEmpty
                                ? '${c.torExits.nameOf(chosen)} · ${c.settings.torExitCity}'
                                : c.torExits.nameOf(chosen),
                            style: Ox.body(14.5, weight: FontWeight.w600),
                          ),
                          Text('Tap to search all ${all.length} countries', style: Ox.body(12, color: Ox.tertiary)),
                        ],
                      ),
                    ),
                    Icon(Icons.unfold_more_rounded, size: 20, color: Ox.link),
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
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => _showAllRelaysModal(context, name, top),
                  icon: Icon(Icons.list_rounded, size: 16, color: Ox.link),
                  label: Text('Show all (${top.length} relays)', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.link)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Ox.hairline),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),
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


/// Modal opened when tapping a Towix exit country: displays available cities
/// (e.g. New York, Dallas, Frankfurt) and live Exit Node IPs, nicknames & speeds.
class _CountryNodesModal extends StatefulWidget {
  const _CountryNodesModal({
    required this.country,
    required this.selectedCity,
    required this.selectedNode,
  });

  final TorExitCountry country;
  final String selectedCity;
  final String selectedNode;

  @override
  State<_CountryNodesModal> createState() => _CountryNodesModalState();
}

final Map<String, ({String city, String region})> _exitSubnetGeoCache = <String, ({String city, String region})>{};

String _ipSubnetKey(String ip) {
  final dot = ip.lastIndexOf('.');
  return dot > 0 ? ip.substring(0, dot) : ip;
}

class _CountryNodesModalState extends State<_CountryNodesModal> {
  String _cityFilter = '';
  bool _loadingGeo = false;

  @override
  void initState() {
    super.initState();
    _cityFilter = widget.selectedCity;
    _resolveMissingCities();
  }

  Future<void> _resolveMissingCities() async {
    final toLookup = <String, String>{};
    for (final r in widget.country.top) {
      if (r.city.isNotEmpty || r.ip.isEmpty) continue;
      final key = _ipSubnetKey(r.ip);
      if (!_exitSubnetGeoCache.containsKey(key) && !toLookup.containsKey(key)) {
        toLookup[key] = r.ip;
      }
    }
    if (toLookup.isEmpty) return;
    setState(() => _loadingGeo = true);

    Future<void> probeOne(String key, String ip) async {
      for (final (host, reqPath) in <(String, String)>[
        ('ipwho.is', '/$ip'),
        ('freeipapi.com', '/api/json/$ip'),
      ]) {
        try {
          final reply = await HttpsGet.fetch(host, reqPath, timeout: const Duration(seconds: 5));
          if (!reply.ok || reply.body.isEmpty) continue;
          final j = jsonDecode(reply.body);
          if (j is! Map || j['success'] == false) continue;
          final city = ((j['city'] ?? j['cityName']) as String?)?.trim() ?? '';
          final region = ((j['region'] ?? j['regionName']) as String?)?.trim() ?? '';
          if (city.isNotEmpty || region.isNotEmpty) {
            _exitSubnetGeoCache[key] = (city: city.isNotEmpty ? city : region, region: region);
            return;
          }
        } catch (_) {}
      }
    }

    await Future.wait([for (final e in toLookup.entries.take(12)) probeOne(e.key, e.value)]);
    if (mounted) setState(() => _loadingGeo = false);
  }

  String _cityOf(TorExitRelay r) {
    if (r.city.isNotEmpty) return r.city;
    if (r.ip.isNotEmpty) {
      final cached = _exitSubnetGeoCache[_ipSubnetKey(r.ip)];
      if (cached != null && cached.city.isNotEmpty) return cached.city;
    }
    return r.region;
  }

  String _locationLabelOf(TorExitRelay r, String fallbackCountry) {
    final c = _cityOf(r);
    var reg = r.region;
    if (reg.isEmpty && r.ip.isNotEmpty) {
      reg = _exitSubnetGeoCache[_ipSubnetKey(r.ip)]?.region ?? '';
    }
    if (c.isNotEmpty && reg.isNotEmpty && reg.toLowerCase() != c.toLowerCase()) {
      return '$c, $reg';
    }
    return c.isNotEmpty ? c : fallbackCountry;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final country = widget.country;
    final bwByCity = <String, int>{};
    for (final r in country.top) {
      final c = _cityOf(r);
      if (c.isEmpty) continue;
      bwByCity[c] = (bwByCity[c] ?? 0) + r.bandwidth;
    }
    final cities = bwByCity.keys.toList()..sort((a, b) => (bwByCity[b] ?? 0).compareTo(bwByCity[a] ?? 0));
    final relays = _cityFilter.isEmpty
        ? country.top
        : country.top.where((r) => canonCityKey(_cityOf(r)) == canonCityKey(_cityFilter)).toList();

    return Dialog(
      backgroundColor: Ox.card,
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Ox.hairlineSoft),
      ),
      child: SizedBox(
        width: size.width < 580 ? size.width - 36 : 520,
        height: size.height < 720 ? size.height - 60 : 620,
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
                          country.detail.isNotEmpty ? country.detail : '${country.top.length} exit nodes',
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Pressable(
                onTap: () => Navigator.of(context).pop((city: '', node: '')),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: widget.selectedCity.isEmpty && widget.selectedNode.isEmpty
                        ? Ox.blue.withValues(alpha: 0.14)
                        : Ox.field,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: widget.selectedCity.isEmpty && widget.selectedNode.isEmpty
                          ? Ox.blueCta
                          : Ox.hairlineSoft,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 19, color: Ox.link),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Automatic (Best in ${country.name})',
                                style: Ox.body(14, weight: FontWeight.w600)),
                            Text('Compare top exits in ${country.name} and connect to the fastest',
                                style: Ox.body(12, color: Ox.secondary)),
                          ],
                        ),
                      ),
                      if (widget.selectedCity.isEmpty && widget.selectedNode.isEmpty)
                        Icon(Icons.check_circle_rounded, size: 19, color: Ox.link),
                    ],
                  ),
                ),
              ),
            ),
            if (cities.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
                child: Text('Regions & Cities', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.tertiary)),
              ),
              SizedBox(
                height: 48,
                child: _RegionsCitiesScroller(builder: (ctrl) => ListView(
        controller: ctrl,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('All (${country.top.length})'),
                        selected: _cityFilter.isEmpty,
                        onSelected: (_) => setState(() => _cityFilter = ''),
                      ),
                    ),
                    for (final city in cities)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(city),
                          selected: _cityFilter == city,
                          onSelected: (_) => setState(() => _cityFilter = city),
                        ),
                      ),
                  ],
                )),
              ),
              const SizedBox(height: 8),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _loadingGeo ? 'Resolving cities & regions…' : (_cityFilter.isEmpty ? 'Top Exit Nodes' : 'Exit Nodes in $_cityFilter'),
                      style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.tertiary),
                    ),
                  ),
                  if (_cityFilter.isNotEmpty)
                    TextButton(
                      onPressed: () => Navigator.of(context).pop((city: _cityFilter, node: '')),
                      child: Text('Use $_cityFilter', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.link)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                itemCount: relays.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final r = relays[index];
                  final cityLabel = _locationLabelOf(r, country.name);
                  final nodeId = r.ip.isNotEmpty ? r.ip : r.nickname;
                  final isSelected = widget.selectedNode == nodeId && nodeId.isNotEmpty;
                  return Material(
                    color: isSelected ? Ox.blue.withValues(alpha: 0.14) : Ox.field,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop((
                        city: _cityOf(r).isNotEmpty ? _cityOf(r) : _cityFilter,
                        node: nodeId,
                      )),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isSelected ? Ox.blueCta : Ox.hairlineSoft),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(cityLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Ox.body(13.5, weight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(
                                    r.ip.isNotEmpty ? '${r.ip} · ${r.nickname}' : '${r.nickname} · ${r.shortFingerprint}',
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
                                Text(formatBandwidth(r.bandwidth), style: Ox.code(11.5, color: Ox.link)),
                                if (isSelected) Icon(Icons.check_circle_rounded, size: 16, color: Ox.link),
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

/// Desktop + Mobile horizontal scroller with mouse-wheel support and `<` `>` arrow buttons.
class _HorizontalChipScroller extends StatefulWidget {
  const _HorizontalChipScroller({required this.child});

  final Widget child;

  @override
  State<_HorizontalChipScroller> createState() => _HorizontalChipScrollerState();
}

class _HorizontalChipScrollerState extends State<_HorizontalChipScroller> {
  final ScrollController _ctrl = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _nudge(double delta) {
    if (!_ctrl.hasClients) return;
    final target = (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
    _ctrl.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          _ArrowBtn(icon: Icons.chevron_left_rounded, onTap: () => _nudge(-220)),
          const SizedBox(width: 6),
          Expanded(
            child: Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent && _ctrl.hasClients) {
                  final delta = event.scrollDelta.dy != 0 ? event.scrollDelta.dy : event.scrollDelta.dx;
                  final next = (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
                  _ctrl.jumpTo(next);
                }
              },
              child: SingleChildScrollView(
                controller: _ctrl,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: widget.child,
              ),
            ),
          ),
          const SizedBox(width: 6),
          _ArrowBtn(icon: Icons.chevron_right_rounded, onTap: () => _nudge(220)),
        ],
      ),
    );
  }
}

class _ArrowBtn extends StatelessWidget {
  const _ArrowBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: Ox.field,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Ox.hairline),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 17, color: Ox.secondary),
      ),
    );
  }
}

/// Desktop + Mobile horizontal scroller for Regions & Cities with `<` `>` arrows,
/// mouse-wheel horizontal scroll, and a draggable horizontal Scrollbar.
class _RegionsCitiesScroller extends StatefulWidget {
  const _RegionsCitiesScroller({required this.builder});

  final Widget Function(ScrollController controller) builder;

  @override
  State<_RegionsCitiesScroller> createState() => _RegionsCitiesScrollerState();
}

class _RegionsCitiesScrollerState extends State<_RegionsCitiesScroller> {
  final ScrollController _ctrl = ScrollController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _nudge(double delta) {
    if (!_ctrl.hasClients) return;
    final target = (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
    _ctrl.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _CityScrollArrow(icon: Icons.chevron_left_rounded, onTap: () => _nudge(-220)),
        const SizedBox(width: 6),
        Expanded(
          child: Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent && _ctrl.hasClients) {
                final delta = event.scrollDelta.dy != 0 ? event.scrollDelta.dy : event.scrollDelta.dx;
                final next = (_ctrl.offset + delta).clamp(0.0, _ctrl.position.maxScrollExtent);
                _ctrl.jumpTo(next);
              }
            },
            child: Scrollbar(
              controller: _ctrl,
              thumbVisibility: true,
              thickness: 4,
              radius: const Radius.circular(99),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: widget.builder(_ctrl),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        _CityScrollArrow(icon: Icons.chevron_right_rounded, onTap: () => _nudge(220)),
      ],
    );
  }
}

class _CityScrollArrow extends StatelessWidget {
  const _CityScrollArrow({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: Ox.field,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: Ox.hairline),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 17, color: Ox.secondary),
        ),
      ),
    );
  }
}

/// Builds the prioritized `--tor-exit-ips` target CSV for [country] given [city] and [node].
/// - `exact:<ip>` is checked first (Tier 1 exact selected exit node)
/// - `sub:<a.b.c.>` matches the same /24 hosting cluster in that city (Tier 2)
/// - Plain `<ip>` entries match any sibling exit relay in the selected [city] (Tier 2)
String _buildTorExitIpsTarget(TorExitCountry country, String city, String node) {
  final targets = <String>[];
  final seen = <String>{};
  final ipv4 = RegExp(r'^\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}$');

  void addTarget(String v) {
    if (v.isEmpty || seen.contains(v) || targets.length >= 42) return;
    seen.add(v);
    targets.add(v);
  }

  String? prefix24(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return null;
    return '${parts[0]}.${parts[1]}.${parts[2]}.';
  }

  final cleanNode = node.trim();
  final cleanCity = canonCityKey(city);

  // 1) Exact node IP + its /24 subnet prefix
  if (cleanNode.isNotEmpty) {
    if (ipv4.hasMatch(cleanNode)) {
      addTarget('exact:$cleanNode');
      final p24 = prefix24(cleanNode);
      if (p24 != null) addTarget('sub:$p24');
    } else {
      for (final r in country.top) {
        if (r.nickname.toLowerCase() == cleanNode.toLowerCase() && ipv4.hasMatch(r.ip)) {
          addTarget('exact:${r.ip}');
          final p24 = prefix24(r.ip);
          if (p24 != null) addTarget('sub:$p24');
          break;
        }
      }
    }
  }

  // 2) Prioritize /24 subnet prefixes for the chosen city BEFORE individual IPs so
  // large cities (e.g. New York with 45+ relays) never lose subnet matching to the 42-entry cap.
  if (cleanCity.isNotEmpty) {
    for (final r in country.top) {
      if (isExcludedTowixCity(country.code, r.city)) continue;
      final loc = canonCityKey(r.city.isNotEmpty ? r.city : r.region);
      if (loc == cleanCity && ipv4.hasMatch(r.ip)) {
        final p24 = prefix24(r.ip);
        if (p24 != null) addTarget('sub:$p24');
      }
    }
    for (final r in country.top) {
      if (isExcludedTowixCity(country.code, r.city)) continue;
      final loc = canonCityKey(r.city.isNotEmpty ? r.city : r.region);
      if (loc == cleanCity && ipv4.hasMatch(r.ip)) {
        addTarget(r.ip);
      }
    }
  }

  return targets.join(',');
}

Future<void> _showAllRelaysModal(BuildContext context, String areaName, List<TorExitRelay> relays) {
  var query = '';
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'All relays',
    barrierColor: Colors.black.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? relays
              : relays.where((r) {
                  return r.nickname.toLowerCase().contains(q) ||
                      r.city.toLowerCase().contains(q) ||
                      r.ip.toLowerCase().contains(q);
                }).toList(growable: false);

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 560),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Material(
                  color: Ox.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: Ox.hairline),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'All relays in $areaName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Ox.body(16, weight: FontWeight.w700),
                                  ),
                                  Text(
                                    '${filtered.length} of ${relays.length} verified relays',
                                    style: Ox.body(12, color: Ox.tertiary),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(ctx).pop(),
                              icon: Icon(Icons.close_rounded, size: 20, color: Ox.secondary),
                              tooltip: 'Close',
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          onChanged: (v) => setModalState(() => query = v),
                          style: Ox.body(13),
                          decoration: InputDecoration(
                            hintText: 'Search by nickname, city, or IP...',
                            hintStyle: Ox.body(13, color: Ox.tertiary),
                            prefixIcon: Icon(Icons.search_rounded, size: 18, color: Ox.tertiary),
                            filled: true,
                            fillColor: Ox.field,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Ox.hairlineSoft),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: Ox.hairlineSoft),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (ctx, listBox) {
                              final compact = listBox.maxWidth < 460;
                              return ListView.builder(
                                itemCount: filtered.length,
                                itemExtent: compact ? 48 : 34,
                                itemBuilder: (ctx, idx) {
                                  final r = filtered[idx];
                                  final loc = r.ip.isNotEmpty
                                      ? '${r.city.isNotEmpty ? '${r.city} · ' : ''}${r.ip}'
                                      : (r.city.isNotEmpty ? r.city : r.shortFingerprint);
                                  if (compact) {
                                    return Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '#${idx + 1}  ${r.nickname}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Ox.body(13, weight: FontWeight.w500),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              formatBandwidth(r.bandwidth),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: Ox.code(11.5, color: Ox.secondary),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          loc,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Ox.code(11, color: Ox.tertiary),
                                        ),
                                      ],
                                    );
                                  }
                                  return Row(
                                    children: [
                                      SizedBox(
                                        width: 44,
                                        child: Text('#${idx + 1}', maxLines: 1, softWrap: false, style: Ox.code(12, color: Ox.tertiary)),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: Text(
                                          r.nickname,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Ox.body(13, weight: FontWeight.w500),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          loc,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.right,
                                          style: Ox.code(11, color: Ox.tertiary),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      SizedBox(
                                        width: 78,
                                        child: Text(
                                          formatBandwidth(r.bandwidth),
                                          maxLines: 1,
                                          softWrap: false,
                                          textAlign: TextAlign.right,
                                          style: Ox.code(11.5, color: Ox.secondary),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          ),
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
    },
  );
}

