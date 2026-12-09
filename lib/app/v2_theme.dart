import 'package:deepfitness/app/colors.dart';
import 'package:deepfitness/core/models/member.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Theme-aware colour tokens for the Deep Fitness Mysore poster design system
/// (dark primary + daylight light theme).
@immutable
class DfPalette extends ThemeExtension<DfPalette> {
  const DfPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceRaised,
    required this.navBar,
    required this.navBorder,
    required this.border,
    required this.borderStrong,
    required this.borderFaint,
    required this.yellow,
    required this.buttonFg,
    required this.purple,
    required this.purpleDeep,
    required this.purpleDark,
    required this.purpleNight,
    required this.text,
    required this.textSoft,
    required this.textMuted,
    required this.textDim,
    required this.textFaint,
    required this.textOnPurple,
    required this.textLilac,
    required this.textChipMuted,
    required this.onHero,
    required this.onHeroMuted,
    required this.iconTileBg,
    required this.iconTileFg,
    required this.success,
    required this.warning,
    required this.danger,
    required this.bannerWarningText,
    required this.glowAlphaScale,
  });

  final Brightness brightness;

  // Ground and surfaces
  final Color bg;
  final Color surface;
  final Color surfaceMuted;
  final Color surfaceRaised;
  final Color navBar;
  final Color navBorder;

  // Borders
  final Color border;
  final Color borderStrong;
  final Color borderFaint;

  // Brand
  final Color yellow;
  final Color buttonFg;
  final Color purple;
  final Color purpleDeep;
  final Color purpleDark;
  final Color purpleNight;

  // Text
  final Color text;
  final Color textSoft;
  final Color textMuted;
  final Color textDim;
  final Color textFaint;
  final Color textOnPurple;
  final Color textLilac;
  final Color textChipMuted;
  final Color onHero;
  final Color onHeroMuted;
  final Color iconTileBg;
  final Color iconTileFg;

  // Status
  final Color success;
  final Color warning;
  final Color danger;
  final Color bannerWarningText;

  // Backdrop radial glow intensity
  final double glowAlphaScale;

  bool get isDark => brightness == Brightness.dark;

  LinearGradient get heroWash => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: isDark
        ? [purpleNight, purpleDeep, const Color(0xFF8E24FF)]
        : [const Color(0xFF3E0A7A), const Color(0xFF6016B8), const Color(0xFF8E24FF)],
    stops: const [0.0, 0.46, 1.0],
  );

  LinearGradient get panelWash => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: isDark
        ? [purpleDark, const Color(0xFF5B12A8)]
        : [const Color(0xFF470D8A), const Color(0xFF721FD1)],
  );

  LinearGradient get progressWash => LinearGradient(colors: [purple, yellow]);

  /// Exact poster-dark palette matching the reference UI.
  static const DfPalette dark = DfPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF09050E),
    surface: Color(0xFF140B1F),
    surfaceMuted: Color(0xFF110A1A),
    surfaceRaised: Color(0xFF190E26),
    navBar: Color(0xFF0E0716),
    navBorder: Color(0xFF23143A),
    border: Color(0xFF2A1840),
    borderStrong: Color(0xFF2F1A49),
    borderFaint: Color(0xFF231435),
    yellow: Color(0xFFFFC800),
    buttonFg: Color(0xFF09050E),
    purple: Color(0xFF9226FF),
    purpleDeep: Color(0xFF4E0F96),
    purpleDark: Color(0xFF2B0B4D),
    purpleNight: Color(0xFF1A0630),
    text: Color(0xFFFFFFFF),
    textSoft: Color(0xFFE6DCF2),
    textMuted: Color(0xFFA795B8),
    textDim: Color(0xFF8A77A0),
    textFaint: Color(0xFF6F5C85),
    textOnPurple: Color(0xFFEBDCFF),
    textLilac: Color(0xFFD9BBFF),
    textChipMuted: Color(0xFFCFC0DD),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFEBDCFF),
    iconTileBg: Color(0xFF1C1029),
    iconTileFg: Color(0xFFC99BFF),
    success: Color(0xFF8BE8C0),
    warning: Color(0xFFFFA98C),
    danger: Color(0xFFFF8E70),
    bannerWarningText: Color(0xFFFFC9B5),
    glowAlphaScale: 1.0,
  );

  /// Derived high-contrast daylight palette using the same brand tokens.
  static const DfPalette light = DfPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF7F4FC),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF0E9FA),
    surfaceRaised: Color(0xFFE9DFF7),
    navBar: Color(0xFFFFFFFF),
    navBorder: Color(0xFFE3D7F2),
    border: Color(0xFFE2D5F2),
    borderStrong: Color(0xFFCBB8E8),
    borderFaint: Color(0xFFEDE4F8),
    yellow: Color(0xFFFFC800),
    buttonFg: Color(0xFF150A24),
    purple: Color(0xFF7B1FE0),
    purpleDeep: Color(0xFF5612A3),
    purpleDark: Color(0xFF3E0A7A),
    purpleNight: Color(0xFF2C0657),
    text: Color(0xFF150A24),
    textSoft: Color(0xFF2B1945),
    textMuted: Color(0xFF66547F),
    textDim: Color(0xFF7B6896),
    textFaint: Color(0xFF9E8DB5),
    textOnPurple: Color(0xFFEBDCFF),
    textLilac: Color(0xFF5E14B5),
    textChipMuted: Color(0xFF422F5E),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFEBDCFF),
    iconTileBg: Color(0xFFEEE4FC),
    iconTileFg: Color(0xFF6B15CC),
    success: Color(0xFF0E8854),
    warning: Color(0xFFC04E12),
    danger: Color(0xFFC8371E),
    bannerWarningText: Color(0xFF7C2E09),
    glowAlphaScale: 0.32,
  );

  @override
  DfPalette copyWith({
    Brightness? brightness,
    Color? bg,
    Color? surface,
    Color? surfaceMuted,
    Color? surfaceRaised,
    Color? navBar,
    Color? navBorder,
    Color? border,
    Color? borderStrong,
    Color? borderFaint,
    Color? yellow,
    Color? buttonFg,
    Color? purple,
    Color? purpleDeep,
    Color? purpleDark,
    Color? purpleNight,
    Color? text,
    Color? textSoft,
    Color? textMuted,
    Color? textDim,
    Color? textFaint,
    Color? textOnPurple,
    Color? textLilac,
    Color? textChipMuted,
    Color? onHero,
    Color? onHeroMuted,
    Color? iconTileBg,
    Color? iconTileFg,
    Color? success,
    Color? warning,
    Color? danger,
    Color? bannerWarningText,
    double? glowAlphaScale,
  }) {
    return DfPalette(
      brightness: brightness ?? this.brightness,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      navBar: navBar ?? this.navBar,
      navBorder: navBorder ?? this.navBorder,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      borderFaint: borderFaint ?? this.borderFaint,
      yellow: yellow ?? this.yellow,
      buttonFg: buttonFg ?? this.buttonFg,
      purple: purple ?? this.purple,
      purpleDeep: purpleDeep ?? this.purpleDeep,
      purpleDark: purpleDark ?? this.purpleDark,
      purpleNight: purpleNight ?? this.purpleNight,
      text: text ?? this.text,
      textSoft: textSoft ?? this.textSoft,
      textMuted: textMuted ?? this.textMuted,
      textDim: textDim ?? this.textDim,
      textFaint: textFaint ?? this.textFaint,
      textOnPurple: textOnPurple ?? this.textOnPurple,
      textLilac: textLilac ?? this.textLilac,
      textChipMuted: textChipMuted ?? this.textChipMuted,
      onHero: onHero ?? this.onHero,
      onHeroMuted: onHeroMuted ?? this.onHeroMuted,
      iconTileBg: iconTileBg ?? this.iconTileBg,
      iconTileFg: iconTileFg ?? this.iconTileFg,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      bannerWarningText: bannerWarningText ?? this.bannerWarningText,
      glowAlphaScale: glowAlphaScale ?? this.glowAlphaScale,
    );
  }

  @override
  DfPalette lerp(covariant ThemeExtension<DfPalette>? other, double t) {
    if (other is! DfPalette) return this;
    return DfPalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      navBar: Color.lerp(navBar, other.navBar, t)!,
      navBorder: Color.lerp(navBorder, other.navBorder, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      borderFaint: Color.lerp(borderFaint, other.borderFaint, t)!,
      yellow: Color.lerp(yellow, other.yellow, t)!,
      buttonFg: Color.lerp(buttonFg, other.buttonFg, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
      purpleDeep: Color.lerp(purpleDeep, other.purpleDeep, t)!,
      purpleDark: Color.lerp(purpleDark, other.purpleDark, t)!,
      purpleNight: Color.lerp(purpleNight, other.purpleNight, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSoft: Color.lerp(textSoft, other.textSoft, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textDim: Color.lerp(textDim, other.textDim, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      textOnPurple: Color.lerp(textOnPurple, other.textOnPurple, t)!,
      textLilac: Color.lerp(textLilac, other.textLilac, t)!,
      textChipMuted: Color.lerp(textChipMuted, other.textChipMuted, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
      onHeroMuted: Color.lerp(onHeroMuted, other.onHeroMuted, t)!,
      iconTileBg: Color.lerp(iconTileBg, other.iconTileBg, t)!,
      iconTileFg: Color.lerp(iconTileFg, other.iconTileFg, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      bannerWarningText:
          Color.lerp(bannerWarningText, other.bannerWarningText, t)!,
      glowAlphaScale:
          glowAlphaScale + (other.glowAlphaScale - glowAlphaScale) * t,
    );
  }
}

extension DfThemeContext on BuildContext {
  DfPalette get df => Theme.of(this).extension<DfPalette>() ?? DfPalette.dark;
}

/// Spacing and radius tokens from the reference design system, respecting the
/// minimum 48dp touch target on interactive surfaces.
abstract final class DfSpacing {
  const DfSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;

  static const double screen = 20;
  static const double card = 16;
  static const double gap = 14;

  static const double rChip = 11;
  static const double rRow = 13;
  static const double rCard = 16;
  static const double rPanel = 20;
  static const double rHero = 22;

  static const double tapTarget = kMinTouchTarget;
}

/// Type scale: Saira Condensed display & numerals; Barlow body, meta & UI copy.
abstract final class DfText {
  const DfText._();

  static TextStyle _display(
    double size, {
    Color? color,
    double height = 1.0,
  }) {
    return GoogleFonts.sairaCondensed(
      fontSize: size,
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      color: color,
      height: height,
      letterSpacing: 0.4,
    );
  }

  /// Upright condensed — for numbers, where italic hurts legibility.
  static TextStyle number(double size, {Color? color}) {
    return GoogleFonts.sairaCondensed(
      fontSize: size,
      fontWeight: FontWeight.w800,
      color: color,
      height: 1.0,
    );
  }

  static TextStyle h1({Color? color}) => _display(32, color: color, height: 0.95);
  static TextStyle h2({Color? color}) => _display(26, color: color, height: 1.0);
  static TextStyle h3({Color? color}) => _display(21, color: color, height: 1.05);
  static TextStyle h4({Color? color}) => _display(17, color: color, height: 1.05);

  static TextStyle body({Color? color, double size = 13.5}) {
    return GoogleFonts.barlow(
      fontSize: size,
      fontWeight: FontWeight.w500,
      color: color,
      height: 1.5,
    );
  }

  static TextStyle meta({Color? color, double size = 11.5}) {
    return GoogleFonts.barlow(
      fontSize: size,
      fontWeight: FontWeight.w500,
      color: color,
      height: 1.4,
    );
  }

  static TextStyle eyebrow({Color? color, double size = 10.5}) {
    return GoogleFonts.barlow(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      letterSpacing: 1.4,
    );
  }

  static TextStyle button({Color? color, double size = 15}) {
    return GoogleFonts.barlow(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: color,
      letterSpacing: 0.4,
    );
  }

  static TextStyle label({Color? color, double size = 13.5}) {
    return GoogleFonts.barlow(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: color,
    );
  }
}

/// Converts stored member appearance setting into Flutter's [ThemeMode].
ThemeMode themeModeForMember(AppThemeMode? mode) => switch (mode) {
  AppThemeMode.light => ThemeMode.light,
  AppThemeMode.system => ThemeMode.system,
  AppThemeMode.dark || null => ThemeMode.dark,
};

abstract final class DfTheme {
  const DfTheme._();

  static final ThemeData dark = _build(DfPalette.dark);
  static final ThemeData light = _build(DfPalette.light);

  static ThemeData _build(DfPalette palette) {
    final isDark = palette.isDark;
    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    final scheme = ColorScheme(
      brightness: palette.brightness,
      primary: palette.yellow,
      onPrimary: palette.buttonFg,
      secondary: palette.purple,
      onSecondary: palette.onHero,
      surface: palette.surface,
      onSurface: palette.text,
      surfaceContainerHighest: palette.surfaceRaised,
      onSurfaceVariant: palette.textMuted,
      outline: palette.borderStrong,
      outlineVariant: palette.borderFaint,
      error: palette.danger,
      onError: isDark ? palette.bg : Colors.white,
    );

    final textTheme = TextTheme(
      displayLarge: DfText.h1(color: palette.text),
      headlineLarge: DfText.h2(color: palette.text),
      headlineMedium: DfText.h3(color: palette.text),
      headlineSmall: DfText.h4(color: palette.text),
      titleMedium: DfText.label(color: palette.text),
      bodyLarge: DfText.body(color: palette.text, size: 15),
      bodyMedium: DfText.body(color: palette.textSoft),
      bodySmall: DfText.meta(color: palette.textMuted),
      labelLarge: DfText.button(color: palette.buttonFg),
      labelMedium: DfText.label(color: palette.textSoft, size: 12.5),
      labelSmall: DfText.eyebrow(color: palette.textMuted),
    );

    return base.copyWith(
      scaffoldBackgroundColor: palette.bg,
      colorScheme: scheme,
      shadowColor: Colors.transparent,
      extensions: [palette],
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: palette.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      splashColor: palette.purple.withValues(alpha: 0.12),
      highlightColor: Colors.transparent,
      dividerTheme: DividerThemeData(
        color: palette.borderFaint,
        thickness: 1,
        space: 1,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? palette.yellow
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(palette.buttonFg),
        side: BorderSide(color: palette.borderStrong, width: 1.6),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DfSpacing.rPanel),
          side: BorderSide(color: palette.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.surfaceRaised,
        contentTextStyle: DfText.body(color: palette.text),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DfSpacing.rRow),
          side: BorderSide(color: palette.borderStrong),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: palette.yellow,
        linearTrackColor: palette.borderFaint,
        circularTrackColor: palette.borderFaint,
      ),
    );
  }
}
