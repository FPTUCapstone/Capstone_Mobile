import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';

/// The signed-in traveler's favorite mark on a place. Every call needs a
/// traveler session; failures are thrown as `Failure` subclasses.
abstract interface class PoiFavoriteRepository {
  Future<bool> isFavorite(int poiId);

  /// Turns the mark on or off and returns the saved state.
  Future<bool> setFavorite(int poiId, {required bool isFavorite});

  /// The traveler's favorite places, newest first.
  Future<PagedPoiResult> listFavorites({
    required int page,
    required int pageSize,
  });
}
