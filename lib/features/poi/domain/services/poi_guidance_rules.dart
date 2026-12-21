import 'package:trip_mate_mobile/features/traveler/domain/entities/navigation_route.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/geo_distance.dart';

// Guidance to a single POI outside an itinerary. Thresholds match the web
// (`src/features/public/pois/utils/poiNavigationProgress.ts`) so both apps
// behave the same way.

const poiArrivalRadiusMeters = 50.0;
const poiArrivalMaxAccuracyMeters = 30.0;
const poiOffRouteThresholdMeters = 60.0;
const poiOffRouteConsecutiveFixes = 3;
const poiOffRouteMaxAccuracyMeters = 50.0;
const poiRerouteCooldown = Duration(seconds: 30);

/// The route is drawn on page load only within this distance; farther away the
/// page shows the distance and waits for the user to ask.
const poiAutoPreviewMaxMeters = 50000.0;

bool isWithinAutoPreviewRange(double meters) =>
    meters <= poiAutoPreviewMaxMeters;

/// The user is at the POI: close enough on an accurate fix.
bool hasArrivedAtPoi(
  NavigationCoordinate position,
  double? accuracyMeters,
  NavigationCoordinate destination,
) {
  if (accuracyMeters != null && accuracyMeters > poiArrivalMaxAccuracyMeters) {
    return false;
  }
  return distanceMeters(position, destination) <= poiArrivalRadiusMeters;
}

/// Decides when the user has left the route long enough to ask for a new one.
final class PoiOffRouteMonitor {
  int _consecutive = 0;
  DateTime? _lastRerouteAt;

  /// Records one fix; true when a new route should be requested now.
  bool observe(
    double distanceFromRouteMeters,
    double? accuracyMeters,
    DateTime now,
  ) {
    if (accuracyMeters != null &&
        accuracyMeters > poiOffRouteMaxAccuracyMeters) {
      return false;
    }
    if (distanceFromRouteMeters <= poiOffRouteThresholdMeters) {
      _consecutive = 0;
      return false;
    }
    _consecutive += 1;
    if (_consecutive < poiOffRouteConsecutiveFixes) return false;
    final last = _lastRerouteAt;
    if (last != null && now.difference(last) < poiRerouteCooldown) {
      return false;
    }
    _consecutive = 0;
    _lastRerouteAt = now;
    return true;
  }

  /// Forgets the consecutive count, for example after a new route arrived.
  void reset() => _consecutive = 0;
}
