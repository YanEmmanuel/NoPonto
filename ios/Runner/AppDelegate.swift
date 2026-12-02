import AudioToolbox
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "app.noponto.noponto/native",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterMethodNotImplemented)
        return
      }
      switch call.method {
      case "vibrateAlarm":
        let args = call.arguments as? [String: Any]
        let rawPattern = args?["pattern"] as? [Int] ?? [0, 500, 220, 500, 220, 750]
        self.triggerVibrationPattern(rawPattern)
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func triggerVibrationPattern(_ pattern: [Int]) {
    var elapsedMs = 0
    var index = 0
    while index < pattern.count {
      let duration = max(0, pattern[index])
      if index % 2 == 1 {
        let delaySeconds = Double(elapsedMs) / 1000.0
        DispatchQueue.main.asyncAfter(deadline: .now() + delaySeconds) {
          AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
      }
      elapsedMs += duration
      index += 1
    }
  }
}
