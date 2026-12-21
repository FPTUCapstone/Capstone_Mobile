import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/poi/data/datasources/poi_discovery_remote_data_source.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_discovery_models.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_page_model.dart';
import 'package:trip_mate_mobile/features/poi/data/repositories/poi_discovery_repository_impl.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';

void main() {
  test('maps discovery responses, cities, categories, and favorites', () async {
    final repository = PoiDiscoveryRepositoryImpl(_SuccessfulDataSource());

    final page = await repository.discoverPois(
      const PoiQuery(city: 'Đà Nẵng'),
      feed: PoiFeed.personalized,
    );
    expect(page.hasPreferences, isTrue);
    expect(page.personalizedCount, 1);
    expect(page.items.single.name, 'Cầu Rồng');

    final cities = await repository.getCities();
    expect(cities.single.city, 'Đà Nẵng');

    final nearby = await repository.getNearbyCity(
      latitude: 16.05,
      longitude: 108.22,
    );
    expect(nearby?.city, 'Đà Nẵng');

    final outside = await repository.getNearbyCity(
      latitude: 21.02,
      longitude: 105.85,
    );
    expect(outside, isNull);

    final categories = await repository.getCategories();
    expect(categories.single.name, 'Ẩm thực');

    final favorites = await repository.getFavoriteStatuses([1, 2]);
    expect(favorites, {1});
  });

  test('forwards "Không quan tâm" to the data source', () async {
    final dataSource = _SuccessfulDataSource();
    final repository = PoiDiscoveryRepositoryImpl(dataSource);

    await repository.sendNotInterested(7);

    expect(dataSource.notInterested, [7]);
  });

  test('maps DioException to typed Failure', () async {
    final repository = PoiDiscoveryRepositoryImpl(_FailingDataSource());

    expect(
      () => repository.discoverPois(const PoiQuery(), feed: PoiFeed.favorites),
      throwsA(isA<AuthenticationFailure>()),
    );
    expect(
      () => repository.sendNotInterested(7),
      throwsA(isA<NotFoundFailure>()),
    );
  });
}

class _SuccessfulDataSource implements PoiDiscoveryRemoteDataSource {
  @override
  Future<PoiPageModel> discoverPois(
    PoiQuery query, {
    required PoiFeed feed,
  }) async => PoiPageModel.fromJson({
    'page': 1,
    'pageSize': 20,
    'totalCount': 1,
    'totalPages': 1,
    'hasPreferences': true,
    'personalizedCount': 1,
    'items': [
      {
        'id': 1,
        'name': 'Cầu Rồng',
        'categoryId': 1,
        'categoryName': 'Danh thắng',
        'latitude': 16.061,
        'longitude': 108.226,
        'address': null,
        'indoorOutdoor': 'Outdoor',
        'averageVisitDurationMinutes': 60,
        'hasShelter': false,
        'averageRating': 4.8,
        'reviewCount': 32,
        'thumbnailUrl': null,
        'distanceKm': null,
        'isOpenNow': true,
        'city': 'Đà Nẵng',
        'recommendationReason': 'Phù hợp với sở thích của bạn',
      },
    ],
  });

  @override
  Future<List<PoiCityOptionModel>> getCities() async => const [
    PoiCityOptionModel(
      city: 'Đà Nẵng',
      poiCount: 2454,
      centerLatitude: 16.0544,
      centerLongitude: 108.2022,
    ),
  ];

  @override
  Future<PoiCityOptionModel?> getNearbyCity({
    required double latitude,
    required double longitude,
  }) async {
    if ((latitude - 16.05).abs() < 0.5) {
      return const PoiCityOptionModel(
        city: 'Đà Nẵng',
        poiCount: 2454,
        centerLatitude: 16.0544,
        centerLongitude: 108.2022,
      );
    }
    return null;
  }

  @override
  Future<List<PoiCategoryOptionModel>> getCategories() async => const [
    PoiCategoryOptionModel(id: 2, name: 'Ẩm thực', poiCount: 98),
  ];

  @override
  Future<Set<int>> getFavoriteStatuses(List<int> poiIds) async => {1};

  final List<int> notInterested = [];

  @override
  Future<void> sendNotInterested(int poiId) async => notInterested.add(poiId);
}

class _FailingDataSource implements PoiDiscoveryRemoteDataSource {
  @override
  Future<PoiPageModel> discoverPois(PoiQuery query, {required PoiFeed feed}) {
    final request = RequestOptions(path: '/api/v1/pois/discover');
    throw DioException(
      requestOptions: request,
      response: Response<Object?>(requestOptions: request, statusCode: 401),
      type: DioExceptionType.badResponse,
    );
  }

  @override
  Future<List<PoiCityOptionModel>> getCities() => throw UnimplementedError();

  @override
  Future<PoiCityOptionModel?> getNearbyCity({
    required double latitude,
    required double longitude,
  }) => throw UnimplementedError();

  @override
  Future<List<PoiCategoryOptionModel>> getCategories() =>
      throw UnimplementedError();

  @override
  Future<Set<int>> getFavoriteStatuses(List<int> poiIds) =>
      throw UnimplementedError();

  @override
  Future<void> sendNotInterested(int poiId) {
    final request = RequestOptions(path: '/api/v1/recommendation-feedback');
    throw DioException(
      requestOptions: request,
      response: Response<Object?>(requestOptions: request, statusCode: 404),
      type: DioExceptionType.badResponse,
    );
  }
}
