import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_discovery_repository.dart';

final class DiscoverPoisUseCase {
  const DiscoverPoisUseCase(this._repository);

  final PoiDiscoveryRepository _repository;

  Future<PagedPoiResult> call(PoiQuery query, {required PoiFeed feed}) =>
      _repository.discoverPois(query, feed: feed);
}

final class GetPoiCitiesUseCase {
  const GetPoiCitiesUseCase(this._repository);

  final PoiDiscoveryRepository _repository;

  Future<List<PoiCityOption>> call() => _repository.getCities();
}

final class GetNearbyPoiCityUseCase {
  const GetNearbyPoiCityUseCase(this._repository);

  final PoiDiscoveryRepository _repository;

  Future<PoiCityOption?> call({
    required double latitude,
    required double longitude,
  }) => _repository.getNearbyCity(latitude: latitude, longitude: longitude);
}

final class GetPoiCategoriesUseCase {
  const GetPoiCategoriesUseCase(this._repository);

  final PoiDiscoveryRepository _repository;

  Future<List<PoiCategoryOption>> call() => _repository.getCategories();
}

final class GetPoiFavoriteStatusesUseCase {
  const GetPoiFavoriteStatusesUseCase(this._repository);

  final PoiDiscoveryRepository _repository;

  Future<Set<int>> call(List<int> poiIds) =>
      _repository.getFavoriteStatuses(poiIds);
}

final class SendPoiNotInterestedUseCase {
  const SendPoiNotInterestedUseCase(this._repository);

  final PoiDiscoveryRepository _repository;

  Future<void> call(int poiId) => _repository.sendNotInterested(poiId);
}
