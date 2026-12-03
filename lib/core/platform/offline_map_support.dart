import 'package:flutter/foundation.dart';

/// Platforms that ship the native offline map bridge.
bool supportsOfflineMaps({bool isWeb = kIsWeb, TargetPlatform? platform}) {
  if (isWeb) return false;
  final target = platform ?? defaultTargetPlatform;
  return target == TargetPlatform.android || target == TargetPlatform.iOS;
}

/// Offline map downloads also need a Mapbox token in this build.
bool isOfflineMapConfigured({
  required String? token,
  bool isWeb = kIsWeb,
  TargetPlatform? platform,
}) => token != null && supportsOfflineMaps(isWeb: isWeb, platform: platform);
