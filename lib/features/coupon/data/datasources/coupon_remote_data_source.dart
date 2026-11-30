import 'package:dio/dio.dart';
import 'package:trip_mate_mobile/core/network/dio_client.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/coupon_draft.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/eligible_coupon_tour.dart';
import 'package:trip_mate_mobile/features/coupon/domain/entities/operator_coupon.dart';

abstract interface class CouponRemoteDataSource {
  Future<List<EligibleCouponTour>> getEligibleTours();
  Future<String> createCoupon(CouponDraft draft);
  Future<List<OperatorCoupon>> listCoupons();
  Future<OperatorCoupon> getCoupon(int couponId);
  Future<OperatorCoupon> updateCoupon(int couponId, UpdateCouponInput input);
  Future<OperatorCoupon> setCouponActivation(
    int couponId, {
    required bool activate,
  });
}

final class DioCouponRemoteDataSource implements CouponRemoteDataSource {
  DioCouponRemoteDataSource(DioClient client) : _dio = client.dio;
  final Dio _dio;
  static const _basePath = '/api/v1/operator/coupons';

  @override
  Future<List<EligibleCouponTour>> getEligibleTours() async {
    final response = await _dio.get<Object?>('$_basePath/eligible-tours');
    final payload = response.data;
    if (payload is! List) {
      throw const FormatException('Eligible tours response must be a list.');
    }
    return payload
        .map((value) {
          if (value is! Map) {
            throw const FormatException('Tour item is invalid.');
          }
          final item = Map<String, Object?>.from(value);
          final id = item['tourId'];
          final title = item['title'];
          final basePrice = item['basePrice'];
          if (id is! num || title is! String || basePrice is! num) {
            throw const FormatException(
              'Tour item is missing a required value.',
            );
          }
          final destination = item['destination'];
          return EligibleCouponTour(
            id: id.toInt(),
            title: title,
            destination: destination is String ? destination : null,
            basePrice: basePrice,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<String> createCoupon(CouponDraft draft) async {
    final response = await _dio.post<Object?>(_basePath, data: draft.toJson());
    final payload = response.data;
    if (payload is! Map) {
      throw const FormatException('Coupon response is invalid.');
    }
    final code = payload['code'];
    if (code is! String || code.trim().isEmpty) {
      throw const FormatException('Coupon code is missing.');
    }
    return code;
  }

  @override
  Future<List<OperatorCoupon>> listCoupons() async {
    final response = await _dio.get<Object?>(_basePath);
    final payload = response.data;
    if (payload is! List) {
      throw const FormatException('Coupons response must be a list.');
    }
    return payload.map(_parseCoupon).toList(growable: false);
  }

  @override
  Future<OperatorCoupon> getCoupon(int couponId) async {
    final response = await _dio.get<Object?>(_couponPath(couponId));
    return _parseCoupon(response.data);
  }

  @override
  Future<OperatorCoupon> updateCoupon(
    int couponId,
    UpdateCouponInput input,
  ) async {
    final response = await _dio.put<Object?>(
      _couponPath(couponId),
      data: input.toJson(),
    );
    return _parseCoupon(response.data);
  }

  @override
  Future<OperatorCoupon> setCouponActivation(
    int couponId, {
    required bool activate,
  }) async {
    final action = activate ? 'activate' : 'deactivate';
    final response = await _dio.post<Object?>(
      '${_couponPath(couponId)}/$action',
    );
    return _parseCoupon(response.data);
  }

  static String _couponPath(int couponId) {
    if (couponId <= 0) {
      throw const FormatException('Coupon id is invalid.');
    }
    return '$_basePath/$couponId';
  }

  static OperatorCoupon _parseCoupon(Object? value) {
    if (value is! Map) {
      throw const FormatException('Coupon payload must be a JSON object.');
    }
    final raw = Map<String, Object?>.from(value);
    final couponId = _int(raw['couponId']);
    final ownerId = _int(raw['ownerOperatorUserId']);
    final code = raw['code']?.toString().trim();
    final name = raw['name']?.toString().trim();
    final discountType = _discountType(raw['discountType']);
    final discountValue = _num(raw['discountValue']);
    final maxDiscount = raw['maxDiscountAmount'] == null
        ? null
        : _num(raw['maxDiscountAmount']);
    final minOrder = _num(raw['minOrderAmount']);
    final usageLimit = raw['usageLimit'] == null
        ? null
        : _int(raw['usageLimit']);
    final usageLimitPerUser = raw['usageLimitPerUser'] == null
        ? null
        : _int(raw['usageLimitPerUser']);
    final usedCount = _int(raw['usedCount']);
    final validFromRaw = raw['validFromUtc'] is String
        ? (raw['validFromUtc']! as String).trim()
        : null;
    final validFrom = _date(validFromRaw);
    final validTo = _date(raw['validToUtc']);
    final status = OperatorCouponStatus.tryFromWire(raw['status']);
    final createdAt = _date(raw['createdAtUtc']);
    final updatedAt = _date(raw['updatedAtUtc']);
    final rawTours = raw['applicableTourIds'];

    if (couponId == null ||
        couponId <= 0 ||
        ownerId == null ||
        ownerId <= 0 ||
        code == null ||
        code.isEmpty ||
        name == null ||
        name.isEmpty ||
        discountType == null ||
        discountValue == null ||
        discountValue <= 0 ||
        minOrder == null ||
        minOrder < 0 ||
        usedCount == null ||
        usedCount < 0 ||
        validFrom == null ||
        validTo == null ||
        status == null ||
        createdAt == null ||
        updatedAt == null ||
        rawTours is! List) {
      throw const FormatException(
        'Coupon response is missing required fields.',
      );
    }

    final tourIds = <int>[];
    for (final entry in rawTours) {
      final id = _int(entry);
      if (id == null || id <= 0) {
        throw const FormatException('Coupon applicableTourIds is invalid.');
      }
      tourIds.add(id);
    }

    return OperatorCoupon(
      couponId: couponId,
      ownerOperatorUserId: ownerId,
      code: code,
      name: name,
      discountType: discountType,
      discountValue: discountValue,
      maxDiscountAmount: maxDiscount,
      minOrderAmount: minOrder,
      usageLimit: usageLimit,
      usageLimitPerUser: usageLimitPerUser,
      usedCount: usedCount,
      validFromUtc: validFrom,
      validFromUtcRaw: validFromRaw,
      validToUtc: validTo,
      status: status,
      createdAtUtc: createdAt,
      updatedAtUtc: updatedAt,
      applicableTourIds: List.unmodifiable(tourIds),
    );
  }

  static CouponDiscountType? _discountType(Object? value) => switch (value) {
    'Percentage' || 1 => CouponDiscountType.percentage,
    'Flat' || 2 => CouponDiscountType.flat,
    _ => null,
  };

  static int? _int(Object? value) => switch (value) {
    int v => v,
    num v when v == v.toInt() => v.toInt(),
    String v => int.tryParse(v),
    _ => null,
  };

  static num? _num(Object? value) => switch (value) {
    num v when v.isFinite => v,
    String v => num.tryParse(v),
    _ => null,
  };

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;
}
