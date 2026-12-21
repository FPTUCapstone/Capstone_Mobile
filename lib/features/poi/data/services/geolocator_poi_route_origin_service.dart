import 'package:geolocator/geolocator.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_route_origin_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/navigation_location_tracker.dart';

final class GeolocatorPoiRouteOriginService implements PoiRouteOriginService {
  const GeolocatorPoiRouteOriginService();

  static const _freshLocationAge = Duration(minutes: 2);
  static const _positionTimeout = Duration(seconds: 10);

  @override
  Future<NavigationCoordinate?> readIfPermitted() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return null;
      }
    } catch (_) {
      return null;
    }
    return _read();
  }

  @override
  Future<PoiRouteOrigin> request() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const PoiRouteOrigin(
        access: NavigationLocationAccess.serviceDisabled,
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    final access = switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse => NavigationLocationAccess.granted,
      LocationPermission.deniedForever =>
        NavigationLocationAccess.deniedForever,
      _ => NavigationLocationAccess.denied,
    };
    if (access != NavigationLocationAccess.granted) {
      return PoiRouteOrigin(access: access);
    }
    return PoiRouteOrigin(access: access, coordinate: await _read());
  }

  Future<NavigationCoordinate?> _read() async {
    Position? lastKnown;
    try {
      lastKnown = await Geolocator.getLastKnownPosition();
    } catch (_) {
      lastKnown = null;
    }
    if (lastKnown != null &&
        DateTime.now().difference(lastKnown.timestamp).abs() <=
            _freshLocationAge) {
      return _toCoordinate(lastKnown);
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: _positionTimeout,
        ),
      );
      return _toCoordinate(position);
    } catch (_) {
      return lastKnown == null ? null : _toCoordinate(lastKnown);
    }
  }

  static NavigationCoordinate _toCoordinate(Position position) =>
      NavigationCoordinate(
        latitude: position.latitude,
        longitude: position.longitude,
      );

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
