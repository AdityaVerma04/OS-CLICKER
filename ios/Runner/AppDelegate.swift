import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.tapflow/native",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "getCapabilities":
          result([
            "platform": "ios",
            "canClick": false,
            "canCaptureScreenCoordinates": false,
            "canGlobalEmergencyShortcut": false,
            "requiresExplicitPermission": false,
            "hasPermission": false,
            "isLimitedMode": true,
            "statusHeadline": "iOS • Limited Mode (Sequence Designer Only)",
            "permissionExplanation": "iOS does not allow apps to click or tap inside other apps. You can create, save, edit, and review sequences here, but live cross-app clicking is unavailable.",
            "limitationNotice": "Live clicking, screen coordinate capture, and global emergency shortcuts are disabled on iOS because Apple does not permit unrestricted cross-app input.",
            "canOpenPermissionSettings": false,
            "isWayland": false,
          ])

        case "performClick":
          result(false)

        case "captureNextCoordinate":
          result(nil)

        case "registerEmergencyShortcut":
          result([
            "ok": false,
            "error": "Global keyboard shortcuts and cross-app clicking are not available on iOS.",
          ])

        case "unregisterEmergencyShortcut":
          result(nil)

        case "openPermissionSettings":
          result(false)

        case "getAppDataDir":
          let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
          let dir = base?.appendingPathComponent("TapFlow", isDirectory: true).path ?? ""
          result(dir)

        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
