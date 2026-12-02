import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/map/screens/home_map_screen.dart';
import 'features/settings/app_preferences_provider.dart';

class NoPontoApp extends ConsumerWidget {
  const NoPontoApp({super.key});

  static final ThemeData _lightTheme = AppTheme.light();
  static final ThemeData _darkTheme = AppTheme.oledDark();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(
      appPreferencesProvider.select((prefs) => prefs.themeMode),
    );

    return MaterialApp(
      title: 'NoPonto',
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: themeMode,
      home: const HomeMapScreen(),
    );
  }
}
