import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

export 'app_colors.dart';
export 'app_spacing.dart';
export 'app_typography.dart';

/// Sistema de Tema Material You 3 Orgânico (Google Pixel / Google Maps feel)
/// com paletas dedicadas inspiradas no Uber Light e Uber Dark.
class AppTheme {
  const AppTheme._();

  static ThemeData light() {
    final seedScheme = ColorScheme.fromSeed(
      seedColor: NoPontoColors.accentGreenDark,
      brightness: Brightness.light,
      primary: const Color(0xFF111315),
      onPrimary: Colors.white,
      secondary: NoPontoColors.accentBlue,
      onSecondary: Colors.white,
      tertiary: NoPontoColors.accentGreenDark,
      surface: NoPontoPalette.light.sheetSurface,
      onSurface: const Color(0xFF111315),
    );

    final textTheme = AppTypography.buildTextTheme(Brightness.light);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: seedScheme,
      scaffoldBackgroundColor: NoPontoPalette.light.mapBackground,
      textTheme: textTheme,
      extensions: const [NoPontoPalette.light],
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
          ),
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: NoPontoPalette.light.cardSurface,
        selectedColor: NoPontoPalette.light.transitBlueContainer,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusChip),
        ),
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 12.5),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF161C24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusChip),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: NoPontoPalette.light.subtleOutline,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData oledDark() {
    final seedScheme = ColorScheme.fromSeed(
      seedColor: NoPontoColors.accentGreen,
      brightness: Brightness.dark,
      primary: NoPontoColors.accentGreen,
      onPrimary: const Color(0xFF051B10),
      secondary: NoPontoPalette.dark.transitBlue,
      onSecondary: const Color(0xFF06162E),
      tertiary: NoPontoColors.accentAmber,
      surface: NoPontoPalette.dark.sheetSurface,
      onSurface: const Color(0xFFF8FAFC),
    );

    final textTheme = AppTypography.buildTextTheme(Brightness.dark);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: seedScheme,
      scaffoldBackgroundColor: NoPontoPalette.dark.mapBackground,
      textTheme: textTheme,
      extensions: const [NoPontoPalette.dark],
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
          ),
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 14),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: NoPontoPalette.dark.cardSurface,
        selectedColor: NoPontoPalette.dark.liveGreenContainer,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusChip),
        ),
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 12.5),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: NoPontoPalette.dark.cardSurfaceElevated,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusChip),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: NoPontoPalette.dark.subtleOutline,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
