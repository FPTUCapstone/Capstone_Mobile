import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/pending_explanation.dart';

const _planningTimeZoneOffset = Duration(hours: 7);

DateTime planningWallClockNow([DateTime? now]) {
  final planning = (now ?? DateTime.now()).toUtc().add(_planningTimeZoneOffset);
  return DateTime.utc(
    planning.year,
    planning.month,
    planning.day,
    planning.hour,
    planning.minute,
    planning.second,
    planning.millisecond,
    planning.microsecond,
  );
}

/// Default sightseeing start time in Vietnam wall-clock time (UTC-tagged).
/// Between 05:00 and 16:59, starts 30 minutes from now; from 17:00 onward
/// (or before 05:00), defaults to morning 08:00 (next day if >= 17:00) so
/// evening planners never get an overnight 21:30–05:30 schedule.
DateTime defaultItineraryStartAt([DateTime? now]) {
  final current = planningWallClockNow(now);
  if (current.hour >= 17) {
    final tomorrow = current.add(const Duration(days: 1));
    return DateTime.utc(tomorrow.year, tomorrow.month, tomorrow.day, 8);
  }
  if (current.hour < 5) {
    return DateTime.utc(current.year, current.month, current.day, 8);
  }
  return current.add(const Duration(minutes: 30));
}

String formatPlanningDateTime(DateTime value) {
  final planningWallClock = DateTime.utc(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
    value.second,
    value.millisecond,
    value.microsecond,
  );
  return '${planningWallClock.toIso8601String().replaceFirst('Z', '')}+07:00';
}

/// Shortest trip a Traveler can plan.
const minAvailableMinutes = 60;

/// Longest trip: planning is single-day only, at most 16 hours.
const maxAvailableMinutes = 16 * 60;

/// Smallest "explore around" radius, in kilometres.
const minSearchRadiusKm = 1;

/// Largest "explore around" radius, in kilometres (Da Nang to Hue is about
/// 85 km). Also the reach of place pickers that search around a location.
const maxSearchRadiusKm = 100;

enum TransportMode { walking, motorbike, car, publicTransit }

enum RestPreference { auto, none, frequent }

enum ItineraryItemKind { visit, rest }

/// Maximum length accepted by backend for optional starting location name.
const startLocationNameMaxLength = 200;

/// Trims [value], collapses empty/whitespace to null, and caps at 200 chars.
String? normalizeStartLocationName(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.length <= startLocationNameMaxLength) return trimmed;
  return trimmed.substring(0, startLocationNameMaxLength);
}

/// Read-only boundary leg (Approach: Start -> Stop 1, Return: Last Stop -> End).
final class ItineraryBoundaryLeg extends Equatable {
  const ItineraryBoundaryLeg({
    required this.durationMinutes,
    required this.distanceMeters,
    required this.transportMode,
  });

  final int durationMinutes;
  final int? distanceMeters;
  final TransportMode transportMode;

  @override
  List<Object?> get props => [durationMinutes, distanceMeters, transportMode];
}

final class GeneratedItinerary extends Equatable {
  const GeneratedItinerary({
    required this.schedulingRequestId,
    required this.itineraryId,
    required this.title,
    required this.status,
    required this.totalEstimatedCost,
    required this.totalDurationMinutes,
    required this.items,
    this.explanationPending = false,
    this.initialLeg,
    this.returnLeg,
  });

  final int schedulingRequestId;
  final int itineraryId;
  final String title;
  final String status;
  final double totalEstimatedCost;
  final int totalDurationMinutes;
  final List<GeneratedItineraryItem> items;

  /// UC-10: true when the items carry template sentences and the AI sentences
  /// are written in the background.
  final bool explanationPending;

  /// Approach leg (Start -> Stop 1); null for legacy or non-generated itineraries.
  final ItineraryBoundaryLeg? initialLeg;

  /// Return leg (Last Stop -> End); null for legacy or non-generated itineraries.
  final ItineraryBoundaryLeg? returnLeg;

  /// What the detail page needs to refresh the sentences later; null unless
  /// [explanationPending]. [createdAt] is when this response arrived.
  PendingExplanation? pendingExplanation(DateTime createdAt) {
    if (!explanationPending) return null;
    return PendingExplanation(
      itineraryId: itineraryId,
      createdAt: createdAt,
      template: {
        for (final item in items)
          item.sequenceNo: item.friendlyExplanation?.trim() ?? '',
      },
    );
  }

  @override
  List<Object?> get props => [
    schedulingRequestId,
    itineraryId,
    title,
    status,
    totalEstimatedCost,
    totalDurationMinutes,
    items,
    explanationPending,
    initialLeg,
    returnLeg,
  ];
}

