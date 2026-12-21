import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_discovery_models.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_page_model.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:uuid/uuid.dart';

abstract interface class PoiDiscoveryRemoteDataSource {
  Future<PoiPageModel> discoverPois(PoiQuery query, {required PoiFeed feed});

  Future<List<PoiCityOptionModel>> getCities();

  Future<PoiCityOptionModel?> getNearbyCity({
    required double latitude,
    required double longitude,
  });

  Future<List<PoiCategoryOptionModel>> getCategories();

  Future<Set<int>> getFavoriteStatuses(List<int> poiIds);

  Future<void> sendNotInterested(int poiId);
}

final class DioPoiDiscoveryRemoteDataSource
    implements PoiDiscoveryRemoteDataSource {
  DioPoiDiscoveryRemoteDataSource(DioClient client) : _dio = client.dio;

  final Dio _dio;

  @override
  Future<PoiPageModel> discoverPois(
    PoiQuery query, {
    required PoiFeed feed,
  }) async {
    final parameters = <String, Object>{
      ...query.toQueryParameters(),
      'feed': feed.apiValue,
    };
    final response = await _dio.get<Object?>(
      '/api/v1/pois/discover',
      queryParameters: parameters,
    );
    return PoiPageModel.fromJson(_jsonObject(response.data));
  }

  @override
  Future<List<PoiCityOptionModel>> getCities() async {
    final response = await _dio.get<Object?>(
      '/api/v1/pois/cities',
      options: Options(extra: const {'skipAuth': true}),
    );
    return _jsonList(
      response.data,
    ).map(PoiCityOptionModel.fromJson).toList(growable: false);
  }

  @override
  Future<PoiCityOptionModel?> getNearbyCity({
    required double latitude,
    required double longitude,
  }) async {
    final response = await _dio.get<Object?>(
      '/api/v1/pois/cities/nearby',
      queryParameters: {
        'latitude': latitude.toStringAsFixed(4),
        'longitude': longitude.toStringAsFixed(4),
      },
      options: Options(extra: const {'skipAuth': true}),
    );
    final data = response.data;
    if (data == null) return null;
    if (data is Map) {
      return PoiCityOptionModel.fromJson(Map<String, Object?>.from(data));
    }
    return null;
  }

  @override
  Future<List<PoiCategoryOptionModel>> getCategories() async {
    final response = await _dio.get<Object?>(
      '/api/v1/pois/categories',
      options: Options(extra: const {'skipAuth': true}),
    );
    return _jsonList(
      response.data,
    ).map(PoiCategoryOptionModel.fromJson).toList(growable: false);
  }

  @override
  Future<Set<int>> getFavoriteStatuses(List<int> poiIds) async {
    final uniqueIds = poiIds.where((id) => id > 0).toSet().toList();
    if (uniqueIds.isEmpty) return <int>{};
    final uri = Uri(
      path: '/api/v1/pois/favorites/status',
      queryParameters: {'ids': uniqueIds.map((id) => '$id').toList()},
    );
    final response = await _dio.get<Object?>(uri.toString());
    final data = response.data;
    if (data is! List<Object?>) {
      throw const FormatException(
        'The favorite status response must be a JSON list.',
      );
    }
    return {
      for (final item in data)
        if (item is num) item.toInt(),
    };
  }

  @override
  Future<void> sendNotInterested(int poiId) async {
    // A fresh event id per tap: the backend treats a repeated id as a replay.
    await _dio.post<Object?>(
      '/api/v1/recommendation-feedback',
      data: {
        'clientEventId': const Uuid().v4(),
        'eventType': 'Dislike',
        'poiId': poiId,
        'itineraryId': null,
        'source': 'Explore',
      },
    );
  }

  Map<String, Object?> _jsonObject(Object? data) {
    if (data is Map<String, Object?>) return data;
    if (data is Map) return Map<String, Object?>.from(data);
    throw const FormatException('The API response must be a JSON object.');
  }

  List<Map<String, Object?>> _jsonList(Object? data) {
    if (data is! List<Object?>) {
      throw const FormatException('The API response must be a JSON list.');
    }
    return data
        .whereType<Map<Object?, Object?>>()
        .map(Map<String, Object?>.from)
        .toList(growable: false);
  }
}
