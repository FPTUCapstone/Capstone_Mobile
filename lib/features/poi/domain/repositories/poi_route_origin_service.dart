import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

/// Where a route to a POI starts: the device position.
final class PoiRouteOrigin {
  const PoiRouteOrigin({required this.access, this.coordinate});

  final NavigationLocationAccess access;

  /// Null when access was not granted or no position could be read.
  final NavigationCoordinate? coordinate;
}

/// Reads the device position for a route preview. Positions stay on the device
/// except as the Mapbox directions origin.
abstract interface class PoiRouteOriginService {
  /// The position when location access is already granted and the location
  /// service is on, otherwise null. Never shows a permission prompt.
  Future<NavigationCoordinate?> readIfPermitted();

  /// Asks for location access when needed, then reads the position.
  Future<PoiRouteOrigin> request();

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}
