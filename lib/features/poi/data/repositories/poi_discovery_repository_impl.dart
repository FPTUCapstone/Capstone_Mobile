import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/features/poi/data/datasources/poi_discovery_remote_data_source.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_category_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_city_option.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_discovery_repository.dart';

final class PoiDiscoveryRepositoryImpl implements PoiDiscoveryRepository {
  const PoiDiscoveryRepositoryImpl(this._remoteDataSource);

  final PoiDiscoveryRemoteDataSource _remoteDataSource;

  @override
  Future<PagedPoiResult> discoverPois(
    PoiQuery query, {
    required PoiFeed feed,
  }) async {
    try {
      return (await _remoteDataSource.discoverPois(
        query,
        feed: feed,
      )).toEntity();
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<List<PoiCityOption>> getCities() async {
    try {
      final models = await _remoteDataSource.getCities();
      return models.map((model) => model.toEntity()).toList(growable: false);
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<PoiCityOption?> getNearbyCity({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final model = await _remoteDataSource.getNearbyCity(
        latitude: latitude,
        longitude: longitude,
      );
      return model?.toEntity();
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<List<PoiCategoryOption>> getCategories() async {
    try {
      final models = await _remoteDataSource.getCategories();
      return models.map((model) => model.toEntity()).toList(growable: false);
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<Set<int>> getFavoriteStatuses(List<int> poiIds) async {
    try {
      return await _remoteDataSource.getFavoriteStatuses(poiIds);
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  @override
  Future<void> sendNotInterested(int poiId) async {
    try {
      await _remoteDataSource.sendNotInterested(poiId);
    } on Object catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }
}
