import 'package:flutter/material.dart';

/// OpenQuran design tokens: black / purple / mint in dark mode,
/// lavender in light mode. One palette, one spacing scale, one radius
/// family, applied through [ThemeData] so every screen (Home, Reading,
/// Explore, Leaderboard, Settings, Mushaf, Search, Saved) shares the
/// same surfaces instead of each screen inventing its own. Clean-room
/// styling: original tokens and icons only, no copied assets/branding.
///
/// Contrast (WCAG, computed from these hex values): dark ink on black
/// 18.41:1, dark muted on black 8.46:1, mint on black 12.60:1, light
/// purple on black 7.48:1, white on purple 7.10:1 (5.70:1 on the
/// lighter gradient stop), ink on lavender 14.20:1, muted on lavender
/// 5.62:1, purple on lavender 6.05:1, mint-dark on lavender 4.67:1.
abstract final class OqColors {
  // Purple family (primary) and mint family (secondary / accent).
  static const purple = Color(0xFF6D28D9);
  static const purpleBright = Color(0xFF7C3AED);
  static const purpleDeep = Color(0xFF3B1470);
  static const purpleLight = Color(0xFFA78BFA);
  static const purplePale = Color(0xFFC4B5FD);
  static const purpleTint = Color(0xFFE2D6FF);
  static const mint = Color(0xFF2EE6A8);
  static const mintDark = Color(0xFF047857);
  static const mintTint = Color(0xFFCFF7E8);
  static const mintDeep = Color(0xFF06392A);

  // Light: lavender ground, near-white cards.
  static const lavender = Color(0xFFEFEAFF);
  static const lavenderCard = Color(0xFFFBFAFF);
  static const ink = Color(0xFF1E1B33);
  static const muted = Color(0xFF5E5880);
  static const hairline = Color(0xFFDDD3F5);

  // Dark: true-black ground, violet-tinted cards.
  static const darkGround = Color(0xFF050508);
  static const darkCard = Color(0xFF12121E);
  static const darkCardHigh = Color(0xFF1B1B2E);
  static const darkHairline = Color(0xFF26233A);
  static const darkInk = Color(0xFFF4F2FF);
  static const darkMuted = Color(0xFFA8A3C7);
  static const darkPurpleTint = Color(0xFF2A1B4D);

  // Legacy names kept as aliases so older screens recolor with the
  // palette instead of keeping the retired emerald/brass/ivory look.
  static const emerald = purple;
  static const emeraldDeep = purpleDeep;
  static const emeraldTint = purpleTint;
  static const brass = mint;
  static const brassDark = mintDark;
  static const ivory = lavender;
  static const ivoryCard = lavenderCard;
  static const darkEmeraldTint = darkPurpleTint;
}

/// Original gradients built only from the tokens above. [hero] is the
/// Home goal card; [explore] cycles across Explore cards so each card
/// reads as its own tile while staying in the purple/mint family.
abstract final class OqGradients {
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [OqColors.purpleDeep, OqColors.purple, OqColors.purpleBright],
  );

  static const explore = <LinearGradient>[
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF3B1470), Color(0xFF7C3AED)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1E1B4B), Color(0xFF6D28D9)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF06392A), Color(0xFF047857)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF2A1B4D), Color(0xFF9333EA)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF042F2E), Color(0xFF0F766E)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF312E81), Color(0xFF7C3AED)],
    ),
  ];

  static LinearGradient exploreAt(int index) => explore[index % explore.length];
}

/// Spacing scale (4pt base). Screens use these steps instead of
/// arbitrary paddings so rhythm is consistent phone to tablet.
/// Bundled Arabic fonts (both SIL OFL 1.1, licences in
/// assets/fonts/): DigitalKhatt IndoPak (Amine Anane / Tarteel) is
/// the primary Arabic family — bold Indo-Pak letterforms. It lacks
/// eight small Uthmani marks (U+06D7, U+06E0, U+06E3, U+06E5,
/// U+06E7, U+06EA, U+06EB, U+06EC), so Scheherazade New stays
/// bundled as the fallback family for those marks only. Every
/// Arabic surface must set both [arabic] and [arabicFallback] so
/// no mark is dropped or rendered as tofu. Font only: the ayah
/// text itself is unchanged (see VERIFICATION.md).
abstract final class OqFonts {
  static const arabic = 'DigitalKhattIndoPak';
  static const arabicFallback = <String>['ScheherazadeNew'];
}

