import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/commercial_services/data/commercial_booking_api.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_cancellation_terms.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_confirmation_slip.dart';

/// TM-253 service terms (Backend spec TM-253-service-terms-and-deadlines-spec.md).
void main() {
  // 08:00 on 22/12/2026 in Vietnam.
  final now = DateTime.utc(2026, 12, 22, 1);

  group('rules shared with the Backend', () {
    test('the provider answers half an hour before a same-day start', () {
      expect(
        responseDeadlineFor(DateTime.utc(2026, 12, 22, 5), now: now),
        DateTime.utc(2026, 12, 22, 4, 30),
      );
      expect(
        responseDeadlineFor(DateTime.utc(2026, 12, 29, 12), now: now),
        DateTime.utc(2026, 12, 23, 1),
      );
    });

    test('a request must start at least an hour away', () {
      expect(
        isRequestableStart(DateTime.utc(2026, 12, 22, 1, 59), now: now),
        isFalse,
      );
      expect(
        isRequestableStart(DateTime.utc(2026, 12, 22, 2), now: now),
        isTrue,
      );
    });

    test('prepaid follows the refund tiers, pay at venue is free', () {
      expect(
        cancellationRuleFor(prepaid: true),
        ServiceCancellationRule.tiered,
      );
      expect(cancellationRuleFor(prepaid: false), ServiceCancellationRule.free);
      expect(
        cancellationRuleLines(ServiceCancellationRule.tiered).join(' '),
        allOf(contains('48 giờ'), contains('100%'), contains('50%')),
      );
    });
  });

  group('booking API', () {
    test('sends the price the traveler saw', () async {
      final adapter = _CapturingAdapter(
        200,
        '{"id":18,"requestCode":"SR-18","status":"PendingConfirmation","estimatedAmount":400000}',
      );
      await _api(adapter).submit(_request(price: 200000), 'key-1');
      final body = adapter.bodies.single;
      expect(body['expectedPriceAmount'], 200000);
      expect(body['expectedPriceUnit'], 'PerPerson');
    });

    test('explains a changed price and a request sent too late', () async {
      for (final (status, code, text) in [
        (409, 'ServiceBooking.PriceChanged', 'Giá dịch vụ vừa thay đổi'),
        (422, 'ServiceBooking.TooSoon', 'ít nhất 1 giờ'),
      ]) {
        final adapter = _CapturingAdapter(
          status,
          jsonEncode({'title': 'x', 'errorCode': code}),
        );
        await expectLater(
          _api(adapter).submit(_request(), 'key-$code'),
          throwsA(
            isA<ConflictFailure>().having(
              (failure) => failure.message,
              'message',
              contains(text),
            ),
          ),
        );
      }
    });

    test('reads the terms frozen on the booking', () async {
      final adapter = _CapturingAdapter(
        200,
        jsonEncode({
          'id': 42,
          'requestCode': 'SR-42',
          'serviceName': 'Vision',
          'status': 'Confirmed',
          'serviceCategory': 'Vehicle',
          'quantity': 1,
          'startsAt': '2026-12-24T01:00:00Z',
          'termsSavedAtUtc': '2026-12-22T01:05:00Z',
          'cancellationRule': 'Tiered48h24h',
          'cancellationPolicySummary': 'Mang GPLX bản gốc.',
        }),
      );
      final booking = await _api(adapter).requestById(42);
      expect(booking.slip?.termsSavedAt, DateTime.utc(2026, 12, 22, 1, 5));
      expect(booking.slip?.cancellationRule, ServiceCancellationRule.tiered);
    });
  });

  group('confirmation slip', () {
    Future<void> pumpSlip(
      WidgetTester tester,
      Map<String, Object?> extra,
    ) async {
      final adapter = _CapturingAdapter(
        200,
        jsonEncode({
          'id': 42,
          'requestCode': 'SR-42',
          'serviceName': 'Vision',
          'status': 'Confirmed',
          'serviceCategory': 'Vehicle',
          'quantity': 1,
          'startsAt': '2026-12-24T01:00:00Z',
          'cancellationPolicySummary': 'Mang GPLX bản gốc.',
          ...extra,
        }),
      );
      final booking = await tester.runAsync(
        () => _api(adapter).requestById(42),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ServiceConfirmationSlip(request: booking!),
            ),
          ),
        ),
      );
    }

    testWidgets('shows the TripMate table and the provider text as a note', (
      tester,
    ) async {
      await pumpSlip(tester, {
        'termsSavedAtUtc': '2026-12-22T01:05:00Z',
        'cancellationRule': 'Tiered48h24h',
        'paymentPolicy': 'Full',
      });
      expect(find.byType(ServiceCancellationTerms), findsOneWidget);
      expect(find.text('Chính sách hủy của TripMate'), findsOneWidget);
      expect(find.text('Lưu ý từ đối tác'), findsOneWidget);
      expect(find.textContaining('Điều kiện đã chốt lúc'), findsOneWidget);
      expect(find.textContaining('Điều kiện hủy:'), findsNothing);
    });

    testWidgets('warns that an older booking shows current provider details', (
      tester,
    ) async {
      await pumpSlip(tester, {});
      expect(
        find.textContaining('theo thông tin hiện tại của đối tác'),
        findsOneWidget,
      );
      expect(find.textContaining('Hủy miễn phí'), findsOneWidget);
    });
  });
}

({
  String? expectedTerms,
  num? expectedPriceAmount,
  String? expectedPriceUnit,
  int serviceId,
  DateTime startsAt,
  DateTime? endsAt,
  int quantity,
  String contactName,
  String contactPhone,
  String contactEmail,
  String specialRequest,
  int? itineraryId,
})
_request({num? price}) => (
  serviceId: 9,
  expectedTerms: null,
  expectedPriceAmount: price,
  expectedPriceUnit: price == null ? null : 'PerPerson',
  startsAt: DateTime.utc(2026, 12, 22, 5),
  endsAt: null,
  quantity: 2,
  contactName: 'Traveler',
  contactPhone: '0901234567',
  contactEmail: 'example@example.test',
  specialRequest: '',
  itineraryId: null,
);

CommercialBookingApi _api(HttpClientAdapter adapter) {
  final claims = base64Url.encode(utf8.encode('{"sub":"42"}'));
  final storage = _MemoryStorage()
    ..values[AppConstants.accessTokenKey] = 'header.$claims.signature';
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

final class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter(this.status, this.body);

  final int status;
  final String body;
  final bodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.data is Map) {
      bodies.add(Map<String, dynamic>.from(options.data as Map));
    }
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
