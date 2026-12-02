import 'package:flutter/foundation.dart';

/// Configuração central do app NoPonto.
///
/// Toda comunicação HTTP e WebSocket aponta EXCLUSIVAMENTE para a API NestJS
/// do NoPonto configurada via `--dart-define`.
class AppConfig {
  const AppConfig._();

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Domínio oficial de produção da API NoPonto (usado automaticamente em builds release).
  static const String productionApiBaseUrl = 'https://api-noponto.yandev.cc';

  /// URL base da API NestJS do NoPonto.
  /// - Override explícito: `--dart-define=API_BASE_URL=...`
  /// - Release (APK/AAB): `https://api.nopono.yandev.cc`
  /// - Debug local: `http://10.0.2.2:3000` (emulador Android) ou `http://localhost:3000` (desktop/iOS).
  static String get apiBaseUrl {
    if (_envApiBaseUrl.isNotEmpty) return _envApiBaseUrl;
    if (kReleaseMode) return productionApiBaseUrl;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  /// Namespace WebSocket dedicado ao streaming de veículos.
  static String get realtimeSocketUrl => '$apiBaseUrl/realtime';

  /// Estilos vetoriais coloridos via OpenFreeMap (Android/iOS/Web — MapLibre GL).
  /// `bright` (Uber Light colorido) e `dark` (Uber Dark).
  static const String mapLightStyleUrl = String.fromEnvironment(
    'MAP_LIGHT_STYLE_URL',
    defaultValue: 'https://tiles.openfreemap.org/styles/bright',
  );
  static const String mapOledDarkStyleUrl = String.fromEnvironment(
    'MAP_DARK_STYLE_URL',
    defaultValue: 'https://tiles.openfreemap.org/styles/dark',
  );

  /// Camada única rápida (Fastly CDN + cache local em disco = 0ms no pan/zoom)
  /// estilizada com a paleta colorida Uber Light e Uber Dark no Linux/Desktop.
  static const String desktopColorfulTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Coordenadas padrão iniciais (João Pessoa - PB — Parque Sólon de Lucena / Lagoa).
  static const double defaultLat = -7.119495;
  static const double defaultLng = -34.881960;
}
