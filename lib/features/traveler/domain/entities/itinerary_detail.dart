import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

typedef ItineraryBookedService = ({
  int id,
  String serviceName,
  DateTime startsAt,
  int quantity,
  String status,
});

final class ItineraryDetail extends Equatable {
  const ItineraryDetail({
    required this.itineraryId,
    required this.schedulingRequestId,
    required this.title,
    required this.version,
    required this.status,
    required this.validFrom,
    required this.validTo,
    required this.canManage,
    required this.totalEstimatedCost,
    required this.totalDurationMinutes,
    required this.items,
    this.bookedServices = const [],
    this.isNavigationInProgress = false,
    this.transportMode,
    this.startLocation,
    this.endLocation,
    this.budgetVnd,
    this.provenance,
    this.initialLeg,
    this.returnLeg,
    this.overflow,
    this.tripId,
    this.dayNo,
    this.dayCount,
  });

  final int itineraryId;
  final int schedulingRequestId;
  final String? title;
  final int version;
  final String status;
  final DateTime? validFrom;
  final DateTime? validTo;
  final bool canManage;
  final double totalEstimatedCost;
  final int totalDurationMinutes;
  final List<ItineraryDetailItem> items;
  final List<ItineraryBookedService> bookedServices;

  /// Someone is navigating this trip on the app: it cannot be regenerated or
  /// adjusted until that navigation ends.
  final bool isNavigationInProgress;

  /// The trip's default transport; a leg may use another one. Null from older
  /// backends.
  final TransportMode? transportMode;
  final ItineraryLocation? startLocation;
  final ItineraryLocation? endLocation;

  /// The budget of the scheduling request; null when none was set.
  final double? budgetVnd;

  /// How the backend produced the schedule; null for itineraries saved before
  /// it was recorded and for older backends.
  final ScheduleProvenance? provenance;

  /// Approach leg (Start -> Stop 1); null for legacy/manual/booked-tour trips.
  final ItineraryBoundaryLeg? initialLeg;

  /// Return leg (Last Stop -> End); null for legacy/manual/booked-tour trips.
  final ItineraryBoundaryLeg? returnLeg;

  /// UC-10 draft overflow summary; null on older backends or non-request trips.
  final ItineraryOverflow? overflow;

  /// UC-10 multi-day: the trip this day belongs to, its number and the number
  /// of days of the trip. Null for a single-day itinerary.
  final int? tripId;
  final int? dayNo;
  final int? dayCount;

  /// This itinerary is one day of a multi-day trip.
  bool get isTripDay => tripId != null;

  /// Statuses where the itinerary has run its course and can no longer be
  /// adjusted (TM-58 P1-TM58-1): matches the Backend's `Itinerary.CompletedStatus`
  /// / `Itinerary.CancelledStatus` and the `AdjustItineraryItemsCommandHandler`
  /// check for the same reason.
  static const _finishedStatuses = {'Completed', 'Cancelled'};

  /// The itinerary has finished or been cancelled and can no longer accept
  /// stop changes, even when nobody is currently navigating it.
  bool get isFinished => _finishedStatuses.contains(status);

  /// The owner may change the plan only while nobody is navigating it and the
  /// itinerary has not already finished or been cancelled.
  bool get canEdit => canManage && !isNavigationInProgress && !isFinished;

  /// The same itinerary with other [items] (UC-10: AI sentences arriving).
  ItineraryDetail withItems(List<ItineraryDetailItem> items) => ItineraryDetail(
    itineraryId: itineraryId,
    schedulingRequestId: schedulingRequestId,
    title: title,
    version: version,
    status: status,
    validFrom: validFrom,
    validTo: validTo,
    canManage: canManage,
    totalEstimatedCost: totalEstimatedCost,
    totalDurationMinutes: totalDurationMinutes,
    items: items,
    bookedServices: bookedServices,
    isNavigationInProgress: isNavigationInProgress,
    transportMode: transportMode,
    startLocation: startLocation,
    endLocation: endLocation,
    budgetVnd: budgetVnd,
    provenance: provenance,
    initialLeg: initialLeg,
    returnLeg: returnLeg,
    overflow: overflow,
    tripId: tripId,
    dayNo: dayNo,
    dayCount: dayCount,
  );

  List<ItineraryDetailItem> get visitItems => items
      .where(
        (item) =>
            item.itemKind == ItineraryItemKind.visit && item.poiId != null,
      )
      .toList(growable: false);

  @override
  List<Object?> get props => [
    itineraryId,
    schedulingRequestId,
    title,
    version,
    status,
    validFrom,
    validTo,
    canManage,
    totalEstimatedCost,
    totalDurationMinutes,
    items,
    bookedServices,
    isNavigationInProgress,
    transportMode,
    startLocation,
    endLocation,
    budgetVnd,
    provenance,
    initialLeg,
    returnLeg,
    overflow,
    tripId,
    dayNo,
    dayCount,
  ];
}

final class ItineraryOverflow extends Equatable {
  const ItineraryOverflow({
    required this.windowEndUtc,
    required this.plannedReturnUtc,
    required this.lateMinutes,
    required this.unplacedPoiIds,
  });

  final DateTime windowEndUtc;
  final DateTime? plannedReturnUtc;
  final int lateMinutes;
  final List<int> unplacedPoiIds;

