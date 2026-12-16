import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/controller.dart';
import '../../core/settings.dart';
import '../theme.dart';
import 'brand.dart';
import 'motion.dart';

class _OnboardingProfile {
  const _OnboardingProfile({
    required this.id,
    required this.title,
    required this.tag,
    required this.subtitle,
    required this.specs,
    required this.icon,
  });

  final String id;
  final String title;
  final String tag;
  final String subtitle;
  final List<String> specs;
  final IconData icon;
}

const _kProfiles = <_OnboardingProfile>[
  _OnboardingProfile(
    id: 'smart_auto',
    title: 'Smart Auto Cascade',
    tag: 'Recommended',
    subtitle: 'Tests Default, Shatel/Fiber H3+STUN+SNI, HTTP/2 TCP & Anti-DPI in sequence across all 4 core routes.',
    specs: ['Auto-Test All 4 Cores', 'H3 → HTTP/2 Fallback', 'Auto SNI'],
    icon: Icons.alt_route_rounded,
  ),
  _OnboardingProfile(
    id: 'astral_pro',
    title: 'Astral Recommended',
    tag: 'Astral',
    subtitle: 'Stable high-speed Astral Core preset with Gool over HTTP/2 and dual-stack routing.',
    specs: ['Gool', 'HTTP/2', 'chatgpt.com', 'Fragment OFF', 'IP: Both'],
    icon: Icons.public_rounded,
  ),
  _OnboardingProfile(
    id: 'shatel_fiber',
    title: 'Shatel & Mokhaberat Fiber',
    tag: 'ADSL / FTTH',
    subtitle: 'Highest success rate on Shatel, Mokhaberat Fiber & home broadband using HTTP/3 + STUN + live SNI.',
    specs: ['WG · MASQUE · M² · Gool', 'HTTP/3 + STUN', 'Auto SNI'],
    icon: Icons.router_rounded,
  ),
  _OnboardingProfile(
    id: 'mobile_h2',
    title: 'Mobile & UDP-Blocked',
    tag: 'MCI / Irancell',
    subtitle: 'Bypasses UDP/QUIC throttling on mobile carriers by routing all 4 cores directly over TCP HTTP/2.',
    specs: ['WG · MASQUE · M² · Gool', 'HTTP/2 TCP', 'Auto SNI'],
    icon: Icons.signal_cellular_alt_rounded,
  ),
  _OnboardingProfile(
    id: 'dpi_stealth',
    title: 'Anti-DPI Max Stealth',
    tag: 'Heavy DPI',
    subtitle: 'Enables TLS ClientHello fragmentation and aggressive packet noize across all 4 core protocols.',
    specs: ['All 4 Cores (H2)', 'TLS Fragment ON', 'Aggressive Noize'],
    icon: Icons.shield_outlined,
  ),
  _OnboardingProfile(
    id: 'shard_edge',
    title: 'SHARD Cloudflare Edge',
    tag: 'VLESS / Trojan',
    subtitle: 'Zero-config VLESS/Trojan pool raced across 50 clean Cloudflare edges with Smart Split.',
    specs: ['SHARD Engine', '22-Source Pool', 'Real-Ping Race'],
    icon: Icons.hub_outlined,
  ),
  _OnboardingProfile(
    id: 'mitm_front',
    title: 'MITM Domain Fronting',
    tag: 'Serverless',
    subtitle: 'Local Xray v26 fronting for Google, YouTube, Meta & Fastly with zero remote VPN server.',
    specs: ['MITM Local', 'Xray v26', 'No VPN Server'],
    icon: Icons.layers_outlined,
  ),
  _OnboardingProfile(
    id: 'towix_auto',
    title: 'Towix Core',
    tag: 'HTTPS Stealth',
    subtitle: 'Disguises traffic as standard HTTPS with warm-cache resume and 30 exit countries.',
    specs: ['Towix Core', 'HTTPS Disguise', '30 Countries'],
    icon: Icons.language_rounded,
  ),
  _OnboardingProfile(
    id: 'snispoof_clean',
    title: 'SNI Spoofing Direct',
    tag: 'Packet-Level',
    subtitle: 'Rewrites TLS ClientHello SNI using the live mirror clean-SNI pool.',
    specs: ['SNI Spoof', 'Mirror SNI Pool', 'Low Overhead'],
    icon: Icons.swap_horiz_rounded,
  ),
  _OnboardingProfile(
    id: 'default_clean',
    title: 'Clean Default',
    tag: 'Standard',
    subtitle: 'Unmodified baseline settings across WireGuard, MASQUE, MASQUE² and Gool.',
    specs: ['Auto Protocol', 'Balanced Scan', 'Default'],
    icon: Icons.tune_rounded,
  ),
];

