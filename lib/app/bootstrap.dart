import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:trip_mate_mobile/app/app.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/app_initialization_status.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/features/traveler/data/datasources/offline_map_data_source.dart';
import 'package:trip_mate_mobile/firebase_options.dart';

Future<AppInitializationStatus> bootstrap({
  AppConfig? config,
  bool launchApp = true,
}) async {
  WidgetsFlutterBinding.ensureInitialized();

  var isFirebaseAvailable = false;
  String? firebaseError;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    isFirebaseAvailable = true;
  } catch (e) {
    firebaseError = 'Firebase initialization unavailable: ${e.runtimeType}';
    debugPrint('[Bootstrap] $firebaseError');
  }

  var isGoogleSignInAvailable = false;
  String? googleSignInError;
  try {
    // Android needs the Web client ID (client_type 3 in google-services.json)
    // as serverClientId, otherwise authenticate() returns no idToken.
    await GoogleSignIn.instance.initialize(
      serverClientId:
          '105500206516-7vsqkiqpm1sfllf8i48sq8jv3kpvd3si.apps.googleusercontent.com',
    );
    isGoogleSignInAvailable = true;
  } catch (e) {
    googleSignInError = 'GoogleSignIn unavailable: ${e.runtimeType}';
    debugPrint('[Bootstrap] $googleSignInError');
  }

  await configureDependencies(config: config);

  var isMapboxAvailable = false;
  String? mapboxError;
  final mapboxAccessToken = serviceLocator<AppConfig>().mapboxAccessToken;
  if (mapboxAccessToken != null && mapboxAccessToken.isNotEmpty) {
    try {
      MapboxOptions.setAccessToken(mapboxAccessToken);
      isMapboxAvailable = true;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          // Must precede every MapWidget: SDK store/style options are global.
          await serviceLocator<OfflineMapDataSource>().initialize();
        } catch (error) {
          // Existing online maps still work; offline operations retry safely.
          debugPrint(
            '[Bootstrap] Offline map storage unavailable: ${error.runtimeType}',
          );
        }
      }
    } catch (e) {
      mapboxError = 'Mapbox token configuration unavailable: ${e.runtimeType}';
      debugPrint('[Bootstrap] $mapboxError');
    }
  }

  final status = AppInitializationStatus(
    isFirebaseAvailable: isFirebaseAvailable,
    isGoogleSignInAvailable: isGoogleSignInAvailable,
    isMapboxAvailable: isMapboxAvailable,
    firebaseError: firebaseError,
    googleSignInError: googleSignInError,
    mapboxError: mapboxError,
  );

  if (serviceLocator.isRegistered<AppInitializationStatus>()) {
    await serviceLocator.unregister<AppInitializationStatus>();
  }
  serviceLocator.registerSingleton<AppInitializationStatus>(status);

  if (launchApp) {
    runApp(const TripMateApp());
  }

  return status;
}
