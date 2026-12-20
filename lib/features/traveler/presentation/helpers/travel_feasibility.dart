import 'dart:math' as math;

import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/plan_feasibility.dart';

typedef GeoPoint = ({double latitude, double longitude});

double distanceKmBetween(GeoPoint a, GeoPoint b) {
  const earthRadiusKm = 6371.0;
  final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
  final dLng = (b.longitude - a.longitude) * math.pi / 180.0;
  final midLat = ((a.latitude + b.latitude) / 2.0) * math.pi / 180.0;
  final x = dLng * math.cos(midLat);
  return math.sqrt(x * x + dLat * dLat) * earthRadiusKm;
}

/// A trip that starts and ends this close together ends where it starts
/// (BUG-18).
const samePlaceKm = 0.3;

/// A plan at least this much over its end time is worth a question before it is
/// created (BUG-01).
const veryLateMinutes = 60;

final class TravelFeasibility {
  const TravelFeasibility({
    required this.transitMinutes,
    required this.isWarning,
    required this.message,
  });

  final int transitMinutes;
  final bool isWarning;
  final String message;
}

/// Straight-line time to the farthest place and back: an early, optimistic hint
/// that never blocks the form (BUG-04). [end] is null when the trip goes back to
/// where it started.
TravelFeasibility? estimateTravelFeasibility({
  required GeoPoint start,
  required GeoPoint? end,
  required List<GeoPoint> places,
  required TransportMode transportMode,
  required int availableMinutes,
  required bool multiDayEnabled,
}) {
  if (places.isEmpty || availableMinutes <= 0) return null;
  final back = end ?? start;
  final distanceKm = places
      .map(
        (place) =>
            distanceKmBetween(start, place) + distanceKmBetween(place, back),
      )
      .reduce(math.max);
  final speedKmh = switch (transportMode) {
    TransportMode.walking => 4.5,
    TransportMode.motorbike => 35.0,
    TransportMode.car => 30.0,
    TransportMode.publicTransit => 20.0,
  };
  final transitMinutes = (distanceKm / speedKmh * 60).round();
  final transitHours = (transitMinutes / 60).toStringAsFixed(1);
  final suggestedHours = math.max(6, (transitMinutes * 2 / 60).ceil());
  final String advice;
  if (suggestedHours <= maxAvailableMinutes ~/ 60) {
    advice =
        'Bạn nên tăng thời lượng lên từ $suggestedHours giờ để có thời gian '
        'trải nghiệm trọn vẹn.';
  } else if (transportMode == TransportMode.walking) {
    advice = 'Bạn nên đổi sang xe máy hoặc ô tô, hoặc chọn điểm gần hơn.';
  } else {
    advice = multiDayEnabled
        ? 'Bạn nên chọn điểm gần hơn hoặc lập chuyến nhiều ngày.'
        : 'Bạn nên chọn điểm gần hơn.';
  }
  return TravelFeasibility(
    transitMinutes: transitMinutes,
    isWarning: transitMinutes > 0.5 * availableMinutes,
    message:
        'Thời gian di chuyển 2 chiều (~${transitHours}h) chiếm hơn một nửa '
        'chuyến đi. $advice',
  );
}

/// Cheap check that decides whether asking the server for the real time is
/// worth the wait.
///
/// [visitMinutes] is how long each chosen place takes: a flat hour per place
/// missed two full-day places (QA 2026-12-19, F03).
bool mayBeVeryLate(
  int transitMinutes,
  Iterable<int> visitMinutes,
  int availableMinutes,
) =>
    transitMinutes > 0.5 * availableMinutes ||
    visitMinutes.fold(transitMinutes, (total, visit) => total + visit) >
        availableMinutes;

/// Reasons that only mean "too late"; with any other one creation explains the
/// problem itself.
const _timeReasons = {'ExceedsEndTime', 'ClosedAtArrival'};

final class VeryLatePlan {
  const VeryLatePlan({required this.lateMinutes, required this.droppedPoiIds});

  /// Null when the places do not even fit before midnight.
  final int? lateMinutes;
  final List<int> droppedPoiIds;
}

/// No window makes any chosen place fit and each only misses time (for example
/// it closes first), so creating would be refused (QA 2026-12-19, F02).
bool noPlaceCanFit(PlanFeasibility feasibility, List<int> chosenPoiIds) =>
    !feasibility.feasible &&
    feasibility.requiredMinutes == null &&
    chosenPoiIds.isNotEmpty &&
    feasibility.blockedPlaces.every(
      (place) => _timeReasons.contains(place.reason),
    ) &&
    chosenPoiIds.every(
      (id) => feasibility.blockedPlaces.any((place) => place.poiId == id),
    );

/// Reads the server's answer: the chosen places only miss time, and by a lot.
/// Other reasons keep their own dialog.
VeryLatePlan? veryLatePlanOf(
  PlanFeasibility? feasibility,
  int availableMinutes, {
  List<int> chosenPoiIds = const [],
}) {
  if (feasibility == null || feasibility.feasible) return null;
  if (noPlaceCanFit(feasibility, chosenPoiIds)) return null;
  if (feasibility.blockedPlaces.any(
    (place) => !_timeReasons.contains(place.reason),
  )) {
    return null;
  }
  final requiredMinutes = feasibility.requiredMinutes;
  final lateMinutes = requiredMinutes == null
      ? null
      : requiredMinutes - availableMinutes;
  if (lateMinutes != null && lateMinutes < veryLateMinutes) return null;
  // More time never makes the places cheaper: a budget problem is reported by
  // creation itself.
  if (lateMinutes == null &&
      feasibility.options.any(
        (option) => option.kind == PlanOptionKind.increaseBudget,
      )) {
    return null;
  }
  final drop = feasibility.options
      .where((option) => option.kind == PlanOptionKind.dropPlaces)
      .firstOrNull;
  return VeryLatePlan(
    lateMinutes: lateMinutes,
    droppedPoiIds: drop?.droppedPoiIds ?? const [],
  );
}
