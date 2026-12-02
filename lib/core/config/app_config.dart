import 'package:flutter/foundation.dart';

class AppConfig {
  const AppConfig._();

  static const String appVersion = '0.4.4';
  static const String appBuildNumber = '13';
  static const String githubOwner = 'YanEmmanuel';
  static const String githubRepo = 'NoPonto';
  static const String githubLatestReleaseUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';
  static const String githubReleasesPageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases';

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static const String productionApiBaseUrl = 'https://api-noponto.yandev.cc';

  static String get apiBaseUrl {
    if (_envApiBaseUrl.isNotEmpty) return _envApiBaseUrl;
    if (kReleaseMode) return productionApiBaseUrl;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000';
    }
    return 'http://localhost:3000';
  }

  static String get realtimeSocketUrl => '$apiBaseUrl/realtime';

  static const String mapLightStyleUrl = String.fromEnvironment(
    'MAP_LIGHT_STYLE_URL',
    defaultValue: 'https://tiles.openfreemap.org/styles/bright',
  );
  static const String mapOledDarkStyleUrl = String.fromEnvironment(
    'MAP_DARK_STYLE_URL',
    defaultValue: 'https://tiles.openfreemap.org/styles/dark',
  );

  static const String desktopColorfulTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const double defaultLat = -7.119495;
  static const double defaultLng = -34.881960;
}