abstract final class OqSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Reading column cap: on tablet the content is a designed column,
  /// not a stretched phone layout.
  static const contentMaxWidth = 840.0;
  static const readerMaxWidth = 760.0;
}

/// Radius family: cards 24, controls 16, chips pill (small controls
/// only, per antislop R-11 radius as hierarchy).
abstract final class OqRadius {
  static const card = 24.0;
  static const control = 16.0;
}

ThemeData oqTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: OqColors.purple,
    brightness: brightness,
  ).copyWith(
    primary: dark ? OqColors.purpleLight : OqColors.purple,
    onPrimary: dark ? OqColors.purpleDeep : Colors.white,
    primaryContainer: dark ? OqColors.darkPurpleTint : OqColors.purpleTint,
    onPrimaryContainer: dark ? OqColors.purplePale : OqColors.purpleDeep,
    secondary: dark ? OqColors.mint : OqColors.mintDark,
    onSecondary: dark ? OqColors.mintDeep : Colors.white,
    secondaryContainer: dark ? OqColors.mintDeep : OqColors.mintTint,
    onSecondaryContainer: dark ? OqColors.mintTint : OqColors.mintDeep,
    tertiary: dark ? OqColors.purplePale : OqColors.purpleBright,
    onTertiary: dark ? OqColors.purpleDeep : Colors.white,
    tertiaryContainer: dark ? OqColors.darkPurpleTint : OqColors.purpleTint,
    onTertiaryContainer: dark ? OqColors.purplePale : OqColors.purpleDeep,
    surface: dark ? OqColors.darkGround : OqColors.lavender,
    onSurface: dark ? OqColors.darkInk : OqColors.ink,
    onSurfaceVariant: dark ? OqColors.darkMuted : OqColors.muted,
    surfaceContainerLowest: dark ? OqColors.darkGround : OqColors.lavenderCard,
    surfaceContainerLow: dark ? OqColors.darkCard : OqColors.lavenderCard,
    surfaceContainer: dark ? OqColors.darkCard : const Color(0xFFF7F3FF),
    surfaceContainerHigh:
        dark ? OqColors.darkCardHigh : const Color(0xFFE9E1FF),
    surfaceContainerHighest:
        dark ? const Color(0xFF23233C) : const Color(0xFFDDD0FF),
    outline: dark ? const Color(0xFF6B6390) : const Color(0xFF8B7FB8),
    outlineVariant: dark ? OqColors.darkHairline : OqColors.hairline,
  );

  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final text = base.textTheme.copyWith(
    headlineMedium: base.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      height: 1.2,
    ),
    headlineSmall: base.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
    ),
    titleLarge: base.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
    ),
    titleMedium: base.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.55),
    bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.5),
    bodySmall: base.textTheme.bodySmall?.copyWith(
      height: 1.45,
      color: scheme.onSurfaceVariant,
    ),
    labelLarge: base.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
    ),
  );

  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(OqRadius.card),
    side: BorderSide(color: scheme.outlineVariant),
  );
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(OqRadius.control),
  );

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      shape: Border(bottom: BorderSide(color: scheme.outlineVariant)),
    ),
    // Flat cards with a hairline: elevation is declared once, by the
    // border, not border plus soft shadow (impeccable craft floor).
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: cardShape,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: controlShape,
        side: BorderSide(color: scheme.outline),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    // Chips are the reader's main touch controls: 44dp minimum height.
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      labelStyle: text.labelLarge,
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.primary,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(OqRadius.control),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(OqRadius.control),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(OqRadius.control),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    listTileTheme: ListTileThemeData(
      minTileHeight: 56,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OqRadius.control),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 72,
      // Pill indicator in the purple container; the selected icon is
      // mint in dark mode / purple in light, label always shown so
      // the five phone destinations stay named, not icon-only.
      indicatorColor: scheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.secondary
              : scheme.onSurfaceVariant,
        ),
      ),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.primaryContainer,
      labelType: NavigationRailLabelType.all,
      selectedIconTheme: IconThemeData(color: scheme.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      selectedLabelTextStyle: text.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onPrimaryContainer,
      ),
      unselectedLabelTextStyle: text.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.primary,
      thumbColor: scheme.primary,
      inactiveTrackColor: scheme.surfaceContainerHighest,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primary
            : scheme.surfaceContainerHighest,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      circularTrackColor: scheme.surfaceContainerHighest,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(OqRadius.control),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: cardShape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
  );
}

