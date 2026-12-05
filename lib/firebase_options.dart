import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

abstract final class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }

    return defaultTargetPlatform == TargetPlatform.iOS ? ios : android;
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAwyWeN7JqF9gL8EtNs7Ce9RX5J4uFmLz0',
    appId: '1:105500206516:web:501b63e433d96813d57ee1',
    messagingSenderId: '105500206516',
    projectId: 'tripmate-82be3',
    storageBucket: 'tripmate-82be3.firebasestorage.app',
    authDomain: 'tripmate-82be3.firebaseapp.com',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyASVydJjC5022SWD-4faBOXF4fZXJNTMqw',
    appId: '1:105500206516:ios:0844cba51059c661d57ee1',
    messagingSenderId: '105500206516',
    projectId: 'tripmate-82be3',
    storageBucket: 'tripmate-82be3.firebasestorage.app',
    iosClientId:
        '105500206516-e9k4odg84lamfcj0fn65fdhoahi8mt6l.apps.googleusercontent.com',
    iosBundleId: 'com.tripmate.tripMateMobile',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAwyWeN7JqF9gL8EtNs7Ce9RX5J4uFmLz0',
    appId: '1:105500206516:android:501b63e433d96813d57ee1',
    messagingSenderId: '105500206516',
    projectId: 'tripmate-82be3',
    storageBucket: 'tripmate-82be3.firebasestorage.app',
  );
}
