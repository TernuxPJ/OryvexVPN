import 'package:flutter/material.dart';

/// OryvexVPN design tokens.
///
/// One colour theme, two appearances. Ink: a near-black canvas with a faint blue cast, tiles
/// lifted one step with a hairline edge. Paper: a cool grey canvas with white tiles and soft
/// shadows. Both share one electric blue (#0A6CFF) for every action and every "on"; text that
/// is blue uses [link], which is lifted on ink so it stays readable. Inter for text, Inter
/// Display for headlines, JetBrains Mono for addresses and logs, all bundled.
///
/// The surface colours are switched as a group by [setDarkMode]. Widgets read them while they
/// build, so the app rebuilds every element when the appearance changes (see app.dart): no
/// widget, const or not, can keep a colour from the other appearance.

/// One of OryvexVPN's 20 browser-style Dark + Accent themes.
class OxAccentPreset {
  const OxAccentPreset({
    required this.id,
    required this.name,
    required this.primary,
    required this.hi,
    required this.deep,
  });

  final String id;
  final String name;
  final Color primary;
  final Color hi;
  final Color deep;
}

class Ox {
  Ox._();

  static const black = Color(0xFF08080A);
  static bool darkMode = true;
  static bool reducedMotionOverride = false;

  /// Bumped on every appearance change, for painters that cache what they drew.
  static int palette = 0;

  // Cosmic Galaxy Surfaces
  static Color get cosmicViolet => accentDeep;
  static Color get auroraCyan => accentHi;
  static Color get cosmicRim => border;

  static Color canvas = const Color(0xFF08080A);
  static Color nav = const Color(0xF505080E);
  static Color tile = const Color(0xFF0D0D10);
  static Color tileHi = const Color(0xFF141418);
  static Color tileTop = const Color(0xFF1A1A1F);
  static Color field = const Color(0xFF0B0B0E);
  static Color hairline = const Color(0xFF2A2A30);
  static Color hairlineSoft = const Color(0xFF1C1C21);

  /// Centralized theme-harmonized card/surface/border tokens (updated on every theme switch).
  static Color surfaceTop = const Color(0xFF121318);
  static Color surfaceBottom = const Color(0xFF0A0B0E);
  static Color surfaceHoverTop = const Color(0xFF17181E);
  static Color surfaceHoverBottom = const Color(0xFF0E0F14);
  static Color border = const Color(0xFF26272E);
  static Color borderHover = const Color(0xFF3A3C46);
  static Color iconWell = const Color(0xFF15161B);
  static Color iconWellBorder = const Color(0xFF2A2B33);

  /// A wash for hover, pressed and "selected" fills that works on any surface.
  static Color overlay = const Color(0x0FFFFFFF);

  // Blue: the one accent. Unchanged across appearances.
  static Color get blue => accent;
  static Color get blueCta => accent;
  static Color get blueCtaHi => accentHi; // its hover
  static Color get blueSoft => accentHi;
  static Color get blueDeep => accentDeep;
  static Color get blueIce => Color.lerp(accentHi, Colors.white, 0.4) ?? accentHi;

  /// Blue for text and small glyphs: lifted on ink, the full blue on paper.
  static Color link = const Color(0xFF60A5FA);

  /// A blue-tinted fill for selected tiles and "on" capsules.
  static Color blueWash = const Color(0x290A6CFF);