final class GeneratedItineraryItem extends Equatable {
  const GeneratedItineraryItem({
    required this.sequenceNo,
    required this.itemKind,
    required this.plannedArrival,
    required this.plannedDeparture,
    required this.stayDurationMinutes,
    required this.isMandatory,
    this.poiId,
    this.poiName,
    this.travelDurationToNextMinutes,
    this.estimatedCost,
    this.recommendationReason,
    this.friendlyExplanation,
  });

  final int sequenceNo;
  final int? poiId;
  final String? poiName;
  final int? travelDurationToNextMinutes;
  final ItineraryItemKind itemKind;
  final DateTime plannedArrival;
  final DateTime plannedDeparture;
  final int stayDurationMinutes;
  final double? estimatedCost;
  final bool isMandatory;
  final String? recommendationReason;

  /// UC-10: the template sentence at create time; the AI sentence once the
  /// background explanation is saved.
  final String? friendlyExplanation;

  @override
  List<Object?> get props => [
    sequenceNo,
    poiId,
    poiName,
    travelDurationToNextMinutes,
    itemKind,
    plannedArrival,
    plannedDeparture,
    stayDurationMinutes,
    estimatedCost,
    isMandatory,
    recommendationReason,
    friendlyExplanation,
  ];
}

/// Immutable Mobile contract for one UC-10 itinerary-generation attempt.
final class ItineraryGenerationRequest extends Equatable {
  const ItineraryGenerationRequest({
    required this.startAt,
    required this.timeZoneId,
    required this.startLatitude,
    required this.startLongitude,
    required this.explorationLatitude,
    required this.explorationLongitude,
    required this.returnToStart,
    required this.availableMinutes,
    required this.transportMode,
    required this.searchRadiusKm,
    required this.mandatoryPoiIds,
    required this.restPreference,
    this.endPoiId,
    this.budgetVnd,
    this.startLocationName,
    this.lunchBreak = false,
  });

  final String startAt;
  final String timeZoneId;
  final double startLatitude;
  final double startLongitude;
  final double explorationLatitude;
  final double explorationLongitude;
  final int? endPoiId;
  final bool returnToStart;
  final int availableMinutes;
  final TransportMode transportMode;
  final double searchRadiusKm;
  final double? budgetVnd;
  final List<int> mandatoryPoiIds;
  final RestPreference restPreference;
  final String? startLocationName;
  final bool lunchBreak;

  List<int> get normalizedMandatoryPoiIds =>
      List.unmodifiable([...mandatoryPoiIds]..sort());

  String? get normalizedStartLocationName =>
      normalizeStartLocationName(startLocationName);

  Map<String, dynamic> toJson() => {
    'startAt': startAt,
    'timeZoneId': timeZoneId,
    'startLatitude': startLatitude,
    'startLongitude': startLongitude,
    'explorationLatitude': explorationLatitude,
    'explorationLongitude': explorationLongitude,
    'endPoiId': endPoiId,
    'returnToStart': returnToStart,
    'availableMinutes': availableMinutes,
    'transportMode': transportModeApiName(transportMode),
    'searchRadiusKm': searchRadiusKm,
    'budgetVnd': budgetVnd,
    'mandatoryPoiIds': normalizedMandatoryPoiIds,
    'restPreference': _restPreferenceName(restPreference),
    'startLocationName': normalizedStartLocationName,
    'lunchBreak': lunchBreak,
  };

  @override
  List<Object?> get props => [
    startAt,
    timeZoneId,
    startLatitude,
    startLongitude,
    explorationLatitude,
    explorationLongitude,
    endPoiId,
    returnToStart,
    availableMinutes,
    transportMode,
    searchRadiusKm,
    budgetVnd,
    normalizedMandatoryPoiIds,
    restPreference,
    normalizedStartLocationName,
    lunchBreak,
  ];
}

/// Backend name of [value].
String transportModeApiName(TransportMode value) => switch (value) {
  TransportMode.walking => 'Walking',
  TransportMode.motorbike => 'Motorbike',
  TransportMode.car => 'Car',
  TransportMode.publicTransit => 'PublicTransit',
};

String _restPreferenceName(RestPreference value) => switch (value) {
  RestPreference.auto => 'Auto',
  RestPreference.none => 'None',
  RestPreference.frequent => 'Frequent',
};

/// Backend name of [value].
String restPreferenceApiName(RestPreference value) =>
    _restPreferenceName(value);

/// Reads a backend transport name; unknown or missing values are null.
TransportMode? parseTransportMode(Object? value) => switch (value) {
  'Walking' => TransportMode.walking,
  'Motorbike' => TransportMode.motorbike,
  'Car' => TransportMode.car,
  'PublicTransit' => TransportMode.publicTransit,
  _ => null,
};
