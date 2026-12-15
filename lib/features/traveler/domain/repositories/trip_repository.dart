import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';

/// UC-10 multi-day trips (`/api/v1/trips`). Every day of a trip is a normal
/// itinerary, so viewing, editing and accepting a day stays on the itinerary
/// contracts.
abstract interface class TripRepository {
  /// Creates a trip of two to four days. Repeating the call with the same
  /// [idempotencyKey] and [request] returns the same trip without planning
  /// again, so a retry after a temporary failure must reuse the key.
  Future<MultiDayTrip> createTrip({
    required CreateTripRequest request,
    required String idempotencyKey,
  });

  Future<MultiDayTrip> getTrip(int tripId);
}
