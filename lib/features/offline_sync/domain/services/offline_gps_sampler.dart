import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';

/// Throttles offline `GpsPoint` buffering so long offline trips do not flood
/// the 500-record batch queue with redundant 1 Hz fixes.
final class OfflineGpsSampler {
  OfflineGpsSampler({
    this.minInterval = defaultMinInterval,
    this.minDistanceMeters = defaultMinDistanceMeters,
  });

  static const defaultMinInterval = Duration(seconds: 15);
  static const defaultMinDistanceMeters = 25.0;

  final Duration minInterval;
  final double minDistanceMeters;
  final Map<int, ({NavigationCoordinate coordinate, DateTime timestampUtc})>
  _lastBySession = {};

  bool shouldRecord({
    required int sessionId,
    required NavigationCoordinate coordinate,
    required DateTime timestampUtc,
  }) {
    if (coordinate.latitude < -90 ||
        coordinate.latitude > 90 ||
        coordinate.longitude < -180 ||
        coordinate.longitude > 180) {
      return false;
    }
    final previous = _lastBySession[sessionId];
    if (previous == null) return true;
    final elapsed = timestampUtc.toUtc().difference(previous.timestampUtc);
    if (elapsed >= minInterval) return true;
    final moved = distanceMeters(previous.coordinate, coordinate);
    return moved >= minDistanceMeters;
  }

  void markRecorded({
    required int sessionId,
    required NavigationCoordinate coordinate,
    required DateTime timestampUtc,
  }) {
    _lastBySession[sessionId] = (
      coordinate: coordinate,
      timestampUtc: timestampUtc.toUtc(),
    );
  }

  void clearSession(int sessionId) => _lastBySession.remove(sessionId);

  void reset() => _lastBySession.clear();
}
