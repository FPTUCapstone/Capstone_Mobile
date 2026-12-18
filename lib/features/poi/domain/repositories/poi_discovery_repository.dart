import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';

abstract interface class PoiDiscoveryRepository {
  Future<PagedPoiResult> discoverPois(PoiQuery query, {required PoiFeed feed});

  Future<List<PoiCityOption>> getCities();

  Future<PoiCityOption?> getNearbyCity({
    required double latitude,
    required double longitude,
  });

  Future<List<PoiCategoryOption>> getCategories();

  Future<Set<int>> getFavoriteStatuses(List<int> poiIds);
}
