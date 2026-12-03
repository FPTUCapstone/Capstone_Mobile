import Flutter
import UIKit
import UserNotifications

enum DeviceChannel {
  static let name = "com.tripmate.trip_mate_mobile/device"

  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setSecure":
      // iOS has no window flag that blocks screenshots.
      result(nil)
    case "openNotificationSettings":
      openSettings(result)
    case "clearNotifications":
      UNUserNotificationCenter.current().removeAllDeliveredNotifications()
      result(nil)
    case "getOfflineSyncPath":
      do {
        let directory = try StorageLocations.excludedDirectory(
          named: "offline-sync", in: StorageLocations.applicationSupport())
        result(directory.path)
      } catch {
        result(
          FlutterError(
            code: "offline_sync_unavailable", message: "Offline storage is unavailable",
            details: nil))
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func openSettings(_ result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      guard let url = URL(string: UIApplication.openSettingsURLString) else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { opened in
        DispatchQueue.main.async { result(opened) }
      }
    }
  }
}