/// Centers [child] in a reading column on wide screens; full width on
/// phones. This is the tablet state: designed column, not stretched.
class ContentColumn extends StatelessWidget {
  const ContentColumn({
    super.key,
    required this.child,
    this.maxWidth = OqSpace.contentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// A radius-24 card filled with one of [OqGradients]. Content sits on
/// white/mint text; [onTap] makes the whole card a 48dp+ touch target
/// with the ripple clipped to the card shape.
class OqGradientCard extends StatelessWidget {
  const OqGradientCard({
    super.key,
    required this.gradient,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
  });

  final LinearGradient gradient;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(OqRadius.card);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: gradient, borderRadius: radius),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// The app's own Mihrab Book mark drawn as a small brand glyph: mint
/// arch over an open book, on a purple gradient tile. Original
/// artwork, used in the app bar and onboarding so identity is present
/// in-app, not only on the launcher icon.
class MihrabMark extends StatelessWidget {
  const MihrabMark({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'OpenQuran Habit',
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: OqGradients.hero,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: CustomPaint(painter: _MihrabPainter()),
      ),
    );
  }
}

class _MihrabPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mintPaint = Paint()
      ..color = OqColors.mint
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.07
      ..strokeCap = StrokeCap.round;
    // Mihrab arch.
    final arch = Path()
      ..moveTo(w * 0.30, h * 0.78)
      ..lineTo(w * 0.30, h * 0.46)
      ..quadraticBezierTo(w * 0.30, h * 0.24, w * 0.50, h * 0.16)
      ..quadraticBezierTo(w * 0.70, h * 0.24, w * 0.70, h * 0.46)
      ..lineTo(w * 0.70, h * 0.78);
    canvas.drawPath(arch, mintPaint);
    // Diamond keystone.
    final diamond = Path()
      ..moveTo(w * 0.50, h * 0.30)
      ..lineTo(w * 0.56, h * 0.38)
      ..lineTo(w * 0.50, h * 0.46)
      ..lineTo(w * 0.44, h * 0.38)
      ..close();
    canvas.drawPath(diamond, Paint()..color = OqColors.mint);
    // Open book.
    final book = Paint()..color = Colors.white;
    final left = Path()
      ..moveTo(w * 0.50, h * 0.66)
      ..quadraticBezierTo(w * 0.38, h * 0.60, w * 0.26, h * 0.64)
      ..lineTo(w * 0.26, h * 0.82)
      ..quadraticBezierTo(w * 0.38, h * 0.78, w * 0.50, h * 0.84)
      ..close();
    final right = Path()
      ..moveTo(w * 0.50, h * 0.66)
      ..quadraticBezierTo(w * 0.62, h * 0.60, w * 0.74, h * 0.64)
      ..lineTo(w * 0.74, h * 0.82)
      ..quadraticBezierTo(w * 0.62, h * 0.78, w * 0.50, h * 0.84)
      ..close();
    canvas.drawPath(left, book);
    canvas.drawPath(right, book);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
