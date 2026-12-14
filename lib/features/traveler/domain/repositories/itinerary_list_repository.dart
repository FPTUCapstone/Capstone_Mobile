import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';

abstract interface class ItineraryListRepository {
  /// Lists the itineraries the signed-in Traveler can open, newest trip first.
  ///
  /// With [groupTrips] a multi-day trip is one row (the day to open, see the
  /// trip fields of [ItinerarySummary]); otherwise every day is its own row.
  Future<ItinerarySummaryPage> listMine({
    int page = 1,
    int pageSize = 20,
    bool groupTrips = false,
  });
}
