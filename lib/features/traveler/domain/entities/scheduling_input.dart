import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';

/// A point of the planning form. [name] and [poiId] are null when unknown.
final class SchedulingInputLocation extends Equatable {
  const SchedulingInputLocation({
    required this.latitude,
    required this.longitude,
    this.name,
    this.poiId,
  });

  final double latitude;
  final double longitude;
  final String? name;
  final int? poiId;

  @override
  List<Object?> get props => [latitude, longitude, name, poiId];
}

/// What the Traveler entered for one plan, as the server keeps it, so that
/// "Tùy chỉnh lại" starts from that trip (QA 2026-12-19, F07).
final class SchedulingInput extends Equatable {
  const SchedulingInput({
    required this.startAtUtc,
    required this.availableMinutes,
    required this.start,
    required this.exploration,
    required this.returnToStart,
    required this.transportMode,
    required this.searchRadiusKm,
    required this.restPreference,
    required this.lunchBreak,
    required this.mandatoryPois,
    required this.unavailablePlaceCount,
    this.endPoi,
    this.budgetVnd,
    this.tripTitle,
    this.tripDays = const [],
    this.lodging,
  });

  final DateTime startAtUtc;
  final int availableMinutes;
  final SchedulingInputLocation start;
  final SchedulingInputLocation exploration;
  final SchedulingInputLocation? endPoi;
  final bool returnToStart;
  final TransportMode transportMode;
  final double searchRadiusKm;
  final double? budgetVnd;
  final RestPreference restPreference;
  final bool lunchBreak;
  final List<SelectablePoi> mandatoryPois;

  /// Chosen places that can no longer be planned.
  final int unavailablePlaceCount;

  final String? tripTitle;

  /// Empty for a single-day plan.
  final List<TripDayHours> tripDays;
  final SchedulingInputLocation? lodging;

  @override
  List<Object?> get props => [
    startAtUtc,
    availableMinutes,
    start,
    exploration,
    endPoi,
    returnToStart,
    transportMode,
    searchRadiusKm,
    budgetVnd,
    restPreference,
    lunchBreak,
    mandatoryPois,
    unavailablePlaceCount,
    tripTitle,
    tripDays,
    lodging,
  ];
}
