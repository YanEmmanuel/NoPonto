import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';

import '../config/app_config.dart';

final vectorMapStyleProvider =
    FutureProvider.family<Style?, bool>((ref, isDark) async {
  final styleUrl =
      isDark ? AppConfig.mapOledDarkStyleUrl : AppConfig.mapLightStyleUrl;
  try {
    return await StyleReader(uri: styleUrl).read();
  } catch (_) {
    return null;
  }
});
