import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/traveler/data/repositories/itinerary_repository_impl.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/trip_repository.dart';

import '../models/multi_day_trip_model_test.dart';

CreateTripRequest _request() => CreateTripRequest(
  startDate: DateTime(2026, 12, 21),
  days: const [TripDayHours.standard, TripDayHours.standard],
  timeZoneId: 'Asia/Ho_Chi_Minh',
  startLatitude: 16.05,
  startLongitude: 108.2,
  explorationLatitude: 16.04,
  explorationLongitude: 108.21,
  searchRadiusKm: 10,
  transportMode: TransportMode.motorbike,
  restPreference: RestPreference.auto,
  mandatoryPoiIds: const [12],
);

void main() {
  late DioClient dioClient;
  late TripRepository repository;

  _Adapter respond(
    Object? body, {
    int statusCode = 200,
    Map<String, List<String>> headers = const {},
  }) {
    final adapter = _Adapter(
      body: body == null ? '' : jsonEncode(body),
      statusCode: statusCode,
      extraHeaders: headers,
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
      secureStorage: const _EmptySecureStorageService(),
    );
    repository = ItineraryRepositoryImpl(dioClient: dioClient);
  });

  group('createTrip', () {
    test(
      'posts the trip with its Idempotency-Key and a 120 s timeout',
      () async {
        final adapter = respond(tripJson(), statusCode: 201);

        final trip = await repository.createTrip(
          request: _request(),
          idempotencyKey: 'key-1',
        );

        expect(adapter.request?.method, 'POST');
        expect(adapter.request?.path, '/api/v1/trips');
        expect(adapter.request?.headers['Idempotency-Key'], 'key-1');
        expect(adapter.request?.receiveTimeout, const Duration(seconds: 120));
        expect(adapter.request?.data, _request().toJson());
        expect(trip.tripId, 7);
        expect(trip.days, hasLength(2));
      },
    );

    test('404 without an error code means the Backend flag is off', () async {
      respond(null, statusCode: 404);

      await expectLater(
        repository.createTrip(request: _request(), idempotencyKey: 'k'),
        throwsA(
          isA<NotFoundFailure>().having(
            (failure) => failure.message,
            'message',
            'Tính năng lập chuyến nhiều ngày hiện chưa được bật trên hệ thống.',
          ),
        ),
      );
    });

    test('a busy database asks for a retry with the same key', () async {
      respond({'errorCode': 'planning.generation_contended'}, statusCode: 409);

      await expectLater(
        repository.createTrip(request: _request(), idempotencyKey: 'k'),
        throwsA(
          isA<RateLimitFailure>().having(
            (failure) => failure.message,
            'message',
            'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
          ),
        ),
      );
    });

    test('keeps the seconds of a rate limit', () async {
      respond(
        {'errorCode': 'planning.generation_cooldown'},
        statusCode: 429,
        headers: {
          'retry-after': ['15'],
        },
      );

      await expectLater(
        repository.createTrip(request: _request(), idempotencyKey: 'k'),
        throwsA(
          isA<RateLimitFailure>().having(
            (failure) => failure.retryAfterSeconds,
            'retryAfterSeconds',
            15,
          ),
        ),
      );
    });

    test('names the day that cannot be planned', () async {
      respond({
        'errorCode': 'planning.constraints_infeasible',
        'dayNo': 2,
      }, statusCode: 422);

      await expectLater(
        repository.createTrip(request: _request(), idempotencyKey: 'k'),
        throwsA(
          isA<ConstraintFailure>().having(
            (failure) => failure.dayNo,
            'dayNo',
            2,
          ),
        ),
      );
    });

    test('a payload mismatch is flagged so the key can change', () async {
      respond({
        'errorCode': 'planning.idempotency_key_payload_mismatch',
      }, statusCode: 409);

      await expectLater(
        repository.createTrip(request: _request(), idempotencyKey: 'k'),
        throwsA(
          isA<ConflictFailure>().having(
            (failure) => failure.isIdempotencyKeyPayloadMismatch,
            'isIdempotencyKeyPayloadMismatch',
            isTrue,
          ),
        ),
      );
    });

    test('a temporary 503 stays retryable', () async {
      respond({
        'errorCode': 'planning.routing_provider_unavailable',
      }, statusCode: 503);

      await expectLater(
        repository.createTrip(request: _request(), idempotencyKey: 'k'),
        throwsA(isA<ServerFailure>()),
      );
    });
  });

  group('getTrip', () {
    test('reads a trip', () async {
      final adapter = respond(tripJson());

      final trip = await repository.getTrip(7);

      expect(adapter.request?.method, 'GET');
      expect(adapter.request?.path, '/api/v1/trips/7');
      expect(trip.title, 'Đà Nẵng 3 ngày');
      expect(trip.unplacedPlaces.single.name, 'Bà Nà Hills');
    });

    test('maps access denied and not found', () async {
      respond({'errorCode': 'trip.access_denied'}, statusCode: 403);
      await expectLater(
        repository.getTrip(7),
        throwsA(isA<PermissionFailure>()),
      );

      respond({'errorCode': 'trip.not_found'}, statusCode: 404);
      await expectLater(repository.getTrip(7), throwsA(isA<NotFoundFailure>()));
    });
  });
}

final class _Adapter implements HttpClientAdapter {
  _Adapter({
    required this.body,
    this.statusCode = 200,
    this.extraHeaders = const {},
  });

  final String body;
  final int statusCode;
  final Map<String, List<String>> extraHeaders;
  RequestOptions? request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        ...extraHeaders,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _EmptySecureStorageService implements SecureStorageService {
  const _EmptySecureStorageService();

  @override
  Future<void> delete(String key) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}
