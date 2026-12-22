import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/stays/data/stay_api.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/stays/presentation/stay_cubits.dart';

void main() {
  test(
    'keeps the catalog usable when a facility has missing coordinates',
    () async {
      final adapter = _StayAdapter(
        (_, _, _) => [
          _facility,
          {..._facility, 'poiId': 10, 'latitude': null},
          {..._facility, 'poiId': 11, 'longitude': 'unknown'},
        ],
      );
      final api = _api(_MemoryStorage(), adapter);

      final result = await api.catalog();

      expect(result.map((item) => item.poiId), [9, 10, 11]);
      expect(result[1].latitude, isNull);
      expect(result[2].longitude, isNull);
    },
  );

  for (final (label, problem, closed) in [
    ('closed code', {'errorCode': 'Stay.FacilityClosed'}, true),
    ('legacy closed title', {'title': 'Cơ sở hiện chưa nhận yêu cầu.'}, true),
    ('reused key', {'title': 'Khóa gửi lại đã dùng cho yêu cầu khác.'}, false),
  ]) {
    test(
      'refreshes availability only for a closed facility ($label)',
      () async {
        final storage = _MemoryStorage()..setTraveler('42');
        final adapter = _StayAdapter((request, _, count) {
          if (request.method == 'GET') {
            return {..._facility, 'acceptingRequests': count == 1};
          }
          throw _problem(request, 409, problem);
        });
        final cubit = StayDetailCubit(_api(storage, adapter), 9);
        addTearDown(cubit.close);
        await cubit.load();
        expect(cubit.state.facility?.acceptingRequests, isTrue);

        await cubit.submit(
          StayInquiryDraft(
            poiId: 9,
            arrival: DateTime(2030, 12, 1),
            departure: DateTime(2030, 12, 3),
            guests: 2,
            contactName: 'Traveler',
            contact: 'traveler@example.test',
          ),
        );

        expect(
          adapter.requests.map((request) => request.method),
          closed ? ['GET', 'POST', 'GET'] : ['GET', 'POST'],
        );
        expect(cubit.state.facility?.acceptingRequests, !closed);
        expect(cubit.state.receipt, isNull);
        expect(cubit.state.submitError, isNotEmpty);
      },
    );
  }

  test(
    'uses the stay catalog, facility and itinerary suggestions endpoints',
    () async {
      final storage = _MemoryStorage()..setTraveler('42');
      final adapter = _StayAdapter((request, _, _) {
        return switch (request.path) {
          '/api/v1/stays/9' => _facility,
          _ => [_facility],
        };
      });
      final api = _api(storage, adapter);

      final stays = await api.catalog(query: '  Hội An  ', beforeId: 10);
      expect(stays.single.name, 'Cơ sở ven sông');
      expect(stays.single.latitude, 16.0);
      expect(stays.single.longitude, 108.2);
      expect(stays.single.acceptingRequests, isFalse);
      expect(await api.facility(9), isA<StayFacility>());
      await api.suggestions(24);
      expect(adapter.requests.map((request) => request.path), [
        '/api/v1/stays',
        '/api/v1/stays/9',
        '/api/v1/traveler/itineraries/24/stay-suggestions',
      ]);
      expect(adapter.requests.first.queryParameters, {
        'query': 'Hội An',
        'beforeId': 10,
      });
      expect(adapter.requests.first.headers['Authorization'], isNull);
      expect(
        adapter.requests.last.headers['Authorization'],
        startsWith('Bearer '),
      );
    },
  );

  test(
    'tracks linked inquiries with cursor and opens a response by its ID',
    () async {
      final storage = _MemoryStorage()..setTraveler('42');
      final adapter = _StayAdapter((request, _, _) {
        return switch (request.path) {
          '/api/v1/traveler/stay-inquiries/39' => {
            ..._inquiry,
            'status': 'Declined',
            'reply': 'Cơ sở không thể tiếp nhận ngày này.',
          },
          _ => [
            {
              ..._inquiry,
              'status': 'Replied',
              'reply': 'Vui lòng gọi lại.',
              'facilityAddress': '123 Võ Nguyên Giáp, Đà Nẵng',
              'facilityLatitude': 16.0544,
              'facilityLongitude': 108.2422,
              'offer': {
                'id': 7,
                'serviceName': 'Deluxe',
                'quantity': 2,
                'totalPrice': 2400000,
                'amountDueOnline': 2400000,
                'status': 'Open',
                'expiresAtUtc': '2030-12-01T00:00:00Z',
                'fulfilmentLocationLabel': 'Quầy lễ tân tầng 1',
                'pickupOrArrivalInstructions':
                    'Nhận phòng từ 14:00, mang CCCD.',
              },
            },
          ],
        };
      });
      final api = _api(storage, adapter);
      final listed = (await api.inquiries(
        itineraryId: 24,
        beforeId: 40,
      )).single;
      expect(adapter.requests.first.queryParameters, {
        'itineraryId': 24,
        'beforeId': 40,
      });
      expect(listed.id, 39);
      expect(listed.status, StayInquiryStatus.replied);
      expect(listed.reply, 'Vui lòng gọi lại.');
      expect(listed.facilityAddress, '123 Võ Nguyên Giáp, Đà Nẵng');
      expect(listed.facilityLatitude, 16.0544);
      expect(listed.facilityLongitude, 108.2422);
      expect(listed.offer?.fulfilmentLocationLabel, 'Quầy lễ tân tầng 1');
      expect(
        listed.offer?.pickupOrArrivalInstructions,
        'Nhận phòng từ 14:00, mang CCCD.',
      );
      expect(listed.arrival, DateTime(2026, 12, 1));
      expect(listed.departure, DateTime(2026, 12, 3));
      expect((await api.inquiry(39)).status, StayInquiryStatus.declined);
    },
  );

  test(
    'submits calendar dates with a persistent retry key scoped to Traveler',
    () async {
      final storage = _MemoryStorage()..setTraveler('42');
      final adapter = _StayAdapter((request, _, count) {
        if (count == 1 || count == 2) {
          throw DioException(
            requestOptions: request,
            type: DioExceptionType.receiveTimeout,
          );
        }
        return _inquiry;
      });
      final draft = StayInquiryDraft(
        poiId: 9,
        itineraryId: 24,
        arrival: DateTime(2026, 12, 1, 1),
        departure: DateTime.utc(2026, 12, 3, 23),
        guests: 2,
        contactName: '  Traveler ',
        contact: ' demo@example.test  ',
        note: '  ',
      );

      await expectLater(
        _api(storage, adapter).submit(draft, 'original-key'),
        throwsA(isA<NetworkFailure>()),
      );
      storage.setTraveler('64');
      await expectLater(
        _api(storage, adapter).submit(draft, 'other-account'),
        throwsA(isA<NetworkFailure>()),
      );
      storage.setTraveler('42');
      final result = await _api(
        storage,
        adapter,
      ).submit(draft, 'after-restart');
      expect(result.status, StayInquiryStatus.sent);
      expect(result.id, 39);
      await _api(storage, adapter).submit(draft, 'intentional-new-request');
      expect(adapter.requests.map((item) => item.headers['Idempotency-Key']), [
        'original-key',
        'other-account',
        'original-key',
        'intentional-new-request',
      ]);
      expect(adapter.requests.first.method, 'POST');
      expect(adapter.requests.first.path, '/api/v1/traveler/stay-inquiries');
      expect(adapter.bodies.first, {
        'poiId': 9,
        'itineraryId': 24,
        'arrival': '2026-12-01',
        'departure': '2026-12-03',
        'guests': 2,
        'contactName': 'Traveler',
        'contact': 'demo@example.test',
      });
      expect(storage.values.keys.join(), isNot(contains('demo@example.test')));
    },
  );
}