  static const List<OxAccentPreset> accentPresets = <OxAccentPreset>[
    OxAccentPreset(id: 'royal_blue', name: 'Blue & Black', primary: Color(0xFF2563EB), hi: Color(0xFF60A5FA), deep: Color(0xFF1D4ED8)),
    OxAccentPreset(id: 'emerald', name: 'Green & Black', primary: Color(0xFF10B981), hi: Color(0xFF34D399), deep: Color(0xFF047857)),
    OxAccentPreset(id: 'cyan', name: 'Cyan & Black', primary: Color(0xFF06B6D4), hi: Color(0xFF22D3EE), deep: Color(0xFF0E7490)),
    OxAccentPreset(id: 'crimson', name: 'Crimson & Black', primary: Color(0xFFEF4444), hi: Color(0xFFF87171), deep: Color(0xFFB91C1C)),
    OxAccentPreset(id: 'amber', name: 'Amber & Black', primary: Color(0xFFF59E0B), hi: Color(0xFFFBBF24), deep: Color(0xFFB45309)),
    OxAccentPreset(id: 'rose', name: 'Rose & Black', primary: Color(0xFFF43F5E), hi: Color(0xFFFB7185), deep: Color(0xFFBE123C)),
    OxAccentPreset(id: 'teal', name: 'Teal & Black', primary: Color(0xFF14B8A6), hi: Color(0xFF2DD4BF), deep: Color(0xFF0F766E)),
    OxAccentPreset(id: 'indigo', name: 'Indigo & Black', primary: Color(0xFF6366F1), hi: Color(0xFF818CF8), deep: Color(0xFF4338CA)),
    OxAccentPreset(id: 'orange', name: 'Sunset & Black', primary: Color(0xFFF97316), hi: Color(0xFFFB923C), deep: Color(0xFFC2410C)),
    OxAccentPreset(id: 'lime', name: 'Lime & Black', primary: Color(0xFF84CC16), hi: Color(0xFFA3E635), deep: Color(0xFF4D7C0F)),
    OxAccentPreset(id: 'sky', name: 'Arctic Sky & Black', primary: Color(0xFF0EA5E9), hi: Color(0xFF38BDF8), deep: Color(0xFF0369A1)),
    OxAccentPreset(id: 'magenta', name: 'Magenta & Black', primary: Color(0xFFEC4899), hi: Color(0xFFF472B6), deep: Color(0xFFBE185D)),
    OxAccentPreset(id: 'mint', name: 'Mint & Black', primary: Color(0xFF34D399), hi: Color(0xFF6EE7B7), deep: Color(0xFF059669)),
    OxAccentPreset(id: 'coral', name: 'Coral & Black', primary: Color(0xFFFB7185), hi: Color(0xFFFDA4AF), deep: Color(0xFFE11D48)),
    OxAccentPreset(id: 'cobalt', name: 'Cobalt & Black', primary: Color(0xFF3B82F6), hi: Color(0xFF93C5FD), deep: Color(0xFF1E40AF)),
    OxAccentPreset(id: 'gold', name: 'Solar Gold & Black', primary: Color(0xFFEAB308), hi: Color(0xFFFACC15), deep: Color(0xFFA16207)),
    OxAccentPreset(id: 'jade', name: 'Forest Jade & Black', primary: Color(0xFF22C55E), hi: Color(0xFF4ADE80), deep: Color(0xFF15803D)),
    OxAccentPreset(id: 'steel', name: 'Titanium & Black', primary: Color(0xFF94949E), hi: Color(0xFFD4D4D8), deep: Color(0xFF52525B)),
    OxAccentPreset(id: 'violet', name: 'Violet & Black', primary: Color(0xFF8B5CF6), hi: Color(0xFFA78BFA), deep: Color(0xFF6D28D9)),
    OxAccentPreset(id: 'lava', name: 'Lava & Black', primary: Color(0xFFEA580C), hi: Color(0xFFF97316), deep: Color(0xFF9A3412)),
  ];

  static String activeAccentId = 'royal_blue';
  static Color accent = const Color(0xFF2563EB);
  static Color accentHi = const Color(0xFF60A5FA);
  static Color get onAccent => accent.computeLuminance() > 0.35 ? const Color(0xFF08080A) : Colors.white;
  static Color accentDeep = const Color(0xFF1D4ED8);

  static OxAccentPreset presetById(String id) {
    for (final p in accentPresets) {
      if (p.id == id) return p;
    }
    return accentPresets.first;
  }

