import 'package:equatable/equatable.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/pending_explanation.dart';

/// Optional route `extra` handed to `/traveler/itineraries/:itineraryId`.
///
/// Backwards-compatible with callers that pass a bare [PendingExplanation] or
/// [MultiDayTrip].
final class ItineraryDetailRouteExtra extends Equatable {
  const ItineraryDetailRouteExtra({this.pendingExplanation, this.initialTrip});

  final PendingExplanation? pendingExplanation;

  /// Only used for the initial render; the page always fetches a fresh trip
  /// before enabling whole-trip actions.
  final MultiDayTrip? initialTrip;

  static PendingExplanation? pendingExplanationFrom(
    Object? extra,
    int itineraryId,
  ) => switch (extra) {
    final PendingExplanation pending => PendingExplanation.forRoute(
      pending,
      itineraryId,
    ),
    final ItineraryDetailRouteExtra wrapper => PendingExplanation.forRoute(
      wrapper.pendingExplanation,
      itineraryId,
    ),
    _ => null,
  };

  static MultiDayTrip? initialTripFrom(Object? extra, int itineraryId) {
    final trip = switch (extra) {
      final MultiDayTrip direct => direct,
      final ItineraryDetailRouteExtra wrapper => wrapper.initialTrip,
      _ => null,
    };
    if (trip == null || trip.dayOf(itineraryId) == null) return null;
    return trip;
  }

  @override
  List<Object?> get props => [pendingExplanation, initialTrip];
}
