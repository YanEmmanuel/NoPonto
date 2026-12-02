import 'package:flutter/material.dart';

/// Paleta oficial do NoPonto combinando:
/// - Cores do mapa & mobilidade do Uber (Dark & Light)
/// - Superfícies tonais orgânicas do Material You 3 (Google)
class NoPontoColors {
  const NoPontoColors._();

  // Acentos semânticos estilo Uber + Material You 3
  static const Color accentGreen = Color(0xFF06C167); // Uber Emerald (Ao vivo)
  static const Color accentGreenDark = Color(0xFF05A357);
  static const Color accentBlue = Color(0xFF276EF1); // Uber Transit Blue
  static const Color accentAmber = Color(0xFFFFC043); // Sinal instável / Alerta
  static const Color accentCoral = Color(0xFFFF5A5F); // Lotado / Ocorrência

  // Compatibilidade legada
  static const Color oledBlack = Color(0xFF0E131A);
  static const Color oledSurface = Color(0xFF171E28);
  static const Color oledBorder = Color(0xFF263140);
}

/// ThemeExtension Material You 3 com superfícies tonais orgânicas (sem bordas duras).
@immutable
class NoPontoPalette extends ThemeExtension<NoPontoPalette> {
  const NoPontoPalette({
    required this.mapBackground,
    required this.sheetSurface,
    required this.cardSurface,
    required this.cardSurfaceElevated,
    required this.pillSurface,
    required this.subtleOutline,
    required this.routeActiveColor,
    required this.liveGreen,
    required this.liveGreenContainer,
    required this.amber,
    required this.amberContainer,
    required this.transitBlue,
    required this.transitBlueContainer,
    required this.mutedText,
  });

  final Color mapBackground;
  final Color sheetSurface;
  final Color cardSurface;
  final Color cardSurfaceElevated;
  final Color pillSurface;
  final Color subtleOutline;
  final Color routeActiveColor;
  final Color liveGreen;
  final Color liveGreenContainer;
  final Color amber;
  final Color amberContainer;
  final Color transitBlue;
  final Color transitBlueContainer;
  final Color mutedText;

  /// Uber Light + Material You 3 Orgânico (tons quentes e limpos estilo Google Maps)
  static const light = NoPontoPalette(
    mapBackground: Color(0xFFF2F1ED),
    sheetSurface: Color(0xFFFAFBF8),
    cardSurface: Color(0xFFF0F3EE),
    cardSurfaceElevated: Color(0xFFE6ECE4),
    pillSurface: Color(0xFFFFFFFF),
    subtleOutline: Color(0xFFDDE3DA),
    routeActiveColor: Color(0xFF276EF1),
    liveGreen: Color(0xFF05964F),
    liveGreenContainer: Color(0xFFD8F5E5),
    amber: Color(0xFFB4690E),
    amberContainer: Color(0xFFFFF0CE),
    transitBlue: Color(0xFF1D5CE0),
    transitBlueContainer: Color(0xFFDCE8FF),
    mutedText: Color(0xFF5A6470),
  );

  /// Uber Dark + Material You 3 Orgânico (slate-navy profundo + tons esmeralda e azul)
  static const dark = NoPontoPalette(
    mapBackground: Color(0xFF111720),
    sheetSurface: Color(0xFF12171F),
    cardSurface: Color(0xFF1B232F),
    cardSurfaceElevated: Color(0xFF232E3E),
    pillSurface: Color(0xFF19212C),
    subtleOutline: Color(0xFF293546),
    routeActiveColor: Color(0xFF3B82F6),
    liveGreen: Color(0xFF06C167),
    liveGreenContainer: Color(0xFF0D2F20),
    amber: Color(0xFFFFC043),
    amberContainer: Color(0xFF33260B),
    transitBlue: Color(0xFF60A5FA),
    transitBlueContainer: Color(0xFF142847),
    mutedText: Color(0xFF94A3B8),
  );

  @override
  NoPontoPalette copyWith({
    Color? mapBackground,
    Color? sheetSurface,
    Color? cardSurface,
    Color? cardSurfaceElevated,
    Color? pillSurface,
    Color? subtleOutline,
    Color? routeActiveColor,
    Color? liveGreen,
    Color? liveGreenContainer,
    Color? amber,
    Color? amberContainer,
    Color? transitBlue,
    Color? transitBlueContainer,
    Color? mutedText,
  }) {
    return NoPontoPalette(
      mapBackground: mapBackground ?? this.mapBackground,
      sheetSurface: sheetSurface ?? this.sheetSurface,
      cardSurface: cardSurface ?? this.cardSurface,
      cardSurfaceElevated: cardSurfaceElevated ?? this.cardSurfaceElevated,
      pillSurface: pillSurface ?? this.pillSurface,
      subtleOutline: subtleOutline ?? this.subtleOutline,
      routeActiveColor: routeActiveColor ?? this.routeActiveColor,
      liveGreen: liveGreen ?? this.liveGreen,
      liveGreenContainer: liveGreenContainer ?? this.liveGreenContainer,
      amber: amber ?? this.amber,
      amberContainer: amberContainer ?? this.amberContainer,
      transitBlue: transitBlue ?? this.transitBlue,
      transitBlueContainer: transitBlueContainer ?? this.transitBlueContainer,
      mutedText: mutedText ?? this.mutedText,
    );
  }

  @override
  NoPontoPalette lerp(ThemeExtension<NoPontoPalette>? other, double t) {
    if (other is! NoPontoPalette) return this;
    return NoPontoPalette(
      mapBackground: Color.lerp(mapBackground, other.mapBackground, t)!,
      sheetSurface: Color.lerp(sheetSurface, other.sheetSurface, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      cardSurfaceElevated:
          Color.lerp(cardSurfaceElevated, other.cardSurfaceElevated, t)!,
      pillSurface: Color.lerp(pillSurface, other.pillSurface, t)!,
      subtleOutline: Color.lerp(subtleOutline, other.subtleOutline, t)!,
      routeActiveColor:
          Color.lerp(routeActiveColor, other.routeActiveColor, t)!,
      liveGreen: Color.lerp(liveGreen, other.liveGreen, t)!,
      liveGreenContainer:
          Color.lerp(liveGreenContainer, other.liveGreenContainer, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
      amberContainer: Color.lerp(amberContainer, other.amberContainer, t)!,
      transitBlue: Color.lerp(transitBlue, other.transitBlue, t)!,
      transitBlueContainer:
          Color.lerp(transitBlueContainer, other.transitBlueContainer, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
    );
  }
}

extension NoPontoThemeContext on BuildContext {
  NoPontoPalette get npColors =>
      Theme.of(this).extension<NoPontoPalette>() ?? NoPontoPalette.dark;
}
