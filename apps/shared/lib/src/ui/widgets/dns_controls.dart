import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/dns_engine.dart';
import '../theme.dart';
import 'motion.dart';
import 'ox_toast.dart';

/// Interactive Direct / DNS resolver picker, "+ Add" custom DNS modal, and live UDP race panel
/// shown in the Connect page whenever the "DNS" route is selected (Mobile & Desktop).
class DnsControls extends StatefulWidget {
  const DnsControls({super.key, required this.controller});

  final CoreController controller;

  @override
  State<DnsControls> createState() => _DnsControlsState();
}

class _DnsControlsState extends State<DnsControls> {
  DnsCategory? _filter;

  Color _latencyColor(int ms) {
    if (ms <= 90) return Ox.ok;
    if (ms <= 220) return Ox.warn;
    return const Color(0xFFFF5C72);
  }

  Future<void> _openAddDnsModal(BuildContext context, CoreController c) async {
    final nameCtrl = TextEditingController();
    final primaryCtrl = TextEditingController();
    final secondaryCtrl = TextEditingController();
    var setActive = true;
    String? errorText;

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Add custom DNS',
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogCtx, _, __) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Center(
              child: Material(
                color: Colors.transparent,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF06090F),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF3B82F6).withValues(alpha: 0.45)),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0A6CFF).withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(color: const Color(0xFF3B82F6).withValues(alpha: 0.45)),
                                ),
                                child: const Icon(Icons.dns_rounded, size: 20, color: Color(0xFF60A5FA)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Add Custom DNS', style: Ox.headline(16.5, weight: FontWeight.w700)),
                                    Text(
                                      'Add a custom IPv4 resolver to your DNS list',
                                      style: Ox.body(11.5, color: Ox.secondary),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.of(dialogCtx).pop(),
                                icon: const Icon(Icons.close_rounded, size: 19),
                                color: Ox.secondary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text('DNS Name', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: nameCtrl,
                            style: Ox.body(13.5, color: Ox.text),
                            decoration: InputDecoration(
                              hintText: 'e.g. My Gaming DNS',
                              hintStyle: Ox.body(12.5, color: Ox.muted),
                              filled: true,
                              fillColor: Ox.field,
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
                          Text('Primary DNS (IPv4)', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: primaryCtrl,
                            keyboardType: TextInputType.number,
                            style: Ox.code(13, color: Ox.text),
                            decoration: InputDecoration(
                              hintText: 'e.g. 10.202.10.10',
                              hintStyle: Ox.code(12, color: Ox.muted),
                              filled: true,
                              fillColor: Ox.field,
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
                          Text('Secondary DNS (IPv4 · optional)', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.secondary)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: secondaryCtrl,
                            keyboardType: TextInputType.number,
                            style: Ox.code(13, color: Ox.text),
                            decoration: InputDecoration(
                              hintText: 'e.g. 10.202.10.11',
                              hintStyle: Ox.code(12, color: Ox.muted),
                              filled: true,
                              fillColor: Ox.field,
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
                          const SizedBox(height: 10),
                          Pressable(
                            onTap: () => setModalState(() => setActive = !setActive),
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                children: [
                                  Icon(
                                    setActive ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                    size: 19,
                                    color: setActive ? const Color(0xFF3B82F6) : Ox.muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Select as active Primary DNS immediately',
                                      style: Ox.body(12.5, color: Ox.text),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (errorText != null) ...[
                            const SizedBox(height: 8),
                            Text(errorText!, style: Ox.body(12, color: const Color(0xFFFF5C72))),
                          ],
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Pressable(
                                  onTap: () => Navigator.of(dialogCtx).pop(),
                                  borderRadius: BorderRadius.circular(11),
                                  child: Container(
                                    height: 40,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: Ox.field,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(color: Ox.hairline),
                                    ),
                                    child: Text('Cancel', style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.secondary)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Pressable(
                                  onTap: () async {
                                    final primary = primaryCtrl.text.trim();
                                    final secondary = secondaryCtrl.text.trim();
                                    final label = nameCtrl.text.trim().isEmpty ? primary : nameCtrl.text.trim();
                                    if (!DirectDnsEngine.isIpv4(primary)) {
                                      setModalState(() => errorText = 'Enter a valid IPv4 address for Primary DNS.');
                                      return;
                                    }
                                    if (secondary.isNotEmpty && !DirectDnsEngine.isIpv4(secondary)) {
                                      setModalState(() => errorText = 'Secondary DNS must be a valid IPv4 address.');
                                      return;
                                    }
                                    Navigator.of(dialogCtx).pop();
                                    await c.updateSettings((x) {
                                      final lines = x.dnsUserList
                                          .split('\n')
                                          .map((l) => l.trim())
                                          .where((l) => l.isNotEmpty)
                                          .toList();
                                      lines.add('$primary $label');
                                      if (secondary.isNotEmpty) {
                                        lines.add('$secondary $label 2');
                                      }
                                      x.dnsUserList = lines.join('\n');
                                      if (setActive) {
                                        x.dnsPrimary = primary;
                                        if (secondary.isNotEmpty) x.dnsSecondary = secondary;
                                        x.dnsAutoSelect = false;
                                      }
                                    });
                                    if (context.mounted) {
                                      OxToast.show(context, 'Added DNS "$label" ($primary).');
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(11),
                                  child: Container(
                                    height: 40,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: Ox.blueCta,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Text('Save DNS', style: Ox.body(13.5, weight: FontWeight.w600, color: Colors.white)),
                                  ),
                                ),
                              ),
                            ],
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

    nameCtrl.dispose();
    primaryCtrl.dispose();
    secondaryCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.settings;
    final servers = DirectDnsEngine.activeServers(
      userList: s.dnsUserList,
      disabledDefaults: s.dnsDisabledDefaults,
    );
    final filtered = _filter == null
        ? servers
        : servers.where((e) => e.category == _filter).toList(growable: false);
    final byIp = <String, DnsRaceResult>{
      for (final r in c.dnsRaceResults) r.server.ip: r,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ox.field,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Ox.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.dns_rounded, size: 18, color: Color(0xFF3B82F6)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Direct DNS Resolvers', style: Ox.body(14, weight: FontWeight.w600)),
                    Text(
                      s.dnsPrimary.trim().isNotEmpty
                          ? 'Primary: ${DirectDnsEngine.nameForIp(s.dnsPrimary, userList: s.dnsUserList)} (${s.dnsPrimary})'
                          : 'Auto-picks fastest resolver on connect',
                      style: Ox.body(12, color: Ox.secondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: () => unawaited(_openAddDnsModal(context, c)),
                semanticLabel: 'Add custom DNS',
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Ox.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Ox.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add_rounded, size: 15, color: Color(0xFF60A5FA)),
                      const SizedBox(width: 4),
                      Text('Add', style: Ox.body(12, weight: FontWeight.w600, color: Ox.text)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Pressable(
                onTap: c.dnsRacing ? null : () => c.runDnsRace(applyWinner: true),
                semanticLabel: 'Race DNS resolvers',
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: c.dnsRacing ? Ox.surface : Ox.blueCta,
                    borderRadius: BorderRadius.circular(999),
                    border: c.dnsRacing ? Border.all(color: Ox.hairline) : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.dnsRacing)
                        const SizedBox(
                          width: 13,
                          height: 13,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF60A5FA)),
                        )
                      else
                        const Icon(Icons.speed_rounded, size: 14, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        c.dnsRacing ? 'Racing…' : 'Race DNS',
                        style: Ox.body(12.5, weight: FontWeight.w600, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChip(
                  label: 'All (${servers.length})',
                  selected: _filter == null,
                  onTap: () => setState(() => _filter = null),
                ),
                for (final cat in DnsCategory.values)
                  if (servers.any((e) => e.category == cat))
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _FilterChip(
                        label: cat.label,
                        selected: _filter == cat,
                        onTap: () => setState(() => _filter = cat),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final srv in filtered)
                _ResolverTile(
                  server: srv,
                  race: byIp[srv.ip],
                  isPrimary: s.dnsPrimary.trim() == srv.ip,
                  isSecondary: s.dnsSecondary.trim() == srv.ip,
                  latencyColor: _latencyColor,
                  onTap: () => c.updateSettings((x) {
                    if (x.dnsPrimary.trim() == srv.ip) {
                      x.dnsAutoSelect = true;
                      x.dnsPrimary = '';
                    } else {
                      if (x.dnsPrimary.trim().isNotEmpty && x.dnsPrimary.trim() != srv.ip) {
                        x.dnsSecondary = x.dnsPrimary.trim();
                      }
                      x.dnsPrimary = srv.ip;
                      x.dnsAutoSelect = false;
                    }
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0A6CFF).withValues(alpha: 0.22) : Ox.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? const Color(0xFF3B82F6) : Ox.hairline,
          ),
        ),
        child: Text(
          label,
          style: Ox.body(
            12,
            weight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? const Color(0xFFE0ECFF) : Ox.secondary,
          ),
        ),
      ),
    );
  }
}

class _ResolverTile extends StatelessWidget {
  const _ResolverTile({
    required this.server,
    required this.race,
    required this.isPrimary,
    required this.isSecondary,
    required this.latencyColor,
    required this.onTap,
  });

  final DnsServerEntry server;
  final DnsRaceResult? race;
  final bool isPrimary;
  final bool isSecondary;
  final Color Function(int ms) latencyColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final med = race?.medianMs;
    final active = isPrimary || isSecondary;
    return Pressable(
      onTap: onTap,
      semanticLabel: '${server.name} ${server.ip}',
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: isPrimary
              ? const Color(0xFF0A6CFF).withValues(alpha: 0.18)
              : (isSecondary ? Ox.surface : Ox.surface.withValues(alpha: 0.72)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPrimary
                ? const Color(0xFF3B82F6)
                : (isSecondary ? const Color(0xFF3B82F6).withValues(alpha: 0.45) : Ox.hairline),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      server.name,
                      style: Ox.body(
                        12.5,
                        weight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? Ox.text : Ox.secondary,
                      ),
                    ),
                    if (isPrimary) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0A6CFF),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text('1st', style: Ox.code(9.5, weight: FontWeight.w700, color: Colors.white)),
                      ),
                    ] else if (isSecondary) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: Ox.field,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Ox.hairline),
                        ),
                        child: Text('2nd', style: Ox.code(9.5, weight: FontWeight.w700, color: Ox.secondary)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text(server.ip, style: Ox.code(11, color: Ox.muted)),
              ],
            ),
            if (race != null) ...[
              const SizedBox(width: 10),
              Text(
                med != null ? '$med ms' : 'Fail',
                style: Ox.code(
                  11.5,
                  weight: FontWeight.w700,
                  color: med != null ? latencyColor(med) : const Color(0xFFFF5C72),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
