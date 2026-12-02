import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum ApkInstallResult {
  started,
  needsPermission,
  unsupported,
  failed,
}

class NativeAndroidBridge {
  const NativeAndroidBridge._();

  static const MethodChannel _channel =
      MethodChannel('app.noponto.noponto/native');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _supportsVibration =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<ApkInstallResult> installApk(String filePath) async {
    if (!_isAndroid) return ApkInstallResult.unsupported;
    try {
      final res = await _channel.invokeMethod<String>(
        'installApk',
        {'filePath': filePath},
      );
      return switch (res) {
        'started' => ApkInstallResult.started,
        'needs_permission' => ApkInstallResult.needsPermission,
        _ => ApkInstallResult.failed,
      };
    } catch (_) {
      return ApkInstallResult.failed;
    }
  }

  static Future<void> vibrateAlarm({
    List<int> pattern = const [0, 500, 220, 500, 220, 750],
  }) async {
    if (!_supportsVibration) return;
    try {
      await _channel.invokeMethod<bool>(
        'vibrateAlarm',
        {'pattern': pattern},
      );
    } catch (_) {}
  }
}
