import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';
import 'app_metrics.dart';

/// Builds text styles for a locale.
///
/// Latin scripts use Baloo 2 (headings) and Nunito (body). Urdu uses
/// Noto Nastaliq Urdu with a taller line height, and Noto Naskh Arabic for
/// big letters and digits where Nastaliq glyphs would be hard to read.
class AppTypography {
  const AppTypography({required this.locale, this.useGoogleFonts = true});

  final Locale locale;

  /// Tests and golden builds turn this off to avoid font network access.
  final bool useGoogleFonts;

  bool get isUrdu => locale.languageCode == 'ur';

  TextStyle _font(String family, {required double size, required FontWeight weight, double? height}) {
    // `locale` turns on OpenType localized forms, e.g. Urdu-shaped digits ۴ ۶ ۷.
    final base = TextStyle(fontSize: size, fontWeight: weight, height: height, color: AppColors.ink, locale: locale);
    return useGoogleFonts ? GoogleFonts.getFont(family, textStyle: base) : base;
  }

  TextStyle heading(double size) => isUrdu
      ? _font('Noto Nastaliq Urdu', size: size - 4, weight: FontWeight.w700, height: 1.9)
      : _font('Baloo 2', size: size, weight: FontWeight.w800, height: 1.08);

  TextStyle body(double size, {FontWeight weight = FontWeight.w700}) => isUrdu
      ? _font('Noto Nastaliq Urdu', size: size + 1, weight: FontWeight.w400, height: 2)
      : _font('Nunito', size: size, weight: weight, height: 1.4);

  /// Letters and numbers on answer tiles and counters.
  TextStyle tile(double size) => isUrdu
      ? _font('Noto Naskh Arabic', size: size, weight: FontWeight.w700, height: 1.1)
      : _font('Baloo 2', size: size, weight: FontWeight.w800, height: 1);

  TextTheme textTheme() => TextTheme(
    displayLarge: heading(50),
    headlineLarge: heading(34),
    headlineMedium: heading(26),
    titleLarge: heading(20),
    labelLarge: heading(22),
    bodyLarge: body(16),
    bodyMedium: body(15),
    bodySmall: body(13, weight: FontWeight.w600),
    labelSmall: body(12, weight: FontWeight.w800).copyWith(letterSpacing: isUrdu ? 0 : .6),
  );
}

abstract final class AppTheme {
  static ThemeData build(Locale locale, {bool useGoogleFonts = true}) {
    final typography = AppTypography(locale: locale, useGoogleFonts: useGoogleFonts);
    final textTheme = typography.textTheme();
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.surface,
        error: AppColors.error,
      ),
      scaffoldBackgroundColor: AppColors.bgChild,
      textTheme: textTheme,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? AppColors.primary : AppColors.switchOff,
        ),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF9FBFE),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line, width: 1.5),
        ),
      ),
      extensions: [AppTypographyExtension(typography)],
    );
  }
}

/// Gives widgets access to the locale-aware [AppTypography].
class AppTypographyExtension extends ThemeExtension<AppTypographyExtension> {
  const AppTypographyExtension(this.typography);

  final AppTypography typography;

  @override
  AppTypographyExtension copyWith({AppTypography? typography}) => AppTypographyExtension(typography ?? this.typography);

  @override
  AppTypographyExtension lerp(covariant AppTypographyExtension? other, double t) => other ?? this;
}

extension AppThemeContext on BuildContext {
  TextTheme get text => Theme.of(this).textTheme;

  AppTypography get typo =>
      Theme.of(this).extension<AppTypographyExtension>()?.typography ??
      AppTypography(locale: Localizations.localeOf(this), useGoogleFonts: false);

  /// True when the OS or the parent setting asks for less motion.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;
}
