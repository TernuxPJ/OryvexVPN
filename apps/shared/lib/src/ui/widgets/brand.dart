import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/version.dart';
import '../theme.dart';

export '../../core/version.dart';

/// Pure foreground SVG of the real OryvexVPN open-orbit + dot emblem
/// (no background rect, so tinting with [Ox.onAccent] preserves the exact mark).
const String _kOryvexEmblemSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">'
    '<path d="M361.93,263.82 A118,118 0 1,1 248.18,150.07" fill="none" stroke="#FFFFFF" stroke-width="78" stroke-linecap="round"/>'
    '<circle cx="368.45" cy="143.55" r="46" fill="#FFFFFF"/>'
    '</svg>';

/// Dynamic theme-aware OryvexVPN emblem: squircle background follows the active
/// accent theme (Titanium, Emerald, Crimson, Gold, Blue, Violet, etc.) with the
/// real open-orbit + dot app icon in crisp contrast.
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
        border: Border.all(
          color: Colors.white.withValues(alpha: Ox.darkMode ? 0.16 : 0.24),
          width: 0.75,
        ),
      ),
      alignment: Alignment.center,
      child: SvgPicture.string(
        _kOryvexEmblemSvg,
        width: size * 0.86,
        height: size * 0.86,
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

/// "OryvexVPN" wordmark: suffix tracks the active accent theme.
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
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Center(
        child: Text('Made by $kCreator', style: Ox.body(12.5, color: Ox.tertiary, weight: FontWeight.w500)),
      ),
    );
  }
}
