import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/cost_kind.dart';

/// `Food`: restaurants to add after a stop. `Replace`: places of the same
/// category to swap in for a stop. `Fill`: opt-in corridor places to fill
/// spare time on a Draft itinerary.
enum SuggestionKind { food, replace, fill }

final class ItinerarySuggestions extends Equatable {
  const ItinerarySuggestions({
    required this.itineraryId,
    required this.kind,
    required this.searchRadiusKm,
    required this.items,
    this.spareMinutes,
    this.travelPace,
    this.paceStopCount,
    this.paceStopLimit,
  });

  final int itineraryId;
  final SuggestionKind kind;
  final double searchRadiusKm;
  final List<ItinerarySuggestion> items;
  final int? spareMinutes;

  /// `Fill` only: the traveler's pace (`Relaxed` / `Moderate` / `Fast`), the
  /// sightseeing places already planned (food stops excluded) and how many
  /// the pace allows per day.
  final String? travelPace;
  final int? paceStopCount;
  final int? paceStopLimit;

  @override
  List<Object?> get props => [
    itineraryId,
    kind,
    searchRadiusKm,
    items,
    spareMinutes,
    travelPace,
    paceStopCount,
    paceStopLimit,
  ];
}

/// A place the traveler could add or swap in, already checked (not saved)
/// against the itinerary's time window, budget and opening hours.
final class ItinerarySuggestion extends Equatable {
  const ItinerarySuggestion({
    required this.poiId,
    required this.name,
    this.category,
    this.thumbnailUrl,
    this.address,
    this.costKind,
    this.estimatedCost,
    this.distanceFromPreviousMeters,
    this.detourMinutes,
    this.isStraightLine = false,
    this.estimatedArrival,
    this.openAtArrival,
    this.closesAt,
    this.fitsItinerary,
    this.unfitReason,
    this.unfitPoiId,
    this.overflowMinutes,
    this.overflowVnd,
    this.tripadvisor,
    this.insertIndex,
    this.stayDurationMinutes,
  });

  final int poiId;
  final String name;
  final String? category;
  final String? thumbnailUrl;
  final String? address;
  final CostKind? costKind;
  final double? estimatedCost;
  final int? distanceFromPreviousMeters;

  /// How much longer the whole trip becomes (negative when shorter).
  final int? detourMinutes;

  /// Distance is straight-line because routing was unavailable.
  final bool isStraightLine;
  final DateTime? estimatedArrival;
  final bool? openAtArrival;

  /// "HH:mm" local closing time.
  final String? closesAt;

  /// Null when routing was down and the fit is unknown.
  final bool? fitsItinerary;
  final String? unfitReason;

  /// The stop that breaks: this place, or a later stop it pushes past closing.
  final int? unfitPoiId;
  final int? overflowMinutes;
  final double? overflowVnd;
  final TripadvisorRating? tripadvisor;
  final int? insertIndex;
  final int? stayDurationMinutes;

  /// Whether this place fits only by extending the itinerary end time by a
  /// known positive number of minutes (ADR 0001).
  bool get isOvertimeExtension =>
      unfitReason == 'ExceedsEndTime' &&
      overflowMinutes != null &&
      overflowMinutes! > 0;

  /// Places that do not fit or are closed on arrival are shown but cannot be
  /// chosen; an unknown fit can (the save re-checks it). Places that exceed
  /// end time remain selectable only when backend reported a known positive
  /// [overflowMinutes] so the traveler can confirm the exact extension.
  bool get isSelectable {
    if (openAtArrival == false) return false;
    if (unfitReason == 'ClosedAtArrival' ||
        unfitReason == 'Inactive' ||
        unfitReason == 'NoOpeningHours') {
      return false;
    }
    if (unfitReason == 'ExceedsEndTime') {
      return overflowMinutes != null && overflowMinutes! > 0;
    }
    return fitsItinerary != false;
  }

  @override
  List<Object?> get props => [
    poiId,
    name,
    category,
    thumbnailUrl,
    address,
    costKind,
    estimatedCost,
    distanceFromPreviousMeters,
    detourMinutes,
    isStraightLine,
    estimatedArrival,
    openAtArrival,
    closesAt,
    fitsItinerary,
    unfitReason,
    unfitPoiId,
    overflowMinutes,
    overflowVnd,
    tripadvisor,
    insertIndex,
    stayDurationMinutes,
  ];
}

/// Aggregate Tripadvisor rating, shown as plain text (the rating image is not
/// rendered).
final class TripadvisorRating extends Equatable {
  const TripadvisorRating({
    required this.locationId,
    required this.reviewCount,
    this.rating,
    this.ratingImageUrl,
    this.url,
    this.hasRecentReviews,
  });

  final int locationId;
  final double? rating;
  final int reviewCount;
  final String? ratingImageUrl;
  final String? url;

  /// Tripadvisor serves only recent reviews, so a rated place can have none
  /// to read. `false`: none; `true`: some; null: not checked.
  final bool? hasRecentReviews;

  @override
  List<Object?> get props => [
    locationId,
    rating,
    reviewCount,
    ratingImageUrl,
    url,
    hasRecentReviews,
  ];
}
