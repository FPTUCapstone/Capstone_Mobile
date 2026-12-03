import Flutter
import UIKit

/// Answers the channels MainActivity.kt answers on Android.
public class TripmateNativePlugin: NSObject, FlutterPlugin {
  private var offlineMap: OfflineMapChannel?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let device = FlutterMethodChannel(
      name: DeviceChannel.name, binaryMessenger: registrar.messenger())
    device.setMethodCallHandler(DeviceChannel.handle)

    let plugin = TripmateNativePlugin()
    plugin.offlineMap = OfflineMapChannel(messenger: registrar.messenger())
    // Publishing keeps the instance alive and delivers detachFromEngine.
    registrar.publish(plugin)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    offlineMap?.dispose()
    offlineMap = nil
  }
}
