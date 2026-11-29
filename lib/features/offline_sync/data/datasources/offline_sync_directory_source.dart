import 'dart:io';

import 'package:flutter/services.dart';

/// Resolves the app-private directory for UC-70 offline sync storage via the
/// existing Android device MethodChannel without initializing Mapbox.
class OfflineSyncDirectorySource {
  const OfflineSyncDirectorySource({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'com.tripmate.trip_mate_mobile/device';
  final MethodChannel _channel;

  Future<Directory> resolveRoot() async {
    try {
      final path = await _channel.invokeMethod<String>('getOfflineSyncPath');
      if (path != null && path.trim().isNotEmpty) {
        return Directory(path);
      }
    } on PlatformException {
      // Fall back below when channel is unavailable.
    } on MissingPluginException {
      // Non-Android / unit-test environments fall back to system temp.
    }
    return Directory('${Directory.systemTemp.path}/tripmate-offline-sync');
  }
}
