import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/config/app_config.dart';
import 'package:trip_mate_mobile/app/config/environment.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/coupon/data/datasources/coupon_remote_data_source.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';

void main() {
  late DioClient client;
  late DioCouponRemoteDataSource dataSource;

  Map<String, Object?> sampleCouponJson({
    int couponId = 10,
    String status = 'Active',
    String name = 'Summer Promo',
    num discountValue = 15,
  }) => {
    'couponId': couponId,
    'ownerOperatorUserId': 7,
    'code': 'SUMMER15',
    'name': name,
    'discountType': 'Percentage',
    'discountValue': discountValue,
    'maxDiscountAmount': 200000,
    'minOrderAmount': 500000,
    'usageLimit': 50,
    'usageLimitPerUser': 2,
    'usedCount': 5,
    'validFromUtc': '2026-12-01T00:00:00Z',
    'validToUtc': '2026-12-31T23:59:00Z',
    'status': status,
    'createdAtUtc': '2026-11-20T00:00:00Z',
    'updatedAtUtc': '2026-11-21T00:00:00Z',
    'applicableTourIds': [1, 2],
  };

  setUp(() {
    client = DioClient(
      config: AppConfig(
        environment: Environment.development,
        apiBaseUrl: Uri.parse('https://api.test.invalid'),
      ),
      secureStorage: _EmptySecureStorage(),
    );
    dataSource = DioCouponRemoteDataSource(client);
  });

  test(
    'creates a coupon with POST /api/v1/operator/coupons including required name',
    () async {
      final adapter = _Adapter(
        jsonEncode({'couponId': 99, 'code': 'SUMMER15'}),
      );
      client.dio.httpClientAdapter = adapter;

      final code = await dataSource.createCoupon(
        CouponDraft(
          code: '  summer15  ',
          name: '  Ưu đãi mùa hè 15%  ',
          discountType: CouponDiscountType.percentage,
          discountValue: 15,
          maxDiscountAmount: 200000,
          minOrderAmount: 500000,
          usageLimit: 50,
          usageLimitPerUser: 2,
          validFromUtc: DateTime.utc(2026, 12, 1),
          validToUtc: DateTime.utc(2026, 12, 31, 23, 59),
          applicableTourIds: const [1, 2],
        ),
      );

      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/api/v1/operator/coupons');
      expect(req.data, {
        'code': 'SUMMER15',
        'name': 'Ưu đãi mùa hè 15%',
        'discountType': 'Percentage',
        'discountValue': 15,
        'maxDiscountAmount': 200000,
        'minOrderAmount': 500000,
        'usageLimit': 50,
        'usageLimitPerUser': 2,
        'validFromUtc': '2026-12-01T00:00:00.000Z',
        'validToUtc': '2026-12-31T23:59:00.000Z',
        'applicableTourIds': [1, 2],
      });
      expect(code, 'SUMMER15');
    },
  );

  test('lists owned coupons from GET /api/v1/operator/coupons', () async {
    final adapter = _Adapter(jsonEncode([sampleCouponJson()]));
    client.dio.httpClientAdapter = adapter;

    final coupons = await dataSource.listCoupons();

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/api/v1/operator/coupons');
    expect(coupons, hasLength(1));
    expect(coupons.single.couponId, 10);
    expect(coupons.single.code, 'SUMMER15');
    expect(coupons.single.discountType, CouponDiscountType.percentage);
    expect(coupons.single.status, OperatorCouponStatus.active);
    expect(coupons.single.applicableTourIds, [1, 2]);
  });

  test('gets a single coupon from GET /api/v1/operator/coupons/:id', () async {
    final adapter = _Adapter(jsonEncode(sampleCouponJson(couponId: 42)));
    client.dio.httpClientAdapter = adapter;

    final coupon = await dataSource.getCoupon(42);

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/api/v1/operator/coupons/42');
    expect(coupon.couponId, 42);
  });

  test('updates a coupon with PUT /api/v1/operator/coupons/:id', () async {
    final adapter = _Adapter(
      jsonEncode(
        sampleCouponJson(
          couponId: 10,
          name: 'Updated Summer',
          discountValue: 20,
        ),
      ),
    );
    client.dio.httpClientAdapter = adapter;

    final updated = await dataSource.updateCoupon(
      10,
      UpdateCouponInput(
        name: '  Updated Summer  ',
        discountType: CouponDiscountType.percentage,
        discountValue: 20,
        maxDiscountAmount: 250000,
        minOrderAmount: 500000,
        usageLimit: 100,
        usageLimitPerUser: 3,
        validFromUtc: DateTime.utc(2026, 12, 1),
        validToUtc: DateTime.utc(2026, 12, 31, 23, 59),
        applicableTourIds: const [1, 2],
      ),
    );

    final req = adapter.requests.single;
    expect(req.method, 'PUT');
    expect(req.path, '/api/v1/operator/coupons/10');
    expect(req.data, {
      'name': 'Updated Summer',
      'discountType': 'Percentage',
      'discountValue': 20,
      'maxDiscountAmount': 250000,
      'minOrderAmount': 500000,
      'usageLimit': 100,
      'usageLimitPerUser': 3,
      'validFromUtc': '2026-12-01T00:00:00.000Z',
      'validToUtc': '2026-12-31T23:59:00.000Z',
      'applicableTourIds': [1, 2],
    });
    expect(updated.name, 'Updated Summer');
    expect(updated.discountValue, 20);
  });

  test(
    'deactivates and reactivates a coupon via POST lifecycle endpoints',
    () async {
      final deactivateAdapter = _Adapter(
        jsonEncode(sampleCouponJson(couponId: 10, status: 'Disabled')),
      );
      client.dio.httpClientAdapter = deactivateAdapter;
      final deactivated = await dataSource.setCouponActivation(
        10,
        activate: false,
      );
      expect(deactivateAdapter.requests.single.method, 'POST');
      expect(
        deactivateAdapter.requests.single.path,
        '/api/v1/operator/coupons/10/deactivate',
      );
      expect(deactivated.status, OperatorCouponStatus.disabled);

      final activateAdapter = _Adapter(
        jsonEncode(sampleCouponJson(couponId: 10, status: 'Active')),
      );
      client.dio.httpClientAdapter = activateAdapter;
      final activated = await dataSource.setCouponActivation(
        10,
        activate: true,
      );
      expect(activateAdapter.requests.single.method, 'POST');
      expect(
        activateAdapter.requests.single.path,
        '/api/v1/operator/coupons/10/activate',
      );
      expect(activated.status, OperatorCouponStatus.active);
    },
  );

  test('rejects invalid coupon id and unknown status fail-closed', () async {
    final adapter = _Adapter(jsonEncode(sampleCouponJson(status: 'Unknown')));
    client.dio.httpClientAdapter = adapter;

    await expectLater(dataSource.getCoupon(0), throwsA(isA<FormatException>()));
    expect(adapter.requests, isEmpty);

    await expectLater(
      dataSource.getCoupon(10),
      throwsA(isA<FormatException>()),
    );
  });

  test(
    'preserves 7-digit .NET tick validFromUtcRaw to satisfy BR-98 exact check',
    () async {
      const rawTicks = '2026-11-26T18:09:52.4946767+00:00';
      final json = sampleCouponJson(couponId: 10)..['validFromUtc'] = rawTicks;
      final adapter = _Adapter(jsonEncode(json));
      client.dio.httpClientAdapter = adapter;

      final coupon = await dataSource.getCoupon(10);
      expect(coupon.validFromUtcRaw, rawTicks);

      final payload = UpdateCouponInput(
        name: coupon.name,
        discountType: coupon.discountType,
        discountValue: coupon.discountValue,
        maxDiscountAmount: coupon.maxDiscountAmount,
        minOrderAmount: coupon.minOrderAmount,
        usageLimit: coupon.usageLimit,
        usageLimitPerUser: coupon.usageLimitPerUser,
        validFromUtc: coupon.validFromUtc,
        validFromUtcRaw: coupon.validFromUtcRaw,
        validToUtc: coupon.validToUtc,
        applicableTourIds: coupon.applicableTourIds,
      ).toJson();
      expect(payload['validFromUtc'], rawTicks);
    },
  );
}

final class _Adapter implements HttpClientAdapter {
  _Adapter(this._body);
  final String _body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      _body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final class _EmptySecureStorage implements SecureStorageService {
  @override
  Future<void> delete(String key) async {}

  @override
  Future<void> deleteAll() async {}

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}
}
