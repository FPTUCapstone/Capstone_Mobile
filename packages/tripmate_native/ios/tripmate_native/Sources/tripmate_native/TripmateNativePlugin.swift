import Flutter
import MapboxMaps
import UIKit

/// Answers the channels MainActivity.kt answers on Android.
public class TripmateNativePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let device = FlutterMethodChannel(
      name: DeviceChannel.name, binaryMessenger: registrar.messenger())
    device.setMethodCallHandler(DeviceChannel.handle)
  }
}
