import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/app/v2_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// The type scale from the design system.
///
/// Two faces doing two jobs: Barlow Condensed for headings, metrics and
/// labels, where condensed letterforms buy screen width for big numbers;
/// Inter for anything that is read as a sentence.
abstract final class AppText {
  const AppText._();

  static TextStyle _condensed({
    required double size,
    required double height,
    required FontWeight weight,
    double tracking = 0,
    Color color = AppColors.onSurface,
  }) {
    return GoogleFonts.barlowCondensed(
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      letterSpacing: tracking,
      color: color,
    );
  }

  static TextStyle _inter({
    required double size,
    required double height,
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.onSurface,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      height: height / size,
      fontWeight: weight,
      color: color,
    );
  }

  // Condensed headings and metrics.
  static TextStyle get displayLarge =>
      _condensed(size: 48, height: 52, weight: FontWeight.w700);
  static TextStyle get displayMobile =>
      _condensed(size: 36, height: 40, weight: FontWeight.w700);
  static TextStyle get headlineLarge =>
      _condensed(size: 32, height: 36, weight: FontWeight.w700);
  static TextStyle get headlineMedium =>
      _condensed(size: 24, height: 28, weight: FontWeight.w600);
  static TextStyle get headlineSmall =>
      _condensed(size: 20, height: 24, weight: FontWeight.w600);

  // Condensed labels. Uppercase, with positive tracking so they stay
  // legible in motion — the design system asks for +0.04 to +0.06em.
  static TextStyle get labelLarge => _condensed(
    size: 16,
    height: 20,
    weight: FontWeight.w600,
    tracking: 16 * 0.05,
  );
  static TextStyle get labelMedium => _condensed(
    size: 14,
    height: 16,
    weight: FontWeight.w600,
    tracking: 14 * 0.05,
  );
  static TextStyle get labelSmall => _condensed(
    size: 12,
    height: 14,
    weight: FontWeight.w600,
    tracking: 12 * 0.06,
  );

  // Inter body copy.
  static TextStyle get bodyLarge => _inter(size: 16, height: 24);
  static TextStyle get bodyMedium => _inter(size: 14, height: 20);
  static TextStyle get bodySmall => _inter(size: 12, height: 16);

  /// Builds the shared typography bound to [color] for dark or light themes.
  static TextTheme textThemeFor(Color color) {
    return TextTheme(
      displayLarge: _condensed(size: 48, height: 52, weight: FontWeight.w700, color: color),
      displayMedium: _condensed(size: 36, height: 40, weight: FontWeight.w700, color: color),
      displaySmall: _condensed(size: 32, height: 36, weight: FontWeight.w700, color: color),
      headlineLarge: _condensed(size: 32, height: 36, weight: FontWeight.w700, color: color),
      headlineMedium: _condensed(size: 24, height: 28, weight: FontWeight.w600, color: color),
      headlineSmall: _condensed(size: 20, height: 24, weight: FontWeight.w600, color: color),
      titleLarge: _condensed(size: 20, height: 24, weight: FontWeight.w600, color: color),
      titleMedium: _condensed(
        size: 16,
        height: 20,
        weight: FontWeight.w600,
        tracking: 16 * 0.05,
        color: color,
      ),
      titleSmall: _condensed(
        size: 14,
        height: 16,
        weight: FontWeight.w600,
        tracking: 14 * 0.05,
        color: color,
      ),
      labelLarge: _condensed(
        size: 16,
        height: 20,
        weight: FontWeight.w600,
        tracking: 16 * 0.05,
        color: color,
      ),
      labelMedium: _condensed(
        size: 14,
        height: 16,
        weight: FontWeight.w600,
        tracking: 14 * 0.05,
        color: color,
      ),
      labelSmall: _condensed(
        size: 12,
        height: 14,
        weight: FontWeight.w600,
        tracking: 12 * 0.06,
        color: color,
      ),
      bodyLarge: _inter(size: 16, height: 24, color: color),
      bodyMedium: _inter(size: 14, height: 20, color: color),
      bodySmall: _inter(size: 12, height: 16, color: color),
    );
  }
}

abstract final class AppTheme {
  const AppTheme._();

  /// Dark-only Obsidian Kinetic theme used by mobile and dark dashboard mode.
  static final ThemeData dark = _buildDark();

  /// Daylight theme for the web admin dashboard toggle.
  static final ThemeData light = _buildLight();

