import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/platform/offline_map_support.dart';

void main() {
  group('supportsOfflineMaps', () {
    test('is true on Android and iOS', () {
      for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
        expect(
          supportsOfflineMaps(isWeb: false, platform: platform),
          isTrue,
          reason: '$platform',
        );
      }
    });

    test('is false on desktop platforms', () {
      for (final platform in [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(
          supportsOfflineMaps(isWeb: false, platform: platform),
          isFalse,
          reason: '$platform',
        );
      }
    });

    test('is false on the web even in an iOS browser', () {
      expect(
        supportsOfflineMaps(isWeb: true, platform: TargetPlatform.iOS),
        isFalse,
      );
    });
  });

  group('isOfflineMapConfigured', () {
    test('needs a Mapbox token on a supported platform', () {
      expect(
        isOfflineMapConfigured(
          token: 'pk.test',
          isWeb: false,
          platform: TargetPlatform.iOS,
        ),
        isTrue,
      );
      expect(
        isOfflineMapConfigured(
          token: null,
          isWeb: false,
          platform: TargetPlatform.iOS,
        ),
        isFalse,
      );
    });
  });
}
