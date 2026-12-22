import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';

abstract interface class PointOfInterestRepository {
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,

    /// Leaves `Food & Drink` places out (must-see places cannot be restaurants).
    bool excludeFoodAndDrink = false,

    /// Omits accommodation from exploration and sightseeing choices.
    bool excludeAccommodation = false,

    /// Limits results to the signed-in traveler's favorited places.
    bool favoritesOnly = false,

    /// The trip day: opening hours returned are that day's, not today's
    /// (DN-01). Null keeps today (Vietnam time).
    DateTime? visitDate,
  });
}
