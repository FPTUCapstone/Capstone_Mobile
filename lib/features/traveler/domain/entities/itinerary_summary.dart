import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';

/// One itinerary in the Traveler's trip list: the current version they own or
/// share through a travel group.
final class ItinerarySummary extends Equatable {
  const ItinerarySummary({
    required this.itineraryId,
    required this.title,
    required this.version,
    required this.status,
    required this.validFrom,
    required this.validTo,
    required this.canManage,
    required this.stopCount,
    required this.openNavigationSessionId,
    this.transportMode,
    this.schedulingRequestId,
    this.previewStopNames = const [],
    this.tripId,
    this.dayNo,
    this.dayCount,
    this.totalEstimatedCost,
    this.lateMinutes,
  });

  final int itineraryId;
  final int? schedulingRequestId;
  final String? title;
  final int version;
  final String status;
  final DateTime? validFrom;
  final DateTime? validTo;
  final bool canManage;
  final int stopCount;

  /// The Traveler's unfinished navigation session on this trip, if any.
  final int? openNavigationSessionId;

  /// Primary transport mode for the trip, when sent by the backend.
  final TransportMode? transportMode;

  /// Up to the first few visit stop names for scannable titles and route previews.
  final List<String> previewStopNames;

  /// UC-10 multi-day: the trip this row belongs to, the day shown, and the
  /// number of days of the trip. Null for a single-day itinerary.
  final int? tripId;
  final int? dayNo;
  final int? dayCount;

  /// Cost per person; the whole trip on a grouped row. Null on an older API.
  final double? totalEstimatedCost;

  /// Minutes past the end time the Traveler asked for; the latest day on a
  /// grouped row.
  final int? lateMinutes;

  /// Part of a multi-day trip.
  bool get isTripDay => tripId != null && dayNo != null && dayCount != null;
  bool get isTripInProgress => openNavigationSessionId != null;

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
    stopCount,
    openNavigationSessionId,
    transportMode,
    previewStopNames,
    tripId,
    dayNo,
    dayCount,
    totalEstimatedCost,
    lateMinutes,
  ];
}

final class ItinerarySummaryPage extends Equatable {
  const ItinerarySummaryPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.totalCount,
  });

  final List<ItinerarySummary> items;
  final int page;
  final int pageSize;
  final int totalCount;

  @override
  List<Object> get props => [items, page, pageSize, totalCount];
}
