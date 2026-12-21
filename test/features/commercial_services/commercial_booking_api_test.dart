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
import 'package:trip_mate_mobile/features/commercial_services/data/commercial_booking_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/commercial_booking_repository.dart';

void main() {
  Future<CommercialBookingApi> apiAnswering(int status, String body) async {
    final storage = _MemoryStorage();
    final client = DioClient(
      config: AppConfig(
        environment: Environment.production,
        apiBaseUrl: Uri.parse('https://example.test'),
      ),
      secureStorage: storage,
    );
    addTearDown(() => client.dio.close(force: true));
    client.dio.httpClientAdapter = _FixedAdapter(status, body);
    return CommercialBookingApi(client, storage);
  }

  test(
    'a notification fetches a single owned booking even outside page one',
    () async {
      final api = await apiAnswering(
        200,
        jsonEncode({
          'id': 42,
          'requestCode': 'SR-42',
          'serviceName': 'Vision',
          'status': 'Confirmed',
          'serviceCategory': 'Vehicle',
          'quantity': 2,
          'startsAt': '2026-12-20T10:00:00Z',
          'refundableDepositAmount': 500000,
          'hasServiceUse': true,
          'latePolicy': {'perHour': 50000, 'graceMinutes': 15, 'cap': 150000},
        }),
      );
      final booking = await api.requestById(42);
      expect(booking.slip?.security, 1000000);
      expect(booking.slip?.lateFee?.cap, 150000);
      expect(booking.hasServiceUse, isTrue);
      await expectLater(api.requestById(43), throwsA(isA<Failure>()));
      for (final status in [403, 404]) {
        final denied = await apiAnswering(status, '{}');
        await expectLater(
          denied.requestById(42),
          throwsA(isA<PermissionFailure>()),
        );
      }
    },
  );

  test(
    'traveler cancellation always binds the quote, including zero',
    () async {
      for (final quote in [0, 150000]) {
        final api = await apiAnswering(200, '{"refundAmount":$quote}');
        late Uri uri;
        api.client.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (r, h) {
              uri = r.uri;
              h.next(r);
            },
          ),
        );
        expect(await api.cancel(5, expectedRefund: quote), quote);
        expect(uri.path, '/api/v1/traveler/service-booking-requests/5/cancel');
        expect(uri.queryParameters['expectedRefund'], '$quote');
      }
      final api = await apiAnswering(409, '{}');
      await expectLater(
        api.cancel(5, expectedRefund: 150000),
        throwsA(isA<ConflictFailure>()),
      );
    },
  );

  test('opens only HTTPS checkouts and the local mock page', () async {
    Future<ServiceCheckout> checkout(String url) async =>
        (await apiAnswering(200, '{"checkoutUrl":"$url"}')).createPayment(5);

    expect(
      (await checkout('https://pay.payos.vn/web/abc')).url.host,
      'pay.payos.vn',
    );
    expect(
      (await checkout('http://localhost:3000/checkout/mock?a=1')).isMock,
      isTrue,
    );
    for (final bad in ['http://evil.test/pay', 'javascript:alert(1)', '']) {
      await expectLater(checkout(bad), throwsA(isA<ServerFailure>()));
    }
  });

  test('reads the payment outcome, with a refund winning over paid', () async {
    Future<ServicePaymentOutcome> sync(String body) async =>
        (await apiAnswering(200, body)).syncPayment(5);

    expect(
      await sync('{"paymentStatus":"Paid","refundStatus":"None"}'),
      ServicePaymentOutcome.paid,
    );
    expect(
      await sync('{"paymentStatus":"Unpaid","refundStatus":"None"}'),
      ServicePaymentOutcome.unpaid,
    );
    expect(
      await sync('{"paymentStatus":"Paid","refundStatus":"Pending"}'),
      ServicePaymentOutcome.refundPending,
    );
  });

  test('explains a closed payment window in Vietnamese', () async {
    final api = await apiAnswering(
      409,
      '{"title":"The payment deadline has passed.","errorCode":"ServiceBooking.PaymentWindowClosed"}',
    );
    await expectLater(
      api.createPayment(5),
      throwsA(
        isA<ConflictFailure>().having(
          (failure) => failure.message,
          'message',
          contains('Đã quá hạn thanh toán'),
        ),
      ),
    );
  });

  test('an older backend without canCancel only frees a pending request', () async {
    String row(int id, String status) =>
        '{"id":$id,"requestCode":"SR-$id","serviceName":"Xe","status":"$status",'
        '"startsAt":"2026-12-20T01:00:00Z","quantity":1,"estimatedAmount":300000.00}';
    final api = await apiAnswering(
      200,
      '[${row(2, 'Confirmed')},${row(1, 'PendingConfirmation')}]',
    );
    final requests = await api.requests();
    expect(requests.map((request) => request.canCancel), [false, true]);
    expect(requests.first.amountDueOnline, 0);
  });

  test(
    'loads the requested catalog page and parses the API page count',
    () async {
      final storage = _MemoryStorage();
      final adapter = _BookingAdapter();
      final client = DioClient(
        config: AppConfig(
          environment: Environment.production,
          apiBaseUrl: Uri.parse('https://example.test'),
        ),
        secureStorage: storage,
      );
      addTearDown(() => client.dio.close(force: true));
      client.dio.httpClientAdapter = adapter;
      final page = await CommercialBookingApi(
        client,
        storage,
      ).explore(category: 'Restaurant', search: ' bàn ', page: 2);

      expect(adapter.catalogQuery, {
        'category': 'Restaurant',
        'page': 2,
        'pageSize': 20,
        'search': 'bàn',
      });
      expect(page.totalPages, 3);
      expect(page.items.single.id, 21);
    },
  );

  test(
    'reuses the pending key after recreating the API following a timeout',
    () async {
      final claims = base64Url.encode(utf8.encode('{"sub":"42"}'));
      final storage = _MemoryStorage()
        ..values[AppConstants.accessTokenKey] = 'header.$claims.signature';
      final adapter = _BookingAdapter();
      CommercialBookingApi api() {
        final client = DioClient(
          config: AppConfig(
            environment: Environment.production,
            apiBaseUrl: Uri.parse('https://example.test'),
          ),
          secureStorage: storage,
        );
        client.dio.httpClientAdapter = adapter;
        return CommercialBookingApi(client, storage);
      }

      final request = (
        serviceId: 9,
        expectedTerms: '500000-50000-15-150000',
        expectedPriceAmount: null as num?,
        expectedPriceUnit: null as String?,
        startsAt: DateTime.utc(2026, 12, 1),
        endsAt: null as DateTime?,
        quantity: 1,
        contactName: 'Traveler',
        contactPhone: '0901234567',
        contactEmail: 'example@example.test',
        specialRequest: '',
        itineraryId: null as int?,
      );
      await expectLater(
        api().submit(request, 'original-key'),
        throwsA(isA<Failure>()),
      );
      expect(
        (await api().submit(request, 'app-restarted')).requestCode,
        'SR-18',
      );
      expect((await api().submit(request, 'intentional-new-request')).id, 18);
      expect(adapter.terms, everyElement('500000-50000-15-150000'));
      expect(adapter.keys, [
        'original-key',
        'original-key',
        'intentional-new-request',
      ]);
    },
  );
}

final class _MemoryStorage implements SecureStorageService {
  final values = <String, String>{};

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    values.clear();
  }

  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

final class _FixedAdapter implements HttpClientAdapter {
  _FixedAdapter(this.status, this.body);

  final int status;
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    body,
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

final class _BookingAdapter implements HttpClientAdapter {
  final terms = <Object?>[];
  final keys = <Object?>[];
  Map<String, dynamic>? catalogQuery;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/api/v1/commercial-services') {
      catalogQuery = options.queryParameters;
      return ResponseBody.fromString(
        '{"totalPages":3,"items":[{"id":21,"name":"Bàn 21"}]}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    keys.add(options.headers['Idempotency-Key']);
    terms.add((options.data as Map)['expectedTerms']);
    if (keys.length == 1) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.receiveTimeout,
      );
    }
    return ResponseBody.fromString(
      '{"id":18,"requestCode":"SR-18","status":"PendingConfirmation","estimatedAmount":120000}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