  @override
  List<Object?> get props => [
    windowEndUtc,
    plannedReturnUtc,
    lateMinutes,
    unplacedPoiIds,
  ];
}

/// How the backend produced a schedule (ADR-002). [solverKind] is `Csp`,
/// `CspFallback`, `Heuristic` or `MiniRouting`, and null for the traveler's own
/// order (`solverOutcome == 'manual_order'`).
final class ScheduleProvenance extends Equatable {
  const ScheduleProvenance({
    required this.solverOutcome,
    this.solverKind,
    this.objectiveMode,
    this.searchCompleted,
    this.timeOfDayRefined = false,
  });

  final String solverOutcome;
  final String? solverKind;
  final String? objectiveMode;

  /// True when the CSP explored every option; null when the CSP did not run.
  final bool? searchCompleted;

  /// True when the order was changed for the time of day after the solver.
  final bool timeOfDayRefined;

  /// The CSP did not finish in time and the fast heuristic produced the plan
  /// (SRS MSG35).
  bool get isHeuristicFallback => solverKind == 'CspFallback';

  @override
  List<Object?> get props => [
    solverOutcome,
    solverKind,
    objectiveMode,
    searchCompleted,
    timeOfDayRefined,
  ];
}

/// Where the trip starts or ends. [address] is null for a raw coordinate.
final class ItineraryLocation extends Equatable {
  const ItineraryLocation({
    required this.latitude,
    required this.longitude,
    this.address,
    this.name,
  });

  final double latitude;
  final double longitude;
  final String? address;
  final String? name;

  @override
  List<Object?> get props => [latitude, longitude, address, name];
}

final class ItineraryDetailItem extends Equatable {
  const ItineraryDetailItem({
    required this.itemId,
    required this.sequenceNo,
    required this.poiId,
    required this.poiName,
    required this.category,
    required this.itemKind,
    required this.plannedArrival,
    required this.plannedDeparture,
    required this.travelDurationFromPreviousMinutes,
    required this.stayDurationMinutes,
    required this.estimatedCost,
    required this.isMandatory,
    required this.recommendationReason,
    required this.isUnavailable,
    this.friendlyExplanation,
    this.travelDistanceFromPreviousMeters,
    this.transportModeFromPrevious,
    this.costKind,
    this.address,
    this.latitude,
    this.longitude,
    this.isStayCustom = false,
    this.addedByFill = false,
    this.thumbnailUrl,
  });

  final int itemId;
  final int sequenceNo;
  final int? poiId;
  final String? poiName;
  final String? category;
  final ItineraryItemKind itemKind;
  final DateTime plannedArrival;
  final DateTime plannedDeparture;
  final int? travelDurationFromPreviousMinutes;
  final int stayDurationMinutes;
  final double? estimatedCost;
  final bool isMandatory;
  final String? recommendationReason;
  final bool isUnavailable;

  /// UC-10: the template sentence until the background explanation is saved,
  /// then the AI sentence. Null on itineraries planned before it existed.
  final String? friendlyExplanation;

  /// Road distance of the leg that reaches this stop; null for older plans.
  final int? travelDistanceFromPreviousMeters;

  /// Transport used to reach this stop; null means the trip default.
  final TransportMode? transportModeFromPrevious;
  final CostKind? costKind;
  final String? address;
  final double? latitude;
  final double? longitude;
  final bool isStayCustom;
  final bool addedByFill;
  final String? thumbnailUrl;

  bool get isFood => costKind == CostKind.averageSpend;

  /// The same stop with another AI sentence (UC-10).
  ItineraryDetailItem withFriendlyExplanation(String? sentence) =>
      ItineraryDetailItem(
        itemId: itemId,
        sequenceNo: sequenceNo,
        poiId: poiId,
        poiName: poiName,
        category: category,
        itemKind: itemKind,
        plannedArrival: plannedArrival,
        plannedDeparture: plannedDeparture,
        travelDurationFromPreviousMinutes: travelDurationFromPreviousMinutes,
        stayDurationMinutes: stayDurationMinutes,
        estimatedCost: estimatedCost,
        isMandatory: isMandatory,
        recommendationReason: recommendationReason,
        isUnavailable: isUnavailable,
        friendlyExplanation: sentence,
        travelDistanceFromPreviousMeters: travelDistanceFromPreviousMeters,
        transportModeFromPrevious: transportModeFromPrevious,
        costKind: costKind,
        address: address,
        latitude: latitude,
        longitude: longitude,
        isStayCustom: isStayCustom,
        addedByFill: addedByFill,
        thumbnailUrl: thumbnailUrl,
      );

  @override
  List<Object?> get props => [
    itemId,
    sequenceNo,
    poiId,
    poiName,
    category,
    itemKind,
    plannedArrival,
    plannedDeparture,
    travelDurationFromPreviousMinutes,
    stayDurationMinutes,
    estimatedCost,
    isMandatory,
    recommendationReason,
    isUnavailable,
    friendlyExplanation,
    travelDistanceFromPreviousMeters,
    transportModeFromPrevious,
    costKind,
    address,
    latitude,
    longitude,
    isStayCustom,
    addedByFill,
    thumbnailUrl,
  ];
}