DioException _problem(
  RequestOptions options,
  int statusCode,
  Map<String, String> body,
) => DioException.badResponse(
  statusCode: statusCode,
  requestOptions: options,
  response: Response(
    requestOptions: options,
    statusCode: statusCode,
    data: body,
  ),
);

const _facility = {
  'poiId': 9,
  'name': 'Cơ sở ven sông',
  'address': null,
  'description': null,
  'latitude': 16,
  'longitude': 108.2,
  'published': true,
  'acceptingRequests': false,
};

const _inquiry = {
  'id': 39,
  'poiId': 9,
  'facilityName': 'Cơ sở ven sông',
  'itineraryId': 24,
  'arrival': '2026-12-01',
  'departure': '2026-12-03',
  'guests': 2,
  'contactName': 'Traveler',
  'contact': 'demo@example.test',
  'status': 'Sent',
  'note': null,
  'reply': null,
};

StayApi _api(_MemoryStorage storage, _StayAdapter adapter) {
  final client = DioClient(
    config: AppConfig(
      environment: Environment.production,
      apiBaseUrl: Uri.parse('https://example.test'),
    ),
    secureStorage: storage,
  );
  client.dio.httpClientAdapter = adapter;
  return StayApi(client, storage);
}

final class _MemoryStorage implements SecureStorageService {
  final values = <String, String>{};

  void setTraveler(String id) {
    final claims = base64Url.encode(utf8.encode(jsonEncode({'sub': id})));
    values[AppConstants.accessTokenKey] = 'header.$claims.signature';
  }

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<void> deleteAll() async => values.clear();

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

final class _StayAdapter implements HttpClientAdapter {
  _StayAdapter(this.respond);

  final Object Function(RequestOptions, Object?, int) respond;
  final requests = <RequestOptions>[];
  final bodies = <Object?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = requestStream == null
        ? null
        : jsonDecode(
            utf8.decode(await requestStream.expand((bytes) => bytes).toList()),
          );
    bodies.add(body);
    return ResponseBody.fromString(
      jsonEncode(respond(options, body, requests.length)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
