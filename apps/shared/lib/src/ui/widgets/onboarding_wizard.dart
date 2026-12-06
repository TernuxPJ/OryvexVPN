import 'package:flutter_svg/flutter_svg.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'brand.dart';
import 'motion.dart';

/// Fully responsive (Android + Windows) animated first-run Setup Wizard:
/// Step 0: "Hello." -> "Welcome to OryvexVPN" smooth intro sequence
/// Step 1: 20 browser-style Dark + Accent themes with instant live preview
/// Step 2: Preferred default connection selector + Finish
class OnboardingWizard extends StatefulWidget {
  const OnboardingWizard({
    super.key,
    required this.controller,
    required this.onComplete,
  });

  final CoreController controller;
  final VoidCallback onComplete;

  @override
  State<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends State<OnboardingWizard> {
  int _step = 0;
  int _introPhase = 0;
  Timer? _t1;
  Timer? _t2;

  @override
  void initState() {
    super.initState();
    _t1 = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _introPhase = 1);
    });
    _t2 = Timer(const Duration(milliseconds: 480), () {
      if (mounted) setState(() => _introPhase = 2);
    });
  }

  @override
  void dispose() {
    _t1?.cancel();
    _t2?.cancel();
    super.dispose();
  }

  void _pickTheme(String id) {
    Ox.applyAccentTheme(id);
    widget.controller.updateSettings((x) => x.accentTheme = id);
    setState(() {});
  }

  void _finish() {
    widget.controller.updateSettings((x) => x.onboardingDone = true);
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final activePreset = Ox.presetById(s.accentTheme);

    return Material(
      color: Ox.canvas,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 560;
            final padH = compact ? 16.0 : 28.0;
            return Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.75),
                          radius: 1.15,
                          colors: [
                            activePreset.primary.withValues(alpha: 0.16),
                            Ox.canvas,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(padH, 52, padH, 56),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 108).clamp(240.0, 2000.0),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 420),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.05),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            ),
                            child: switch (_step) {
                              0 => _buildIntroStep(activePreset, compact),
                              1 => _buildThemeStep(activePreset, compact, constraints.maxWidth - padH * 2),
                              _ => _buildConnectionStep(activePreset, s.protocol, compact),
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 12,
                  child: TextButton(
                    onPressed: _finish,
                    child: Text('Skip', style: Ox.body(13.5, color: Ox.secondary, weight: FontWeight.w500)),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < 3; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: _step == i ? 24 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _step == i ? activePreset.primary : Ox.hairlineSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildIntroStep(OxAccentPreset preset, bool compact) {
    return Column(
      key: const ValueKey('intro-step'),
      mainAxisSize: MainAxisSize.min,
      children: [
        OxLogoTile(size: compact ? 54 : 64),
        SizedBox(height: compact ? 22 : 28),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 520),
          switchInCurve: Curves.easeOutCubic,
          child: _introPhase == 0
              ? Text(
                  'Hello.',
                  key: const ValueKey('hello'),
                  textAlign: TextAlign.center,
                  style: Ox.headline(compact ? 36 : 44, weight: FontWeight.w700, color: Ox.text),
                )
              : Column(
                  key: const ValueKey('welcome'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Welcome to OryvexVPN',
                      textAlign: TextAlign.center,
                      style: Ox.headline(compact ? 26 : 34, weight: FontWeight.w700, color: Ox.text),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'v3.0.0 · 12 Anti-Censorship Engines · Private, Fast & Zero-Compromise',
                      textAlign: TextAlign.center,
                      style: Ox.body(compact ? 13.5 : 14.5, color: Ox.secondary, height: 1.45),
                    ),
                  ],
                ),
        ),
        SizedBox(height: compact ? 28 : 36),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 420),
          opacity: _introPhase >= 2 ? 1.0 : 0.0,
          child: IgnorePointer(
            ignoring: _introPhase < 2,
            child: Pressable(
              onTap: () => setState(() => _step = 1),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: compact ? 24 : 28, vertical: 14),
                decoration: BoxDecoration(
                  color: preset.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Get Started', style: Ox.body(15, weight: FontWeight.w600, color: Ox.onAccent)),
                    const SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 18, color: Ox.onAccent),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildThemeStep(OxAccentPreset preset, bool compact, double maxW) {
    final innerW = (maxW - (compact ? 32 : 48)).clamp(240.0, 632.0);
    final cols = compact ? 2 : 4;
    final tileW = ((innerW - (cols - 1) * 8) / cols).floorToDouble();

    return Container(
      key: const ValueKey('theme-step'),
      padding: EdgeInsets.all(compact ? 16 : 24),
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: preset.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choose your Dark Theme', style: Ox.headline(compact ? 20 : 24, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Always sleek Obsidian Dark — pick your favorite accent (${preset.name}).',
            style: Ox.body(13, color: Ox.secondary),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in Ox.accentPresets)
                Pressable(
                  onTap: () => _pickTheme(p.id),
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: tileW,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(
                      color: preset.id == p.id ? p.primary.withValues(alpha: 0.16) : Ox.field,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: preset.id == p.id ? p.primary : Ox.hairlineSoft,
                        width: preset.id == p.id ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [p.hi, p.primary]),
                            border: Border.all(color: Ox.onAccent.withValues(alpha: 0.35)),
                          ),
                          child: preset.id == p.id
                              ? Icon(Icons.check_rounded, size: 12, color: Ox.onAccent)
                              : null,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            p.name.replaceAll(' & Black', ''),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Ox.body(12, weight: FontWeight.w600, color: Ox.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => setState(() => _step = 0),
                child: Text('Back', style: Ox.body(13.5, color: Ox.secondary)),
              ),
              Pressable(
                onTap: () => setState(() => _step = 2),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                  decoration: BoxDecoration(
                    color: preset.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('Next', style: Ox.body(14, weight: FontWeight.w600, color: Ox.onAccent)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionStep(OxAccentPreset preset, String currentProto, bool compact) {
    const starterRoutes = <(String, String, String)>[
      ('auto', 'Auto (Smart)', 'Races WireGuard, MASQUE & Gool automatically'),
      ('towix', 'Towix', '52 countries & 200+ cities with real city/node IP matching'),
      ('astral', 'Astral', 'Strict 25-country adaptive stealth routing'),
      ('cbypass', 'CBypass', 'Userspace DPI desync proxy at full native ISP speed'),
      ('vpngate', 'VPNGate', 'Free volunteer OpenVPN relays with live Worker relay'),
      ('xray', 'Xray', 'VLESS, VMess, Trojan, SS & subscription configs'),
    ];

    return Container(
      key: const ValueKey('conn-step'),
      padding: EdgeInsets.all(compact ? 16 : 24),
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: preset.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Pick your Starting Engine', style: Ox.headline(compact ? 20 : 24, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Switch between all 12 connections anytime from the Connect screen.',
            style: Ox.body(13, color: Ox.secondary),
          ),
          const SizedBox(height: 14),
          for (final (id, title, sub) in starterRoutes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                onTap: () => widget.controller.updateSettings((x) => x.protocol = id),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                  decoration: BoxDecoration(
                    color: currentProto == id ? preset.primary.withValues(alpha: 0.14) : Ox.field,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: currentProto == id ? preset.primary : Ox.hairlineSoft,
                    ),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SvgPicture.asset(
                        'assets/protocols/$id.svg',
                        package: 'oryvex_shared',
                        width: 38,
                        height: 38,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: Ox.body(13.5, weight: FontWeight.w600)),
                            Text(sub, style: Ox.body(11.5, color: Ox.secondary)),
                          ],
                        ),
                      ),
                      if (currentProto == id)
                        Icon(Icons.check_circle_rounded, size: 18, color: preset.primary),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => setState(() => _step = 1),
                child: Text('Back', style: Ox.body(13.5, color: Ox.secondary)),
              ),
              Pressable(
                onTap: _finish,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  decoration: BoxDecoration(
                    color: preset.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('Start OryvexVPN', style: Ox.body(14, weight: FontWeight.w600, color: Ox.onAccent)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
