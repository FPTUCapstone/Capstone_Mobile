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
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';

void main() {
  late DioClient dioClient;
  late ItineraryRepositoryImpl repository;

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
      secureStorage: const _EmptySecureStorageService(),
    );
    repository = ItineraryRepositoryImpl(dioClient: dioClient);
  });

  test('updateStops sends the stops with their leg transport', () async {
    final adapter = respond(_detailJson(itineraryId: 11, version: 2));

    final detail = await repository.updateStops(
      itineraryId: 10,
      stops: const [
        ItineraryStop(poiId: 12, transportModeToNext: TransportMode.motorbike),
        ItineraryStop(poiId: 88, transportModeToNext: TransportMode.walking),
        ItineraryStop(poiId: 35),
      ],
      idempotencyKey: 'key-1',
    );

    expect(adapter.request?.method, 'PUT');
    expect(adapter.request?.path, '/api/v1/itineraries/10/items');
    expect(adapter.request?.headers['Idempotency-Key'], 'key-1');
    expect(adapter.request?.data, {
      'stops': [
        {'poiId': 12, 'transportModeToNext': 'Motorbike'},
        {'poiId': 88, 'transportModeToNext': 'Walking'},
        {'poiId': 35},
      ],
    });
    expect(detail.itineraryId, 11);
    expect(detail.version, 2);
  });

  test('updateStops sends why the removed stops were removed', () async {
    final adapter = respond(_detailJson(itineraryId: 11, version: 2));

    await repository.updateStops(
      itineraryId: 10,
      stops: const [ItineraryStop(poiId: 12)],
      idempotencyKey: 'key-1',
      removalReasons: const {
        34: StopRemovalReason.notInterested,
        35: StopRemovalReason.noTime,
        36: StopRemovalReason.alreadyVisited,
      },
    );

    expect(adapter.request?.headers['Idempotency-Key'], 'key-1');
    expect(adapter.request?.data, {
      'stops': [
        {'poiId': 12},
      ],
      'removedStops': [
        {'poiId': 34, 'reason': 'NotInterested'},
        {'poiId': 35, 'reason': 'NoTime'},
        {'poiId': 36, 'reason': 'AlreadyVisited'},
      ],
    });
  });

  test('updateStops leaves removedStops out when there is no reason', () async {
    final adapter = respond(_detailJson());

    await repository.updateStops(
      itineraryId: 10,
      stops: const [ItineraryStop(poiId: 12)],
      idempotencyKey: 'key-1',
      removalReasons: const {},
    );

    expect(adapter.request?.data, {
      'stops': [
        {'poiId': 12},
      ],
    });
  });

  test('updateStops sends stayMinutes when specified on stops', () async {
    final adapter = respond(_detailJson(itineraryId: 11, version: 2));

    await repository.updateStops(
      itineraryId: 10,
      stops: const [
        ItineraryStop(
          poiId: 12,
          transportModeToNext: TransportMode.motorbike,
          stayMinutes: 45,
        ),
        ItineraryStop(poiId: 35, stayMinutes: 120),
      ],
      idempotencyKey: 'key-stay',
    );

    expect(adapter.request?.data, {
      'stops': [
        {'poiId': 12, 'transportModeToNext': 'Motorbike', 'stayMinutes': 45},
        {'poiId': 35, 'stayMinutes': 120},
      ],
    });
  });

  test('a thumbs up is sent as a Like on the itinerary', () async {
    final adapter = respond({'eventId': 1}, statusCode: 201);

    await repository.sendStopFeedback(
      clientEventId: 'event-1',
      itineraryId: 99,
      poiId: 12,
      liked: true,
    );

    expect(adapter.request?.method, 'POST');
    expect(adapter.request?.path, '/api/v1/recommendation-feedback');
    expect(adapter.request?.data, {
      'clientEventId': 'event-1',
      'eventType': 'Like',
      'poiId': 12,
      'itineraryId': 99,
      'source': 'Itinerary',
    });
  });

  test('a thumbs down is sent as a Dislike', () async {
    final adapter = respond({'eventId': 1});

    await repository.sendStopFeedback(
      clientEventId: 'event-2',
      itineraryId: 99,
      poiId: 12,
      liked: false,
    );

    expect((adapter.request?.data as Map)['eventType'], 'Dislike');
  });

  group('generate', () {
    const request = ItineraryGenerationRequest(
      startAt: '2026-12-06T08:00:00',
      timeZoneId: 'Asia/Ho_Chi_Minh',
      startLatitude: 16.0544,
      startLongitude: 108.2022,
      explorationLatitude: 16.0592,
      explorationLongitude: 108.2464,
      returnToStart: true,
      availableMinutes: 480,
      transportMode: TransportMode.motorbike,
      searchRadiusKm: 10,
      mandatoryPoiIds: [],
      restPreference: RestPreference.auto,
    );

    test('waits longer than the default for a generation to finish', () async {
      final adapter = respond({'title': 'Not found'}, statusCode: 404);

      await expectLater(
        repository.generate(request: request, idempotencyKey: 'key-1'),
        throwsA(isA<NotFoundFailure>()),
      );

      expect(adapter.request?.receiveTimeout, const Duration(seconds: 120));
      expect(adapter.request?.headers['Idempotency-Key'], 'key-1');
    });

    test('BUG-06: creating again too soon says how long to wait', () async {
      respond({
        'status': 429,
        'errorCode': 'planning.generation_cooldown',
        'retryAfterSeconds': 12,
      }, statusCode: 429);

      await expectLater(
        repository.generate(request: request, idempotencyKey: 'key-1'),
        throwsA(
          const RateLimitFailure(
            'Bạn thao tác quá nhanh. Vui lòng đợi 12 giây rồi thử lại.',
            12,
          ),
        ),
      );
    });

    test('a busy backend is not reported as a key conflict', () async {
      respond({
        'status': 409,
        'errorCode': 'planning.generation_contended',
      }, statusCode: 409);

      await expectLater(
        repository.generate(request: request, idempotencyKey: 'key-1'),
        throwsA(
          isA<RateLimitFailure>().having(
            (failure) => failure.message,
            'message',
            'Hệ thống đang bận, vui lòng thử lại sau giây lát.',
          ),
        ),
      );
    });
  });

  group('regenerate (Mới 4)', () {
    test('waits longer than the default', () async {
      final adapter = respond(_detailJson());

      await repository.regenerate(itineraryId: 10, idempotencyKey: 'key-1');

      expect(adapter.request?.path, '/api/v1/itineraries/10/regenerate');
      expect(adapter.request?.receiveTimeout, const Duration(seconds: 120));
    });

    Future<Failure> failureOf(Object body) async {
      respond(body, statusCode: 422);
      try {
        await repository.regenerate(itineraryId: 10, idempotencyKey: 'key-1');
      } on Failure catch (failure) {
        return failure;
      }
      fail('regenerate must fail');
    }

    test(
      'keeps the Vietnamese reason, and never shows an English one',
      () async {
        expect(
          (await failureOf({
            'errorCode': 'itinerary.constraints_infeasible',
            'title': 'The plan is infeasible.',
            'detail': 'Cầu Rồng đóng cửa trước khi bạn tới.',
          })).message,
          'Cầu Rồng đóng cửa trước khi bạn tới.',
        );
        expect(
          (await failureOf({
            'errorCode': 'itinerary.constraints_infeasible',
            'title': 'The plan is infeasible.',
          })).message,
          'Không tạo lại được vì các địa điểm đã chọn không vừa với thời gian, '
          'giờ mở cửa và ngân sách của chuyến. Hãy bỏ bớt điểm rồi thử lại. '
          'Lịch trình hiện tại vẫn được giữ nguyên.',
        );
      },
    );
  });

  test('feedback the backend rejects is a typed failure', () async {
    respond({'title': 'Not found'}, statusCode: 404);

    await expectLater(
      repository.sendStopFeedback(
        clientEventId: 'event-3',
        itineraryId: 99,
        poiId: 12,
        liked: true,
      ),
      throwsA(isA<NotFoundFailure>()),
    );
  });

  test('the answered fill prompt is kept on the server', () async {
    final adapter = respond('', statusCode: 204);

    await repository.closeFillPrompt(10);

    expect(adapter.request?.method, 'POST');
    expect(adapter.request?.path, '/api/v1/itineraries/10/fill-prompt/close');
  });

  test('food suggestions are asked for after a stop', () async {
    final adapter = respond({
      'itineraryId': 10,
      'kind': 'Food',
      'searchRadiusKm': 15,
      'items': <Object>[],
    });

    final result = await repository.getSuggestions(
      itineraryId: 10,
      kind: SuggestionKind.food,
      itemId: 77,
    );

    expect(adapter.request?.method, 'GET');
    expect(adapter.request?.path, '/api/v1/itineraries/10/suggestions');
    expect(adapter.request?.queryParameters, {
      'kind': 'Food',
      'afterItemId': 77,
    });
    expect(result.items, isEmpty);
    expect(result.searchRadiusKm, 15);
  });

  test('replacement suggestions name the stop to replace', () async {
    final adapter = respond({
      'itineraryId': 10,
      'kind': 'Replace',
      'searchRadiusKm': 15,
      'items': <Object>[],
    });

    await repository.getSuggestions(
      itineraryId: 10,
      kind: SuggestionKind.replace,
      itemId: 78,
    );

    expect(adapter.request?.queryParameters, {
      'kind': 'Replace',
      'replaceItemId': 78,
    });
  });

  test('updateStops reports the stop that does not fit', () async {
    respond({
      'title': 'A selected location does not fit the itinerary.',
      'errorCode': 'itinerary.stop_infeasible',
      'poiId': 88,
      'reason': 'ExceedsEndTime',
      'overflowMinutes': 80,
    }, statusCode: 422);

    await expectLater(
      repository.updateStops(
        itineraryId: 10,
        stops: const [ItineraryStop(poiId: 88)],
        idempotencyKey: 'key-2',
      ),
      throwsA(
        isA<StopInfeasibleFailure>()
            .having((failure) => failure.poiId, 'poiId', 88)
            .having((failure) => failure.overflowMinutes, 'overflow', 80),
      ),
    );
  });

  group('getWeatherTips', () {
    final tipsBody = {
      'weatherTips': {
        'date': '2026-11-25',
        'timeZoneId': 'Asia/Ho_Chi_Minh',
        'forecastAtUtc': '2026-11-24T03:00:00Z',
        'summary': {
          'minTempC': 22,
          'maxTempC': 31,
          'maxRainProbabilityPercent': 60,
          'maxUvIndex': 8,
        },
        'tips': [
          {
            'code': 'weather_tip.rain',
            'severity': 'Info',
            'text': 'Mang ô hoặc áo mưa',
          },
        ],
      },
    };

    test(
      'calls GET /api/v1/itineraries/42/weather-tips and returns tips',
      () async {
        final adapter = respond(tipsBody);

        final tips = await repository.getWeatherTips(42);

        expect(adapter.request?.method, 'GET');
        expect(adapter.request?.path, '/api/v1/itineraries/42/weather-tips');
        expect(tips?.dayAndMonth, '25/11');
        expect(tips?.tips.single.text, 'Mang ô hoặc áo mưa');
      },
    );

    test('returns null when the backend has no tips', () async {
      respond({'weatherTips': null});

      expect(await repository.getWeatherTips(42), isNull);
    });

    for (final status in [401, 403, 404, 500]) {
      test('returns null for HTTP $status without throwing', () async {
        respond({'title': 'no'}, statusCode: status);

        expect(await repository.getWeatherTips(42), isNull);
      });
    }

    test('returns null when the connection fails', () async {
      dioClient.dio.httpClientAdapter = _FailingAdapter();

      expect(await repository.getWeatherTips(42), isNull);
    });

    test('returns null for a malformed body', () async {
      respond({
        'weatherTips': {'date': '2026-11-25'},
      });

      expect(await repository.getWeatherTips(42), isNull);
    });

    test('returns null for a body that is not an object', () async {
      respond(<Object>[]);

      expect(await repository.getWeatherTips(42), isNull);
    });

    test('returns null for a non-positive id without a request', () async {
      final adapter = respond(tipsBody);

      expect(await repository.getWeatherTips(0), isNull);
      expect(adapter.request, isNull);
    });
  });
}

Map<String, Object?> _detailJson({int itineraryId = 10, int version = 1}) => {
  'itineraryId': itineraryId,
  'schedulingRequestId': 20,
  'title': 'Day plan',
  'version': version,
  'status': 'Draft',
  'validFrom': '2026-10-18T01:00:00Z',
  'validTo': '2026-10-18T10:00:00Z',
  'canManage': true,
  'totalEstimatedCost': 0,
  'totalDurationMinutes': 540,
  'items': <Object>[],
};

final class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({required this.body, this.statusCode = 200});

  final String body;
  final int statusCode;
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
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _FailingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => throw DioException.connectionError(
    requestOptions: options,
    reason: 'offline',
  );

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
