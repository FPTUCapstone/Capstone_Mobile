import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/poi/data/datasources/poi_discovery_remote_data_source.dart';

void main() {
  test(
    '"Không quan tâm" posts an explicit Explore dislike with a fresh event id',
    () async {
      final client = DioClient(
        config: AppConfig(
          environment: Environment.development,
          apiBaseUrl: Uri.parse('https://api.test.invalid'),
        ),
        secureStorage: _SeededSecureStorage(),
      );
      final adapter = _RecordingAdapter();
      client.dio.httpClientAdapter = adapter;
      final dataSource = DioPoiDiscoveryRemoteDataSource(client);

      await dataSource.sendNotInterested(42);
      final firstId = (adapter.requests.single.data as Map)['clientEventId'];
      await dataSource.sendNotInterested(42);

      final request = adapter.requests.first;
      expect(request.path, '/api/v1/recommendation-feedback');
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer seeded-token');
      final body = Map<String, Object?>.from(request.data as Map);
      expect(body['eventType'], 'Dislike');
      expect(body['poiId'], 42);
      expect(body.containsKey('itineraryId'), isTrue);
      expect(body['itineraryId'], isNull);
      expect(body['source'], 'Explore');
      expect(firstId, matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(
        (adapter.requests.last.data as Map)['clientEventId'],
        isNot(firstId),
      );
    },
  );
}

final class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{}',
      201,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _SeededSecureStorage implements SecureStorageService {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<String?> read(String key) async =>
      key == AppConstants.accessTokenKey ? 'seeded-token' : null;

  @override
  Future<void> write(String key, String value) async {}
}
