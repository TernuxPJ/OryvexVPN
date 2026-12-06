import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/version.dart';
import '../theme.dart';

export '../../core/version.dart';

/// Dynamic theme-aware OryvexVPN emblem: squircle background follows the active
/// accent theme (Gold, Emerald, Crimson, Cyan, Blue, etc.) with crisp emblem contrast.
class OxMark extends StatelessWidget {
  const OxMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = (size * 0.28).clamp(6.0, 20.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Ox.accentHi, Ox.accent, Ox.accentDeep],
        ),
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        'assets/logo-mark.svg',
        package: 'oryvex_shared',
        width: size * 0.68,
        height: size * 0.68,
        colorFilter: ColorFilter.mode(Ox.onAccent, BlendMode.srcIn),
        semanticsLabel: kAppName,
      ),
    );
  }
}

/// Alias used by OnboardingWizard / splash headers.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) => OxMark(size: size);
}

/// Full app icon tile that adapts smoothly to the active accent theme.
class OxLogoTile extends StatelessWidget {
  const OxLogoTile({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) => OxMark(size: size);
}

/// "OryvexVPN" wordmark: suffix tracks the active accent theme (zero hardcoded purple/blue).
class OxWordmark extends StatelessWidget {
  const OxWordmark({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'Oryvex', style: Ox.headline(size, weight: FontWeight.w700)),
          TextSpan(text: 'VPN', style: Ox.headline(size, weight: FontWeight.w600, color: Ox.accentHi)),
        ],
      ),
      maxLines: 1,
      softWrap: false,
    );
  }
}

/// The credit line every page ends with.
class OxCredit extends StatelessWidget {
  const OxCredit({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Center(
        child: Text('Made by $kCreator', style: Ox.body(13, color: Ox.tertiary, weight: FontWeight.w500)),
      ),
    );
  }
}