/// Clean, native 3-step Setup Wizard with 10 curated ISP/network profiles.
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
  bool _isClosing = false;
  late String _selectedProfile;

  late final AnimationController _overlayCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    reverseDuration: const Duration(milliseconds: 160),
  );

  late final Animation<double> _overlayFade = CurvedAnimation(
    parent: _overlayCtrl,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  @override
  void initState() {
    super.initState();
    _selectedProfile = widget.controller.settings.connectionProfile;
    if (!_kProfiles.any((p) => p.id == _selectedProfile)) {
      _selectedProfile = 'smart_auto';
    }
    _overlayCtrl.forward();
  }

  @override
  void dispose() {
    _overlayCtrl.dispose();
    super.dispose();
  }

  void _goToStep(int next) {
    if (_isClosing || next == _step || next < 0 || next > 2) return;
    setState(() {
      _prevStep = _step;
      _step = next;
    });
  }

  void _selectProfile(String id) {
    setState(() => _selectedProfile = id);
    widget.controller.updateSettings((x) => x.applyConnectionProfile(id));
  }

  void _pickTheme(String id) {
    Ox.applyAccentTheme(id);
    widget.controller.updateSettings((x) => x.accentTheme = id);
    setState(() {});
  }

  Future<void> _finish({bool connectImmediately = false}) async {
    if (_isClosing) return;
    _isClosing = true;
    await widget.controller.updateSettings((x) {
      x.applyConnectionProfile(_selectedProfile);
      x.onboardingDone = true;
      x.onboardingVersion = CoreSettings.kCurrentOnboardingVersion;
    });
    if (!context.reduceMotion) {
      await _overlayCtrl.reverse();
    }
    if (!mounted) return;
    widget.onComplete();
    if (connectImmediately && widget.controller.canToggle) {
      unawaited(widget.controller.connect());
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final goingForward = _step >= _prevStep;

    return FadeTransition(
      opacity: _overlayFade,
      child: Material(
        color: Ox.canvas,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 600;
              final maxContentW = compact ? constraints.maxWidth : 700.0;
              return Column(
                children: [
                  // Restrained native header bar
                  Container(
                    padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 10, compact ? 10 : 18, 10),
                    decoration: BoxDecoration(
                      color: Ox.canvas,
                      border: Border(bottom: BorderSide(color: Ox.hairlineSoft, width: 0.75)),
                    ),
                    child: Row(
                      children: [
                        const BrandMark(size: 24),
                        const SizedBox(width: 9),
                        Text('OryvexVPN', style: Ox.displayStyle(15, weight: FontWeight.w700)),
                        const SizedBox(width: 10),
                        Text(
                          'Step ${_step + 1} of 3',
                          style: Ox.monoStyle(11.5, color: Ox.tertiary),
                        ),
                        const Spacer(),
                        _StepBar(active: _step, total: 3, onTap: _goToStep),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => _finish(),
                          child: Text(
                            'Skip',
                            style: Ox.body(13, weight: FontWeight.w500, color: Ox.secondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxContentW),
                        child: AnimatedSwitcher(
                          duration: context.reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, anim) {
                            final dx = goingForward ? 0.04 : -0.04;
                            return FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: Offset(dx, 0),
                                  end: Offset.zero,
                                ).animate(anim),
                                child: child,
                              ),
                            );
                          },
                          child: KeyedSubtree(
                            key: ValueKey<int>(_step),
                            child: SingleChildScrollView(
                              physics: const BouncingScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              padding: EdgeInsets.fromLTRB(
                                compact ? 16 : 24,
                                20,
                                compact ? 16 : 24,
                                20,
                              ),
                              child: switch (_step) {
                                0 => _buildWelcomeStep(compact),
                                1 => _buildProfilesStep(compact),
                                _ => _buildReadyStep(compact, s),
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _buildFooter(compact, maxContentW),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(bool compact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BrandMark(size: 46),
        const SizedBox(height: 18),
        Text(
          'Set up OryvexVPN for your network',
          style: Ox.displayStyle(compact ? 24 : 30, weight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Choose a preset tuned for your ISP or let Smart Auto Cascade test WireGuard, MASQUE, MASQUE², and Gool automatically until real internet traffic is verified.',
          style: Ox.body(14, color: Ox.secondary),
        ),
        const SizedBox(height: 22),
        Container(
          decoration: BoxDecoration(
            color: Ox.tile,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Ox.hairlineSoft),
          ),
          child: Column(
            children: const [
              _CapabilityRow(
                icon: Icons.alt_route_rounded,
                title: '3-stage automatic failover',
                detail: 'Default → H3 + STUN + Auto-SNI → HTTP/2 TCP + Fragment',
              ),
              Divider(height: 1),
              _CapabilityRow(
                icon: Icons.speed_rounded,
                title: 'Real-connection verification',
                detail: 'Parallel 2-pass Keep-Alive 200/204 check before showing Connected',
              ),
              Divider(height: 1),
              _CapabilityRow(
                icon: Icons.cloud_outlined,
                title: 'jsDelivr-first mirrors & offline built-ins',
                detail: 'Fast config updates without relying on direct GitHub access',
              ),
              Divider(height: 1),
              _CapabilityRow(
                icon: Icons.sync_rounded,
                title: 'Safe upgrade auto-merge',
                detail: 'New scan tuning merges cleanly without erasing your saved profiles',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfilesStep(bool compact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select a Network Profile',
          style: Ox.displayStyle(compact ? 21 : 25, weight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Pick the preset that best matches your connection. You can switch profiles or edit individual parameters anytime.',
          style: Ox.body(13.5, color: Ox.secondary),
        ),
        const SizedBox(height: 14),
        for (final p in _kProfiles) ...[
          _ProfileCard(
            profile: p,
            selected: _selectedProfile == p.id,
            onTap: () => _selectProfile(p.id),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildReadyStep(bool compact, CoreSettings s) {
    final chosen = _kProfiles.firstWhere(
      (p) => p.id == _selectedProfile,
      orElse: () => _kProfiles.first,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Review & Finish',
          style: Ox.displayStyle(compact ? 21 : 25, weight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'Confirm your active profile, routing preferences, and accent color.',
          style: Ox.body(13.5, color: Ox.secondary),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Ox.tile,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Ox.blue.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(chosen.icon, color: Ox.blue, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(chosen.title, style: Ox.body(14, weight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      chosen.specs.join(' · '),
                      style: Ox.monoStyle(11.5, color: Ox.secondary),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => _goToStep(1),
                child: Text('Change', style: Ox.body(12.5, weight: FontWeight.w600, color: Ox.link)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _QuickToggleRow(
          icon: Icons.verified_user_outlined,
          title: 'Verify real internet before connecting',
          subtitle: 'Rejects dead tunnels and ISP redirect pages',
          value: s.verifyRealConnection,
          onChanged: (v) {
            widget.controller.updateSettings((x) => x.verifyRealConnection = v);
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        _QuickToggleRow(
          icon: Icons.call_split_rounded,
          title: 'Direct routing for local (.ir) & LAN',
          subtitle: 'Keeps domestic sites and banking fast outside the tunnel',
          value: s.routeIranDirect,
          onChanged: (v) {
            widget.controller.updateSettings((x) => x.routeIranDirect = v);
            setState(() {});
          },
        ),
        const SizedBox(height: 18),
        Text('Accent Color', style: Ox.body(13, weight: FontWeight.w600, color: Ox.secondary)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in Ox.accentPresets.take(10))
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _pickTheme(preset.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: s.accentTheme == preset.id ? Ox.tileTop : Ox.tile,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: s.accentTheme == preset.id ? preset.primary : Ox.hairlineSoft,
                      width: s.accentTheme == preset.id ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: preset.primary, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 7),
                      Text(preset.name, style: Ox.body(12, weight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooter(bool compact, double maxContentW) {
    return Container(
      decoration: BoxDecoration(
        color: Ox.canvas,
        border: Border(top: BorderSide(color: Ox.hairlineSoft, width: 0.75)),
      ),
      padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 12, compact ? 16 : 24, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContentW),
          child: Row(
            children: [
              if (_step > 0)
                OutlinedButton(
                  onPressed: () => _goToStep(_step - 1),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Ox.text,
                    side: BorderSide(color: Ox.hairline),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Back'),
                )
              else
                const SizedBox.shrink(),
              const Spacer(),
              if (_step < 2)
                FilledButton(
                  onPressed: () => _goToStep(_step + 1),
                  style: FilledButton.styleFrom(
                    backgroundColor: Ox.blueCta,
                    foregroundColor: Ox.onAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _step == 0 ? 'Select Profile' : 'Continue',
                        style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.onAccent),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => _finish(connectImmediately: false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Ox.text,
                        side: BorderSide(color: Ox.hairline),
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Done'),
                    ),
                    FilledButton(
                      onPressed: () => _finish(connectImmediately: true),
                      style: FilledButton.styleFrom(
                        backgroundColor: Ox.blueCta,
                        foregroundColor: Ox.onAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(
                        'Save & Connect',
                        style: Ox.body(13.5, weight: FontWeight.w600, color: Ox.onAccent),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepBar extends StatelessWidget {
  const _StepBar({required this.active, required this.total, required this.onTap});

  final int active;
  final int total;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(total, (i) {
        final on = i == active;
        final done = i < active;
        return GestureDetector(
          onTap: () => onTap(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: on ? 22 : 10,
            height: 4,
            decoration: BoxDecoration(
              color: on ? Ox.blue : (done ? Ox.blue.withValues(alpha: 0.45) : Ox.hairline),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        );
      }),
    );
  }
}

class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow({required this.icon, required this.title, required this.detail});

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Ox.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Ox.body(13.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(detail, style: Ox.body(12, color: Ox.secondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  final _OnboardingProfile profile;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: selected ? Ox.tileTop : Ox.tile,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? Ox.blue : Ox.hairlineSoft,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: selected ? Ox.blueWash : Ox.field,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: selected ? Ox.blue.withValues(alpha: 0.35) : Ox.hairlineSoft),
              ),
              child: Icon(profile.icon, color: selected ? Ox.blue : Ox.secondary, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(profile.title, style: Ox.body(14, weight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        profile.tag,
                        style: Ox.monoStyle(10.5, color: selected ? Ox.link : Ox.tertiary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(profile.subtitle, style: Ox.body(12.2, color: Ox.secondary)),
                  const SizedBox(height: 7),
                  Text(
                    profile.specs.join(' · '),
                    style: Ox.monoStyle(11, color: Ox.tertiary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.circle_outlined,
              color: selected ? Ox.blue : Ox.hairline,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickToggleRow extends StatelessWidget {
  const _QuickToggleRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Ox.tile,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Ox.hairlineSoft),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: value ? Ox.blue : Ox.secondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Ox.body(13.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, style: Ox.body(11.5, color: Ox.secondary)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
