import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/point_of_interest_repository_impl.dart';

void main() {
  late DioClient dioClient;
  late PointOfInterestRepositoryImpl repository;

  _RecordingAdapter respond(Object body, {int statusCode = 200}) {
    final adapter = _RecordingAdapter(
      body: jsonEncode(body),
      statusCode: statusCode,
    );
    dioClient.dio.httpClientAdapter = adapter;
    return adapter;
  }

  setUp(() {
    dioClient = DioClient(
      config: AppConfig(
        environment: Environment.production,
        apiBaseUrl: Uri.parse('https://api.test.invalid'),
      ),
      secureStorage: const _SignedInStorage(),
    );
    repository = PointOfInterestRepositoryImpl(dioClient: dioClient);
  });

  test(
    'favoritesOnly allows location without radius and reads hiddenFavoriteCount',
    () async {
      final adapter = respond({
        'items': [
          {
            'id': 12,
            'name': 'Cầu Rồng',
            'address': 'Đà Nẵng',
            'latitude': 16.061,
            'longitude': 108.227,
            'averageVisitDurationMinutes': 45,
            'estimatedVisitCost': 0,
            'openingHoursKnown': true,
            'hasShelter': false,
            'categoryName': 'Culture',
          },
        ],
        'page': 1,
        'pageSize': 20,
        'totalCount': 1,
        'hiddenFavoriteCount': 1,
      });

      final result = await repository.search(
        latitude: 16.06,
        longitude: 108.22,
        pageSize: 20,
        excludeAccommodation: true,
        favoritesOnly: true,
      );

      final uri = adapter.lastOptions!.uri;
      expect(uri.path, '/api/v1/points-of-interest/search');
      expect(uri.queryParameters['favoritesOnly'], 'true');
      expect(uri.queryParameters['latitude'], '16.06');
      expect(uri.queryParameters['longitude'], '108.22');
      expect(uri.queryParameters.containsKey('radiusKm'), isFalse);
      expect(uri.queryParameters['excludeAccommodation'], 'true');
      expect(result.items.single.id, 12);
      expect(result.hiddenFavoriteCount, 1);
    },
  );

  test('sends the trip day so the hours are that day\'s (DN-01)', () async {
    final adapter = respond({
      'items': [],
      'page': 1,
      'pageSize': 50,
      'totalCount': 0,
    });

    await repository.search(
      query: 'bảo tàng',
      visitDate: DateTime(2026, 12, 28, 8),
    );
    expect(adapter.lastOptions!.uri.queryParameters['visitDate'], '2026-12-28');

    await repository.search(query: 'bảo tàng');
    expect(
      adapter.lastOptions!.uri.queryParameters.containsKey('visitDate'),
      isFalse,
    );
  });

  test(
    'standard search allows location without radiusKm and rejects radiusKm without coordinates',
    () async {
      final adapter = respond({
        'items': [],
        'page': 1,
        'pageSize': 50,
        'totalCount': 0,
      });

      await repository.search(latitude: 16.06, longitude: 108.22);

      final uri = adapter.lastOptions!.uri;
      expect(uri.queryParameters['latitude'], '16.06');
      expect(uri.queryParameters['longitude'], '108.22');
      expect(uri.queryParameters.containsKey('radiusKm'), isFalse);

      await expectLater(repository.search(radiusKm: 10), throwsFormatException);
    },
  );
}

final class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({required this.body, required this.statusCode});

  final String body;
  final int statusCode;
  RequestOptions? lastOptions;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: const {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _SignedInStorage implements SecureStorageService {
  const _SignedInStorage();

  @override
  Future<void> deleteAll() async {}

  @override
  Future<String?> read(String key) async =>
      key == AppConstants.accessTokenKey ? 'token-123' : null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}
