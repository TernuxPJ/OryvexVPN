import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../theme.dart';
import 'brand.dart';
import 'motion.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Instant, responsive, full IN & OUT animated Setup Wizard:
/// - Smooth fadeIn + scaleIn + slideInUp on open
/// - Directional horizontal slide + fade + scale IN & OUT between steps
/// - Smooth fadeOut + scaleOut + slideOutUp when clicking "Start OryvexVPN" or "Skip"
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

class _OnboardingWizardState extends State<OnboardingWizard>
    with TickerProviderStateMixin {
  int _step = 0;
  int _prevStep = 0;
  int _introPhase = 2;
  bool _isClosing = false;
  Timer? _t1;
  Timer? _t2;

  late final AnimationController _overlayCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 180),
  );

  late final Animation<double> _overlayFade = CurvedAnimation(
    parent: _overlayCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  late final Animation<double> _overlayScale = Tween<double>(
    begin: 0.94,
    end: 1.0,
  ).animate(CurvedAnimation(
    parent: _overlayCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  ));

  late final Animation<Offset> _overlaySlide = Tween<Offset>(
    begin: const Offset(0, 0.035),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _overlayCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  ));

  @override
  void initState() {
    super.initState();
    _overlayCtrl.forward();
    // Snappy intro sequence (button clickable immediately after 280ms)
    _t1 = Timer(const Duration(milliseconds: 280), () {
      if (mounted) setState(() => _introPhase = 1);
    });
    _t2 = Timer(const Duration(milliseconds: 520), () {
      if (mounted) setState(() => _introPhase = 2);
    });
  }

  @override
  void dispose() {
    _t1?.cancel();
    _t2?.cancel();
    _overlayCtrl.dispose();
    super.dispose();
  }

  void _goToStep(int next) {
    if (_isClosing || next == _step) return;
    setState(() {
      _prevStep = _step;
      _step = next;
    });
  }

  void _pickTheme(String id) {
    Ox.applyAccentTheme(id);
    widget.controller.updateSettings((x) => x.accentTheme = id);
    setState(() {});
  }

  Future<void> _finish() async {
    if (_isClosing) return;
    _isClosing = true;
    // Play full smooth OUT animation (fadeOut + scaleOut + slideOut) before unmounting
    if (!context.reduceMotion) {
      await _overlayCtrl.reverse();
    }
    if (!mounted) return;
    widget.controller.updateSettings((x) => x.onboardingDone = true);
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final activePreset = Ox.presetById(s.accentTheme);
    final goingForward = _step >= _prevStep;

    return FadeTransition(
      opacity: _overlayFade,
      child: SlideTransition(
        position: _overlaySlide,
        child: ScaleTransition(
          scale: _overlayScale,
          child: Material(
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
                                  activePreset.primary.withValues(alpha: 0.14),
                                  Ox.canvas,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: EdgeInsets.fromLTRB(padH, 6, 8, 0),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _finish,
                                child: Text('Skip', style: Ox.body(13.5, color: Ox.secondary, weight: FontWeight.w500)),
                              ),
                            ),
                          ),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, bodyBox) {
                                final padV = compact ? 10.0 : 18.0;
                                return SingleChildScrollView(
                                  padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: (bodyBox.maxHeight - padV * 2).clamp(200.0, 2000.0),
                                    ),
                                    child: Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 680),
                                        child: AnimatedSwitcher(
                                          duration: const Duration(milliseconds: 180),
                                          reverseDuration: const Duration(milliseconds: 220),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          transitionBuilder: (child, anim) {
                                            final isEntering = child.key == ValueKey<String>(_stepKey(_step));
                                            final dx = isEntering
                                                ? (goingForward ? 0.06 : -0.06)
                                                : (goingForward ? -0.06 : 0.06);
                                            return FadeTransition(
                                              opacity: anim,
                                              child: SlideTransition(
                                                position: Tween<Offset>(
                                                  begin: Offset(dx, 0),
                                                  end: Offset.zero,
                                                ).animate(anim),
                                                child: ScaleTransition(
                                                  scale: Tween<double>(begin: 0.97, end: 1.0).animate(anim),
                                                  child: child,
                                                ),
                                              ),
                                            );
                                          },
                                          child: switch (_step) {
                                            0 => _buildIntroStep(activePreset, compact),
                                            1 => _buildThemeStep(activePreset, compact),
                                            _ => _buildConnectionStep(activePreset, s.protocol, compact),
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 10, 0, 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < 3; i++)
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOutCubic,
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
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _stepKey(int s) => switch (s) {
        0 => 'intro-step',
        1 => 'theme-step',
        _ => 'conn-step',
      };

  Widget _buildIntroStep(OxAccentPreset preset, bool compact) {
    final onAcc = Ox.onAccent;
    return Column(
      key: const ValueKey<String>('intro-step'),
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(size: compact ? 54 : 64),
        SizedBox(height: compact ? 20 : 26),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          reverseDuration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(anim),
              child: child,
            ),
          ),
          child: _introPhase == 0
              ? Text(
                  'Hello.',
                  key: const ValueKey<String>('hello'),
                  textAlign: TextAlign.center,
                  style: Ox.headline(compact ? 36 : 44, weight: FontWeight.w700, color: Ox.text),
                )
              : Column(
                  key: const ValueKey<String>('welcome'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Welcome to OryvexVPN',
                      textAlign: TextAlign.center,
                      style: Ox.headline(compact ? 26 : 34, weight: FontWeight.w700, color: Ox.text),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '12 Anti-Censorship Connections · Private, Fast & Zero-Compromise',
                      textAlign: TextAlign.center,
                      style: Ox.body(compact ? 13.5 : 14.5, color: Ox.secondary, height: 1.45),
                    ),
                  ],
                ),
        ),
        SizedBox(height: compact ? 24 : 32),
        AnimatedScale(
          scale: _introPhase >= 1 ? 1.0 : 0.92,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 280),
            opacity: _introPhase >= 1 ? 1.0 : 0.0,
            child: Pressable(
              onTap: () => _goToStep(1),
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
                    Text('Get Started', style: Ox.body(15, weight: FontWeight.w600, color: onAcc)),
                    const SizedBox(width: 8),
                    Icon(Icons.arrow_forward_rounded, size: 18, color: onAcc),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildThemeStep(OxAccentPreset preset, bool compact) {
    final onAcc = Ox.onAccent;

    return Container(
      key: const ValueKey<String>('theme-step'),
      padding: EdgeInsets.all(compact ? 14 : 24),
      decoration: BoxDecoration(
        color: Ox.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: preset.primary.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Choose your Dark Theme', style: Ox.headline(compact ? 19 : 24, weight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Always sleek Obsidian Dark — pick your favorite accent (${preset.name}).',
            style: Ox.body(compact ? 12.5 : 13, color: Ox.secondary),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, gridBox) {
              final w = gridBox.maxWidth;
              final cols = w >= 520 ? 4 : (w >= 380 ? 3 : 2);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: Ox.accentPresets.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: compact ? 42 : 40,
                ),
                itemBuilder: (context, idx) {
                  final p = Ox.accentPresets[idx];
                  final selected = preset.id == p.id;
                  return Pressable(
                    onTap: () => _pickTheme(p.id),
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.centerLeft,
                      padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 10),
                      decoration: BoxDecoration(
                        color: selected ? p.primary.withValues(alpha: 0.16) : Ox.field,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? p.primary : Ox.hairlineSoft,
                          width: selected ? 1.5 : 1.0,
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
                              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                            ),
                            child: selected
                                ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                                : null,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              p.name.replaceAll(' & Black', ''),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Ox.body(compact ? 11.5 : 12, weight: FontWeight.w600, color: Ox.text),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: () => _goToStep(0),
                child: Text('Back', style: Ox.body(13.5, color: Ox.secondary)),
              ),
              Pressable(
                onTap: () => _goToStep(2),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
                  decoration: BoxDecoration(
                    color: preset.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('Next', style: Ox.body(14, weight: FontWeight.w600, color: onAcc)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConnectionStep(OxAccentPreset preset, String currentProto, bool compact) {
    final onAcc = Ox.onAccent;
    const starterRoutes = <(String, String, String)>[
      ('auto', 'Auto (Smart)', 'Races WireGuard, MASQUE & Gool automatically'),
      ('towix', 'Towix', '52 countries & 200+ cities with real city/node IP matching'),
      ('xray', 'Xray', 'VLESS, VMess, Trojan, SS & subscription configs'),
      ('astral', 'Astral', 'Gool · MIM · WireGuard · MASQUE + Astral Core 25+ countries'),
    ];

    return Container(
      key: const ValueKey<String>('conn-step'),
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
                onTap: () {
                  widget.controller.updateSettings((x) => x.protocol = id);
                  setState(() {});
                },
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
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
                      AnimatedScale(
                        scale: currentProto == id ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutBack,
                        child: Icon(Icons.check_circle_rounded, size: 18, color: preset.primary),
                      ),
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
                onPressed: () => _goToStep(1),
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
                  child: Text('Start OryvexVPN', style: Ox.body(14, weight: FontWeight.w600, color: onAcc)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
