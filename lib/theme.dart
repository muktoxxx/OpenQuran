import 'package:flutter/material.dart';

/// OpenQuran design tokens, derived from the Q1 Mihrab Book identity:
/// deep emerald, brass, and warm ivory. One palette, one spacing scale,
/// one radius family, applied through [ThemeData] so every screen
/// (Home, Read, Saved, Settings, Explore, Mushaf) shares the same
/// surfaces instead of each screen inventing its own.
///
/// Contrast (WCAG, checked with the antislop-human contrast checker):
/// white on emerald 10.27:1, ink on ivory 14.71:1, muted on ivory
/// 5.56:1, brass-dark on ivory 4.52:1, ivory on dark ground 15.83:1.
/// Brass on emerald is 4.35:1, so it is used for large marks and
/// progress only, never small text.
abstract final class OqColors {
  static const emerald = Color(0xFF0A4A36);
  static const emeraldDeep = Color(0xFF063325);
  static const emeraldTint = Color(0xFFDCE9E1);
  static const brass = Color(0xFFC9A44C);
  static const brassDark = Color(0xFF8A6D2F);
  static const ivory = Color(0xFFFAF6EC);
  static const ivoryCard = Color(0xFFFFFDF7);
  static const ink = Color(0xFF1C2420);
  static const muted = Color(0xFF5A665E);
  static const hairline = Color(0xFFE3DCC8);

  static const darkGround = Color(0xFF0E1512);
  static const darkCard = Color(0xFF16201B);
  static const darkHairline = Color(0xFF2A3830);
  static const darkInk = Color(0xFFE8EFEA);
  static const darkMuted = Color(0xFFA7B5AB);
  static const darkEmeraldTint = Color(0xFF1D3A2E);
}

/// Spacing scale (4pt base). Screens use these steps instead of
/// arbitrary paddings so rhythm is consistent phone to tablet.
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

/// Radius family: cards 16, controls 12, chips pill (small controls
/// only, per antislop R-11 radius as hierarchy).
abstract final class OqRadius {
  static const card = 16.0;
  static const control = 12.0;
}

ThemeData oqTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: OqColors.emerald,
    brightness: brightness,
  ).copyWith(
    primary: dark ? const Color(0xFF7FC4A8) : OqColors.emerald,
    onPrimary: dark ? OqColors.emeraldDeep : Colors.white,
    primaryContainer: dark ? OqColors.darkEmeraldTint : OqColors.emeraldTint,
    onPrimaryContainer: dark ? OqColors.darkInk : OqColors.emeraldDeep,
    secondary: dark ? OqColors.brass : OqColors.brassDark,
    onSecondary: dark ? OqColors.emeraldDeep : Colors.white,
    secondaryContainer: dark ? const Color(0xFF3A3018) : const Color(0xFFF1E6C8),
    onSecondaryContainer: dark ? const Color(0xFFF1E6C8) : const Color(0xFF4A3A12),
    surface: dark ? OqColors.darkGround : OqColors.ivory,
    onSurface: dark ? OqColors.darkInk : OqColors.ink,
    onSurfaceVariant: dark ? OqColors.darkMuted : OqColors.muted,
    surfaceContainerLowest: dark ? OqColors.darkGround : OqColors.ivoryCard,
    surfaceContainerLow: dark ? OqColors.darkCard : OqColors.ivoryCard,
    surfaceContainer: dark ? OqColors.darkCard : const Color(0xFFF4EEDC),
    surfaceContainerHigh: dark ? const Color(0xFF1C2921) : const Color(0xFFEEE5CF),
    surfaceContainerHighest:
        dark ? const Color(0xFF24352B) : const Color(0xFFE7DCC0),
    outline: dark ? const Color(0xFF5A6E60) : const Color(0xFF8A927F),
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
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
      height: 68,
      indicatorColor: scheme.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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

/// The Q1 Mihrab Book mark drawn as a small brand glyph: brass arch
/// over an open book, on emerald. Used in the app bar and onboarding
/// so identity is present in-app, not only on the launcher icon.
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
          color: OqColors.emerald,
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
    final brass = Paint()
      ..color = OqColors.brass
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
    canvas.drawPath(arch, brass);
    // Diamond keystone.
    final diamond = Path()
      ..moveTo(w * 0.50, h * 0.30)
      ..lineTo(w * 0.56, h * 0.38)
      ..lineTo(w * 0.50, h * 0.46)
      ..lineTo(w * 0.44, h * 0.38)
      ..close();
    canvas.drawPath(diamond, Paint()..color = OqColors.brass);
    // Open book.
    final book = Paint()..color = OqColors.ivory;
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
