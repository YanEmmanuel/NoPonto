import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tipografia curada (Skill flutter-frontend-design):
/// - Display / Títulos / Números de linha & ETA: Plus Jakarta Sans (geométrica, estilo Uber/Google)
/// - Corpo / Rótulos: DM Sans (orgânica, quente e altamente legível)
class AppTypography {
  const AppTypography._();

  static TextTheme buildTextTheme(Brightness brightness) {
    final baseColor =
        brightness == Brightness.dark ? const Color(0xFFF8FAFC) : const Color(0xFF111315);
    final secondaryColor =
        brightness == Brightness.dark ? const Color(0xFFCBD5E1) : const Color(0xFF3E4650);

    final bodyTheme = GoogleFonts.dmSansTextTheme().apply(
      bodyColor: baseColor,
      displayColor: baseColor,
    );

    return bodyTheme.copyWith(
      headlineSmall: GoogleFonts.plusJakartaSans(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: baseColor,
      ),
      titleLarge: GoogleFonts.plusJakartaSans(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: baseColor,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
        color: baseColor,
      ),
      titleSmall: GoogleFonts.plusJakartaSans(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.1,
        color: baseColor,
      ),
      bodyLarge: GoogleFonts.dmSans(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: baseColor,
      ),
      bodyMedium: GoogleFonts.dmSans(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: secondaryColor,
      ),
      bodySmall: GoogleFonts.dmSans(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondaryColor,
      ),
      labelLarge: GoogleFonts.plusJakartaSans(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: baseColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      labelSmall: GoogleFonts.dmSans(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: secondaryColor,
      ),
    );
  }
}
