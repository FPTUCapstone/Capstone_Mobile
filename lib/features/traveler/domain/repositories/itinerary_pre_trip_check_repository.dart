import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';

abstract interface class ItineraryPreTripCheckRepository {
  /// TM-234: risks of the current version from `GET pre-trip-check`. `null`
  /// means nothing to show (any failure included). Never throws.
  Future<ItineraryPreTripCheck?> getPreTripCheck(int itineraryId);
}