  static ThemeData _buildDark() {
    const scheme = ColorScheme.dark(
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      surfaceContainerLowest: AppColors.surfaceContainerLowest,
      surfaceContainerLow: AppColors.surfaceContainerLow,
      surfaceContainer: AppColors.surfaceContainer,
      surfaceContainerHigh: AppColors.surfaceContainerHigh,
      surfaceContainerHighest: AppColors.surfaceContainerHighest,
      onSurfaceVariant: AppColors.onSurfaceVariant,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,
      primary: AppColors.primaryContainer,
      onPrimary: AppColors.onPrimaryContainer,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,
      secondary: AppColors.secondary,
      secondaryContainer: AppColors.secondaryContainer,
      onSecondaryContainer: AppColors.onSecondaryContainer,
      tertiary: AppColors.tertiaryContainer,
      error: AppColors.error,
      onError: AppColors.onError,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,
    );

    return _buildTheme(
      scheme: scheme,
      accentBg: AppColors.primaryContainer,
      onAccentBg: AppColors.onPrimaryContainer,
      dialogBg: AppColors.surfaceContainerHigh,
      snackBarBg: AppColors.surfaceContainerHighest,
      snackBarFg: AppColors.onSurface,
    );
  }

  static ThemeData _buildLight() {
    const scheme = ColorScheme.light(
      surface: AppLightColors.surface,
      onSurface: AppLightColors.onSurface,
      surfaceContainerLowest: AppLightColors.surfaceContainerLowest,
      surfaceContainerLow: AppLightColors.surfaceContainerLow,
      surfaceContainer: AppLightColors.surfaceContainer,
      surfaceContainerHigh: AppLightColors.surfaceContainerHigh,
      surfaceContainerHighest: AppLightColors.surfaceContainerHighest,
      onSurfaceVariant: AppLightColors.onSurfaceVariant,
      outline: AppLightColors.outline,
      outlineVariant: AppLightColors.outlineVariant,
      primary: AppLightColors.accentText,
      onPrimary: Colors.white,
      primaryContainer: AppLightColors.primaryContainer,
      onPrimaryContainer: AppLightColors.onPrimaryContainer,
      secondary: AppLightColors.secondary,
      secondaryContainer: AppLightColors.secondaryContainer,
      onSecondaryContainer: AppLightColors.onSecondaryContainer,
      tertiary: AppLightColors.tertiaryContainer,
      error: AppLightColors.error,
      onError: AppLightColors.onError,
      errorContainer: AppLightColors.errorContainer,
      onErrorContainer: AppLightColors.onErrorContainer,
    );

    return _buildTheme(
      scheme: scheme,
      accentBg: AppLightColors.primaryContainer,
      onAccentBg: AppLightColors.onPrimaryContainer,
      dialogBg: AppLightColors.surfaceContainerLowest,
      snackBarBg: AppLightColors.onSurface,
      snackBarFg: Colors.white,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color accentBg,
    required Color onAccentBg,
    required Color dialogBg,
    required Color snackBarBg,
    required Color snackBarFg,
  }) {
    final textTheme = AppText.textThemeFor(scheme.onSurface);
    final base = ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      // The system rejects ambient shadows: depth is tonal layering and
      // 1px borders, because a blur washes out under gym lighting.
      shadowColor: Colors.transparent,
    );

    return base.copyWith(
      textTheme: textTheme,
      extensions: [
        scheme.brightness == Brightness.dark
            ? DfPalette.dark
            : DfPalette.light,
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.headlineSmall?.copyWith(letterSpacing: 0.5),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.surfaceContainerHigh,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.base),
          side: BorderSide(color: scheme.surfaceContainerHigh),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accentBg,
          foregroundColor: onAccentBg,
          disabledBackgroundColor: scheme.surfaceContainerHigh,
          disabledForegroundColor: scheme.outline,
          // 52 is the floor the design system sets for a primary action.
          minimumSize: const Size.fromHeight(52),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.base),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          backgroundColor: scheme.surfaceContainerLow,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide(color: scheme.surfaceContainerHigh),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.base),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          textStyle: textTheme.labelMedium,
          minimumSize: const Size(kMinTouchTarget, kMinTouchTarget),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLow,
        constraints: const BoxConstraints(minHeight: 52),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Insets.md,
          vertical: Insets.md,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: scheme.outline),
        labelStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        border: _inputBorder(scheme.surfaceContainerHigh),
        enabledBorder: _inputBorder(scheme.surfaceContainerHigh),
        // Focus is a 1px accent stroke, with no glow behind it.
        focusedBorder: _inputBorder(scheme.primary),
        errorBorder: _inputBorder(scheme.error),
        focusedErrorBorder: _inputBorder(scheme.error),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        selectedItemColor: accentBg,
        unselectedItemColor: scheme.onSurfaceVariant,
        selectedLabelStyle: textTheme.labelSmall,
        unselectedLabelStyle: textTheme.labelSmall,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: dialogBg,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: dialogBg,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: snackBarBg,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: snackBarFg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.base),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHigh,
        circularTrackColor: scheme.surfaceContainerHigh,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        side: BorderSide(color: scheme.surfaceContainerHigh),
        labelStyle: textTheme.labelSmall,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.full),
        ),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color colour) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.base),
    borderSide: BorderSide(color: colour),
  );
}