  static void _refreshThemeSurfaces() {
    final dark = darkMode;
    final isNeutral = activeAccentId == 'steel';
    final tintAmt = isNeutral ? 0.0 : 1.0;
    final baseCanvas = dark ? const Color(0xFF08080A) : const Color(0xFFF4F5F8);
    final baseTile = dark ? const Color(0xFF0E0E11) : const Color(0xFFFFFFFF);
    final baseTileHi = dark ? const Color(0xFF16161B) : const Color(0xFFECEEF4);
    final baseField = dark ? const Color(0xFF0A0A0D) : const Color(0xFFF1F3F7);
    final baseHair = dark ? const Color(0xFF26262C) : const Color(0xFFD5D8E0);
    final baseHairSoft = dark ? const Color(0xFF1B1B21) : const Color(0xFFE4E6EE);

    canvas = dark
        ? (Color.lerp(baseCanvas, accentDeep, 0.04 * tintAmt) ?? baseCanvas)
        : baseCanvas;
    nav = dark
        ? (Color.lerp(const Color(0xF509090C), accentDeep, 0.05 * tintAmt) ?? const Color(0xF509090C))
        : const Color(0xF2FFFFFF);
    tile = dark
        ? (Color.lerp(baseTile, accentDeep, 0.05 * tintAmt) ?? baseTile)
        : baseTile;
    tileHi = dark
        ? (Color.lerp(baseTileHi, accent, 0.07 * tintAmt) ?? baseTileHi)
        : baseTileHi;
    tileTop = dark
        ? (Color.lerp(const Color(0xFF1A1A20), accent, 0.08 * tintAmt) ?? const Color(0xFF1A1A20))
        : const Color(0xFFFFFFFF);
    field = dark
        ? (Color.lerp(baseField, accentDeep, 0.04 * tintAmt) ?? baseField)
        : baseField;
    hairline = dark
        ? (Color.lerp(baseHair, accent, 0.10 * tintAmt) ?? baseHair)
        : baseHair;
    hairlineSoft = dark
        ? (Color.lerp(baseHairSoft, accent, 0.07 * tintAmt) ?? baseHairSoft)
        : baseHairSoft;

    surfaceTop = dark
        ? (Color.lerp(const Color(0xFF121216), accentDeep, 0.08 * tintAmt) ?? const Color(0xFF121216))
        : const Color(0xFFFFFFFF);
    surfaceBottom = dark
        ? (Color.lerp(const Color(0xFF0A0A0D), accentDeep, 0.04 * tintAmt) ?? const Color(0xFF0A0A0D))
        : const Color(0xFFF9FAFC);
    surfaceHoverTop = dark
        ? (Color.lerp(const Color(0xFF17171C), accent, 0.10 * tintAmt) ?? const Color(0xFF17171C))
        : const Color(0xFFFFFFFF);
    surfaceHoverBottom = dark
        ? (Color.lerp(const Color(0xFF0E0E12), accentDeep, 0.06 * tintAmt) ?? const Color(0xFF0E0E12))
        : const Color(0xFFF3F5FA);
    border = dark
        ? (Color.lerp(const Color(0xFF27272E), accent, 0.16 * tintAmt) ?? const Color(0xFF27272E))
        : baseHair;
    borderHover = dark
        ? (Color.lerp(const Color(0xFF3C3C46), accent, 0.38 * tintAmt) ?? const Color(0xFF3C3C46))
        : (Color.lerp(baseHair, accent, 0.35) ?? baseHair);
    iconWell = dark
        ? (Color.lerp(const Color(0xFF15151A), accent, 0.09 * tintAmt) ?? const Color(0xFF15151A))
        : baseField;
    iconWellBorder = dark
        ? (Color.lerp(const Color(0xFF2A2A32), accent, 0.18 * tintAmt) ?? const Color(0xFF2A2A32))
        : baseHairSoft;

    overlay = dark ? const Color(0x0FFFFFFF) : const Color(0x0D000000);
    link = dark ? accentHi : accent;
    blueWash = accent.withValues(alpha: dark ? 0.16 : 0.12);
    text = dark ? const Color(0xFFF8FAFC) : const Color(0xFF111318);
    secondary = dark ? const Color(0xFFA1A1AA) : const Color(0xFF555B69);
    tertiary = dark ? const Color(0xFF8B8B94) : const Color(0xFF626B7A);
    warn = dark ? const Color(0xFFF59E0B) : const Color(0xFFB45309);
    tileShadow = const <BoxShadow>[];
  }

  static void applyAccentTheme(String id) {
    final p = presetById(id);
    final changed = activeAccentId != p.id || accent != p.primary;
    activeAccentId = p.id;
    accent = p.primary;
    accentHi = p.hi;
    accentDeep = p.deep;
    _refreshThemeSurfaces();
    if (changed) palette++;
  }


  // Type
  static Color text = const Color(0xFFF8FAFC);
  static Color secondary = const Color(0xFFA1A1AA);
  static Color tertiary = const Color(0xFF8B8B94);

  // States
  static const danger = Color(0xFFEF4444);
  static const success = Color(0xFF22C55E);
  static const ok = success;
  static Color warn = const Color(0xFFFFB454);

  static List<BoxShadow> tileShadow = const <BoxShadow>[];

  // Offline-first bundled typography (fonts/, SIL OFL 1.1): Geist for crisp UI/display +
  // JetBrains Mono for IPs, latency, invite codes, and telemetry.
  static const sans = 'packages/oryvex_shared/Geist';
  static const display = 'packages/oryvex_shared/Geist';
  static const mono = 'packages/oryvex_shared/JetBrainsMono';
  static const fallback = <String>[
    'packages/oryvex_shared/InterDisplay',
    'packages/oryvex_shared/Inter',
    'packages/oryvex_shared/Vazirmatn',
    'Segoe UI',
    'Roboto',
    'sans-serif',
  ];
  static const monoFallback = <String>[
    'packages/oryvex_shared/GeistMono',
    'packages/oryvex_shared/Vazirmatn',
    'Cascadia Mono',
    'Consolas',
    'monospace',
  ];

