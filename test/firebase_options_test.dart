import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/firebase_options.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('iOS uses the iOS Firebase app', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    final options = DefaultFirebaseOptions.currentPlatform;

    expect(options.appId, '1:105500206516:ios:0844cba51059c661d57ee1');
    expect(options.iosBundleId, 'com.tripmate.tripMateMobile');
  });

  test('Android keeps the Android Firebase app', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    expect(
      DefaultFirebaseOptions.currentPlatform,
      DefaultFirebaseOptions.android,
    );
  });

  test('Info.plist registers the Google Sign-In client and callback', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final clientId = DefaultFirebaseOptions.ios.iosClientId!;
    final reversed = clientId.split('.').reversed.join('.');

    expect(plist, contains('<key>GIDClientID</key>'));
    expect(plist, contains('<string>$clientId</string>'));
    expect(plist, contains('<string>$reversed</string>'));
  });
}
