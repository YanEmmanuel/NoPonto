import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/map/providers/app_providers.dart';
import 'features/map/screens/home_map_screen.dart';

class NoPontoApp extends ConsumerWidget {
  const NoPontoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'NoPonto',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.oledDark(),
      themeMode: themeMode,
      home: const HomeMapScreen(),
    );
  }
}