  // Short names used across the widgets.
  static Color get card => tile;
  static Color get cardHi => tileHi;
  static Color get line => hairline;
  static Color get muted => secondary;
  static Color get faint => tertiary;
  static Color get surface => tile;

  static void setDarkMode(bool dark) {
    if (dark != darkMode) palette++;
    darkMode = dark;
    _refreshThemeSurfaces();
  }

  // Geometry
  static const radiusTile = 18.0; // apple.com tiles
  static const radiusGroup = 14.0;
  static const radiusField = 10.0;
  static const contentMax = 1180.0; // apple.com's content width
  static const navHeight = 52.0;
  static const tabBarHeight = 64.0;

  // Motion. Apple's curves: a quick start that settles slowly, never a bounce on text.
  static const fast = Duration(milliseconds: 115);
  static const medium = Duration(milliseconds: 195);
  static const slow = Duration(milliseconds: 310);
  static const page = Duration(milliseconds: 240);
  static const ease = Cubic(0.22, 1.0, 0.36, 1.0); // fluid kinetic ease-out
  static const easeOut = Cubic(0.16, 1.0, 0.3, 1.0); // expo-out: arrivals
  static const easeInOut = Cubic(0.65, 0.0, 0.35, 1.0); // state morphs
  static const easeIn = Cubic(0.4, 0.0, 1.0, 1.0); // departures

  /// Headline type: Geist with crisp tight display tracking and tabular figures.
  static TextStyle headline(double size, {Color? color, FontWeight weight = FontWeight.w700}) => TextStyle(
        fontFamily: display,
        fontFamilyFallback: fallback,
        fontSize: size,
        height: 1.08,
        fontWeight: weight,
        letterSpacing: -0.026 * size,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? text,
      );

  static TextStyle body(double size, {Color? color, FontWeight weight = FontWeight.w400, double height = 1.44}) =>
      TextStyle(
        fontFamily: sans,
        fontFamilyFallback: fallback,
        fontSize: size,
        height: height,
        fontWeight: weight,
        letterSpacing: size >= 17 ? -0.014 * size : -0.004 * size,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? text,
      );

  /// The small accent line above a headline ("Protected", "Activity").
  static TextStyle eyebrow({Color? color}) => TextStyle(
        fontFamily: sans,
        fontFamilyFallback: fallback,
        fontSize: 12.5,
        height: 1.28,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.55,
        color: color ?? link,
      );

  static TextStyle code(double size, {Color? color, FontWeight weight = FontWeight.w400, double height = 1.5}) =>
      TextStyle(
        fontFamily: mono,
        fontFamilyFallback: monoFallback,
        fontSize: size,
        height: height,
        fontWeight: weight,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? text,
      );
}

/// Breakpoints, by the width the page actually gets.
enum OxSize { compact, medium, expanded }

extension OxSizeOf on BuildContext {
  OxSize get oxSize {
    final w = MediaQuery.sizeOf(this).width;
    if (w >= 1024) return OxSize.expanded;
    if (w >= 640) return OxSize.medium;
    return OxSize.compact;
  }

  bool get reduceMotion => Ox.reducedMotionOverride || (MediaQuery.maybeDisableAnimationsOf(this) ?? false);
}

