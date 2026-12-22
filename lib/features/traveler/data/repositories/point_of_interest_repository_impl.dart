import 'package:trip_mate_mobile/core/error/error_mapper.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/traveler/data/models/selectable_poi_search_result_model.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';

final class PointOfInterestRepositoryImpl implements PointOfInterestRepository {
  const PointOfInterestRepositoryImpl({required DioClient dioClient})
    : _dioClient = dioClient;

  static const _path = '/api/v1/points-of-interest/search';
  final DioClient _dioClient;

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    if (page < 1 || pageSize < 1) {
      throw const FormatException('POI search page values must be positive.');
    }
    final hasCoordinates = latitude != null && longitude != null;
    if ((latitude != null) != (longitude != null)) {
      throw const FormatException(
        'Location searches require both latitude and longitude.',
      );
    }
    if (radiusKm != null && !hasCoordinates) {
      throw const FormatException(
        'Location searches with radiusKm require both latitude and longitude.',
      );
    }

    try {
      final response = await _dioClient.dio.get<Map<String, dynamic>>(
        _path,
        queryParameters: {
          'page': page,
          'pageSize': pageSize,
          if (hasCoordinates) ...{'latitude': latitude, 'longitude': longitude},
          'radiusKm': ?radiusKm,
          if (query != null && query.trim().isNotEmpty) 'query': query.trim(),
          if (excludeFoodAndDrink) 'excludeFoodAndDrink': true,
          if (excludeAccommodation) 'excludeAccommodation': true,
          if (favoritesOnly) 'favoritesOnly': true,
          if (visitDate != null) 'visitDate': _isoDate(visitDate),
        },
      );
      final data = response.data;
      if (data == null) {
        throw const FormatException('Empty selectable POI search response.');
      }
      final result = SelectablePoiSearchResultModel.fromJson(data);
      return SelectablePoiSearchResult(
        items: result.items,
        totalCount: result.totalCount,
        hiddenFavoriteCount: result.hiddenFavoriteCount,
      );
    } catch (error) {
      throw ErrorMapper.toFailure(error);
    }
  }

  static String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
