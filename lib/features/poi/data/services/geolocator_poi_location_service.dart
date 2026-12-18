import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_location.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_location_service.dart';

final class GeolocatorPoiLocationService implements PoiLocationService {
  const GeolocatorPoiLocationService();

  static const _freshLocationAge = Duration(minutes: 2);
  static const _positionTimeout = Duration(seconds: 8);

  @override
  Future<PoiLocation> requestCurrentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationPermissionFailure(
        'Dịch vụ vị trí đang tắt. Bạn vẫn có thể khám phá địa điểm.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationPermissionFailure();
    }

    Position? lastKnown;
    try {
      lastKnown = await Geolocator.getLastKnownPosition();
    } catch (_) {
      lastKnown = null;
    }

    if (lastKnown != null &&
        DateTime.now().difference(lastKnown.timestamp).abs() <=
            _freshLocationAge) {
      return PoiLocation(
        latitude: lastKnown.latitude,
        longitude: lastKnown.longitude,
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: _positionTimeout,
        ),
      );
      return PoiLocation(
        latitude: position.latitude,
        longitude: position.longitude,
      );
    } on TimeoutException {
      final fallback = lastKnown ?? await Geolocator.getLastKnownPosition();
      if (fallback != null) {
        return PoiLocation(
          latitude: fallback.latitude,
          longitude: fallback.longitude,
        );
      }
      throw const LocationPermissionFailure(
        'Không thể xác định vị trí lúc này. Vui lòng thử lại hoặc chọn điểm đến.',
      );
    } catch (_) {
      final fallback = lastKnown ?? await Geolocator.getLastKnownPosition();
      if (fallback != null) {
        return PoiLocation(
          latitude: fallback.latitude,
          longitude: fallback.longitude,
        );
      }
      throw const LocationPermissionFailure(
        'Không thể xác định vị trí lúc này. Vui lòng thử lại hoặc chọn điểm đến.',
      );
    }
  }
}