/// Route transition for anything pushed on top of the tabs (licenses, sheets): the new page
/// rises a little and comes into focus, the old one sinks back and dims, like apple.com's
/// overlays. Same on every platform, so desktop and Android feel like one app.
class OxPageTransitionsBuilder extends PageTransitionsBuilder {
  const OxPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (context.reduceMotion) return child;
    final enter = CurvedAnimation(parent: animation, curve: Ox.easeOut, reverseCurve: Ox.easeIn);
    final behind = CurvedAnimation(parent: secondaryAnimation, curve: Ox.easeOut, reverseCurve: Ox.easeIn);
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.55).animate(behind),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1, end: 0.96).animate(behind),
        child: FadeTransition(
          opacity: enter,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(enter),
            child: ScaleTransition(
              scale: Tween<double>(begin: 1.02, end: 1).animate(enter),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

ThemeData buildOxTheme({required bool dark}) {
  Ox.setDarkMode(dark);
  final scheme = dark ? ColorScheme.dark(
    primary: Ox.blue,
    onPrimary: Colors.white,
    primaryContainer: Ox.blueCta,
    onPrimaryContainer: Colors.white,
    secondary: Ox.blueSoft,
    onSecondary: Colors.white,
    surface: Ox.canvas,
    onSurface: Ox.text,
    surfaceContainerHighest: Ox.tileHi,
    outline: Ox.hairline,
    error: Ox.danger,
    onError: Colors.white,
  ) : ColorScheme.light(
    primary: Ox.blue,
    onPrimary: Colors.white,
    primaryContainer: Ox.blueCta,
    onPrimaryContainer: Colors.white,
    secondary: Ox.blueSoft,
    onSecondary: Colors.white,
    surface: Ox.canvas,
    onSurface: Ox.text,
    surfaceContainerHighest: Ox.tileHi,
    outline: Ox.hairline,
    error: Ox.danger,
    onError: Colors.white,
  );

  const transitions = PageTransitionsTheme(builders: {
    TargetPlatform.android: OxPageTransitionsBuilder(),
    TargetPlatform.windows: OxPageTransitionsBuilder(),
    TargetPlatform.linux: OxPageTransitionsBuilder(),
    TargetPlatform.macOS: OxPageTransitionsBuilder(),
    TargetPlatform.iOS: OxPageTransitionsBuilder(),
  });

  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    fontFamily: Ox.sans,
    fontFamilyFallback: Ox.fallback,
    scaffoldBackgroundColor: Ox.canvas,
    canvasColor: Ox.canvas,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    hoverColor: Ox.overlay,
    focusColor: Ox.blue.withValues(alpha: 0.22),
    visualDensity: VisualDensity.standard,
    pageTransitionsTheme: transitions,
  );

  return base.copyWith(
    brightness: dark ? Brightness.dark : Brightness.light,
    textTheme: base.textTheme.apply(
      bodyColor: Ox.text,
      displayColor: Ox.text,
      fontFamily: Ox.sans,
    ),
    dividerTheme: DividerThemeData(color: Ox.hairlineSoft, thickness: 0.6, space: 0.6),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled) ? Ox.tertiary : Colors.white,
      ),
      trackColor: WidgetStateProperty.resolveWith((s) {
        if (s.contains(WidgetState.disabled)) return Ox.tileHi;
        return s.contains(WidgetState.selected)
            ? Ox.success
            : (dark ? const Color(0xFF3A4352) : const Color(0xFFD9DCE3));
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(null),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Ox.field,
      isDense: true,
      labelStyle: Ox.body(15, color: Ox.secondary),
      floatingLabelStyle: Ox.body(14, color: Ox.link),
      hintStyle: Ox.body(15, color: Ox.tertiary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Ox.radiusField),
        borderSide: BorderSide(color: Ox.hairlineSoft),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Ox.radiusField),
        borderSide: BorderSide(color: Ox.hairlineSoft),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(Ox.radiusField)),
        borderSide: BorderSide(color: Ox.blue, width: 1.4),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(Ox.radiusField)),
        borderSide: BorderSide(color: Ox.danger),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Ox.blue,
      selectionColor: Ox.blue.withValues(alpha: 0.35),
      selectionHandleColor: Ox.blue,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(dark ? Colors.white.withValues(alpha: 0.22) : Colors.black.withValues(alpha: 0.22)),
      radius: const Radius.circular(8),
      thickness: const WidgetStatePropertyAll(6),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: Ox.tile,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Ox.hairline),
      ),
      textStyle: Ox.body(14, color: Ox.text),
      waitDuration: const Duration(milliseconds: 500),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Ox.tile,
      contentTextStyle: Ox.body(15),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Ox.hairline),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Ox.tile,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Ox.hairline),
      ),
      textStyle: Ox.body(15),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Ox.canvas,
      foregroundColor: Ox.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: Ox.headline(22, weight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: Ox.tile,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Ox.radiusTile))),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: Ox.blue, linearTrackColor: Ox.tileHi),
    iconTheme: IconThemeData(color: Ox.text),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: Ox.tile,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Ox.tile,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Ox.radiusTile))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Ox.tile,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Ox.blueCta,
        foregroundColor: Ox.onAccent,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: Ox.body(14.5, weight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Ox.text,
        backgroundColor: Ox.field,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        side: BorderSide(color: Ox.border, width: 1.0),
        textStyle: Ox.body(14, weight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Ox.link,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        textStyle: Ox.body(14, weight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: Ox.blue,
      inactiveTrackColor: Ox.tileHi,
      thumbColor: Colors.white,
      overlayColor: Ox.blue.withValues(alpha: 0.16),
      trackHeight: 4.0,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.5),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Ox.field,
      selectedColor: Ox.blueWash,
      side: BorderSide(color: Ox.hairline, width: 1.0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: Ox.body(12.5, weight: FontWeight.w500),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
  );
}
