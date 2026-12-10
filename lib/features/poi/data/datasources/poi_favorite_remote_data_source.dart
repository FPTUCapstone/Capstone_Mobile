import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_page_model.dart';

abstract interface class PoiFavoriteRemoteDataSource {
  Future<bool> isFavorite(int poiId);
  Future<bool> setFavorite(int poiId, {required bool isFavorite});
  Future<PoiPageModel> listFavorites({
    required int page,
    required int pageSize,
  });
}

/// Unlike the public POI reads, these calls keep the traveler's bearer token
/// (no `skipAuth`).
final class DioPoiFavoriteRemoteDataSource
    implements PoiFavoriteRemoteDataSource {
  DioPoiFavoriteRemoteDataSource(DioClient client) : _dio = client.dio;

  final Dio _dio;

  static String _path(int poiId) => '/api/v1/pois/$poiId/favorite';

  @override
  Future<bool> isFavorite(int poiId) async =>
      _read(await _dio.get<Object?>(_path(poiId)));

  @override
  Future<bool> setFavorite(int poiId, {required bool isFavorite}) async =>
      _read(
        isFavorite
            ? await _dio.put<Object?>(_path(poiId))
            : await _dio.delete<Object?>(_path(poiId)),
      );

  /// The favorite items carry the Explore card fields, so they parse as one.
  @override
  Future<PoiPageModel> listFavorites({
    required int page,
    required int pageSize,
  }) async {
    final response = await _dio.get<Object?>(
      '/api/v1/pois/favorites',
      queryParameters: {'page': page, 'pageSize': pageSize},
    );
    final data = response.data;
    if (data is! Map) {
      throw const FormatException('The favorites response must be an object.');
    }
    return PoiPageModel.fromJson(Map<String, Object?>.from(data));
  }

  bool _read(Response<Object?> response) {
    final data = response.data;
    if (data is Map && data['isFavorite'] is bool) {
      return data['isFavorite'] as bool;
    }
    throw const FormatException('The favorite response must say isFavorite.');
  }
}
