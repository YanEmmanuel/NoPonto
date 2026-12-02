import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app.dart';

void main() {
  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();

      // Captura erros de framework e plataforma sem matar o app abruptamente no celular
      FlutterError.onError = (details) {
        FlutterError.presentError(details);
      };
      ErrorWidget.builder = (details) {
        return const SizedBox.shrink();
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        debugPrint('NoPonto unhandled error: $error');
        return true;
      };

      // Habilita SQLite nativo (FFI) apenas em Desktop (Linux, Windows e macOS)
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.linux ||
              defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.macOS)) {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
      }

      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
        ),
      );

      runApp(
        const ProviderScope(
          child: NoPontoApp(),
        ),
      );
    },
    (error, stack) {
      debugPrint('NoPonto zone error: $error');
    },
  );
}
