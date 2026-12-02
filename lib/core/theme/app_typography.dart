import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tipografia curada (Skill flutter-frontend-design):
/// - Display / Títulos / Números de linha & ETA: Plus Jakarta Sans (geométrica, estilo Uber/Google)
/// - Corpo / Rótulos: DM Sans (orgânica, quente e altamente legível)
class AppTypography {
  const AppTypography._();

  static TextTheme buildTextTheme(Brightness brightness) {
    final baseColor = brightness == Brightness.dark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF111315);
    final secondaryColor = brightness == Brightness.dark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4650);

    TextStyle displayStyle({
      required double fontSize,
      required FontWeight fontWeight,
      double? letterSpacing,
      required Color color,
      List<FontFeature>? fontFeatures,
    }) {
      try {
        return GoogleFonts.plusJakartaSans(
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: letterSpacing,
          color: color,
          fontFeatures: fontFeatures,
        );
      } catch (_) {
        return TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: letterSpacing,
          color: color,
          fontFeatures: fontFeatures,
        );
      }
    }

    TextStyle bodyStyle({
      required double fontSize,
      required FontWeight fontWeight,
      double? letterSpacing,
      required Color color,
    }) {
      try {
        return GoogleFonts.dmSans(
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: letterSpacing,
          color: color,
        );
      } catch (_) {
        return TextStyle(
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: letterSpacing,
          color: color,
        );
      }
    }

    TextTheme baseTheme;
    try {
      baseTheme = GoogleFonts.dmSansTextTheme().apply(
        bodyColor: baseColor,
        displayColor: baseColor,
      );
    } catch (_) {
      baseTheme = ThemeData(brightness: brightness).textTheme.apply(
            bodyColor: baseColor,
            displayColor: baseColor,
          );
    }

    return baseTheme.copyWith(
      headlineSmall: displayStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: baseColor,
      ),
      titleLarge: displayStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: baseColor,
      ),
      titleMedium: displayStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
        color: baseColor,
      ),
      titleSmall: displayStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        color: baseColor,
      ),
      bodyLarge: bodyStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: baseColor,
      ),
      bodyMedium: bodyStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: secondaryColor,
      ),
      bodySmall: bodyStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondaryColor,
      ),
      labelLarge: displayStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: baseColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      labelSmall: bodyStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: secondaryColor,
      ),
    );
  }
}
